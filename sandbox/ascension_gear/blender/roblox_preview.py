"""Preview the gear the way a Roblox ViewportFrame shows it (v2, 16 Dec).

A ViewportFrame lights everything with Ambient + one directional light and
nothing else: no reflections, shadows, bloom or specular. This script renders
exactly that formula as an emission shader, so what you see here is what the
store, bag and chest reveal will show (before Astra's UI effects):

    colour = Part.Color * vertexColour * (Ambient + LightColor * max(0, N.L))

with the v2 viewport values (Ambient 115,112,135; LightColor 165,158,145;
LightDirection 0.5,-0.65,0.8; see roblox/GearModel notes). Astra's current
values (Ambient 164,167,189; LightColor 255,242,220) add up to over 1.6x, so
every light colour clips to white and the baked shading is lost; --astra
renders with those instead. Back faces are culled like Roblox and Neon parts
are drawn at full brightness. It is a simulation: confirm in the Studio test place.

    venv/bin/python sandbox/ascension_gear/blender/roblox_preview.py -- [tower...] [--old]
"""

import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.argv = [a for a in sys.argv]  # build.py reads its own args: keep ours separate
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
sys.argv = sys.argv[:sys.argv.index("--")] + ["--", "--no-render"] if "--" in sys.argv else sys.argv + ["--", "--no-render"]
sys.path.insert(0, str(HERE))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import build  # noqa: E402
import palette  # noqa: E402

TOWERS = [a for a in args if not a.startswith("--")] or list(palette.TOWERS)
OUT = build.ROOT / "renders" / "roblox"
if "--astra" in args:
    AMBIENT = (164 / 255, 167 / 255, 189 / 255)
    LIGHT = (1.0, 242 / 255, 220 / 255)
else:
    AMBIENT = (115 / 255, 112 / 255, 135 / 255)
    LIGHT = (165 / 255, 158 / 255, 145 / 255)
# Roblox (x, y, z) -> Blender (-x, z, y); the light travels along LightDirection.
_d = Vector((-0.5, 0.8, -0.65)).normalized()
TO_LIGHT = -_d
BG = (0.34, 0.16, 0.78)  # Astra's store purple
_mats = {}


def srgb_to_lin(c):
    c = c / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def roblox_material(tower, rarity, role):
    key = (tower, rarity, role)
    if key in _mats:
        return _mats[key]
    rb_mat, colour, _, _, glow = palette.paint(tower, rarity, role)
    neon = glow and glow > 1
    m = bpy.data.materials.new(f"rbx_{tower}_{rarity}_{role}")
    nt = m.node_tree
    nt.nodes.clear()
    n = nt.nodes.new
    out = n("ShaderNodeOutputMaterial")
    geo = n("ShaderNodeNewGeometry")
    attr = n("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    # N.L
    dot = n("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = TO_LIGHT
    nt.links.new(geo.outputs["Normal"], dot.inputs[0])
    clamp = n("ShaderNodeClamp")
    nt.links.new(dot.outputs["Value"], clamp.inputs["Value"])
    # Ambient + LightColor * ndl
    lit = n("ShaderNodeVectorMath")
    lit.operation = "MULTIPLY_ADD"
    nt.links.new(clamp.outputs["Result"], lit.inputs[0])
    lit.inputs[1].default_value = LIGHT
    lit.inputs[2].default_value = AMBIENT
    base = n("ShaderNodeRGB")
    base.outputs[0].default_value = (*[srgb_to_lin(c) for c in colour], 1)
    tint = n("ShaderNodeVectorMath")
    tint.operation = "MULTIPLY"
    nt.links.new(base.outputs[0], tint.inputs[0])
    nt.links.new(attr.outputs["Color"], tint.inputs[1])
    final = n("ShaderNodeVectorMath")
    final.operation = "MULTIPLY"
    nt.links.new(tint.outputs[0], final.inputs[0])
    if neon:
        # Neon ignores lighting; outline vertices (black) never sit on glow parts.
        final.inputs[1].default_value = (1.0, 1.0, 1.0)
        nt.links.new(base.outputs[0], final.inputs[0])
    else:
        nt.links.new(lit.outputs[0], final.inputs[1])
    emit = n("ShaderNodeEmission")
    nt.links.new(final.outputs[0], emit.inputs["Color"])
    cull = n("ShaderNodeMixShader")
    nt.links.new(geo.outputs["Backfacing"], cull.inputs["Fac"])
    nt.links.new(emit.outputs[0], cull.inputs[1])
    nt.links.new(n("ShaderNodeBsdfTransparent").outputs[0], cull.inputs[2])
    nt.links.new(cull.outputs[0], out.inputs["Surface"])
    _mats[key] = m
    return m


def shoot(objs, path, res=(1920, 1080), pad=0.1):
    scene = bpy.context.scene
    lo, hi = build.world_bounds(objs)
    centre = (lo + hi) / 2
    w, h = hi.x - lo.x, hi.z - lo.z
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w, h * res[0] / res[1]) * (1 + pad)
    tilt = math.radians(6)
    cam.location = (centre.x, centre.y - 30 * math.cos(tilt), centre.z + 30 * math.sin(tilt))
    cam.rotation_euler = (math.pi / 2 - tilt, 0, 0)
    cam.data.clip_end = 100
    scene.camera = cam
    world = bpy.data.worlds.new("bg")
    world.node_tree.nodes["Background"].inputs[0].default_value = (*[srgb_to_lin(c * 255) for c in BG], 1)
    scene.world = world
    r = scene.render
    r.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0
    scene.cycles.transparent_max_bounces = 8
    r.resolution_x, r.resolution_y = res
    scene.view_settings.view_transform = "Standard"
    r.image_settings.file_format = "JPEG"
    r.image_settings.quality = 90
    r.filepath = str(path)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    print(f"[preview] {path}")


def main():
    build.material = roblox_material  # place_item paints through build.material
    build.reset()
    everything = {}
    for key in TOWERS:
        tower, info, kits, raw = build.build_tower(key)
        meshes = {nm: {"mesh": raw[nm], "role": info[nm]["role"]} for nm in raw}
        everything[key] = (meshes, kits)
        build.clear_scene()
        coll = build.new_coll(f"{key}_ladder")
        first = {k: next(iter(kits[k]["variants"].values())) for k in kits}
        rows = [[(meshes, key, first[k], r, kits[k], r.upper() if k == "sword" else "", build.RC[r])
                  for r in palette.RARITIES for k in ("sword", "shield")],
                [(meshes, key, first[k], r, kits[k], "", build.RC[r])
                 for r in palette.RARITIES for k in ("mage_staff", "healer_staff")]]
        objs = build.layout_rows(rows, coll, gap=0.3)
        for o in objs:
            if o.type == "FONT":
                o.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1.0
        shoot(objs, OUT / f"{key}_ladder_roblox.jpg")
        build.clear_scene()
        coll = build.new_coll(f"{key}_variants")
        allv = []
        for kind in ("sword", "shield"):
            allv.append([(meshes, key, plist, "epic", kits[kind], "", (0, 0, 0))
                         for vid, plist in kits[kind]["variants"].items()])
        allv.append([(meshes, key, plist, "legendary", kits[kind], "", (0, 0, 0))
                     for kind in ("mage_staff", "healer_staff") for vid, plist in kits[kind]["variants"].items()])
        wrapped = [row[i:i + 12] for row in allv for i in range(0, len(row), 12)]
        objs = build.layout_rows(wrapped, coll, gap=0.3)
        shoot(objs, OUT / f"{key}_variants_roblox.jpg", res=(1920, 1920) if len(wrapped) > 4 else (1920, 1080))




def reveal(tower_key="norse", kind="sword", rarity="legendary", path=None, bg=(0.96, 0.62, 0.26)):
    """One item framed like Astra's chest reveal / Exhibit.preview (FOV 28,
    camera at Roblox (2.9, 1.1, -15), sword tilted 0.41 rad)."""
    global BG
    BG = bg
    build.material = roblox_material
    build.reset()
    _mats.clear()
    tower, info, kits, raw = build.build_tower(tower_key)
    meshes = {nm: {"mesh": raw[nm], "role": info[nm]["role"]} for nm in raw}
    build.clear_scene()
    coll = build.new_coll("reveal")
    plist = next(iter(kits[kind]["variants"].values()))
    tilt = 0.0 if kind == "shield" else 0.41
    # Roblox rotation about Z by tilt -> Blender axes (-x, z, y): rotation about Blender Y by -tilt.
    objs = build.place_item(meshes, tower_key, plist, rarity, Matrix.Rotation(-tilt, 4, "Y"), kits[kind], coll)
    lo, hi = build.world_bounds(objs)
    centre = (lo + hi) / 2
    for o in objs:
        o.matrix_world = Matrix.Translation(-centre) @ o.matrix_world
    scene = bpy.context.scene
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.data.angle = math.radians(28)
    size = max(hi - lo)
    dist = size * 2.3
    eye = Vector((-2.9, -15, 1.1)).normalized() * dist
    cam.location = eye
    cam.rotation_euler = (-eye).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    world = bpy.data.worlds.new("bg")
    world.node_tree.nodes["Background"].inputs[0].default_value = (*[srgb_to_lin(c * 255) for c in BG], 1)
    scene.world = world
    r = scene.render
    r.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.max_bounces = 0
    scene.cycles.transparent_max_bounces = 8
    r.resolution_x, r.resolution_y = 800, 800
    scene.view_settings.view_transform = "Standard"
    r.image_settings.file_format = "JPEG"
    r.filepath = str(path or OUT / f"reveal_{tower_key}_{kind}_{rarity}.jpg")
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print(f"[preview] {r.filepath}")


if __name__ == "__main__":
    if "--reveal" in args:
        for t in TOWERS:
            for kind in ("sword", "shield", "mage_staff", "healer_staff"):
                reveal(t, kind, "legendary")
    else:
        main()
