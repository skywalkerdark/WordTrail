"""Preserve the supplied fantasy wolf's skin, rig, texture and native clips.

python tools/art/build_fantasy_wolf.py
Only the Sketchfab centimetre wrapper is rescaled to WordTrail metres. The
animation JSON and binary payload remain byte-for-byte equivalent to the source.
"""
from pathlib import Path
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
FOLDER = ROOT / 'assets/models/companions/wolf'


def build():
    source = FOLDER / 'source/fantasy_wolf_animation.glb'
    raw = source.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    original_animations = json.dumps(doc['animations'], sort_keys=True)
    # The source is Y-up and +Z-forward already, but its outer FBX wrapper
    # scales a 1.89-unit animal down by 100. Keep all bind/clip transforms intact.
    wrapper = doc['nodes'][1]['matrix']
    for column in range(3):
        for row in range(3):
            wrapper[column * 4 + row] *= 75.0
    encoded = json.dumps(doc, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    encoded += b' ' * (-len(encoded) % 4)
    tail = raw[20 + size:]
    result = struct.pack('<III', 0x46546C67, 2, 20 + len(encoded) + len(tail))
    result += struct.pack('<II', len(encoded), 0x4E4F534A) + encoded + tail
    assert json.dumps(doc['animations'], sort_keys=True) == original_animations
    (FOLDER / 'wolf.glb').write_bytes(result)
    info = {
        'id': 'wolf', 'generation': 'native_animated_fantasy_wolf',
        'source': 'source/fantasy_wolf_animation.glb',
        'source_sha256': hashlib.sha256(raw).hexdigest(),
        'generator': 'tools/art/build_fantasy_wolf.py',
        'credit': {
            'author': 'blam', 'author_url': 'https://sketchfab.com/Blam577895',
            'attribution_basis': 'Author and CC BY 4.0 supplied by the user.',
            'license': 'CC-BY-4.0',
            'license_url': 'https://creativecommons.org/licenses/by/4.0/',
            'embedded_metadata': doc['asset']['extras'],
            'changes': 'Unit wrapper rescaled; original mesh, skeleton, texture and all eight clips preserved. Runtime blends Idle01 sniff upper body with walking legs.'
        },
        'triangles': 3176, 'bone_count': len(doc['skins'][0]['joints']),
        'bones': [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']],
        'nose_reference_godot': [0.0, 1.440383, 1.478901],
        'animations': [clip['name'] for clip in doc['animations']],
        'dimensions_metres': [0.748623, 1.420145, 2.544323],
        'animation_data_preserved': True,
        'binary_payload_sha256': hashlib.sha256(tail).hexdigest(),
    }
    (FOLDER / 'model-info.json').write_text(json.dumps(info, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Built fantasy wolf: 3176 triangles, 48 joints, 8 original clips.')


if __name__ == '__main__':
    build()
