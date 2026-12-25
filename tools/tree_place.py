#!/usr/bin/env python3
"""Phase 10cj step 4: places the owner's two low-poly park trees (assets/models_sk/tree_park_1/2.glb) offline.

Parks (park-local, like tools/park_models_place.py): on the lawns of Laleh (r 80) and Eram (r 105), 7 m
inside the lawn's edge, off the kept circles (Eram's wheel, lake and sign) and 3 m off every park model's
footprint, 7 m apart. Boulevards (world): on the sidewalk strip of streets named "بلوار ...", 1.6 m past the
asphalt edge, every 30 m, at most 3 a street; the trunk (0.4 m round) at least 0.5 m from any asphalt and
0.3 m from any building box, 1.5 m off every street kit prop and neighbourhood block, outside Azadi Square
and its avenues, 7 m from other trees. Random model, yaw and scale 0.7-1.3 (seeded).

Writes assets/map/park_trees.json: {"parks": {park id: [[model, x, z, yaw, scale], ...]},
"boulevards": [[model, x, z, yaw, scale], ...]}.
Run from the repo root: python3 tools/tree_place.py
"""
import glob
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import street_kit_place as K  # noqa: E402
import park_models_place as P  # noqa: E402

OUT = "assets/map/park_trees.json"
MODELS = ["tree_park_1", "tree_park_2"]
PARK_TREES = {"laleh_park": 14, "eram_park": 18}
TRUNK = 0.4
SPACING = 7.0
BLV_STEP = 30.0
BLV_OFF = 1.6
BLV_PER_ROAD = 3
BLV_CAP = 45


def park_trees(rng):
    pm = json.load(open("assets/map/park_models.json"))
    out = {}
    for pid, n in PARK_TREES.items():
        r, keep, _ = P.PARKS[pid]
        boxes = [P.obb(P.bounds(m), x, z, yaw, 3.0) for m, x, z, yaw in pm["parks"].get(pid, [])]
        cands = []
        for i in range(-int(r), int(r) + 1, 2):
            for k in range(-int(r), int(r) + 1, 2):
                if math.hypot(i, k) > r - 7.0:
                    continue
                if any(math.hypot(i - kx, k - kz) < kr + 2.0 for kx, kz, kr in keep):
                    continue
                pt = (i, k, 0.6, 0.6, 0.0)
                if any(P.obb_overlap(pt, b) for b in boxes):
                    continue
                cands.append((i, k))
        rng.shuffle(cands)
        got = []
        for x, z in cands:
            if len(got) >= n:
                break
            if any(math.hypot(x - g[1], z - g[2]) < SPACING for g in got):
                continue
            got.append([rng.choice(MODELS), float(x), float(z), round(rng.uniform(0, math.tau), 4), round(rng.uniform(0.7, 1.3), 3)])
        out[pid] = got
    return out


def boulevard_trees(rng, tiles, ix):
    kit = []
    for f in glob.glob("assets/map/k_*.json"):
        for kind, items in json.load(open(f)).items():
            for it in items:
                kit.append((it[0], it[1]))
    blocks = json.load(open("assets/map/park_models.json"))["blocks"]
    for b in blocks:
        kit.append((b[1], b[2]))   # blocks: 25 m clear below
    roads = {}
    for fn, t in tiles.items():
        for r in t["roads"]:
            if len(r) > 3 and isinstance(r[3], str) and r[3].startswith("بلوار"):
                roads.setdefault(r[3], []).append(r)
    names = sorted(roads)
    rng.shuffle(names)
    out = []
    for name in names:
        if len(out) >= BLV_CAP:
            break
        got = 0
        for r in roads[name]:
            hw = float(r[1]) * 0.5
            pts = r[2]
            carry = BLV_STEP * 0.5
            for i in range(1, len(pts) // 2):
                if got >= BLV_PER_ROAD or len(out) >= BLV_CAP:
                    break
                ax, az, bx, bz = pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1]
                L = math.hypot(bx - ax, bz - az)
                if L < 1.0:
                    continue
                ux, uz = (bx - ax) / L, (bz - az) / L
                s = carry
                while s < L and got < BLV_PER_ROAD and len(out) < BLV_CAP:
                    cx, cz = ax + ux * s, az + uz * s
                    side = 1.0 if (got + i) % 2 == 0 else -1.0
                    x = cx - uz * (hw + BLV_OFF) * side
                    z = cz + ux * (hw + BLV_OFF) * side
                    s += BLV_STEP
                    if not K.kit_free(x, z):
                        continue
                    ring = [(x + TRUNK * math.cos(a), z + TRUNK * math.sin(a)) for a in [k * math.pi / 4 for k in range(8)]] + [(x, z)]
                    if any(ix.asphalt_gap(px, pz) < K.ASPHALT_GAP for px, pz in ring):
                        continue
                    if any(ix.building_gap(px, pz) < K.BUILDING_GAP for px, pz in ring):
                        continue
                    if any(math.hypot(kx - x, kz - z) < 1.5 for kx, kz in kit if abs(kx - x) < 30 and abs(kz - z) < 30):
                        continue
                    if any(math.hypot(b[1] - x, b[2] - z) < 25.0 for b in blocks):
                        continue
                    if any(math.hypot(o[1] - x, o[2] - z) < SPACING for o in out):
                        continue
                    out.append([rng.choice(MODELS), round(x, 2), round(z, 2), round(rng.uniform(0, math.tau), 4), round(rng.uniform(0.7, 1.3), 3)])
                    got += 1
                carry = s - L
    return out


def verify(blv, ix):
    worst_a = min(min(ix.asphalt_gap(x + TRUNK * math.cos(a), z + TRUNK * math.sin(a)) for a in [k * math.pi / 4 for k in range(8)]) for _, x, z, _, _ in blv)
    worst_b = min(min(ix.building_gap(x + TRUNK * math.cos(a), z + TRUNK * math.sin(a)) for a in [k * math.pi / 4 for k in range(8)]) for _, x, z, _, _ in blv)
    return worst_a, worst_b


def main():
    rng = random.Random(10304)
    tiles = K.load()
    ix = K.Index(tiles)
    parks = park_trees(rng)
    blv = boulevard_trees(rng, tiles, ix)
    json.dump({"parks": parks, "boulevards": blv}, open(OUT, "w"), ensure_ascii=False, separators=(",", ":"))
    for pid, items in parks.items():
        print("PARK", pid, len(items))
    a, b = verify(blv, ix) if blv else (0, 0)
    print("BOULEVARDS %d worst asphalt gap %.2f m, building gap %.2f m" % (len(blv), a, b))


if __name__ == "__main__":
    main()
