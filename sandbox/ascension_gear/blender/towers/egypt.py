"""Tower 1, Egypt: khopesh and sun blade, lapis shields, ankh and sun-disc
staffs, nemes and broad-collar armour."""

import math

from common import Tower
from gear import (square_ring, orient, arc_pts, cf, circle, deg, ellipse_ring, inlay, lerp, mirror_x, outline_offset,
                  smooth_profile, bend, spine_frame)

T = Tower("egypt", "Egypt")

GRIP = 0.9          # grip length, centred on the hand
GY = GRIP / 2       # guard sits from GY to BY
BY = 0.6            # blade starts here

# -- swords -----------------------------------------------------------------

# Khopesh: a straight blunt neck, then a sickle bending over to the right.
NECK = 1.0
R = 0.56
ARC = math.radians(195)
TOTAL = NECK + R * ARC


def khopesh_spine(t):
    s = t * TOTAL
    if s <= NECK:
        return (0.0, BY + s)
    a = math.pi - (s - NECK) / R
    return (R + R * math.cos(a), BY + NECK + R * math.sin(a))


SPLIT = NECK / TOTAL


def khopesh_width(t):
    return smooth_profile([(0, 0.07), (SPLIT, 0.08), (SPLIT + 0.2, 0.3), (0.82, 0.26), (1.0, 0.0)], t)


def khopesh_thick(t):
    return smooth_profile([(0, 0.07), (SPLIT, 0.06), (1, 0.02)], t)


def khopesh_back(t):
    return smooth_profile([(0, 0.07), (SPLIT, 0.06), (1, 0.01)], t)


b = T.part("blade_khopesh", "blade")
b.blade(khopesh_spine, khopesh_width, khopesh_thick, single=True, back=khopesh_back, samples=40)
inlay(T.part("blade_khopesh_inlay", "glow"), khopesh_spine, khopesh_width, khopesh_thick,
      SPLIT + 0.05, 0.9, frac=0.35, w=0.035, samples=24)


def sun_spine(t):
    return (0.0, BY + 2.9 * t)


def sun_width(t):
    return smooth_profile([(0, 0.17), (0.5, 0.25), (0.8, 0.2), (0.94, 0.09), (1, 0.0)], t)


def sun_thick(t):
    return smooth_profile([(0, 0.065), (1, 0.02)], t)


T.part("blade_sun", "blade").blade(sun_spine, sun_width, sun_thick, samples=24)
inlay(T.part("blade_sun_inlay", "glow"), sun_spine, sun_width, sun_thick, 0.04, 0.8, w=0.04)

# Guards
crescent = arc_pts(0, 1.07, 0.62, 205, 335, 14) + arc_pts(0, 1.22, 0.6, 335, 205, 14)
g = T.part("guard_crescent", "trim")
g.plate(crescent, 0.22, bevel=0.035)
T.part("guard_crescent_gem", "gem").gem(0.09, 0.22, cf(0, 0.53, -0.13, rx=deg(90)))

wing_half = [(0, 0.72), (0.22, 0.74), (0.5, 0.86), (0.78, 1.04), (0.86, 1.0), (0.76, 0.88), (0.8, 0.84),
             (0.68, 0.74), (0.7, 0.68), (0.56, 0.6), (0.56, 0.54), (0.36, 0.5), (0.18, 0.44), (0, 0.42)]
T.part("guard_wings", "trim").plate(mirror_x(wing_half), 0.14, bevel=0.03)
T.part("guard_wings_gem", "gem").ball(0.1, cf(0, 0.56, -0.08), segments=10, scale=(1, 1, 0.6))

grip = T.part("grip", "grip")
grip.revolve([(-GY, 0.1)] + [(y, r) for i in range(7) for y, r in
                             ((lerp(-GY, GY, (i + 0.5) / 7) - 0.03, 0.1), (lerp(-GY, GY, (i + 0.5) / 7), 0.118),
                              (lerp(-GY, GY, (i + 0.5) / 7) + 0.03, 0.1))] + [(GY, 0.1)], segments=10)

T.part("pommel_lotus", "trim").revolve(
    [(-GY + 0.02, 0.12), (-0.52, 0.17), (-0.62, 0.19), (-0.72, 0.13), (-0.8, 0.05), (-0.82, 0.0)],
    segments=24, lobes=(6, 0.14))
pom = T.part("pommel_scarab", "trim")
pom.ball(0.19, cf(0, -0.62, 0), segments=14, scale=(1.15, 0.85, 0.75))
pom.torus(0.13, 0.035, cf(0, -0.47, 0), segments=14, sides=6)
T.part("pommel_scarab_gem", "gem").ball(0.08, cf(0, -0.62, -0.13), segments=8, scale=(1, 1.2, 0.5))



def obelisk_spine(t):
    return (0.0, BY + 2.8 * t)


def obelisk_width(t):  # tapers like an obelisk, then a sharp pyramidion tip
    return smooth_profile([(0, 0.2), (0.86, 0.12), (0.9, 0.115), (1, 0.0)], t)


def obelisk_thick(t):
    return smooth_profile([(0, 0.085), (0.88, 0.05), (1, 0.02)], t)


T.part("blade_obelisk", "blade").blade(obelisk_spine, obelisk_width, obelisk_thick, samples=16)
ob = T.part("blade_obelisk_glyphs", "glow")
inlay(ob, obelisk_spine, obelisk_width, obelisk_thick, 0.04, 0.84, w=0.045)
for i in range(6):  # cartouche bars across the face
    t = 0.12 + i * 0.12
    for zs in (-1, 1):
        ob.box((obelisk_width(t) * 1.1, 0.03, 0.02), cf(0, BY + 2.8 * t, zs * (obelisk_thick(t) + 0.004)), bevel=0)


def scorpion_spine(t):  # an S-curve that hooks forward at the tip like a stinger
    hook = max(0.0, t - 0.68) / 0.32
    return (-0.12 * math.sin(math.pi * t) + 0.34 * hook * hook, BY + 2.7 * t - 0.12 * hook * hook)


def scorpion_width(t):
    return smooth_profile([(0, 0.13), (0.55, 0.21), (0.88, 0.13), (1, 0.0)], t)


def scorpion_thick(t):
    return smooth_profile([(0, 0.065), (1, 0.02)], t)


T.part("blade_scorpion", "blade").blade(scorpion_spine, scorpion_width, scorpion_thick, single=True, back=0.06,
                                        samples=30)
inlay(T.part("blade_scorpion_inlay", "glow"), scorpion_spine, scorpion_width, scorpion_thick, 0.05, 0.85,
      frac=0.35, w=0.035)

T.kit("sword", {
    "blade": {"khopesh": ["blade_khopesh", "blade_khopesh_inlay"], "sunblade": ["blade_sun", "blade_sun_inlay"],
              "obelisk": ["blade_obelisk", "blade_obelisk_glyphs"],
              "scorpion": ["blade_scorpion", "blade_scorpion_inlay"]},
    "guard": {"crescent": ["guard_crescent", "guard_crescent_gem"], "wings": ["guard_wings", "guard_wings_gem"]},
    "grip": {"wrap": ["grip"]},
    "pommel": {"lotus": ["pommel_lotus"], "scarab": ["pommel_scarab", "pommel_scarab_gem"]},
}, flair=cf(0, 1.0, 0, s=0.75))

# -- shields ------------------------------------------------------------------
BEND = 3.2
SD = 0.14  # shield thickness

tall = [(-1.0, -1.45), (1.0, -1.45), (1.0, 0.55)] + arc_pts(0, 0.55, 1.0, 0, 180, 17)[1:-1] + [(-1.0, 0.55)]
leaf = [(0, 1.65)] + [(1.05 * math.sin(math.pi * i / 16) ** 0.8, 1.65 - 3.3 * i / 16) for i in range(1, 16)] + [(0, -1.65)]
leaf = leaf + [(-x, y) for x, y in reversed(leaf[1:-1])]


def shield_body(name, outline):
    T.part(f"shield_{name}", "body").shell(outline, SD, bend_x=BEND, cuts=10)
    rim = [(*p, 0) for p in outline_offset(outline, 0.02)]
    path = [bend((x, y, 0), BEND) for x, y, _ in rim]
    T.part(f"shield_{name}_rim", "trim").sweep(path, 0.075, sides=6, closed=True)


shield_body("tall", tall)
shield_body("leaf", leaf)
h = T.part("shield_handle", "grip")
h.box((0.18, 0.9, 0.12), cf(0, 0, 0.34), bevel=0.03)
for y in (-0.38, 0.38):
    h.box((0.18, 0.12, 0.3), cf(0, y, 0.2), bevel=0.02)

# Winged sun disc: the emblem of the first tower.
EZ = -SD / 2 - 0.05
wing = [(0.32, 0.12), (0.6, 0.2), (0.95, 0.26), (0.92, 0.16), (0.98, 0.12), (0.9, 0.04), (0.94, -0.02),
        (0.82, -0.08), (0.84, -0.14), (0.6, -0.12), (0.32, -0.08)]
em = T.part("emblem_sundisc", "trim")
for s in (-1, 1):
    em.shell([(s * x, y) for x, y in wing][::s], 0.06, bend_x=BEND, at=cf(0, 0.35, EZ), cuts=6)
em.cyl(0.08, 0.34, cf(0, 0.35, EZ - 0.02, rx=deg(90)), segments=20)
T.part("emblem_sundisc_gem", "gem").cyl(0.06, 0.24, cf(0, 0.35, EZ - 0.07, rx=deg(90)), segments=20)

eye = [(-0.6, 0.0)] + [(lerp(-0.6, 0.6, i / 10), 0.26 * math.sin(math.pi * i / 10)) for i in range(1, 10)] + \
      [(0.6, 0.0)] + [(lerp(0.6, -0.6, i / 10), -0.18 * math.sin(math.pi * i / 10)) for i in range(1, 10)]
em = T.part("emblem_eye", "trim")
em.shell(eye, 0.05, bend_x=BEND, at=cf(0, 0.3, EZ), cuts=6)
em.shell([(-0.62, 0.42), (0.6, 0.48), (0.62, 0.38), (-0.6, 0.34)], 0.05, bend_x=BEND, at=cf(0, 0.3, EZ), cuts=4)  # brow
em.sweep([bend((x, y, EZ), BEND) for x, y in
          [(0.05, 0.13), (0.1, -0.2), (0.14, -0.55), (0.3, -0.7), (0.45, -0.6), (0.4, -0.48)]], 0.045, sides=6)
em.sweep([bend((x, y, EZ), BEND) for x, y in [(-0.2, 0.13), (-0.32, -0.25), (-0.42, -0.45)]], 0.04, sides=6)
T.part("emblem_eye_gem", "gem").cyl(0.06, 0.15, cf(0, 0.32, EZ - 0.05, rx=deg(90)), segments=14)

sun = circle(1.45, 36)
T.part("shield_sun", "body").shell(sun, SD, bend_x=BEND, bend_y=BEND * 2, cuts=10)
sr = T.part("shield_sun_rim", "trim")
sr.sweep([bend((x, y, 0), BEND, BEND * 2) for x, y in circle(1.48, 36)], 0.08, sides=6, closed=True)
for i in range(16):  # sun rays around the rim
    a = 2 * math.pi * i / 16
    x, y = 1.6 * math.cos(a), 1.6 * math.sin(a)
    sr.gem(0.07, 0.3, cf(*bend((x, y, 0), BEND, BEND * 2), rz=a - math.pi / 2), sides=4)

T.kit("shield", {
    "body": {"tall": ["shield_tall", "shield_tall_rim", "shield_handle"],
             "sun": ["shield_sun", "shield_sun_rim", "shield_handle"],
             "leaf": ["shield_leaf", "shield_leaf_rim", "shield_handle"]},
    "emblem": {"sundisc": ["emblem_sundisc", "emblem_sundisc_gem"], "eye": ["emblem_eye", "emblem_eye_gem"]},
}, flair=cf(0, 0.0, -0.3, rx=deg(90), s=1.6))

# -- staffs (Mage and Healer share the shaft) --------------------------------
TOP = 3.0
shaft = T.part("staff_shaft", "body")
shaft.cyl(TOP + 2.6, 0.075, cf(0, (TOP - 2.6) / 2, 0), r2=0.085, segments=10)
bands = T.part("staff_bands", "trim")
for y in (-2.0, -0.6, 0.6, 2.2, TOP - 0.05):
    bands.torus(0.09, 0.03, cf(0, y, 0), segments=12, sides=6)
T.part("staff_foot", "trim").cyl(0.35, 0.1, cf(0, -2.75, 0), r2=0.02, segments=10)

horns = T.part("mage_horns", "trim")
for s in (-1, 1):
    horns.sweep([(0, TOP, 0), (s * 0.18, TOP + 0.1, 0), (s * 0.42, TOP + 0.35, 0), (s * 0.5, TOP + 0.65, 0),
                 (s * 0.42, TOP + 0.92, 0), (s * 0.28, TOP + 1.05, 0)], 0.06, sides=8,
                radii=[0.07, 0.07, 0.065, 0.055, 0.04, 0.02])
horns.cyl(0.18, 0.11, cf(0, TOP + 0.05, 0), segments=10)
T.part("mage_sun", "gem").ball(0.3, cf(0, TOP + 0.6, 0), segments=16)

was = [(0.06, TOP - 0.02), (0.08, TOP + 0.5), (0.48, TOP + 0.66), (0.5, TOP + 0.76), (0.14, TOP + 0.84),
       (0.08, TOP + 1.12), (0.0, TOP + 0.9), (-0.06, TOP + 1.12), (-0.1, TOP + 0.8), (-0.08, TOP - 0.02)]
T.part("mage_was", "trim").plate(was, 0.16, bevel=0.035)
T.part("mage_was_gem", "gem").gem(0.07, 0.16, cf(0.14, TOP + 0.7, -0.09, rx=deg(90)))

ankh = T.part("healer_ankh", "trim")
loop = [(0.24 * math.cos(a), TOP + 0.75 + 0.32 * math.sin(a), 0) for a in
        [math.radians(-90 + 360 * i / 20) for i in range(20)]]
ankh.sweep(loop, 0.075, sides=8, closed=True)
ankh.box((0.95, 0.16, 0.15), cf(0, TOP + 0.38, 0), bevel=0.04)
ankh.box((0.16, 0.45, 0.15), cf(0, TOP + 0.16, 0), bevel=0.04)
T.part("healer_ankh_gem", "gem").gem(0.12, 0.34, cf(0, TOP + 0.76, 0))

lotus = T.part("healer_lotus", "trim")
lotus.revolve([(TOP - 0.05, 0.08), (TOP + 0.15, 0.1), (TOP + 0.35, 0.3), (TOP + 0.55, 0.42), (TOP + 0.62, 0.38),
               (TOP + 0.5, 0.3), (TOP + 0.3, 0.16), (TOP + 0.28, 0.0)], segments=32, lobes=(8, 0.18))
T.part("healer_lotus_gem", "gem").ball(0.2, cf(0, TOP + 0.6, 0), segments=14)

scar = T.part("mage_scarab", "trim")
scar.ball(0.22, cf(0, TOP + 0.2, 0.0), segments=14, scale=(1.0, 1.2, 0.75))  # beetle body
scar.ball(0.11, cf(0, TOP + 0.46, -0.02), segments=10, scale=(1.2, 0.8, 0.8))  # head
for sgn in (-1, 1):
    for k, y in enumerate((0.05, 0.2, 0.35)):
        scar.sweep([(sgn * 0.18, TOP + y, 0), (sgn * 0.34, TOP + y + 0.05, -0.02), (sgn * 0.38, TOP + y - 0.1, -0.06)],
                   0.025, sides=4)
    scar.sweep([(sgn * 0.08, TOP + 0.5, 0), (sgn * 0.22, TOP + 0.7, -0.02), (sgn * 0.2, TOP + 0.9, 0)], 0.035,
               sides=5)  # front legs lift the sun
T.part("mage_scarab_sun", "gem").ball(0.24, cf(0, TOP + 1.05, 0), segments=14)

T.kit("mage_staff", {
    "shaft": {"lapis": ["staff_shaft", "staff_bands", "staff_foot"]},
    "head": {"sundisc": ["mage_horns", "mage_sun"], "was": ["mage_was", "mage_was_gem"],
             "scarab": ["mage_scarab", "mage_scarab_sun"]},
}, flair=cf(0, TOP + 0.6, 0, s=0.8))
# Healer is Egypt's affinity role: two extra heads.
sis = T.part("healer_sistrum", "trim")
sis.sweep([(0.28 * math.sin(a), TOP + 0.2 + 0.55 * (1 - math.cos(a)) * 0.95, 0) for a in
           [lerp(-math.pi * 0.98, math.pi * 0.98, i / 22) for i in range(23)]] , 0.05, sides=6)
for y in (TOP + 0.5, TOP + 0.75, TOP + 1.0):
    sis.cyl(0.66, 0.022, cf(0, y, 0, rz=deg(90)), segments=6, bevel=0)
    for sgn in (-1, 1):
        sis.cyl(0.03, 0.06, cf(sgn * 0.12, y, 0, rz=deg(90)), segments=10, bevel=0)  # jingling discs
sis.cyl(0.25, 0.08, cf(0, TOP + 0.1, 0), segments=10)
T.part("healer_sistrum_gem", "gem").ball(0.1, cf(0, TOP + 1.25, 0), segments=10)

isis = T.part("healer_isis", "trim")
for sgn in (-1, 1):
    wing = [(0.08, 0.0), (0.35, 0.1), (0.62, 0.32), (0.78, 0.6), (0.7, 0.58), (0.66, 0.46), (0.56, 0.42),
            (0.52, 0.3), (0.4, 0.26), (0.36, 0.16), (0.2, 0.1), (0.08, 0.08)]
    isis.plate([(sgn * x, y) for x, y in wing][::sgn], 0.08, at=cf(0, TOP + 0.3, 0), bevel=0.02)
isis.cyl(0.4, 0.1, cf(0, TOP + 0.2, 0), segments=10)
isis.torus(0.26, 0.035, cf(0, TOP + 0.75, 0, rx=deg(90)), segments=18, sides=5)
T.part("healer_isis_orb", "gem").ball(0.2, cf(0, TOP + 0.75, 0), segments=14)

T.kit("healer_staff", {
    "shaft": {"lapis": ["staff_shaft", "staff_bands", "staff_foot"]},
    "head": {"ankh": ["healer_ankh", "healer_ankh_gem"], "lotus": ["healer_lotus", "healer_lotus_gem"],
             "sistrum": ["healer_sistrum", "healer_sistrum_gem"], "isis": ["healer_isis", "healer_isis_orb"]},
}, flair=cf(0, TOP + 0.6, 0, s=0.8))

# -- armour (character frame, blocky R15 at default scale) --------------------
nemes = T.part("helm_nemes", "body")
nemes.revolve([(4.0, 0.72), (4.4, 0.74), (4.9, 0.72), (5.15, 0.6), (5.3, 0.38), (5.36, 0.0)], segments=20,
              scale=(1.0, 0.95), cap=False, arc=250, at=cf(0, 0, 0.02, ry=deg(180)))  # open at the face
for s in (-1, 1):
    nemes.shell([(-0.2, 0.5), (0.2, 0.5), (0.24, -0.9), (-0.24, -0.9)], 0.06, bend_x=1.2,
                at=cf(s * 0.62, 4.1, -0.25, ry=deg(-s * 10)), cuts=4)  # lappets on the chest
nemes.revolve([(3.65, 0.3), (4.1, 0.52), (4.35, 0.6)], segments=12, scale=(1, 0.6), cap=False,
              arc=150, at=cf(0, 0, 0.25, ry=deg(180)))  # the tail behind the neck
nt = T.part("helm_nemes_trim", "trim")
nt.torus(0.74, 0.05, cf(0, 4.95, 0.02, ry=deg(35)), segments=20, sides=6, arc=250)  # brow band, open at the face
nt.box((1.3, 0.14, 0.08), cf(0, 5.05, -0.62), bevel=0.03)  # brow plate across the forehead
nt.sweep([(0, 5.0, -0.76), (0, 5.2, -0.8), (0, 5.35, -0.74), (0, 5.42, -0.62)], 0.06, sides=8,
         radii=[0.07, 0.07, 0.06, 0.03])  # uraeus
for s in (-1, 1):
    for y in (3.35, 3.65, 3.95):
        nt.box((0.5, 0.05, 0.05), cf(s * 0.62, y, -0.33, ry=deg(-s * 10)), bevel=0.01)
T.part("helm_nemes_gem", "gem").ball(0.06, cf(0, 5.24, -0.85), segments=8)

COLLAR = [ellipse_ring(0, y, rx, rz, n=28) for y, rx, rz in
          ((4.0, 0.58, 0.44), (3.98, 1.0, 0.7), (3.8, 1.32, 0.78), (3.74, 1.3, 0.76), (3.92, 0.98, 0.66),
           (3.94, 0.56, 0.42))]
T.part("chest_collar", "trim").loft(COLLAR, loop=True)
bandsg = T.part("chest_collar_glow", "glow")
for y, rx, rz in ((3.995, 0.78, 0.6), (3.92, 1.08, 0.74)):
    bandsg.sweep(ellipse_ring(0, y + 0.03, rx, rz, n=28), 0.025, sides=4, closed=True)
tunic = [ellipse_ring(0, y, rx, rz, n=24) for y, rx, rz in
         ((2.35, 1.06, 0.56), (3.0, 1.06, 0.56), (3.6, 1.08, 0.58), (3.95, 0.7, 0.5))]
T.part("chest_tunic", "cloth").loft(tunic, cap=(False, False), thickness=-0.04)

for side, s in (("l", -1), ("r", 1)):
    p = T.part(f"shoulder_{side}", "trim")
    feather = [(0.0, 0.55), (0.5, 0.5), (0.62, 0.2), (0.56, -0.3), (0.42, -0.12), (0.3, -0.42), (0.16, -0.18),
               (0.0, -0.45), (-0.16, -0.18), (-0.3, -0.42), (-0.42, -0.12), (-0.56, -0.3), (-0.62, 0.2),
               (-0.5, 0.5)]
    # lie the feather fan over the shoulder, tips pointing down the arm
    p.shell(feather, 0.06, bend_x=0.7, bend_y=0.9, at=orient(s * 1.5, 4.08, 0, ("X", 90), ("Y", s * 90), ("Z", -s * 28)), cuts=6)
    T.part(f"shoulder_{side}_gem", "gem").ball(0.09, cf(s * 1.25, 4.28, 0), segments=8, scale=(1, 0.6, 1))

belt = [ellipse_ring(0, y, rx, rz, n=24) for y, rx, rz in ((2.0, 1.08, 0.58), (2.4, 1.08, 0.58))]
T.part("waist_belt", "trim").loft(belt, cap=(False, False), thickness=-0.06)
skirt = [ellipse_ring(0, y, rx, rz, n=24, front_push=lambda a: 0.03 * math.cos(6 * a)) for y, rx, rz in
         ((2.05, 1.06, 0.56), (1.5, 1.14, 0.64), (1.0, 1.2, 0.7))]
T.part("waist_kilt", "cloth").loft(skirt, cap=(False, False), thickness=-0.04)
T.part("waist_apron", "body").shell([(-0.32, 0.0), (0.32, 0.0), (0.42, -1.0), (-0.42, -1.0)], 0.05,
                                    bend_x=1.6, at=cf(0, 2.0, -0.72), cuts=4)

T.kit("armour", {
    "helm": {"nemes": ["helm_nemes", "helm_nemes_trim", "helm_nemes_gem"]},
    "chest": {"collar": ["chest_collar", "chest_collar_glow", "chest_tunic"]},
    "shoulders": {"wings": ["shoulder_l", "shoulder_l_gem", "shoulder_r", "shoulder_r_gem"]},
    "waist": {"kilt": ["waist_belt", "waist_kilt", "waist_apron"]},
}, frame="character")


# -- armour set B: Jackal Priest ---------------------------------------------------
# The priests who served Anubis wore his face. A jackal mask with tall ears and a
# striped headcloth, a pleated linen robe under a leopard-skin mantle (the sem
# priest's mark), a gold sash and the Eye of Horus on the chest. The Healer's set.
jm = T.part("jackal_mask", "ebony")
jm.revolve([(3.98, 0.7), (4.4, 0.74), (4.9, 0.74), (5.2, 0.62), (5.38, 0.36), (5.44, 0.0)], segments=22,
           scale=(0.95, 1.0))
def _muzzle(z, y, w, h, n=12):
    return [(w * math.cos(2 * math.pi * i / n), y + h * math.sin(2 * math.pi * i / n), z) for i in range(n)]
jm.loft([_muzzle(z, y, w, h) for z, y, w, h in
         ((-0.5, 4.8, 0.4, 0.32), (-0.85, 4.66, 0.26, 0.2), (-1.2, 4.52, 0.16, 0.12), (-1.5, 4.42, 0.09, 0.07))],
        cap=(False, True))
for sgn in (-1, 1):  # tall upright ears
    jm.shell([(-0.2, 0.0), (0.2, 0.0), (0.04, 0.78), (-0.02, 0.78)], 0.06, bend_x=0.22,
             at=orient(sgn * 0.36, 5.3, 0.02, ("Z", -sgn * 6)), cuts=4, bevel=0.015)
jt = T.part("jackal_trim", "trim")
for sgn in (-1, 1):
    jt.sweep([(sgn * 0.17, 5.32, -0.06), (sgn * 0.37, 6.02, -0.06), (sgn * 0.55, 5.32, -0.06)], 0.025, sides=4)  # ear rims
    lap = T.part(f"jackal_lappet_{'l' if sgn < 0 else 'r'}", "linen")  # striped headcloth lappets on the chest
    lap.shell([(-0.22, 0.4), (0.22, 0.4), (0.26, -0.95), (-0.26, -0.95)], 0.05, bend_x=1.2,
              at=cf(sgn * 0.6, 4.05, -0.3, ry=deg(-sgn * 10)), cuts=4)
    for y in (3.55, 3.8, 4.05, 4.3):
        jt.box((0.54, 0.06, 0.04), cf(sgn * 0.6, y, -0.36, ry=deg(-sgn * 10)), bevel=0.01)
jt.torus(0.75, 0.04, cf(0, 4.62, 0.0, ry=deg(0)), segments=24, sides=5, arc=200, flat=1.0)
jt.sweep([(0, 5.38, -0.42), (0, 5.05, -0.62), (0, 4.75, -0.58)], 0.03, sides=4)  # brow stripe
T.part("jackal_eyes", "glow").ball(0.06, cf(-0.3, 4.98, -0.6), segments=8, scale=(1.6, 0.7, 0.8)).ball(
    0.06, cf(0.3, 4.98, -0.6), segments=8, scale=(1.6, 0.7, 0.8))

robe = T.part("priest_robe", "linen")
robe.loft([ellipse_ring(0, y, rx, rz, n=40, front_push=lambda a: 0.02 * abs(math.cos(12 * a)))
           for y, rx, rz in ((0.95, 1.22, 0.74), (1.6, 1.14, 0.66), (2.4, 1.08, 0.58), (3.3, 1.08, 0.58),
                             (3.96, 0.74, 0.5))], cap=(False, False), thickness=-0.04)
pec = T.part("priest_pectoral", "trim")  # a pylon-shaped pectoral on a bead cord
pec.plate([(-0.34, -0.2), (0.34, -0.2), (0.28, 0.2), (-0.28, 0.2)], 0.05, at=cf(0, 3.38, -0.64), bevel=0.015)
pec.sweep([(-0.28, 3.58, -0.64), (-0.45, 3.85, -0.6), (-0.5, 4.0, -0.4)], 0.025, sides=4)
pec.sweep([(0.28, 3.58, -0.64), (0.45, 3.85, -0.6), (0.5, 4.0, -0.4)], 0.025, sides=4)
eye = T.part("priest_wedjat", "glow")  # the Eye of Horus
eye.ball(0.12, cf(0, 3.4, -0.68), segments=10, scale=(1.5, 0.6, 0.3))
eye.sweep([(-0.05, 3.33, -0.69), (-0.06, 3.22, -0.69), (-0.02, 3.16, -0.69)], 0.014, sides=4)  # tear line
eye.sweep([(0.06, 3.35, -0.69), (0.18, 3.28, -0.69), (0.22, 3.22, -0.69), (0.19, 3.2, -0.69)], 0.014, sides=4)
eye.sweep([(-0.2, 3.49, -0.69), (0.0, 3.52, -0.69), (0.22, 3.48, -0.69)], 0.014, sides=4)  # brow
sash = T.part("priest_sash", "trim")
sash.sweep([(-0.95, 4.0, -0.4), (-0.5, 3.5, -0.62), (0.15, 2.85, -0.64), (0.7, 2.35, -0.6), (1.1, 2.1, -0.3)], 0.07,
           sides=4)
sem = T.part("sem_mantle", "hide")  # the leopard skin over the left shoulder, down front and back
rows = []
for k, (y, x0, x1) in enumerate(((4.12, -1.95, -0.6), (3.6, -2.0, -0.4), (2.9, -1.4, 0.15), (2.2, -1.15, 0.35))):
    row = []
    for i in range(14):  # around the body, from the back over the shoulder to the front
        a = math.pi * (0.45 + 1.1 * i / 13)
        xr = x0 + (x1 - x0) * (0.5 + 0.5 * math.sin(a - math.pi))
        row.append((xr, y - 0.15 * math.sin(3 * a) * (k == 3), 0.68 * math.cos(a) * (1 + 0.05 * k)))
    rows.append(row)
sem.loft_open(rows, thickness=0.05)
sem.loft_open([[(x, y, -z) for x, y, z in row] for row in rows[:3]], thickness=0.05)  # and down the back
spots = T.part("sem_spots", "ebony")
import random as _r
_rs = _r.Random(11)
for v in [rows[k][i] for k in range(4) for i in range(14)][::2]:
    x, y, z = v
    spots.ball(0.05 + 0.02 * _rs.random(), cf(x + _rs.uniform(-0.06, 0.06), y - 0.15, z * 1.06), segments=6,
               scale=(1.0, 1.0, 0.35))
T.part("priest_armlet", "trim").loft([square_ring(1.5, y, 0.54, n=20) for y in (3.3, 3.48)], cap=(False, False),
                                       thickness=-0.03)
pb = T.part("priest_belt", "trim")
pb.loft([ellipse_ring(0, y, 1.1, 0.6, n=28) for y in (2.05, 2.3)], cap=(False, False), thickness=-0.05)
T.part("priest_apron", "body").shell([(-0.26, 0.0), (0.26, 0.0), (0.36, -0.95), (-0.36, -0.95)], 0.05, bend_x=1.6,
                                     at=cf(0, 2.05, -0.7), cuts=4)
ank = T.part("priest_ankh", "glow")
ank.torus(0.1, 0.025, cf(0, 1.42, -0.8, rx=deg(90)), segments=12, sides=4)
ank.box((0.05, 0.3, 0.04), cf(0, 1.18, -0.8), bevel=0.01)
ank.box((0.26, 0.05, 0.04), cf(0, 1.3, -0.8), bevel=0.01)

T.full_set("armour", "jackal", {
    "helm": ["jackal_mask", "jackal_trim", "jackal_lappet_l", "jackal_lappet_r", "jackal_eyes"],
    "chest": ["priest_robe", "priest_pectoral", "priest_wedjat", "priest_sash"],
    "shoulders": ["sem_mantle", "sem_spots", "priest_armlet"],
    "waist": ["priest_belt", "priest_apron", "priest_ankh"],
}, "Jackal Priest")


def _shard(part, at):
    """Mythic orbit shard: a tiny golden pyramid."""
    part.revolve([(-0.1, 0.13), (0.14, 0.0)], segments=4, at=at)


T.make_flair(_shard)
