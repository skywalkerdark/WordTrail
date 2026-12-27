"""Create a pink rabbit variant without editing the approved original rabbit.

python tools/art/build_pink_rabbit.py
Geometry, skin, UVs and animations stay exact. Textures are shared via relative
URIs; vertex RGBA stores eye, ear, pale-fur and nose masks for Godot's material.
"""
from pathlib import Path
import copy
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/companions/rabbit/rabbit.glb"
OUT = ROOT / "assets/models/companions/pink_rabbit"
SOURCE_HASH = "dbf0ebdd27df248e57cba5411b3eca63a9f35c115613b0ff419ef7d1c3e04534"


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
        eye_distance = ((abs(x)-.085)/.045)**2 + ((y-.87)/.055)**2 + ((z-.46)/.05)**2
        eyes = head * (1-smooth(.65,1.25,eye_distance))
        ear = sum(v for k,v in influence.items() if k.startswith("ear_"))
        tail = influence.get("tail",0.)
        paws = (1 - smooth(.06,.18,y)) * (1-head-ear-tail)
        bib = (1-head-ear-tail) * smooth(.14,.25,z) * (1-smooth(.12,.20,abs(x)))
        bib *= smooth(.34,.48,y) * (1-smooth(.71,.80,y))
        pale = max(tail, paws*.75, bib*.75)
        nose = head * smooth(.55,.60,z) * (1-smooth(.028,.058,abs(x)))
        nose *= 1-smooth(.025,.06,abs(y-.77))
        masks.extend(round(min(1.,max(0.,v))*255) for v in (eyes,ear,pale,nose))

    # Keep one copy of the existing normal/albedo/roughness images in the project.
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
        image.update({"name":name,"uri":"../rabbit/rabbit_%s.png" % name})
        assert (OUT / image["uri"]).resolve().is_file()
    doc["bufferViews"] = views
    binary.extend(b"\0" * (-len(binary)%4))
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView":len(views),"componentType":5121,
                            "count":len(positions),"type":"VEC4","normalized":True})
    views.append({"buffer":0,"byteOffset":len(binary),"byteLength":len(masks),"target":34962})
    binary.extend(masks)
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["meshes"][0]["name"] = "Pink rabbit shared original surface"
    encoded = json.dumps(doc,separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded)%4)
    binary.extend(b"\0" * (-len(binary)%4))
    result = struct.pack("<III",0x46546C67,2,28+len(encoded)+len(binary))
    result += struct.pack("<II",len(encoded),0x4E4F534A)+encoded
    result += struct.pack("<II",len(binary),0x004E4942)+binary
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT / "pink_rabbit.glb").write_bytes(result)
    credit = json.loads((SOURCE.parent / "model-info.json").read_text())["credit"]
    credit["changes"] += " Separate fantasy pink material with per-vertex fur/ear/nose masks; shared original textures."
    info = {"id":"pink_rabbit","source":SOURCE.relative_to(ROOT).as_posix(),
            "source_sha256":SOURCE_HASH,"generator":"tools/art/build_pink_rabbit.py",
            "triangles":doc["accessors"][primitive["indices"]]["count"]//3,
            "vertices":len(positions),"bones":names,
            "textures":"Shared original rabbit albedo, normal and roughness PNG files.",
            "animation":"Unmodified rabbit_animator.gd and original bind poses.",
            "material":"pink_coat.gdshader via pink_rabbit_post_import.gd; vertex RGBA contains masks, not transparency.",
            "credit":credit}
    (OUT / "model-info.json").write_bytes((json.dumps(info,indent=2)+"\n").encode())
    assert SOURCE.read_bytes() == original
    print("PINK RABBIT: %d triangles, %d vertices; %d bytes, shared textures." % (info["triangles"],len(positions),len(result)))


if __name__ == "__main__": build()
