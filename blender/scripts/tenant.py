"""The Tenant (v3): SHIFT's hunter, sculpted and baked.

Original design (no other game's entity). Same skeleton, silhouette and
rules as before (the game's rig and animations are untouched), rebuilt so
it reads as flesh rather than a mannequin:
  * starved, not thin: a ribcage you can count through skin pulled tight,
    the belly sucked in under it, hip bones and a knotted spine standing
    out of the hunched back, shoulder blades like folded wings,
  * the head hangs low and forward, crown first, face to the floor,
  * the bone-white face is a hard plate grown into the skull: cracked and
    stained like old porcelain, two deep wet sockets too far apart and
    not level, and a small round mouth hanging open off-centre with a
    ring of small uneven teeth just inside,
  * arms too long with the elbows bent the wrong way, knuckled fingers
    hanging past the knees with dark nails, up on the balls of its feet,
  * skin near-black, bruised and damp: a torch catches wet highlights on
    the ribs and knuckles before it shows you the shape.

Pipeline: blender/lib/organic.py (metaball sculpt -> voxel high poly with
displaced skin detail -> decimated low poly cut into R15 parts -> one baked
1024 atlas, set "bake_tenant"). Frame, joints and part names as before:
feet on y = 0, facing -Z, its left at -X, Config.TENANT.height = 9.5.
"""
import json
import math
import os
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import bpy  # noqa: E402  (bpy first: bmesh needs it when run as a module)
import bmesh  # noqa: E402
from mathutils import Matrix, Quaternion, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

import kit  # noqa: E402
import organic as og  # noqa: E402

V = og.V
SET = "bake_tenant"

# Rest pose joints (studs). Shared with EntityRig through the manifest.
JOINTS = {
    "Root": (0.0, 4.7, 0.05),
    "Waist": (0.0, 5.2, 0.06),
    "Neck": (0.0, 7.64, -0.7),
}
for side, s in (("Left", -1), ("Right", 1)):
    JOINTS[f"{side}Shoulder"] = (s * 0.8, 7.5 if s < 0 else 7.64, -0.5)
    JOINTS[f"{side}Elbow"] = (s * 1.0, 5.18, -0.96)
    JOINTS[f"{side}Wrist"] = (s * 1.02, 2.42, -0.28)
    JOINTS[f"{side}Hip"] = (s * 0.36, 4.6, 0.06)
    JOINTS[f"{side}Knee"] = (s * 0.42, 2.42, -0.2)
    JOINTS[f"{side}Ankle"] = (s * 0.4, 0.62, 0.14)

J = {k: V(v) for k, v in JOINTS.items()}
NECK0, NECK1 = V((0, 7.82, -0.52)), V((0.06, 7.05, -1.3))
hfwd_guess = V((0, -0.8, 0.5)).normalized()  # roughly out of the face (it looks down)

body = og.Sculpt()
face = og.Sculpt()  # the bone plate, a separate high poly (its own colour)
nails = og.Sculpt()

# -- pelvis and belly -----------------------------------------------------------
body.ball((0, 4.78, 0.1), 0.3, "LowerTorso", scale=(1.25, 0.85, 0.8))
for s in (-1, 1):
    body.ball(J["LeftHip" if s < 0 else "RightHip"], 0.17, "LowerTorso")
body.tube((0, 4.85, 0.1), (0, 5.5, 0.12), 0.3, 0.22, "LowerTorso")  # sucked-in belly
body.tube((0, 5.5, 0.12), (0, 6.1, 0.08), 0.22, 0.27, "UpperTorso")

# -- ribcage: a flattened barrel hunched forward, ribs proud of it ------------
RIB0, RIB1 = V((0, 6.05, 0.06)), V((0, 7.78, -0.5))
CAGE = [(0.0, 0.3), (0.25, 0.4), (0.55, 0.45), (0.8, 0.42), (1.0, 0.28)]
FLAT = (1.18, 1.0, 0.66)
axis = (RIB1 - RIB0).normalized()
side = V((1, 0, 0))
fwd = side.cross(axis).normalized()  # toward -Z (the front) roughly
if fwd.z > 0:
    fwd = -fwd
body.tube(RIB0, RIB1, 0, part="UpperTorso", profile=[(t, r * 0.93) for t, r in CAGE], flat=(FLAT[0], FLAT[2]))
for i in range(9):  # ribs: arcs from the spine round to the breastbone, sloping down to the front
    t = 0.14 + i * 0.083 + 0.012 * math.sin(i * 1.9)
    c = RIB0.lerp(RIB1, t)
    r = og._interp(CAGE, t) * 0.95
    for s in (-1, 1):
        pts, rad = [], []
        for k in range(11):
            a = math.pi * (k / 10)  # 0 = back, pi = front
            drop = -0.16 * (k / 10) ** 1.3
            p = c + side * (s * math.sin(a) * r * FLAT[0] * 0.98) + (-fwd) * (math.cos(a) * r * FLAT[2] * 1.0) + axis * drop
            pts.append(p)
            rad.append((0.03 + 0.007 * math.sin(i * 2.3 + s) - 0.0012 * i) * (1.0 if 2 <= k <= 7 else 0.75))
        body.path(pts[1:-1], rad[1:-1], "UpperTorso")
body.tube(RIB0.lerp(RIB1, 0.2) + fwd * 0.3, RIB0.lerp(RIB1, 0.95) + fwd * 0.18, 0.05, 0.06, "UpperTorso")  # breastbone
for i in range(15):  # spine: knotted, from the pelvis up the hunched back
    t = i / 14
    if t < 0.35:
        p = V((0, 4.95 + t / 0.35 * 1.2, 0.36 - 0.06 * t))
    else:
        u = (t - 0.35) / 0.65
        p = RIB0.lerp(RIB1, 0.1 + u * 0.9) - fwd * (og._interp(CAGE, 0.1 + u * 0.9) * FLAT[2] * 0.98)
    body.ball(p, 0.07 + 0.012 * math.sin(i * 1.7), "UpperTorso" if p.y > 5.3 else "LowerTorso", scale=(1.3, 0.7, 0.8))
for s in (-1, 1):
    sh = J["LeftShoulder" if s < 0 else "RightShoulder"]
    # shoulder blades, folded up the back
    sb = RIB0.lerp(RIB1, 0.72) + side * (s * 0.34) - fwd * 0.3
    body.ball(sb, 0.2, "UpperTorso", scale=(1.0, 1.4, 0.35),
              rot=Quaternion((0, 0, 1), s * 0.35) @ Quaternion((1, 0, 0), -0.6))
    body.tube(RIB1 + fwd * 0.1, sh, 0.06, 0.07, "UpperTorso")  # collarbone
    body.ball(sh, 0.17, "UpperTorso")
    body.tube(sh + V((-s * 0.05, 0.08, 0.05)), NECK0.lerp(NECK1, 0.25), 0.1, 0.09, "UpperTorso")  # trapezius, a cord to the neck
    body.ball(sh + V((s * 0.05, 0.08, 0.05)), 0.11, "UpperTorso")  # the shoulder knob

# -- neck and head ---------------------------------------------------------------
CHIN, CROWN = V((0.04, 6.5, -0.98)), V((0.1, 7.12, -1.82))
body.tube(NECK0, NECK1, 0.27, 0.22, "Head")
body.tube(NECK1, CHIN.lerp(CROWN, 0.75) - hfwd_guess * 0.1, 0.17, 0.2, "Head")  # the neck runs into the back of the skull
for s in (-1, 1):  # neck cords
    body.tube(NECK0 + V((s * 0.09, -0.05, -0.05)), NECK1 + V((s * 0.07, -0.08, 0.03)), 0.055, 0.045, "Head")
HAXIS = (CROWN - CHIN).normalized()
hside = HAXIS.cross(V((0, 0, 1))).normalized()
hfwd = hside.cross(HAXIS).normalized()  # out of the face side (toward the floor)
if hfwd.y > 0:
    hfwd = -hfwd
HEAD_PROFILE = [(0, 0.09), (0.12, 0.2), (0.3, 0.27), (0.55, 0.31), (0.78, 0.3), (0.92, 0.23), (1, 0.12)]
body.tube(CHIN, CROWN, 0, part="Head", profile=HEAD_PROFILE, flat=(0.92, 1.0))


def on_face(t, a, out=0.0):
    """A point on the face side of the head: t chin->crown, a radians round."""
    r = og._interp(HEAD_PROFILE, t)
    return CHIN.lerp(CROWN, t) + hside * (math.sin(a) * r * 0.92 + 0) + hfwd * (math.cos(a) * r + out)


# The face plate: a shallow bone shell set into the face side.
FT = 0.53  # the face plate: centred this far up the head, chin to crown
HOLES = [((0.62, -0.42), 0.085, 0.16), ((0.555, 0.44), 0.07, 0.14), ((0.35, 0.1), 0.06, 0.13)]  # sockets, mouth: (t, angle), radius, depth
# -- arms: too long, elbows bent the wrong way, hands past the knees -----------
for sname, s in (("Left", -1), ("Right", 1)):
    sh, el, wr = J[f"{sname}Shoulder"], J[f"{sname}Elbow"], J[f"{sname}Wrist"]
    body.tube(sh, el, 0.2, 0.14, f"{sname}UpperArm", profile=[(0, 0.2), (0.2, 0.17), (0.55, 0.13), (0.85, 0.11), (1, 0.13)])
    body.ball(sh.lerp(el, 0.38) + V((0, 0, 0.06)), 0.11, f"{sname}UpperArm", scale=(1, 2.6, 1), rot=(el - sh).to_track_quat("Y", "Z"))  # wasted muscle
    body.ball(el, 0.15, f"{sname}UpperArm")
    body.ball(el + V((0, 0.05, -0.12)), 0.1, f"{sname}UpperArm")  # the joint bulging out the front
    body.tube(el, wr, 0.13, 0.08, f"{sname}LowerArm", profile=[(0, 0.13), (0.25, 0.14), (0.7, 0.095), (1, 0.08)])
    body.ball(el.lerp(wr, 0.3) + V((-s * 0.04, 0, 0.03)), 0.075, f"{sname}LowerArm", scale=(1, 3.0, 1), rot=(wr - el).to_track_quat("Y", "Z"))  # sinew
    body.tube(el + V((s * 0.05, -0.1, 0.02)), wr + V((s * 0.04, 0.05, 0.0)), 0.05, 0.04, f"{sname}LowerArm")  # second bone
    body.ball(wr, 0.095, f"{sname}LowerArm")
    knuckle = wr + V((s * 0.01, -0.55, -0.02))
    body.tube(wr, knuckle, 0.07, 0.075, f"{sname}Hand", profile=[(0, 0.07), (0.5, 0.1), (1, 0.085)])
    body.ball(wr.lerp(knuckle, 0.55), 0.08, f"{sname}Hand", scale=(0.45, 1.3, 1.25))  # the flat of the hand
    for i, (dz, length) in enumerate(((-0.12, 1.0), (-0.04, 1.2), (0.04, 1.25), (0.12, 1.08))):
        base = knuckle + V((0, 0.02, dz))
        mid = base + V((-s * 0.05, -length * 0.5, dz * 0.25 + 0.04))
        tip = mid + V((-s * 0.1, -length * 0.45, 0.1))
        k1 = base.lerp(mid, 0.5) + V((0, 0, -0.01))
        body.ball(base, 0.05, f"{sname}Hand")  # knuckle
        body.path([base, k1, mid, tip], [0.042, 0.036, 0.036, 0.022], f"{sname}Hand", family="Hands")
        body.ball(k1, 0.04, f"{sname}Hand", family="Hands")
        body.ball(mid, 0.039, f"{sname}Hand", family="Hands")
        d = (tip - mid).normalized()
        nails.ball(tip - d * 0.03 + V((0, 0, -0.012)), 0.026, None, scale=(1, 2.2, 0.5),
                   rot=d.to_track_quat("Y", "Z"))
    th0 = wr + V((-s * 0.06, -0.3, -0.1))
    th1 = th0 + V((-s * 0.1, -0.3, -0.06))
    th2 = th1 + V((-s * 0.04, -0.3, -0.05))
    body.path([th0, th1, th2], [0.045, 0.038, 0.022], f"{sname}Hand", family="Hands")

# -- legs: long and thin, up on the balls of long, narrow feet -----------------
for sname, s in (("Left", -1), ("Right", 1)):
    hp, kn, an = J[f"{sname}Hip"], J[f"{sname}Knee"], J[f"{sname}Ankle"]
    body.tube(hp, kn, 0.26, 0.16, f"{sname}UpperLeg", profile=[(0, 0.26), (0.3, 0.23), (0.75, 0.16), (1, 0.16)])
    body.ball(hp.lerp(kn, 0.4) + V((0, 0, -0.07)), 0.13, f"{sname}UpperLeg", scale=(1, 3.0, 1), rot=(kn - hp).to_track_quat("Y", "Z"))  # thigh muscle
    body.ball(kn, 0.17, f"{sname}UpperLeg")
    body.ball(kn + V((0, 0.03, -0.13)), 0.1, f"{sname}UpperLeg")  # kneecap
    body.tube(kn, an, 0.15, 0.085, f"{sname}LowerLeg", profile=[(0, 0.15), (0.25, 0.165), (0.7, 0.1), (1, 0.085)])
    body.ball(kn.lerp(an, 0.3) + V((0, 0, 0.07)), 0.1, f"{sname}LowerLeg", scale=(1, 2.8, 1), rot=(an - kn).to_track_quat("Y", "Z"))  # calf
    body.tube(kn + V((0, -0.15, -0.08)), an + V((0, 0.15, -0.05)), 0.055, 0.04, f"{sname}LowerLeg")  # shin edge
    ball_ = an + V((s * 0.01, -0.5, -0.48))
    body.ball(an, 0.1, f"{sname}LowerLeg")
    body.ball(an + V((0, 0.0, 0.06)), 0.075, f"{sname}Foot")  # heel, held high
    body.tube(an, ball_, 0.075, 0.08, f"{sname}Foot", profile=[(0, 0.075), (0.5, 0.085), (1, 0.075)])
    for dx, length in ((-0.07, 0.42), (0.0, 0.5), (0.07, 0.4)):
        t0 = ball_ + V((dx * 1.2, -0.02, 0.02))
        t1 = t0 + V((dx * 0.8, -0.04, -length))
        tm = t0.lerp(t1, 0.55) + V((0, 0.025, 0))
        body.path([t0, tm, t1], [0.045, 0.036, 0.024], f"{sname}Foot", family="Hands")
        d = (t1 - tm).normalized()
        nails.ball(t1 - d * 0.02 + V((0, 0.012, 0)), 0.024, None, scale=(1, 2.0, 0.5),
                   rot=d.to_track_quat("Y", "Z"))

# -- build -----------------------------------------------------------------------
kit.roblox_export.reset_scene()
RES = {"Body": 0.03, "Hands": 0.014}
skin_hi = body.build(res=RES, voxel=0.018, smooth=4)
skin_hi.name = "skin_hi"
H_LEN = (CROWN - CHIN).length


def make_plate(skin):
    """The bone face: the skin of the face side, lifted off and thickened
    into a hard plate with an uneven edge."""
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        rel = c - CHIN
        t = rel.dot(HAXIS) / H_LEN
        radial = rel - HAXIS * rel.dot(HAXIS)
        keep = False
        if 0.0 < t < 1.0 and 0.05 < radial.length < 0.5:
            ang = math.atan2(radial.dot(hside) / 0.92, radial.dot(hfwd))
            u, w = (t - FT) / 0.27, ang / 0.92
            keep = u * u + w * w < 1.0 + 0.1 * math.sin(ang * 9 + t * 17) + 0.05 * math.sin(ang * 23)
        if not keep:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    me = bpy.data.meshes.new("plate")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("plate_hi", me)
    bpy.context.collection.objects.link(obj)
    sm = obj.modifiers.new("smooth", "LAPLACIANSMOOTH")
    sm.iterations = 8
    sm.lambda_factor = 0.8
    so = obj.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.035
    so.offset = 1.0
    so.use_rim = True
    og.apply_modifiers(obj)
    return obj


def cutter(at, size, along):
    """An ellipsoid to carve with (size: across, up the face, depth)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=1.0)
    rot = Matrix((hside, HAXIS, along)).transposed()
    m = Matrix.Translation(at) @ rot.to_4x4() @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # the face frame is left-handed
    me = bpy.data.meshes.new("cut")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("cut", me)
    bpy.context.collection.objects.link(obj)
    return obj


def carve(obj, cutters):
    for c in cutters:
        b = obj.modifiers.new("cut", "BOOLEAN")
        b.operation = "DIFFERENCE"
        b.solver = "EXACT"
        b.object = c
        og.apply_modifiers(obj)


skin_tree = BVHTree.FromObject(skin_hi, bpy.context.evaluated_depsgraph_get())


def on_skin(t, a):
    """Where the real (sculpted) skin is, t up the head and a round it."""
    d = hside * math.sin(a) + hfwd * math.cos(a)
    start = CHIN.lerp(CROWN, t) + d * 2.0
    hit = skin_tree.ray_cast(start, -d)
    return hit[0] if hit[0] is not None else on_face(t, a)


plate_hi = make_plate(skin_hi)
plate_cuts, skull_cuts = [], []
for (ht, ha), r, depth in HOLES:
    p = on_skin(ht, ha) + hfwd * 0.03
    plate_cuts.append(cutter(p, (r * 1.1, r * 1.25, 0.12), hfwd))
    skull_cuts.append(cutter(p - hfwd * 0.02, (r, r * 1.12, depth), hfwd))
carve(plate_hi, plate_cuts)
carve(skin_hi, skull_cuts)
for c in plate_cuts + skull_cuts:
    bpy.data.objects.remove(c)
# teeth: a ring of small uneven pegs just inside the mouth
mt, ma = HOLES[2][0]
mouth = on_skin(mt, ma) - hfwd * 0.035
for k in range(13):
    a = 2 * math.pi * k / 13
    p = mouth + hside * (math.cos(a) * 0.05) + HAXIS * (math.sin(a) * 0.058) - hfwd * (0.012 * (k % 3))
    inward = (mouth - p).normalized() * 0.6 + hfwd * 0.8
    face.ball(p, 0.014 + 0.005 * ((k * 7) % 3) / 2, "Face", scale=(1, 2.2, 1), rot=inward.to_track_quat("Y", "Z"))

teeth_hi = face.build(res={"Body": 0.006}, voxel=0.006, smooth=2)
teeth_hi.name = "teeth_hi"

nail_hi = nails.build(res={"Body": 0.01}, voxel=0.008, smooth=2)
nail_hi.name = "nail_hi"

if os.environ.get("SHIFT_STOP") == "sculpt":  # dev: look at the sculpt before the slow bake
    bpy.ops.wm.save_as_mainfile(filepath=os.environ["SHIFT_BLEND"])
    sys.exit(0)

# Low poly: the fused smooth surface of everything, decimated.
fused = og.copy(skin_hi, "fused")
bm = bmesh.new()
for o in (skin_hi, plate_hi, nail_hi, teeth_hi):
    bm.from_mesh(o.data)
me = bpy.data.meshes.new("fused")
bm.to_mesh(me)
bm.free()
fused.data = me
rm = fused.modifiers.new("rm", "REMESH")
rm.mode = "VOXEL"
rm.voxel_size = 0.016
og.apply_modifiers(fused)
low = og.decimate(fused, 26000)
low.name = "low"
print(f"[tenant] high {len(skin_hi.data.polygons)} + {len(plate_hi.data.polygons)}, low {len(low.data.polygons)}")

# Skin detail on the high poly (displaced in; the low keeps the smooth form).
pores = og.texture("pores", "STUCCI", noise_scale=0.018, turbulence=4.0)
og.displace(skin_hi, pores, 0.0025)
veins = og.texture("veins", "VORONOI", noise_scale=0.55, distance_metric="DISTANCE", weight_1=-1.0, weight_2=1.0,
                   noise_intensity=1.0)
og.displace(skin_hi, veins, -0.018, mid=0.0)
wrinkle = og.texture("wrinkle", "MARBLE", noise_scale=0.08, turbulence=4.0, marble_type="SHARPER", noise_basis_2="SIN")
og.displace(skin_hi, wrinkle, 0.006)
og.apply_modifiers(skin_hi)
grain = og.texture("grain", "CLOUDS", noise_scale=0.05, noise_depth=4)
og.displace(plate_hi, grain, 0.004)
og.apply_modifiers(plate_hi)

# -- materials for the bake ------------------------------------------------------
def skin_material():
    mat, nt, bsdf = og.principled("tenant_skin")
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    mottle = og.noise(nt, 1.6, 8, 0.65, tc)
    bruise = og.noise(nt, 0.7, 4, 0.5, tc)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    pointy = og.math_node(nt, "MULTIPLY", og.math_node(nt, "SUBTRACT", geo.outputs["Pointiness"], 0.5), 6.0)
    base = og.ramp(nt, [(0.3, (30, 27, 26)), (0.5, (44, 39, 37)), (0.72, (58, 50, 47))], mottle.outputs["Fac"]).outputs["Color"]
    br = og.ramp(nt, [(0.45, (0, 0, 0)), (0.7, (255, 255, 255))], bruise.outputs["Fac"]).outputs["Color"]
    col = og.mix(nt, base, (0.03, 0.016, 0.024, 1), br)  # purplish bruising
    col = og.mix(nt, col, (0.16, 0.14, 0.125, 1), pointy)  # skin stretched pale over bone
    nt.links.new(col, bsdf.inputs["Base Color"])
    wet = og.noise(nt, 2.4, 3, 0.5, tc)
    rough = og.ramp(nt, [(0.45, (190, 190, 190)), (0.62, (236, 236, 236))], wet.outputs["Fac"]).outputs["Color"]  # stops are sRGB: about 0.5 to 0.85
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(rough, sep.inputs[0])
    nt.links.new(sep.outputs[0], bsdf.inputs["Roughness"])
    return mat


def plate_material():
    mat, nt, bsdf = og.principled("tenant_plate")
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    stain = og.noise(nt, 6.0, 8, 0.6, tc)
    cracks = og.voronoi(nt, 3.5, "DISTANCE_TO_EDGE", tc)
    col = og.ramp(nt, [(0.35, (232, 226, 210)), (0.6, (205, 194, 168)), (0.8, (160, 140, 110))], stain.outputs["Fac"]).outputs["Color"]
    line = og.ramp(nt, [(0.0, (255, 255, 255)), (0.012, (0, 0, 0))], cracks.outputs["Distance"]).outputs["Color"]
    col = og.mix(nt, col, (0.09, 0.07, 0.05, 1), line)  # grime in the cracks
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.42
    return mat


def nail_material():
    mat, nt, bsdf = og.principled("tenant_nail")
    bsdf.inputs["Base Color"].default_value = og.srgb((40, 36, 30))
    bsdf.inputs["Roughness"].default_value = 0.3
    return mat


og.set_material(skin_hi, skin_material())
og.set_material(plate_hi, plate_material())
og.set_material(teeth_hi, plate_material())
og.set_material(nail_hi, nail_material())

og.unwrap(low, angle=60, margin=0.003)
og.bake(low, [skin_hi, plate_hi, nail_hi, teeth_hi], SET, size=1024, extrusion=0.05, ray=0.14)

# -- cut into R15 parts ---------------------------------------------------------------
which = body.nearest_part()
plate_tree = BVHTree.FromObject(plate_hi, bpy.context.evaluated_depsgraph_get())


def to_face(part, c, n):
    if part != "Head":
        return None
    hit = plate_tree.find_nearest(c)
    if hit[0] is not None and hit[3] < 0.03:
        return "Face"
    return None


R15_JOINTS = [
    ("LowerTorso", "UpperTorso", JOINTS["Waist"]), ("UpperTorso", "Head", JOINTS["Neck"]),
    ("Head", "Face", tuple(on_face(FT, 0, 0))),
]
for sname in ("Left", "Right"):
    R15_JOINTS += [
        ("UpperTorso", f"{sname}UpperArm", JOINTS[f"{sname}Shoulder"]),
        (f"{sname}UpperArm", f"{sname}LowerArm", JOINTS[f"{sname}Elbow"]),
        (f"{sname}LowerArm", f"{sname}Hand", JOINTS[f"{sname}Wrist"]),
        ("LowerTorso", f"{sname}UpperLeg", JOINTS[f"{sname}Hip"]),
        (f"{sname}UpperLeg", f"{sname}LowerLeg", JOINTS[f"{sname}Knee"]),
        (f"{sname}LowerLeg", f"{sname}Foot", JOINTS[f"{sname}Ankle"]),
    ]
parts = og.split_parts(low, which, [j for j in R15_JOINTS if j[1] != "Face"], lip=0.3, shrink=0.02, extra=to_face)
meshes = []
for name in sorted(parts):
    m = kit.Mesh(name, "skin", (24, 21, 21), attach="Head" if name == "Face" else None)
    m.bm.free()
    m.bm = parts[name]
    m.keep_uv = True
    m.look["surface"] = "SHIFT_Bake_tenant"
    meshes.append(m)

_glow = on_face(FT, 0.0, 0.9)
JOINTS["FaceLight"] = tuple(round(c, 4) for c in _glow)

out = kit.finish(meshes, "tenant", budget=40000)
data = json.loads(out.read_text())
data["joints"] = {k: [round(c, 4) for c in v] for k, v in JOINTS.items()}
out.write_text(json.dumps(data, indent=1))
