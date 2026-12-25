"""Create a sculpt-like, original fawn in Blender, without external models.

Blender 5.3 --background --python tools/art/build_organic_fawn.py
The silhouette is authored as varying-section surfaces, fused into one organic
body by voxel remeshing, relaxed and reduced. Eyes, cupped ears and cloven
hooves are separately authored anatomical surfaces. No Meshy model is used.
"""
from pathlib import Path
from math import sin, cos, pi, sqrt, exp
import json
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/fawn_organic"
SOURCE = OUT / "source"
SOURCE.mkdir(parents=True, exist_ok=True)
(SOURCE / ".gdignore").write_text("", encoding="utf-8")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
MODEL = []
BODY_PARTS = []


def linear(hexcode):
    v = [int(hexcode[i:i+2], 16)/255 for i in (0, 2, 4)]
    return np.array([x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in v])


def material(name, color, roughness=.65):
    m = bpy.data.materials.new(name)
    m.node_tree.nodes.clear()
    p = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    o = m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    m.node_tree.links.new(p.outputs["BSDF"], o.inputs["Surface"])
    p.inputs["Base Color"].default_value = (*linear(color), 1)
    p.inputs["Roughness"].default_value = roughness
    m.diffuse_color = (*linear(color), 1)
    return m


FUR = material("Fawn - baked chestnut and ivory", "bf6b30")
EAR = material("Fawn - warm cupped ears", "d4977f")
WHITE = material("Fawn - warm eye whites", "fff5df", .32)
DARK = material("Fawn - upper lashes and mouth", "493027", .66)
LID = material("Fawn - lower eyelid", "ae642e")
NOSE = material("Fawn - soft dark nose", "4e332a", .32)
HOOF = material("Fawn - chocolate cloven hooves", "544235", .58)
GLOW = material("Fawn - eye catchlight", "fffbea", .22)
IRIS = material("Fawn - amber iris", "ffffff", .28)
PUPIL = material("Fawn - pupil", "1d1916", .26)


def mesh_object(name, verts, faces, mat, body=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    for f in mesh.polygons:
        f.use_smooth = True
    MODEL.append(obj)
    if body:
        BODY_PARTS.append(obj)
    return obj


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def catmull(values, steps):
    values = [np.array(p, dtype=float) for p in values]
    result = []
    for i in range(len(values)-1):
        a, b = values[max(0, i-1)], values[i]
        c, d = values[i+1], values[min(i+2, len(values)-1)]
        for k in range(steps):
            t = k/steps
            result.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
    return result+[values[-1]]


def loft(name, profile, mat=FUR, sides=40, steps=5, body=False):
    """A closed variable elliptical section following an authored anatomical curve."""
    rings = catmull(profile, steps)
    verts = []
    for i, ring in enumerate(rings):
        centre = Vector(ring[:3])
        tangent = Vector(rings[min(i+1,len(rings)-1)][:3])-Vector(rings[max(0,i-1)][:3])
        tangent.normalize()
        u = Vector((1,0,0))
        u = (u-tangent*tangent.dot(u)).normalized()
        v = tangent.cross(u).normalized()
        rx, ry = max(.001, ring[3]), max(.001, ring[4])
        for j in range(sides):
            a = 2*pi*j/sides
            verts.append(centre + u*(rx*cos(a)) + v*(ry*sin(a)))
    faces = []
    for i in range(len(rings)-1):
        for j in range(sides):
            a=i*sides+j
            b=i*sides+(j+1)%sides
            faces.append((a,b,b+sides,a+sides))
    verts.extend([Vector(rings[0][:3]),Vector(rings[-1][:3])])
    for j in range(sides):
        faces.append((len(verts)-2,(j+1)%sides,j))
        a=(len(rings)-1)*sides
        faces.append((len(verts)-1,a+j,a+(j+1)%sides))
    return mesh_object(name, verts, faces, mat, body)


def eye_frame(side):
    n=Vector((side*.63,-.775,.035)).normalized()
    u=Vector((.775,side*.63,0)).normalized()
    v=n.cross(u).normalized()
    if v.z<0:u=-u;v=-v
    center=Vector((side*.145,-.680,1.686))-n*.008
    return center,u,v,n


def ellipsoid(name,center,scale,mat,basis=None,segments=32,rings=16):
    # Closed surface for anatomical details and temporary orbital cutters.
    verts=[];faces=[]
    for i in range(1,rings):
        a=pi*i/rings
        for j in range(segments):
            b=2*pi*j/segments
            p=Vector((sin(a)*cos(b)*scale[0],sin(a)*sin(b)*scale[1],cos(a)*scale[2]))
            if basis:
                p=basis[0]*p.x+basis[1]*p.y+basis[2]*p.z
            verts.append(Vector(center)+p)
    for i in range(rings-2):
        for j in range(segments):
            a=i*segments+j;b=i*segments+(j+1)%segments
            faces.append((a,b,b+segments,a+segments))
    # Latitude rings run from +Z to -Z; connect each cap to its nearest pole.
    for s in (1,-1):
        p=Vector((0,0,scale[2]*s))
        if basis:p=basis[2]*p.z
        verts.append(Vector(center)+p)
    for j in range(segments):
        faces.append((len(verts)-2,j,(j+1)%segments))
        a=(rings-2)*segments
        faces.append((len(verts)-1,a+(j+1)%segments,a+j))
    return mesh_object(name,verts,faces,mat)


# Blender: X left/right, -Y face forward, Z up; GLB exports Y up, +Z forward.
loft("Sculpt - barrel and haunches", [
 (0,-.46,.99,.012,.035),(0,-.36,.99,.155,.21),
 (0,-.20,.985,.223,.25),(0,.08,.995,.241,.237),
 (0,.35,1.01,.225,.248),(0,.52,1.02,.20,.245),
 (0,.66,1.035,.108,.165),(0,.715,1.06,.004,.008)], body=True)
loft("Sculpt - rising neck and throat", [
 (0,-.25,.94,.14,.16),(0,-.34,1.09,.154,.17),
 (0,-.415,1.24,.127,.134),(0,-.452,1.40,.098,.104),
 (0,-.46,1.56,.11,.112),(0,-.46,1.65,.08,.075)], body=True)
loft("Sculpt - cheeks forehead and tapered muzzle", [
 (0,-.925,1.535,.015,.022),(0,-.881,1.535,.065,.052),
 (0,-.80,1.542,.10,.078),(0,-.719,1.585,.142,.143),
 (0,-.62,1.625,.182,.205),(0,-.51,1.64,.19,.217),
 (0,-.405,1.63,.158,.185),(0,-.325,1.61,.085,.116),
 (0,-.302,1.61,.005,.012)], sides=56, body=True)

for side in (-1, 1):
    shift = -.045 if side == 1 else .025
    x = side*.145
    loft("Sculpt - flowing foreleg "+str(side), [
      (x,-.245,1.18,.002,.003),(x,-.265,1.015,.088,.10),
      (x,-.285,.89,.082,.09),
      (x,-.295,.72,.053,.058),(x,-.273,.56,.043,.046),
      (x,-.293,.46,.030,.034),(x,-.337+shift,.26,.027,.030),
      (x,-.355+shift,.14,.036,.039),(x,-.367+shift,.07,.041,.044)], sides=32, body=True)
    y = .47 + (.028 if side == 1 else -.018)
    loft("Sculpt - haunch hock and hindleg "+str(side), [
      (x,.43,1.225,.002,.003),(x,.43,1.06,.119,.15),
      (x,.435,.91,.110,.126),
      (x,.37,.75,.075,.085),(x,.315,.645,.048,.051),
      (x,.43,.50,.033,.039),(x,.548,.37,.031,.036),
      (x,.545,.28,.026,.031),(x,y+.026,.135,.032,.038),
      (x,y,.07,.04,.044)], sides=32, body=True)
loft("Sculpt - lifted fawn tail",[
 (0,.585,1.09,.07,.075),(0,.705,1.11,.092,.084),
 (0,.81,1.18,.070,.065),(0,.872,1.27,.027,.033),
 (0,.882,1.32,.001,.003)], sides=32, body=True)

# Fuse intersecting construction surfaces: the exported skin is a single connected
# manifold surface, not a visible stack of ellipsoids or capsules.
activate(BODY_PARTS[0])
for obj in BODY_PARTS:
    obj.select_set(True)
bpy.ops.object.join()
body = bpy.context.object
body.name = "Fawn continuous sculpted skin"
MODEL = [body]
body.data.remesh_voxel_size = .0065
body.data.remesh_voxel_adaptivity = 0
bpy.ops.object.voxel_remesh()
smooth = body.modifiers.new("Sculpt relaxation", "SMOOTH")
smooth.factor = .75
smooth.iterations = 8
bpy.ops.object.modifier_apply(modifier=smooth.name)
# Recess the eyes into the sculpt rather than hiding a convex globe in solid
# skin. Each exact difference is a closed cavity with a narrow anatomical rim.
for side in (-1,1):
    center,u,v,n=eye_frame(side)
    cutter=ellipsoid("Temporary orbital cutter",center+n*.018,
                     (.071,.066,.075),FUR,(u,v,n),segments=48,rings=24)
    activate(body)
    socket=body.modifiers.new("Recessed eye socket","BOOLEAN")
    socket.operation="DIFFERENCE";socket.solver="EXACT";socket.object=cutter
    bpy.ops.object.modifier_apply(modifier=socket.name)
    MODEL.remove(cutter)
    bpy.data.objects.remove(cutter,do_unlink=True)
body.data.calc_loop_triangles()
reduce = body.modifiers.new("Game surface reduction", "DECIMATE")
reduce.ratio = min(1, 18000 / len(body.data.loop_triangles))
bpy.ops.object.modifier_apply(modifier=reduce.name)
for f in body.data.polygons:
    f.use_smooth = True

# Colour the 3D surface before baking. These are authored anatomical masks,
# not camera projections: the belly, spots and muzzle wrap around the model.
def smoothstep(a, b, x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)


def fur_colors(p):
    x,y,z = p[:,0],p[:,1],p[:,2]
    c = np.tile(linear("c97839"), (len(p),1))
    # A warm darker saddle and softly lit face, without a painted directional shadow.
    saddle = smoothstep(.97,1.23,z)*smoothstep(-.34,-.08,y)
    c=c*(1-saddle[:,None]*.32)+linear("a34c20")*saddle[:,None]*.32
    golden = smoothstep(.8,1.65,z)*(1-smoothstep(-.78,-.45,y))*.16
    c=c*(1-golden[:,None])+linear("e6a45d")*golden[:,None]
    belly=(1-smoothstep(.855,.94,z))*(1-smoothstep(.55,.72,y))*smoothstep(-.45,-.16,y)
    belly*=smoothstep(.65,.79,z)
    # Front of the rising neck gets a narrow ivory bib with soft, irregular edges.
    throatline = np.interp(z,[.95,1.10,1.25,1.4,1.55],[-.46,-.48,-.53,-.545,-.56])
    bib = (1-smoothstep(throatline-.025,throatline+.025,y))
    bib*=1-smoothstep(.055,.11,np.abs(x))
    bib*=smoothstep(.98,1.10,z)*(1-smoothstep(1.48,1.59,z))
    muzzle=(1-smoothstep(-.785,-.710,y))*(1-smoothstep(1.56,1.61,z))
    muzzle*=smoothstep(1.435,1.49,z)
    chin=(1-smoothstep(-.61,-.52,y))*(1-smoothstep(1.445,1.49,z))*smoothstep(1.40,1.445,z)
    cream=np.maximum.reduce([belly*.95,bib*.92,muzzle,chin*.6])
    cream*=.96
    c=c*(1-cream[:,None])+linear("f6dfb0")*cream[:,None]
    # Upper eye surrounds / eyebrows are ivory paint on the skin, not floating balls.
    for s in (-1,1):
        brow = np.exp(-(((x-s*.155)/.065)**2+((y+.659)/.075)**2+((z-1.765)/.039)**2)*1.9)*.83
        c=c*(1-brow[:,None])+linear("f8dfa8")*brow[:,None]
    spots=np.zeros(len(p))
    rows=[(1.18,[-.10,.055,.205,.35,.485]),(1.115,[-.04,.105,.26,.405,.53]),(1.043,[.03,.18,.335,.46])]
    for row,(zz,ys) in enumerate(rows):
        for i,yy in enumerate(ys):
            yy += .007*sin(i*3.1+row)
            zz2=zz+.011*sin(i*1.9+row*.7)
            radius=.020 + .004*sin(i*2.3+row*.4)
            d=np.sqrt(((y-yy)/(radius*1.28))**2+((z-zz2)/radius)**2)
            spot=(1-smoothstep(.77,1.12,d))*smoothstep(.10,.15,np.abs(x))
            spots=np.maximum(spots,spot)
    c=c*(1-spots[:,None]*.94)+linear("ffedc7")*spots[:,None]*.94
    tail=smoothstep(.67,.79,y)*(1-smoothstep(1.17,1.235,z))
    c=c*(1-tail[:,None])+linear("f3dbb3")*tail[:,None]
    # Very restrained mottling; keep the coat readable on a phone.
    grain=(np.sin(x*155+y*96+np.sin(z*132))*np.sin(z*180-y*64))*.016+1
    return np.clip(c*grain[:,None],0,1)


def vertex_color(obj, values, name="Coat"):
    attribute=obj.data.color_attributes.new(name=name,type="FLOAT_COLOR",domain="POINT")
    rgba=np.column_stack((values,np.ones(len(values)))).astype(np.float32)
    attribute.data.foreach_set("color",rgba.ravel())
    obj.data.color_attributes.active_color=attribute
    return attribute



activate(body)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.1,island_margin=.018)
bpy.ops.object.mode_set(mode="OBJECT")
# Bake position, then paint every atlas texel from its 3D coordinate. Unlike
# vertex-colour interpolation, small round spots stay round at a modest polycount.
nodes=FUR.node_tree.nodes
shader=next(n for n in nodes if n.type=="BSDF_PRINCIPLED")
output=next(n for n in nodes if n.type=="OUTPUT_MATERIAL")
geometry=nodes.new("ShaderNodeNewGeometry")
scale_node=nodes.new("ShaderNodeVectorMath");scale_node.operation="SCALE"
scale_node.inputs[3].default_value=.3
add_node=nodes.new("ShaderNodeVectorMath");add_node.operation="ADD"
add_node.inputs[1].default_value=(.5,.5,0)
emission=nodes.new("ShaderNodeEmission")
FUR.node_tree.links.new(geometry.outputs["Position"],scale_node.inputs[0])
FUR.node_tree.links.new(scale_node.outputs[0],add_node.inputs[0])
FUR.node_tree.links.new(add_node.outputs[0],emission.inputs["Color"])
FUR.node_tree.links.new(emission.outputs[0],output.inputs["Surface"])
position_map=bpy.data.images.new("Temporary 3D paint positions",width=2048,height=2048,alpha=False,float_buffer=True)
position_map.colorspace_settings.name="Non-Color"
image_node=nodes.new("ShaderNodeTexImage");image_node.image=position_map;nodes.active=image_node
bpy.context.scene.render.engine="CYCLES"
bpy.context.scene.cycles.device="CPU"
bpy.context.scene.cycles.samples=1
bpy.context.scene.render.bake.margin=12
bpy.ops.object.bake(type="EMIT")
pixels=np.empty(2048*2048*4,dtype=np.float32)
position_map.pixels.foreach_get(pixels)
pixels=pixels.reshape((-1,4))
for begin in range(0,len(pixels),131072):
    part=pixels[begin:begin+131072]
    coords=(part[:,:3]-np.array((.5,.5,0)))/.3
    c=fur_colors(coords)
    # Byte image pixels are stored in sRGB; avoid a second gamma conversion.
    part[:,:3]=np.where(c<=.0031308,12.92*c,1.055*np.power(c,1/2.4)-.055)
    part[:,3]=1
texture=bpy.data.images.new("Fawn handpainted coat 2K",width=2048,height=2048,alpha=False)
texture.pixels.foreach_set(pixels.ravel())
texture.filepath_raw=str(OUT/"coat.png")
texture.file_format="PNG";texture.save();texture.pack()
image_node.image=texture
FUR.node_tree.links.new(shader.outputs["BSDF"],output.inputs["Surface"])
FUR.node_tree.links.new(image_node.outputs["Color"],shader.inputs["Base Color"])
for node in (geometry,scale_node,add_node,emission):nodes.remove(node)
bpy.data.images.remove(position_map)

# Closed cupped leaves: the front surface dips into the ear, with a raised rim.
for side in (-1,1):
    base=Vector((side*.123,-.447,1.775))
    axis=Vector((side*.30,.035,.35))
    u=Vector((axis.z,0,-axis.x)).normalized()
    normal=Vector((0,1,0))
    verts=[]; colors=[]; faces=[]
    rings=26; segments=32
    for i in range(rings+1):
        t=i/rings
        w=.103*max(.002,sin(pi*t))**.84*(.86+.25*t)
        center=base+axis*t
        for j in range(segments):
            a=2*pi*j/segments
            lateral=cos(a)
            d=(-.032*lateral**4+sin(a)*(.012 if sin(a)<0 else .030))*sin(pi*t)
            verts.append(center+u*(w*lateral)+normal*d)
            inside=(1-smoothstep(.72,.96,abs(lateral)))*smoothstep(.09,.19,t)*(1-smoothstep(.89,.99,t))
            inside*=1 if sin(a)<0 else 0
            rim=linear("d59756")
            c=rim*(1-inside)+linear("cc8b7d")*inside
            pale=(1-smoothstep(.10,.23,t))*.28
            c=c*(1-pale)+linear("f8ddb3")*pale
            colors.append(c)
    for i in range(rings):
        for j in range(segments):
            a=i*segments+j; b=i*segments+(j+1)%segments
            faces.append((a,b,b+segments,a+segments))
    faces.extend([tuple(reversed(range(segments))),tuple(rings*segments+j for j in range(segments))])
    ear=mesh_object("Cupped ear "+str(side),verts,faces,EAR)
    vertex_color(ear,np.array(colors),"EarColor")

# Shared attribute-based material for ear colours and iris rays; glTF carries COLOR_0.
def colored_material(mat, attribute_name):
    shader=next(n for n in mat.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value=(1,1,1,1)
    attr=mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name=attribute_name
    mat.node_tree.links.new(attr.outputs["Color"],shader.inputs["Base Color"])

colored_material(EAR,"EarColor")
colored_material(IRIS,"IrisColor")


def almond(name,center,u,v,n,width,height,depth,mat,radial=8,segments=64):
    # A convex almond cap, with a closed rear; the rim sits inside the face.
    verts=[Vector(center)+n*depth]
    for i in range(1,radial+1):
        r=i/radial
        for j in range(segments):
            a=2*pi*j/segments
            xx=width*cos(a)*r
            yy=height*sin(a)*(.76+.24*abs(sin(a)))*r+.007*cos(a)*r
            d=depth*sqrt(max(0,1-r*r))*.88
            verts.append(Vector(center)+u*xx+v*yy+n*d)
    faces=[]
    for j in range(segments):
        faces.append((0,1+j,1+(j+1)%segments))
    for i in range(radial-1):
        a=1+i*segments; b=a+segments
        for j in range(segments):
            faces.append((a+j,b+j,b+(j+1)%segments,a+(j+1)%segments))
    verts.append(Vector(center)-n*.015)
    for j in range(segments):
        a=1+(radial-1)*segments
        faces.append((len(verts)-1,a+(j+1)%segments,a+j))
    return mesh_object(name,verts,faces,mat)


def curve(name,coords,radius,mat):
    data=bpy.data.curves.new(name,"CURVE")
    data.dimensions="3D"
    data.resolution_u=3
    data.bevel_depth=radius
    data.bevel_resolution=2
    data.use_fill_caps=True
    s=data.splines.new("BEZIER")
    s.bezier_points.add(len(coords)-1)
    for p,co in zip(s.bezier_points,coords):
        p.co=co
        p.handle_left_type=p.handle_right_type="AUTO"
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    activate(obj)
    bpy.ops.object.convert(target="MESH")
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    MODEL.append(obj)
    return obj


for side in (-1,1):
    center,u,v,n=eye_frame(side)
    almond("Inset almond eye "+str(side),center,u,v,n,.067,.060,.012,WHITE)
    iris_center=center+n*.013+u*(side*.003)
    iris=almond("Amber iris "+str(side),iris_center,u,v,n,.043,.048,.004,IRIS,radial=5,segments=64)
    c=[]
    for vv in iris.data.vertices:
        d=vv.co-iris_center
        a=math.atan2(d.dot(v),d.dot(u))
        r=sqrt((d.dot(u)/.043)**2+(d.dot(v)/.048)**2)
        amber=linear("b77729")*(.78+.22*cos(a*19)+.08*sin(a*37))
        darkedge=smoothstep(.82,1,r)*.8
        c.append(np.clip(amber*(1-darkedge)+linear("50321d")*darkedge,0,1))
    vertex_color(iris,np.array(c),"IrisColor")
    almond("Deep pupil "+str(side),iris_center+n*.005,u,v,n,.024,.030,.003,PUPIL,radial=4,segments=48)
    ellipsoid("Large eye reflection "+str(side),iris_center+n*.010-u*.012+v*.016,(.009,.011,.002),GLOW,(u,v,n),20,10)
    ellipsoid("Small eye reflection "+str(side),iris_center+n*.011+u*.012-v*.016,(.003,.004,.0015),GLOW,(u,v,n),16,8)
    # Lid curves follow the almond boundary: dark upper lash and subtle lower rim.
    for upper in (True,False):
        coords=[]
        for i in range(13):
            a=pi*i/12+(0 if upper else pi)
            coords.append(center+u*(.068*cos(a))+v*(.061*sin(a)*(.76+.24*abs(sin(a)))+.007*cos(a))+n*.007)
        curve(("Upper lash " if upper else "Lower eyelid ")+str(side),coords,.0055 if upper else .0045,DARK if upper else LID)
    # A short outer lash is deliberately tiny, not a cartoon wire sticking out.
    corner=center+u*(side*.067)+v*(side*.007)
    curve("Outer eyelash "+str(side),[corner,corner+u*(side*.014)+v*.012,corner+u*(side*.019)+v*.020],.003,DARK)

# Nose: small rounded, triangular leather form with two inset dark nostrils.
nose=loft("Soft triangular nose",[
 (0,-.948,1.542,.008,.009),(0,-.944,1.548,.037,.024),
 (0,-.925,1.551,.049,.029),(0,-.900,1.55,.039,.025),
 (0,-.890,1.546,.015,.012)],mat=NOSE,sides=32,steps=3)
for side in (-1,1):
    ellipsoid("Nostril "+str(side),(side*.026,-.947,1.552),(.011,.004,.006),DARK,segments=20,rings=10)
curve("Short philtrum",[(0,-.938,1.526),(0,-.929,1.511),(0,-.916,1.503)],.003,DARK)
for side in (-1,1):
    curve("Gentle smile "+str(side),[(0,-.916,1.503),(side*.035,-.895,1.493),(side*.068,-.854,1.503),(side*.080,-.827,1.518)],.0025,DARK)

# Each hoof is two closed bevelled wedges, a narrow cleft between them.
for side in (-1,1):
    for front in (True,False):
        y = (-.367+(-.045 if side==1 else .025)) if front else (.47+(.028 if side==1 else -.018))
        for half in (-1,1):
            x=side*.145+half*.021
            profile=[
              (x,y-.018,.006,.016,.047),(x,y-.018,.019,.018,.049),
              (x,y-.012,.053,.020,.044),(x,y,.091,.017,.032),
              (x,y+.002,.101,.009,.021)]
            loft(("Fore" if front else "Hind")+" cloven hoof "+str(side)+" "+str(half),
                 profile,mat=HOOF,sides=20,steps=2)


# Bake the coloured ear/iris surfaces into a shared atlas as well. Some engines
# import GLB RGB vertex colours without enabling them on the material. Textures
# avoid an engine-specific material patch and keep this asset portable.
details=[o for o in MODEL if o.data.color_attributes]
for o in details:MODEL.remove(o)
activate(details[0])
for o in details:o.select_set(True)
bpy.ops.object.join()
detail=bpy.context.object
detail.name="Fawn ears and amber irises"
MODEL.append(detail)
bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.0,island_margin=.025)
bpy.ops.object.mode_set(mode="OBJECT")
detail_image=bpy.data.images.new("Fawn painted details",width=512,height=512,alpha=False)
for mat in (EAR,IRIS):
    ns=mat.node_tree.nodes
    surf=next(n for n in ns if n.type=="BSDF_PRINCIPLED")
    out=next(n for n in ns if n.type=="OUTPUT_MATERIAL")
    color=next(n for n in ns if n.type=="VERTEX_COLOR")
    emit=ns.new("ShaderNodeEmission")
    mat.node_tree.links.new(color.outputs["Color"],emit.inputs["Color"])
    mat.node_tree.links.new(emit.outputs[0],out.inputs["Surface"])
    target=ns.new("ShaderNodeTexImage");target.image=detail_image;ns.active=target
bpy.context.scene.render.bake.margin=8
bpy.ops.object.bake(type="EMIT")
detail_image.filepath_raw=str(OUT/"details.png")
detail_image.file_format="PNG";detail_image.save();detail_image.pack()
detail_mat=material("Fawn - painted ears and eyes","ffffff",.48)
shader=next(n for n in detail_mat.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
tex=detail_mat.node_tree.nodes.new("ShaderNodeTexImage");tex.image=detail_image
detail_mat.node_tree.links.new(tex.outputs["Color"],shader.inputs["Base Color"])
detail.data.materials.clear();detail.data.materials.append(detail_mat)
for f in detail.data.polygons:f.material_index=0
for attr in list(detail.data.color_attributes):detail.data.color_attributes.remove(attr)

# Normalize to an authored 1.65 m height, origin under the feet.
allverts=[obj.matrix_world@v.co for obj in MODEL for v in obj.data.vertices]
lo=Vector(tuple(min(v[i] for v in allverts) for i in range(3)))
hi=Vector(tuple(max(v[i] for v in allverts) for i in range(3)))
factor=1.65/(hi.z-lo.z)
for obj in MODEL:
    for v in obj.data.vertices:
        v.co=Vector((v.co.x,v.co.y,v.co.z-lo.z))*factor
    obj.data.update()

# Genuine manifold/finite checks on source geometry; visual quality checked separately.
def surface_stats(obj):
    bm=bmesh.new();bm.from_mesh(obj.data)
    boundaries=sum(1 for e in bm.edges if not e.is_manifold)
    remaining=set(bm.verts);components=0
    while remaining:
        components+=1
        stack=[remaining.pop()]
        while stack:
            v=stack.pop()
            for e in v.link_edges:
                w=e.other_vert(v)
                if w in remaining:
                    remaining.remove(w);stack.append(w)
    bm.free()
    obj.data.calc_loop_triangles()
    return {"name":obj.name,"vertices":len(obj.data.vertices),"triangles":len(obj.data.loop_triangles),
            "non_manifold_edges":boundaries,"components":components}

stats=[surface_stats(o) for o in MODEL]
assert all(x["non_manifold_edges"]==0 for x in stats),stats
assert next(x for x in stats if x["name"]==body.name)["components"]==1
assert all(math.isfinite(c) for o in MODEL for v in o.data.vertices for c in v.co)
total=sum(x["triangles"] for x in stats)

# Only model objects go into either deliverable; no camera or stage is exported.
bpy.context.scene.render.engine="BLENDER_EEVEE"
bpy.ops.object.select_all(action="DESELECT")
for o in MODEL:o.select_set(True)
bpy.context.view_layer.objects.active=body
# Open the source in a useful material-preview three-quarter view.
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=="VIEW_3D":
            area.spaces.active.shading.type="MATERIAL"
            region=area.spaces.active.region_3d
            region.view_location=Vector((0,-.10,.82))
            region.view_distance=3.1
            region.view_rotation=Vector((-2.8,4.3,-1.18)).to_track_quat("-Z","Y")
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/"fawn.blend"))
# Keep the blend editable; merge the export for fewer scene nodes/draw submissions.
# Distinct materials and UV islands survive this join.
activate(MODEL[0])
for obj in MODEL:obj.select_set(True)
bpy.ops.object.join()
export_mesh=bpy.context.object
export_mesh.name="Fawn"
bpy.ops.export_scene.gltf(filepath=str(OUT/"fawn.glb"),export_format="GLB",
 use_selection=True,export_animations=False,export_yup=True,export_apply=True)
info={"id":"fawn_organic","authoring":"Original local Blender surfaces; no Meshy geometry",
 "generator":"tools/art/build_organic_fawn.py","blender":bpy.app.version_string,
 "triangles":total,"vertices":sum(x["vertices"] for x in stats),
 "source_objects":len(stats),"export_meshes":1,"height_metres":1.65,
 "godot_axes":"Y up, forward +Z, soles at Y=0",
 "body_connected_components":1,"non_manifold_edges":sum(x["non_manifold_edges"] for x in stats),
 "textures":"coat.png 2048x2048 and details.png 512x512; embedded in GLB and packed in blend",
 "skeleton":False,"animations":False,"surfaces":stats}
(OUT/"model-info.json").write_bytes((json.dumps(info,indent=2)+"\n").encode("utf-8"))
assert 20000 <= total <= 35000
print("ORGANIC_FAWN_BUILT",total,"triangles;",len(stats),"source objects; 1 export mesh",flush=True)
