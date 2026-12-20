#!/usr/bin/env python3
"""Phase 4: drops the embedded pictures from a GLB (the game puts the shared, downsized base colour from
assets/models_v2/tex on the materials, see scripts/models_v2.gd), so the default import adds no textures
to the APK and no .import file has to be kept for it. Geometry and material names/factors are kept.

    python3 tools/dev/strip_glb_images.py in.glb out.glb
"""
import json, struct, sys


def strip(src, dst):
    b = open(src, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    binc = b[20 + n + 8:]
    for m in j.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        for k in ("baseColorTexture", "metallicRoughnessTexture"):
            pbr.pop(k, None)
        for k in ("normalTexture", "occlusionTexture", "emissiveTexture"):
            m.pop(k, None)
    for k in ("images", "textures", "samplers"):
        j.pop(k, None)
    used = sorted({a["bufferView"] for a in j["accessors"] if "bufferView" in a})
    out = bytearray()
    remap = {}
    views = []
    for i in used:
        bv = dict(j["bufferViews"][i])
        s = bv.get("byteOffset", 0)
        data = binc[s:s + bv["byteLength"]]
        while len(out) % 4:
            out.append(0)
        bv["byteOffset"] = len(out)
        out += data
        remap[i] = len(views)
        views.append(bv)
    while len(out) % 4:
        out.append(0)
    j["bufferViews"] = views
    for a in j["accessors"]:
        if "bufferView" in a:
            a["bufferView"] = remap[a["bufferView"]]
    j["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


if __name__ == "__main__":
    strip(sys.argv[1], sys.argv[2])
