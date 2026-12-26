"""Rig the user-provided Wild Rabbit for WordTrail's procedural quadruped animator.

Blender --background --python-exit-code 1 --python tools/art/build_rabbit.py
Reads the preserved original GLB; does not regenerate the shape or edit other pets.
The archive is only needed once to seed source/rabbit_original.glb.
"""
from pathlib import Path
import hashlib
import json
import zipfile
import math
import heapq
import bpy
import bmesh
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'assets/models/companions/rabbit'
SOURCE = OUT / 'source/rabbit_original.glb'
ARCHIVE = ROOT / 'assets/models/wild-rabbit-textured-animal.zip'
OUT.mkdir(parents=True, exist_ok=True)
SOURCE.parent.mkdir(exist_ok=True)
(SOURCE.parent / '.gdignore').write_bytes(b'')
if not SOURCE.exists():
    with zipfile.ZipFile(ARCHIVE) as archive:
        SOURCE.write_bytes(archive.read('source/rabbit.glb'))
protected = [ROOT / 'assets/models/companions/bunny/bunny.glb',
             ROOT / 'assets/models/companions/bunny/source/bunny.blend',
             ROOT / 'assets/models/fox/bake3d-fox-animated.glb',
             ROOT / 'scripts/characters/fox_animator.gd']
original_hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(SOURCE))
skin = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
skin.name = 'Rabbit skinned character'
skin.data.name = 'Wild Rabbit original textured surface'
# Source is Z-up after import. Match the other pets' metre scale and floor origin.
floor = min(v.co.z for v in skin.data.vertices)
for vertex in skin.data.vertices:
    vertex.co = (vertex.co - Vector((0, 0, floor))) * .70
# Weld only coincident geometric vertices. Per-corner UVs retain the original atlas.
bm = bmesh.new()
bm.from_mesh(skin.data)
bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
bm.to_mesh(skin.data)
closed = all(e.is_manifold for e in bm.edges)
bm.free()
skin.data.update()
assert closed, 'The input surface must remain closed after welding.'
for face in skin.data.polygons:
    face.use_smooth = True


# The supplied rabbit is posed with its torso turned 22.5 degrees and its face
# turned -12 degrees, with different lateral offsets. Align their measured
# sagittal planes BEFORE heat binding, preserving UVs and all surface details.
# Values were fitted by reflecting the torso/head surface against itself.
ALIGNMENT = {
    'body': {'yaw_degrees': 22.5, 'center_x': -.060, 'center_y': .20},
    'head': {'yaw_degrees': -12.0, 'center_x': .076, 'center_y': -.47},
    'neck_blend_y': [-.08, -.34],
}
coordinates = np.array([v.co[:] for v in skin.data.vertices])

def straighten(points, plane):
    angle = math.radians(-plane['yaw_degrees'])
    c, s = math.cos(angle), math.sin(angle)
    center = np.array([plane['center_x'], plane['center_y'], 0.])
    rotation = np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]])
    return (points - center) @ rotation + np.array([0, plane['center_y'], 0.])

blend = np.clip((-.08 - coordinates[:, 1]) / .26, 0, 1)
blend = (blend * blend * (3 - 2 * blend))[:, None]
coordinates = (straighten(coordinates, ALIGNMENT['body']) * (1 - blend)
               + straighten(coordinates, ALIGNMENT['head']) * blend)

# The original standing pose also has staggered, off-centre paws. Centre each
# sole under its own leg, fading the small correction along the surface into
# the ankle/calf. Geodesic falloff cannot pull the neighbouring leg with it.
adjacency = [[] for _ in coordinates]
for edge in skin.data.edges:
    a, b = edge.vertices
    distance = float(np.linalg.norm(coordinates[a] - coordinates[b]))
    adjacency[a].append((b, distance))
    adjacency[b].append((a, distance))
seen = set()
feet = []
for i in range(len(coordinates)):
    if i in seen or coordinates[i, 2] >= .13:
        continue
    stack = [i]
    seen.add(i)
    component = []
    while stack:
        vertex = stack.pop()
        component.append(vertex)
        for neighbour, _ in adjacency[vertex]:
            if neighbour not in seen and coordinates[neighbour, 2] < .13:
                seen.add(neighbour)
                stack.append(neighbour)
    if len(component) > 40:
        feet.append(component)
assert len(feet) == 4, 'Expected four independent anatomical paw soles.'
corrections = np.zeros_like(coordinates)
paw_alignment = []
for component in feet:
    points = coordinates[component]
    sole = points[points[:, 2] < .065]
    center = (sole.min(axis=0) + sole.max(axis=0)) * .5
    front = center[1] < -.1
    sign = 1 if center[0] > 0 else -1
    target = np.array([sign * (.10 if front else .20), -.26 if front else .18, center[2]])
    offset = target - center
    distances = np.full(len(coordinates), np.inf)
    distances[component] = 0.
    queue = [(0., index) for index in component]
    heapq.heapify(queue)
    while queue:
        distance, index = heapq.heappop(queue)
        if distance > distances[index]:
            continue
        for neighbour, length in adjacency[index]:
            candidate = distance + length
            if candidate < .24 and candidate < distances[neighbour]:
                distances[neighbour] = candidate
                heapq.heappush(queue, (candidate, neighbour))
    falloff = np.clip(distances / .24, 0, 1)
    falloff = 1 - falloff * falloff * (3 - 2 * falloff)
    corrections += falloff[:, None] * offset
    paw_alignment.append({'leg': ('front' if front else 'hind') + ('.L' if sign > 0 else '.R'),
                          'source_sole_center': center.tolist(), 'target_sole_center': target.tolist()})
coordinates += corrections
for vertex, point in zip(skin.data.vertices, coordinates):
    vertex.co = point
skin.data.update()


def activate(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# This rest cage follows the new mesh, rather than stretching it onto Bunny's cage.
# All names and global axes match bunny_animator.gd / rabbit_animator.gd.
armature = bpy.data.armatures.new('Rabbit anatomical skeleton')
rig = bpy.data.objects.new('RabbitRig', armature)
bpy.context.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name, head, tail, parent=None):
    b = armature.edit_bones.new(name)
    b.head, b.tail = head, tail
    if parent:
        b.parent = armature.edit_bones[parent]
    b.use_connect = False
    return b


bone('root', (0, .18, .42), (0, .18, .52))
bone('spine', (0, .20, .54), (0, -.12, .58), 'root')
bone('chest', (0, -.12, .58), (0, -.24, .66), 'spine')
bone('neck', (0, -.24, .66), (0, -.33, .80), 'chest')
bone('head', (0, -.33, .80), (0, -.60, .77), 'neck')
for side, sign in [('L', 1), ('R', -1)]:
    bone('ear_base.' + side, (sign * .105, -.29, .92),
         (sign * .12, -.29, 1.10), 'head')
    bone('ear_tip.' + side, (sign * .12, -.29, 1.10),
         (sign * .13, -.29, 1.28), 'ear_base.' + side)
    bone('front_upper.' + side, (sign * .11, -.22, .51),
         (sign * .10, -.185, .27), 'chest')
    bone('front_shin.' + side, (sign * .10, -.185, .27),
         (sign * .10, -.245, .065), 'front_upper.' + side)
    bone('front_foot.' + side, (sign * .10, -.245, .065),
         (sign * .10, -.33, .028), 'front_shin.' + side)
    bone('hind_thigh.' + side, (sign * .20, .22, .51),
         (sign * .20, .12, .28), 'spine')
    bone('hind_shin.' + side, (sign * .20, .12, .28),
         (sign * .20, .33, .07), 'hind_thigh.' + side)
    bone('hind_foot.' + side, (sign * .20, .33, .07),
         (sign * .20, .11, .03), 'hind_shin.' + side)
bone('tail', (0, .47, .29), (0, .59, .26), 'spine')
bpy.ops.object.mode_set(mode='OBJECT')
# Root is a motion controller, not an anatomical region for heat weighting.
armature.bones['root'].use_deform = False
activate(skin)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type='ARMATURE_AUTO')
assert skin.parent == rig and len(skin.vertex_groups) >= 21, 'Heat binding failed.'
armature.bones['root'].use_deform = True
rig.show_in_front = True


def smooth(a, b, value):
    t = max(0., min(1., (value - a) / (b - a)))
    return t * t * (3 - 2 * t)


# Anatomical corrections protect thin ears, whiskers and paw soles from spillover.
# Heat weights keep smooth shoulder/hip transitions across the continuous surface.
names = [b.name for b in armature.bones]
name_index = {name: i for i, name in enumerate(names)}
weights = np.zeros((len(skin.data.vertices), len(names)))
for vertex in skin.data.vertices:
    row = weights[vertex.index]
    for group in vertex.groups:
        name = skin.vertex_groups[group.group].name
        if name in name_index:
            row[name_index[name]] = group.weight
    x, y, z = vertex.co
    side = 'L' if x >= 0 else 'R'
    # Keep the nose, eyes and very fine whiskers attached to the head as one face.
    head = smooth(-.29, -.43, y) * smooth(.52, .70, z)
    if head:
        row *= 1 - head
        row[name_index['head']] += head
    # Ear roots blend into the head; the upper halves can lag and twitch.
    ear = smooth(.91, 1.01, z)
    if ear:
        tip = smooth(1.03, 1.20, z)
        row *= 1 - ear
        row[name_index['ear_base.' + side]] += ear * (1 - tip)
        row[name_index['ear_tip.' + side]] += ear * tip
    sole = 1 - smooth(.055, .115, z)
    if sole:
        front = y < -.10
        row *= 1 - sole
        row[name_index[('front_foot.' if front else 'hind_foot.') + side]] += sole
    tail = smooth(.46, .55, y) * (1 - smooth(.35, .45, z))
    if tail:
        row *= 1 - tail
        row[name_index['tail']] += tail
    assert row.sum() > 1e-8, 'Unweighted vertex %s' % vertex.index
    keep = np.argsort(row)[-4:]
    discard = np.ones(len(row), dtype=bool)
    discard[keep] = False
    row[discard] = 0
    row /= row.sum()
for group in list(skin.vertex_groups):
    skin.vertex_groups.remove(group)
groups = [skin.vertex_groups.new(name=name) for name in names]
for i, row in enumerate(weights):
    for j in np.flatnonzero(row > 1e-7):
        groups[j].add([i], float(row[j]), 'REPLACE')

# Retain detailed 2K fur colour, reduce normal/roughness to 1K and repack source
# images at sensible compression. No texture baking or UV changes are necessary.
texture_report = []
for i, image in enumerate(list(bpy.data.images)):
    if image.name == 'Render Result':
        continue
    kind = ['albedo', 'roughness', 'normal'][i]
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    # Imported packed images can retain their original encoder despite a changed
    # file_format. A fresh 8-bit datablock makes the file's extension and bytes agree.
    replacement = bpy.data.images.new(kind, width=width, height=height,
                                     alpha=False, float_buffer=False)
    replacement.colorspace_settings.name = image.colorspace_settings.name
    replacement.pixels.foreach_set(pixels)
    del pixels
    if kind != 'albedo':
        replacement.scale(1024, 1024)
    replacement.file_format = 'PNG'
    texture_path = OUT / ('rabbit_' + kind + '.png')
    replacement.filepath_raw = str(texture_path)
    replacement.save()
    assert texture_path.read_bytes().startswith(b'\x89PNG\r\n\x1a\n')
    image.user_remap(replacement)
    bpy.data.images.remove(image)
    replacement.name = kind
    replacement.pack()
    texture_report.append({'name': kind, 'size': list(replacement.size)})
material = skin.data.materials[0]
material.name = 'Rabbit natural fur'
# The original is opaque fur, so back-face rendering is unnecessary.
material.use_backface_culling = True

# Runtime animation is procedural. Provide a neutral clip for import/portraits and
# the existing controller's bind-pose initialisation, with exactly zero offset.
rig.animation_data_create()
rig.animation_data.action = bpy.data.actions.new('Idle')
for name in names:
    p = rig.pose.bones[name]
    p.rotation_mode = 'QUATERNION'
    p.rotation_quaternion = (1, 0, 0, 0)
    for frame in (1, 25):
        p.keyframe_insert(data_path='rotation_quaternion', frame=frame)
scene = bpy.context.scene
scene.frame_start, scene.frame_end, scene.render.fps = 1, 25, 24
scene.frame_set(1)
bpy.context.view_layer.update()
activate(skin)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / 'source/rabbit.blend'))
bpy.ops.export_scene.gltf(filepath=str(OUT / 'rabbit.glb'), export_format='GLB',
    use_selection=True, export_yup=True, export_skins=True, export_animations=True,
    export_force_sampling=True, export_def_bones=True)
skin.data.calc_loop_triangles()
assert len(armature.bones) == 22
for vertex in skin.data.vertices:
    assert 1 <= len(vertex.groups) <= 4
    assert abs(sum(g.weight for g in vertex.groups) - 1) < 1e-5
assert original_hashes == {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
report = {
    'id': 'rabbit', 'generation': 'aligned_rigged_user_wild_rabbit_v2',
    'source': SOURCE.relative_to(ROOT).as_posix(),
    'source_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
    'credit': json.loads((SOURCE.parent / 'provenance.json').read_text(encoding='utf-8'))['credit'],
    'generator': 'tools/art/build_rabbit.py',
    'triangles': len(skin.data.loop_triangles), 'vertices_blender': len(skin.data.vertices),
    'bones': names, 'max_weights_per_vertex': 4,
    'textures': texture_report,
    'dimensions_blender_metres': [round(float(v), 4) for v in skin.dimensions],
    'nose_reference_blender': [0, -.625, .77],
    'geometry_alignment': ALIGNMENT,
    'paw_alignment': paw_alignment,
    'surface': 'Original closed textured mesh; coincident UV-split vertices welded without changing the atlas.',
    'binding': 'Anatomically fitted 22-bone heat binding with controlled ear, face, sole and tail weights.',
    'animation': 'Neutral Idle for import; procedural rabbit_animator.gd supplies all gameplay movement.',
    'protected_source_hashes': original_hashes
}
(OUT / 'model-info.json').write_bytes((json.dumps(report, indent=2) + '\n').encode('utf-8'))
print('RABBIT_BUILD_OK ' + json.dumps(report), flush=True)