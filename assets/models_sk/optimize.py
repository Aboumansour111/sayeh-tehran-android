# Blender 4.3 headless: optimise owner's Sketchfab models for Sayeh (phone).
# blender -b -P optimize.py -- <job>
import bpy, sys, os, math
from mathutils import Vector
SK = "/workspace/work/sk"
OUT = SK + "/out"; os.makedirs(OUT, exist_ok=True)
TEX = 512

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def imp(folder):
    import glob
    p = glob.glob(f"{SK}/{folder}*/scene.gltf")[0]
    bpy.ops.import_scene.gltf(filepath=p)

def meshes(objs=None):
    return [o for o in (objs or bpy.context.scene.objects) if o.type == "MESH"]

def tris(objs):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes(objs))

def shrink_textures():
    for img in bpy.data.images:
        if img.size[0] > TEX or img.size[1] > TEX:
            s = TEX / max(img.size)
            img.scale(max(4, int(img.size[0] * s)), max(4, int(img.size[1] * s)))
        img.pack()

def decimate(objs, target):
    t = tris(objs)
    if t <= target: return
    r = max(0.02, target / t)
    for o in meshes(objs):
        if len(o.data.polygons) < 40: continue
        m = o.modifiers.new("dec", "DECIMATE"); m.ratio = r; m.use_collapse_triangulate = True

def bbox(objs):
    mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
    for o in meshes(objs):
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    return mn, mx

def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True,
        export_apply=True, export_image_format="JPEG", export_jpeg_quality=80)
    mn, mx = bbox(objs)
    print(f"OUT {name} tris={tris(objs)} size={tuple(round(v,2) for v in (mx-mn))}")

def descendants(o):
    r = [o]
    for c in o.children: r += descendants(c)
    return r

def whole(folder, name, target):
    reset(); imp(folder); shrink_textures()
    objs = list(bpy.context.scene.objects)
    decimate(objs, target); export(name, objs)

def civil():
    reset(); imp("generic_civil"); shrink_textures()
    root = bpy.data.objects.get("RootNode")
    for g in list(root.children):
        nm = g.name.split(".")[0]
        if "police" in nm.lower(): continue
        objs = descendants(g)
        if not meshes(objs): continue
        mn, mx = bbox(objs); c = (mn + mx) / 2
        # move group to origin: shift its top empty in world space
        g.matrix_world.translation -= Vector((c.x, c.y, mn.z))
        bpy.context.view_layer.update()
        decimate(objs, 12000)
        export("civil_" + nm.lower(), objs)
        g.matrix_world.translation += Vector((c.x, c.y, mn.z)); bpy.context.view_layer.update()

def trees():
    reset(); imp("low_poly_tree"); shrink_textures()
    barks = [o for o in bpy.context.scene.objects if o.name.startswith("Bark")]
    leaves = [o for o in bpy.context.scene.objects if o.name.startswith("Leaves")]
    def ctr(o):
        mn, mx = bbox(descendants(o)); return (mn + mx) / 2, mn, mx
    used = set(); n = 0
    sizes = []
    for b in barks:
        cb, mnb, mxb = ctr(b)
        best = None; bd = 1e9
        for l in leaves:
            if l.name in used: continue
            cl, _, _ = ctr(l); d = (Vector((cl.x, cl.y)) - Vector((cb.x, cb.y))).length
            if d < bd: bd, best = d, l
        if best is None or bd > 3.0: continue
        used.add(best.name)
        objs = [b, best]
        allo = descendants(b) + descendants(best)
        mn, mx = bbox(allo)
        sizes.append((mx.z - mn.z, objs, mn, mx, allo))
    sizes.sort(key=lambda s: s[0]); print("TREES", len(sizes))
    pick = [sizes[int(i * (len(sizes) - 1) / 3)] for i in range(4)] if len(sizes) >= 4 else sizes
    for i, (h, objs, mn, mx, allo) in enumerate(pick):
        c = (mn + mx) / 2
        for o in objs:
            mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
        bpy.context.view_layer.update()
        for o in objs:
            o.matrix_world.translation -= Vector((c.x, c.y, mn.z))
        bpy.context.view_layer.update()
        decimate(allo, 2500)
        export(f"tree_park_{i+1}", allo)

job = sys.argv[sys.argv.index("--") + 1]
if job == "civil": civil()
elif job == "trees": trees()
else:
    folder, name, target = job.split(":")
    whole(folder, name, int(target))
