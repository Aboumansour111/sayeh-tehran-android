#!/usr/bin/env python3
"""Phase 10bw: places the owner's street-kit props (docs/design/streets_kit) on the map, offline.

Reads assets/map/t_*.json (roads: [class, width, [x0, z0, x1, z1, ...], name]; bld: 7 floats per box:
x, z, w, d, height, yaw, type) and writes, next to each tile t_X_Z.json, k_X_Z.json with the props
to build there: {kind: [[x, z, yaw], ...]} (yaw about +Y in radians, Godot's Basis(Vector3.UP, yaw)).
Streamer reads it on the tile-parse thread.

  rail   09_prop_guardrail_8m  along the expressways (class 1), both sides, 8 m pieces end to end
  pole   09_prop_light_pole    along the expressways, every 40 m, arm over the road
  ptree  09_prop_plane_tree    along the expressways, every 40 m between the poles, on the verge
  tlight 09_prop_traffic_light where a main street (class 2) runs into another road, on the right
  bump   09_prop_speed_bump    across a side street (class 3), one in the middle of a long stretch
  hole   09_prop_manhole       on side streets (class 3), every ~70 m, off the centre line
  bus    09_prop_bus_stop      on a few named main streets, on the sidewalk, open side to the road
  mkt    06_market_street (10cc) one side's row of four shops (32 m) along Sattarkhan, shop fronts
         facing the street, set back behind the sidewalk and its plane trees; the whole footprint
         (x -6.0 .. 1.45, z -16 .. 16 in the piece) clears every asphalt, sidewalk and building
  fount  08_roundabout_fountain (10bx) island, basin and trees only, in the named roundabouts (میدان)
         where the island fits: [x, z, yaw, scale], island radius 7 m x scale, scale 0.45..1

Every standing prop is checked against every road of the map (asphalt at least 0.5 m away; the
sidewalk strip of a main or side street, where the lamps and plane trees already stand, is kept clear
too) and every building box (at least 0.3 m away; a plane tree's crown 0.3 m). Speed bumps and
manholes lie on their own street's asphalt by design, away from any other road (no junction).
Run from the repo root: python3 tools/street_kit_place.py  (prints the counts and the check).
"""
import glob
import json
import math
import os

MAP = "assets/map"
WALK_EXTRA = 7.0          # Streamer.WALK_EXTRA: sidewalk strip beyond the asphalt, both sides together
G = 32.0                  # grid cell for the road and building lookups
ASPHALT_GAP = 0.5         # owner: props at least 0.5 m from asphalt
BUILDING_GAP = 0.3        # owner: props at least 0.3 m from buildings
# Gantries (places.gd EXPWY_GANTRIES, KhalijFarsGantry) and the procedural Azadi Square: no kit there
GANTRIES = [(-591.49, -2259.66), (-1115.60, -1973.50), (1368.01, -1297.24), (-1813.5, 1885.93)]
SHOP_STOPS = [(1185.3, 1512.0), (1278.0, 959.3), (825.3, 1214.7)]   # 10bv bus stops (their streets)
BUS_STREETS = ["خیابان آزادی", "ستارخان", "کارگر شمالی", "خیابان قزوین", "بلوار معلم",
               "بلوار آیت الله کاشانی", "بلوار الغدیر", "بلوار سیمون بولیوار"]


def load():
    tiles = {}
    for f in sorted(glob.glob(os.path.join(MAP, "t_*.json"))):
        tiles[os.path.basename(f)] = json.load(open(f))
    return tiles


class Index:
    def __init__(self, tiles):
        self.segs = []      # (ax, az, bx, bz, hw, cls, road id)
        self.sg = {}
        self.bl = []        # (cx, cz, hx, hz, yaw)
        self.bg = {}
        rid = 0
        for fn, t in tiles.items():
            for r in t["roads"]:
                pts = r[2]
                hw = float(r[1]) * 0.5
                for i in range(1, len(pts) // 2):
                    s = (pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1], hw, int(r[0]), rid)
                    self._put(self.sg, len(self.segs), min(s[0], s[2]) - hw - 6, min(s[1], s[3]) - hw - 6,
                              max(s[0], s[2]) + hw + 6, max(s[1], s[3]) + hw + 6)
                    self.segs.append(s)
                rid += 1
            b = t["bld"]
            for i in range(len(b) // 7):
                x, z, w, d, h, yaw = b[i * 7:i * 7 + 6]
                rad = 0.5 * math.hypot(w, d)
                self._put(self.bg, len(self.bl), x - rad, z - rad, x + rad, z + rad)
                self.bl.append((x, z, w * 0.5, d * 0.5, yaw))

    @staticmethod
    def _put(grid, idx, x0, z0, x1, z1):
        for gx in range(math.floor(x0 / G), math.floor(x1 / G) + 1):
            for gz in range(math.floor(z0 / G), math.floor(z1 / G) + 1):
                grid.setdefault((gx, gz), []).append(idx)

    def near_segs(self, x, z):
        return self.sg.get((math.floor(x / G), math.floor(z / G)), [])

    def asphalt_gap(self, x, z, skip_rid=-1, walk_cls=()):
        """Distance from (x, z) to the nearest asphalt edge (negative inside); roads of a class in
        walk_cls count their sidewalk strip as asphalt too."""
        best = 1e9
        for si in self.near_segs(x, z):
            ax, az, bx, bz, hw, cls, rid = self.segs[si]
            if rid == skip_rid:
                continue
            dx, dz = bx - ax, bz - az
            l2 = dx * dx + dz * dz
            t = 0.0 if l2 < 1e-6 else max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / l2))
            d = math.hypot(x - ax - t * dx, z - az - t * dz) - hw
            if cls in walk_cls:
                d -= WALK_EXTRA * 0.5
            best = min(best, d)
        return best

    def building_gap(self, x, z):
        """Distance from (x, z) to the nearest building box (negative inside)."""
        best = 1e9
        for bi in self.bg.get((math.floor(x / G), math.floor(z / G)), []):
            cx, cz, hx, hz, yaw = self.bl[bi]
            dx, dz = x - cx, z - cz
            # Basis(UP, yaw): local x axis = (cos, -sin), local z axis = (sin, cos)
            lx = dx * math.cos(yaw) - dz * math.sin(yaw)
            lz = dx * math.sin(yaw) + dz * math.cos(yaw)
            ox, oz = abs(lx) - hx, abs(lz) - hz
            if ox <= 0 and oz <= 0:
                d = max(ox, oz)
            else:
                d = math.hypot(max(ox, 0.0), max(oz, 0.0))
            best = min(best, d)
        return best


def yaw_x(ux, uz):
    """yaw whose model +X axis points along (ux, uz)."""
    return math.atan2(-uz, ux)


def yaw_z(ux, uz):
    """yaw whose model +Z axis points along (ux, uz)."""
    return math.atan2(ux, uz)


def kit_free(x, z):
    for gx, gz in GANTRIES:
        if math.hypot(x - gx, z - gz) < 30.0:
            return False
    # Azadi Square and its four avenues are built by city.gd, not from the map
    if (x / 165.0) ** 2 + (z / 145.0) ** 2 < 1.0:
        return False
    if (abs(x) < 25.0 and abs(z) < 410.0) or (abs(z) < 25.0 and abs(x) < 410.0):
        return False
    return True


def tile_of(x, z):
    return "t_%d_%d.json" % (math.floor(x / 640.0), math.floor(z / 640.0))


def plan(tiles, ix):
    out = {}
    fails = []

    def add(kind, x, z, yaw, scale=None):
        it = [round(x, 2), round(z, 2), round(yaw, 4)] + ([scale] if scale is not None else [])
        out.setdefault(tile_of(x, z), {}).setdefault(kind, []).append(it)

    def standing_ok(pts, own_rid, own_gap, crown=0.0, walk_cls=(2, 3), rad=0.15):
        """Every sample point: own road's asphalt >= own_gap, every other road's asphalt (and the
        sidewalks of walk_cls) >= 0.5 m, buildings >= 0.3 m (+ crown)."""
        for (x, z) in pts:
            if not kit_free(x, z):
                return False
            if ix.asphalt_gap(x, z, skip_rid=own_rid, walk_cls=walk_cls) - rad < ASPHALT_GAP:
                return False
            if own_rid >= 0 and own_gap is not None and ix.asphalt_gap(x, z) - rad < min(own_gap, ASPHALT_GAP):
                return False
            if ix.building_gap(x, z) - rad < BUILDING_GAP + crown:
                return False
        return True

    rid = -1
    bus_done = set()
    for fn, t in tiles.items():
        for r in t["roads"]:
            rid += 1
            cls = int(r[0])
            hw = float(r[1]) * 0.5
            pts = r[2]
            name = r[3] if len(r) > 3 else ""
            n = len(pts) // 2
            total = 0.0
            for i in range(1, n):
                ax, az, bx, bz = pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1]
                L = math.hypot(bx - ax, bz - az)
                if L < 1.0:
                    continue
                dx, dz = (bx - ax) / L, (bz - az) / L
                sx, sz = -dz, dx   # left normal
                if cls == 1:
                    # guardrail pieces, 8 m each, centred on the segment, 2 m clear of its ends
                    npc = int((L - 4.0) // 8.0)
                    st = (L - npc * 8.0) * 0.5
                    for k in range(npc):
                        for sgn in (-1.0, 1.0):
                            off = hw + 0.7
                            x0 = ax + dx * (st + k * 8.0) + sx * off * sgn
                            z0 = az + dz * (st + k * 8.0) + sz * off * sgn
                            samp = [(x0 + dx * u, z0 + dz * u) for u in (0.0, 2.0, 4.0, 6.0, 8.0)]
                            if standing_ok(samp, rid, ASPHALT_GAP, walk_cls=(2, 3)):
                                add("rail", x0, z0, yaw_z(dx, dz))
                    # light poles every 40 m and plane trees between them
                    u = 20.0 - (total % 40.0)
                    while u < L - 3.0:
                        if u > 3.0:
                            for sgn in (-1.0, 1.0):
                                off = hw + 1.6
                                x = ax + dx * u + sx * off * sgn
                                z = az + dz * u + sz * off * sgn
                                if standing_ok([(x, z)], rid, ASPHALT_GAP):
                                    add("pole", x, z, yaw_x(-sx * sgn, -sz * sgn))
                        ut = u + 20.0
                        if 3.0 < ut < L - 3.0:
                            for sgn in (-1.0, 1.0):
                                off = hw + 3.2
                                x = ax + dx * ut + sx * off * sgn
                                z = az + dz * ut + sz * off * sgn
                                # trunk 0.5 m off asphalt, crown (r 1.68) 0.3 m off buildings
                                if standing_ok([(x, z)], rid, ASPHALT_GAP, crown=1.7):
                                    add("ptree", x, z, ((int(x * 7 + z * 3)) % 628) / 100.0)
                        u += 40.0
                elif cls == 3:
                    # manholes every ~70 m (alternating 1.8 m either side of the centre line)
                    u = 35.0 - (total % 70.0)
                    while u < L - 12.0:
                        if u > 12.0:
                            sgn = 1.0 if int((total + u) / 70.0) % 2 == 0 else -1.0
                            x = ax + dx * u + sx * 1.8 * sgn
                            z = az + dz * u + sz * 1.8 * sgn
                            if kit_free(x, z) and ix.asphalt_gap(x, z, skip_rid=rid, walk_cls=(1, 2, 3)) > 6.0:
                                add("hole", x, z, yaw_z(dx, dz))
                        u += 70.0
                    # one speed bump in the middle of a long straight stretch
                    if L >= 90.0:
                        x = ax + dx * L * 0.5
                        z = az + dz * L * 0.5
                        ok = kit_free(x, z)
                        for v in (-3.5, 0.0, 3.5):
                            if ix.asphalt_gap(x + sx * v, z + sz * v, skip_rid=rid, walk_cls=(1, 2, 3)) < 15.0:
                                ok = False
                        if ok:
                            add("bump", x, z, yaw_x(sx, sz))
                elif cls == 2 and name in BUS_STREETS and name not in bus_done and L >= 70.0:
                    # the kit bus stop, sidewalk on the right side, open side (+x) to the road
                    for sgn in (-1.0, 1.0):
                        if name in bus_done:
                            break
                        off = hw + 2.3
                        x = ax + dx * L * 0.5 + sx * off * sgn
                        z = az + dz * L * 0.5 + sz * off * sgn
                        if min(math.hypot(x - a, z - b) for a, b in SHOP_STOPS) < 60.0:
                            continue
                        ox, oz = -sx * sgn, -sz * sgn            # model +x: toward the road
                        lx, lz = dz * -1.0, dx                   # unused, kept for clarity
                        yaw = yaw_x(ox, oz)
                        # footprint: x -1.1..1.1, z -3.24..3.1 in the model frame
                        cy, sy = math.cos(yaw), math.sin(yaw)
                        foot = []
                        for mx in (-1.1, 0.0, 1.1):
                            for mz in (-3.24, -1.6, 0.0, 1.6, 3.1):
                                foot.append((x + mx * cy + mz * sy, z - mx * sy + mz * cy))
                        if standing_ok(foot, rid, ASPHALT_GAP, walk_cls=(3,)):
                            add("bus", x, z, yaw)
                            bus_done.add(name)
                total += L
            # traffic lights where a main street runs into another road
            if cls == 2 and n >= 2:
                for e in (0, 1):
                    i0, i1 = (0, 1) if e == 0 else (n - 1, n - 2)
                    px, pz = pts[i0 * 2], pts[i0 * 2 + 1]
                    qx, qz = pts[i1 * 2], pts[i1 * 2 + 1]
                    L = math.hypot(qx - px, qz - pz)
                    if L < 25.0:
                        continue
                    dx, dz = (qx - px) / L, (qz - pz) / L   # inward
                    if not crossing(ix, px, pz, rid, dx, dz):
                        continue
                    s = 1.0
                    while s < 30.0 and crossing(ix, px + dx * s, pz + dz * s, rid, dx, dz):
                        s += 1.0
                    if s >= L - 10.0:
                        continue
                    tx, tz = -dx, -dz                      # travel toward the junction
                    rx, rz = -tz, tx                       # driver's right
                    x = px + dx * (s + 2.0) + rx * (hw + 1.2)
                    z = pz + dz * (s + 2.0) + rz * (hw + 1.2)
                    if standing_ok([(x, z)], rid, ASPHALT_GAP, walk_cls=()):
                        # arm (+x) over the road; the heads (on +z, z-mirrored mesh) face the drivers
                        add("tlight", x, z, yaw_x(-rx, -rz))
    print("KIT fountains", fountains(tiles, ix, add))
    print("KIT markets", markets(tiles, ix, add))
    print("KIT old houses", old_rows(tiles, ix, add))
    print("KIT boulevard rows", blv_rows(tiles, ix, add))
    return out


FOUNT_SKIP = ["میدان ۹ دی"]   # 10bx: no fountain there (a date-named square)


def fountains(tiles, ix, add):
    """10bx: the kit fountain island in a roundabout: near the ring's centroid, the spot farthest from
    every asphalt (0.5 m) and building (0.3 m); the island (radius 7 m x scale) must clear both."""
    rings = {}
    for t in tiles.values():
        for r in t["roads"]:
            if len(r) > 3 and "میدان" in str(r[3]) and r[3] not in FOUNT_SKIP:
                p = r[2]
                rings.setdefault(r[3], []).extend([(p[i], p[i + 1]) for i in range(0, len(p), 2)])
    done = []
    for name, pts in sorted(rings.items()):
        cx = sum(a for a, b in pts) / len(pts)
        cz = sum(b for a, b in pts) / len(pts)
        R = sum(math.hypot(a - cx, b - cz) for a, b in pts) / len(pts)
        best = None
        for i in range(-20, 21):
            for j in range(-20, 21):
                x, z = cx + i * R / 25.0, cz + j * R / 25.0
                if math.hypot(x - cx, z - cz) > 0.7 * R or not kit_free(x, z):
                    continue
                g = min(ix.asphalt_gap(x, z) - ASPHALT_GAP, ix.building_gap(x, z) - BUILDING_GAP)
                if best is None or g > best[0]:
                    best = (g, x, z)
        if best is None:
            continue
        sc = min(1.0, best[0] / 7.0)
        if sc < 0.45:
            continue
        # enclosed by asphalt all round (a real roundabout island, not a verge)
        enc = 0
        for d in range(8):
            an = d * math.pi / 4.0
            for st in range(1, int(1.5 * R) + 3):
                if ix.asphalt_gap(best[1] + math.cos(an) * st, best[2] + math.sin(an) * st) < 0.0:
                    enc += 1
                    break
        if enc < 8:
            continue
        add("fount", best[1], best[2], 0.0, round(sc, 3))
        done.append((name, round(sc, 2)))
    return done


MKT_STREETS = ["ستارخان"]     # 10cc: the kit's market street (راستهٔ بازار ستارخان)
MKT_FRONT = 5.0                # shop fronts this far beyond the asphalt edge (sidewalk 3.5 m + trees)
MKT_LEN = 32.0
MKT_STEP = 34.0


def mkt_points(x, z, yaw, back=-6.0, front=1.65, half=16.0):
    """Footprint samples of a market row at (x, z, yaw): local x -6.0 .. 1.65, z -16 .. 16 (the
    shop fronts on x 0, the crates out to 1.65); the samples with x > 0 come last (17 of them)."""
    cy, sy = math.cos(yaw), math.sin(yaw)
    pts = []
    for lx in (back, back * 2.0 / 3.0, back / 3.0, 0.0, front):
        for k in range(17):
            lz = -half + half / 8.0 * k
            # Basis(UP, yaw): local x -> (cos, -sin), local z -> (sin, cos)
            pts.append((x + lx * cy + lz * sy, z - lx * sy + lz * cy))
    return pts


def markets(tiles, ix, add):
    """10cc: rows of the market module along MKT_STREETS, both sides, where the whole row is clear of
    every building (0.3 m) and every other road (0.5 m; side and main street sidewalks too); on its own
    street the buildings stay behind the sidewalk strip and the crates and awnings, over the sidewalk,
    0.5 m off the asphalt."""
    placed = 0
    rid = -1
    for fn, t in tiles.items():
        for r in t["roads"]:
            rid += 1
            name = r[3] if len(r) > 3 else ""
            if name not in MKT_STREETS:
                continue
            hw = float(r[1]) * 0.5
            pts = r[2]
            for i in range(1, len(pts) // 2):
                ax, az, bx, bz = pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1]
                L = math.hypot(bx - ax, bz - az)
                if L < MKT_LEN + 8.0:
                    continue
                dx, dz = (bx - ax) / L, (bz - az) / L
                n = int((L - 8.0) // MKT_STEP)
                st = (L - n * MKT_STEP) * 0.5 + MKT_STEP * 0.5
                for k in range(n):
                    u = st + k * MKT_STEP
                    for sgn in (-1.0, 1.0):
                        nx, nz = -dz * sgn, dx * sgn          # out of the road
                        off = hw + MKT_FRONT
                        x = ax + dx * u + nx * off
                        z = az + dz * u + nz * off
                        yaw = yaw_x(-nx, -nz)                  # local +x (the shop fronts) to the road
                        ok = True
                        mp = mkt_points(x, z, yaw)
                        for j, (px, pz) in enumerate(mp):
                            own = WALK_EXTRA * 0.5 if j < len(mp) - 17 else ASPHALT_GAP
                            if not kit_free(px, pz) or ix.building_gap(px, pz) < BUILDING_GAP \
                                    or ix.asphalt_gap(px, pz, skip_rid=rid, walk_cls=(2, 3)) < ASPHALT_GAP \
                                    or ix.asphalt_gap(px, pz) < own:
                                ok = False
                                break
                        if ok:
                            add("mkt", x, z, yaw)
                            placed += 1
    return placed


OLD_FRONT = 4.1       # 10ce: house fronts beyond the asphalt edge of a side street (sidewalk 3.5 m)
OLD_MIN_Z = 700.0     # south Tehran: the map's +z is south; Abuzar and Beryanak lie at z 950 .. 1580
OLD_CAP = 40
OLD_PER_ROAD = 2


def old_points(x, z, yaw):
    return mkt_points(x, z, yaw, back=-6.05, front=1.0, half=14.0)


def old_rows(tiles, ix, add):
    """10ce: rows of the 07 house module on south side streets (class 3), both sides, the whole row
    clear of every building (0.3 m) and every other road and its sidewalk (0.5 m); the houses behind
    their own street's sidewalk, the motorbikes on it, 0.5 m off the asphalt. At most OLD_PER_ROAD
    rows a street and OLD_CAP in all, the streets taken in order of a hash so they spread out."""
    cands = []
    rid = -1
    for fn, t in tiles.items():
        for r in t["roads"]:
            rid += 1
            if int(r[0]) != 3:
                continue
            pts = r[2]
            if min(pts[1::2]) < OLD_MIN_Z:
                continue
            cands.append((hash_str(fn + str(rid)), rid, float(r[1]) * 0.5, pts))
    cands.sort()
    placed = 0
    for _, rid, hw, pts in cands:
        if placed >= OLD_CAP:
            break
        here = 0
        for i in range(1, len(pts) // 2):
            if here >= OLD_PER_ROAD or placed >= OLD_CAP:
                break
            ax, az, bx, bz = pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1]
            L = math.hypot(bx - ax, bz - az)
            if L < 36.0:
                continue
            dx, dz = (bx - ax) / L, (bz - az) / L
            u = L * 0.5
            for sgn in (1.0, -1.0):
                if here >= OLD_PER_ROAD or placed >= OLD_CAP:
                    break
                nx, nz = -dz * sgn, dx * sgn
                x = ax + dx * u + nx * (hw + OLD_FRONT)
                z = az + dz * u + nz * (hw + OLD_FRONT)
                yaw = yaw_x(-nx, -nz)
                mp = old_points(x, z, yaw)
                ok = True
                for j, (px, pz) in enumerate(mp):
                    own = WALK_EXTRA * 0.5 if j < len(mp) - 17 else ASPHALT_GAP
                    if not kit_free(px, pz) or ix.building_gap(px, pz) < BUILDING_GAP \
                            or ix.asphalt_gap(px, pz, skip_rid=rid, walk_cls=(2, 3)) < ASPHALT_GAP \
                            or ix.asphalt_gap(px, pz) < own:
                        ok = False
                        break
                if ok:
                    add("old", x, z, yaw)
                    placed += 1
                    here += 1
    return placed


BLV_STREETS = ["بلوار مرزداران"]   # 10cf: the kit's boulevard (05)
BLV_FRONT = 4.1
BLV_STEP = 40.0


def blv_points(x, z, yaw):
    return mkt_points(x, z, yaw, back=-6.03, front=1.4, half=19.0)


def blv_rows(tiles, ix, add):
    """10cf: rows of the 05 boulevard's shop buildings along Marzdaran, every 40 m, on whichever side
    the whole row is clear (the boulevard's other carriageway rules out the inner side by itself)."""
    placed = 0
    rid = -1
    for fn, t in tiles.items():
        for r in t["roads"]:
            rid += 1
            if (r[3] if len(r) > 3 else "") not in BLV_STREETS:
                continue
            hw = float(r[1]) * 0.5
            pts = r[2]
            for i in range(1, len(pts) // 2):
                ax, az, bx, bz = pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1]
                L = math.hypot(bx - ax, bz - az)
                if L < 46.0:
                    continue
                dx, dz = (bx - ax) / L, (bz - az) / L
                n = int((L - 6.0) // BLV_STEP)
                st = (L - n * BLV_STEP) * 0.5 + BLV_STEP * 0.5
                for k in range(n):
                    u = st + k * BLV_STEP
                    for sgn in (-1.0, 1.0):
                        nx, nz = -dz * sgn, dx * sgn
                        x = ax + dx * u + nx * (hw + BLV_FRONT)
                        z = az + dz * u + nz * (hw + BLV_FRONT)
                        yaw = yaw_x(-nx, -nz)
                        mp = blv_points(x, z, yaw)
                        ok = True
                        for j, (px, pz) in enumerate(mp):
                            own = WALK_EXTRA * 0.5 if j < len(mp) - 17 else ASPHALT_GAP
                            if not kit_free(px, pz) or ix.building_gap(px, pz) < BUILDING_GAP \
                                    or ix.asphalt_gap(px, pz, skip_rid=rid, walk_cls=(2, 3)) < ASPHALT_GAP \
                                    or ix.asphalt_gap(px, pz) < own:
                                ok = False
                                break
                        if ok:
                            add("blv", x, z, yaw)
                            placed += 1
    return placed


def hash_str(s):
    h = 2166136261
    for ch in s.encode():
        h = ((h ^ ch) * 16777619) & 0xFFFFFFFF
    return h


def crossing(ix, x, z, rid, dx, dz):
    """True when (x, z) lies on the asphalt of another road crossing direction (dx, dz) at > 30 deg."""
    for si in ix.near_segs(x, z):
        ax, az, bx, bz, hw, cls, r2 = ix.segs[si]
        if r2 == rid:
            continue
        ux, uz = bx - ax, bz - az
        l2 = ux * ux + uz * uz
        if l2 < 0.01:
            continue
        t = max(0.0, min(1.0, ((x - ax) * ux + (z - az) * uz) / l2))
        if math.hypot(x - ax - t * ux, z - az - t * uz) < hw - 0.3:
            ln = math.sqrt(l2)
            if abs((ux * dx + uz * dz) / ln) < 0.87:
                return True
    return False


def verify(out, ix):
    """Independent re-check of every standing prop (sample points of its footprint, its radius off;
    for a plane tree the crown radius against the buildings)."""
    bad = []
    worst = {}
    for fn, kinds in out.items():
        for kind, items in kinds.items():
            for it in items:
                x, z, yaw = it[0], it[1], it[2]
                cy, sy = math.cos(yaw), math.sin(yaw)
                if kind == "rail":
                    pts = [(x + sy * u, z + cy * u) for u in (0.0, 4.0, 8.0)]
                elif kind == "bus":
                    pts = [(x + mx * cy + mz * sy, z - mx * sy + mz * cy) for mx in (-1.1, 1.1) for mz in (-3.24, 3.1)]
                elif kind in ("bump", "hole"):
                    continue
                elif kind == "mkt":
                    pts = mkt_points(x, z, yaw)
                elif kind == "old":
                    pts = old_points(x, z, yaw)
                elif kind == "blv":
                    pts = blv_points(x, z, yaw)
                elif kind == "fount":
                    r7 = 7.0 * it[3]
                    pts = [(x + r7 * math.cos(a * math.pi / 8), z + r7 * math.sin(a * math.pi / 8)) for a in range(16)]
                else:
                    pts = [(x, z)]
                rad = {"rail": 0.06, "pole": 0.09, "ptree": 0.14, "tlight": 0.08, "bus": 0.0, "fount": 0.0, "mkt": 0.0, "old": 0.0, "blv": 0.0}[kind]
                for (px, pz) in pts:
                    a = ix.asphalt_gap(px, pz) - rad
                    b = ix.building_gap(px, pz) - (1.68 if kind == "ptree" else rad)
                    w = worst.setdefault(kind, [1e9, 1e9])
                    w[0] = min(w[0], a)
                    w[1] = min(w[1], b)
                    if a < ASPHALT_GAP - 1e-3 or b < BUILDING_GAP - 1e-3:
                        bad.append((kind, px, pz, a, b))
    return bad, worst


def main():
    tiles = load()
    ix = Index(tiles)
    out = plan(tiles, ix)
    bad, worst = verify(out, ix)
    counts = {}
    for kinds in out.values():
        for k, v in kinds.items():
            counts[k] = counts.get(k, 0) + len(v)
    size = 0
    for fn, kinds in sorted(out.items()):
        kp = os.path.join(MAP, "k_" + fn[2:])
        json.dump(kinds, open(kp, "w"), separators=(",", ":"), sort_keys=True)
        size += os.path.getsize(kp)
    print("KIT counts", json.dumps(counts, sort_keys=True))
    print("KIT tiles", len(out), "bytes", size)
    for k, (a, b) in sorted(worst.items()):
        print("KIT check %-6s nearest asphalt %.2f m, nearest building %.2f m" % (k, a, b))
    print("KIT violations", len(bad))
    for b in bad[:10]:
        print("  ", b)


if __name__ == "__main__":
    main()
