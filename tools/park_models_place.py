#!/usr/bin/env python3
"""Phase 10cg: places the owner's park and neighbourhood pack (assets/models/park_neighborhoods) offline.

Park models go on the lawns of the two parks Places builds (park-local, the lawn a circle around the
park's index point): Laleh (r 80) and Eram (r 105, minus its Ferris wheel, lake and name sign). Each
model's footprint (its glTF bounds, node offset included, plus 2 m) stays inside the lawn 6 m from its
edge, off the kept circles and 3 m off every other model; a greedy search over a 3 m grid and 8 yaws.

Neighbourhood blocks go in their own areas (index.json areas): every footprint 1.5 m off any asphalt
and the sidewalk strips of main and side streets, 1.5 m off every building box, 1.5 m off every street
kit prop, 3 m off the other blocks, its long side turned to the nearest road.

Writes assets/map/park_models.json: {"parks": {park id: [[model, x, z, yaw], ...]},
"blocks": [[model, x, z, yaw], ...]} (yaw as Godot's Basis(Vector3.UP, yaw)).
Run from the repo root: python3 tools/park_models_place.py
"""
import glob
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import street_kit_place as K  # noqa: E402

DIR = "assets/models/park_neighborhoods"
OUT = "assets/map/park_models.json"
BOX = [-1e9, 1e9, -1e9, 1e9]

PARKS = {
    # id: (radius, [(x, z, keep radius)], models in order of placement)
    "eram_park": (105.0, [(40.0, -30.0, 30.0), (-30.0, 25.0, 40.0), (0.0, 98.0, 14.0)],
                  ["park_football_pitch", "park_futsal_cage", "park_basketball", "park_volleyball",
                   "park_skate", "park_tea_house", "park_entrance_gate", "park_furniture"]),
    "laleh_park": (80.0, [],
                   ["park_pond_fountain", "park_children_pool", "park_playground", "park_picnic",
                    "park_gym", "park_chess_tables", "park_statue", "park_furniture"]),
}

# neighbourhood: (area name in index.json or a point, models, count each)
HOODS = [
    ("اکباتان", None, [("block_ekbatan", 3)]),
    ("آپادانا", None, [("block_apadana", 3)]),
    ("پونک", None, [("block_punak", 3)]),
    ("تهرانسر", None, [("block_tehransar", 3)]),
    ("جنت‌آباد", (-1026.0, -2241.0, 300.0), [("block_jannatabad", 2)]),
    ("یافت‌آباد", None, [("row_yaftabad_furniture", 2), ("block_shahrak_valiasr", 2), ("quarter_south_brick", 2)]),
    ("کن", (-1723.0, -2012.0, 300.0), [("village_kan", 3)]),
]


def bounds(model):
    j = json.load(open(os.path.join(DIR, model + ".gltf")))
    x0 = z0 = 1e9
    x1 = z1 = -1e9
    for n in j["nodes"]:
        if "mesh" not in n:
            continue
        t = n.get("translation", [0, 0, 0])
        for p in j["meshes"][n["mesh"]]["primitives"]:
            a = j["accessors"][p["attributes"]["POSITION"]]
            x0 = min(x0, a["min"][0] + t[0])
            x1 = max(x1, a["max"][0] + t[0])
            z0 = min(z0, a["min"][2] + t[2])
            z1 = max(z1, a["max"][2] + t[2])
    return x0, z0, x1, z1


def corners(b, x, z, yaw, pad):
    x0, z0, x1, z1 = b
    cy, sy = math.cos(yaw), math.sin(yaw)
    out = []
    nx = max(2, int((x1 - x0 + 2 * pad) / 3.0) + 1)
    nz = max(2, int((z1 - z0 + 2 * pad) / 3.0) + 1)
    for i in range(nx + 1):
        for k in range(nz + 1):
            lx = x0 - pad + (x1 - x0 + 2 * pad) * i / nx
            lz = z0 - pad + (z1 - z0 + 2 * pad) * k / nz
            out.append((x + lx * cy + lz * sy, z - lx * sy + lz * cy))
    return out


def obb(b, x, z, yaw, pad):
    x0, z0, x1, z1 = b
    cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    cy, sy = math.cos(yaw), math.sin(yaw)
    return (x + cx * cy + cz * sy, z - cx * sy + cz * cy, (x1 - x0) * 0.5 + pad, (z1 - z0) * 0.5 + pad, yaw)


def obb_overlap(a, b):
    # separating axis test for two rotated rectangles
    def axes(r):
        cy, sy = math.cos(r[4]), math.sin(r[4])
        return [(cy, -sy), (sy, cy)]

    def proj(r, ax):
        cy, sy = math.cos(r[4]), math.sin(r[4])
        ux, uz = (cy, -sy)
        vx, vz = (sy, cy)
        c = r[0] * ax[0] + r[1] * ax[1]
        e = abs(ux * ax[0] + uz * ax[1]) * r[2] + abs(vx * ax[0] + vz * ax[1]) * r[3]
        return c - e, c + e

    for ax in axes(a) + axes(b):
        p0, p1 = proj(a, ax)
        q0, q1 = proj(b, ax)
        if p1 < q0 or q1 < p0:
            return False
    return True


def place_parks():
    out = {}
    for pid, (r, keep, models) in PARKS.items():
        done = []
        for m in models:
            b = bounds(m)
            best = None
            for i in range(-int(r), int(r) + 1, 3):
                for k in range(-int(r), int(r) + 1, 3):
                    for a in range(8):
                        yaw = a * math.pi / 8.0
                        pts = corners(b, i, k, yaw, 2.0)
                        if any(math.hypot(px, pz) > r - 6.0 for px, pz in pts):
                            continue
                        if any(math.hypot(px - kx, pz - kz) < kr for px, pz in pts for kx, kz, kr in keep):
                            continue
                        box = obb(b, i, k, yaw, 1.5)
                        if any(obb_overlap(box, d[4]) for d in done):
                            continue
                        # prefer spots near the lawn's ring so the middle stays open
                        score = -abs(math.hypot(i, k) - r * 0.55)
                        if best is None or score > best[0]:
                            best = (score, i, k, yaw, box)
            if best:
                done.append((m, best[1], best[2], best[3], best[4]))
        out[pid] = [[m, float(x), float(z), round(y, 4)] for m, x, z, y, _ in done]
    return out


def place_blocks(index, ix):
    kit = []
    for f in glob.glob("assets/map/k_*.json"):
        for kind, items in json.load(open(f)).items():
            for it in items:
                kit.append((it[0], it[1]))
    kg = {}
    for i, (x, z) in enumerate(kit):
        kg.setdefault((math.floor(x / 32), math.floor(z / 32)), []).append(i)

    def kit_gap(x, z):
        best = 1e9
        for gx in (-1, 0, 1):
            for gz in (-1, 0, 1):
                for i in kg.get((math.floor(x / 32) + gx, math.floor(z / 32) + gz), []):
                    best = min(best, math.hypot(kit[i][0] - x, kit[i][1] - z))
        return best

    global BOX
    BOX = index["box"]   # x0, x1, z0, z1: the blocks stay 20 m inside the map
    areas = {a["name"]: a for a in index["areas"]}
    placed = []
    report = []
    for name, pt, models in HOODS:
        if pt is None:
            a = areas[name]
            cx, cz, R = a["x"], a["z"], a["r"] * 0.7
        else:
            cx, cz, R = pt
        for m, count in models:
            b = bounds(m)
            got = 0
            cands = []
            for i in range(-int(R), int(R) + 1, 6):
                for k in range(-int(R), int(R) + 1, 6):
                    if i * i + k * k > R * R:
                        continue
                    x, z = cx + i, cz + k
                    # long side (model x) along the nearest road
                    best = None
                    for si in ix.near_segs(x, z):
                        ax, az, bx, bz, hw, cls, rid = ix.segs[si]
                        dx, dz = bx - ax, bz - az
                        l2 = dx * dx + dz * dz
                        if l2 < 1:
                            continue
                        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / l2))
                        d = math.hypot(x - ax - t * dx, z - az - t * dz)
                        if best is None or d < best[0]:
                            best = (d, dx, dz)
                    if best is None:
                        continue
                    yaw = K.yaw_x(best[1], best[2])
                    cands.append((best[0], x, z, yaw))
            cands.sort()   # closest to a road first: blocks line the streets
            for d, x, z, yaw in cands:
                if got >= count:
                    break
                for flip in (0.0, math.pi):
                    y2 = yaw + flip
                    pts = corners(b, x, z, y2, 1.5)
                    if not all(K.kit_free(px, pz) and BOX[0] + 20 < px < BOX[1] - 20 and BOX[2] + 20 < pz < BOX[3] - 20
                               for px, pz in pts):
                        continue
                    if any(ix.asphalt_gap(px, pz, walk_cls=(2, 3)) < 1.5 for px, pz in pts):
                        continue
                    if any(ix.building_gap(px, pz) < 1.5 for px, pz in pts):
                        continue
                    if any(kit_gap(px, pz) < 1.5 for px, pz in pts):
                        continue
                    box = obb(b, x, z, y2, 3.0)
                    if any(obb_overlap(box, p[4]) for p in placed):
                        continue
                    placed.append((m, x, z, y2, box))
                    got += 1
                    break
            report.append((name, m, got, count))
    return [[m, round(x, 2), round(z, 2), round(y, 4)] for m, x, z, y, _ in placed], report


def main():
    tiles = K.load()
    ix = K.Index(tiles)
    index = json.load(open("assets/map/index.json"))
    parks = place_parks()
    blocks, report = place_blocks(index, ix)
    json.dump({"parks": parks, "blocks": blocks}, open(OUT, "w"), ensure_ascii=False, separators=(",", ":"))
    for pid, items in parks.items():
        print("PARK", pid, len(items), [it[0] for it in items])
    for r in report:
        print("BLOCK %s %s %d/%d" % r)
    print("BLOCKS", len(blocks))


if __name__ == "__main__":
    main()
