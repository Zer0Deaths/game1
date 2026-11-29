"""Render a preview sheet of a SHIFT model (Cycles, headless).

    blender --background --factory-startup --python blender/tools/preview.py -- <name> [out.png] [--torch] [--clay]

Loads blender/exports/<name>.fbx (exactly what goes to Roblox) and, when the
model has a baked set (assets/textures/bake_<name>_*.png), dresses it in
those maps. Renders a row of views: front, three-quarter, side, back on a
neutral grey; --torch renders them instead as the game would show them, in
the dark, lit only by a torch from the camera with a faint warm haze.
--clay ignores the textures (form only). Writes exports/<name>_preview.png.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))
import organic as og  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
flags = {a for a in args if a.startswith("--")}
args = [a for a in args if not a.startswith("--")]
NAME = args[0]
EXPORTS = Path(__file__).resolve().parent.parent / "exports"
OUT = Path(args[1]) if len(args) > 1 else EXPORTS / f"{NAME}_preview.png"
TORCH = "--torch" in flags
CLAY = "--clay" in flags
CLOSE = "--close" in flags  # frame the top third (head and shoulders)
W, H = (520, 760)


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(EXPORTS / f"{NAME}.fbx"))
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    set_name = f"bake_{NAME}"
    if not CLAY and (og.TEXTURES / f"{set_name}_colour.png").exists():
        mat = og.textured_material(set_name)
        for o in objs:
            o.data.materials.clear()
            o.data.materials.append(mat)
    elif CLAY:
        mat, nt, bsdf = og.principled("clay")
        bsdf.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1)
        bsdf.inputs["Roughness"].default_value = 0.6
        for o in objs:
            o.data.materials.clear()
            o.data.materials.append(mat)
    return objs


def bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def render_views(objs, out):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48 if TORCH else 24
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.view_settings.view_transform = "AgX" if not TORCH else "Standard"
    sc.view_settings.look = "None"
    lo, hi = bounds(objs)
    centre = (lo + hi) / 2
    size = max(hi - lo)
    if CLOSE:
        centre = Vector((centre.x, centre.y, hi.z - (hi.z - lo.z) * 0.22))
        size = size * 0.3
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    if TORCH:
        bg.inputs["Color"].default_value = (0.012, 0.010, 0.006, 1)
        bg.inputs["Strength"].default_value = 1.0
    else:
        bg.inputs["Color"].default_value = (0.42, 0.42, 0.42, 1)
        bg.inputs["Strength"].default_value = 0.6
        key = bpy.data.lights.new("key", "AREA")
        key.energy = 60 * size * size
        key.size = size
        k = bpy.data.objects.new("key", key)
        k.location = centre + Vector((-size, -size * 1.2, size * 0.9))
        k.rotation_euler = (centre - k.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(k)
        rim = bpy.data.lights.new("rim", "AREA")
        rim.energy = 40 * size * size
        rim.size = size
        r = bpy.data.objects.new("rim", rim)
        r.location = centre + Vector((size, size * 1.2, size * 0.6))
        r.rotation_euler = (centre - r.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(r)
        floor = bpy.data.meshes.new("floor")
        floor.from_pydata([(-50, -50, lo.z), (50, -50, lo.z), (50, 50, lo.z), (-50, 50, lo.z)], [], [(0, 1, 2, 3)])
        sc.collection.objects.link(bpy.data.objects.new("floor", floor))
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 50
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    torch = None
    if TORCH:
        tl = bpy.data.lights.new("torch", "SPOT")
        tl.energy = 900 * (size / 9) ** 2
        tl.spot_size = math.radians(38)
        tl.spot_blend = 0.6
        tl.color = (1.0, 0.92, 0.78)
        tl.shadow_soft_size = 0.05
        torch = bpy.data.objects.new("torch", tl)
        sc.collection.objects.link(torch)
        haze = bpy.data.lights.new("haze", "AREA")
        haze.energy = 12 * size * size
        haze.size = size * 3
        haze.color = (1.0, 0.85, 0.5)
        hz = bpy.data.objects.new("haze", haze)
        hz.location = centre + Vector((0, 0, size * 1.4))
        sc.collection.objects.link(hz)
    views = [("front", 0), ("three-quarter", 35), ("side", 90), ("back", 180)]
    if TORCH:
        views = [("front", 0), ("three-quarter", 30), ("low", 12)]
    if CLOSE:
        views = [("low", 0), ("three-quarter", 40), ("side", 90)]
    frames = []
    dist = size * 2.1 if not TORCH else size * 1.45
    for label, ang in views:
        a = math.radians(ang)
        eye_h = centre.z + (size * 0.05 if label != "low" else -size * 0.25)
        cam.location = Vector((centre.x + math.sin(a) * dist, centre.y - math.cos(a) * dist, eye_h))
        cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
        if torch:
            torch.location = cam.location + Vector((0.2, 0, -0.3))
            torch.rotation_euler = cam.rotation_euler
        path = EXPORTS / f"_view_{label}.png"
        sc.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        frames.append(path)
    # side by side
    import numpy as np
    imgs = []
    for p in frames:
        im = bpy.data.images.load(str(p))
        imgs.append(np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4))
    sheet = np.concatenate(imgs, axis=1)
    out_img = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=False)
    out_img.pixels[:] = sheet.ravel()
    out_img.filepath_raw = str(out)
    out_img.file_format = "PNG"
    out_img.save()
    for p in frames:
        p.unlink()
    print(f"[preview] wrote {out}")


render_views(load(), OUT)
