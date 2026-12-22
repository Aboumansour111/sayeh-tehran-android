#!/usr/bin/env python3
"""Gate 3 (v9.3 part B): turn the real Tehran road data into light per-tile files for the game.

Input  tools/data/tehran-roads.geojson, tools/data/tehran-landmarks.geojson (OpenStreetMap, ODbL)
Output assets/map/index.json      tiles, box, landmarks, neighbourhoods, road labels, mission points
       assets/map/t_<ix>_<iz>.json one per 640 m tile: roads (class, width, polyline, Persian name) and building boxes
       assets/map/graph.json      the route graph (ring road + four avenues + the real network)
       assets/map/overview.png    the whole map from the same data (full-map fallback, <= 1024 px)

Scale 1:3 (real metres / 3; Phase 10j, owner: 1:5 was too small), origin Azadi Square, x east, z south.
The playable box is x -2400..1740, z -3400..2280 game metres (real x -7200..5220, z -10200..6840).
The hand-built square (park, ring, avenues, the clear ellipse) keeps its game size; every real place
(roads, landmarks, mission points) is K = 5/3 further out than at 1:5.
Run from the repository root:  python3 tools/build_map.py   (deterministic: fixed seed)
"""
import json, math, os, random
from collections import defaultdict

S = 1.0 / 3.0
K = 5.0 / 3.0                               # game distance now / at 1:5 (landmarks file is 1:5)
BOX = (-2400.0, 1740.0, -3400.0, 2280.0)   # x0, x1, z0, z1
TILE = 640.0
# The hand-built square (Geo): park ellipse, ring road, four avenues of AVENUE_LEN from the ring.
PARK_RX, PARK_RZ, ROAD_W, AVENUE_W = 100.0, 76.0, 26.0, 30.0
AVENUE_LEN = 260.0
CLEAR_RX, CLEAR_RZ = 380.0, 355.0          # no real roads inside this ellipse (the square lives there)
START = (-72.0, 6.0)
WIDTH = {"motorway": 22.0, "trunk": 18.0, "primary": 14.0, "secondary": 10.0, "link": 11.0}
CLASSES = ["motorway", "trunk", "primary", "secondary", "link"]
OUT = "assets/map"
rng = random.Random(20261219)


def ring_point(a, grow):
    return ((PARK_RX + grow) * math.cos(a), -(PARK_RZ + grow) * math.sin(a))


def in_clear(x, z, k=1.0):
    return (x / (CLEAR_RX * k)) ** 2 + (z / (CLEAR_RZ * k)) ** 2 < 1.0


def in_box(x, z, m=0.0):
    return BOX[0] + m <= x <= BOX[1] - m and BOX[2] + m <= z <= BOX[3] - m


def seg_dist(px, pz, ax, az, bx, bz):
    dx, dz = bx - ax, bz - az
    L = dx * dx + dz * dz
    t = 0.0 if L < 1e-9 else max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L))
    return math.hypot(px - ax - t * dx, pz - az - t * dz)


def seg_inter(p, q, r, s):
    d = (q[0] - p[0]) * (s[1] - r[1]) - (q[1] - p[1]) * (s[0] - r[0])
    if abs(d) < 1e-9:
        return None
    t = ((r[0] - p[0]) * (s[1] - r[1]) - (r[1] - p[1]) * (s[0] - r[0])) / d
    u = ((r[0] - p[0]) * (q[1] - p[1]) - (r[1] - p[1]) * (q[0] - p[0])) / d
    if 1e-6 < t < 1 - 1e-6 and 1e-6 < u < 1 - 1e-6:
        return t, u
    return None


def clip_line(pts, inside):
    """Split a polyline into the runs where inside(x, z) holds, cutting segments at the edge (bisection)."""
    runs, cur = [], []
    for i, p in enumerate(pts):
        ok = inside(*p)
        if i > 0:
            prev = pts[i - 1]
            pok = inside(*prev)
            if ok != pok:
                lo, hi = (prev, p) if pok else (p, prev)
                for _ in range(24):
                    m = ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2)
                    if inside(*m):
                        lo = m
                    else:
                        hi = m
                if pok:
                    cur.append(lo)
                    runs.append(cur)
                    cur = []
                else:
                    cur = [lo]
        if ok:
            cur.append(p)
    if cur:
        runs.append(cur)
    return [r for r in runs if len(r) >= 2 and sum(math.dist(r[i], r[i + 1]) for i in range(len(r) - 1)) > 3.0]


def main():
    roads_src = json.load(open("tools/data/tehran-roads.geojson", encoding="utf-8"))
    lm_src = json.load(open("tools/data/tehran-landmarks.geojson", encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)

    # ---- roads: scale, clip to the box and out of the square
    lines = []   # [class, width, name, [(x, z), ...], stub_ends]
    exits = []   # (x, z) where a main road leaves the box (sign on the edge wall)
    stubs = []   # (x, z) where a real road was cut by the square's ellipse
    for f in roads_src["features"]:
        cls = f["properties"].get("class", "secondary")
        name = f["properties"].get("name_fa", "") or ""
        pts = [(c[0] * S, c[1] * S) for c in f["geometry"]["coordinates"]]
        for run in clip_line(pts, lambda x, z: in_box(x, z, 6.0)):
            for end in (run[0], run[-1]):
                if not in_box(end[0], end[1], 8.0) and cls != "secondary":
                    exits.append((round(end[0], 1), round(end[1], 1)))
            for r2 in clip_line(run, lambda x, z: not in_clear(x, z)):
                for end in (r2[0], r2[-1]):
                    if in_clear(end[0], end[1], 1.03):
                        stubs.append(end)
                lines.append([cls, WIDTH.get(cls, 10.0), name, [(round(x, 1), round(z, 1)) for x, z in r2]])

    # ---- the hand-built square as graph geometry: ring centre line and the four avenues
    avenue_ends = []
    ring_n = 72
    ring = [ring_point(math.tau * k / ring_n, ROAD_W * 0.5) for k in range(ring_n)]
    avenues = []
    for deg in (0.0, 90.0, 180.0, 270.0):
        a = math.radians(deg)
        d = (math.cos(a), -math.sin(a))
        s = ring_point(a, ROAD_W - 2.0)
        e = (s[0] + d[0] * AVENUE_LEN, s[1] + d[1] * AVENUE_LEN)
        avenue_ends.append(e)
        avenues.append((int(round(deg / 5.0)) % ring_n, s, d))

    # ---- links: every cut stub joins the nearest avenue end (one link per 30 m cluster)
    links = []
    used = []
    for st in stubs:
        if any(math.dist(st, u) < 30.0 for u in used):
            u = min(used, key=lambda u: math.dist(st, u))
            if math.dist(st, u) > 1.0:
                links.append(["link", WIDTH["link"], "", [st, u]])
            continue
        used.append(st)
        e = min(avenue_ends, key=lambda e: math.dist(st, e))
        links.append(["link", WIDTH["link"], "", [st, (round(e[0], 1), round(e[1], 1))]])
    lines += links

    # ---- road segments, split where they cross, for the graph and the building test
    segs = []
    for li, (cls, w, name, pts) in enumerate(lines):
        for i in range(len(pts) - 1):
            segs.append([pts[i], pts[i + 1], w, li])
    cell = 60.0
    grid = defaultdict(list)

    def cells_of(a, b, pad=0.0):
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        for ix in range(int(math.floor((x0 - pad) / cell)), int(math.floor((x1 + pad) / cell)) + 1):
            for iz in range(int(math.floor((z0 - pad) / cell)), int(math.floor((z1 + pad) / cell)) + 1):
                yield ix, iz

    for si, s in enumerate(segs):
        for c in cells_of(s[0], s[1]):
            grid[c].append(si)
    cuts = defaultdict(list)
    seen = set()
    for c, ids in grid.items():
        for i in range(len(ids)):
            for j in range(i + 1, len(ids)):
                a, b = ids[i], ids[j]
                if (a, b) in seen:
                    continue
                seen.add((a, b))
                r = seg_inter(segs[a][0], segs[a][1], segs[b][0], segs[b][1])
                if r:
                    p = (segs[a][0][0] + r[0] * (segs[a][1][0] - segs[a][0][0]),
                         segs[a][0][1] + r[0] * (segs[a][1][1] - segs[a][0][1]))
                    cuts[a].append((r[0], p))
                    cuts[b].append((r[1], p))

    def key(p):
        return (round(p[0] * 2) / 2, round(p[1] * 2) / 2)

    nodes, edges = {}, set()

    def nid(p):
        k = key(p)
        if k not in nodes:
            nodes[k] = len(nodes)
        return nodes[k]

    def edge(p, q):
        a, b = nid(p), nid(q)
        if a != b:
            edges.add((min(a, b), max(a, b)))

    for si, s in enumerate(segs):
        pts = [s[0]] + [p for _, p in sorted(cuts[si])] + [s[1]]
        for i in range(len(pts) - 1):
            edge(pts[i], pts[i + 1])
    for k in range(ring_n):
        edge(ring[k], ring[(k + 1) % ring_n])
    for (ri, s, d) in avenues:
        prev = ring[ri]
        n = int(AVENUE_LEN / 20.0)
        for i in range(1, n + 1):
            p = (s[0] + d[0] * AVENUE_LEN * i / n, s[1] + d[1] * AVENUE_LEN * i / n)
            edge(prev, p)
            prev = p
    # keep the part reachable from the square
    adj = defaultdict(list)
    for a, b in edges:
        adj[a].append(b)
        adj[b].append(a)
    start = nid(ring[0])
    comp, todo = {start}, [start]
    while todo:
        v = todo.pop()
        for w in adj[v]:
            if w not in comp:
                comp.add(w)
                todo.append(w)
    pos = {v: k for k, v in nodes.items()}
    keep = sorted(comp)
    remap = {v: i for i, v in enumerate(keep)}
    graph = {"points": [[pos[v][0], pos[v][1]] for v in keep],
             "edges": [[remap[a], remap[b]] for a, b in sorted(edges) if a in comp and b in comp]}
    json.dump(graph, open(os.path.join(OUT, "graph.json"), "w"), separators=(",", ":"))

    # ---- landmarks and places that keep buildings away
    landmarks = []
    for f in lm_src["features"]:
        p = f["properties"]
        landmarks.append({"id": p["id"], "name": p["name_fa"], "x": round(float(p["game_x_1_5"]) * K, 1), "z": round(float(p["game_z_1_5"]) * K, 1)})
    lm = {l["id"]: l for l in landmarks}
    CLEAR = {"laleh_park": 85.0, "eram_park": 110.0, "univ_tehran": 55.0, "azadi_stadium": 95.0,
             "science_research": 70.0, "enghelab_sq": 30.0, "milad_tower": 40.0}
    airport = (lm["mehrabad_airport"]["x"], lm["mehrabad_airport"]["z"], 330.0, 120.0)   # centre, half sizes

    def blocked(x, z, r):
        if not in_box(x, z, 20.0 + r) or in_clear(x, z, 1.0):
            return True
        for idk, rad in CLEAR.items():
            l = lm[idk]
            if math.hypot(x - l["x"], z - l["z"]) < rad + r:
                return True
        if abs(x - airport[0]) < airport[2] + r and abs(z - airport[1]) < airport[3] + r:
            return True
        # keep the spawn's view of Milad open
        mx, mz = lm["milad_tower"]["x"], lm["milad_tower"]["z"]
        if seg_dist(x, z, START[0], START[1], mx, mz) < 40.0 + r and math.hypot(x - mx, z - mz) > 60:
            return True
        return False

    def road_clear(x, z, margin):
        for c in cells_of((x, z), (x, z), 0.0):
            for si in grid[c]:
                s = segs[si]
                if seg_dist(x, z, s[0][0], s[0][1], s[1][0], s[1][1]) < s[2] * 0.5 + margin:
                    return False
        return True

    occ = set()
    OC = 4.0

    def footprint(cx, cz, w, d, yaw):
        ca, sa = math.cos(yaw), math.sin(yaw)
        out = set()
        hw, hd = w * 0.5, d * 0.5
        n = max(2, int(w / OC) + 1), max(2, int(d / OC) + 1)
        for i in range(n[0] + 1):
            for j in range(n[1] + 1):
                u = -hw + w * i / n[0]
                v = -hd + d * j / n[1]
                x = cx + u * ca + v * sa
                z = cz - u * sa + v * ca
                out.add((int(math.floor(x / OC)), int(math.floor(z / OC))))
        return out

    def corners(cx, cz, w, d, yaw, k=0.92):
        ca, sa = math.cos(yaw), math.sin(yaw)
        hw, hd = w * 0.5 * k, d * 0.5 * k
        return [(cx, cz)] + [(cx + u * ca + v * sa, cz - u * sa + v * ca) for u in (-hw, hw) for v in (-hd, hd)]

    blds = []
    ekb = lm["ekbatan"]

    def try_place(cx, cz, w, d, h, yaw):
        if blocked(cx, cz, max(w, d) * 0.5):
            return False
        for (x, z) in corners(cx, cz, w, d, yaw):
            if not road_clear(x, z, 3.0):
                return False
        fp = footprint(cx, cz, w, d, yaw)
        if fp & occ:
            return False
        occ.update(fp)
        blds.append([round(cx, 1), round(cz, 1), round(w, 1), round(d, 1), round(h, 1), round(yaw, 3), rng.randrange(8)])
        return True

    for (cls, w0, name, pts) in lines:
        if cls == "link":
            continue
        rows = 2 if cls in ("motorway", "trunk", "primary") else 1
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            L = math.dist(a, b)
            if L < 8.0:
                continue
            dx, dz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
            nx, nz = -dz, dx
            yaw = math.atan2(-dz, dx)     # box x axis along the road
            for side in (-1.0, 1.0):
                along = rng.uniform(0.0, 6.0)
                while along < L - 6.0:
                    bw = rng.uniform(14.0, 28.0)
                    if along + bw > L:
                        break
                    off = w0 * 0.5 + 5.0
                    for row in range(rows):
                        bd = rng.uniform(12.0, 20.0)
                        e = math.hypot(a[0] + dx * along - ekb["x"], a[1] + dz * along - ekb["z"])
                        if e < 170.0:
                            bh = rng.uniform(35.0, 60.0)
                        else:
                            bh = rng.uniform(10.0, 26.0) if cls != "motorway" else rng.uniform(12.0, 34.0)
                            if row == 1:
                                bh *= 0.8
                            if rng.random() < 0.03:
                                bh = rng.uniform(45.0, 80.0)
                        cx = a[0] + dx * (along + bw * 0.5) + nx * side * (off + bd * 0.5)
                        cz = a[1] + dz * (along + bw * 0.5) + nz * side * (off + bd * 0.5)
                        if not try_place(cx, cz, bw, bd, bh, yaw):
                            break
                        off += bd + rng.uniform(3.0, 8.0)
                    along += bw + rng.uniform(2.0, 9.0)
    # block interiors (the data has main roads only): a loose grid wherever the ground is free
    gx = BOX[0] + 30.0
    while gx < BOX[1] - 30.0:
        gz = BOX[2] + 30.0
        while gz < BOX[3] - 30.0:
            if rng.random() < 0.8:
                x, z = gx + rng.uniform(-9, 9), gz + rng.uniform(-9, 9)
                w, d = rng.uniform(16.0, 30.0), rng.uniform(14.0, 26.0)
                e = math.hypot(x - ekb["x"], z - ekb["z"])
                h = rng.uniform(35.0, 55.0) if e < 170.0 else rng.uniform(8.0, 20.0)
                try_place(x, z, w, d, h, rng.uniform(-0.15, 0.15))
            gz += 38.0
        gx += 38.0
    # the gap between the square's own blocks and the real streets: a loose grid of blocks
    for i in range(-9, 10):
        for j in range(-9, 10):
            x = i * 46.0 + rng.uniform(-8, 8)
            z = j * 46.0 + rng.uniform(-8, 8)
            if not in_clear(x, z, 1.08) or (x / (PARK_RX + 105.0)) ** 2 + (z / (PARK_RZ + 105.0)) ** 2 < 1.0:
                continue
            if abs(z) < 70.0 or abs(x) < 70.0:
                continue   # avenue corridors and their own rows
            if seg_dist(x, z, START[0], START[1], lm["milad_tower"]["x"], lm["milad_tower"]["z"]) < 45.0:
                continue
            w, d = rng.uniform(18.0, 32.0), rng.uniform(16.0, 30.0)
            yaw = rng.uniform(-0.1, 0.1)
            ok = all(road_clear(px, pz, 3.0) for px, pz in corners(x, z, w, d, yaw))
            fp = footprint(x, z, w, d, yaw)
            if ok and not (fp & occ):
                occ.update(fp)
                blds.append([round(x, 1), round(z, 1), round(w, 1), round(d, 1), round(rng.uniform(10.0, 24.0), 1),
                             round(yaw, 3), rng.randrange(8)])

    # ---- tiles
    tiles = {}

    def tkey(x, z):
        return int(math.floor(x / TILE)), int(math.floor(z / TILE))

    for (cls, w, name, pts) in lines:
        cur, ck = [pts[0]], None
        for i in range(len(pts) - 1):
            m = ((pts[i][0] + pts[i + 1][0]) / 2, (pts[i][1] + pts[i + 1][1]) / 2)
            k = tkey(*m)
            if ck is not None and k != ck:
                tiles.setdefault(ck, {"roads": [], "bld": []})["roads"].append([CLASSES.index(cls), w, [c for p in cur for c in p], name])
                cur = [pts[i]]
            ck = k
            cur.append(pts[i + 1])
        tiles.setdefault(ck, {"roads": [], "bld": []})["roads"].append([CLASSES.index(cls), w, [c for p in cur for c in p], name])
    for b in blds:
        tiles.setdefault(tkey(b[0], b[1]), {"roads": [], "bld": []})["bld"].extend(b)
    index = []
    for (ix, iz), t in sorted(tiles.items()):
        fn = "t_%d_%d.json" % (ix, iz)
        t["rect"] = [ix * TILE, iz * TILE, (ix + 1) * TILE, (iz + 1) * TILE]
        json.dump(t, open(os.path.join(OUT, fn), "w"), separators=(",", ":"))
        index.append({"file": fn, "rect": t["rect"], "roads": len(t["roads"]), "bld": len(t["bld"]) // 7})

    # ---- neighbourhood names (landmark areas; the nearest one within its radius wins)
    AREA_R = {"azadi_tower": 200.0, "enghelab_sq": 160.0, "univ_tehran": 120.0, "laleh_park": 140.0, "milad_tower": 220.0,
              "eram_park": 220.0, "mehrabad_airport": 380.0, "azadi_stadium": 200.0, "tehransar": 260.0,
              "science_research": 260.0, "ekbatan": 230.0, "sadeghieh": 260.0, "punak": 300.0, "yaftabad": 300.0,
              "apadana": 200.0}
    SHORT = {"azadi_tower": "میدان آزادی", "univ_tehran": "دانشگاه تهران", "science_research": "دانشگاه علوم و تحقیقات"}
    areas = [{"name": SHORT.get(l["id"], l["name"]), "x": l["x"], "z": l["z"], "r": AREA_R[l["id"]] * K} for l in landmarks]

    # ---- road labels for the full map: each named road once, at the middle of its longest run
    best = {}
    for (cls, w, name, pts) in lines:
        if not name or cls == "secondary" or name.startswith("کنارگذر"):
            continue
        L = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
        if L > best.get(name, (0,))[0]:
            mid = pts[len(pts) // 2]
            best[name] = (L, mid)
    labels = [{"name": n, "x": v[1][0], "z": v[1][1]} for n, v in best.items() if v[0] > 120.0]

    # ---- mission points
    def named(sub):
        return [pts for (cls, w, name, pts) in lines if sub in name]
    saeedi = [p for l in named("بزرگراه آیت الله سعیدی") for p in l]
    azadegan = [p for l in named("آزادگان") for p in l]
    # The data has no crossing of Saeedi and Azadegan inside the box (Saeedi ends 1.4 km real north of
    # Azadegan): the chase ends at the southernmost Saeedi point in the box, toward Azadegan.
    chase_end = max(saeedi, key=lambda p: p[1]) if saeedi else (0.0, 1300.0 * K)
    chase_start = min(saeedi, key=lambda p: math.dist(p, (60.0 * K, 560.0 * K))) if saeedi else (60.0 * K, 560.0 * K)
    missions = {
        "courier_pickup": [avenue_ends[0][0] - 40.0, 10.0],
        "courier_drop": [lm["univ_tehran"]["x"], lm["univ_tehran"]["z"] + 22.0],
        "chase_start": list(chase_start), "chase_end": list(chase_end), "azadegan_in_box": len(azadegan) > 0,
        "student_pickup": [lm["punak"]["x"], lm["punak"]["z"]],
        "student_drop": [lm["science_research"]["x"], lm["science_research"]["z"] + 45.0],
        "taxi_pickup": [lm["tehransar"]["x"], lm["tehransar"]["z"]],
        "taxi_drop": [avenue_ends[2][0] + 30.0, 10.0],
    }
    # snap every mission point to the nearest graph point so routes end on a street
    gp = graph["points"]
    for k, v in list(missions.items()):
        if isinstance(v, list):
            q = min([p for p in gp if in_box(p[0], p[1], 45.0)], key=lambda p: (p[0] - v[0]) ** 2 + (p[1] - v[1]) ** 2)
            missions[k] = [round(q[0], 1), round(q[1], 1)]

    json.dump({"scale": S, "box": BOX, "tile": TILE, "avenue_len": AVENUE_LEN, "clear": [CLEAR_RX, CLEAR_RZ],
               "tiles": index, "landmarks": landmarks, "areas": areas, "labels": labels, "missions": missions,
               "airport": list(airport), "exits": [list(e) for i, e in enumerate(exits) if all(math.dist(e, f) > 60.0 for f in exits[:i])], "source": "OpenStreetMap contributors, ODbL"},
              open(os.path.join(OUT, "index.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))

    # ---- overview image (full-map fallback): dark ground, grey streets, green parks
    try:
        from PIL import Image, ImageDraw
        W = BOX[1] - BOX[0]
        H = BOX[3] - BOX[2]
        k = 1024.0 / max(W, H)
        img = Image.new("RGB", (int(W * k), int(H * k)), (28, 31, 33))
        dr = ImageDraw.Draw(img)

        def px(x, z):
            return ((x - BOX[0]) * k, (z - BOX[2]) * k)
        for b in blds:
            r = max(b[2], b[3]) * 0.5 * k
            c = px(b[0], b[1])
            dr.rectangle([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(48, 51, 56))
        for idk in ("laleh_park", "eram_park"):
            c = px(lm[idk]["x"], lm[idk]["z"])
            r = CLEAR[idk] * k
            dr.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(61, 107, 66))
        a0 = px(airport[0] - airport[2], airport[1] - airport[3])
        a1 = px(airport[0] + airport[2], airport[1] + airport[3])
        dr.rectangle([a0, a1], fill=(48, 50, 46))
        for (cls, w, name, pts) in sorted(lines, key=lambda l: -CLASSES.index(l[0])):
            dr.line([px(*p) for p in pts], fill=(163, 166, 173),
                    width=max(1, int(round(w * k))))
        c = px(0, 0)
        for (g, col) in ((ROAD_W + 9.0, (163, 166, 173)), (0.0, (61, 107, 66))):
            dr.ellipse([c[0] - (PARK_RX + g) * k, c[1] - (PARK_RZ + g) * k, c[0] + (PARK_RX + g) * k, c[1] + (PARK_RZ + g) * k], fill=col)
        for e in avenue_ends:
            dr.line([px(e[0] * 0.3, e[1] * 0.3), px(*e)], fill=(163, 166, 173), width=max(1, int(AVENUE_W * k)))
        img.save(os.path.join(OUT, "overview.png"))
    except ImportError:
        print("PIL missing: overview.png not written")

    print("lines %d (links %d, stubs %d)  graph %d points %d edges  buildings %d  tiles %d" % (
        len(lines), len(links), len(stubs), len(graph["points"]), len(graph["edges"]), len(blds), len(index)))
    print("chase", missions["chase_start"], "->", missions["chase_end"], "azadegan in box:", missions["azadegan_in_box"])


if __name__ == "__main__":
    main()
