"""Tower 2, Norse: longsword and seax, round plank shields, rune and
world-tree staffs, spangenhelm and fur-and-lamellar armour."""

import math
import random

from common import Tower
from gear import (square_ring, arc_pts, bend, cf, circle, deg, ellipse_ring, inlay, lerp, mirror_x, orient, outline_offset,
                  smooth_profile)

T = Tower("norse", "Norse")
rnd = random.Random(7)

GRIP = 0.85
GY = GRIP / 2
BY = GY + 0.16

# -- swords -----------------------------------------------------------------


def long_spine(t):
    return (0.0, BY + 3.0 * t)


def long_width(t):
    return smooth_profile([(0, 0.21), (0.7, 0.19), (0.9, 0.14), (0.97, 0.06), (1, 0.0)], t)


def long_thick(t):
    return smooth_profile([(0, 0.055), (1, 0.02)], t)


T.part("blade_long", "blade").blade(long_spine, long_width, long_thick, samples=20)
runes = T.part("blade_long_runes", "glow")
inlay(runes, long_spine, long_width, long_thick, 0.04, 0.72, w=0.05)
for i in range(5):  # rune ticks across the fuller
    t = 0.12 + i * 0.12
    y = BY + 3.0 * t
    for zs in (-1, 1):
        runes.box((0.16, 0.025, 0.02), cf(0, y, zs * (long_thick(t) + 0.004), rz=deg(35 if i % 2 else -35)), bevel=0)


def seax_spine(t):
    return (0.0, BY + 2.4 * t)


def seax_width(t):
    return smooth_profile([(0, 0.17), (0.75, 0.2), (0.95, 0.06), (1, 0.0)], t)


def seax_back(t):
    return smooth_profile([(0, 0.08), (0.62, 0.15), (1.0, 0.0)], t)


def seax_thick(t):
    return smooth_profile([(0, 0.06), (0.7, 0.05), (1, 0.015)], t)


T.part("blade_seax", "blade").blade(seax_spine, seax_width, seax_thick, single=True, back=seax_back, samples=20)
inlay(T.part("blade_seax_runes", "glow"), seax_spine, seax_width, seax_thick, 0.05, 0.7, frac=0.35, w=0.04)

g = T.part("guard_bar", "trim")
g.box((1.0, 0.15, 0.26), cf(0, GY + 0.075, 0), bevel=0.05, segments=2)
for s in (-1, 1):
    g.ball(0.11, cf(s * 0.52, GY + 0.075, 0), segments=10, scale=(0.8, 1, 1.1))
T.part("guard_bar_gem", "gem").gem(0.07, 0.16, cf(0, GY + 0.075, -0.14, rx=deg(90)), sides=4)

g = T.part("guard_curved", "trim")
g.sweep([(s * 0.55, GY + 0.08 - 0.22 * (s * 0.55) ** 2 * 2.5, 0) for s in [i / 8 * 2 - 1 for i in range(9)]],
        0.08, sides=8, radii=[0.06, 0.08, 0.09, 0.1, 0.11, 0.1, 0.09, 0.08, 0.06])
for s in (-1, 1):
    g.ball(0.09, cf(s * 0.55, GY - 0.29, 0), segments=8)
T.part("guard_curved_gem", "gem").ball(0.07, cf(0, GY + 0.1, -0.11), segments=8, scale=(1, 1, 0.5))

grip = T.part("grip", "grip")
n = 7
prof = [(-GY, 0.1)]
for i in range(n):
    y = lerp(-GY, GY, (i + 0.5) / n)
    prof += [(y - 0.04, 0.1), (y, 0.12), (y + 0.04, 0.1)]
grip.revolve(prof + [(GY, 0.1)], segments=10, scale=(1, 0.85))

lobes = [(0.0, 0.0)]
for i in range(5):  # five-lobed "cocked hat" pommel, seen from the front
    a0 = 180 - i * 36
    for a in (a0, a0 - 18):
        r = 0.36 if (i % 2 == 0) else 0.3
        lobes.append((math.cos(math.radians(a)) * 0.42, 0.08 + math.sin(math.radians(a)) * r))
lobes = [(-0.42, 0.0)] + lobes[1:] + [(0.42, 0.0)]
p = T.part("pommel_lobed", "trim")
p.plate(lobes, 0.24, at=cf(0, -GY - 0.1, 0, rz=deg(180)), bevel=0.05)
p.box((0.9, 0.1, 0.26), cf(0, -GY - 0.05, 0), bevel=0.04)
T.part("pommel_nut", "trim").ball(0.2, cf(0, -GY - 0.17, 0), segments=14, scale=(1.4, 0.85, 0.7))



def great_spine(t):
    return (0.0, BY + 3.6 * t)


def great_width(t):
    return smooth_profile([(0, 0.26), (0.75, 0.22), (0.94, 0.12), (1, 0.0)], t)


def great_thick(t):
    return smooth_profile([(0, 0.065), (1, 0.022)], t)


T.part("blade_great", "blade").blade(great_spine, great_width, great_thick, samples=20)
inlay(T.part("blade_great_runes", "glow"), great_spine, great_width, great_thick, 0.03, 0.8, w=0.06)


def beard_spine(t):
    return (0.0, BY + 2.6 * t)


def beard_width(t):  # an axe-like beard swelling out near the tip
    return smooth_profile([(0, 0.15), (0.5, 0.16), (0.78, 0.38), (0.9, 0.36), (1, 0.0)], t)


def beard_thick(t):
    return smooth_profile([(0, 0.065), (0.7, 0.05), (1, 0.02)], t)


T.part("blade_bearded", "blade").blade(beard_spine, beard_width, beard_thick, single=True, back=0.07, samples=24)
inlay(T.part("blade_bearded_runes", "glow"), beard_spine, beard_width, beard_thick, 0.08, 0.85, frac=0.35, w=0.04)

# Warrior is Norse's affinity role: a third guard and pommel (4 blades x 3 x 3 = 36 swords).
g = T.part("guard_knot", "trim")
g.torus(0.26, 0.07, cf(0, GY + 0.08, 0, rx=deg(90)), segments=18, sides=6)
for sgn in (-1, 1):
    g.sweep([(sgn * 0.26, GY + 0.08, 0), (sgn * 0.55, GY + 0.16, 0), (sgn * 0.66, GY + 0.34, 0)], 0.06, sides=6,
            radii=[0.08, 0.06, 0.03])
T.part("guard_knot_gem", "gem").ball(0.1, cf(0, GY + 0.08, -0.07), segments=10, scale=(1, 1, 0.5))
hm = T.part("pommel_hammer", "trim")
hm.cyl(0.18, 0.07, cf(0, -GY - 0.08, 0), segments=8)
hm.box((0.5, 0.26, 0.26), cf(0, -GY - 0.3, 0), bevel=0.05, segments=2)
for sgn in (-1, 1):
    hm.box((0.06, 0.3, 0.3), cf(sgn * 0.27, -GY - 0.3, 0), bevel=0.02)

T.kit("sword", {
    "blade": {"long": ["blade_long", "blade_long_runes"], "seax": ["blade_seax", "blade_seax_runes"],
              "great": ["blade_great", "blade_great_runes"], "bearded": ["blade_bearded", "blade_bearded_runes"]},
    "guard": {"bar": ["guard_bar", "guard_bar_gem"], "curved": ["guard_curved", "guard_curved_gem"],
              "knot": ["guard_knot", "guard_knot_gem"]},
    "grip": {"wrap": ["grip"]},
    "pommel": {"lobed": ["pommel_lobed"], "nut": ["pommel_nut"], "hammer": ["pommel_hammer"]},
}, flair=cf(0, 1.0, 0, s=0.75))

# -- shields ------------------------------------------------------------------
BX = BYB = 4.5
SD = 0.14
R = 1.55
disc = circle(R, 36)
T.part("shield_round", "body").shell(disc, SD, bend_x=BX, bend_y=BYB, cuts=10)
T.part("shield_round_rim", "trim").sweep([bend((x, y, 0), BX, BYB) for x, y in circle(R + 0.03, 36)],
                                         0.08, sides=6, closed=True)
planks = T.part("shield_planks", "body")
w = 2 * R / 6
for i in range(6):
    x0 = -R + i * w + 0.015
    x1 = x0 + w - 0.03
    outline = [(x, y) for x, y in circle(R, 48) if x0 <= x <= x1]
    top = sorted([p for p in outline if p[1] > 0], key=lambda p: p[0])
    bot = sorted([p for p in outline if p[1] <= 0], key=lambda p: -p[0])
    ytop0 = math.sqrt(max(R * R - x0 * x0, 0))
    ytop1 = math.sqrt(max(R * R - x1 * x1, 0))
    shape = [(x0, -ytop0), (x0, ytop0)] + top + [(x1, ytop1), (x1, -ytop1)] + bot
    planks.shell(shape, SD, bend_x=BX, bend_y=BYB, cuts=5, bevel=0.02)
T.part("shield_planks_rim", "trim").sweep([bend((x, y, 0), BX, BYB) for x, y in circle(R + 0.03, 36)],
                                          0.09, sides=6, closed=True)
boss = T.part("shield_boss", "trim")
boss.revolve([(0, 0.48), (0.06, 0.48), (0.08, 0.36), (0.22, 0.34), (0.36, 0.24), (0.42, 0.0)], segments=18,
             at=cf(0, 0, -SD / 2 + 0.02, rx=deg(-90)))
h = T.part("shield_handle", "grip")
h.box((0.9, 0.16, 0.12), cf(0, 0, 0.3), bevel=0.03)
for x in (-0.38, 0.38):
    h.box((0.12, 0.16, 0.26), cf(x, 0, 0.18), bevel=0.02)

EZ = -SD / 2 - 0.03
pin = T.part("emblem_pinwheel", "glow")
for k in range(4):
    pts = []
    for i in range(9):
        a = math.radians(k * 90 + i * 9)
        pts.append((math.cos(a) * 0.45, math.sin(a) * 0.45))
    for i in range(9):
        a = math.radians(k * 90 + 80 - i * 9 + 25)
        pts.append((math.cos(a) * (R - 0.1), math.sin(a) * (R - 0.1)))
    pin.shell(pts[::-1], 0.03, bend_x=BX, bend_y=BYB, at=cf(0, 0, EZ), cuts=5, bevel=0.01)
straps = T.part("emblem_straps", "glow")
for a in (45, 135):
    for sgn in (-1, 1):
        ln = [(0.4 * sgn + t * sgn * (R - 0.5), 0) for t in (0, 1)]
        rect = [(ln[0][0], -0.1), (ln[1][0], -0.1), (ln[1][0], 0.1), (ln[0][0], 0.1)]
        c, s_ = math.cos(math.radians(a)), math.sin(math.radians(a))
        rect = [(x * c - y * s_, x * s_ + y * c) for x, y in rect]
        if sgn < 0:
            rect = rect[::-1]
        straps.shell(rect, 0.04, bend_x=BX, bend_y=BYB, at=cf(0, 0, EZ), cuts=6, bevel=0.012)
for i in range(8):
    a = math.radians(45 + i * 90 / 2)
    for r in (0.7, 1.2):
        x, y = math.cos(a) * r, math.sin(a) * r
        straps.ball(0.05, cf(*bend((x, y, EZ - 0.03), BX, BYB)), segments=6)

kite = [(0, -2.0)] + [(1.0 * math.sin(math.pi / 2 * i / 10) ** 0.7, -2.0 + 2.6 * i / 10) for i in range(1, 11)] \
    + arc_pts(0, 0.6, 1.0, 0, 180, 15)[1:-1] + \
    [(-1.0 * math.sin(math.pi / 2 * i / 10) ** 0.7, -2.0 + 2.6 * i / 10) for i in range(10, 0, -1)]
T.part("shield_kite", "body").shell(kite, SD, bend_x=2.2, bend_y=BYB * 2, cuts=10)
T.part("shield_kite_rim", "trim").sweep([bend((x, y, 0), 2.2, BYB * 2) for x, y in outline_offset(kite, 0.02)],
                                        0.07, sides=6, closed=True)

T.kit("shield", {
    "body": {"round": ["shield_round", "shield_round_rim", "shield_boss", "shield_handle"],
             "kite": ["shield_kite", "shield_kite_rim", "shield_boss", "shield_handle"],
             "planks": ["shield_planks", "shield_planks_rim", "shield_boss", "shield_handle"]},
    "emblem": {"pinwheel": ["emblem_pinwheel"], "straps": ["emblem_straps"]},
}, flair=cf(0, 0.0, -0.3, rx=deg(90), s=1.25))

# -- staffs -----------------------------------------------------------------------
TOP = 3.0


def wobble(y0, y1, n, amp, seed):
    r = random.Random(seed)
    return [(amp * math.sin(i * 1.3 + seed) + r.uniform(-amp, amp) * 0.4, lerp(y0, y1, i / (n - 1)),
             amp * math.cos(i * 0.9 + seed) * 0.6) for i in range(n)]


shaft = T.part("staff_shaft", "body")
path = wobble(-2.75, TOP, 14, 0.03, 3)
shaft.sweep(path, 0.085, sides=8, radii=[lerp(0.07, 0.095, i / 13) for i in range(14)])
wr = T.part("staff_wraps", "grip")
for y in (-0.35, 0.35, TOP - 0.25):
    wr.cyl(0.32, 0.105, cf(0, y, 0), segments=10)
T.part("staff_foot", "trim").cyl(0.3, 0.1, cf(0, -2.8, 0), r2=0.04, segments=8)

claws = T.part("mage_claws", "trim")
for k in range(3):
    a = math.radians(k * 120)
    c, s_ = math.cos(a), math.sin(a)
    pts = [(0, TOP, 0), (0.18, TOP + 0.2, 0), (0.3, TOP + 0.55, 0), (0.22, TOP + 0.85, 0), (0.08, TOP + 1.0, 0)]
    claws.sweep([(x * c, y, -x * s_) for x, y, _ in pts], 0.05, sides=6, radii=[0.07, 0.06, 0.05, 0.04, 0.02])
claws.cyl(0.2, 0.11, cf(0, TOP + 0.05, 0), segments=10)
T.part("mage_crystal", "gem").gem(0.2, 0.75, cf(0, TOP + 0.55, 0), sides=6)

stone = [(-0.28, 0.0), (0.28, 0.0), (0.32, 0.55), (0.24, 0.85), (0.0, 0.98), (-0.24, 0.85), (-0.32, 0.55)]
T.part("mage_runestone", "trim").plate(stone, 0.2, at=cf(0, TOP - 0.02, 0), bevel=0.05)
rs = T.part("mage_runestone_runes", "glow")
for x0, y0, x1, y1 in ((0, 0.15, 0, 0.8), (0, 0.6, 0.18, 0.78), (0, 0.6, -0.18, 0.78), (0, 0.38, 0.16, 0.22),
                       (0, 0.38, -0.16, 0.22)):
    ln = math.hypot(x1 - x0, y1 - y0)
    ang = math.atan2(y1 - y0, x1 - x0)
    for zs in (-1, 1):
        rs.box((ln, 0.05, 0.03), cf((x0 + x1) / 2, TOP + (y0 + y1) / 2, zs * 0.105, rz=ang), bevel=0)

tree = T.part("healer_tree", "body")
for k in range(4):
    a = math.radians(k * 90 + 45)
    c, s_ = math.cos(a), math.sin(a)
    pts = [(0.0, TOP - 0.1), (0.12, TOP + 0.15), (0.32, TOP + 0.4), (0.36, TOP + 0.75), (0.2, TOP + 1.0),
           (0.02, TOP + 1.05)]
    tree.sweep([(x * c, y, -x * s_) for x, y in pts], 0.05, sides=6, radii=[0.07, 0.06, 0.05, 0.045, 0.035, 0.02])
T.part("healer_tree_orb", "gem").ball(0.24, cf(0, TOP + 0.62, 0), segments=14)
leaves = T.part("healer_tree_leaves", "glow")
for i in range(10):
    a = rnd.uniform(0, 6.28)
    y = rnd.uniform(TOP + 0.3, TOP + 1.0)
    r = 0.36
    leaves.gem(0.05, 0.16, cf(r * math.cos(a), y, r * math.sin(a), rz=rnd.uniform(-1, 1), rx=rnd.uniform(-1, 1)),
               sides=4)

ant = T.part("healer_antlers", "trim")
for sgn in (-1, 1):
    main = [(0, TOP), (sgn * 0.15, TOP + 0.25), (sgn * 0.4, TOP + 0.5), (sgn * 0.5, TOP + 0.85), (sgn * 0.42, TOP + 1.2)]
    ant.sweep([(x, y, 0) for x, y in main], 0.05, sides=6, radii=[0.07, 0.06, 0.05, 0.04, 0.02])
    for (x, y), ln in zip(main[2:4], (0.3, 0.25)):
        ant.sweep([(x, y, 0), (x - sgn * 0.08, y + ln * 0.6, -0.04), (x - sgn * 0.05, y + ln, -0.06)], 0.035,
                  sides=5, radii=[0.04, 0.03, 0.012])
T.part("healer_antlers_gem", "gem").ball(0.17, cf(0, TOP + 0.35, 0), segments=12)

fr = T.part("mage_frost", "gem")
for k, (ax, az, ln) in enumerate(((0, 0, 0.9), (25, 0, 0.6), (-25, 40, 0.55), (20, 140, 0.5), (-20, 230, 0.6),
                                  (30, 300, 0.45))):
    fr.gem(0.1, ln, cf(0, TOP + 0.15, 0, ry=deg(az)) @ cf(0, 0, 0, rz=deg(ax)) @ cf(0, ln * 0.45, 0), sides=5)
T.part("mage_frost_collar", "trim").revolve([(TOP - 0.1, 0.1), (TOP + 0.1, 0.16), (TOP + 0.18, 0.12)],
                                             segments=10, lobes=(5, 0.15))

cr = T.part("healer_apple_cradle", "trim")
for k in range(3):
    a = math.radians(k * 120)
    c, s_ = math.cos(a), math.sin(a)
    pts = [(0, TOP), (0.15, TOP + 0.15), (0.3, TOP + 0.45), (0.26, TOP + 0.75), (0.12, TOP + 0.9)]
    cr.sweep([(x * c, y, -x * s_) for x, y in pts], 0.04, sides=6, radii=[0.06, 0.05, 0.045, 0.035, 0.015])
ap = T.part("healer_apple", "gem")  # Idunn's golden apple
ap.revolve([(TOP + 0.22, 0.0), (TOP + 0.26, 0.12), (TOP + 0.38, 0.24), (TOP + 0.55, 0.25), (TOP + 0.68, 0.18),
            (TOP + 0.66, 0.05), (TOP + 0.62, 0.0)], segments=14)
ap.cyl(0.12, 0.02, cf(0.02, TOP + 0.72, 0, rz=deg(-15)), segments=5, bevel=0)

T.kit("mage_staff", {
    "shaft": {"ash": ["staff_shaft", "staff_wraps", "staff_foot"]},
    "head": {"claw": ["mage_claws", "mage_crystal"], "runestone": ["mage_runestone", "mage_runestone_runes"],
             "frost": ["mage_frost", "mage_frost_collar"]},
}, flair=cf(0, TOP + 0.55, 0, s=0.75))
T.kit("healer_staff", {
    "shaft": {"ash": ["staff_shaft", "staff_wraps", "staff_foot"]},
    "head": {"worldtree": ["healer_tree", "healer_tree_orb", "healer_tree_leaves"],
             "antlers": ["healer_antlers", "healer_antlers_gem"],
             "apple": ["healer_apple_cradle", "healer_apple"]},
}, flair=cf(0, TOP + 0.6, 0, s=0.8))

# -- armour -----------------------------------------------------------------------
helm = T.part("helm_dome", "blade")
helm.revolve([(4.42, 0.68), (4.85, 0.7), (5.15, 0.6), (5.38, 0.32), (5.52, 0.0)], segments=20, scale=(1, 0.95))
helm.revolve([(3.95, 0.74), (4.2, 0.72), (4.45, 0.69)], segments=18, scale=(1, 0.95), cap=False, arc=230,
             at=cf(ry=deg(180)))  # mail aventail, open at the face
ht = T.part("helm_trim", "trim")
ht.torus(0.71, 0.05, cf(0, 4.46, 0), segments=24, sides=6)
DOME = [(0.68, 4.45), (0.7, 4.85), (0.6, 5.15), (0.32, 5.38), (0.04, 5.51)]
for a in (-90, 0, 90, 180):  # riveted ridge bands following the dome
    c, s_ = math.cos(math.radians(a)), math.sin(math.radians(a))
    ht.sweep([(r * 1.04 * c, y, r * 1.04 * 0.95 * s_) for r, y in DOME], 0.045, sides=6)
ht.box((0.12, 0.55, 0.06), cf(0, 4.2, -0.74), bevel=0.03)  # nasal
for sgn in (-1, 1):
    ht.torus(0.17, 0.035, cf(sgn * 0.26, 4.28, -0.7, rx=deg(90)), segments=14, sides=6, arc=200)
fur = T.part("chest_fur", "fur")
for i in range(26):
    a = 2 * math.pi * i / 26
    fur.ball(0.2 + rnd.uniform(-0.03, 0.04), cf(1.0 * math.cos(a), 3.95 + rnd.uniform(-0.03, 0.05),
                                              0.58 * math.sin(a)), segments=8, scale=(1.2, 0.8, 1.0))
tunic = [ellipse_ring(0, y, rx, rz, n=24) for y, rx, rz in
         ((2.2, 1.08, 0.58), (3.0, 1.07, 0.57), (3.6, 1.08, 0.58), (3.95, 0.72, 0.5))]
T.part("chest_tunic", "cloth").loft(tunic, cap=(False, False), thickness=-0.04)
lam = T.part("chest_lamellar", "blade")
for i, y in enumerate((2.55, 2.85, 3.15, 3.45)):
    rings = [ellipse_ring(0, yy, 1.11 + 0.01 * k, 0.61 + 0.01 * k, n=32,
                          front_push=lambda a: 0.015 * abs(math.sin(8 * a)))
             for k, yy in enumerate((y - 0.13, y + 0.13))]
    lam.loft(rings, cap=(False, False), thickness=-0.03)
for side, sgn in (("l", -1), ("r", 1)):
    sh = T.part(f"shoulder_{side}", "blade")
    for k in range(3):  # three overlapping domed lames capping the shoulder
        sh.revolve([(-0.02, 0.66 - 0.04 * k), (0.12, 0.6 - 0.04 * k), (0.26, 0.42 - 0.04 * k), (0.32, 0.0)],
                   segments=16, scale=(1.0, 0.95), cap=False,
                   at=orient(sgn * (1.5 + 0.1 * k), 3.92 - 0.18 * k, 0, ("Z", -sgn * (14 + 12 * k))))
    sf = T.part(f"shoulder_{side}_fur", "fur")
    for i in range(7):
        sf.ball(0.13, cf(sgn * 1.25, 4.2, -0.45 + i * 0.15), segments=6, scale=(1, 0.8, 1))
belt = [ellipse_ring(0, y, 1.1, 0.6, n=24) for y in (2.0, 2.4)]
T.part("waist_belt", "grip").loft(belt, cap=(False, False), thickness=-0.06)
bk = T.part("waist_buckle", "trim")
bk.torus(0.17, 0.045, cf(0, 2.2, -0.64, rx=deg(90)), segments=14, sides=6)
bk.box((0.04, 0.3, 0.06), cf(0, 2.2, -0.66), bevel=0.01)
tas = T.part("waist_tassets", "blade")
for x in (-0.6, 0.0, 0.6):
    tas.shell([(-0.28, 0), (0.28, 0), (0.3, -0.75), (0, -0.85), (-0.3, -0.75)], 0.05, bend_x=1.5,
              at=cf(x, 2.02, -0.62 - 0.08 * abs(x), ry=deg(-x * 30)), cuts=4)

T.kit("armour", {
    "helm": {"spangen": ["helm_dome", "helm_trim"]},
    "chest": {"lamellar": ["chest_tunic", "chest_lamellar", "chest_fur"]},
    "shoulders": {"plates": ["shoulder_l", "shoulder_l_fur", "shoulder_r", "shoulder_r_fur"]},
    "waist": {"tassets": ["waist_belt", "waist_buckle", "waist_tassets"]},
}, frame="character")


# -- armour set B: Wolfskin (ulfhednar) -------------------------------------------
# A wolf's pelt worn as a hood, its forelegs knotted across the chest, over a mail
# byrnie. Lighter and meaner than the lamellar set: the silhouette is the wolf head
# and the long pelt down the back.
wh = T.part("wolf_hood", "fur")
wh.ball(0.8, cf(0, 4.98, 0.04), segments=20, scale=(0.96, 0.72, 1.0))  # the pelt's skull over the crown
wh.revolve([(3.95, 0.82), (4.25, 0.8), (4.6, 0.8), (4.9, 0.76)], segments=20, cap=False, arc=230,
           at=cf(ry=deg(180)))  # hood sides and nape, open at the face


def _snout_ring(z, y, w, h, n=14):
    return [(w * math.cos(2 * math.pi * i / n), y + h * math.sin(2 * math.pi * i / n) * (0.75 if i > n // 2 else 1.0),
             z) for i in range(n)]


wh.loft([_snout_ring(z, y, w, h) for z, y, w, h in
         ((-0.45, 5.14, 0.42, 0.3), (-0.8, 5.12, 0.33, 0.24), (-1.12, 5.04, 0.23, 0.17), (-1.38, 4.97, 0.13, 0.1))],
        cap=(False, True))
for sgn in (-1, 1):  # tall ears, cupped forward
    wh.shell([(-0.16, 0.0), (0.16, 0.0), (0.02, 0.42), (-0.03, 0.42)], 0.05, bend_x=0.25,
             at=orient(sgn * 0.42, 5.42, 0.05, ("Z", -sgn * 14), ("X", -10)), cuts=3, bevel=0.015)
ruff = T.part("wolf_ruff", "fur")
for i in range(22):  # shaggy ruff where the pelt meets the shoulders
    a = 2 * math.pi * i / 22
    ruff.ball(0.2 + 0.03 * math.sin(5 * a), cf(0.98 * math.cos(a), 4.02 + 0.03 * math.sin(3 * a),
                                                   0.62 * math.sin(a)), segments=6, scale=(1.1, 0.85, 1.0))
fang = T.part("wolf_fangs", "blade")
for sgn in (-1, 1):
    for k, z in enumerate((-1.0, -1.25)):  # upper fangs hang over the brow
        fang.revolve([(0.0, 0.05 - 0.01 * k), (0.24 - 0.07 * k, 0.0)], segments=6,
                     at=cf(sgn * (0.2 - 0.06 * k), 4.92 - 0.03 * k, z, rx=deg(180)))
T.part("wolf_eyes", "glow").ball(0.065, cf(-0.3, 5.24, -0.62), segments=8, scale=(1.3, 0.7, 1)).ball(
    0.065, cf(0.3, 5.24, -0.62), segments=8, scale=(1.3, 0.7, 1))
T.part("wolf_nose", "grip").ball(0.09, cf(0, 5.02, -1.43), segments=8, scale=(1.3, 0.8, 1))

mail = T.part("byrnie_mail", "blade")
mail.loft([ellipse_ring(0, y, rx, rz, n=40, front_push=lambda a: 0.012 * abs(math.sin(20 * a)))
           for y, rx, rz in ((1.55, 1.16, 0.68), (2.0, 1.1, 0.6), (2.8, 1.07, 0.57), (3.6, 1.09, 0.59),
                             (3.96, 0.74, 0.5))], cap=(False, False), thickness=-0.04)
for y in (1.75, 2.1, 2.45, 2.8, 3.15, 3.5):  # rows of rings read as mail at a distance
    mail.sweep(ellipse_ring(0, y, 1.09 + (0.05 if y < 2 else 0.0), 0.6 + (0.05 if y < 2 else 0.0), n=28),
               0.018, sides=4, closed=True)
bracer = T.part("byrnie_bracers", "grip")
for sgn in (-1, 1):  # leather bracers laced over the forearms
    bracer.loft([square_ring(sgn * 1.5, y, 0.545) for y in (2.15, 2.9)], cap=(False, False), thickness=-0.04)
    for y in (2.3, 2.75):
        bracer.sweep(square_ring(sgn * 1.5, y, 0.565), 0.022, sides=4, closed=True)
strap = T.part("byrnie_baldric", "grip")
strap.sweep([(-1.0, 4.0, -0.52), (-0.5, 3.6, -0.66), (0.1, 3.0, -0.68), (0.6, 2.45, -0.64), (1.05, 2.15, -0.56)],
            0.09, sides=4)
strap.sweep([(-1.0, 4.0, 0.52), (-0.4, 3.6, 0.64), (0.2, 3.0, 0.66), (0.7, 2.45, 0.62), (1.05, 2.15, 0.56)], 0.09,
            sides=4)
rune = T.part("byrnie_runes", "glow")
for k, (x, y) in enumerate(((-0.42, 3.53), (-0.13, 3.22), (0.16, 2.9))):  # three rune plaques on the baldric
    rune.plate([(-0.09, -0.12), (0.09, -0.12), (0.09, 0.12), (-0.09, 0.12)], 0.035, at=cf(x, y, -0.74, rz=deg(42)),
               bevel=0.01)
T.part("byrnie_studs", "trim").cyl(0.05, 0.075, cf(-0.42, 3.53, -0.73, rx=deg(90)), segments=8)

cape = T.part("pelt_cape", "fur")
cape_rings = []
for y, half, back, sag in ((4.05, 1.15, 0.62, 0.0), (3.4, 1.25, 0.72, 0.04), (2.4, 1.3, 0.8, 0.1),
                           (1.4, 1.25, 0.88, 0.16), (0.75, 0.95, 0.94, 0.2)):
    ring = []
    for i in range(13):  # an open arc behind the body, from one side to the other
        a = math.pi * i / 12
        ring.append((half * math.cos(a), y + 0.05 * math.sin(7 * a) * (y < 1), back * math.sin(a)))
    cape_rings.append(ring)
cape.loft_open(cape_rings, thickness=0.06)
for sgn in (-1, 1):  # forelegs over the shoulders, knotted on the chest
    cape.sweep([(sgn * 1.45, 4.1, 0.2), (sgn * 1.25, 4.22, -0.2), (sgn * 0.9, 4.0, -0.6), (sgn * 0.35, 3.75, -0.68),
                (sgn * 0.08, 3.68, -0.7)], 0.13, sides=8, radii=[0.17, 0.16, 0.14, 0.12, 0.11])
    cape.ball(0.2, cf(sgn * 1.5, 4.05, 0.0), segments=8, scale=(1.3, 0.9, 1.3))  # pelt bunched on the shoulder
claws = T.part("pelt_claws", "trim")
claws.ball(0.12, cf(0, 3.68, -0.74), segments=8)  # the knot
for sgn in (-1, 1):
    for k in range(3):
        claws.revolve([(0.0, 0.03), (0.16, 0.0)], segments=5,
                      at=orient(sgn * (0.2 + 0.07 * k), 3.55 - 0.02 * k, -0.73, ("Z", 180 + sgn * (10 + 12 * k))))

wb = T.part("wolf_belt", "grip")
wb.loft([ellipse_ring(0, y, 1.12, 0.62, n=24) for y in (2.0, 2.42)], cap=(False, False), thickness=-0.06)
for i in range(9):  # leather strips over the mail skirt
    a = -math.pi / 2 + (i - 4) * 0.3
    wb.shell([(-0.11, 0), (0.11, 0), (0.1, -0.62), (0, -0.7), (-0.1, -0.62)], 0.04, bend_x=1.4,
             at=cf(1.16 * math.cos(a), 2.02, 0.66 * math.sin(a) - 0.02, ry=-a - math.pi / 2), cuts=3, bevel=0.01)
wbk = T.part("wolf_buckle", "trim")
wbk.cyl(0.08, 0.24, cf(0, 2.21, -0.66, rx=deg(90)), segments=18)
wbk.torus(0.26, 0.035, cf(0, 2.21, -0.7, rx=deg(90)), segments=18, sides=5)
T.part("wolf_buckle_gem", "gem").ball(0.08, cf(0, 2.21, -0.74), segments=8, scale=(1, 1, 0.6))

T.full_set("armour", "wolfskin", {
    "helm": ["wolf_hood", "wolf_ruff", "wolf_fangs", "wolf_eyes", "wolf_nose"],
    "chest": ["byrnie_mail", "byrnie_bracers", "byrnie_baldric", "byrnie_runes", "byrnie_studs"],
    "shoulders": ["pelt_cape", "pelt_claws"],
    "waist": ["wolf_belt", "wolf_buckle", "wolf_buckle_gem"],
}, "Wolfskin")


def _shard(part, at):
    """Mythic orbit shard: a little rune stone."""
    part.box((0.14, 0.2, 0.05), at, bevel=0.03)


T.make_flair(_shard)
