#!/usr/bin/env python3
"""Phase 10z (owner: "some cars drive on the left, English lanes"): right-hand traffic on the real
dual carriageways.

OpenStreetMap draws a divided avenue as two lines a few metres apart (one per carriageway). The route
graph (assets/map/graph.json) is two-way, so a street car could drive a carriageway against its
direction and, kept to the right of that line, ended up on the left half of the asphalt.

This tool finds, for every graph edge, a near-parallel line 2-14 m to one side (its twin). Along each
chain of edges (between crossings) the side the twin is on is decided by length-weighted vote. For the
direction of travel that has the twin on its RIGHT, the edge is listed with the twin's distance: the
car then drives that much further right, i.e. on the twin carriageway's right-hand lane. The graph
itself and the GPS are not changed.

Output assets/map/lanes.json  {"sides": [[a, b, d], ...]}  driving a->b, shift d metres to the right.
Run from the repository root:  python3 tools/lane_sides.py   (deterministic)
"""
import collections, json, math

G = "assets/map/graph.json"
OUT = "assets/map/lanes.json"
MIN_D, MAX_D = 2.0, 14.0   # twin distance (game metres, map scale 1:3)
PARALLEL = 0.94            # |cos| between the two lines
SQUARE_R = 400.0           # the hand-built square (ring, avenues) is left alone
CELL = 40.0


def main():
    g = json.load(open(G, encoding="utf-8"))
    P, E = g["points"], g["edges"]
    segs = []
    for a, b in E:
        ax, az = P[a]; bx, bz = P[b]
        L = math.hypot(bx - ax, bz - az)
        mx, mz = (ax + bx) * 0.5, (az + bz) * 0.5
        if L < 4.0 or math.hypot(mx, mz) < SQUARE_R:
            segs.append(None)
        else:
            segs.append((ax, az, (bx - ax) / L, (bz - az) / L, L, mx, mz))
    grid = collections.defaultdict(list)
    for i, s in enumerate(segs):
        if s:
            grid[(int(s[5] // CELL), int(s[6] // CELL))].append(i)

    # per edge, direction a->b: twins on the left / right and their distances
    twin = {}
    for i, s in enumerate(segs):
        if not s:
            continue
        ax, az, dx, dz, L, mx, mz = s
        left, right = [], []
        cx, cz = int(mx // CELL), int(mz // CELL)
        for gx in (cx - 1, cx, cx + 1):
            for gz in (cz - 1, cz, cz + 1):
                for j in grid[(gx, gz)]:
                    if j == i or set(E[j]) & set(E[i]):
                        continue
                    t = segs[j]
                    if abs(dx * t[2] + dz * t[3]) < PARALLEL:
                        continue
                    u = (mx - t[0]) * t[2] + (mz - t[1]) * t[3]
                    if u < -2.0 or u > t[4] + 2.0:
                        continue
                    ox, oz = t[0] + t[2] * u - mx, t[1] + t[3] * u - mz
                    d = math.hypot(ox, oz)
                    if d < MIN_D or d > MAX_D:
                        continue
                    # right of (dx, dz) with x east, z south, y up is (-dz, dx)
                    (right if ox * -dz + oz * dx > 0.0 else left).append(d)
        if left or right:
            twin[i] = (left, right)

    # chains of edges between crossings
    inc = collections.defaultdict(list)
    for i, (a, b) in enumerate(E):
        inc[a].append(i); inc[b].append(i)
    seen, sides = set(), []
    for i in range(len(E)):
        if i in seen:
            continue
        chain = {i}
        seen.add(i)
        stack = [i]
        while stack:
            k = stack.pop()
            for n in E[k]:
                if len(inc[n]) != 2:
                    continue
                for j in inc[n]:
                    if j not in seen:
                        seen.add(j); chain.add(j); stack.append(j)
        # walk the chain in order from one end
        ends = [n for n in {x for k in chain for x in E[k]} if sum(1 for j in inc[n] if j in chain) == 1]
        n = ends[0] if ends else E[i][0]
        path, used = [], set()
        while True:
            nxt = [j for j in inc[n] if j in chain and j not in used]
            if not nxt:
                break
            j = min(nxt); used.add(j)
            m = E[j][1] if E[j][0] == n else E[j][0]
            path.append((j, n, m)); n = m
        vote, total, dist = 0.0, 0.0, []
        for j, u, w in path:
            s = segs[j]
            if not s:
                continue
            total += s[4]
            if j not in twin:
                continue
            l, r = twin[j] if E[j][0] == u else (twin[j][1], twin[j][0])
            if l and not r:
                vote += s[4]; dist.append(min(l))
            elif r and not l:
                vote -= s[4]; dist.append(min(r))
        if total <= 0.0 or abs(vote) < 0.5 * total or not dist:
            continue
        med = sorted(dist)[len(dist) // 2]
        for j, u, w in path:
            if not segs[j]:
                continue
            d = med
            if j in twin:
                l, r = twin[j] if E[j][0] == u else (twin[j][1], twin[j][0])
                near = (l if vote > 0 else r)
                if near:
                    d = min(near)
            # vote > 0: twin on the left going u->w, so the car going w->u shifts right by d
            a, b = (w, u) if vote > 0 else (u, w)
            sides.append([a, b, round(d, 1)])
    sides.sort()
    json.dump({"sides": sides}, open(OUT, "w", encoding="utf-8"), separators=(",", ":"))
    print(f"{len(sides)} directed edges shift right; {len(twin)} edges have a twin; {len(E)} edges")


if __name__ == "__main__":
    main()
