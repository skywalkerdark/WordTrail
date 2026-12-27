"""Create a golden stag variant without editing the approved original stag.

python tools/art/build_golden_stag.py
Geometry, skin, UVs and animations stay exact. Textures are shared via relative
URIs; vertex RGBA stores face, antler, hoof and nose masks for Godot's material.
"""
from pathlib import Path
import copy
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/companions/stag/stag.glb"
OUT = ROOT / "assets/models/companions/golden_stag"
SOURCE_HASH = "058f3b4169b59e41293102f303bf46647eb25b16436d49196109261f8ac370dc"


def smooth(a, b, value):
    t = min(1., max(0., (value - a) / (b - a)))
    return t * t * (3 - 2 * t)


def build():
    original = SOURCE.read_bytes()
    assert hashlib.sha256(original).hexdigest() == SOURCE_HASH
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20+size])
    data = original[28+size:]
    primitive = doc["meshes"][0]["primitives"][0]

    def read(index, code, width):
        accessor = doc["accessors"][index]
        view = doc["bufferViews"][accessor["bufferView"]]
        stride = struct.calcsize("<" + code * width)
        assert view.get("byteStride", stride) == stride
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from("<"+code*width, data, offset+i*stride) for i in range(accessor["count"])]

    positions = read(primitive["attributes"]["POSITION"], "f", 3)
    joints = read(primitive["attributes"]["JOINTS_0"], "B", 4)
    weights = read(primitive["attributes"]["WEIGHTS_0"], "f", 4)
    names = [doc["nodes"][index]["name"] for index in doc["skins"][0]["joints"]]
    masks = bytearray()
    for (x,y,z), joint, weight in zip(positions, joints, weights):
        influence = {names[j]: w for j,w in zip(joint,weight)}
        head = influence.get("head",0.)
        ears = sum(v for k,v in influence.items() if k.startswith("ear_"))
        face = head * (1-smooth(1.44,1.55,y))
        antler = head * smooth(1.44,1.56,y) * (1-ears)
        hooves = (1-head-ears) * (1-smooth(.08,.16,y))
        nose = head * smooth(.75,.82,z) * (1-smooth(.04,.085,abs(x)))
        nose *= 1-smooth(.03,.09,abs(y-1.24))
        masks.extend(round(min(1.,max(0.,v))*255) for v in (face,antler,hooves,nose))

    # Keep one copy of the existing albedo image in the project.
    image_views = {image["bufferView"] for image in doc["images"]}
    assert all(a.get("bufferView") not in image_views and "sparse" not in a for a in doc["accessors"])
    binary, views, remap = bytearray(), [], {}
    for index, view in enumerate(doc["bufferViews"]):
        if index in image_views: continue
        binary.extend(b"\0" * (-len(binary)%4))
        rewritten = copy.deepcopy(view)
        rewritten["byteOffset"] = len(binary)
        offset = view.get("byteOffset",0)
        binary.extend(data[offset:offset+view["byteLength"]])
        remap[index] = len(views)
        views.append(rewritten)
    for accessor in doc["accessors"]:
        if "bufferView" in accessor: accessor["bufferView"] = remap[accessor["bufferView"]]
    for image in doc["images"]:
        name = image["name"]
        image.clear()
        image.update({"name":name,"uri":"../stag/stag_%s.jpg" % name})
        assert (OUT / image["uri"]).resolve().is_file()
    doc["bufferViews"] = views
    binary.extend(b"\0" * (-len(binary)%4))
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView":len(views),"componentType":5121,
                            "count":len(positions),"type":"VEC4","normalized":True})
    views.append({"buffer":0,"byteOffset":len(binary),"byteLength":len(masks),"target":34962})
    binary.extend(masks)
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["meshes"][0]["name"] = "Golden stag shared original surface"
    encoded = json.dumps(doc,separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded)%4)
    binary.extend(b"\0" * (-len(binary)%4))
    result = struct.pack("<III",0x46546C67,2,28+len(encoded)+len(binary))
    result += struct.pack("<II",len(encoded),0x4E4F534A)+encoded
    result += struct.pack("<II",len(binary),0x004E4942)+binary
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT / "golden_stag.glb").write_bytes(result)
    credit = json.loads((SOURCE.parent / "model-info.json").read_text())["credit"]
    credit["changes"] += " Separate golden material, emissive antlers, lightweight halo/sparkles and shared original texture."
    info = {"id":"golden_stag","source":SOURCE.relative_to(ROOT).as_posix(),
            "source_sha256":SOURCE_HASH,"generator":"tools/art/build_golden_stag.py",
            "triangles":doc["accessors"][primitive["indices"]]["count"]//3,
            "vertices":len(positions),"bones":names,"nose_reference_godot":[0.0,1.24,0.82],
            "textures":"Shared original stag albedo JPG.",
            "animation":"Unmodified stag gait/IK parameters and original bind poses.",
            "material":"gold_coat.gdshader via golden_stag_post_import.gd; vertex RGBA contains masks, not transparency.",
            "credit":credit}
    (OUT / "model-info.json").write_bytes((json.dumps(info,indent=2)+"\n").encode())
    assert SOURCE.read_bytes() == original
    print("GOLDEN STAG: %d triangles, %d vertices; %d bytes, shared textures." % (info["triangles"],len(positions),len(result)))


if __name__ == "__main__": build()
