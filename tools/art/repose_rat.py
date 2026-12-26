"""Repose the existing textured rat onto four paws without replacing its surface.

Run with Blender --background --python-exit-code 1 --python tools/art/repose_rat.py,
then build_imported_companions.py -- rat. The seated reference is immutable; the
current rat.blend is output and must never be used as the reposing input.
"""
from pathlib import Path
import bpy, numpy as np, json
from mathutils import Matrix,Vector
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'assets/models/companions/rat'
REFERENCE=OUT/'source/rat_seated_reference.blend'
if not REFERENCE.exists():
 raise FileNotFoundError('The immutable seated reference is required: '+str(REFERENCE))
CFG=json.loads((ROOT/'tools/art/imported_companion_profiles.json').read_text())['rat']
bpy.ops.wm.open_mainfile(filepath=str(REFERENCE))
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
skin=next(o for o in bpy.context.scene.objects if o.type=='MESH')
rig.animation_data_clear()
for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
SCALE=1.1
points=np.array([v.co[: ] for v in skin.data.vertices])/SCALE
source_tail=np.array(CFG['tail_source_points'],dtype=float)
target_tail=np.array(CFG['tail_points'],dtype=float)
# Fit the traced tail centreline to the existing thin surface, retaining its UVs.
for i in range(len(source_tail)):
 near=points[(np.linalg.norm(points[:,:2]-source_tail[i,:2],axis=1)<(.065 if i==0 else .045))&(points[:,2]<.18)]
 if len(near)>8:source_tail[i]=(near.min(axis=0)+near.max(axis=0))*.5
source_tail[-1]=np.array(CFG['tail_source_points'][-1])
# Add a real serial tail chain to the seated reference before changing its pose.
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig;bpy.ops.object.mode_set(mode='EDIT')
for i in range(len(source_tail)-1):
 name='tail' if i==0 else 'tail_%02d'%i
 b=rig.data.edit_bones.get(name) or rig.data.edit_bones.new(name)
 b.head=Vector(source_tail[i])*SCALE;b.tail=Vector(source_tail[i+1])*SCALE
 b.parent=rig.data.edit_bones['spine' if i==0 else ('tail' if i==1 else 'tail_%02d'%(i-1))]
 b.use_connect=False
# The original heat rig's hind ankles were in front of the actual soles.
# Fit them to the existing paw surface before using them as reposing anchors.
for side,sign in [('L',1),('R',-1)]:
 knee=Vector((sign*.18,.20,.16))*SCALE
 ankle=Vector((sign*.17,.22,.065))*SCALE
 rig.data.edit_bones['hind_thigh.'+side].tail=knee
 rig.data.edit_bones['hind_shin.'+side].head=knee
 rig.data.edit_bones['hind_shin.'+side].tail=ankle
 rig.data.edit_bones['hind_foot.'+side].head=ankle
 rig.data.edit_bones['hind_foot.'+side].tail=Vector((sign*.17,.12,.04))*SCALE
bpy.ops.object.mode_set(mode='OBJECT')
names=[b.name for b in rig.data.bones];indices={n:i for i,n in enumerate(names)}
weights=np.zeros((len(points),len(names)))
for v in skin.data.vertices:
 for g in v.groups:
  name=skin.vertex_groups[g.group].name
  if name in indices:weights[v.index,indices[name]]=g.weight
tail_vertices=[]
# Tail vertices form a thin branch near the floor, well clear of the old feet.
segments=source_tail[1:]-source_tail[:-1];lengths=np.linalg.norm(segments,axis=1);arc=np.r_[0,np.cumsum(lengths)];centers=(arc[:-1]+arc[1:])*.5
for i,p in enumerate(points):
 t=np.clip(((p-source_tail[:-1])*segments).sum(axis=1)/(segments**2).sum(axis=1),0,1)
 distances=np.linalg.norm(source_tail[:-1]+t[:,None]*segments-p,axis=1);nearest=int(np.argmin(distances));along=arc[nearest]+t[nearest]*lengths[nearest]
 tail=(p[2]<.12 and (p[0]>.22 or p[1]>.46) and distances[nearest]<.13)
 row=weights[i]
 # The seated rig did not plant its hands. Make the existing finger/sole skin
 # follow its own foot before changing pose, rather than the belly or upper leg.
 if not tail and abs(p[0])>.075 and abs(p[0])<.30:
  side='L' if p[0]>0 else 'R'
  hind=p[2]<.22 and -.10<p[1]<.40
  front=.20<p[2]<.34 and p[1]<-.065
  if hind or front:
   blend=1.0 if front else float(np.clip((.22-p[2])/.155,0,1))
   blend=blend*blend*(3-2*blend)
   if hind and not front:
    edge=float(np.clip((.40-p[1])/.15,0,1));blend*=edge*edge*(3-2*edge)
   row*=1-blend
   row[indices[('front_foot.' if front else 'hind_foot.')+side]]+=blend
 # Preserve the connected muzzle as the head lowers; feather into the throat.
 face=float(np.clip((-.20-p[1])/.12,0,1));face=face*face*(3-2*face)
 high=float(np.clip((p[2]-.50)/.15,0,1));high=high*high*(3-2*high)
 face*=high;row*=1-face;row[indices['head']]+=face
 old=row[indices['tail']];row[indices['tail']]=0;row[indices['spine']]+=old
 if tail:
  tail_vertices.append((i,nearest,float(t[nearest]),float(along)))
  blend=float(np.clip(along/.08,0,1));blend=blend*blend*(3-2*blend);row*=1-blend
  k=int(np.searchsorted(centers,along));a=max(0,k-1);b=min(k,len(centers)-1)
  fraction=float(np.clip((along-centers[a])/max(centers[b]-centers[a],1e-6),0,1)) if a!=b else 0
  for index,value in [(a,1-fraction),(b,fraction)]:row[indices['tail' if index==0 else 'tail_%02d'%index]]+=blend*value
 row/=row.sum()
for group in list(skin.vertex_groups):skin.vertex_groups.remove(group)
groups=[skin.vertex_groups.new(name=n) for n in names]
for i,row in enumerate(weights):
 for j in np.flatnonzero(row>1e-7):groups[j].add([i],float(row[j]),'REPLACE')
# Global anatomical targets lower and lengthen the same torso into a quadruped.
targets={}
axis=CFG['axis']
for i,name in enumerate(['spine','chest','neck','head']):targets[name]=(axis[i],axis[i+1])
targets['root']=([0,0,0],[0,0,.1])
head_old=rig.data.bones['head'].matrix_local.copy();head_new=Vector(axis[3])*SCALE
head_shift=head_new-head_old.translation
for side,sign in [('L',1),('R',-1)]:
 for suffix in ['ear_base.','ear_tip.']:
  b=rig.data.bones[suffix+side];targets[suffix+side]=((b.head_local+head_shift)/SCALE,(b.tail_local+head_shift)/SCALE)
 for front,index in [(True,0),(False,2)]:
  a,b=CFG['front' if front else 'hind'];a=[sign*a[0],a[1],a[2]];b=[sign*b[0],b[1],b[2]];foot=CFG['feet'][index+(0 if sign==1 else 1)]
  upper=('front_upper.' if front else 'hind_thigh.')+side;shin=('front_shin.' if front else 'hind_shin.')+side;toe=('front_foot.' if front else 'hind_foot.')+side
  targets[upper]=(a,b);targets[shin]=(b,foot)
  targets[toe]=(foot,[foot[0],foot[1]-.05,foot[2]+(.025 if front else -.02)])
for i in range(len(target_tail)-1):targets['tail' if i==0 else 'tail_%02d'%i]=(target_tail[i],target_tail[i+1])
for bone in rig.pose.bones:
 a,b=map(lambda p:Vector(p)*SCALE,targets[bone.name]);rest=bone.bone;old_direction=rest.tail_local-rest.head_local;direction=b-a
 rotation=old_direction.rotation_difference(direction)
 basis=rotation.to_matrix().to_4x4()@rest.matrix_local.copy();basis.translation=a
 # Scale along the bone's local length, keeping the original surface volume.
 basis=basis@Matrix.Diagonal((1,direction.length/old_direction.length,1,1))
 bone.matrix=basis
 bpy.context.view_layer.update()
modifier=next(m for m in skin.modifiers if m.type=='ARMATURE');modifier.use_deform_preserve_volume=True
bpy.ops.object.select_all(action='DESELECT');skin.select_set(True);bpy.context.view_layer.objects.active=skin
bpy.ops.object.modifier_apply(modifier=modifier.name)
# Re-bend the original tail as a continuous tube. Direct transported frames
# preserve its cross-section; armature scale/shear must not split the thin tip.
source_tangent=segments/lengths[:,None]
target_segments=target_tail[1:]-target_tail[:-1]
target_tangent=target_segments/np.linalg.norm(target_segments,axis=1)[:,None]
for index,segment,fraction,along in tail_vertices:
    p=points[index];source_at=source_tail[segment]*(1-fraction)+source_tail[segment+1]*fraction
    target_at=target_tail[segment]*(1-fraction)+target_tail[segment+1]*fraction
    tangent=source_tangent[segment];side=np.array([-tangent[1],tangent[0],0]);side/=np.linalg.norm(side)
    next_direction=target_tangent[segment];next_side=np.array([-next_direction[1],next_direction[0],0]);next_side/=np.linalg.norm(next_side)
    radial=p-source_at
    posed=target_at+next_side*np.dot(radial,side)+np.array([0,0,radial[2]])
    blend=float(np.clip(along/.08,0,1));blend=blend*blend*(3-2*blend)
    skin.data.vertices[index].co=skin.data.vertices[index].co*(1-blend)+Vector(posed)*SCALE*blend
skin.parent=None;skin.matrix_world=Matrix.Identity(4)
for vertex in skin.data.vertices:vertex.co/=SCALE
for group in list(skin.vertex_groups):skin.vertex_groups.remove(group)
bpy.data.objects.remove(rig,do_unlink=True)
skin.name='Rat quadruped reposed original surface'
for image in bpy.data.images:
 if image.name!='Render Result':image.pack()
bpy.ops.export_scene.gltf(filepath=str(OUT/'source/rat_quadruped_base.glb'),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_skins=False)
report={'original_surface':'rat_original.glb','seated_reference':'rat_seated_reference.blend','posed_surface':'rat_quadruped_base.glb','method':'Dual-quaternion anatomical reposing of the existing textured mesh; eight articulated tail sections.','source_tail':source_tail.tolist(),'target_tail':target_tail.tolist(),'vertices':len(skin.data.vertices)}
(OUT/'source/repose-info.json').write_bytes((json.dumps(report,indent=2)+'\n').encode())
print('RAT_QUADRUPED_BASE_OK',flush=True)