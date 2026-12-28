"""Create a spectral moon-rabbit variant from the approved original rabbit.

python tools/art/build_moon_rabbit.py
Geometry, skin, UVs and animations stay exact. Textures are shared through
relative URIs; vertex RGBA stores subtle spectral region masks.
"""
from pathlib import Path
import copy
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/companions/rabbit/rabbit.glb"
OUT = ROOT / "assets/models/companions/moon_rabbit"
SOURCE_HASH = "dbf0ebdd27df248e57cba5411b3eca63a9f35c115613b0ff419ef7d1c3e04534"


def smooth(a, b, value):
    t = min(1.0, max(0.0, (value - a) / (b - a)))
    return t * t * (3 - 2 * t)


def build():
    original = SOURCE.read_bytes()
    assert hashlib.sha256(original).hexdigest() == SOURCE_HASH
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20 + size])
    data = original[28 + size:]
    primitive = doc["meshes"][0]["primitives"][0]

    def read(index, code, width):
        accessor = doc["accessors"][index]
        view = doc["bufferViews"][accessor["bufferView"]]
        stride = struct.calcsize("<" + code * width)
        assert view.get("byteStride", stride) == stride
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from("<" + code * width, data, offset + i * stride)
                for i in range(accessor["count"])]

    positions = read(primitive["attributes"]["POSITION"], "f", 3)
    joints = read(primitive["attributes"]["JOINTS_0"], "B", 4)
    weights = read(primitive["attributes"]["WEIGHTS_0"], "f", 4)
    names = [doc["nodes"][index]["name"] for index in doc["skins"][0]["joints"]]
    masks = bytearray()
    for (x, y, z), joint, weight in zip(positions, joints, weights):
        influence = {names[j]: w for j, w in zip(joint, weight)}
        head = influence.get("head", 0.0)
        ear = sum(v for k, v in influence.items() if k.startswith("ear_"))
        tail = influence.get("tail", 0.0)
        back = max(influence.get("spine", 0.0), influence.get("chest", 0.0))
        aura = head * smooth(0.52, 0.68, z) * (1.0 - smooth(0.025, 0.055, abs(x)))
        silhouette = max(ear * 0.9, tail * 0.8, back * 0.55)
        face = head * (1.0 - smooth(0.25, 0.42, y))
        moon_tip = ear * (1.0 - smooth(-0.65, -0.05, y))
        masks.extend(round(min(1.0, max(0.0, v)) * 255)
                     for v in (face, silhouette, aura, moon_tip))

    image_views = {image["bufferView"] for image in doc["images"]}
    assert all(a.get("bufferView") not in image_views and "sparse" not in a
               for a in doc["accessors"])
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
        if "bufferView" in accessor:
            accessor["bufferView"] = remap[accessor["bufferView"]]
    for image in doc["images"]:
        name = image["name"]
        image.clear()
        image.update({"name": name, "uri": "../rabbit/rabbit_%s.png" % name})
        assert (OUT / image["uri"]).resolve().is_file()
    doc["bufferViews"] = views
    binary.extend(b"\0" * (-len(binary) % 4))
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({
        "bufferView": len(views),
        "componentType": 5121,
        "count": len(positions),
        "type": "VEC4",
        "normalized": True,
    })
    views.append({"buffer": 0, "byteOffset": len(binary),
                  "byteLength": len(masks), "target": 34962})
    binary.extend(masks)
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["meshes"][0]["name"] = "Moon rabbit shared original surface"
    encoded = json.dumps(doc, separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded) % 4)
    binary.extend(b"\0" * (-len(binary) % 4))
    result = struct.pack("<III", 0x46546C67, 2,
                         28 + len(encoded) + len(binary))
    result += struct.pack("<II", len(encoded), 0x4E4F534A) + encoded
    result += struct.pack("<II", len(binary), 0x004E4942) + binary
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "moon_rabbit.glb").write_bytes(result)
    credit = json.loads((SOURCE.parent / "model-info.json").read_text())["credit"]
    info = {
        "id": "moon_rabbit",
        "source": SOURCE.relative_to(ROOT).as_posix(),
        "source_sha256": SOURCE_HASH,
        "generator": "tools/art/build_moon_rabbit.py",
        "triangles": doc["accessors"][primitive["indices"]]["count"] // 3,
        "vertices": len(positions),
        "bones": names,
        "textures": "Shared original rabbit albedo, normal and roughness PNG files.",
        "animation": "Unmodified rabbit_animator.gd and original bind poses.",
        "material": "moon_rabbit_coat.gdshader via moon_rabbit_post_import.gd; vertex RGBA stores spectral-region masks.",
        "credit": credit,
    }
    (OUT / "model-info.json").write_bytes(
        (json.dumps(info, indent=2) + "\n").encode())
    assert SOURCE.read_bytes() == original
    print("MOON RABBIT: %d triangles, %d vertices; %d bytes, shared textures."
          % (info["triangles"], len(positions), len(result)))


if __name__ == "__main__":
    build()
