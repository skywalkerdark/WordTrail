"""Create Rabbit as an independent edited copy of the organic Bunny.
Blender --background --python-exit-code 1 --python tools/art/build_rabbit.py
The source bunny and original fox are read-only. Copies geometry and weights,
rebuilds a low rabbit silhouette and an earthy brown coat with cartoon eyes.
Always opens the original Bunny source, never the previous Rabbit model.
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
    """A continuous anatomical cage applied equally to copied skin and rest rig.
    Lower horizontal body, short forelegs, full haunches, longer hind feet,
    reduced head on a short neck and medium-length rabbit ears.
    """
    x,y,z=point
    head=smooth(.58,.80,z)*(1-smooth(-.18,.10,y))
    haunch=smooth(.03,.22,y)*(1-smooth(.52,.76,z))*smooth(.08,.24,z)
    body=Vector((x*(1.03+.09*haunch), .04+(y-.12)*1.22,
                 z*.80+.02*smooth(.08,.30,z)))
    # Hind feet are longer than the delicate front paws, not four equal shoes.
    foot=(1-smooth(.10,.19,z))*smooth(.09,.13,abs(x))
    hind=smooth(-.04,.03,y)
    front_y=-.29+(y+.29)*.70
    hind_y=.13+(y-.13)*1.23
    paw_y=front_y*(1-hind)+hind_y*hind
    body.y += (paw_y-y)*1.22*foot
    face=Vector((x*.80, -.50+(y+.32)*.95, .72+(z-.87)*.82))
    result=body.lerp(face,head)
    if z>1.01:
        # A gentle splay and relaxed backward tip, without antenna-like ears.
        side=1 if x>0 else -1
        t=smooth(1.01,1.64,z)
        result.x += side*.025*t
        result.y += .065*t*t + (.018*t if side<0 else 0)
    return result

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
rig.name="RabbitRig";skin.name="Rabbit rebuilt from original Bunny"
skin.data.name="Rabbit continuous skin"
# Soft face and continuous natural body; no old Rabbit geometry is reused.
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

coat=material("Painted earth brown coat","ffffff")
ear=material("Warm inner ears","b88073")
dark=material("Nose and smile","382a25",.65)
eye=material("Deep expressive eyes","231d1b",.32)
iris=material("Chestnut iris","754728",.38)
cream=material("Eye catchlights","fff5dc",.3)
lid=material("Upper eyelids","4b3427",.8)
# Bake new body paint on a fresh UV atlas; original bunny texture is untouched.
old_coat={i for i,m in enumerate(skin.data.materials) if "sculpt painted coat" in m.name.lower()}
skin.data.materials.append(coat);coat_index=len(skin.data.materials)-1
skin.data.materials.append(ear);ear_index=len(skin.data.materials)-1
for face in skin.data.polygons:
    if face.material_index in old_coat:face.material_index=coat_index
    elif "inner ears" in skin.data.materials[face.material_index].name.lower():face.material_index=ear_index
    else:
        # Ear exteriors share the brown coat.
        face.material_index=coat_index
coords=np.array([v.co[:] for v in skin.data.vertices])
colors=np.tile(linear("805737"),(len(coords),1))
x,y,z=coords[:,0],coords[:,1],coords[:,2]
def ss(a,b,v):
    t=np.clip((v-a)/(b-a),0,1);return t*t*(3-2*t)
# Earthy brown saddle, softly mottled flanks and a small pale underside.
saddle=ss(.38,.68,z)*ss(-.45,-.12,y)*.60
colors=colors*(1-saddle[:,None])+linear("543b2a")*saddle[:,None]
flanks=(1-ss(.43,.70,z))*ss(.13,.26,np.abs(x))*.35
colors=colors*(1-flanks[:,None])+linear("9d7753")*flanks[:,None]
belly=(1-ss(.20,.34,z))*ss(-.40,-.20,y)*(1-ss(.35,.52,y))*ss(.08,.15,z)
bib=(1-ss(-.39,-.29,y))*(1-ss(.06,.14,np.abs(x)))*ss(.27,.39,z)*(1-ss(.51,.62,z))*.50
muzzle=(1-ss(-.69,-.61,y))*(1-ss(.70,.74,z))*ss(.57,.63,z)
pale=np.maximum.reduce([belly*.7,bib,muzzle*.85])
colors=colors*(1-pale[:,None])+linear("d6c3a5")*pale[:,None]
# Brown furry paws, without the old fox-like dark stockings.
toes=(1-ss(.06,.14,z))*.35
colors=colors*(1-toes[:,None])+linear("a17d58")*toes[:,None]
tail=ss(.46,.55,y)*ss(.30,.42,z)
colors=colors*(1-tail[:,None])+linear("dfd1b9")*tail[:,None]
ear_top=ss(.90,1.20,z)
colors=colors*(1-ear_top[:,None]*.18)+linear("5b3e2c")*ear_top[:,None]*.18
# Restrained agouti-like paint variation; matte, no extra texture or draw call.
grain=1+.028*np.sin(x*142+y*78)*np.sin(z*117-y*39)
colors=np.clip(colors*grain[:,None],0,1)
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
    n=Vector((side*.65,-.76,.04)).normalized()
    origin=deform(Vector((side*.13,-.38,.93)))+n*.6
    hit,_,_,_=bvh.ray_cast(origin,-n,1.5)
    assert hit is not None
    u=Vector((.76,side*.65,0)).normalized()
    v=n.cross(u).normalized()
    if v.z<0:u=-u;v=-v
    c=hit+n*.003
    cap("Rabbit almond eye",c,u,v,n,.065,.080,.010,eye)
    cap("Rabbit warm iris",c+n*.010+u*(side*.006),u,v,n,.039,.058,.004,iris)
    cap("Rabbit pupil",c+n*.015+u*(side*.006),u,v,n,.031,.051,.002,eye)
    cap("Rabbit eye glint",c+n*.019+u*(-.014)+v*.028,u,v,n,.012,.017,.002,cream)
    stroke("Rabbit upper eyelid",[c+u*cos(a)*.067+v*sin(a)*.079+n*.005 for a in np.linspace(0,pi,9)],.004,lid)
    brow=c+v*.103-n*.005
    stroke("Rabbit curious eyebrow",[brow-u*.045,brow+v*.012,brow+u*.045],.006,lid)

nose=deform(Vector((0,-.606,.828)))
# A small rabbit nose and a subtle split-lip smile.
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
        "generation":"rebuilt_from_original_bunny_v2",
        "style":"earth brown coat, natural rabbit proportions, large cartoon eyes",
        "dimensions_blender_metres":[round(float(v),4) for v in skin.dimensions],
        "proportions":"low horizontal body, short forelegs, full haunches, long hind feet, short neck",
        "animation":"Idle for preview; rabbit_animator.gd fitted to the rebuilt anatomy"}
(OUT/"model-info.json").write_bytes((json.dumps(report,indent=2)+"\n").encode("utf-8"))
print("RABBIT_BUILD_OK "+json.dumps(report),flush=True)
