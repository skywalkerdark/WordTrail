"""Build a spectral coat variant without changing the native wolf skin/rig/clips.

python tools/art/build_moon_wolf.py
Shares the existing wolf texture; only adds vertex region masks and a new material.
"""
from pathlib import Path
import copy
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/companions/wolf/wolf.glb"
OUT = ROOT / "assets/models/companions/moon_wolf"
SOURCE_HASH = "18b9d3c5644ebbfaceca48b4abdcbd0088d337cb12fcb6f52b73338eecddbab3"


def build():
    original = SOURCE.read_bytes()
    assert hashlib.sha256(original).hexdigest() == SOURCE_HASH
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20 + size])
    data = original[28 + size:]
    pristine = copy.deepcopy(doc)
    primitive = doc["meshes"][0]["primitives"][0]

    def read(index, code, width):
        accessor = doc["accessors"][index]
        view = doc["bufferViews"][accessor["bufferView"]]
        width_bytes = struct.calcsize("<" + code * width)
        stride = view.get("byteStride", width_bytes)
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from("<" + code * width, data, offset + i * stride)
                for i in range(accessor["count"])]

    joints_accessor = doc["accessors"][primitive["attributes"]["JOINTS_0"]]
    joint_code = {5121: "B", 5123: "H"}[joints_accessor["componentType"]]
    joints = read(primitive["attributes"]["JOINTS_0"], joint_code, 4)
    weights = read(primitive["attributes"]["WEIGHTS_0"], "f", 4)
    names = [doc["nodes"][node]["name"] for node in doc["skins"][0]["joints"]]
    masks = bytearray()
    for joint, weight in zip(joints, weights):
        influence = {names[j]: w for j, w in zip(joint, weight)}
        head = sum(w for name, w in influence.items() if name.startswith(("head_", "nose_", "jaw_")))
        outline = sum(w for name, w in influence.items() if name.startswith(("ear_", "tail_", "hand_", "foot_", "Toe_", "fingers_")))
        eyes = sum(w for name, w in influence.items() if name.startswith(("eye_", "eyelid_")))
        masks.extend(round(min(1.0, max(0.0, value)) * 255) for value in (head, outline, eyes, 1.0))

    image_views = {image["bufferView"] for image in doc["images"]}
    assert all(a.get("bufferView") not in image_views and "sparse" not in a for a in doc["accessors"])
    binary, views, remap = bytearray(), [], {}
    for index, view in enumerate(doc["bufferViews"]):
        if index in image_views:
            continue
        binary.extend(b"\0" * (-len(binary) % 4))
        rewritten = copy.deepcopy(view)
        rewritten["byteOffset"] = len(binary)
        offset = view.get("byteOffset", 0)
        binary.extend(data[offset:offset + view["byteLength"]])
        remap[index] = len(views)
        views.append(rewritten)
    for accessor in doc["accessors"]:
        accessor["bufferView"] = remap[accessor["bufferView"]]
    assert len(doc["images"]) == 1
    doc["images"] = [{"uri": "../wolf/wolf_0.png"}]
    assert (OUT / doc["images"][0]["uri"]).resolve().is_file()
    doc["bufferViews"] = views
    binary.extend(b"\0" * (-len(binary) % 4))
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView": len(views), "componentType": 5121,
                             "count": len(joints), "type": "VEC4", "normalized": True})
    views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(masks), "target": 34962})
    binary.extend(masks)
    binary.extend(b"\0" * (-len(binary) % 4))
    doc["buffers"][0]["byteLength"] = len(binary)
    for key in ["nodes", "skins", "animations"]:
        assert doc[key] == pristine[key]
    encoded = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    encoded += b" " * (-len(encoded) % 4)
    result = struct.pack("<III", 0x46546C67, 2, 28 + len(encoded) + len(binary))
    result += struct.pack("<II", len(encoded), 0x4E4F534A) + encoded
    result += struct.pack("<II", len(binary), 0x004E4942) + binary
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "moon_wolf.glb").write_bytes(result)
    source_info = json.loads((SOURCE.parent / "model-info.json").read_text(encoding="utf-8"))
    credit = source_info["credit"]
    credit["changes"] = "Derived spectral wolf: translucent silver-blue shader, luminous eyes, glints and retracting ear/tail ribbons. Native skin, 48 bones and all eight animation clips preserved."
    info = {"id": "moon_wolf", "source": SOURCE.relative_to(ROOT).as_posix(),
            "source_sha256": SOURCE_HASH, "generator": "tools/art/build_moon_wolf.py",
            "triangles": 3176, "vertices": len(joints), "bones": names,
            "nose_reference_godot": source_info["nose_reference_godot"],
            "textures": "Shares ../wolf/wolf_0.png; no duplicate texture.",
            "animation": "Unmodified native wolf clips and shared wolf_animator.gd.",
            "material": "moon_wolf_coat.gdshader via moon_wolf_post_import.gd; COLOR_0 stores region masks.",
            "credit": credit}
    (OUT / "model-info.json").write_bytes((json.dumps(info, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))
    assert SOURCE.read_bytes() == original
    print("MOON WOLF: %d vertices, 3176 triangles, 48 joints, 8 native clips; %d bytes, shared texture." % (len(joints), len(result)))


if __name__ == "__main__":
    build()
