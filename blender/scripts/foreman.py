"""The Foreman (v2): SHIFT's last-minute entity, sculpted and baked.

Original design (no other game's entity), same as before: a broad, square,
stiff figure in work clothes with nothing under its hard hat. It is wrong in
a quieter way than the Tenant:
  * there is no head. Inside the turned-up collar, under the brim, is a
    head-shaped hole of pure black (FaceVoid, a Neon black mesh, so no
    light ever lands on it). The hat sits on nothing,
  * the shoulders are far too broad for a body with no head, and the arms
    are too long: the gloved hands hang at the knees,
  * everything else is ordinary, real and worn: a heavy donkey jacket with
    a wipe-clean yoke across the shoulders, done up to the top, sagging
    and creased at the elbows and the hem; work trousers bagged at the
    knee; cracked leather gloves; scuffed steel-toe boots on thick soles;
    reflective tape gone grey that still flares in a torch beam; an old
    hard hat yellowed and scratched; a ring of keys on the belt.
It stands bolt upright and walks stiff-legged, and it never turns to look.

Pipeline: blender/lib/organic.py, like the Tenant (sculpted clothes with
displaced folds -> decimated low poly cut into R15 parts -> one baked 1024
atlas, set "bake_foreman", metalness included for the tape, buckle and
buttons). The void and the keys stay plain kit meshes welded on (attach).

Frame: feet on y = 0, facing -Z, its left at -X (Roblox R15), at
Config.FOREMAN.height = 8.6. Joints as before (EntityRig and the walk use
them).
"""
import json
import math
import os
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import bpy  # noqa: E402  (bpy first: bmesh needs it when run as a module)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import kit  # noqa: E402
from kit import cf  # noqa: E402
import organic as og  # noqa: E402

V = og.V
SET = "bake_foreman"

JOINTS = {
    "Root": (0.0, 4.0, 0.0),
    "Waist": (0.0, 4.6, 0.0),
    "Neck": (0.0, 7.4, 0.0),
}
for side, s in (("Left", -1), ("Right", 1)):
    JOINTS[f"{side}Shoulder"] = (s * 1.86, 6.85, -0.06)
    JOINTS[f"{side}Elbow"] = (s * 2.06, 4.75, 0.02)
    JOINTS[f"{side}Wrist"] = (s * 2.1, 2.85, -0.1)
    JOINTS[f"{side}Hip"] = (s * 0.56, 3.85, 0.0)
    JOINTS[f"{side}Knee"] = (s * 0.6, 2.25, -0.05)
    JOINTS[f"{side}Ankle"] = (s * 0.6, 0.72, 0.05)
J = {k: V(v) for k, v in JOINTS.items()}

kit.roblox_export.reset_scene()

jacket = og.Sculpt()
trousers = og.Sculpt()
gloves = og.Sculpt()
boots = og.Sculpt()
tags = og.Sculpt()  # segmentation only

# -- jacket: body, shoulders hunched round an empty collar, sleeves -----------
jacket.tube((0, 4.25, 0.0), (0, 7.3, -0.04), 0, part="UpperTorso",
            profile=[(0, 0.9), (0.12, 0.88), (0.35, 0.95), (0.55, 1.08), (0.75, 1.22), (0.9, 1.26), (1, 1.05)], flat=(1.36, 0.7))
for s in (-1, 1):
    jacket.ball((s * 1.6, 6.95, -0.08), 0.6, "UpperTorso", scale=(1.15, 0.85, 1.05))  # shoulders, hunched up
    jacket.tube((s * 0.5, 7.32, 0.02), (s * 1.5, 7.05, -0.06), 0.4, 0.44, "UpperTorso")  # the slope up to the collar
    sh, el, wr = J["LeftShoulder" if s < 0 else "RightShoulder"], J["LeftElbow" if s < 0 else "RightElbow"], J["LeftWrist" if s < 0 else "RightWrist"]
    sname = "Left" if s < 0 else "Right"
    jacket.tube(sh + V((0, 0.1, 0)), el, 0.5, 0.43, f"{sname}UpperArm", profile=[(0, 0.5), (0.25, 0.48), (0.8, 0.43), (1, 0.42)])
    jacket.ball(el + V((0, 0, 0.06)), 0.42, f"{sname}UpperArm")  # the elbow, bagged
    jacket.tube(el, wr + V((0, 0.12, 0)), 0.44, 0.42, f"{sname}LowerArm", profile=[(0, 0.44), (0.55, 0.41), (0.85, 0.43), (1, 0.44)])
# hem: the jacket hangs over the trousers, a little flared
jacket.tube((0, 4.18, 0.0), (0, 4.5, 0.0), 0, part="LowerTorso", profile=[(0, 0.93), (1, 0.9)], flat=(1.38, 0.72))

# -- trousers ------------------------------------------------------------------
trousers.tube((0, 3.55, 0.0), (0, 4.3, 0.0), 0, part="LowerTorso", profile=[(0, 0.8), (0.5, 0.88), (1, 0.85)], flat=(1.2, 0.72))
for s, sname in ((-1, "Left"), (1, "Right")):
    hp, kn, an = J[f"{sname}Hip"], J[f"{sname}Knee"], J[f"{sname}Ankle"]
    trousers.tube(hp + V((0, 0.15, 0)), kn, 0.56, 0.47, f"{sname}UpperLeg", profile=[(0, 0.58), (0.3, 0.56), (0.85, 0.48), (1, 0.47)])
    trousers.ball(kn + V((0, 0, -0.05)), 0.46, f"{sname}UpperLeg")  # bagged at the knee
    trousers.tube(kn, an + V((0, 0.55, 0)), 0.45, 0.41, f"{sname}LowerLeg")

# -- gloves: heavy, curled, the fingers too thick ----------------------------------
for s, sname in ((-1, "Left"), (1, "Right")):
    wr = J[f"{sname}Wrist"]
    gloves.tube(wr + V((0, 0.2, 0)), wr + V((0, -0.05, 0)), 0.4, 0.37, f"{sname}Hand")  # gauntlet cuff
    knuckle = wr + V((s * 0.02, -0.68, -0.02))
    gloves.tube(wr, knuckle, 0, part=f"{sname}Hand", profile=[(0, 0.33), (0.45, 0.4), (1, 0.36)], flat=(0.55, 1.0))
    for dz, length in ((-0.22, 0.6), (-0.075, 0.7), (0.075, 0.68), (0.22, 0.56)):
        base = knuckle + V((0, 0.03, dz))
        mid = base + V((-s * 0.04, -length * 0.55, 0.03))
        tip = mid + V((-s * 0.12, -length * 0.4, 0.07))
        gloves.path([base, mid, tip], [0.12, 0.115, 0.085], f"{sname}Hand")
    th0 = wr + V((-s * 0.12, -0.3, -0.24))
    gloves.path([th0, th0 + V((-s * 0.1, -0.28, -0.08)), th0 + V((-s * 0.14, -0.5, -0.14))], [0.13, 0.12, 0.085], f"{sname}Hand")

# -- boots: leather uppers over the trouser leg, steel toe caps -------------------
for s, sname in ((-1, "Left"), (1, "Right")):
    an = J[f"{sname}Ankle"]
    boots.tube((an.x, 1.15, an.z), (an.x, 0.4, an.z), 0.47, 0.49, f"{sname}Foot")
    boots.tube((an.x, 0.36, an.z + 0.4), (an.x + s * 0.02, 0.36, an.z - 0.95), 0, part=f"{sname}Foot",
               profile=[(0, 0.3), (0.3, 0.38), (0.75, 0.38), (1, 0.3)], flat=(1.1, 0.75))
    boots.ball((an.x + s * 0.02, 0.33, an.z - 0.86), 0.3, f"{sname}Foot", scale=(1.15, 0.75, 0.9))  # toe cap

# -- pieces modelled with the kit ---------------------------------------------------------
collar = kit.Mesh("collar")
collar.lathe((0, 7.15, 0.02), (0, 7.68, 0.04), [(0, 0.7), (0.5, 0.72), (1, 0.78)], segments=40, flat=(1.0, 0.92))
_solid = bmesh.ops.solidify(collar.bm, geom=list(collar.bm.faces), thickness=0.08)
buttons = kit.Mesh("buttons")
for i in range(4):  # done up to the top
    buttons.cyl(0.05, 0.085, cf(0.04, 4.95 + i * 0.6, -0.66 - i * 0.07, rx=math.radians(90)), segments=14, bevel=0.015)
flaps = kit.Mesh("flaps")
for s in (-1, 1):
    flaps.box((0.74, 0.22, 0.07), cf(s * 0.66, 5.3, -0.66), bevel=0.025, segments=2)  # pocket flaps
belt = kit.Mesh("belt")
belt.lathe((0, 4.22, 0), (0, 4.42, 0), [(0, 1.0), (0.5, 1.01), (1, 1.0)], segments=40, flat=(1.2, 0.74))
buckle = kit.Mesh("buckle")
buckle.box((0.34, 0.28, 0.06), cf(0, 4.32, -0.76), bevel=0.02, segments=2)
soles = kit.Mesh("soles")
for s in (-1, 1):
    an = J["LeftAnkle" if s < 0 else "RightAnkle"]
    soles.box((0.86, 0.18, 1.66), cf(an.x + s * 0.01, 0.09, an.z - 0.3), bevel=0.05, segments=2)
hat = kit.Mesh("hat")
hat.ball(0.68, cf(0, 8.2, 0.02), segments=32, scale=(1.0, 0.72, 1.12))  # the shell
hat.box((0.14, 0.1, 1.2), cf(0, 8.66, 0.02), bevel=0.045, segments=2)  # the crown ridge
hat.lathe((0, 8.05, -0.12), (0, 8.13, -0.12), [(0, 0.88), (0.5, 0.9), (1, 0.88)], segments=40, flat=(0.92, 1.18))  # brim
tilt = Matrix.Rotation(-0.14, 3, "X")
bmesh.ops.rotate(hat.bm, verts=hat.bm.verts, cent=V((0, 7.8, 0)), matrix=tilt)

for s in (-1, 1):
    an = J["LeftAnkle" if s < 0 else "RightAnkle"]
    tags.tag((an.x, 0.09, an.z - 0.3), 0.3, "LeftFoot" if s < 0 else "RightFoot")
    tags.tag((an.x, 0.09, an.z - 0.9), 0.3, "LeftFoot" if s < 0 else "RightFoot")
    tags.tag((an.x, 0.09, an.z + 0.3), 0.3, "LeftFoot" if s < 0 else "RightFoot")
for p in ((0, 8.2, 0), (0, 8.0, -0.8), (0, 8.0, 0.8), (0.8, 8.0, 0), (-0.8, 8.0, 0)):
    tags.tag(p, 0.4, "Head")
tags.tag((0, 4.32, -0.76), 0.2, "LowerTorso")

# -- high polys ---------------------------------------------------------------------------
jacket_hi = jacket.build(res={"Body": 0.045}, voxel=0.022, smooth=4)
trousers_hi = trousers.build(res={"Body": 0.045}, voxel=0.022, smooth=4)
gloves_hi = gloves.build(res={"Body": 0.025}, voxel=0.016, smooth=3)
boots_hi = boots.build(res={"Body": 0.03}, voxel=0.018, smooth=3)
collar_hi = og.kit_object(collar, "collar_hi", subdivide=1)
# The neck hole: the jacket is open at the top, inside the collar, onto nothing.
hole = og.kit_object(kit.Mesh("hole").ball(1.0, cf(0, 7.75, 0.02), segments=32, scale=(0.66, 0.7, 0.6)), "hole")
cut = jacket_hi.modifiers.new("hole", "BOOLEAN")
cut.operation, cut.solver, cut.object = "DIFFERENCE", "EXACT", hole
og.apply_modifiers(jacket_hi)
bpy.data.objects.remove(hole)
buttons_hi = og.kit_object(buttons, "buttons_hi", subdivide=1)
flaps_hi = og.kit_object(flaps, "flaps_hi", subdivide=1)
belt_hi = og.kit_object(belt, "belt_hi", subdivide=1)
buckle_hi = og.kit_object(buckle, "buckle_hi", subdivide=1)
soles_hi = og.kit_object(soles, "soles_hi", subdivide=2)
hat_hi = og.kit_object(hat, "hat_hi", subdivide=2)

if os.environ.get("SHIFT_STOP") == "sculpt":  # dev: look at the sculpt before the slow bake
    bpy.ops.wm.save_as_mainfile(filepath=os.environ["SHIFT_BLEND"])
    sys.exit(0)

# Low poly: every piece of clothing fused and decimated, plus the hat as built.
cloth = [jacket_hi, trousers_hi, gloves_hi, boots_hi, collar_hi, buttons_hi, flaps_hi, belt_hi, buckle_hi, soles_hi]
fused = og.remesh(og.join(cloth, "fused"), 0.024)
og.decimate(fused, 16000)
hat_lo = og.kit_object(hat, "hat_lo")
low = og.join([fused, hat_lo], "low")
for o in (fused, hat_lo):
    bpy.data.objects.remove(o)

# Folds: broad, soft creases where heavy cloth sags and bunches; a crumple
# over everything; nothing sharp (it's thick wool and canvas).
sag = og.texture("sag", "CLOUDS", noise_scale=0.55, noise_depth=2)
sag_frame = og.stretched_coords("sag_frame", (1.6, 0.7, 1.6))
for o, k in ((jacket_hi, 0.05), (trousers_hi, 0.045)):
    d = og.displace(o, sag, k, coords="OBJECT")
    d.texture_coords_object = sag_frame
crumple = og.texture("crumple", "CLOUDS", noise_scale=0.16, noise_depth=3)
for o, k in ((jacket_hi, 0.014), (trousers_hi, 0.014), (gloves_hi, 0.012), (boots_hi, 0.008)):
    og.displace(o, crumple, k)
for o in (jacket_hi, trousers_hi, gloves_hi, boots_hi):
    og.apply_modifiers(o)
scuff = og.texture("scuff", "CLOUDS", noise_scale=0.05, noise_depth=2)
og.displace(hat_hi, scuff, 0.004)
og.apply_modifiers(hat_hi)


# -- materials ------------------------------------------------------------------------------
def y_mask(nt, tc, ranges, soft=0.012):
    """1 where the object-space height is inside any of ranges, else 0."""
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc, sep.inputs[0])
    total = None
    for y0, y1 in ranges:
        lo = og.math_node(nt, "GREATER_THAN", sep.outputs["Y"], y0)
        hi = og.math_node(nt, "LESS_THAN", sep.outputs["Y"], y1)
        m = og.math_node(nt, "MULTIPLY", lo, hi)
        total = m if total is None else og.math_node(nt, "MAXIMUM", total, m)
    return total


def fabric(name, c0, c1, c2, rough=0.92, yoke=None, bands=(), dust=None):
    mat, nt, bsdf = og.principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    big = og.noise(nt, 0.6, 6, 0.6, tc)
    grime = og.noise(nt, 2.2, 8, 0.7, tc)
    weave = og.noise(nt, 60.0, 2, 0.5, tc)
    col = og.ramp(nt, [(0.35, c0), (0.55, c1), (0.75, c2)], big.outputs["Fac"]).outputs["Color"]
    col = og.mix(nt, col, (0.02, 0.018, 0.014, 1), og.ramp(nt, [(0.55, (0, 0, 0)), (0.8, (150, 150, 150))], grime.outputs["Fac"]).outputs["Color"])
    col = og.mix(nt, col, (0, 0, 0, 1), og.math_node(nt, "MULTIPLY", weave.outputs["Fac"], 0.25), blend="MULTIPLY")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    worn = og.math_node(nt, "MULTIPLY", og.math_node(nt, "SUBTRACT", geo.outputs["Pointiness"], 0.52), 5.0)
    col = og.mix(nt, col, (0.12, 0.11, 0.095, 1), worn)  # rubbed pale on the creases
    if dust:  # floor dust caked up the lower legs
        d = y_mask(nt, tc, [(-1, dust)])
        dn = og.noise(nt, 5.0, 6, 0.7, tc)
        dm = og.math_node(nt, "MULTIPLY", d, og.ramp(nt, [(0.4, (0, 0, 0)), (0.7, (200, 200, 200))], dn.outputs["Fac"]).outputs["Color"])
        col = og.mix(nt, col, og.srgb((92, 84, 70)), dm)
    tape = y_mask(nt, tc, bands) if bands else None
    if tape is not None:
        tn = og.noise(nt, 9.0, 6, 0.6, tc)
        tcol = og.ramp(nt, [(0.35, (176, 176, 166)), (0.7, (118, 114, 102))], tn.outputs["Fac"]).outputs["Color"]
        col = og.mix(nt, col, tcol, tape)
        metal = og.math_node(nt, "MULTIPLY", tape, 0.75)
        nt.links.new(metal, bsdf.inputs["Metallic"])
    if yoke:
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc, sep.inputs[0])
        y = og.math_node(nt, "GREATER_THAN", sep.outputs["Y"], yoke)
        col = og.mix(nt, col, og.srgb((24, 23, 22)), y)
        rough_v = nt.nodes.new("ShaderNodeMix")
        rough_v.data_type = "FLOAT"
        rough_v.inputs[2].default_value = rough
        rough_v.inputs[3].default_value = 0.7
        nt.links.new(y, rough_v.inputs[0])
        r_out = rough_v.outputs[0]
        seam = y_mask(nt, tc, [(yoke - 0.03, yoke + 0.01)])  # stitched seam under the yoke
        col = og.mix(nt, col, (0.008, 0.007, 0.006, 1), seam)
    else:
        r_out = None
        bsdf.inputs["Roughness"].default_value = rough
    if tape is not None:
        rm = nt.nodes.new("ShaderNodeMix")
        rm.data_type = "FLOAT"
        if r_out is not None:
            nt.links.new(r_out, rm.inputs[2])
        else:
            rm.inputs[2].default_value = rough
        rm.inputs[3].default_value = 0.28
        nt.links.new(tape, rm.inputs[0])
        r_out = rm.outputs[0]
    if r_out is not None:
        nt.links.new(r_out, bsdf.inputs["Roughness"])
    nt.links.new(col, bsdf.inputs["Base Color"])
    return mat


def leather(name, c0, c1, rough=0.6):
    mat, nt, bsdf = og.principled(name)
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    n = og.noise(nt, 3.0, 8, 0.7, tc)
    cracks = og.voronoi(nt, 14.0, "DISTANCE_TO_EDGE", tc)
    col = og.ramp(nt, [(0.35, c0), (0.7, c1)], n.outputs["Fac"]).outputs["Color"]
    line = og.ramp(nt, [(0.0, (255, 255, 255)), (0.03, (0, 0, 0))], cracks.outputs["Distance"]).outputs["Color"]
    col = og.mix(nt, col, (0.01, 0.008, 0.006, 1), line)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    worn = og.math_node(nt, "MULTIPLY", og.math_node(nt, "SUBTRACT", geo.outputs["Pointiness"], 0.52), 6.0)
    col = og.mix(nt, col, (0.16, 0.13, 0.1, 1), worn)  # scuffed through on the edges
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    return mat


def plain(name, colour, rough, metal=0.0):
    mat, nt, bsdf = og.principled(name)
    bsdf.inputs["Base Color"].default_value = og.srgb(colour)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return mat


def hard_hat():
    mat, nt, bsdf = og.principled("hat")
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    dirt = og.noise(nt, 2.5, 8, 0.7, tc)
    scratch = og.noise(nt, 40.0, 1, 0.5, tc)
    col = og.ramp(nt, [(0.4, (196, 182, 132)), (0.65, (170, 150, 98)), (0.85, (110, 92, 60))], dirt.outputs["Fac"]).outputs["Color"]
    lines = og.ramp(nt, [(0.48, (0, 0, 0)), (0.5, (255, 255, 255)), (0.52, (0, 0, 0))], scratch.outputs["Fac"]).outputs["Color"]
    col = og.mix(nt, col, (0.55, 0.52, 0.45, 1), lines)
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.45
    return mat


og.set_material(jacket_hi, fabric("jacket", (40, 37, 31), (56, 50, 41), (70, 62, 50), yoke=6.6, bands=[(5.62, 5.92), (3.12, 3.38)]))
og.set_material(trousers_hi, fabric("trousers", (34, 33, 31), (46, 44, 40), (56, 53, 48), bands=[(1.5, 1.74)], dust=1.6))
og.set_material(collar_hi, fabric("collar", (40, 37, 31), (54, 49, 41), (62, 56, 47)))
og.set_material(flaps_hi, fabric("flaps", (24, 23, 22), (30, 29, 27), (36, 34, 31), rough=0.6))
og.set_material(gloves_hi, leather("gloves", (70, 56, 38), (102, 84, 58)))
og.set_material(boots_hi, leather("boots", (26, 22, 19), (44, 37, 30), rough=0.55))
og.set_material(soles_hi, plain("soles", (20, 19, 18), 0.9))
og.set_material(belt_hi, leather("belt", (28, 24, 21), (40, 34, 28), rough=0.55))
og.set_material(buckle_hi, plain("buckle", (120, 112, 96), 0.4, metal=0.9))
og.set_material(buttons_hi, plain("buttons", (30, 28, 26), 0.35))
og.set_material(hat_hi, hard_hat())

og.unwrap(low, angle=60, margin=0.003)
highs = [jacket_hi, trousers_hi, gloves_hi, boots_hi, collar_hi, buttons_hi, flaps_hi, belt_hi, buckle_hi, soles_hi, hat_hi]
og.bake(low, highs, SET, size=1024, extrusion=0.06, ray=0.16, metal=None)

# -- cut into R15 parts --------------------------------------------------------------------------
everything = og.Sculpt()
for sc in (jacket, trousers, gloves, boots, tags):
    everything.elements += sc.elements
which = everything.nearest_part()
R15_JOINTS = [("LowerTorso", "UpperTorso", JOINTS["Waist"])]
for sname in ("Left", "Right"):
    R15_JOINTS += [
        ("UpperTorso", f"{sname}UpperArm", JOINTS[f"{sname}Shoulder"]),
        (f"{sname}UpperArm", f"{sname}LowerArm", JOINTS[f"{sname}Elbow"]),
        (f"{sname}LowerArm", f"{sname}Hand", JOINTS[f"{sname}Wrist"]),
        ("LowerTorso", f"{sname}UpperLeg", JOINTS[f"{sname}Hip"]),
        (f"{sname}UpperLeg", f"{sname}LowerLeg", JOINTS[f"{sname}Knee"]),
        (f"{sname}LowerLeg", f"{sname}Foot", JOINTS[f"{sname}Ankle"]),
    ]


def hat_or_collar(part, c, n):
    if c.y > 7.75:
        return "Head"
    if c.y > 6.9 and abs(c.x) < 0.95:
        return "UpperTorso"  # the collar
    return None


parts = og.split_parts(low, which, R15_JOINTS, lip=0.35, shrink=0.03, extra=hat_or_collar)

meshes = []
for name in sorted(parts):
    m = kit.Mesh(name, "fabric", (54, 49, 41))
    m.bm.free()
    m.bm = parts[name]
    m.keep_uv = True
    m.look["surface"] = "SHIFT_Bake_foreman"
    meshes.append(m)

void = kit.Mesh("FaceVoid", "neon", (0, 0, 0), attach="Head")
void.ball(0.52, cf(0, 7.8, -0.04), segments=24, scale=(0.95, 0.92, 1.0))  # where the head should be: nothing
meshes.append(void)

keys = kit.Mesh("Keys", "brushed_metal", (150, 140, 112), attach="LowerTorso")
RING = V((1.24, 3.9, -0.12))
keys.box((0.08, 0.42, 0.1), cf(1.21, 4.22, -0.12))  # the clip off the belt
keys.torus(0.26, 0.028, cf(*RING), segments=24, sides=8)
for i, b in enumerate((-0.95, -0.62, -0.3, 0.0, 0.28, 0.6, 0.9)):
    p = RING + V((0.0, -0.26 * math.cos(b), 0.26 * math.sin(b)))
    rx = b * 0.55 + (0.12 if i % 2 else -0.08)
    down = V((0.0, -math.cos(rx), -math.sin(rx)))
    length = 0.36 + 0.08 * ((i * 5) % 3)
    keys.box((0.07, 0.15, 0.2), cf(*(p + down * 0.08), rx=rx), bevel=0.02, segments=2)  # the bow
    keys.box((0.045, length, 0.09), cf(*(p + down * (0.16 + length / 2)), rx=rx), bevel=0.01)  # the blade
    keys.box((0.05, 0.08, 0.06), cf(*(p + down * (0.16 + length * 0.8) + V((0, 0, 0.06))), rx=rx), bevel=0.01)  # a tooth
meshes.append(keys)

out = kit.finish(meshes, "foreman", budget=30000)
data = json.loads(out.read_text())
data["joints"] = {k: [round(c, 4) for c in v] for k, v in JOINTS.items()}
out.write_text(json.dumps(data, indent=1))
