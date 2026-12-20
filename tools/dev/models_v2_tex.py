#!/usr/bin/env python3
"""v9.5 gate B: one shared, downsized base-colour texture per material of assets/models_v2.

LOD0 and LOD1 of each model carry the same embedded images (checked by hash). The game imports the GLBs
with their embedded images discarded (gltf/embedded_image_handling=0) and scripts/models_v2.gd puts these
files on the materials of both LODs, so each picture is in the APK once, VRAM-compressed (ETC2/ASTC).
Only the base colour is kept (it has the ambient occlusion baked in); normal and ORM maps are left out to
keep the APK under 85 MB. The pack v3 models (office_shop, post_depot, cargo_board, race_arch) were run
through this from the pack as delivered, then stripped of their pictures (tools/dev/strip_glb_images.py). Sizes: buildings 512 px, vehicle parts 256 px, small parts 128 px.

    python3 tools/dev/models_v2_tex.py          (needs Pillow)
"""
import io, json, os, struct, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
D = os.path.join(HERE, "..", "..", "assets", "models_v2")
OUT = os.path.join(D, "tex")
SIZE = {"ut_gate": 512, "ut_gate_booths": 512, "mehrabad_terminal": 512, "mehrabad_glass": 256,
        "azadi_stadium": 512, "azadi_seating": 512, "azadi_track": 256, "azadi_pitch": 512, "azadi_masts": 256,
        "motorbike_body": 512, "wheel_front": 256, "wheel_rear": 256, "handlebar": 256,
        "bicycle_frame": 256, "pedals": 128,
        # phase 4 (pack v3): the chapter 1 places; the blank sign panels take the game's Persian text
        "office_shop_main": 512, "office_shop_glass": 128, "post_depot_main": 512, "cargo_board_main": 256,
        "race_arch_main": 256, "sign_panel": 64}
MODELS = ["ut_gate", "mehrabad_terminal", "azadi_stadium", "motorbike_125", "bicycle",
          "office_shop", "post_depot", "cargo_board", "race_arch"]


def images(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    off = 20 + n + 8
    for im in j.get("images", []):
        bv = j["bufferViews"][im["bufferView"]]
        s = off + bv.get("byteOffset", 0)
        yield im["name"], b[s:s + bv["byteLength"]]


def main():
    os.makedirs(OUT, exist_ok=True)
    for m in MODELS:
        lod0 = dict(images(os.path.join(D, m + "_LOD0.glb")))
        lod1 = dict(images(os.path.join(D, m + "_LOD1.glb")))
        if not lod0:
            print(m + ": no embedded pictures (stripped with strip_glb_images.py), tex/ kept as it is")
            continue
        if {k: v for k, v in lod0.items() if k.endswith("_base")} != {k: v for k, v in lod1.items() if k.endswith("_base")}:
            sys.exit(m + ": LOD0 and LOD1 base colour images differ")
        for name, data in lod0.items():
            if not name.endswith("_base"):
                continue
            mat = name[:-5]
            px = SIZE[mat]
            im = Image.open(io.BytesIO(data))
            im = im.convert("RGBA" if "A" in im.getbands() and im.getextrema()[3][0] < 255 else "RGB")
            im = im.resize((px, px), Image.LANCZOS)
            prefix = "" if mat.startswith(m.split("_")[0]) else m + "_"   # wheel_front of the bike vs the motorbike
            out = os.path.join(OUT, prefix + name + ".png")
            im.save(out, optimize=True)
            print(os.path.relpath(out, D), im.mode, px)


if __name__ == "__main__":
    main()
