"""Derive the winter arctic fox from the preserved original fox GLB.

python tools/art/build_arctic_fox.py
Standard library only. Keeps topology, UVs, skin, bind poses and animation bytes.
COLOR_0 stores face/ear/accent/nose masks, not vertex tint or transparency.
"""
from pathlib import Path
import hashlib
import json
import math
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/models/fox/bake3d-fox-animated.glb"
OUT = ROOT / "assets/models/companions/arctic_fox"
SOURCE_HASH = "aebb175a0c5dfb89329b6d73945820c74d5515f3a0d58036f129f80350eb02c2"


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def inverse(matrix):
    rows = [[matrix[c * 4 + r] for c in range(4)] + [float(c == r) for c in range(4)] for r in range(4)]
    for col in range(4):
        pivot = max(range(col, 4), key=lambda r: abs(rows[r][col]))
        rows[col], rows[pivot] = rows[pivot], rows[col]
        scale = rows[col][col]
        rows[col] = [v / scale for v in rows[col]]
        for row in range(4):
            if row != col:
                factor = rows[row][col]
                rows[row] = [a - factor * b for a, b in zip(rows[row], rows[col])]
    return [row[4:] for row in rows]


def build():
    original = SOURCE.read_bytes()
    assert hashlib.sha256(original).hexdigest() == SOURCE_HASH, "Review the source before rebuilding this derivative."
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20 + size])
    binary = bytearray(original[28 + size:])
    primitive = doc["meshes"][0]["primitives"][0]
    assert len(doc["meshes"]) == 1 and len(doc["meshes"][0]["primitives"]) == 1

    def accessor(index, code, width):
        item = doc["accessors"][index]
        view = doc["bufferViews"][item["bufferView"]]
        stride = struct.calcsize("<" + code * width)
        assert view.get("byteStride", stride) == stride
        offset = view.get("byteOffset", 0) + item.get("byteOffset", 0)
        return [struct.unpack_from("<" + code * width, binary, offset + i * stride) for i in range(item["count"])]

    def replace(index, values):
        item = doc["accessors"][index]
        view = doc["bufferViews"][item["bufferView"]]
        offset = view.get("byteOffset", 0) + item.get("byteOffset", 0)
        for i, value in enumerate(values):
            struct.pack_into("<fff", binary, offset + i * 12, *value)

    positions = accessor(primitive["attributes"]["POSITION"], "f", 3)
    normals = accessor(primitive["attributes"]["NORMAL"], "f", 3)
    joints = accessor(primitive["attributes"]["JOINTS_0"], "B", 4)
    weights = accessor(primitive["attributes"]["WEIGHTS_0"], "f", 4)
    skin = doc["skins"][0]
    names = [doc["nodes"][i]["name"] for i in skin["joints"]]
    matrices = accessor(skin["inverseBindMatrices"], "f", 16)
    centers = []
    for name in ["tail0", "tail1", "tail2", "tail3"]:
        inv = inverse(matrices[names.index(name)])
        centers.append(tuple(inv[i][3] for i in range(3)))

    def shape(p, influences):
        x, y, z = p
        head = influences.get("head", 0.0)
        tail = sum(v for k, v in influences.items() if k.startswith("tail"))
        body = sum(influences.get(k, 0.0) for k in ["hips", "spine0", "spine1", "chest", "neck"])
        # Plush torso conceals a little of the upper legs, without moving IK joints.
        xx = x * (1 + .16 * body)
        yy = y - .008 * body * (1 - smooth(.27, .36, y))
        zz = z
        # Fill cheeks and shorten the muzzle; preserve the painted eyes and nose.
        cheek = head * smooth(.35, .40, y) * (1 - smooth(.48, .53, y)) * (1 - smooth(.29, .35, z))
        xx *= 1 + .14 * cheek
        zz -= max(0.0, z - .28) * .20 * head
        # Flatten the tip's vertical derivative to round the smaller ear outline.
        ear = head * smooth(.025, .05, abs(x)) * (1 - smooth(.25, .29, z))
        if y > .49:
            t = min(1.0, (y - .49) / .16)
            target_y = .49 + .105 * math.sin(t * math.pi / 2)
            yy += (target_y - y) * ear
        # Enlarge the tail radially around its existing curved skeleton, not an
        # arbitrary straight axis. Keep its animated root continuous with the hips.
        if tail > .001:
            nearest, distance = None, float("inf")
            for a, b in zip(centers, centers[1:]):
                delta = [b[i] - a[i] for i in range(3)]
                t = min(1.0, max(0.0, sum((p[i] - a[i]) * delta[i] for i in range(3)) / sum(v*v for v in delta)))
                q = tuple(a[i] + delta[i] * t for i in range(3))
                d = sum((p[i] - q[i])**2 for i in range(3))
                if d < distance: nearest, distance = q, d
            fullness = (.12 + .22 * smooth(.12, .25, -z)) * tail
            xx += (x - nearest[0]) * fullness
            yy += (y - nearest[1]) * fullness
            zz += (z - nearest[2]) * fullness
        # Softer, fur-covered lower legs and paws, retaining their floor height.
        paw = (1 - head - tail - body) * (1 - smooth(.09, .17, y))
        center_x = .041 if x > 0 else -.041
        xx += (x - center_x) * .20 * max(0.0, paw)
        return (xx, yy, zz)

    output, out_normals, masks = [], [], bytearray()
    for p, normal, joint, weight in zip(positions, normals, joints, weights):
        influences = {names[j]: w for j, w in zip(joint, weight) if w > .00001}
        output.append(shape(p, influences))
        # Inverse-transpose of the local deformation Jacobian preserves authored
        # smooth normals across UV seams; no topology or skinning edits required.
        eps = .00001
        axes = []
        for axis in range(3):
            lo, hi = list(p), list(p)
            lo[axis] -= eps
            hi[axis] += eps
            a, b = shape(lo, influences), shape(hi, influences)
            axes.append([(b[i] - a[i]) / (2 * eps) for i in range(3)])
        def cross(a, b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
        cofactors = [cross(axes[1], axes[2]), cross(axes[2], axes[0]), cross(axes[0], axes[1])]
        n = [sum(normal[j] * cofactors[j][i] for j in range(3)) for i in range(3)]
        length = math.sqrt(sum(v*v for v in n))
        out_normals.append(tuple(v / length for v in n))
        x, y, z = p
        head = influences.get("head", 0.0)
        face = head * smooth(.26, .29, z) * (1 - smooth(.51, .55, y))
        ear = head * smooth(.49, .54, y) * smooth(.025, .05, abs(x)) * (1 - smooth(.25, .29, z))
        legs = sum(v for k, v in influences.items() if k.startswith(("thigh", "shin", "foot", "toe")))
        paws = legs * (1 - smooth(.075, .15, y))
        tail = sum(v for k, v in influences.items() if k.startswith("tail"))
        tail_tip = tail * smooth(.29, .36, -z)
        torso = sum(influences.get(k, 0.0) for k in ["chest", "neck", "spine1"])
        bib = torso * smooth(.13, .18, z) * (1 - smooth(.04, .075, abs(x)))
        bib *= smooth(.23, .27, y) * (1 - smooth(.36, .40, y)) * .72
        accent = max(paws, tail_tip, bib)
        nose = head * smooth(.365, .385, z)
        masks.extend(round(min(1.0, max(0.0, mask)) * 255) for mask in (face, ear, accent, nose))
    replace(primitive["attributes"]["POSITION"], output)
    replace(primitive["attributes"]["NORMAL"], out_normals)
    position_accessor = doc["accessors"][primitive["attributes"]["POSITION"]]
    position_accessor["min"] = [min(p[i] for p in output) for i in range(3)]
    position_accessor["max"] = [max(p[i] for p in output) for i in range(3)]
    while len(binary) % 4: binary.append(0)
    view_index = len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(masks), "target": 34962})
    binary.extend(masks)
    primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView": view_index, "componentType": 5121, "count": len(output), "type": "VEC4", "normalized": True})
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["meshes"][0]["name"] = "Winter arctic fox"
    doc["materials"][0]["name"] = "Winter coat masks"
    encoded = json.dumps(doc, separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded) % 4)
    binary.extend(b"\0" * (-len(binary) % 4))
    result = struct.pack("<III", 0x46546C67, 2, 28 + len(encoded) + len(binary))
    result += struct.pack("<II", len(encoded), 0x4E4F534A) + encoded
    result += struct.pack("<II", len(binary), 0x004E4942) + binary
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "arctic_fox.glb").write_bytes(result)
    info = {"source": SOURCE.relative_to(ROOT).as_posix(), "source_sha256": SOURCE_HASH,
            "vertices": len(output), "triangles": doc["accessors"][primitive["indices"]]["count"] // 3,
            "bones": len(skin["joints"]), "animations": [a["name"] for a in doc["animations"]],
            "bounds_min": position_accessor["min"], "bounds_max": position_accessor["max"],
            "coat": "Single-pass winter coat with smoky paws, tail tip, ears, chest bib and a dark nose.",
            "preserved": ["topology", "UVs", "skin weights", "bind matrices", "animation samplers"]}
    (OUT / "model-info.json").write_bytes((json.dumps(info, indent=2) + "\n").encode())
    assert SOURCE.read_bytes() == original
    print(json.dumps(info, indent=2))


if __name__ == "__main__":
    build()
