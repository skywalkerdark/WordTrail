"""Bind organized user-supplied animals to WordTrail's anatomical runtime rigs.

Blender --background --python-exit-code 1 --python tools/art/build_imported_companions.py
Optional arguments after -- select companion IDs. Original textured surfaces are
preserved in each source/ directory, normalized to height 1, Blender -Y forward.
The GLB/source provenance records the uploaded file and its SHA256. No animal is
regenerated and the approved fox, bunny and rabbit are never modified.
"""
from pathlib import Path
import bpy, bmesh, numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree
import json, math, hashlib, sys

ROOT = Path(__file__).resolve().parents[2]
PROFILES = json.loads((Path(__file__).with_name('imported_companion_profiles.json')).read_text())
PROTECTED = ['assets/models/fox/bake3d-fox-animated.glb',
             'assets/models/companions/bunny/bunny.glb',
             'assets/models/companions/rabbit/rabbit.glb',
             'scripts/characters/fox_animator.gd']
protected = {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in PROTECTED}


def activate(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def align(points, plane):
    angle, cx, cy = plane
    a = math.radians(-angle)
    c, s = math.cos(a), math.sin(a)
    return (points-np.array([cx,cy,0])) @ np.array([[c,s,0],[-s,c,0],[0,0,1]]) + np.array([0,cy,0])


def fit_feet(coords, profile):
    # Four independent sole clusters keep the source's staggered standing pose.
    points = coords[coords[:,2] < profile.get('sole_band', .055)]
    points = points[np.abs(points[:,0]) < profile.get('foot_width_limit', .35)]
    seeds = np.array(profile['feet'])[:, :2]
    for _ in range(12):
        labels = np.argmin(((points[:,:2,None]-seeds.T[None,:,:])**2).sum(axis=1), axis=1)
        new = seeds.copy()
        for i in range(4):
            part = points[labels == i]
            if len(part) > 5:
                new[i] = (np.percentile(part[:,:2], 5, axis=0) + np.percentile(part[:,:2], 95, axis=0))*.5
        if np.max(np.abs(new-seeds)) < 1e-5: break
        seeds = new
    result = np.array(profile['feet'],dtype=float)
    result[:,:2] = seeds
    return result


def make_shadow_proxy(skin,rig,weights,names,height):
    # A sealed low-resolution volume follows the same skeleton. Hair cards and
    # LOD gaps never become light leaks through the animal's body shadow.
    proxy=bpy.data.objects.new('WolfShadowProxy',skin.data.copy())
    bpy.context.collection.objects.link(proxy);activate(proxy)
    remesh=proxy.modifiers.new('Sealed fur shadow envelope','REMESH')
    remesh.mode='VOXEL';remesh.voxel_size=.028*height;remesh.use_smooth_shade=True
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    if len(proxy.data.polygons)>6000:
        decimate=proxy.modifiers.new('Mobile shadow budget','DECIMATE');decimate.ratio=5000/len(proxy.data.polygons)
        bpy.ops.object.modifier_apply(modifier=decimate.name)
    bm=bmesh.new();bm.from_mesh(proxy.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges),'Shadow envelope must be watertight.'
    bm.to_mesh(proxy.data);bm.free()
    tree=KDTree(len(skin.data.vertices))
    for vertex in skin.data.vertices:tree.insert(vertex.co,vertex.index)
    tree.balance();groups=[proxy.vertex_groups.new(name=n) for n in names]
    for vertex in proxy.data.vertices:
        row=weights[tree.find(vertex.co)[1]]
        for j in np.flatnonzero(row>1e-7):groups[j].add([vertex.index],float(row[j]),'REPLACE')
    proxy.data.materials.clear();material=bpy.data.materials.new('Opaque shadow envelope');material.diffuse_color=(.2,.2,.2,1);proxy.data.materials.append(material)
    modifier=proxy.modifiers.new('Animated shadow binding','ARMATURE');modifier.object=rig;proxy.parent=rig
    return proxy


def build(key):
    if key == 'wolf':
        # Never overwrite the approved native wolf with the archived static rig.
        import runpy
        runpy.run_path(str(ROOT/'tools/art/build_fantasy_wolf.py'))['build']()
        return
    cfg = PROFILES[key]
    out = ROOT/'assets/models/companions'/key
    source = out/cfg.get('prepared_source', 'source/'+key+'_original.glb')
    provenance = json.loads((out/'source/provenance.json').read_text())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    skin = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
    skin.name = key.title()+' textured skin'
    activate(skin)
    # Only reduce the unusually dense wolf; all other source surfaces are retained.
    before = sum(len(p.vertices)-2 for p in skin.data.polygons)
    if before > 45000:
        modifier = skin.modifiers.new('Mobile silhouette-preserving reduction', 'DECIMATE')
        modifier.ratio = 35000/before
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    bm = bmesh.new(); bm.from_mesh(skin.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
    bm.to_mesh(skin.data); bm.free()
    coords = np.array([v.co[:] for v in skin.data.vertices])
    if 'alignment' in cfg:
        settings = cfg['alignment']
        head = smooth(*settings['neck_blend_y'], coords[:,1]) * smooth(.48,.65,coords[:,2])
        body = align(coords, settings['body'])
        face = align(coords, settings['head'])
        coords = body*(1-head[:,None]) + face*head[:,None]
    if 'centerline' in cfg:
        line=np.array(cfg['centerline']); y=coords[:,1]; correction=np.interp(y,line[:,0],line[:,1])
        # Cubic blending between measured torso slices avoids a crooked neck.
        for i in range(len(line)-1):
            mask=(y>=line[i,0])&(y<=line[i+1,0]);t=smooth(line[i,0],line[i+1,0],y[mask])
            correction[mask]=line[i,1]*(1-t)+line[i+1,1]*t
        coords[:,0]-=correction
    height = cfg['height']
    feet = np.array(cfg['feet']) if key == 'rat' else fit_feet(coords,cfg)
    for vertex, point in zip(skin.data.vertices, coords*height): vertex.co = point
    for material in skin.data.materials: material.use_backface_culling = False
    for face in skin.data.polygons: face.use_smooth = True
    skin.data.update()

    arm = bpy.data.armatures.new(key.title()+' anatomical skeleton')
    rig = bpy.data.objects.new(key.title()+'Rig', arm)
    bpy.context.collection.objects.link(rig); activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    def bone(name, head, tail, parent=None):
        b = arm.edit_bones.new(name)
        b.head = Vector(head)*height; b.tail = Vector(tail)*height
        if parent: b.parent = arm.edit_bones[parent]
        b.use_connect = False
    bone('root',(0,0,0),(0,0,.10))
    p = cfg['axis']
    for i, name in enumerate(['spine','chest','neck','head']):
        bone(name, p[i], p[i+1], ['root','spine','chest','neck'][i])
    bone('tail',*cfg['tail'],'spine')
    if 'tail_points' in cfg:
        for i in range(1,len(cfg['tail_points'])-1):
            bone('tail_%02d'%i,cfg['tail_points'][i],cfg['tail_points'][i+1],'tail' if i==1 else 'tail_%02d'%(i-1))
    for side, sign in [('L',1),('R',-1)]:
        ear = cfg['ear']
        points = [(sign*v[0],v[1],v[2]) for v in ear]
        bone('ear_base.'+side, points[0], points[1], 'head')
        bone('ear_tip.'+side, points[1], points[2], 'ear_base.'+side)
        for front, index in [(True,0),(False,2)]:
            upper, knee = cfg['front' if front else 'hind']
            upper = [sign*upper[0],upper[1],upper[2]]
            knee = [sign*knee[0],knee[1],knee[2]]
            foot = feet[index+(0 if sign==1 else 1)].tolist()
            # Use the measured paw's lateral position at the knee as well.
            knee[0] = foot[0]
            names = [('front_upper.' if front else 'hind_thigh.')+side,
                     ('front_shin.' if front else 'hind_shin.')+side,
                     ('front_foot.' if front else 'hind_foot.')+side]
            bone(names[0],upper,knee,'chest' if front else 'spine')
            bone(names[1],knee,foot,names[0])
            toe = [foot[0],foot[1]-cfg.get('toe_length',.05),max(.008,foot[2]-.02)]
            bone(names[2],foot,toe,names[1])
    bpy.ops.object.mode_set(mode='OBJECT')
    arm.bones['root'].use_deform = False
    activate(skin);rig.select_set(True);bpy.context.view_layer.objects.active=rig
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    arm.bones['root'].use_deform = True
    if not any(m.type=='ARMATURE' for m in skin.modifiers):
        mod=skin.modifiers.new('Anatomical binding','ARMATURE');mod.object=rig;skin.parent=rig
    names=[b.name for b in arm.bones];indices={n:i for i,n in enumerate(names)}
    weights=np.zeros((len(coords),len(names)))
    # Heat binding is corrected at tiny hooves, face, horns and ears; vertices on
    # disconnected fur tufts fall back to their closest anatomical bone segment.
    starts=np.array([tuple(b.head_local/height) for b in arm.bones])
    ends=np.array([tuple(b.tail_local/height) for b in arm.bones]);segments=ends-starts
    head_y,head_z=cfg['head_mask']
    for v in skin.data.vertices:
        x,y,z=point=coords[v.index];row=weights[v.index]
        for g in v.groups:
            name=skin.vertex_groups[g.group].name
            if name in indices: row[indices[name]]=g.weight
        if row.sum()<1e-8:
            t=np.clip(((point-starts)*segments).sum(axis=1)/(segments**2).sum(axis=1),0,1)
            d=np.linalg.norm(starts+t[:,None]*segments-point,axis=1);d[indices['root']]=100
            closest=np.argsort(d)[:3];row[closest]=1/np.maximum(d[closest],.005)**4
            row/=row.sum()
        if 'torso_binding' in cfg:
            torso=cfg['torso_binding']
            # Heat binding can assign the thin underside to both moving legs.
            # Keep the belly on spine/chest, feathering into shoulder and hip.
            mask=float(smooth(*torso['front_blend'],y)*(1-smooth(*torso['rear_blend'],y))*smooth(*torso['lower_blend'],z))
            chest=float(1-smooth(*torso['chest_blend'],y))
            row*=1-mask
            row[indices['spine']]+=mask*(1-chest)
            row[indices['chest']]+=mask*chest
        head=float(smooth(head_y[0],head_y[1],y)*smooth(head_z[0],head_z[1],z))
        if key=='stag':head=max(head,float(smooth(.63,.72,z)))
        if key=='mouflon':head=max(head,float(smooth(-.16,-.25,y)*smooth(.68,.76,z)))
        row*=1-head;row[indices['head']]+=head
        side='L' if x>=0 else 'R'
        ear=cfg['ear'];base=np.array(ear[0]);tip=np.array(ear[2]);base[0]*=1 if x>=0 else -1;tip[0]*=1 if x>=0 else -1
        # Restrict ears in all three axes: antlers/mane remain attached to the head.
        ear_radius=np.array(cfg.get('ear_radius',[.09,.10,.16]))
        center=(base+tip)*.5
        ellipsoid=np.linalg.norm((point-center)/ear_radius)
        ear_weight=float(1-smooth(.65,1.25,ellipsoid))*float(smooth(base[2]-.015,base[2]+.04,z))
        if ear_weight:
            fraction=float(smooth(.25,.85,np.dot(point-base,tip-base)/np.dot(tip-base,tip-base)))
            row*=1-ear_weight;row[indices['ear_base.'+side]]+=ear_weight*(1-fraction);row[indices['ear_tip.'+side]]+=ear_weight*fraction
        is_tail=False
        if 'tail_points' in cfg:
            chain=np.array(cfg['tail_points']);vectors=chain[1:]-chain[:-1];lengths=np.linalg.norm(vectors,axis=1);arc=np.r_[0,np.cumsum(lengths)];centers=(arc[:-1]+arc[1:])*.5
            fractions=np.clip(((point-chain[:-1])*vectors).sum(axis=1)/(vectors**2).sum(axis=1),0,1)
            distances=np.linalg.norm(chain[:-1]+fractions[:,None]*vectors-point,axis=1);segment=int(np.argmin(distances))
            is_tail=y>.48 and distances[segment]<.12
            if is_tail:
                along=arc[segment]+fractions[segment]*lengths[segment];mask=float(smooth(0,.08,along));row*=1-mask
                k=int(np.searchsorted(centers,along));a=max(0,k-1);b=min(k,len(centers)-1)
                fraction=float(np.clip((along-centers[a])/max(centers[b]-centers[a],1e-6),0,1)) if a!=b else 0
                for index,value in [(a,1-fraction),(b,fraction)]:row[indices['tail' if index==0 else 'tail_%02d'%index]]+=mask*value
        if not is_tail:
            sole=float(1-smooth(.035,.075,z))
            if sole:
                foot_index=int(np.argmin(np.linalg.norm(feet[:,:2]-point[:2],axis=1)))
                name=('front_foot.' if foot_index<2 else 'hind_foot.')+('L' if foot_index%2==0 else 'R')
                row*=1-sole;row[indices[name]]+=sole
        keep=np.argsort(row)[-4:];discard=np.ones(len(row),dtype=bool);discard[keep]=False;row[discard]=0;row/=row.sum()
    for group in list(skin.vertex_groups):skin.vertex_groups.remove(group)
    groups=[skin.vertex_groups.new(name=n) for n in names]
    for i,row in enumerate(weights):
        for j in np.flatnonzero(row>1e-7):groups[j].add([i],float(row[j]),'REPLACE')
    proxy=None
    if key=='wolf':
        proxy=make_shadow_proxy(skin,rig,weights,names,height)
    rig.show_in_front=True
    for image in bpy.data.images:
        if image.name!='Render Result': image.pack()
    rig.animation_data_create();rig.animation_data.action=bpy.data.actions.new('Idle')
    for b in rig.pose.bones:
        b.rotation_mode='QUATERNION';b.rotation_quaternion=(1,0,0,0)
        for frame in (1,25):b.keyframe_insert(data_path='rotation_quaternion',frame=frame)
    scene=bpy.context.scene;scene.frame_start=1;scene.frame_end=25;scene.render.fps=24;scene.frame_set(1)
    activate(skin);rig.select_set(True)
    if proxy:proxy.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'source'/(key+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(out/(key+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_skins=True,export_animations=True,export_force_sampling=True,export_def_bones=True)
    skin.data.calc_loop_triangles()
    nose=cfg['nose'];nose_godot=[nose[0]*height,nose[2]*height,-nose[1]*height]
    report={'id':key,'generation':'rigged_user_import','source':source.relative_to(out).as_posix(),
            'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'upload':provenance['upload'],
            'upload_glb_sha256':provenance['sha256'],'credit':provenance['credit'],
            'generator':'tools/art/build_imported_companions.py','triangles_original':before,
            'triangles':len(skin.data.loop_triangles),'bones':names,'max_weights_per_vertex':4,
            'weight_sum_error':float(np.max(np.abs(weights.sum(axis=1)-1))),
            'dimensions_blender_metres':list(skin.dimensions),'nose_reference_godot':nose_godot,
            'feet_blender_normalized':feet.tolist(),'alignment':cfg.get('alignment',{}),'centerline':cfg.get('centerline',[]),
            'tail_segments':len(cfg.get('tail_points',[]))-1 if 'tail_points' in cfg else 1,
            'torso_binding':cfg.get('torso_binding',{}),
            'textures':provenance['textures'],'animation':'Neutral Idle; anatomical runtime IK for gameplay.'}
    assert len(names)==(29 if key=='rat' else 22) and report['triangles']<=45000 and report['weight_sum_error']<1e-5
    if proxy:
        proxy.data.calc_loop_triangles();report['shadow_proxy']={'triangles':len(proxy.data.loop_triangles),'watertight':True,'rendering':'Shadow-only closed skinned envelope; visible fur casts no shadow.'}
    (out/'model-info.json').write_bytes((json.dumps(report,indent=2)+'\n').encode('utf-8'))
    print('IMPORTED_COMPANION_OK '+key+' '+json.dumps({'triangles':report['triangles'],'feet':feet.tolist()}),flush=True)

requested=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else list(PROFILES)
for key in requested:build(key)
assert protected=={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in PROTECTED}