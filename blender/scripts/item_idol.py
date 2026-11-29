"""Loot: Humming Idol (1.2 x 2.2 x 1.2 studs). The rarest find: a small
gilt figure on a stepped plinth. It sits hunched with its knees drawn up
and its long arms wrapped round them, its head far too tall and bowed,
with a deep groove down the face where the gold is worn through. Sculpted
(organic.py) and baked: bright gold on the high points, tarnished black
in the hollows, the plinth chipped."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import bpy  # noqa: E402  (bpy first: bmesh needs it when run as a module)
import bmesh  # noqa: E402
from mathutils import Matrix  # noqa: E402

import kit  # noqa: E402
from kit import cf  # noqa: E402
import organic as og  # noqa: E402

V = og.V
SET = "bake_item_idol"
GOLD = (196, 150, 60)
kit.roblox_export.reset_scene()

fig = og.Sculpt()
P = "Figure"
fig.tube((0, 0.42, 0.12), (0, 1.25, -0.02), 0, part=P, profile=[(0, 0.34), (0.4, 0.33), (0.8, 0.26), (1, 0.2)], flat=(1.0, 0.85))  # hunched body
for s in (-1, 1):
    fig.tube((s * 0.18, 0.5, 0.05), (s * 0.16, 0.95, -0.32), 0.15, 0.12, P)  # thigh, knees drawn up
    fig.tube((s * 0.16, 0.95, -0.32), (s * 0.15, 0.42, -0.4), 0.11, 0.08, P)  # shin
    fig.ball((s * 0.15, 0.4, -0.46), 0.08, P, scale=(1, 0.6, 1.6))  # foot
    fig.tube((s * 0.3, 1.2, -0.02), (s * 0.34, 0.85, -0.42), 0.08, 0.065, P)  # upper arm
    fig.tube((s * 0.34, 0.85, -0.42), (-s * 0.06, 0.78, -0.5), 0.065, 0.055, P)  # forearm round the knees
    fig.ball((-s * 0.08, 0.78, -0.5), 0.06, P, scale=(1.3, 0.8, 1))  # hands clasped
fig.tube((0, 1.18, -0.06), (0, 1.36, -0.16), 0.11, 0.1, P)  # neck
fig.tube((0, 1.3, -0.18), (0, 2.16, -0.3), 0, part=P, profile=[(0, 0.12), (0.2, 0.22), (0.6, 0.24), (0.9, 0.18), (1, 0.08)], flat=(0.82, 1.0))  # tall bowed head
fig_hi = fig.build(res={"Body": 0.02}, voxel=0.012, smooth=4)
# the groove worn down the face, and two pits for eyes
cuts = []
for at, size in (((0, 1.78, -0.52), (0.035, 0.32, 0.08)), ((-0.08, 1.62, -0.48), (0.04, 0.03, 0.05)), ((0.08, 1.62, -0.48), (0.04, 0.03, 0.05))):
    c = og.kit_object(kit.Mesh("cut").ball(1.0, cf(*at), segments=20, scale=size), "cut")
    b = fig_hi.modifiers.new("cut", "BOOLEAN")
    b.operation, b.solver, b.object = "DIFFERENCE", "EXACT", c
    og.apply_modifiers(fig_hi)
    cuts.append(c)
for c in cuts:
    bpy.data.objects.remove(c)
fig_lo = og.decimate(og.copy(fig_hi, "fig_lo"), 3200)
tex = og.texture("hammered", "STUCCI", noise_scale=0.03, turbulence=3.0)
og.displace(fig_hi, tex, 0.003)
og.apply_modifiers(fig_hi)

plinth = kit.Mesh("Plinth", "foil", GOLD)
plinth.box((1.16, 0.16, 1.16), cf(0, 0.08, 0), bevel=0.04, segments=2)
plinth.box((1.0, 0.14, 1.0), cf(0, 0.23, 0), bevel=0.04, segments=2)
plinth.box((0.86, 0.1, 0.86), cf(0, 0.35, 0), bevel=0.03, segments=2)
bmesh.ops.triangulate(plinth.bm, faces=plinth.bm.faces)
plinth_lo = og.kit_object(plinth, "plinth_lo")
plinth_hi = og.kit_object(plinth, "plinth_hi")
s = plinth_hi.modifiers.new("sub", "SUBSURF")
s.subdivision_type = "SIMPLE"
s.levels = 3
og.apply_modifiers(plinth_hi)
og.displace(plinth_hi, og.texture("chips", "CLOUDS", noise_scale=0.06, noise_depth=3), 0.006)
og.apply_modifiers(plinth_hi)

# Bake in a Z-up copy (so "up" in the material is up), like organic.bake_kit.
ZUP = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
for o in (fig_hi, fig_lo, plinth_lo, plinth_hi):
    o.data.transform(ZUP)
low = og.join([fig_lo, plinth_lo], "low")
og.unwrap(low, angle=55, margin=0.005)
og.set_material(fig_hi, og.wear_material("foil", GOLD, seed=1))
og.set_material(plinth_hi, og.wear_material("foil", (170, 128, 52), seed=2))
og.bake(low, [fig_hi, plinth_hi], SET, size=1024, extrusion=0.03, ray=0.08, metal=None)

# Back to studs (Roblox axes) and into kit meshes, UVs kept.
low.data.transform(ZUP.inverted())
lm = low.data
nfig = len(fig_lo.data.polygons)
bm = bmesh.new()
bm.from_mesh(lm)
bmesh.ops.triangulate(bm, faces=bm.faces)
uv = bm.loops.layers.uv.active
out = {}
bm.faces.ensure_lookup_table()
for f in bm.faces:
    name = "Figure" if f.index < nfig else "Plinth"
    dst = out.get(name)
    if dst is None:
        dst = out[name] = bmesh.new()
        dst.loops.layers.uv.new("UVMap")
    duv = dst.loops.layers.uv.active
    nf = dst.faces.new([dst.verts.new(l.vert.co) for l in f.loops])
    for a, b in zip(nf.loops, f.loops):
        a[duv].uv = b[uv].uv
meshes = []
for name in ("Figure", "Plinth"):
    m = kit.Mesh(name, "foil", GOLD)
    m.bm.free()
    m.bm = out[name]
    m.keep_uv = True
    m.look["surface"] = "SHIFT_Bake_item_idol"
    meshes.append(m)
kit.finish(meshes, "item_idol", budget=7000)
