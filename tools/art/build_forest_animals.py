"""Build eight original, rigged WordTrail animals with Blender 5.3.

Run: blender --background --python tools/art/build_forest_animals.py
Optional: -- fawn squirrel capybara wolf bear_cub monkey panda jaguar
No external models, textures, or Python packages are used.
"""
from pathlib import Path
from math import sin, cos, pi, radians, sqrt
import bpy
from mathutils import Vector
import json
import struct
import zlib
import sys

ROOT = Path(__file__).resolve().parents[2]
IDS = ('fawn', 'squirrel', 'capybara', 'wolf', 'bear_cub', 'monkey', 'panda', 'jaguar')
WORK = ROOT / '.godot/art-source/forest-animals'
WORK.mkdir(parents=True, exist_ok=True)
ZERO = (0, 0, 0)


def png(path, kind, base):
    """Small original UV coat atlas, also embedded in the exported GLB."""
    w, h = 1024, 512
    rows = bytearray()
    background = tuple(int(base[i:i+2], 16) for i in (0, 2, 4))
    for y in range(h):
        rows.append(0)
        v = y/h
        for x in range(w):
            u = x/w
            xx = u*10 + .13*sin(v*31)
            yy = v*6 + .10*sin(u*44)
            cx, cy = xx % 1 - .5, yy % 1 - .5
            angle_warp = .027*sin(cx*21 + cy*17)
            radius = sqrt(cx*cx + cy*cy) + angle_warp
            colour = background
            if kind == 'fawn':
                if .20 < v < .80 and radius < .145:
                    colour = (255, 235, 192)
            else:
                # Broken organic rosettes, with small dark centre markings.
                if .205 < radius < .285 and not (cx > .08 and cy > .12):
                    colour = (67, 45, 30)
                elif radius < .20:
                    colour = (186, 116, 46)
                if (cx+.055)**2 + (cy-.035)**2 < .002:
                    colour = (67, 45, 30)
            rows.extend(colour)
    def chunk(tag, data):
        return struct.pack('>I', len(data))+tag+data+struct.pack('>I', zlib.crc32(tag+data)&0xffffffff)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR', struct.pack('>2I5B',w,h,8,2,0,0,0))
                     +chunk(b'IDAT',zlib.compress(rows,9))+chunk(b'IEND',b''))


class Animal:
    def __init__(self, name, colour, cream='f8e9cc'):
        bpy.ops.object.select_all(action='SELECT')
        bpy.ops.object.delete(use_global=False)
        self.name = name
        self.out = ROOT / 'assets/models' / name
        self.out.mkdir(parents=True, exist_ok=True)
        self.meshes = []
        self.bones = []
        self.mats = {}
        self.fur = self.mat('Fur', colour)
        self.cream = self.mat('Cream', cream)
        self.dark = self.mat('Cocoa details', '3c2a26')
        self.black = self.mat('Soft charcoal', '252a2a')
        self.pink = self.mat('Inner ears', 'd89b92')
        self.nose = self.mat('Nose', '513a36', .42)
        self.eye = self.mat('Eye', '1c1716', .24)
        self.iris = self.mat('Hazel iris', '9c6631', .3)
        self.glint = self.mat('Eye glints', 'fff8e8', .18)

    def mat(self, name, colour, rough=.72):
        if name in self.mats:
            return self.mats[name]
        rgb = [int(colour[i:i+2],16)/255 for i in (0,2,4)]
        rgb = [c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in rgb]
        mat = bpy.data.materials.new(self.name+' - '+name)
        # Blender creates a default shader; keep exactly one exportable surface.
        mat.node_tree.nodes.clear()
        shader = mat.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        output = mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
        mat.node_tree.links.new(shader.outputs['BSDF'],output.inputs['Surface'])
        shader.inputs['Base Color'].default_value = (*rgb,1)
        shader.inputs['Roughness'].default_value = rough
        mat.diffuse_color = (*rgb,1)
        self.mats[name] = mat
        return mat

    def coat(self, kind, colour):
        path = self.out / 'coat.png'
        png(path,kind,colour)
        mat = self.mat('Patterned coat',colour)
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(path),check_existing=False)
        shader = next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        mat.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
        return mat

    def bind(self, obj, bone):
        obj.vertex_groups.new(name=bone).add(list(range(len(obj.data.vertices))),1,'REPLACE')
        self.meshes.append(obj)
        return obj

    def sphere(self, name, at, scale, mat=None, bone='spine', rot=ZERO, seg=24, rings=16):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,location=at)
        obj = bpy.context.object
        obj.name = name
        obj.scale = scale
        obj.rotation_euler = rot
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        obj.data.materials.append(mat or self.fur)
        for face in obj.data.polygons:
            face.use_smooth = True
        return self.bind(obj,bone)

    def capsule(self, name, a, b, radius, mat=None, bone='spine', width=None):
        a,b = Vector(a),Vector(b)
        obj = self.sphere(name,(a+b)*.5,(width or radius,radius,(b-a).length*.5+radius*.35),mat,bone)
        obj.rotation_mode = 'QUATERNION'
        obj.rotation_quaternion = Vector((0,0,1)).rotation_difference((b-a).normalized())
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=False)
        return obj

    def curve(self,name,coords,radius,mat=None,bone='head',radii=None,resolution=5):
        curve = bpy.data.curves.new(name,'CURVE')
        curve.dimensions='3D'
        curve.resolution_u=resolution
        curve.bevel_depth=radius
        curve.bevel_resolution=3
        spline=curve.splines.new('BEZIER')
        spline.bezier_points.add(len(coords)-1)
        for i,(point,co) in enumerate(zip(spline.bezier_points,coords)):
            point.co=co
            point.handle_left_type=point.handle_right_type='AUTO'
            if radii:
                point.radius=radii[i]
        obj=bpy.data.objects.new(name,curve)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(mat or self.fur)
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.convert(target='MESH')
        return self.bind(bpy.context.object,bone)

    def bone(self,name,a,b,parent=None):
        self.bones.append((name,a,b,parent))

    def rig_body(self,hip,chest,head,ear_left,ear_tip,tail_start,tail_end):
        self.bone('root',(0,0,0),(0,0,.2))
        self.bone('spine',hip,chest,'root')
        self.bone('chest',chest,head,'spine')
        self.bone('head',head,(head[0],head[1]-.16,head[2]+.13),'chest')
        self.bone('tail',tail_start,tail_end,'spine')
        for side in [-1,1]:
            s='L' if side==1 else 'R'
            a=(side*ear_left[0],ear_left[1],ear_left[2])
            b=(side*ear_tip[0],ear_tip[1],ear_tip[2])
            mid=Vector(a).lerp(Vector(b),.55)
            self.bone('ear_base.'+s,a,mid,'head')
            self.bone('ear_tip.'+s,mid,b,'ear_base.'+s)

    def ears_round(self,x,y,z,radius,inner=None):
        for side in [-1,1]:
            s='L' if side==1 else 'R'
            self.sphere('Round ear '+s,(side*x,y,z),(radius,.055,radius),bone='ear_base.'+s)
            self.sphere('Ear inset '+s,(side*x,y-.047,z),(radius*.65,.018,radius*.65),inner or self.pink,'ear_base.'+s)

    def ears_pointed(self,x,y,z,width,height,spread=.25,inner=None):
        for side in [-1,1]:
            s='L' if side==1 else 'R'
            # A tapered leaf surface with a rounded base, no sharp pyramid edges.
            obj=self.sphere('Pointed ear '+s,(side*x,y,z),(width,.055,height),bone='ear_base.'+s,
                            rot=(0,side*spread,0))
            self.sphere('Ear inset '+s,(side*x,y-.048,z),(width*.64,.017,height*.77),inner or self.pink,
                        'ear_base.'+s,rot=(0,side*spread,0))

    def eyes(self,x,y,z,size=.082,angle=22,patch=None):
        for side in [-1,1]:
            s='L' if side==1 else 'R'
            rotation=(0,0,side*radians(angle))
            forward=Vector((side*sin(radians(angle)),-cos(radians(angle)),0))
            centre=Vector((side*x,y,z))
            if patch:
                self.sphere('Eye patch '+s,centre-forward*.020,(size*1.55,.027,size*1.75),patch,'head',rotation)
            self.sphere('Eye '+s,centre,(size,.026,size*1.12),self.eye,'head',rotation)
            self.sphere('Iris '+s,centre+forward*.022,(size*.60,.008,size*.79),self.iris,'head',rotation)
            self.sphere('Pupil '+s,centre+forward*.029,(size*.39,.004,size*.64),self.eye,'head',rotation)
            self.sphere('Glint '+s,centre+forward*.035+Vector((-.012,0,.027)),(size*.16,.004,size*.22),self.glint,'head',rotation,seg=16,rings=10)
            self.sphere('Tiny glint '+s,centre+forward*.035+Vector((.018,0,-.021)),(size*.07,.003,size*.09),self.glint,'head',rotation,seg=12,rings=8)

    def smile(self,y,z,width=.06):
        self.curve('Smile',[(-width,y+.009,z+.006),(0,y,z-.009),(width,y+.009,z+.006)],.0035,self.dark)

    def legs(self,front,hind,radius=.065,paw=None,foot_length=.105,haunch=False):
        for is_front,data in [(True,front),(False,hind)]:
            for side in [-1,1]:
                s='L' if side==1 else 'R'
                prefix='front' if is_front else 'hind'
                a,b,c=[(side*p[0],p[1],p[2]) for p in data]
                upper=('front_upper.' if is_front else 'hind_thigh.')+s
                lower=prefix+'_shin.'+s
                foot=prefix+'_foot.'+s
                self.bone(upper,a,b,'chest' if is_front else 'spine')
                self.bone(lower,b,c,upper)
                self.bone(foot,c,(c[0],c[1]-.11,.055),lower)
                self.capsule(prefix+' upper '+s,a,b,radius,bone=upper,width=radius*(1.35 if haunch and not is_front else 1))
                self.capsule(prefix+' shin '+s,b,c,radius*.80,bone=lower)
                self.sphere(prefix+' paw '+s,(c[0],c[1]-.025,.065),(radius*1.16,foot_length,.065),paw or self.fur,foot)

    def finish(self):
        arm=bpy.data.armatures.new(self.name+' skeleton')
        rig=bpy.data.objects.new('AnimalRig',arm)
        bpy.context.collection.objects.link(rig)
        bpy.ops.object.select_all(action='DESELECT')
        rig.select_set(True)
        bpy.context.view_layer.objects.active=rig
        bpy.ops.object.mode_set(mode='EDIT')
        for name,a,b,parent in self.bones:
            bone=arm.edit_bones.new(name)
            bone.head=a
            bone.tail=b
            if parent:
                bone.parent=arm.edit_bones[parent]
        bpy.ops.object.mode_set(mode='OBJECT')
        for obj in self.meshes:
            mod=obj.modifiers.new('Skin','ARMATURE')
            mod.object=rig
            obj.parent=rig
        bpy.ops.object.select_all(action='DESELECT')
        for obj in self.meshes:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=self.meshes[0]
        bpy.ops.object.join()
        mesh=bpy.context.object
        mesh.name=self.name+' mesh'
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        rig.animation_data_create()
        rig.animation_data.action=bpy.data.actions.new('Idle')
        for frame in range(1,242,10):
            t=(frame-1)/24
            phase=t*2*pi/10
            for name in ['head','tail','ear_base.L','ear_base.R','ear_tip.L','ear_tip.R']:
                bone=rig.pose.bones[name]
                bone.rotation_mode='XYZ'
                if name=='head':
                    bone.rotation_euler=(radians(1.4)*sin(phase),0,radians(3)*sin(phase))
                elif name=='tail':
                    bone.rotation_euler=(0,0,radians(3)*sin(phase*2))
                else:
                    offset=.35 if name.endswith('R') else 0
                    twitch=max(0,1-abs(t-(4.1+offset))/.55)
                    bone.rotation_euler=(radians(8 if 'base' in name else -4)*twitch,0,0)
                bone.keyframe_insert(data_path='rotation_euler',frame=frame,group=name.split('.')[0])
        scene=bpy.context.scene
        scene.frame_start=1
        scene.frame_end=241
        scene.render.fps=24
        scene.frame_set(1)
        bpy.ops.object.select_all(action='DESELECT')
        rig.select_set(True)
        mesh.select_set(True)
        bpy.context.view_layer.objects.active=rig
        bpy.ops.wm.save_as_mainfile(filepath=str(WORK/(self.name+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(self.out/(self.name+'.glb')),export_format='GLB',use_selection=True,
                                  export_yup=True,export_skins=True,export_animations=True,export_force_sampling=True)
        report={'id':self.name,'triangles':sum(len(f.vertices)-2 for f in mesh.data.polygons),
                'vertices':len(mesh.data.vertices),'bones':len(arm.bones),'materials':len(mesh.data.materials),
                'dimensions_blender_metres':[round(v,3) for v in mesh.dimensions],
                'animation':'Idle, approximately 10 seconds at 24 FPS',
                'textures_embedded':True,'generator':'Blender '+bpy.app.version_string}
        (self.out/'model-info.json').write_bytes((json.dumps(report,indent=2)+'\n').encode('utf-8'))
        print('ANIMAL_EXPORT_OK '+json.dumps(report),flush=True)


def fawn():
    a=Animal('fawn','b77c4a')
    coat=a.coat('fawn','b77c4a')
    a.sphere('Spotted torso',(0,.16,.72),(.235,.44,.27),coat)
    a.sphere('Chest',(0,-.15,.77),(.195,.24,.28))
    a.capsule('Graceful neck',(0,-.24,.81),(0,-.38,1.16),.135,bone='chest')
    a.sphere('Cream throat',(0,-.403,1.00),(.091,.044,.18),a.cream,'chest',(radians(-18),0,0))
    a.sphere('Head',(0,-.45,1.26),(.224,.215,.23),bone='head')
    a.sphere('Muzzle',(0,-.64,1.16),(.128,.18,.103),a.cream,'head')
    a.sphere('Nose',(0,-.800,1.191),(.075,.030,.046),a.nose,'head')
    a.ears_pointed(.235,-.405,1.49,.092,.19,.65)
    a.eyes(.164,-.588,1.302,.072,30)
    a.smile(-.794,1.12,.052)
    a.sphere('Short cream tail',(0,.575,.80),(.07,.14,.075),a.cream,'tail',(radians(-30),0,0))
    a.rig_body((0,.28,.70),(0,-.18,.82),(0,-.36,1.12),(.16,-.40,1.37),(.32,-.40,1.66),(0,.52,.78),(0,.68,.83))
    a.legs([(.145,-.20,.70),(.145,-.23,.36),(.145,-.26,.09)],
           [(.145,.39,.68),(.15,.43,.36),(.15,.32,.09)],.037,a.dark,.065)
    a.finish()


def squirrel():
    a=Animal('squirrel','bd6638')
    a.sphere('Pear body',(0,.10,.43),(.25,.30,.32))
    a.sphere('Cream belly',(0,-.17,.42),(.166,.07,.235),a.cream,'chest')
    a.sphere('Round head',(0,-.265,.825),(.24,.214,.235),bone='head')
    for side in [-1,1]:
        a.sphere('Cream cheek',(side*.07,-.442,.751),(.102,.072,.072),a.cream,'head')
    a.sphere('Nose',(0,-.512,.793),(.043,.025,.030),a.nose,'head')
    a.eyes(.156,-.416,.865,.075,27)
    a.smile(-.504,.728,.055)
    a.ears_pointed(.17,-.235,1.028,.069,.135,.25)
    for side in [-1,1]:
        a.capsule('Ear tuft',(side*.185,-.23,1.11),(side*.21,-.21,1.21),.026,bone='ear_tip.'+('L' if side==1 else 'R'))
    # A large, softly tapered S-shaped brush, held behind the back.
    a.curve('Fluffy curled tail',[(0,.32,.36),(0,.62,.55),(0,.69,.96),(0,.58,1.29),(0,.36,1.31),(0,.30,1.13)],
            .145,bone='tail',radii=[.55,1.1,1.35,1.15,.70,.12],resolution=8)
    a.rig_body((0,.12,.43),(0,-.12,.54),(0,-.24,.71),(.15,-.23,.97),(.21,-.21,1.20),(0,.29,.38),(0,.55,.63))
    a.legs([(.17,-.12,.49),(.18,-.24,.30),(.18,-.30,.08)],
           [(.19,.19,.35),(.21,.23,.19),(.21,.09,.08)],.055,a.fur,.12,True)
    a.finish()


def capybara():
    a=Animal('capybara','9d7857','d9bd92')
    a.sphere('Barrel body',(0,.11,.48),(.35,.53,.33))
    a.sphere('Wide blocky head',(0,-.43,.73),(.30,.34,.245),bone='head')
    a.sphere('Blunt muzzle',(0,-.661,.673),(.271,.194,.17),bone='head')
    a.sphere('Nose bridge',(0,-.815,.704),(.18,.028,.072),a.mat('Muzzle shade','896348'),'head')
    for side in [-1,1]:
        a.sphere('Nostril',(side*.092,-.845,.723),(.019,.008,.012),a.dark,'head',seg=16,rings=10)
    a.ears_round(.228,-.38,.934,.078,a.mat('Ear brown','79553f'))
    a.eyes(.241,-.626,.808,.050,38)
    a.smile(-.839,.603,.12)
    a.rig_body((0,.28,.46),(0,-.17,.58),(0,-.36,.70),(.20,-.38,.88),(.25,-.38,1.02),(0,.55,.46),(0,.64,.46))
    a.legs([(.245,-.24,.42),(.245,-.27,.24),(.245,-.28,.08)],
           [(.245,.40,.42),(.255,.41,.24),(.255,.31,.08)],.086,a.mat('Paws','856246'),.12)
    a.finish()


def wolf():
    a=Animal('wolf','89969c','eceddf')
    a.sphere('Torso',(0,.13,.66),(.26,.46,.26))
    a.sphere('Shoulder ruff',(0,-.19,.73),(.29,.27,.34),bone='chest')
    a.sphere('Cream chest',(0,-.393,.65),(.185,.055,.22),a.cream,'chest')
    a.sphere('Head',(0,-.405,1.025),(.25,.24,.245),bone='head')
    a.sphere('Long muzzle',(0,-.652,.922),(.134,.217,.114),a.cream,'head')
    a.sphere('Nose',(0,-.845,.965),(.078,.038,.052),a.nose,'head')
    for side in [-1,1]:
        a.sphere('Cheek ruff',(side*.213,-.407,.923),(.11,.17,.12),a.cream,'head',(0,side*.4,0))
    a.eyes(.177,-.573,1.076,.070,29)
    a.ears_pointed(.181,-.36,1.26,.091,.18,.20,a.mat('Ear grey','697d88'))
    a.smile(-.838,.87,.07)
    a.curve('Bushy tail',[(0,.49,.64),(0,.76,.48),(0,.94,.41),(0,1.08,.47)],.112,bone='tail',radii=[.65,1.1,.95,.12])
    a.rig_body((0,.29,.64),(0,-.17,.73),(0,-.34,.91),(.16,-.36,1.14),(.22,-.36,1.44),(0,.46,.64),(0,.79,.48))
    a.legs([(.17,-.23,.68),(.18,-.26,.36),(.18,-.31,.09)],
           [(.17,.40,.65),(.19,.45,.35),(.19,.29,.09)],.057,a.mat('Paws','58656d'),.106)
    a.finish()


def bear_cub(panda=False):
    name='panda' if panda else 'bear_cub'
    a=Animal(name,'eeeade' if panda else '8b5b3b','f1d7a3')
    limb=a.black if panda else a.mat('Deep brown paws','6e442e')
    a.sphere('Round body',(0,.12,.48),(.335,.405,.355))
    if panda:
        a.sphere('Black shoulder band',(0,-.16,.52),(.333,.145,.298),a.black,'chest')
    else:
        a.sphere('Honey belly',(0,-.268,.43),(.19,.065,.215),a.cream,'chest')
    a.sphere('Big cub head',(0,-.385,.93),(.32,.277,.298),bone='head')
    a.ears_round(.258,-.32,1.168,.104,limb if panda else a.pink)
    if panda:
        for side in ['L','R']:
            bpy.data.objects['Round ear '+side].data.materials[0]=a.black
    a.sphere('Muzzle',(0,-.623,.825),(.176,.095,.123),a.mat('Muzzle ivory','f1e5cc') if panda else a.cream,'head')
    a.sphere('Nose',(0,-.710,.873),(.075,.029,.044),a.nose,'head')
    a.eyes(.198,-.597,.990,.073,25,patch=a.black if panda else None)
    a.smile(-.715,.777,.07)
    a.sphere('Round tail',(0,.51,.50),(.075,.08,.075),a.fur,'tail')
    a.rig_body((0,.22,.46),(0,-.18,.58),(0,-.33,.80),(.24,-.32,1.11),(.28,-.32,1.27),(0,.46,.49),(0,.59,.49))
    before=len(a.meshes)
    a.legs([(.225,-.17,.48),(.23,-.22,.27),(.23,-.29,.08)],
           [(.24,.32,.43),(.26,.34,.25),(.26,.21,.08)],.096,limb,.122,True)
    if panda:
        for obj in a.meshes[before:]:
            obj.data.materials[0]=limb
    a.finish()


def monkey():
    a=Animal('monkey','966042','e7c29b')
    a.sphere('Upright torso',(0,.035,.55),(.232,.235,.33))
    a.sphere('Cream belly',(0,-.175,.53),(.161,.06,.24),a.cream,'chest')
    a.sphere('Round head',(0,-.185,1.005),(.285,.237,.275),bone='head')
    a.ears_round(.296,-.17,1.015,.128,a.cream)
    # Two connected pale face lobes and muzzle make the characteristic mask.
    for side in [-1,1]:
        a.sphere('Face mask',(side*.105,-.388,1.022),(.143,.046,.18),a.cream,'head')
    a.sphere('Muzzle',(0,-.401,.880),(.172,.086,.093),a.cream,'head')
    a.sphere('Nose',(0,-.475,.946),(.049,.026,.028),a.nose,'head')
    a.eyes(.118,-.425,1.067,.067,12)
    a.smile(-.479,.848,.095)
    a.curve('Curly tail',[(0,.23,.43),(0,.55,.43),(0,.68,.70),(0,.61,.92),(0,.45,.94),(0,.42,.81)],
            .038,bone='tail',radii=[1.1,1,1,.85,.65,.30],resolution=7)
    a.capsule('Hair tuft left',(-.04,-.18,1.23),(-.07,-.16,1.34),.028,bone='head')
    a.capsule('Hair tuft right',(.02,-.18,1.24),(.035,-.16,1.36),.032,bone='head')
    a.rig_body((0,.10,.47),(0,-.12,.68),(0,-.17,.86),(.24,-.17,1.015),(.40,-.17,1.04),(0,.22,.43),(0,.51,.45))
    a.legs([(.21,-.09,.70),(.30,-.16,.36),(.28,-.30,.08)],
           [(.17,.12,.43),(.21,.15,.23),(.21,.01,.08)],.055,a.cream,.13)
    # Three soft fingers on each hand, with the same bone as the hand itself.
    for side in [-1,1]:
        for finger in [-1,0,1]:
            a.sphere('Finger',(side*.28+finger*.028,-.390,.053),(.016,.055,.025),a.cream,'front_foot.'+('L' if side==1 else 'R'),seg=12,rings=8)
    a.finish()


def jaguar():
    a=Animal('jaguar','d9a344','fff0ce')
    coat=a.coat('jaguar','d9a344')
    a.sphere('Spotted torso',(0,.12,.53),(.292,.48,.28),coat)
    a.sphere('Spotted shoulders',(0,-.18,.60),(.26,.27,.29),coat,'chest')
    a.sphere('Cream bib',(0,-.398,.50),(.17,.06,.19),a.cream,'chest')
    a.sphere('Broad spotted head',(0,-.40,.915),(.285,.252,.25),coat,'head')
    for side in [-1,1]:
        a.sphere('Muzzle cheek',(side*.086,-.615,.822),(.123,.086,.086),a.cream,'head')
    a.sphere('Nose',(0,-.693,.866),(.061,.027,.038),a.nose,'head')
    a.ears_round(.223,-.35,1.111,.088,a.dark)
    a.eyes(.187,-.576,.965,.074,26)
    a.smile(-.702,.783,.07)
    for side in [-1,1]:
        for dx,dz in [(0,.023),(.035,0),(.016,-.025)]:
            a.sphere('Whisker freckle',(side*(.095+dx),-.693+dx*.3,.828+dz),(.005,.003,.005),a.dark,'head',seg=10,rings=6)
    a.curve('Long spotted tail',[(0,.51,.55),(0,.83,.46),(0,1.08,.39),(0,1.20,.51)],.047,bone='tail',radii=[1.1,1,.85,.45])
    a.rig_body((0,.29,.52),(0,-.19,.61),(0,-.34,.80),(.20,-.35,1.06),(.25,-.35,1.20),(0,.47,.54),(0,.77,.48))
    before=len(a.meshes)
    a.legs([(.195,-.23,.51),(.195,-.28,.29),(.195,-.33,.08)],
           [(.195,.39,.48),(.21,.43,.28),(.21,.27,.08)],.072,a.cream,.12)
    for obj in a.meshes[before:]:
        if 'paw' not in obj.name:
            obj.data.materials[0]=coat
    a.finish()


BUILDERS={'fawn':fawn,'squirrel':squirrel,'capybara':capybara,'wolf':wolf,
          'bear_cub':bear_cub,'monkey':monkey,'panda':lambda:bear_cub(True),'jaguar':jaguar}
selected=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else IDS
for animal_id in selected:
    if animal_id not in BUILDERS:
        raise ValueError('Unknown animal: '+animal_id)
    BUILDERS[animal_id]()
print('FOREST_ANIMALS_BUILD_OK',flush=True)
