#!/usr/bin/env python3
"""Task 11: signalled junctions for the street traffic, offline.

Reads assets/map/graph.json (the driving graph), assets/map/t_*.json (road classes and widths),
assets/map/lanes.json (right-hand shift on the divided avenues) and assets/map/k_*.json (the street
kit's traffic-light props) and writes assets/map/lights.json:

  {"cycle": [green, amber, all_red],
   "junctions": [[cx, cz, main, offset, [[from_id, to_id, phase, stop_d, px, pz, yaw, pole], ...]], ...],
   "adopt": [[x, z], ...]}

  junction  graph nodes of degree >= 3 within CLUSTER m of each other (a divided avenue crossing a
            street is two or four graph nodes) taken as one junction, centre (cx, cz)
  main      2 for Enghelab Square (its corner lights are Places' own; the approaches here), else 1 when a main street (class 2, primary) runs into it; every such junction is lit.
            Side-street junctions (class 3 / 4 only) are lit when busy: four or more arms, picked by a
            fixed hash so that about SIDE_SHARE of the eligible side junctions get lights.
            Junctions on the expressways (class 0 / 1, grade separated) and around Azadi Square (one-way
            ring, counter-clockwise, no lights) are never lit.
  approach  a graph leg from_id -> to_id that enters the junction from outside it (the car's route
            uses the same ids); phase 0 / 1 by its axis (the two crossing directions); stop_d is how
            far before to_id (along the route) the car's front stops; px, pz, yaw is the signal pole on
            the driver's right at the stop line (StreetKit "tlight" model: +x arm over the road, heads
            facing the driver), or the street kit's own pole there when one stands within ADOPT_M;
            pole 1 for a new pole (Streamer adds it to the tile's kit props), 2 for the kit's own pole
            (already in k_X_Z.json), 0 when another approach of the same arm (a divided avenue's
            lanes) already has its pole.
  adopt     the street kit traffic lights that carry lamps now (for the record).
Run from the repo root: python3 tools/traffic_lights.py  (prints the counts).
"""
import glob
import hashlib
import json
import math

MAP = "assets/map"
CLUSTER = 24.0
SIDE_SHARE = 0.30
AZADI_R = 330.0        # the square's area (index.json): no lights in it
ADOPT_M = 9.0
ENGHELAB = (1601.7, -45.0)   # Places.ENGHELAB: the hand-built square, its own corner lights (kind 2)
ENG_ROAD = (12.0, 15.0)      # Places.ENG_ROAD: half widths of the corridor (x: Kargar, z: Azadi)
ENG_R = 26.0
CYCLE = [12.0, 3.0, 1.0]
HW = {0: 11.0, 1: 9.0, 2: 7.0, 3: 5.0, 4: 5.5}


def h01(*v):
    s = hashlib.md5(("%.1f,%.1f" % v).encode()).hexdigest()
    return int(s[:8], 16) / float(0xFFFFFFFF)


def main():
    g = json.load(open(MAP + "/graph.json"))
    pts = g["points"]
    adj = {}
    for a, b in g["edges"]:
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    shift = {}
    for a, b, s in json.load(open(MAP + "/lanes.json"))["sides"]:
        shift[(a, b)] = s
    # road segments by class, on a 32 m grid
    G = 32.0
    grid = {}
    for f in glob.glob(MAP + "/t_*.json"):
        for r in json.load(open(f))["roads"]:
            c, p = r[0], r[2]
            for i in range(0, len(p) - 2, 2):
                ax, az, bx, bz = p[i], p[i + 1], p[i + 2], p[i + 3]
                for gx in range(int(math.floor(min(ax, bx) / G)), int(math.floor(max(ax, bx) / G)) + 1):
                    for gz in range(int(math.floor(min(az, bz) / G)), int(math.floor(max(az, bz) / G)) + 1):
                        grid.setdefault((gx, gz), []).append((ax, az, bx, bz, c))

    def seg_d(px, pz, s):
        ax, az, bx, bz = s[:4]
        dx, dz = bx - ax, bz - az
        L2 = dx * dx + dz * dz
        t = 0.0 if L2 < 1e-6 else max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L2))
        return math.hypot(px - ax - dx * t, pz - az - dz * t)

    bgrid = {}
    for f in glob.glob(MAP + "/t_*.json"):
        b = json.load(open(f))["bld"]
        for i in range(0, len(b) - 6, 7):
            x, z, w, d, yw = b[i], b[i + 1], b[i + 2], b[i + 3], b[i + 5]
            bgrid.setdefault((int(math.floor(x / G)), int(math.floor(z / G))), []).append((x, z, w, d, yw))

    def free(x, z):
        """True when a pole at x, z keeps 0.5 m off every asphalt and 0.3 m off every building."""
        gx, gz = int(math.floor(x / G)), int(math.floor(z / G))
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for sg in grid.get((gx + dx, gz + dz), []):
                    if seg_d(x, z, sg) < HW[sg[4]] + 0.5:
                        return False
                for (bx, bz, w, d, yw) in bgrid.get((gx + dx, gz + dz), []):
                    c, sn = math.cos(yw), math.sin(yw)
                    lx = (x - bx) * c - (z - bz) * sn
                    lz = (x - bx) * sn + (z - bz) * c
                    if abs(lx) < w * 0.5 + 0.3 and abs(lz) < d * 0.5 + 0.3:
                        return False
        return True

    ecls = {}

    def edge_class(a, b):
        k = (min(a, b), max(a, b))
        if k not in ecls:
            mx = (pts[a][0] + pts[b][0]) * 0.5
            mz = (pts[a][1] + pts[b][1]) * 0.5
            best, bc = 4.0, None
            for s in grid.get((int(math.floor(mx / G)), int(math.floor(mz / G))), []):
                d = seg_d(mx, mz, s)
                if d < best:
                    best, bc = d, s[4]
            ecls[k] = bc
        return ecls[k]

    junc = [i for i in adj if len(adj[i]) >= 3 and i < len(pts)]
    # cluster (union-find)
    par = {i: i for i in junc}

    def find(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    jg = {}
    for i in junc:
        jg.setdefault((int(pts[i][0] // CLUSTER), int(pts[i][1] // CLUSTER)), []).append(i)
    for i in junc:
        gx, gz = int(pts[i][0] // CLUSTER), int(pts[i][1] // CLUSTER)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in jg.get((gx + dx, gz + dz), []):
                    if j != i and math.dist(pts[i], pts[j]) < CLUSTER:
                        par[find(i)] = find(j)
    groups = {}
    for i in junc:
        groups.setdefault(find(i), []).append(i)

    for r in [r for r, ns in groups.items() if any(math.dist(pts[i], ENGHELAB) < ENG_R + CLUSTER for i in ns)]:
        del groups[r]
    eng_nodes = [i for i in range(len(pts)) if i in adj and math.dist(pts[i], ENGHELAB) < ENG_R]
    kit = []
    for f in glob.glob(MAP + "/k_*.json"):
        for it in json.load(open(f)).get("tlight", []):
            kit.append((it[0], it[1], it[2]))

    out, adopt = [], []
    if eng_nodes:
        out.append([-1, ENGHELAB[0], ENGHELAB[1], 2, eng_nodes,
                    [(o, j, 2) for j in eng_nodes for o in adj[j] if o not in set(eng_nodes)]])
    side_pool = []
    n_main = 0
    poles = 0
    skipped = {"azadi": 0, "expressway": 0, "unknown": 0}
    for root, nodes in sorted(groups.items()):
        ns = set(nodes)
        cx = sum(pts[i][0] for i in nodes) / len(nodes)
        cz = sum(pts[i][1] for i in nodes) / len(nodes)
        if math.hypot(cx, cz) < AZADI_R:
            skipped["azadi"] += 1
            continue
        classes = set()
        apps = []
        for j in nodes:
            for o in adj[j]:
                c = edge_class(o, j)
                classes.add(c)
                if o not in ns:
                    apps.append((o, j, c))
        if None in classes or len(apps) < 3:
            skipped["unknown"] += 1
            continue
        if classes & {0, 1}:
            skipped["expressway"] += 1
            continue
        is_main = 1 if 2 in classes else 0
        arms = len(apps)
        if not is_main:
            side_pool.append((root, cx, cz, arms))
        out.append([root, cx, cz, is_main, nodes, apps])
    # side junctions: the busiest (most arms) first, ties broken by a fixed hash, SIDE_SHARE of them
    side_pool.sort(key=lambda s: (-min(s[3], 5), h01(s[1], s[2])))
    keep = set(s[0] for s in side_pool[:int(round(len(side_pool) * SIDE_SHARE))])
    junctions = []
    for root, cx, cz, is_main, nodes, apps in out:
        if not is_main and root not in keep:
            continue
        cw = max(HW[c] for (_, _, c) in apps)
        a0 = None
        rows = []
        for o, j, c in apps:
            tx, tz = pts[j][0] - pts[o][0], pts[j][1] - pts[o][1]
            L = math.hypot(tx, tz)
            if L < 0.5:
                continue
            tx, tz = tx / L, tz / L
            ang = math.atan2(tz, tx) % math.pi
            if a0 is None:
                a0 = ang
            dd = abs(ang - a0)
            dd = min(dd, math.pi - dd)
            phase = 0 if dd < math.pi * 0.25 else 1
            stop_d = cw + 1.5
            if is_main == 2:
                # Enghelab: phase 0 along Kargar (z), 1 along Azadi Street (x); the stop line 1.5 m
                # before the crossing corridor, measured from the route's node j (may lie past it)
                phase = 0 if abs(tz) > abs(tx) else 1
                h = ENG_ROAD[1] if phase == 0 else ENG_ROAD[0]
                u = (pts[j][0] - ENGHELAB[0]) * tx + (pts[j][1] - ENGHELAB[1]) * tz
                stop_d = u + h + 1.5
            # walk back from j along the approach to the stop point
            px, pz = pts[j][0], pts[j][1]
            rem = stop_d
            prev, cur = j, o
            sx, sz = px - tx * stop_d, pz - tz * stop_d
            while True:
                qx, qz = pts[cur][0], pts[cur][1]
                d = math.hypot(qx - px, qz - pz)
                if d >= rem or len(adj[cur]) != 2:
                    f = min(rem / d, 1.0) if d > 0.01 else 0.0
                    sx, sz = px + (qx - px) * f, pz + (qz - pz) * f
                    break
                rem -= d
                px, pz = qx, qz
                nxt = [k for k in adj[cur] if k != prev][0]
                prev, cur = cur, nxt
            hw = HW[c]
            off = max(hw, 2.6 + shift.get((o, j), 0.0) + 2.0) + 1.2
            rx, rz = -tz, tx                      # driver's right
            x, z = sx + rx * off, sz + rz * off
            placed = False
            for extra in (0.0, 0.8, 1.6, 2.4):
                if free(sx + rx * (off + extra), sz + rz * (off + extra)):
                    x, z = sx + rx * (off + extra), sz + rz * (off + extra)
                    placed = True
                    break
            yaw = math.atan2(rz, -rx)             # model +x along -right (over the road), as street_kit_place
            best = None
            for k in kit:
                if math.hypot(k[0] - x, k[1] - z) < ADOPT_M:
                    dy = (k[2] - yaw + math.pi) % math.tau - math.pi
                    if abs(dy) < 0.6 and (best is None or math.hypot(k[0] - x, k[1] - z) < math.hypot(best[0] - x, best[1] - z)):
                        best = k
            if best:
                x, z, yaw = best
            rows.append([o, j, phase, round(stop_d, 2), round(x, 2), round(z, 2), round(yaw, 4),
                         1 if is_main != 2 and (placed or best) else 0, off, best is not None])
        if len(rows) < 2 or len(set(r[2] for r in rows)) < 2:
            continue
        # one pole per arm: approaches 30 degrees apart or less share the outermost (adopted first) pole
        rows.sort(key=lambda r: (not r[9], -r[8]))
        for i, r in enumerate(rows):
            if not r[7]:
                continue
            for q in rows[:i]:
                if q[7] and abs((q[6] - r[6] + math.pi) % math.tau - math.pi) < 0.52 and math.dist(q[4:6], r[4:6]) < 30.0:
                    r[7] = 0
                    break
        for r in rows:
            if r[7] and r[9]:
                adopt.append([r[4], r[5]])
                r[7] = 2
        rows = [r[:8] for r in rows]
        if is_main:
            n_main += 1
        poles += sum(1 for r in rows if r[7])
        offset = round(h01(cx, cz) * sum(CYCLE) * 2.0, 2) % (sum(CYCLE) * 2.0)
        junctions.append([round(cx, 2), round(cz, 2), is_main, round(offset, 2), rows])
    json.dump({"cycle": CYCLE, "junctions": junctions, "adopt": adopt},
              open(MAP + "/lights.json", "w"), separators=(",", ":"))
    n_side = len(junctions) - n_main
    print("LIGHTS junctions %d (main %d, side %d of %d eligible), approaches %d, poles %d, kit poles adopted %d of %d, skipped %s"
          % (len(junctions), n_main, n_side, len(side_pool), sum(len(j[4]) for j in junctions), poles, len(adopt), len(kit), skipped))


if __name__ == "__main__":
    main()
