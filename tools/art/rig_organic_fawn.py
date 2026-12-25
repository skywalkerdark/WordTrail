"""Rig the existing organic fawn without regenerating its geometry or textures.

Blender 5.3 --background --python-exit-code 1 --python tools/art/rig_organic_fawn.py
Keeps source/fawn.blend and fawn.glb static; writes fawn_rigged.blend / GLB.
"""
from pathlib import Path
from math import sin, pi
import json
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/"assets/models/fawn_organic"
bpy.ops.wm.open_mainfile(filepath=str(OUT/"source/fawn.blend"))
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
# Authored landmarks use the construction coordinates of build_organic_fawn.py.
# Fit them to the normalized sculpt; hoof sole offset is under 1 mm.
SCALE=1.65/2.12
def point(p):
    return Vector((p[0],p[1],p[2]-.005))*SCALE

bones=[
 ("root",(0,0,.005),(0,0,.18),None),
 ("spine",(0,.38,.99),(0,-.17,1.015),"root"),
 ("chest",(0,-.17,1.015),(0,-.365,1.18),"spine"),
 ("neck",(0,-.365,1.18),(0,-.46,1.55),"chest"),
 ("head",(0,-.46,1.55),(0,-.76,1.60),"neck"),
 ("tail",(0,.61,1.13),(0,.87,1.29),"spine"),
]
for side in (-1,1):
    s="L" if side==1 else "R"
    bones.extend([
      ("ear_base."+s,(side*.123,-.447,1.775),(side*.273,-.430,1.95),"head"),
      ("ear_tip."+s,(side*.273,-.430,1.95),(side*.423,-.412,2.125),"ear_base."+s)])
    front_y=-.367+(-.045 if side==1 else .025)
    hind_y=.47+(.028 if side==1 else -.018)
    for front,a,b,c in (
      (True,(side*.145,-.265,1.015),(side*.145,-.273,.56),(side*.145,front_y,.10)),
      (False,(side*.145,.43,1.06),(side*.145,.315,.645),(side*.145,hind_y,.10))):
        prefix="front" if front else "hind"
        upper=("front_upper." if front else "hind_thigh.")+s
        lower=prefix+"_shin."+s
        foot=prefix+"_foot."+s
        bones.extend([(upper,a,b,"chest" if front else "spine"),
                      (lower,b,c,upper),(foot,c,(c[0],c[1]-.065,.035),lower)])

arm=bpy.data.armatures.new("Organic fawn skeleton")
rig=bpy.data.objects.new("FawnRig",arm)
bpy.context.collection.objects.link(rig)
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode="EDIT")
for name,a,b,parent in bones:
    bone=arm.edit_bones.new(name);bone.head=point(a);bone.tail=point(b)
    if parent:bone.parent=arm.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
rig.show_in_front=True

def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)

def weights(p,obj_name):
    x,y,z=p.x,p.y,p.z
    side="L" if x>0 else "R"
    if "cloven hoof" in obj_name:
        return {("front" if "Fore" in obj_name else "hind")+"_foot."+side:1}
    if "ears and amber" in obj_name:
        if z>1.76:
            base=Vector((abs(x)-.123,y+.447,z-1.775))
            t=base.dot(Vector((.30,.035,.35)))/(.30**2+.035**2+.35**2)
            tip=smooth(.26,.80,t)
            return {"ear_base."+side:1-tip,"ear_tip."+side:tip}
        return {"head":1}
    if "skin" not in obj_name:
        return {"head":1}
    # Smooth skin partitions at the shoulders, jaw and hocks. At most four
    # normalized influences are exported per vertex.
    head=max(smooth(1.40,1.59,z),smooth(-.52,-.68,y))*smooth(-.23,-.32,y)
    neck=smooth(1.10,1.40,z)*smooth(-.18,-.35,y)*(1-head)
    chest=smooth(.14,-.31,y)
    w={"head":head,"neck":neck,"chest":(1-head-neck)*chest,
       "spine":(1-head-neck)*(1-chest)}
    tail=smooth(.62,.76,y)*smooth(1.02,1.12,z)
    w={k:v*(1-tail) for k,v in w.items()};w["tail"]=tail
    front=smooth(.02,-.14,y)
    hind=smooth(.12,.30,y)
    legs=smooth(.035,.115,abs(x))*smooth(1.055,.80,z)
    mask=legs*max(front,hind)*(1-head-neck)
    if mask>0:
        is_front=front>hind
        prefix="front" if is_front else "hind"
        upper=smooth(.48,.64,z) if is_front else smooth(.57,.73,z)
        foot=1-smooth(.09,.16,z)
        lower=max(0,1-upper-foot)
        w={k:v*(1-mask) for k,v in w.items()}
        w[("front_upper." if is_front else "hind_thigh.")+side]=upper*mask
        w[prefix+"_shin."+side]=lower*mask
        w[prefix+"_foot."+side]=foot*mask
    return w

max_error=0
for obj in meshes:
    groups={name:obj.vertex_groups.new(name=name) for name,_,_,_ in bones}
    for vertex in obj.data.vertices:
        p=vertex.co/SCALE;p.z+=.005
        w=weights(p,obj.name)
        w=sorted(((k,v) for k,v in w.items() if v>1e-6),key=lambda kv:kv[1],reverse=True)[:4]
        total=sum(v for _,v in w)
        assert total>0
        for name,value in w:groups[name].add([vertex.index],value/total,"REPLACE")
        max_error=max(max_error,abs(sum(v/total for _,v in w)-1))
    modifier=obj.modifiers.new("Smooth fawn skin","ARMATURE")
    modifier.object=rig;obj.parent=rig

# A neutral first frame for the runtime IK, and a gentle asset-viewer Idle clip.
rig.animation_data_create()
rig.animation_data.action=bpy.data.actions.new("Idle")
for frame in range(1,242,10):
    t=(frame-1)/24;phase=t*2*pi/10
    for name in ("head","neck","tail","ear_base.L","ear_base.R","ear_tip.L","ear_tip.R"):
        bone=rig.pose.bones[name];bone.rotation_mode="XYZ"
        if name=="head":
            bone.rotation_euler=(.012*sin(phase),0,.035*sin(phase))
        elif name=="neck":
            bone.rotation_euler=(.005*sin(phase),0,0)
        elif name=="tail":
            bone.rotation_euler=(0,.025*sin(phase*2),0)
        else:
            shift=.30 if name.endswith("R") else 0
            twitch=max(0,1-abs(t-(4.1+shift))/.6)
            bone.rotation_euler=(twitch*(.07 if "base" in name else -.035),0,0)
        bone.keyframe_insert(data_path="rotation_euler",frame=frame,group=name)
scene=bpy.context.scene
scene.frame_start=1;scene.frame_end=241;scene.render.fps=24;scene.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"source/fawn_rigged.blend"))
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:o.select_set(True)
bpy.context.view_layer.objects.active=meshes[0]
bpy.ops.object.join()
mesh=bpy.context.object;mesh.name="Fawn skinned mesh"
rig.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(OUT/"fawn_rigged.glb"),export_format="GLB",
 use_selection=True,export_animations=True,export_force_sampling=True,export_skins=True,export_yup=True,
 export_def_bones=True)
mesh.data.calc_loop_triangles()
report={"bones":len(bones),"bone_names":[b[0] for b in bones],
 "triangles":len(mesh.data.loop_triangles),"max_weight_sum_error":max_error,
 "max_weights_per_vertex":4,"animation":"Idle (10 seconds); runtime IK supplies gameplay motion",
 "generator":"tools/art/rig_organic_fawn.py","source":"source/fawn.blend",
 "rigged_source":"source/fawn_rigged.blend","glb":"fawn_rigged.glb"}
assert len(bones)==22 and report["triangles"]==json.loads((OUT/"model-info.json").read_text(encoding="utf-8"))["triangles"] and max_error<1e-5
(OUT/"rig-info.json").write_bytes((json.dumps(report,indent=2)+"\n").encode("utf-8"))
print("FAWN_RIGGED:",len(bones),"bones;",report["triangles"],"triangles; normalized weights.",flush=True)