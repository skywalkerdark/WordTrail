"""Sculpt continuous, skinned animal companions in the organic fawn's style.
Run Blender --background --python-exit-code 1 --python this_file.py [-- ids...].
Earlier anatomical blockouts are control volumes only: their seams are removed
by voxel union and relaxation. Exported skins have blended colour and weights.
"""
from pathlib import Path
from math import sin, cos, pi, radians
import bpy, bmesh, json, sys
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

ROOT = Path(__file__).resolve().parents[2]
# Reuse the authored species proportions, never the old exported primitive meshes.
source = ROOT / "tools/art/build_forest_animals.py"
ns = {"__file__": str(source), "__name__": "anatomical_control_volumes"}
exec(compile(source.read_text(encoding="utf-8").split("\nBUILDERS=")[0], str(source), "exec"), ns)
Base = ns["Animal"]

def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

def linear(hexcode):
    rgb = np.array([int(hexcode[i:i+2],16)/255 for i in (0,2,4)])
    return np.where(rgb <= .04045, rgb/12.92, ((rgb+.055)/1.055)**2.4)

class OrganicAnimal(Base):
    def __init__(self, name, colour, cream="f8e9cc"):
        super().__init__(name, colour, cream)
        self.out = ROOT / "assets/models/companions" / name
        self.out.mkdir(parents=True, exist_ok=True)
        self.colour = colour

    def curve(self, *args, **kwargs):
        super().curve(*args, **kwargs)
        obj = self.meshes[-1]
        # The old blockout curves have open ends. Close them before voxel union,
        # otherwise long tails become a perforated shell instead of solid skin.
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        boundary = [edge for edge in bm.edges if edge.is_boundary]
        if boundary: bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(obj.data)
        bm.free()
        return obj

    def rig_body(self, hip, chest, head, ear_left, ear_tip, tail_start, tail_end):
        self.bone("root", (0,0,0), (0,0,.15))
        self.bone("spine", hip, chest, "root")
        neck = Vector(chest).lerp(Vector(head), .45)
        self.bone("chest", chest, neck, "spine")
        self.bone("neck", neck, head, "chest")
        self.bone("head", head, (head[0], head[1]-.16, head[2]+.10), "neck")
        self.bone("tail", tail_start, tail_end, "spine")
        for sign in (-1,1):
            s = "L" if sign == 1 else "R"
            a = (sign*ear_left[0], ear_left[1], ear_left[2])
            b = (sign*ear_tip[0], ear_tip[1], ear_tip[2])
            mid = Vector(a).lerp(Vector(b), .55)
            self.bone("ear_base."+s, a, mid, "head")
            self.bone("ear_tip."+s, mid, b, "ear_base."+s)

    def eyes(self, x, y, z, size=.082, angle=22, patch=None):
        # Small, shallow almond surfaces, with an amber iris and a cream rim.
        for side in (-1,1):
            rot = (0,0,side*radians(angle))
            n = Vector((side*sin(radians(angle)),-cos(radians(angle)),0))
            c = Vector((side*x,y,z)) - n*.006
            if patch:
                self.sphere("Eye patch", c-n*.020, (size*1.50,.022,size*1.65), patch, "head", rot)
            size *= .82
            self.sphere("Eye rim", c-n*.003, (size*1.1,.008,size*1.12), self.cream,"head",rot)
            self.sphere("Eye", c, (size,.010,size*1.02),self.eye,"head",rot)
            self.sphere("Iris", c+n*.009, (size*.62,.004,size*.78),self.iris,"head",rot)
            self.sphere("Pupil", c+n*.013, (size*.38,.003,size*.63),self.eye,"head",rot)
            self.sphere("Glint", c+n*.017+Vector((-.009,0,.016)), (size*.17,.002,size*.20),self.glint,"head",rot,seg=12,rings=8)

    def finish(self):
        detail_prefixes = ("Eye", "Iris", "Pupil", "Glint", "Tiny glint",
                           "Nose", "Nostril", "Smile", "Whisker", "Round ear",
                           "Pointed ear", "Ear inset", "Ear tuft")
        details = [o for o in self.meshes if o.name.startswith(detail_prefixes)]
        skin_parts = [o for o in self.meshes if o not in details]
        # Transform every control volume to world coordinates before colour/skin transfer.
        for obj in self.meshes:
            activate(obj)
            bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        bone_names = [b[0] for b in self.bones]
        samples = []
        colours = []
        memberships = []
        for obj in skin_parts:
            mat = obj.data.materials[0]
            shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            rgb = np.array(shader.inputs["Base Color"].default_value[:3])
            group = obj.vertex_groups[0].name
            for v in obj.data.vertices:
                samples.append(v.co.copy())
                colours.append(rgb)
                memberships.append(bone_names.index(group))
        tree = KDTree(len(samples))
        for i, co in enumerate(samples): tree.insert(co,i)
        tree.balance()
        activate(skin_parts[0])
        for obj in skin_parts: obj.select_set(True)
        bpy.ops.object.join()
        skin = bpy.context.object
        skin.name = self.name + " continuous organic skin"
        for g in list(skin.vertex_groups): skin.vertex_groups.remove(g)
        skin.data.remesh_voxel_size = .009
        skin.data.remesh_voxel_adaptivity = 0
        bpy.ops.object.voxel_remesh()
        relax = skin.modifiers.new("Sculpt surface relaxation", "SMOOTH")
        relax.factor = .72
        relax.iterations = 6
        bpy.ops.object.modifier_apply(modifier=relax.name)
        skin.data.calc_loop_triangles()
        decimate = skin.modifiers.new("Mobile surface budget","DECIMATE")
        decimate.ratio = min(1,11000/max(1,len(skin.data.loop_triangles)))
        bpy.ops.object.modifier_apply(modifier=decimate.name)
        vertices = list(skin.data.vertices)
        colors = np.zeros((len(vertices),3),np.float64)
        weights = np.zeros((len(vertices),len(bone_names)),np.float64)
        for v in vertices:
            neighbours = tree.find_n(v.co,12)
            total = sum(1/(d*d+.00008) for _,_,d in neighbours)
            for _, index, distance in neighbours:
                amount = 1/(distance*distance+.00008)/total
                colors[v.index] += colours[index]*amount
                weights[v.index,memberships[index]] += amount
        # Relax partitions across shoulders and knees, avoiding rigid segment seams.
        edges = np.array([[e.vertices[0],e.vertices[1]] for e in skin.data.edges])
        a,b = edges[:,0],edges[:,1]
        degree = np.bincount(np.concatenate((a,b)),minlength=len(vertices))[:,None]
        for i in range(5):
            for data in (weights,colors):
                sums = np.zeros_like(data)
                np.add.at(sums,a,data[b]);np.add.at(sums,b,data[a])
                data[:] = data*.55+sums/np.maximum(1,degree)*.45
        coords = np.array([v.co[:] for v in vertices])
        if self.name == "jaguar":
            # Small irregular cocoa rosettes wrap the continuous head, flanks and tail.
            for y in np.arange(-.65,1.2,.16):
                for z in np.arange(.22,1.2,.15):
                    yy = y+.026*sin(z*41+y*17)
                    zz = z+.025*cos(y*29)
                    d = np.sqrt(((coords[:,1]-yy)/.052)**2+((coords[:,2]-zz)/.046)**2)
                    ring = np.exp(-((d-1)/.23)**2)*np.clip((np.abs(coords[:,0])-.12)*12,0,1)
                    colors[:] = colors*(1-ring[:,None]*.86)+linear("4d3020")*ring[:,None]*.86
        grain = 1+.018*np.sin(coords[:,0]*87+coords[:,1]*64)*np.sin(coords[:,2]*91)
        colors *= grain[:,None]
        attr = skin.data.color_attributes.new(name="SculptPaint",type="FLOAT_COLOR",domain="POINT")
        attr.data.foreach_set("color",np.column_stack((np.clip(colors,0,1),np.ones(len(colors)))).astype(np.float32).ravel())
        skin.data.materials.clear()
        paint = self.mat("Sculpt painted coat","ffffff")
        shader = next(n for n in paint.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
        vertex = paint.node_tree.nodes.new("ShaderNodeVertexColor")
        vertex.layer_name = "SculptPaint"
        paint.node_tree.links.new(vertex.outputs["Color"],shader.inputs["Base Color"])
        skin.data.materials.append(paint)
        groups = [skin.vertex_groups.new(name=n) for n in bone_names]
        max_error = 0
        for v in vertices:
            order = np.argsort(weights[v.index])[-4:]
            total = sum(weights[v.index,i] for i in order)
            for i in order:
                value = weights[v.index,i]/total
                if value > 1e-6: groups[i].add([v.index],float(value),"REPLACE")
            max_error = max(max_error,abs(sum(weights[v.index,i]/total for i in order)-1))
        for poly in skin.data.polygons:
            poly.use_smooth=True
            poly.material_index=0
        # Bake the paint, as with the fawn: Godot can ignore glTF RGB COLOR_0.
        # Reset material indices left by the union before joining facial details.
        skin.data.color_attributes.active_color=attr
        activate(skin)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.1,island_margin=.015)
        bpy.ops.object.mode_set(mode="OBJECT")
        texture=bpy.data.images.new(self.name+" handpainted coat",width=1024,height=1024,alpha=False)
        output=next(n for n in paint.node_tree.nodes if n.type=="OUTPUT_MATERIAL")
        emission=paint.node_tree.nodes.new("ShaderNodeEmission")
        paint.node_tree.links.new(vertex.outputs["Color"],emission.inputs["Color"])
        paint.node_tree.links.new(emission.outputs[0],output.inputs["Surface"])
        target=paint.node_tree.nodes.new("ShaderNodeTexImage")
        target.image=texture
        paint.node_tree.nodes.active=target
        bpy.context.scene.render.engine="CYCLES"
        bpy.context.scene.cycles.device="CPU"
        bpy.context.scene.cycles.samples=1
        bpy.context.scene.render.bake.margin=8
        bpy.ops.object.bake(type="EMIT")
        texture.filepath_raw=str(self.out/"coat.png")
        texture.file_format="PNG";texture.save();texture.pack()
        paint.node_tree.links.new(shader.outputs["BSDF"],output.inputs["Surface"])
        paint.node_tree.links.new(target.outputs["Color"],shader.inputs["Base Color"])
        paint.node_tree.nodes.remove(vertex)
        paint.node_tree.nodes.remove(emission)
        for attribute in list(skin.data.color_attributes):skin.data.color_attributes.remove(attribute)
        self.meshes = [skin]+details
        # Make ears soft in two segments, rather than a single rigid plate.
        for obj in details:
            if not obj.name.startswith(("Round ear","Pointed ear","Ear inset","Ear tuft")): continue
            side = "L" if sum(v.co.x for v in obj.data.vertices)>0 else "R"
            for g in list(obj.vertex_groups): obj.vertex_groups.remove(g)
            base = obj.vertex_groups.new(name="ear_base."+side)
            tip = obj.vertex_groups.new(name="ear_tip."+side)
            zmin = min(v.co.z for v in obj.data.vertices)
            zmax = max(v.co.z for v in obj.data.vertices)
            for v in obj.data.vertices:
                t = max(0,min(1,((v.co.z-zmin)/max(.001,zmax-zmin)-.35)/.6))
                t=t*t*(3-2*t)
                if t<1:base.add([v.index],1-t,"REPLACE")
                if t>0:tip.add([v.index],t,"REPLACE")
        arm = bpy.data.armatures.new(self.name+" organic skeleton")
        rig = bpy.data.objects.new("CompanionRig",arm)
        bpy.context.collection.objects.link(rig)
        activate(rig)
        bpy.ops.object.mode_set(mode="EDIT")
        for name,head,tail,parent in self.bones:
            bone = arm.edit_bones.new(name);bone.head=head;bone.tail=tail
            if parent: bone.parent=arm.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        for obj in self.meshes:
            mod = obj.modifiers.new("Smooth organic skin","ARMATURE");mod.object=rig
            obj.parent=rig
        rig.animation_data_create()
        rig.animation_data.action=bpy.data.actions.new("Idle")
        for frame in range(1,242,10):
            phase=(frame-1)/240*2*pi
            for name in ("head","neck","tail","ear_base.L","ear_base.R","ear_tip.L","ear_tip.R"):
                bone=rig.pose.bones[name];bone.rotation_mode="XYZ"
                bone.rotation_euler=(.012*sin(phase),0,.025*sin(phase)) if name=="head" else (0,0,0)
                bone.keyframe_insert(data_path="rotation_euler",frame=frame)
        scene=bpy.context.scene
        scene.frame_start=1;scene.frame_end=241;scene.render.fps=24;scene.frame_set(1)
        activate(skin)
        for o in details:o.select_set(True)
        bpy.ops.object.join()
        skin=bpy.context.object;skin.name=self.name+" skinned sculpt"
        rig.select_set(True)
        bpy.context.view_layer.objects.active=rig
        bpy.context.preferences.filepaths.save_version=0
        sources=self.out/"source";sources.mkdir(exist_ok=True)
        (sources/".gdignore").write_bytes(b"")
        bpy.ops.wm.save_as_mainfile(filepath=str(sources/(self.name+".blend")))
        bpy.ops.export_scene.gltf(filepath=str(self.out/(self.name+".glb")),export_format="GLB",
            use_selection=True,export_yup=True,export_skins=True,export_animations=True,
            export_force_sampling=True,export_def_bones=True)
        skin.data.calc_loop_triangles()
        report={"id":self.name,"triangles":len(skin.data.loop_triangles),"bones":bone_names,
                "continuous_skin":True,"max_weights_per_vertex":4,"weight_sum_error":max_error,
                "dimensions_blender_metres":[round(v,4) for v in skin.dimensions],
                "generator":"tools/art/build_organic_companions.py"}
        (self.out/"model-info.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        print("ORGANIC_COMPANION_OK "+json.dumps(report),flush=True)

ns["Animal"]=OrganicAnimal

def fox():
    a=OrganicAnimal("fox","c97638","fff0d0")
    a.sphere("Torso",(0,.12,.56),(.25,.43,.26))
    a.sphere("Chest",(0,-.18,.64),(.25,.25,.30))
    a.sphere("Cream bib",(0,-.36,.59),(.16,.07,.21),a.cream,"chest")
    a.sphere("Head",(0,-.40,.97),(.25,.225,.24),bone="head")
    for side in (-1,1):
        a.sphere("Cheek",(side*.16,-.44,.85),(.14,.17,.12),a.cream,"head")
    a.capsule("Tapered muzzle",(0,-.56,.85),(0,-.77,.87),.08,a.cream,"head")
    a.sphere("Nose",(0,-.84,.90),(.055,.025,.037),a.nose,"head")
    a.ears_pointed(.18,-.34,1.19,.085,.20,.28)
    a.eyes(.166,-.56,1.012,.068,30)
    a.smile(-.82,.82)
    a.curve("Full brush tail",[(0,.46,.57),(0,.70,.47),(0,.92,.39),(0,1.14,.43)],.14,bone="tail",radii=[.6,1,1,.25])
    a.sphere("Cream tail tip",(0,1.09,.42),(.12,.16,.12),a.cream,"tail")
    a.rig_body((0,.27,.55),(0,-.18,.65),(0,-.34,.85),(.16,-.34,1.08),(.23,-.34,1.40),(0,.45,.56),(0,.83,.42))
    a.legs([(.16,-.22,.58),(.17,-.24,.32),(.17,-.29,.08)],[(.16,.37,.54),(.18,.40,.31),(.18,.25,.08)],.049,a.mat("Dark stockings","513a31"),.09)
    a.finish()

def bunny():
    a=OrganicAnimal("bunny","d0b6a0","fff0da")
    a.sphere("Pear torso",(0,.12,.48),(.29,.35,.33))
    a.sphere("Soft chest",(0,-.15,.57),(.23,.23,.27))
    a.sphere("Belly",(0,-.30,.46),(.16,.045,.20),a.cream,"chest")
    a.sphere("Head",(0,-.32,.87),(.26,.23,.25),bone="head")
    for side in (-1,1):
        a.sphere("Muzzle",(side*.075,-.52,.78),(.11,.08,.08),a.cream,"head")
    a.sphere("Nose",(0,-.588,.824),(.035,.022,.024),a.pink,"head")
    a.ears_pointed(.13,-.25,1.28,.085,.36,.18)
    a.eyes(.165,-.47,.93,.07,28)
    a.smile(-.593,.75,.05)
    a.sphere("Cotton tail",(0,.46,.52),(.12,.13,.12),a.cream,"tail")
    a.rig_body((0,.20,.47),(0,-.13,.60),(0,-.27,.76),(.11,-.25,1.01),(.19,-.25,1.64),(0,.40,.51),(0,.57,.54))
    a.legs([(.17,-.17,.48),(.18,-.22,.27),(.18,-.29,.08)],[ (.20,.29,.43),(.23,.34,.23),(.23,.13,.08)],.065,a.cream,.145,True)
    a.finish()

builders={key:ns[key] for key in ("squirrel","capybara","wolf","monkey","jaguar")}
builders.update({"bear_cub":ns["bear_cub"],"panda":lambda:ns["bear_cub"](True),"fox":fox,"bunny":bunny})
selected=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else list(builders)
for key in selected:builders[key]()
print("ORGANIC_COMPANIONS_BUILD_OK",flush=True)
