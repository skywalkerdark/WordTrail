"""Create a moon fawn variant without editing the approved original fawn.

python tools/art/build_moon_fawn.py
Geometry, skin, UVs and animations stay exact. Textures are shared via relative
URIs; vertex RGBA stores face, spotted back, silver bib and dark-tip masks for Godot's material.
"""
from pathlib import Path
import copy
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/companions/fawn/fawn.glb"
OUT = ROOT / "assets/models/companions/moon_fawn"
SOURCE_HASH = "9a7ea3e1ea61180442f821ef47737b1c6a1cbc67a1ab7dfbd89645e7c5aeeb0c"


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
        torso = sum(v for k,v in influence.items() if k in ("root","spine","chest"))
        back = torso * smooth(.65,.88,y) * (1-smooth(.12,.38,z))
        bib = torso * smooth(.10,.26,z) * (1-smooth(.14,.26,abs(x)))
        belly = torso * (1-smooth(.66,.88,y))
        pale = max(bib,belly)
        hooves = (1-head-ears) * (1-smooth(.065,.14,y))
        ear_tips = ears * smooth(1.49,1.60,y) * .8
        nose = head * smooth(.77,.84,z) * (1-smooth(.035,.075,abs(x)))
        nose *= 1-smooth(.035,.10,abs(y-1.23))
        dark = max(hooves,ear_tips,nose)
        masks.extend(round(min(1.,max(0.,v))*255) for v in (head,back,pale,dark))

    # Keep one copy of the existing albedo, normal and roughness images in the project.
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
        image.update({"name":name,"uri":"../fawn/fawn_%s.%s" % (name,"jpg" if name == "albedo" else "png")})
        assert (OUT / image["uri"]).resolve().is_file()
    doc["bufferViews"] = views
    binary.extend(b"\0" * (-len(binary)%4))
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView":len(views),"componentType":5121,
                            "count":len(positions),"type":"VEC4","normalized":True})
    views.append({"buffer":0,"byteOffset":len(binary),"byteLength":len(masks),"target":34962})
    binary.extend(masks)
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["meshes"][0]["name"] = "Moon fawn shared original surface"
    encoded = json.dumps(doc,separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded)%4)
    binary.extend(b"\0" * (-len(binary)%4))
    result = struct.pack("<III",0x46546C67,2,28+len(encoded)+len(binary))
    result += struct.pack("<II",len(encoded),0x4E4F534A)+encoded
    result += struct.pack("<II",len(binary),0x004E4942)+binary
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT / "moon_fawn.glb").write_bytes(result)
    credit = json.loads((SOURCE.parent / "model-info.json").read_text())["credit"]
    credit["changes"] += " Separate lavender/silver material, shimmering original spots and lightweight silver glints; shared original textures."
    info = {"id":"moon_fawn","source":SOURCE.relative_to(ROOT).as_posix(),
            "source_sha256":SOURCE_HASH,"generator":"tools/art/build_moon_fawn.py",
            "triangles":doc["accessors"][primitive["indices"]]["count"]//3,
            "vertices":len(positions),"bones":names,"nose_reference_godot":[0.0,1.287,0.891],
            "textures":"Shared original fawn albedo JPG, normal PNG and roughness PNG.",
            "animation":"Unmodified fawn_animator.gd gait/IK parameters and original bind poses.",
            "material":"moon_coat.gdshader via moon_fawn_post_import.gd; vertex RGBA contains masks, not transparency.",
            "credit":credit}
    (OUT / "model-info.json").write_bytes((json.dumps(info,indent=2)+"\n").encode())
    assert SOURCE.read_bytes() == original
    print("MOON FAWN: %d triangles, %d vertices; %d bytes, shared textures." % (info["triangles"],len(positions),len(result)))


if __name__ == "__main__": build()
