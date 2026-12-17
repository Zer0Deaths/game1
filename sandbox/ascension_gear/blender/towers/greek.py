"""Tower 3, Greek: xiphos and kopis, aspis and Dipylon shields, brazier,
thunderbolt, Asclepius and laurel staffs, Corinthian helm and muscle cuirass."""

import math

from common import Tower
from gear import (square_ring, arc_pts, bend, cf, circle, deg, ellipse_ring, inlay, lerp, mirror_x, orient, outline_offset,
                  smooth_profile)

T = Tower("greek", "Greek")

GRIP = 0.8
GY = GRIP / 2
BY = GY + 0.14

# -- swords -----------------------------------------------------------------


def xiphos_spine(t):
    return (0.0, BY + 2.5 * t)


def xiphos_width(t):
    return smooth_profile([(0, 0.13), (0.22, 0.12), (0.62, 0.21), (0.86, 0.15), (1, 0.0)], t)


def xiphos_thick(t):
    return smooth_profile([(0, 0.06), (1, 0.02)], t)


T.part("blade_xiphos", "blade").blade(xiphos_spine, xiphos_width, xiphos_thick, samples=22)
inlay(T.part("blade_xiphos_inlay", "glow"), xiphos_spine, xiphos_width, xiphos_thick, 0.03, 0.78, w=0.035)


def kopis_spine(t):
    return (0.22 * math.sin(math.pi * t * 0.9), BY + 2.6 * t)


def kopis_width(t):
    return smooth_profile([(0, 0.1), (0.5, 0.26), (0.82, 0.26), (1, 0.0)], t)


def kopis_thick(t):
    return smooth_profile([(0, 0.065), (1, 0.02)], t)


T.part("blade_kopis", "blade").blade(kopis_spine, kopis_width, kopis_thick, single=True, back=0.05, samples=24)
inlay(T.part("blade_kopis_inlay", "glow"), kopis_spine, kopis_width, kopis_thick, 0.08, 0.85, frac=0.35, w=0.035)

bow = [(0, 0.06), (0.25, 0.08), (0.5, 0.16), (0.55, 0.1), (0.55, -0.06), (0.5, -0.1), (0.25, -0.06), (0, -0.05)]
T.part("guard_flared", "trim").plate(mirror_x(bow), 0.2, at=cf(0, GY + 0.07, 0), bevel=0.04)
T.part("guard_flared_gem", "gem").ball(0.07, cf(0, GY + 0.08, -0.1), segments=8, scale=(1, 1, 0.5))
g = T.part("guard_discs", "trim")
g.box((0.78, 0.12, 0.18), cf(0, GY + 0.06, 0), bevel=0.04)
for sgn in (-1, 1):
    g.cyl(0.08, 0.13, cf(sgn * 0.42, GY + 0.06, 0, rx=deg(90)), segments=14)
T.part("guard_discs_gem", "gem").ball(0.06, cf(0, GY + 0.08, -0.1), segments=8, scale=(1, 1, 0.5))

grip = T.part("grip", "grip")
grip.revolve([(-GY, 0.11), (-GY + 0.1, 0.1), (0, 0.13), (GY - 0.1, 0.1), (GY, 0.11)], segments=10, scale=(1, 0.8))
grip.torus(0.12, 0.025, cf(0, 0, 0), segments=12, sides=5)
T.part("pommel_disc", "trim").revolve([(-GY + 0.02, 0.09), (-GY - 0.08, 0.1), (-GY - 0.14, 0.24),
                                       (-GY - 0.22, 0.22), (-GY - 0.26, 0.0)], segments=20)
p = T.part("pommel_ring", "trim")
p.torus(0.16, 0.045, cf(0, -GY - 0.22, 0, rx=deg(90)), segments=16, sides=6)
p.cyl(0.08, 0.08, cf(0, -GY - 0.03, 0), segments=10)



def makh_spine(t):
    return (-0.12 * t * t, BY + 2.5 * t)


def makh_width(t):  # a heavy chopper that widens toward the tip
    return smooth_profile([(0, 0.11), (0.72, 0.29), (0.9, 0.26), (1, 0.0)], t)


def makh_thick(t):
    return smooth_profile([(0, 0.07), (1, 0.02)], t)


T.part("blade_makhaira", "blade").blade(makh_spine, makh_width, makh_thick, single=True, back=0.05, samples=22)
inlay(T.part("blade_makhaira_inlay", "glow"), makh_spine, makh_width, makh_thick, 0.08, 0.85, frac=0.35, w=0.035)


def hero_spine(t):
    return (0.0, BY + 3.3 * t)


def hero_width(t):  # a long leaf blade for heroes
    return smooth_profile([(0, 0.15), (0.2, 0.13), (0.66, 0.25), (0.9, 0.14), (1, 0.0)], t)


def hero_thick(t):
    return smooth_profile([(0, 0.065), (1, 0.02)], t)


T.part("blade_hero", "blade").blade(hero_spine, hero_width, hero_thick, samples=24)
inlay(T.part("blade_hero_inlay", "glow"), hero_spine, hero_width, hero_thick, 0.03, 0.8, w=0.045)

T.kit("sword", {
    "blade": {"xiphos": ["blade_xiphos", "blade_xiphos_inlay"], "kopis": ["blade_kopis", "blade_kopis_inlay"],
              "makhaira": ["blade_makhaira", "blade_makhaira_inlay"], "hero": ["blade_hero", "blade_hero_inlay"]},
    "guard": {"flared": ["guard_flared", "guard_flared_gem"], "discs": ["guard_discs", "guard_discs_gem"]},
    "grip": {"bound": ["grip"]},
    "pommel": {"disc": ["pommel_disc"], "ring": ["pommel_ring"]},
}, flair=cf(0, 0.95, 0, s=0.7))

# -- shields --------------------------------------------------------------------
B = 2.4
SD = 0.14
R = 1.5
T.part("shield_aspis", "body").shell(circle(R, 36), SD, bend_x=B, bend_y=B, cuts=10)
T.part("shield_aspis_rim", "trim").sweep([bend((x, y, 0), B, B) for x, y in circle(R + 0.06, 36)], 0.11,
                                         sides=8, closed=True)

# Dipylon: a tall oval with a half-moon bitten out of each side.
A1 = math.degrees(math.asin(0.45 / 1.6))
ex, ey = 1.05 * math.cos(math.radians(A1)), 0.45
BC = 1.15
BR = math.hypot(ex - BC, ey)
BA = math.degrees(math.atan2(ey, ex - BC))
right = ([(1.05 * math.cos(math.radians(a)), 1.6 * math.sin(math.radians(a))) for a in
          [lerp(90, A1, i / 12) for i in range(13)]]
         + arc_pts(BC, 0, BR, BA, 360 - BA, 11)[1:-1]
         + [(1.05 * math.cos(math.radians(a)), 1.6 * math.sin(math.radians(a))) for a in
            [lerp(-A1, -90, i / 12) for i in range(13)]])
dip = right + [(-x, y) for x, y in reversed(right[1:-1])]
T.part("shield_dipylon", "body").shell(dip, SD, bend_x=1.8, bend_y=5.0, cuts=10)
T.part("shield_dipylon_rim", "trim").sweep([bend((x * 1.02, y * 1.02, 0), 1.8, 5.0) for x, y in dip], 0.07,
                                           sides=6, closed=True)
h = T.part("shield_handle", "grip")
h.torus(0.24, 0.05, cf(0, 0.0, 0.34, rx=deg(90)), segments=14, sides=6)  # porpax arm band
h.box((0.12, 0.7, 0.1), cf(0.7, 0, 0.3), bevel=0.03)  # antilabe hand grip
for y in (-0.3, 0.3):
    h.box((0.1, 0.1, 0.24), cf(0.7, y, 0.2), bevel=0.02)

EZ = -SD / 2 - 0.03
lw = T.part("emblem_laurel", "glow")
leaf = [(0, 0), (0.07, 0.06), (0.09, 0.16), (0.0, 0.28), (-0.09, 0.16), (-0.07, 0.06)]
for sgn in (-1, 1):
    for i in range(9):
        a = math.radians(-70 + i * 17)
        r = 0.78
        x, y = sgn * r * math.cos(a), r * math.sin(a)
        rot = a + math.pi / 2 if sgn > 0 else -(a + math.pi / 2)
        off = 0.35 * (1 if i % 2 else -1) * sgn  # leaves alternate either side of the stem
        c, s_ = math.cos(rot + off), math.sin(rot + off)
        pts = [(x + px * c - py * s_, y + px * s_ + py * c) for px, py in leaf]
        lw.shell(pts[::-1] if sgn < 0 else pts, 0.03, bend_x=B, bend_y=B, at=cf(0, 0, EZ), cuts=2, bevel=0.0)
lw.sweep([bend((0.78 * math.cos(math.radians(a)), 0.78 * math.sin(math.radians(a)), EZ), B, B)
          for a in range(-80, 261, 20)], 0.025, sides=5)
T.part("emblem_laurel_gem", "gem").cyl(0.06, 0.2, cf(0, 0.0, EZ - 0.02, rx=deg(90)), segments=16)

bolt = [(-0.12, 0.95), (0.18, 0.95), (0.02, 0.25), (0.28, 0.25), (-0.12, -0.95), (0.0, -0.15), (-0.26, -0.15)]
T.part("emblem_bolt", "glow").shell(bolt[::-1], 0.05, bend_x=B, bend_y=B, at=cf(0, 0, EZ), cuts=6, bevel=0.015)
T.part("emblem_bolt_gem", "gem").ball(0.08, cf(0, 0.06, EZ - 0.05), segments=8)

# Shield is Greece's affinity role: four shield shapes and three faces (12 shields).
pelte = arc_pts(0, 0.75, 1.7, 160, 380, 26) + arc_pts(0, 1.55, 0.7, -10, -170, 14)
T.part("shield_pelte", "body").shell(pelte, SD, bend_x=B, bend_y=B * 2, cuts=10)
T.part("shield_pelte_rim", "trim").sweep([bend((x, y, 0), B, B * 2) for x, y in outline_offset(pelte, 0.03)], 0.08,
                                         sides=6, closed=True)
tower = [(-1.0, -1.75), (1.0, -1.75), (1.0, 1.3)] + arc_pts(0, 1.3, 1.0, 0, 180, 15)[1:-1] + [(-1.0, 1.3)]
T.part("shield_tower", "body").shell(tower, SD, bend_x=1.35, bend_y=8.0, cuts=12)
tr = T.part("shield_tower_rim", "trim")
tr.sweep([bend((x, y, 0), 1.35, 8.0) for x, y in outline_offset(tower, 0.02)], 0.07, sides=6, closed=True)
tr.sweep([bend((0, y, -0.1), 1.35, 8.0) for y in (-1.7, -0.5, 0.6, 2.1)], 0.07, sides=6)  # centre spine

trident = T.part("emblem_trident", "glow")
trident.shell([(-0.05, -1.0), (0.05, -1.0), (0.05, 0.3), (-0.05, 0.3)], 0.05, bend_x=B, bend_y=B,
              at=cf(0, 0, EZ), cuts=6, bevel=0.012)
trident.shell([(-0.42, 0.25), (0.42, 0.25), (0.42, 0.35), (-0.42, 0.35)], 0.05, bend_x=B, bend_y=B,
              at=cf(0, 0, EZ), cuts=6, bevel=0.012)
for x in (-0.37, 0.0, 0.37):
    trident.shell([(x - 0.06, 0.3), (x + 0.06, 0.3), (x + 0.05, 0.75), (x + 0.12, 0.72), (x, 0.98),
                   (x - 0.12, 0.72), (x - 0.05, 0.75)], 0.05, bend_x=B, bend_y=B, at=cf(0, 0, EZ), cuts=3, bevel=0.01)
T.part("emblem_trident_gem", "gem").ball(0.07, cf(0, 0.3, EZ - 0.05), segments=8)

T.kit("shield", {
    "body": {"aspis": ["shield_aspis", "shield_aspis_rim", "shield_handle"],
             "dipylon": ["shield_dipylon", "shield_dipylon_rim", "shield_handle"],
             "pelte": ["shield_pelte", "shield_pelte_rim", "shield_handle"],
             "tower": ["shield_tower", "shield_tower_rim", "shield_handle"]},
    "emblem": {"laurel": ["emblem_laurel", "emblem_laurel_gem"], "bolt": ["emblem_bolt", "emblem_bolt_gem"],
               "trident": ["emblem_trident", "emblem_trident_gem"]},
}, flair=cf(0, 0.0, -0.4, rx=deg(90), s=1.3))

# -- staffs --------------------------------------------------------------------------
TOP = 3.0
shaft = T.part("staff_shaft", "body")
shaft.revolve([(-2.7, 0.0), (-2.7, 0.08), (TOP, 0.08), (TOP, 0.0)], segments=16, lobes=(8, 0.12))  # fluted
cap = T.part("staff_caps", "trim")
for y in (TOP, -2.65):
    cap.revolve([(y - 0.08, 0.1), (y, 0.14), (y + 0.06, 0.14), (y + 0.1, 0.1)], segments=12, at=cf())
cap.torus(0.1, 0.03, cf(0, 0.55, 0), segments=12, sides=5)
cap.torus(0.1, 0.03, cf(0, -0.55, 0), segments=12, sides=5)

braz = T.part("mage_brazier", "trim")
braz.revolve([(TOP + 0.05, 0.08), (TOP + 0.2, 0.08), (TOP + 0.35, 0.26), (TOP + 0.5, 0.36), (TOP + 0.56, 0.4),
              (TOP + 0.5, 0.33), (TOP + 0.42, 0.0)], segments=20)
for a in (0, 120, 240):
    braz.sweep([(0.08 * math.cos(math.radians(a)), TOP + 0.12, 0.08 * math.sin(math.radians(a))),
                (0.3 * math.cos(math.radians(a)), TOP + 0.3, 0.3 * math.sin(math.radians(a))),
                (0.38 * math.cos(math.radians(a)), TOP + 0.5, 0.38 * math.sin(math.radians(a)))], 0.03, sides=5)
fl = T.part("mage_flame", "gem")
fl.revolve([(TOP + 0.45, 0.28), (TOP + 0.65, 0.26), (TOP + 0.9, 0.16), (TOP + 1.2, 0.0)], segments=12,
           lobes=(5, 0.25))

bolt3 = T.part("mage_bolt", "trim")
zig = [(0.0, 0.0), (0.12, 0.3), (-0.06, 0.45), (0.1, 0.8), (-0.04, 1.0), (0.06, 1.25)]
for ry in (0, 90):
    m = cf(0, TOP, 0, ry=deg(ry))
    bolt3.sweep([tuple(m @ __import__("mathutils").Vector((x, y, 0))) for x, y in zig], 0.06, sides=6,
                radii=[0.08, 0.07, 0.07, 0.06, 0.05, 0.02])
T.part("mage_bolt_gem", "gem").ball(0.16, cf(0, TOP + 0.6, 0), segments=12)

snake = T.part("healer_snake", "trim")
pts = []
for i in range(46):
    t = i / 45
    a = t * 2 * math.pi * 2.6
    r = 0.13 + 0.02 * math.sin(t * 9)
    pts.append((r * math.cos(a), TOP - 1.2 + 1.6 * t, r * math.sin(a)))
pts.append((0.06, TOP + 0.5, -0.12))
pts.append((0.02, TOP + 0.55, -0.3))
snake.sweep(pts, 0.05, sides=6, radii=[0.02 + 0.045 * min(1, i / 8) for i in range(len(pts) - 2)] + [0.07, 0.05])
T.part("healer_snake_eyes", "gem").ball(0.035, cf(0.06, TOP + 0.6, -0.3), segments=6)
T.part("healer_rod_top", "gem").gem(0.12, 0.3, cf(0, TOP + 0.2, 0), sides=6)

laurel = T.part("healer_laurel", "trim")
laurel.torus(0.36, 0.035, cf(0, TOP + 0.55, 0, rx=deg(90)), segments=20, sides=5)
for i in range(16):
    a = 2 * math.pi * i / 16
    for side in (-1, 1):
        laurel.gem(0.05, 0.2, cf(0.36 * math.cos(a), TOP + 0.55 + 0.36 * math.sin(a), 0, rz=a + side * 0.6 + 1.57,
                                 ry=deg(side * 20)), sides=4)
laurel.sweep([(0, TOP, 0), (0, TOP + 0.2, 0)], 0.05, sides=6)
T.part("healer_laurel_orb", "gem").ball(0.2, cf(0, TOP + 0.55, 0), segments=14)

hel = T.part("mage_helios", "trim")
hel.cyl(0.08, 0.3, cf(0, TOP + 0.55, 0, rx=deg(90)), segments=20)
for i in range(12):
    a = 2 * math.pi * i / 12
    ln = 0.34 if i % 2 else 0.24
    hel.plate([(0.28, -0.07), (0.28 + ln, 0.0), (0.28, 0.07)], 0.05,
              at=cf(0, TOP + 0.55, 0, rz=a), bevel=0.01)
hel.cyl(0.3, 0.07, cf(0, TOP + 0.12, 0), segments=8)
T.part("mage_helios_gem", "gem").cyl(0.06, 0.2, cf(0, TOP + 0.55, -0.05, rx=deg(90)), segments=16)

T.kit("mage_staff", {
    "shaft": {"column": ["staff_shaft", "staff_caps"]},
    "head": {"brazier": ["mage_brazier", "mage_flame"], "bolt": ["mage_bolt", "mage_bolt_gem"],
             "helios": ["mage_helios", "mage_helios_gem"]},
}, flair=cf(0, TOP + 0.6, 0, s=0.8))
ch = T.part("healer_chalice", "trim")  # Hygieia's bowl
ch.revolve([(TOP, 0.09), (TOP + 0.2, 0.06), (TOP + 0.3, 0.12), (TOP + 0.36, 0.38), (TOP + 0.48, 0.46),
            (TOP + 0.5, 0.42), (TOP + 0.42, 0.34), (TOP + 0.38, 0.0)], segments=24)
for sgn in (-1, 1):
    ch.torus(0.1, 0.025, cf(sgn * 0.48, TOP + 0.4, 0, rx=deg(90)), segments=12, sides=4)
T.part("healer_chalice_orb", "gem").ball(0.22, cf(0, TOP + 0.62, 0), segments=14)

T.kit("healer_staff", {
    "shaft": {"column": ["staff_shaft", "staff_caps"]},
    "head": {"asclepius": ["healer_snake", "healer_snake_eyes", "healer_rod_top"],
             "laurel": ["healer_laurel", "healer_laurel_orb"],
             "chalice": ["healer_chalice", "healer_chalice_orb"]},
}, flair=cf(0, TOP + 0.55, 0, s=0.8))

# -- armour -------------------------------------------------------------------------
helm = T.part("helm_corinthian", "body")
helm.revolve([(4.6, 0.68), (5.0, 0.7), (5.25, 0.6), (5.42, 0.34), (5.5, 0.0)], segments=20, scale=(1, 1.02))
helm.revolve([(3.85, 0.62), (4.1, 0.7), (4.4, 0.72), (4.62, 0.68)], segments=20, scale=(1, 1.02), cap=False,
             arc=290, at=cf(ry=deg(180)))  # neck and sides, open at the face
for sgn in (-1, 1):  # cheek guards leave the T-shaped opening
    helm.shell([(-0.22, 0.5), (0.18, 0.5), (0.16, -0.35), (0.02, -0.55), (-0.22, -0.4)], 0.07, bend_x=0.9,
               at=cf(sgn * 0.33, 4.25, -0.66, ry=deg(-sgn * 18)), cuts=4)
helm.shell([(-0.07, 0.2), (0.07, 0.2), (0.05, -0.3), (-0.05, -0.3)], 0.07, at=cf(0, 4.35, -0.76), cuts=2)  # nasal
crest = T.part("helm_crest", "cloth")
CR = 0.72  # the crest runs front to back over the top of the helm on this arc


def crest_at(th, r):
    return (0, 4.85 + r * math.sin(th), -r * math.cos(th))


for i in range(15):
    th = math.radians(18 + i * 10.5)
    crest.box((0.17, 0.5, 0.2), cf(*crest_at(th, CR + 0.22), rx=th - math.pi / 2), bevel=0.06, segments=2)
ht = T.part("helm_trim", "trim")
ht.torus(0.71, 0.035, cf(0, 4.62, 0, ry=deg(35)), segments=20, sides=5, arc=290)
ht.sweep([crest_at(math.radians(a), CR) for a in range(12, 172, 16)], 0.07, sides=6)  # crest holder


def muscle(a):
    """Front bulge for a muscle cuirass: pecs high, a ridge down the middle."""
    f = max(0.0, -math.sin(a))
    return 0.04 * f + 0.03 * f * abs(math.cos(3 * a))


cuir = [ellipse_ring(0, y, rx, rz, n=36, front_push=(muscle if 2.6 < y < 3.8 else None)) for y, rx, rz in
        ((2.3, 1.06, 0.58), (2.6, 1.05, 0.58), (3.0, 1.07, 0.6), (3.45, 1.1, 0.64), (3.8, 1.08, 0.6),
         (4.0, 0.72, 0.5))]
T.part("chest_cuirass", "body").loft(cuir, cap=(False, False), thickness=-0.05)
ct = T.part("chest_trim", "trim")
for y, rx, rz in ((2.32, 1.08, 0.6), (3.99, 0.74, 0.52)):
    ct.sweep(ellipse_ring(0, y, rx, rz, n=32), 0.04, sides=5, closed=True)
ct.cyl(0.1, 0.16, cf(0, 3.3, -0.7, rx=deg(90)), segments=14)  # gorgon-less medallion
for side, sgn in (("l", -1), ("r", 1)):
    sh = T.part(f"shoulder_{side}", "cloth")
    sh.shell([(-0.5, -0.38), (0.5, -0.38), (0.55, 0.38), (-0.55, 0.38)], 0.06, bend_x=0.5, bend_y=0.7,
             at=orient(sgn * 1.38, 4.08, 0, ("X", 90), ("Y", sgn * 90), ("Z", -sgn * 32)), cuts=5)
    T.part(f"shoulder_{side}_stud", "trim").cyl(0.05, 0.1, orient(sgn * 1.36, 4.27, 0, ("Z", -sgn * 32)),
                                                  segments=12)
pt = T.part("waist_pteruges", "cloth")
for i in range(16):
    a = 2 * math.pi * i / 16
    x, z = 1.1 * math.cos(a), 0.62 * math.sin(a)
    pt.box((0.26, 0.85, 0.05), cf(x, 1.85, z, ry=-a - math.pi / 2) @ cf(0, 0, 0, rx=deg(-8)), bevel=0.02)
T.part("waist_belt", "trim").loft([ellipse_ring(0, y, 1.1, 0.62, n=24) for y in (2.15, 2.4)], cap=(False, False),
                                  thickness=-0.05)

T.kit("armour", {
    "helm": {"corinthian": ["helm_corinthian", "helm_crest", "helm_trim"]},
    "chest": {"muscle": ["chest_cuirass", "chest_trim"]},
    "shoulders": {"flaps": ["shoulder_l", "shoulder_l_stud", "shoulder_r", "shoulder_r_stud"]},
    "waist": {"pteruges": ["waist_pteruges", "waist_belt"]},
}, frame="character")


# -- armour set B: Myrmidon --------------------------------------------------------
# Achilles' own guard. An open-faced Attic helm with a tall stilted crest and a
# horsehair tail, a linen linothorax with scale panels and the Gorgon's head on the
# chest, a crimson cloak pinned at one shoulder. The Shield's armour: it reflects
# and covers, where the bronze Hoplite set just soaks.
at = T.part("attic_helm", "body")
at.revolve([(4.6, 0.7), (4.95, 0.72), (5.22, 0.62), (5.42, 0.36), (5.5, 0.0)], segments=24, scale=(1, 1.04))
at.revolve([(4.0, 0.86), (4.25, 0.78), (4.62, 0.72)], segments=16, cap=False, arc=170,
           at=cf(ry=deg(180)))  # flared neck guard behind
at.revolve([(4.7, 0.73), (4.78, 0.82), (4.82, 0.84)], segments=16, cap=False, arc=150)  # brow peak at the front
for sgn in (-1, 1):  # hinged cheek pieces: the face stays open
    at.shell([(-0.2, 0.3), (0.2, 0.3), (0.2, -0.25), (0.05, -0.5), (-0.2, -0.38)], 0.06, bend_x=0.8,
             at=cf(sgn * 0.6, 4.4, -0.32, ry=deg(sgn * 62)), cuts=3)
ct = T.part("attic_trim", "trim")
ct.torus(0.73, 0.035, cf(0, 4.62, 0), segments=24, sides=5)
for sgn in (-1, 1):  # volutes over the ears
    ct.torus(0.12, 0.025, cf(sgn * 0.72, 4.85, 0.05, rz=deg(90)), segments=12, sides=4)
for z in (-0.35, 0.35):  # the stilt that lifts the crest
    ct.cyl(0.42, 0.035, cf(0, 5.62, z * 0.6), segments=6)
ct.box((0.1, 0.06, 1.0), cf(0, 5.84, 0), bevel=0.02)
crest = T.part("attic_crest", "cloth")
for i in range(17):  # tall horsehair crest, front to back
    u = i / 16
    z = -0.62 + 1.24 * u
    hgt = 0.55 + 0.25 * math.sin(math.pi * u)
    crest.box((0.22, hgt, 0.13), cf(0, 5.86 + hgt / 2, z, rx=deg(-10 + 20 * u)), bevel=0.05, segments=2)
crest.sweep([(0, 6.1, 0.66), (0, 5.8, 0.95), (0, 5.1, 1.12), (0, 4.3, 1.08), (0, 3.5, 0.92)], 0.1, sides=8,
            radii=[0.16, 0.15, 0.13, 0.1, 0.04])  # the tail down the back

lino = T.part("lino_body", "linen")
lino.loft([square_ring(0, y, hx, n=32, p=3.0, half_z=hz) for y, hx, hz in
           ((2.05, 1.1, 0.6), (2.6, 1.07, 0.57), (3.3, 1.07, 0.57), (3.95, 1.08, 0.58))], cap=(False, False),
          thickness=-0.04)
sc = T.part("lino_scales", "body")


def _scallop(y, hx, hz, n=48, depth=0.07):
    pts = square_ring(0, y, hx, n=n, p=3.0, half_z=hz)
    for i, v in enumerate(pts):
        v.y -= depth * abs(math.sin(math.pi * i * 12 / n))
    return pts


for y in (2.95, 2.68, 2.41):  # overlapping scale bands on the belly
    sc.loft([_scallop(y - 0.16, 1.11, 0.61), square_ring(0, y + 0.12, 1.09, n=48, p=3.0, half_z=0.59)],
            cap=(False, False), thickness=-0.03)
gor = T.part("lino_gorgon", "trim")
gor.cyl(0.08, 0.26, cf(0, 3.42, -0.64, rx=deg(90)), segments=20)
for i in range(10):  # snake hair around the medallion
    a = 2 * math.pi * i / 10
    gor.sweep([(0.27 * math.cos(a), 3.42 + 0.27 * math.sin(a), -0.67), (0.36 * math.cos(a + 0.25),
               3.42 + 0.36 * math.sin(a + 0.25), -0.66), (0.4 * math.cos(a + 0.6), 3.42 + 0.4 * math.sin(a + 0.6),
                                                          -0.64)], 0.03, sides=4, radii=[0.035, 0.03, 0.012])
gg = T.part("lino_gorgon_glow", "glow")
gg.torus(0.27, 0.025, cf(0, 3.42, -0.69, rx=deg(90)), segments=24, sides=4)
for sgn in (-1, 1):
    gg.ball(0.045, cf(sgn * 0.09, 3.48, -0.73), segments=6, scale=(1.3, 0.8, 0.6))

for side, sgn in (("l", -1), ("r", 1)):
    fl = T.part(f"lino_flap_{side}", "linen")  # the yoke: rises behind, folds over, ties down on the chest
    fl.loft_open([[(sgn * x, y, z) for x in (0.45, 0.75, 1.05)] for y, z in
                  ((3.6, 0.6), (4.05, 0.42), (4.12, 0.0), (4.06, -0.42), (3.7, -0.62), (3.45, -0.62))],
                 thickness=0.05)
    T.part(f"lino_tie_{side}", "trim").cyl(0.05, 0.08, cf(sgn * 0.75, 3.5, -0.67, rx=deg(90)), segments=10)
cl = T.part("chlamys", "cloth")
rows = []
for k, y in enumerate((4.12, 3.5, 2.7, 1.9, 1.3)):
    row = []
    for i in range(11):
        u = i / 10
        a = math.pi * u
        x = (1.2 + 0.08 * k) * math.cos(a)
        z = (0.62 + 0.09 * k) * math.sin(a) + (0.03 * math.sin(5 * a) if k > 1 else 0)
        row.append((x, y - (0.35 * u if k == 4 else 0.0), z))  # the hem falls lower on the left
    rows.append(row)
cl.loft_open(rows, thickness=0.05)
cl.shell([(-0.3, 0.2), (0.3, 0.2), (0.28, -0.9), (-0.25, -1.1)], 0.04, bend_x=1.0,
         at=cf(1.35, 3.95, -0.25, ry=deg(80), rz=deg(-8)), cuts=3)  # the end thrown over the right shoulder
T.part("chlamys_brooch", "gem").ball(0.11, cf(1.0, 4.05, -0.45), segments=10, scale=(1, 1, 0.6))

pt2 = T.part("lino_pteruges", "linen")
for tier, (y0, ln, r, n) in enumerate(((2.08, 0.5, 1.12, 18), (1.85, 0.72, 1.18, 18))):
    for i in range(n):
        a = 2 * math.pi * (i + 0.5 * tier) / n
        pt2.box((0.27, ln, 0.04), cf(r * math.cos(a), y0 - ln / 2, (r - 0.5) * math.sin(a), ry=-a - math.pi / 2)
                @ cf(0, 0, 0, rx=deg(-6 - 4 * tier)), bevel=0.015)
T.part("lino_belt", "trim").loft([square_ring(0, y, 1.12, n=32, p=3.0, half_z=0.62) for y in (2.05, 2.25)],
                                 cap=(False, False), thickness=-0.04)

T.full_set("armour", "myrmidon", {
    "helm": ["attic_helm", "attic_trim", "attic_crest"],
    "chest": ["lino_body", "lino_scales", "lino_gorgon", "lino_gorgon_glow"],
    "shoulders": ["lino_flap_l", "lino_tie_l", "lino_flap_r", "lino_tie_r", "chlamys", "chlamys_brooch"],
    "waist": ["lino_pteruges", "lino_belt"],
}, "Myrmidon")


def _shard(part, at):
    """Mythic orbit shard: a laurel leaf."""
    part.gem(0.07, 0.26, at, sides=4)


T.make_flair(_shard)
