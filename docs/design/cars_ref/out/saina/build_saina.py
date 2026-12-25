"""
Saipa Saina (4-door sedan) - low-poly build script for Blender 4.3.

STATUS: UNTESTED DRAFT. Written without running Blender (not available in the
authoring environment). Run:  blender -b -P build_saina.py
Known gaps are listed in README-fa.md (wheel arches, lights, grille, mirrors,
handles, plates, side glass, rims, B/C pillars, door seams).
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector

OUT_DIR = os.environ.get("SAINA_OUT", os.path.dirname(os.path.abspath(__file__)))
CAR = "saina"

# Dimensions from the README table (Wikipedia). Not independently re-checked.
L, W, H, WB = 4.215, 1.663, 1.484, 2.415
HALF_L = L / 2.0

WHITE = (0.92, 0.92, 0.92, 1.0)
GLASS = (0.12, 0.16, 0.20, 1.0)
TYRE = (0.04, 0.04, 0.04, 1.0)


def fy(x):
    """Distance from front bumper (m) -> Blender Y (front is +Y)."""
    return HALF_L - x


def interp(pts, x):
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, v0), (x1, v1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            return v0 + (x - x0) / (x1 - x0) * (v1 - v0)
    return pts[-1][1]


# Side silhouette: (metres from front bumper, height of roof/hood top).
# Estimated from the side photo (1.jpg), roughly +/- 3 cm.
TOP_PROFILE = [(0.00, 0.65), (0.04, 0.65), (0.38, 0.79), (1.11, 1.03), (1.72, 1.46),
               (2.38, 1.48), (3.11, 1.45), (4.15, 1.04), (4.21, 0.90)]
# Half width of the body by station (estimate).
HALF_PROFILE = [(0.00, 0.66), (0.38, 0.78), (1.11, 0.82), (2.00, 0.83),
                (3.11, 0.82), (4.00, 0.80), (4.21, 0.72)]
ZB = 0.20          # underbody height
N_RING = 48        # vertices per cross-section
N_SECT = 50        # cross-sections along the length


def sgn_pow(v, e):
    return math.copysign(abs(v) ** e, v)


def ring_at(x):
    y = fy(x)
    w = interp(HALF_PROFILE, x)
    zt = interp(TOP_PROFILE, x)
    zc, hz = (ZB + zt) / 2.0, (zt - ZB) / 2.0
    pts = []
    for i in range(N_RING):
        t = 2.0 * math.pi * i / N_RING
        c, s = math.cos(t), math.sin(t)
        px = w * sgn_pow(c, 0.45) * (1.0 - 0.05 * max(s, 0.0))   # slight tumblehome
        pz = zc + hz * sgn_pow(s, 0.45) + 0.012 * max(s, 0.0) * (1.0 - abs(c))
        pts.append(Vector((px, y, pz)))
    return pts


def make_material():
    mat = bpy.data.materials.new("VertexColor")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def finish(name, bm, rgba):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    layer = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")
    for f in bm.faces:
        for lp in f.loops:
            lp[layer] = rgba
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def build_body():
    bm = bmesh.new()
    rings = []
    for k in range(N_SECT):
        x = L * k / (N_SECT - 1)
        rings.append([bm.verts.new(p) for p in ring_at(x)])
    for a, b in zip(rings, rings[1:]):
        for j in range(N_RING):
            k = (j + 1) % N_RING
            bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return finish("Body", bm, WHITE)


def build_wheel(name, cx, cy, cz):
    bm = bmesh.new()
    n, r, hw = 24, 0.295, 0.0875
    a = [bm.verts.new((-hw, r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n))) for i in range(n)]
    b = [bm.verts.new((hw, r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n))) for i in range(n)]
    for j in range(n):
        k = (j + 1) % n
        bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(a)
    bm.faces.new(b)
    ob = finish(name, bm, TYRE)
    ob.location = (cx, cy, cz)
    return ob


def build_door(name, lat, hinge_y, z0):
    # Origin at the front hinge line, bottom. Door extends toward the rear (-Y).
    bm = bmesh.new()
    for dx in (-0.02, 0.02):
        for dy in (-1.05, 0.0):
            for dz in (0.0, 0.80):
                bm.verts.new((dx, dy, dz))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    ob = finish(name, bm, WHITE)
    ob.location = (lat, hinge_y, z0)
    return ob


def build_glass(name, side):
    # Windshield half. side = -1 (left, -X) or +1 (right, +X).
    bm = bmesh.new()
    x0, z0 = 1.11, 1.03
    x1, z1 = 1.72, 1.46
    outer = 0.75 * side
    pts = [(0.0, x0, z0), (outer, x0, z0), (outer, x1, z1), (0.0, x1, z1)]
    vs = [bm.verts.new((px, fy(xx), zz)) for px, xx, zz in pts]
    bm.faces.new(vs)
    return finish(name, bm, GLASS)


def make_root(name):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    return e


def tri_count(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = make_material()

    lod0 = {
        "Body": build_body(),
        "Wheel_FL": build_wheel("Wheel_FL", -0.715, fy(0.80), 0.295),
        "Wheel_FR": build_wheel("Wheel_FR", 0.715, fy(0.80), 0.295),
        "Wheel_RL": build_wheel("Wheel_RL", -0.715, fy(3.215), 0.295),
        "Wheel_RR": build_wheel("Wheel_RR", 0.715, fy(3.215), 0.295),
        "Door_Left": build_door("Door_Left", -0.80, fy(1.14), 0.22),
        "Door_Right": build_door("Door_Right", 0.80, fy(1.14), 0.22),
        "Glass_FL": build_glass("Glass_FL", -1),
        "Glass_FR": build_glass("Glass_FR", 1),
    }
    for ob in lod0.values():
        ob.data.materials.append(mat)

    root0 = make_root(f"{CAR}_LOD0")
    for name, ob in lod0.items():
        ob.name = f"{name}_LOD0"
        ob.parent = root0

    root1 = make_root(f"{CAR}_LOD1")
    for name, ob in list(lod0.items()):
        dup = ob.copy()
        dup.data = ob.data.copy()
        dup.name = f"{name}_LOD1"
        bpy.context.scene.collection.objects.link(dup)
        bpy.context.view_layer.objects.active = dup
        mod = dup.modifiers.new("dec", 'DECIMATE')
        mod.ratio = 0.33
        bpy.ops.object.modifier_apply(modifier=mod.name)
        dup.parent = root1

    total = {}
    for ob in bpy.data.objects:
        if ob.type == 'MESH':
            key = ob.name.rsplit("_LOD", 1)[1]
            total[key] = total.get(key, 0) + tri_count(ob)
    print("TRIANGLES per LOD:", total)
    print("LOD0 target 4000-8000; LOD1 about one third.")

    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT_DIR, f"{CAR}.glb"),
        export_format='GLB',
        use_selection=False,
        export_yup=True,
        export_vertex_color='ACTIVE',
        export_materials='EXPORT',
    )


if __name__ == "__main__":
    main()
