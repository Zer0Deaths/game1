"""Class champions: the body every player wears instead of their Roblox avatar.

Layer 0  champion body (same for every class, sized inside the blocky R15 the gear kit fits)
Layer 1  class kit, always on: Warrior crest + war scarf, Mage hood + robe, Shield great helm +
         plume + tabard, Healer veil + gown + halo. Faceless mask, eyes glow in the class colour.
Layer 2  tower armour (set A or set B) dresses the class kit. Hooded classes keep their hood: the
         helm slot is hidden and their gown keeps only the belt of the waist slot.
Rarity   repaints the class kit too (dull cloth -> class colour -> gold -> glow -> halo).

    venv/bin/python sandbox/ascension_gear/blender/champions.py -- [--fast]
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build as B  # noqa: E402
import palette  # noqa: E402
import bpy  # noqa: E402
from gear import Part, cf, deg, ellipse_ring  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

OUT = B.ROOT / "renders" / "champions"
CLASSES = ("warrior", "mage", "shield", "healer")
HOME = {"warrior": "norse", "mage": "japan", "shield": "greek", "healer": "egypt"}
SET_B = {"norse": "wolfskin", "greek": "myrmidon", "japan": "onmyoji", "egypt": "jackal"}
COLOUR = {"warrior": (214, 70, 40), "mage": (140, 80, 235), "shield": (60, 130, 240), "healer": (40, 200, 160)}
WEAPON = {
    "warrior": [("sword", "long-bar-lobed", "sword")],
    "mage": [("mage_staff", "kitsune", "staff")],
    "shield": [("shield", "aspis-laurel", "shield"), ("sword", "xiphos-flared-disc", "sword")],
    "healer": [("healer_staff", "lotus", "staff")],
}
HOODED = ("mage", "healer")


# -- geometry (studs, Roblox axes: y up, front is -z) ----------------------------------

def P(name, role):
    p = Part(name, "cloth")
    p.krole = role
    return p


def body():
    p = P("body", "void")
    rings = [ellipse_ring(0, y, rx, rz, 20) for y, rx, rz in
             ((2.0, .78, .44), (2.35, .74, .42), (2.9, .82, .47), (3.5, .96, .5), (3.9, .9, .46), (4.05, .4, .3))]
    p.loft(rings)
    p.cyl(0.35, 0.21, cf(0, 4.15, 0))
    p.ball(0.55, cf(0, 4.68, 0), segments=16, scale=(0.95, 1.08, 1.0))
    for s in (-1, 1):
        p.ball(0.33, cf(s * 1.3, 3.78, 0), segments=12)
        p.cyl(0.95, 0.29, cf(s * 1.45, 3.35, 0), r2=0.27, segments=12)
        p.cyl(0.85, 0.26, cf(s * 1.5, 2.45, 0), r2=0.22, segments=12)
        p.ball(0.23, cf(s * 1.5, 1.92, -0.04), segments=10, scale=(1, 1.1, 1.1))
        p.cyl(1.05, 0.38, cf(s * 0.47, 1.5, 0), r2=0.31, segments=12)
        p.cyl(0.85, 0.3, cf(s * 0.47, 0.58, 0), r2=0.24, segments=12)
        p.box((0.5, 0.32, 0.82), cf(s * 0.47, 0.16, -0.12), bevel=0.1, segments=2)
    return p


def mask(kind):
    p = P("mask", "mask")
    w = 0.47
    if kind == "shield":  # visor plate with bars
        p.shell([(-w, 0.42), (w, 0.42), (w, -0.3), (0.2, -0.52), (-0.2, -0.52), (-w, -0.3)], 0.1,
                bend_x=0.55, at=cf(0, 4.62, -0.6))
        for x in (-0.24, -0.12, 0, 0.12, 0.24):
            p.box((0.045, 0.38, 0.06), cf(x, 4.38, -0.69), bevel=0.01)
    else:
        chin = {"warrior": -0.62, "mage": -0.5, "healer": -0.58}[kind]
        p.shell([(-w, 0.4), (0, 0.5), (w, 0.4), (w * 0.9, -0.15), (0, chin), (-w * 0.9, -0.15)], 0.1,
                bend_x=0.5, at=cf(0, 4.62, -0.6))
        if kind == "warrior":  # mouth grille
            for x in (-0.14, -0.05, 0.05, 0.14):
                p.box((0.04, 0.26, 0.05), cf(x, 4.28, -0.68), bevel=0.01)
    e = P("eyes", "eyes")
    for s in (-1, 1):
        e.plate([(0, 0), (0.25, 0.06), (0.27, 0.0), (0.04, -0.07)], 0.05,
                at=cf(s * 0.07, 4.66, -0.7, ry=deg(0), rz=0) @ Matrix.Scale(1, 4) if s > 0 else
                cf(-0.07, 4.66, -0.7) @ Matrix.Diagonal((-1, 1, 1, 1)), bevel=0.01)
    return [p, e]


def halo(kind, mythic):
    """Legendary: class-coloured ring behind the head. Mythic: spikes and a second ring (the card look)."""
    p = P("halo", "accent")
    at = cf(0, 4.85, 0.62, rx=deg(90))
    p.torus(1.05, 0.035, at, segments=40, sides=6)
    if mythic:
        p.torus(1.22, 0.02, at, segments=40, sides=5)
        for i in range(12):
            a = deg(i * 30 + 15)
            if 150 < math.degrees(a) % 360 < 210 + 0:
                pass
            r = 1.05
            p.gem(0.06, 0.34 if i % 2 else 0.22, cf(r * math.cos(a), 4.85 + r * math.sin(a), 0.62,
                                                     rz=a - math.pi / 2))
    return [p]


def kit(kind, helmed):
    """The class silhouette. helmed = the tower armour supplies a helm (Warrior/Shield only)."""
    parts = []
    cloth, trim, accent = P("cloth", "cloth"), P("trim", "trim"), P("accent", "accent")
    if kind == "warrior":
        if not helmed:  # half helm
            trim.revolve([(4.55, 0.63), (4.95, 0.65), (5.2, 0.56), (5.33, 0.34), (5.38, 0)], segments=20,
                         scale=(0.98, 1.05))
        top = 5.4
        for i in range(9):  # flame crest front to back
            t = i / 8
            a = deg(-60 + 120 * t)
            accent.gem(0.13, 0.75 + 0.55 * math.sin(math.pi * t), cf(0, top - 0.25 + 0.25 * math.cos(a), 0.45 * math.sin(a) - 0.05,
                                                                  rx=a * 0.8), sides=4)
        for s in (-1, 1):  # swept horns
            accent.gem(0.1, 1.0, cf(s * 0.66, 5.0, -0.1, rz=-s * deg(42), rx=deg(-15)), sides=4)
            accent.gem(0.07, 0.6, cf(s * 0.6, 4.75, 0.1, rz=-s * deg(70)), sides=4)
            trim.shell([(-0.42, 0.3), (0.42, 0.3), (0.5, -0.1), (0.2, -0.38), (-0.3, -0.32), (-0.5, -0.1)], 0.07,
                       bend_x=0.6, at=cf(s * 1.42, 4.0, 0, rz=-s * deg(62), ry=s * deg(90)))
        cape = []
        for y, w, z in ((3.95, 0.8, 0.5), (3.2, 0.9, 0.66), (2.2, 1.0, 0.86), (1.1, 1.05, 1.05)):
            cape.append([Vector((w * (j / 8 - 0.5) * 2, y - (0.25 * (j % 2) if y < 1.5 else 0), z + 0.1 * math.sin(math.pi * j / 8))) for j in range(9)])
        cloth.loft_open(cape, thickness=0.04)
        cloth.torus(0.5, 0.15, cf(0, 4.05, -0.02), segments=20, sides=8, flat=0.9)  # war scarf
        cloth.sweep([Vector(v) for v in ((0.25, 4.0, 0.42), (0.45, 3.6, 0.62), (0.6, 3.0, 0.82), (0.72, 2.4, 0.95))],
                    0.13, sides=6, radii=[0.15, 0.13, 0.11, 0.07])
        cloth.sweep([Vector(v) for v in ((-0.95, 3.95, -0.5), (-0.3, 3.4, -0.58), (0.35, 2.8, -0.56), (0.85, 2.25, -0.5))],
                    0.11, sides=6)
        for s in (-1, 1):
            trim.cyl(0.5, 0.29, cf(s * 1.5, 2.3, 0), r2=0.27, segments=12)
        trim.torus(0.82, 0.07, cf(0, 2.2, 0, rx=0), segments=24, sides=6, flat=1)
    elif kind == "mage":
        rows = []
        for y, r, half, zoff in ((3.95, 1.0, 62, 0.0), (4.3, 0.8, 52, 0.02), (4.75, 0.72, 46, 0.05),
                                 (5.15, 0.64, 44, 0.1), (5.45, 0.42, 40, 0.2), (5.72, 0.12, 30, 0.38)):
            row = []
            for j in range(17):
                a = deg(-90 + half + (360 - 2 * half) * j / 16)
                row.append(Vector((r * math.cos(a), y, r * 1.08 * math.sin(a) + zoff)))
            rows.append(row)
        cloth.loft_open(rows, thickness=0.06)
        cloth.revolve([(3.7, 1.08), (3.95, 0.95), (4.1, 0.55)], segments=20, cap=False)  # cowl
        rings = [ellipse_ring(0, y, rx, rz, 20) for y, rx, rz in
                 ((2.35, 0.86, 0.52), (1.6, 0.98, 0.66), (0.9, 1.08, 0.78), (0.15, 1.2, 0.9))]
        cloth.loft(rings, cap=(False, False), thickness=0.05)
        for s in (-1, 1):
            cloth.revolve([(1.78, 0.55), (2.1, 0.42), (2.75, 0.3)], at=cf(s * 1.5, 0, 0), segments=14, cap=False)
            trim.torus(0.55, 0.035, cf(s * 1.5, 1.78, 0), segments=16, sides=5)
        trim.torus(0.84, 0.06, cf(0, 2.3, 0), segments=24, sides=6)
        for i in range(9):  # bead rope
            trim.ball(0.055, cf(0.3 - 0.08 * i, 2.2 - 0.09 * i, -0.58 - 0.01 * i), segments=6)
        accent.gem(0.1, 0.32, cf(0, 5.05, -0.74, rx=deg(-10)), sides=4)
        trim.torus(1.0, 0.04, cf(0, 3.96, 0), segments=24, sides=5)
    elif kind == "shield":
        if not helmed:  # closed great helm
            trim.revolve([(4.05, 0.6), (4.45, 0.65), (4.95, 0.65), (5.22, 0.55), (5.36, 0.3), (5.4, 0)],
                         segments=20, scale=(1.0, 1.05))
        top = 5.38
        accent.sweep([Vector(v) for v in ((0, top - 0.1, -0.45), (0, top + 0.35, -0.1), (0, top + 0.4, 0.35),
                                          (0, top + 0.1, 0.8), (0, top - 0.5, 1.05))], 0.16, sides=7,
                     radii=[0.08, 0.2, 0.2, 0.15, 0.06])
        for s in (-1, 1):  # wing fins
            accent.gem(0.07, 0.6, cf(s * 0.66, 4.85, 0.05, rz=-s * deg(55)), sides=4)
        for z in (-1, 1):  # tabard front and back
            cloth.shell([(-0.5, 0.0), (0.5, 0.0), (0.5, -1.9), (0, -2.15), (-0.5, -1.9)], 0.05,
                        bend_x=1.6 * -z if z < 0 else 0, at=cf(0, 3.2, z * 0.54, ry=0 if z < 0 else math.pi))
            trim.shell([(-0.52, 0.02), (-0.44, 0.02), (-0.44, -1.88), (-0.52, -1.9)], 0.06, at=cf(0, 3.2, z * 0.56))
            trim.shell([(0.44, 0.02), (0.52, 0.02), (0.52, -1.9), (0.44, -1.88)], 0.06, at=cf(0, 3.2, z * 0.56))
        accent.gem(0.12, 0.36, cf(0, 2.6, -0.62), sides=4)
        trim.torus(0.83, 0.07, cf(0, 2.2, 0), segments=24, sides=6)
    elif kind == "healer":
        rows = []
        for y, r, half, zoff in ((3.95, 1.02, 70, 0.0), (4.35, 0.8, 58, 0.03), (4.8, 0.71, 52, 0.06),
                                 (5.15, 0.62, 56, 0.08), (5.38, 0.4, 70, 0.1), (5.46, 0.05, 80, 0.12)):
            row = []
            for j in range(17):
                a = deg(-90 + half + (360 - 2 * half) * j / 16)
                row.append(Vector((r * math.cos(a), y, r * 1.05 * math.sin(a) + zoff)))
            rows.append(row)
        cloth.loft_open(rows, thickness=0.05)
        drape = []  # veil falling down the back
        for y, w, z in ((4.2, 0.75, 0.72), (3.5, 0.85, 0.72), (2.8, 0.8, 0.8), (2.2, 0.65, 0.92)):
            drape.append([Vector((w * (j / 6 - 0.5) * 2, y, z + 0.08 * math.sin(math.pi * j / 6))) for j in range(7)])
        cloth.loft_open(drape, thickness=0.04)
        rings = [ellipse_ring(0, y, rx, rz, 24) for y, rx, rz in
                 ((2.4, 0.84, 0.5), (1.8, 1.0, 0.7), (1.0, 1.22, 0.92), (0.05, 1.45, 1.12))]
        cloth.loft(rings, cap=(False, False), thickness=0.05)
        bod = [ellipse_ring(0, y, rx, rz, 20) for y, rx, rz in ((2.35, 0.8, 0.47), (2.95, 0.86, 0.5), (3.5, 0.99, 0.53))]
        cloth.loft(bod, cap=(False, False), thickness=0.03)
        for s in (-1, 1):
            cloth.revolve([(1.85, 0.42), (2.2, 0.34), (2.75, 0.29)], at=cf(s * 1.5, 0, 0), segments=14, cap=False)
        trim.torus(0.86, 0.07, cf(0, 2.38, 0), segments=24, sides=6)
        trim.box((0.18, 2.1, 0.05), cf(0, 1.25, -0.85, rx=deg(-10)), bevel=0.02)  # front panel strip
        trim.torus(0.62, 0.04, cf(0, 5.05, 0, rx=deg(-8)), segments=24, sides=5)  # circlet
        accent.gem(0.09, 0.3, cf(0, 5.1, -0.66, rx=deg(-10)), sides=4)
        trim.torus(0.55, 0.025, cf(0, 4.9, 0.55, rx=deg(90)), segments=32, sides=5)  # small halo from the start
    parts += [cloth, trim, accent]
    return parts


# -- paint ----------------------------------------------------------------------------

def _lin(c):
    return [((x / 255) / 12.92) if x / 255 <= 0.04045 else (((x / 255) + 0.055) / 1.055) ** 2.4 for x in c]


def _mix(a, b, t):
    return tuple(int(x + (y - x) * t) for x, y in zip(a, b))


def paint(kind, rarity, role):
    c = COLOUR[kind]
    ri = palette.RARITIES.index(rarity) if rarity else -1  # -1 = starter (no armour yet)
    if role == "void":
        return (22, 22, 38), 0.7, 0.0, 0
    if role == "mask":
        return {"warrior": ((44, 22, 30), 0.35, 0.8, 0), "mage": ((10, 8, 18), 0.4, 0.2, 0),
                "shield": ((70, 80, 110), 0.3, 1.0, 0), "healer": ((20, 34, 40), 0.3, 0.6, 0)}[kind]
    if role == "eyes":
        return (_mix(c, (255, 255, 255), 0.35), 0.3, 0.0, 3.0 + max(ri, 0) * 0.8)
    if role == "cloth":
        start = _mix(c, (40, 38, 52), 0.3)
        col = [start, _mix(c, (60, 58, 66), 0.4), c, _mix(c, (20, 10, 30), 0.25), _mix(c, (20, 10, 30), 0.2), _mix(c, (255, 255, 255), 0.08)][ri + 1]
        return col, 0.9, 0.0, 0
    if role == "trim":
        return [((92, 98, 112), 0.4, 1.0, 0), ((104, 96, 86), 0.5, 1.0, 0), ((176, 182, 190), 0.3, 1.0, 0),
                ((236, 184, 72), 0.25, 1.0, 0), ((240, 190, 80), 0.22, 1.0, 0), ((255, 214, 120), 0.18, 1.0, 0)][ri + 1]
    if role == "accent":
        glow = [0.5, 0.3, 0.8, 1.6, 2.6, 3.6][ri + 1]
        col = c
        return col, 0.3, 0.2, glow
    raise ValueError(role)


_m = {}


def mat(kind, rarity, role):
    key = (kind, rarity, role)
    if key not in _m:
        col, rough, metal, glow = paint(kind, rarity, role)
        m = bpy.data.materials.new(f"champ_{kind}_{rarity}_{role}")
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*_lin(col), 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        if glow:
            b.inputs["Emission Color"].default_value = (*_lin(col), 1)
            b.inputs["Emission Strength"].default_value = glow
        _m[key] = m
    return _m[key]


# -- assembly -------------------------------------------------------------------------

def place_parts(parts, kind, rarity, at, coll, lift=None):
    objs = []
    for p in parts:
        bm = p.bm.copy()
        if lift and p.krole == "accent":
            import bmesh
            bmesh.ops.translate(bm, vec=(0, lift, 0), verts=bm.verts)
        me = bpy.data.meshes.new(f"{kind}_{p.name}")
        import bmesh
        bmesh.ops.transform(bm, matrix=Matrix.Scale(B.STUD, 4) @ B.AXES, verts=bm.verts)
        bm.to_mesh(me)
        bm.free()
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(38))
        ob = bpy.data.objects.new(me.name, me)
        ob.matrix_world = at
        me.materials.append(mat(kind, rarity, p.krole))
        coll.objects.link(ob)
        objs.append(ob)
    return objs


def armour_parts(tower, kits, info, vid, kind):
    """The tower armour's parts for this class, plus the helm's top (studs) so crests sit on it."""
    k = tower.kits["armour"]
    slots = k["sets"][vid]["slots"] if vid in k["sets"] else {s: next(iter(o.values())) for s, o in k["slots"].items()}
    out, helm_top = [], None
    for slot, plist in slots.items():
        if kind in HOODED and slot == "helm":
            continue
        if kind in HOODED and slot == "waist":
            plist = [p for p in plist if any(w in p for w in ("belt", "buckle", "sash", "ankh"))]
        if slot == "helm":
            helm_top = max(info[p]["centre"][1] + info[p]["size"][1] / 2 for p in plist)
        out += plist
    return out, helm_top


def champion(everything, kind, x, coll, rarity=None, tower=None, vid=None, turn=16):
    """rarity None = starter: no armour, Common starter weapon."""
    base = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    objs = []
    helmed = False
    if rarity:
        tw, info, meshes, kits = everything[tower]
        plist, top = armour_parts(tw, kits, info, vid, kind)
        helmed = top is not None
        objs += B.place_item(meshes, tower, plist, rarity, base, kits["armour"], coll, flair=False)
    lift = (top - 5.38 + 0.02) if helmed else None
    parts = [body()] + mask(kind) + kit(kind, helmed)
    if rarity in ("legendary", "mythic"):
        parts += halo(kind, rarity == "mythic")
    objs += place_parts(parts, kind, rarity, base, coll, lift=lift)
    wt = tower if rarity else HOME[kind]
    wr = rarity or "common"
    _, _, meshes, kits = everything[wt]
    for k, v, where in WEAPON[kind]:
        vv = v if v in kits[k]["variants"] else next(iter(kits[k]["variants"]))
        if wt != HOME[kind]:
            vv = next(iter(kits[k]["variants"]))
        objs += B.place_item(meshes, wt, kits[k]["variants"][vv], wr, base @ B.rb(B.hold(where)), kits[k], coll)
    return objs


def caption(objs, text, sub, colour, coll):
    lo, hi = B.world_bounds(objs)
    cx = (lo.x + hi.x) / 2
    out = [B.label(text, (cx, -0.6, lo.z - 0.12), 0.11, colour, coll)]
    if sub:
        out.append(B.label(sub, (cx, -0.6, lo.z - 0.27), 0.08, (200, 195, 185), coll))
    return out


def sheet(everything, figs, path, gap=5.4, samples=72):
    B.clear_scene()
    coll = B.new_coll(path.stem)
    objs = []
    n = len(figs)
    for i, (kind, rarity, tower, vid, cap, sub, ccol) in enumerate(figs):
        g = champion(everything, kind, (i - (n - 1) / 2) * gap * B.STUD, coll, rarity, tower, vid)
        objs += g + caption(g, cap, sub, ccol, coll)
    B.stage(objs, path, samples=samples, pad=0.1)


def main():
    B.reset()
    everything = {}
    for key in palette.TOWERS:
        tw, info, kits, raw = B.build_tower(key)
        everything[key] = (tw, info, {n: {"mesh": raw[n], "role": info[n]["role"]} for n in raw}, kits)
    OUT.mkdir(parents=True, exist_ok=True)
    RC = palette.RARITY_COLOUR
    only = [a for a in sys.argv[sys.argv.index("--") + 1:] if not a.startswith("--")] if "--" in sys.argv else []

    def want(name):
        return not only or name in only

    if want("starter"):
        sheet(everything, [(k, None, None, None, k.upper(), "STARTER  ·  NO ARMOUR YET", COLOUR[k]) for k in CLASSES],
              OUT / "1_starters.jpg", samples=96)
    for n, k in enumerate(CLASSES, start=2):
        if not want(k):
            continue
        t = HOME[k]
        b = SET_B[t]
        figs = [(k, None, None, None, "STARTER", "CLASS KIT ONLY", (200, 195, 185)),
                (k, "rare", t, "base", "RARE", "SET A", RC["rare"]),
                (k, "epic", t, b, "EPIC", "SET B", RC["epic"]),
                (k, "legendary", t, "base", "LEGENDARY", "SET A", RC["legendary"]),
                (k, "mythic", t, b, "MYTHIC", "SET B", RC["mythic"])]
        sheet(everything, figs, OUT / f"{n}_{k}_ladder.jpg", gap=4.9)
    if want("culture"):
        figs = [(k, "epic", t, SET_B[t], f"{k.upper()} IN {SET_B[t].upper()}", f"{t.upper()} SET B  ·  EPIC", COLOUR[k])
                for k, t in zip(CLASSES, ("egypt", "greek", "norse", "japan"))]
        sheet(everything, figs, OUT / "6_class_beats_culture.jpg")


main()
