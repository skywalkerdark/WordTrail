"""Create Rabbit as an independent edited copy of the organic Bunny.
Blender --background --python-exit-code 1 --python tools/art/build_rabbit.py
The source bunny and original fox are read-only. Copies geometry and weights,
reshapes the silhouette and repaints a warm, graphic coat inspired by the fox.
"""
from pathlib import Path
from math import sin, cos, pi, sqrt
import hashlib, json
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT/"assets/models/companions/bunny/source/bunny.blend"
OUT = ROOT/"assets/models/companions/rabbit"
OUT.mkdir(parents=True,exist_ok=True)
(OUT/"source").mkdir(exist_ok=True)
(OUT/"source/.gdignore").write_bytes(b"")
protected = [SOURCE,ROOT/"assets/models/companions/bunny/bunny.glb",
             ROOT/"assets/models/fox/bake3d-fox-animated.glb",
             ROOT/"scripts/characters/fox_animator.gd"]
before = {str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
skin=next(o for o in bpy.context.scene.objects if o.type=="MESH")
rig.animation_data_clear()
for bone in rig.pose.bones:
    bone.rotation_mode="QUATERNION"
    bone.rotation_quaternion=(1,0,0,0)
    bone.location=(0,0,0);bone.scale=(1,1,1)
bpy.context.scene.frame_set(1)

def activate(obj):
    bpy.ops.object.select_all(action="DESELECT");obj.select_set(True)
    bpy.context.view_layer.objects.active=obj

def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)

def deform(point):
    x,y,z=point
    head=smooth(.65,.86,z)*(1-smooth(-.1,.2,y))
    xx=x*(.78+.15*head)
    yy=.12+(y-.12)*1.25
    zz=z+.17*smooth(.08,.60,z)+.06*smooth(.68,.88,z)
    if z>1.0:zz=1.23+(z-1.0)*.83
    # Slight outward ear cant, a rounded leaf tip, and an asymmetrical relaxed pose.
    if z>1.03:
        side=1 if x>0 else -1
        t=smooth(1.03,1.64,z)
        xx+=side*(.060*t)
        yy+=.06*t*t + (.025*t if side<0 else 0)
    return Vector((xx,yy,zz))

# Remove the old tiny eyes, rims, mouth and nose, leaving the actual copied skin,
# ears, tail and the original four-influence weight field.
bm=bmesh.new();bm.from_mesh(skin.data)
remove=[]
for face in bm.faces:
    mat=skin.data.materials[face.material_index]
    name=mat.name.lower()
    center=face.calc_center_median()
    if any(word in name for word in ("eye","iris","cocoa details")) or name.endswith(" - cream"):
        remove.append(face)
    elif "inner ears" in name and center.y<-.53 and center.z<1.0:
        remove.append(face)
bmesh.ops.delete(bm,geom=remove,context="FACES")
loose=[v for v in bm.verts if not v.link_faces]
if loose:bmesh.ops.delete(bm,geom=loose,context="VERTS")
bm.to_mesh(skin.data);bm.free()
for v in skin.data.vertices:v.co=deform(v.co)
activate(rig)
bpy.ops.object.mode_set(mode="EDIT")
for bone in rig.data.edit_bones:
    bone.head=deform(bone.head);bone.tail=deform(bone.tail)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.update()
rig.name="RabbitRig";skin.name="Rabbit copied and reshaped skin"
skin.data.name="Rabbit continuous skin"
# Keep soft shading on the face; restrained faceting on the haunches resembles
# the fox's broad painted planes rather than a glossy porcelain toy.
for face in skin.data.polygons:face.use_smooth=True

def linear(value):
    c=np.array([int(value[i:i+2],16)/255 for i in (0,2,4)])
    return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)

def material(name,color,rough=.8):
    m=bpy.data.materials.new("Rabbit - "+name)
    m.node_tree.nodes.clear()
    p=m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    out=m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    m.node_tree.links.new(p.outputs["BSDF"],out.inputs["Surface"])
    p.inputs["Base Color"].default_value=(*linear(color),1)
    p.inputs["Roughness"].default_value=rough
    m.diffuse_color=(*linear(color),1)
    return m

coat=material("Painted cinnamon coat","ffffff")
ear=material("Warm inner ears","d79a87")
dark=material("Nose and smile","382a25",.65)
eye=material("Deep expressive eyes","231d1b",.32)
iris=material("Chestnut iris","754728",.38)
cream=material("Eye catchlights","fff5dc",.3)
lid=material("Upper eyelids","66402b",.8)
# Bake new body paint on a fresh UV atlas; original bunny texture is untouched.
old_coat={i for i,m in enumerate(skin.data.materials) if "sculpt painted coat" in m.name.lower()}
body_faces=[p for p in skin.data.polygons if p.material_index in old_coat]
body_vertices=sorted({v for f in body_faces for v in f.vertices})
body_set=set(body_vertices)
skin.data.materials.append(coat);coat_index=len(skin.data.materials)-1
skin.data.materials.append(ear);ear_index=len(skin.data.materials)-1
for face in skin.data.polygons:
    if face.material_index in old_coat:face.material_index=coat_index
    elif "inner ears" in skin.data.materials[face.material_index].name.lower():face.material_index=ear_index
    else:
        # Ear exteriors keep the same cinnamon palette as the back.
        face.material_index=coat_index
        body_set.update(face.vertices)
coords=np.array([v.co[:] for v in skin.data.vertices])
colors=np.tile(linear("c98540"),(len(coords),1))
x,y,z=coords[:,0],coords[:,1],coords[:,2]
def ss(a,b,v):
    t=np.clip((v-a)/(b-a),0,1);return t*t*(3-2*t)
# Caramel sides and a darker saddle: large clean painted regions, like the fox.
saddle=ss(.56,.85,z)*ss(-.35,-.05,y)
colors=colors*(1-saddle[:,None]*.55)+linear("995a2f")*saddle[:,None]*.55
gold=ss(.6,1.1,z)*(1-ss(-.65,-.3,y))*.25
colors=colors*(1-gold[:,None])+linear("e5a34c")*gold[:,None]
belly=(1-ss(.34,.50,z))*(1-ss(.35,.65,y))*ss(-.52,-.18,y)*ss(.12,.27,z)
bib=(1-ss(-.38,-.28,y))*(1-ss(.08,.15,np.abs(x)))*ss(.42,.57,z)*(1-ss(.90,1.02,z))
muzzle=(1-ss(-.56,-.50,y))*(1-ss(1.00,1.04,z))*ss(.86,.92,z)
pale=np.maximum.reduce([belly,bib,muzzle])
colors=colors*(1-pale[:,None])+linear("fff0cf")*pale[:,None]
# Cocoa stockings are shorter and softer than the fox's, with soft cocoa toes.
stocking=1-ss(.29,.35,z)
colors=colors*(1-stocking[:,None])+linear("493a31")*stocking[:,None]
toes=(1-ss(.06,.10,z))*.20
colors=colors*(1-toes[:,None])+linear("785943")*toes[:,None]
tail=ss(.53,.62,y)*ss(.4,.5,z)
colors=colors*(1-tail[:,None])+linear("fff0d5")*tail[:,None]
# Warm outer ears with a deeper, clean edge.
ear_top=ss(1.15,1.4,z)
colors=colors*(1-ear_top[:,None]*.24)+linear("97643f")*ear_top[:,None]*.24
attr=skin.data.color_attributes.new(name="RabbitPaint",type="FLOAT_COLOR",domain="POINT")
attr.data.foreach_set("color",np.column_stack((colors,np.ones(len(colors)))).astype(np.float32).ravel())
skin.data.color_attributes.active_color=attr
nodes=coat.node_tree.nodes
shader=next(n for n in nodes if n.type=="BSDF_PRINCIPLED")
output=next(n for n in nodes if n.type=="OUTPUT_MATERIAL")
vertex=nodes.new("ShaderNodeVertexColor");vertex.layer_name="RabbitPaint"
emission=nodes.new("ShaderNodeEmission")
coat.node_tree.links.new(vertex.outputs["Color"],emission.inputs["Color"])
coat.node_tree.links.new(emission.outputs[0],output.inputs["Surface"])
activate(skin)
bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.0,island_margin=.018)
bpy.ops.object.mode_set(mode="OBJECT")
texture=bpy.data.images.new("Rabbit painted coat 1K",width=1024,height=1024,alpha=False)
# All surfaces need an active bake target, including plain inner-ear surfaces.
for mat in skin.data.materials:
    tex=mat.node_tree.nodes.new("ShaderNodeTexImage");tex.image=texture
    mat.node_tree.nodes.active=tex
bpy.context.scene.render.engine="CYCLES";bpy.context.scene.cycles.device="CPU"
bpy.context.scene.cycles.samples=1;bpy.context.scene.render.bake.margin=8
# Bake only the vertex-painted coat through emission; other surfaces are restored
# to plain shaders and do not contribute geometry to the coat's UV islands.
bpy.ops.object.bake(type="EMIT")
texture.filepath_raw=str(OUT/"coat.png");texture.file_format="PNG";texture.save();texture.pack()
coat.node_tree.links.new(shader.outputs["BSDF"],output.inputs["Surface"])
coat.node_tree.links.new(coat.node_tree.nodes.active.outputs["Color"],shader.inputs["Base Color"])
nodes.remove(vertex);nodes.remove(emission)
for attribute in list(skin.data.color_attributes):skin.data.color_attributes.remove(attribute)

meshes=[skin]
def mesh(name,vertices,faces,mat,bone="head"):
    data=bpy.data.meshes.new(name);data.from_pydata(vertices,[],faces);data.update()
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj)
    data.materials.append(mat)
    for f in data.polygons:f.use_smooth=True
    obj.vertex_groups.new(name=bone).add(list(range(len(data.vertices))),1,"REPLACE")
    mod=obj.modifiers.new("Rabbit skin","ARMATURE");mod.object=rig;obj.parent=rig
    meshes.append(obj)
    return obj

def cap(name,center,u,v,n,width,height,depth,mat):
    verts=[center+n*depth];faces=[];segments=48;rings=6
    for ring in range(1,rings+1):
        r=ring/rings
        for j in range(segments):
            a=j*2*pi/segments
            verts.append(center+u*(cos(a)*width*r)+v*(sin(a)*height*(.78+.22*abs(sin(a)))*r)+n*(depth*sqrt(max(0,1-r*r))))
    for j in range(segments):faces.append((0,1+j,1+(j+1)%segments))
    for ring in range(rings-1):
        a=1+ring*segments;b=a+segments
        for j in range(segments):faces.append((a+j,b+j,b+(j+1)%segments,a+(j+1)%segments))
    verts.append(center-n*.005)
    for j in range(segments):faces.append((len(verts)-1,1+(rings-1)*segments+(j+1)%segments,1+(rings-1)*segments+j))
    return mesh(name,verts,faces,mat)

def stroke(name,points,radius,mat,bone="head"):
    data=bpy.data.curves.new(name,"CURVE");data.dimensions="3D"
    data.bevel_depth=radius;data.bevel_resolution=2;data.resolution_u=4;data.use_fill_caps=True
    spline=data.splines.new("BEZIER");spline.bezier_points.add(len(points)-1)
    for p,co in zip(spline.bezier_points,points):
        p.co=co;p.handle_left_type=p.handle_right_type="AUTO"
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj);obj.data.materials.append(mat)
    activate(obj);bpy.ops.object.convert(target="MESH")
    obj=bpy.context.object
    obj.vertex_groups.new(name=bone).add(list(range(len(obj.data.vertices))),1,"REPLACE")
    mod=obj.modifiers.new("Rabbit detail skin","ARMATURE");mod.object=rig;obj.parent=rig
    meshes.append(obj)
    return obj

# Fit the eyes to the copied surface instead of burying them in the head.
activate(skin)
bvh=BVHTree.FromObject(skin,bpy.context.evaluated_depsgraph_get())
for side in (-1,1):
    n=Vector((side*.38,-.92,.05)).normalized()
    origin=Vector((side*.12,-.43,1.15))+n*.6
    hit,_,_,_=bvh.ray_cast(origin,-n,1.5)
    assert hit is not None
    u=Vector((.92,side*.38,0)).normalized()
    v=n.cross(u).normalized()
    if v.z<0:u=-u;v=-v
    c=hit+n*.003
    cap("Rabbit almond eye",c,u,v,n,.072,.088,.011,eye)
    cap("Rabbit warm iris",c+n*.010+u*(side*.006),u,v,n,.041,.061,.004,iris)
    cap("Rabbit pupil",c+n*.015+u*(side*.006),u,v,n,.034,.055,.002,eye)
    cap("Rabbit eye glint",c+n*.019+u*(-.014)+v*.028,u,v,n,.012,.017,.002,cream)
    stroke("Rabbit upper eyelid",[c+u*cos(a)*.074+v*sin(a)*.087+n*.005 for a in np.linspace(0,pi,9)],.004,lid)
    brow=c+v*.115-n*.005
    stroke("Rabbit curious eyebrow",[brow-u*.045,brow+v*.012,brow+u*.045],.006,lid)

nose=deform(Vector((0,-.606,.828)))
# A small rounded triangular charcoal nose, and the fox-like gentle smile.
verts=[nose+Vector((-.032,0,.015)),nose+Vector((.032,0,.015)),nose+Vector((0,-.008,-.022)),
       nose+Vector((-.025,.028,.012)),nose+Vector((.025,.028,.012)),nose+Vector((0,.025,-.017))]
mesh("Rabbit soft triangular nose",verts,[(0,2,1),(0,1,4,3),(1,2,5,4),(2,0,3,5),(3,4,5)],dark)
stroke("Rabbit smile",[nose+Vector((-.067,.018,-.031)),nose+Vector((-.035,-.002,-.045)),
                      nose+Vector((0,-.005,-.04)),nose+Vector((.035,-.002,-.045)),nose+Vector((.067,.018,-.031))],.0025,dark)
# Separate facial surfaces, but a continuous original skin and retained weights.
activate(skin)
for obj in meshes:obj.select_set(True)
bpy.ops.object.join();skin=bpy.context.object
skin.name="Rabbit skinned character"
rig.animation_data_create();rig.animation_data.action=bpy.data.actions.new("Idle")
for frame in range(1,242,10):
    phase=(frame-1)/240*2*pi
    for name in ("head","neck","tail","ear_base.L","ear_base.R","ear_tip.L","ear_tip.R"):
        bone=rig.pose.bones[name];bone.rotation_mode="XYZ"
        bone.rotation_euler=(.012*sin(phase),0,.025*sin(phase)) if name=="head" else (0,0,0)
        bone.keyframe_insert(data_path="rotation_euler",frame=frame)
scene=bpy.context.scene;scene.frame_start=1;scene.frame_end=241;scene.render.fps=24;scene.frame_set(1)
activate(skin);rig.select_set(True);bpy.context.view_layer.objects.active=rig
# Discard unused original materials and their packed bunny image before delivery.
activate(skin)
bpy.ops.object.material_slot_remove_unused()
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"source/rabbit.blend"))
bpy.ops.export_scene.gltf(filepath=str(OUT/"rabbit.glb"),export_format="GLB",
    use_selection=True,export_yup=True,export_skins=True,export_animations=True,
    export_force_sampling=True,export_def_bones=True)
skin.data.calc_loop_triangles()
max_error=0
for vertex in skin.data.vertices:
    total=sum(g.weight for g in vertex.groups)
    max_error=max(max_error,abs(total-1))
    assert total>.999 and total<1.001 and len(vertex.groups)<=4
assert before=={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
report={"id":"rabbit","derived_from":"assets/models/companions/bunny/source/bunny.blend",
        "triangles":len(skin.data.loop_triangles),"bones":[b.name for b in rig.data.bones],
        "max_weights_per_vertex":4,"max_weight_sum_error":max_error,
        "generator":"tools/art/build_rabbit.py","protected_source_hashes":before,
        "style":"warm painted cinnamon, ivory bib, cocoa stockings, expressive almond eyes",
        "animation":"Idle for preview; rabbit_animator.gd for fox-inspired gameplay"}
(OUT/"model-info.json").write_bytes((json.dumps(report,indent=2)+"\n").encode("utf-8"))
print("RABBIT_BUILD_OK "+json.dumps(report),flush=True)
