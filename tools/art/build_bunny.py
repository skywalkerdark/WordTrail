"""Original WordTrail bunny. Run with Blender 5.3 --background --python this_file.

All geometry, colours, skin weights and idle animation are authored here, without
external assets or Python dependencies. The GLB is the distributable source asset;
a Blender work file is also saved in the ignored .godot/art-source directory.
"""
from pathlib import Path
from math import sin, cos, pi, radians
import json
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'assets/models/bunny'
WORK = ROOT / '.godot/art-source'
OUT.mkdir(parents=True, exist_ok=True)
WORK.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)


def material(name, hex_colour, roughness=.7):
    rgb = [int(hex_colour[i:i+2], 16) / 255 for i in (0, 2, 4)]
    linear = [c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear, 1)
    shader = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if shader is None:
        shader = mat.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        output = mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
        mat.node_tree.links.new(shader.outputs['BSDF'], output.inputs['Surface'])
    shader.inputs['Base Color'].default_value = (*linear, 1)
    shader.inputs['Roughness'].default_value = roughness
    return mat


FUR = material('Fur - warm sand', 'be956d')
CREAM = material('Muzzle and belly - ivory', 'fff0d1')
PAW = material('Paws - soft caramel', 'aa7957')
PINK = material('Inner ears - dusty rose', 'e9a6a0')
DARK = material('Eyelids and mouth - cocoa', '4b302b')
EYE = material('Eyes - deep brown', '241b18', .2)
IRIS = material('Iris - hazel', '9a5c28', .3)
PUPIL = material('Pupils', '100f11', .16)
GLINT = material('Eye highlights', 'fff9ec', .18)
NOSE = material('Nose - rose brown', 'b76c6c', .42)
TOE = material('Paw details', '82593f')
meshes = []


def bind(obj, bone):
    obj.vertex_groups.clear()
    obj.vertex_groups.new(name=bone).add(list(range(len(obj.data.vertices))), 1, 'REPLACE')
    meshes.append(obj)
    return obj


def ellipsoid(name, position, scale, mat, bone=None, rotation=(0, 0, 0), segments=20, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=position)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    if bone:
        bind(obj, bone)
    return obj


def organic(name, shapes, mat, bone, voxel=.022):
    parts = [ellipsoid(name, p, s, mat, rotation=r) for p, s, r in shapes]
    bpy.ops.object.select_all(action='DESELECT')
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = parts[0]
    obj.name = name
    remesh = obj.modifiers.new('Continuous sculpted silhouette', 'REMESH')
    remesh.mode = 'VOXEL'
    remesh.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    smooth = obj.modifiers.new('Soften sculpt', 'SMOOTH')
    smooth.factor = 1.2
    smooth.iterations = 5
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    decimate = obj.modifiers.new('Mobile mesh', 'DECIMATE')
    decimate.ratio = .48
    bpy.ops.object.modifier_apply(modifier=decimate.name)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.material_index = 0
        poly.use_smooth = True
    return bind(obj, bone)


zero = (0, 0, 0)
organic('Body', [
    ((0, .16, .49), (.32, .48, .35), zero),
    ((0, -.19, .57), (.235, .31, .31), zero),
    ((0, -.32, .72), (.19, .20, .24), zero),
], FUR, 'spine')
# The cream bib is a broad shallow patch, tucked into the chest silhouette.
ellipsoid('Cream chest', (0, -.462, .544), (.157, .070, .203), CREAM, 'chest', (radians(-15), 0, 0))
organic('Head', [
    ((0, -.465, .925), (.267, .266, .273), zero),
    ((0, -.587, .851), (.214, .205, .171), zero),
], FUR, 'head', .014)
organic('Soft muzzle', [
    ((-.082, -.726, .835), (.116, .078, .089), zero),
    ((.082, -.726, .835), (.116, .078, .089), zero),
    ((0, -.705, .778), (.116, .067, .050), zero),
], CREAM, 'head', .009)
# Rounded triangular nose with a tiny philtrum and a restrained smile.
verts = [(-.047, -.795, .870), (.047, -.795, .870), (0, -.810, .826),
         (-.038, -.775, .867), (.038, -.775, .867), (0, -.786, .830)]
faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
mesh = bpy.data.meshes.new('Nose shape')
mesh.from_pydata(verts, [], faces)
obj = bpy.data.objects.new('Little triangular nose', mesh)
bpy.context.collection.objects.link(obj)
obj.data.materials.append(NOSE)
bev = obj.modifiers.new('Soft nose edges', 'BEVEL')
bev.width = .012
bev.segments = 3
bpy.context.view_layer.objects.active = obj
bpy.ops.object.modifier_apply(modifier=bev.name)
for f in obj.data.polygons:
    f.use_smooth = True
bind(obj, 'head')


def line(name, coords, radius, mat, bone):
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.resolution_u = 10
    curve.bevel_depth = radius
    curve.bevel_resolution = 2
    spline = curve.splines.new('BEZIER')
    spline.bezier_points.add(len(coords) - 1)
    for point, coord in zip(spline.bezier_points, coords):
        point.co = coord
        point.handle_left_type = point.handle_right_type = 'AUTO'
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    return bind(bpy.context.object, bone)


line('Mouth centre', [(0, -.798, .832), (0, -.802, .808)], .0038, DARK, 'head')
for side in [-1, 1]:
    suffix = 'L' if side == 1 else 'R'
    line('Smile ' + suffix, [(0, -.802, .808), (side*.028, -.802, .800), (side*.053, -.792, .809)], .0032, DARK, 'head')
    angle = side * radians(24)
    # Eye layers wrap slightly around the sides of the head.
    eye_centre = Vector((side*.191, -.638, .978))
    front = Vector((side*sin(radians(24)), -cos(radians(24)), 0))
    def eye_part(name, distance, scale, mat, offset=Vector((0, 0, 0))):
        return ellipsoid(name+' '+suffix, eye_centre+front*distance+offset, scale, mat, 'head', (0, 0, angle))
    eye_part('Glossy eye', 0, (.082, .027, .099), EYE)
    eye_part('Hazel iris', .022, (.055, .008, .072), IRIS)
    eye_part('Dark pupil', .028, (.036, .005, .058), PUPIL)
    eye_part('Large eye glint', .034, (.015, .004, .020), GLINT, Vector((-.019, 0, .033)))
    eye_part('Small eye glint', .035, (.006, .004, .008), GLINT, Vector((.023, 0, -.025)))
    # Eyebrows sit close to the fur rather than floating above it.
    line('Brow '+suffix, [(side*.125, -.664, 1.087), (side*.196, -.631, 1.111), (side*.264, -.590, 1.084)], .011, FUR, 'head')
    # Rounded hind haunches and long grounded rabbit feet.
    ellipsoid('Haunch '+suffix, (side*.251, .323, .358), (.192, .255, .258), FUR, 'hind_thigh.'+suffix)
    ellipsoid('Hind ankle '+suffix, (side*.274, .270, .167), (.100, .143, .117), FUR, 'hind_shin.'+suffix)
    ellipsoid('Long back paw '+suffix, (side*.277, .125, .087), (.110, .245, .087), PAW, 'hind_foot.'+suffix)
    ellipsoid('Front foreleg '+suffix, (side*.162, -.295, .290), (.069, .086, .202), FUR, 'front_upper.'+suffix, (radians(-8), 0, 0))
    ellipsoid('Front paw '+suffix, (side*.161, -.372, .071), (.078, .139, .071), CREAM, 'front_foot.'+suffix)
    for toe in [-1, 1]:
        x = side*.161 + toe*.023
        line('Front toe detail '+suffix+str(toe), [(x, -.489, .084), (x, -.471, .111)], .0028, TOE, 'front_foot.'+suffix)
    # Three discreet freckles on each cheek; no thin noisy whisker geometry.
    for n, (x, z) in enumerate([(.093, .845), (.132, .827), (.110, .804)]):
        ellipsoid('Whisker dot '+suffix+str(n), (side*x, -.795+(x-.09)*.4, z), (.006, .003, .006), PAW, 'head', segments=12, rings=8)

ellipsoid('Cotton tail', (0, .628, .53), (.139, .147, .141), CREAM, 'tail')


def ear(side, inner=False):
    suffix = 'L' if side == 1 else 'R'
    verts, faces = [], []
    rings, sections = 23, 16
    for j in range(rings):
        u = j / (rings-1)
        t = .12 + .79*u if inner else u
        cx = side*(.143 + .133*t + .015*sin(pi*t))
        cy = -.408 + .13*t - .055*sin(pi*t)
        cz = 1.092 + .79*t
        width = .108 * max(.001, sin(pi*(t*.91+.045))) ** .72
        depth = .041 * max(.001, sin(pi*(t*.91+.045))) ** .6
        if inner:
            width *= .63 * sin(pi*u) ** .32 + .002
            # Closed inset mesh just in front of the outer shell.
            depth = .007 * sin(pi*u) + .001
            cy -= .044 * sin(pi*(t*.91+.045)) ** .6 + .008
        else:
            width *= .18 + .82*sin(pi*(.08+.84*u))**.3
        if j in [0, rings-1]:
            width = .002
            depth = .002
        for k in range(sections):
            a = 2*pi*k/sections
            verts.append((cx+width*cos(a), cy+depth*sin(a), cz))
        if j:
            for k in range(sections):
                a=(j-1)*sections+k
                b=(j-1)*sections+(k+1)%sections
                c=j*sections+(k+1)%sections
                d=j*sections+k
                faces.append((a,b,c,d))
    faces.extend([tuple(range(sections-1,-1,-1)), tuple((rings-1)*sections+k for k in range(sections))])
    mesh = bpy.data.meshes.new(('Inner' if inner else 'Outer')+' ear '+suffix)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj=bpy.data.objects.new(mesh.name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(PINK if inner else FUR)
    # Recalculate outward normals on the closed leaf surface.
    bpy.context.view_layer.objects.active=obj
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    for face in mesh.polygons:
        face.use_smooth=True
    for bone in ['ear_base.'+suffix, 'ear_tip.'+suffix]:
        obj.vertex_groups.new(name=bone)
    for v in mesh.vertices:
        tip_weight=max(0,min(1,(v.co.z-1.38)/.20))
        obj.vertex_groups['ear_base.'+suffix].add([v.index],1-tip_weight,'REPLACE')
        obj.vertex_groups['ear_tip.'+suffix].add([v.index],tip_weight,'REPLACE')
    meshes.append(obj)


for side in [-1,1]:
    ear(side)
    ear(side,True)

# Small, explicit quadruped rig. Rest pose is the crouched standing pose above.
armature = bpy.data.armatures.new('Bunny skeleton')
rig = bpy.data.objects.new('BunnyRig', armature)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active=rig
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name, start, end, parent=None):
    b=armature.edit_bones.new(name)
    b.head=start
    b.tail=end
    if parent:
        b.parent=armature.edit_bones[parent]
    return b


bone('root',(0,0,0),(0,0,.2))
bone('spine',(0,.25,.42),(0,-.16,.62),'root')
bone('chest',(0,-.16,.62),(0,-.36,.80),'spine')
bone('head',(0,-.36,.80),(0,-.58,1.04),'chest')
bone('tail',(0,.52,.48),(0,.72,.57),'spine')
for side in [-1,1]:
    s='L' if side==1 else 'R'
    bone('ear_base.'+s,(side*.143,-.408,1.092),(side*.21,-.37,1.48),'head')
    bone('ear_tip.'+s,(side*.21,-.37,1.48),(side*.276,-.278,1.882),'ear_base.'+s)
    bone('front_upper.'+s,(side*.162,-.255,.49),(side*.162,-.31,.25),'chest')
    bone('front_shin.'+s,(side*.162,-.31,.25),(side*.162,-.37,.09),'front_upper.'+s)
    bone('front_foot.'+s,(side*.162,-.37,.09),(side*.162,-.46,.065),'front_shin.'+s)
    bone('hind_thigh.'+s,(side*.251,.34,.49),(side*.274,.32,.22),'spine')
    bone('hind_shin.'+s,(side*.274,.32,.22),(side*.274,.23,.09),'hind_thigh.'+s)
    bone('hind_foot.'+s,(side*.274,.23,.09),(side*.274,-.04,.08),'hind_shin.'+s)
bpy.ops.object.mode_set(mode='OBJECT')
# Blend the continuous foreleg across its elbow instead of rotating it as a rod.
for side, suffix in [(-1, 'R'), (1, 'L')]:
    foreleg = bpy.data.objects['Front foreleg '+suffix]
    upper = foreleg.vertex_groups['front_upper.'+suffix]
    lower = foreleg.vertex_groups.new(name='front_shin.'+suffix)
    for vertex in foreleg.data.vertices:
        height = vertex.co.z + foreleg.location.z
        lower_weight = max(0, min(1, (.32-height)/.14))
        upper.add([vertex.index], 1-lower_weight, 'REPLACE')
        lower.add([vertex.index], lower_weight, 'REPLACE')
for obj in meshes:
    mod=obj.modifiers.new('Bunny skin','ARMATURE')
    mod.object=rig
    obj.parent=rig
# Merge material islands into a single skinned mesh for a simple import hierarchy.
bpy.ops.object.select_all(action='DESELECT')
for obj in meshes:
    obj.select_set(True)
bpy.context.view_layer.objects.active=meshes[0]
bpy.ops.object.join()
body=bpy.context.object
body.name='BunnyMesh'
# Apply object transform to keep rig binding and metres predictable on export.
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)

# Gentle head movement and curious ear twitch only. Locomotion is deliberately not
# faked: it will need its own hopping animator before a playable replacement.
rig.animation_data_create()
action=bpy.data.actions.new('Idle')
rig.animation_data.action=action
for name in ['head','ear_base.L','ear_base.R','ear_tip.L','ear_tip.R','tail']:
    rig.pose.bones[name].rotation_mode='XYZ'
for frame in range(1,242,10):
    t=(frame-1)/24
    phase=2*pi*t/10
    head=rig.pose.bones['head']
    head.rotation_euler=(radians(1.5)*sin(phase),radians(1)*sin(phase),radians(2)*sin(phase))
    head.keyframe_insert(data_path='rotation_euler',frame=frame,group='Head')
    for s, offset in [('L',0),('R',.4)]:
        twitch=max(0,1-abs(t-(4.2+offset))/.55)
        base=rig.pose.bones['ear_base.'+s]
        base.rotation_euler=(radians(2)*sin(phase)+radians(10)*twitch,0,radians(2)*sin(phase))
        base.keyframe_insert(data_path='rotation_euler',frame=frame,group='Ears')
        tip=rig.pose.bones['ear_tip.'+s]
        tip.rotation_euler=(radians(-8)*twitch,0,0)
        tip.keyframe_insert(data_path='rotation_euler',frame=frame,group='Ears')
    tail=rig.pose.bones['tail']
    tail.rotation_euler=(0,0,radians(3)*sin(phase))
    tail.keyframe_insert(data_path='rotation_euler',frame=frame,group='Tail')
# Exact loop seam, sampled at 24 FPS by glTF exporter.
scene=bpy.context.scene
scene.frame_start=1
scene.frame_end=241
scene.render.fps=24
scene.frame_set(1)

bpy.ops.object.select_all(action='DESELECT')
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.wm.save_as_mainfile(filepath=str(WORK/'bunny.blend'))
bpy.ops.export_scene.gltf(filepath=str(OUT/'bunny.glb'),export_format='GLB',use_selection=True,
                          export_animations=True,export_skins=True,export_yup=True,
                          export_force_sampling=True,export_apply=False)
triangles=sum(len(p.vertices)-2 for p in body.data.polygons)
report={'triangles':triangles,'vertices':len(body.data.vertices),'bones':len(armature.bones),
        'materials':len(body.data.materials),'animation':'Idle, approximately 10 seconds, 24 FPS',
        'dimensions_metres':[round(v,3) for v in body.dimensions],
        'external_textures':False,'generator':'Blender '+bpy.app.version_string}
(OUT/'model-info.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print('BUNNY_EXPORT_OK '+json.dumps(report))
