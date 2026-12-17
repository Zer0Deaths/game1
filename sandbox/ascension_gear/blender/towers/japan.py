"""Tower 4, Japan: katana and tsurugi, lacquered tate shields, magatama,
lantern, shakujo and gohei staffs, kabuto and laced-lame armour."""

import math

from mathutils import Vector

from common import Tower
from gear import (square_ring, arc_pts, bend, cf, circle, deg, ellipse_ring, inlay, lerp, mirror_x, orient,
                  smooth_profile)

T = Tower("japan", "Japan")

GRIP = 1.3          # two-handed tsuka
GY = GRIP / 2
BY = GY + 0.12      # tsuba + habaki

# -- swords -----------------------------------------------------------------
KL = 3.2


def katana_spine(t):
    return (0.22 * t * t, BY + KL * t)


def katana_width(t):
    return smooth_profile([(0, 0.15), (0.85, 0.13), (0.93, 0.12), (1, 0.0)], t)


def katana_thick(t):
    return smooth_profile([(0, 0.05), (1, 0.02)], t)


T.part("blade_katana", "blade").blade(katana_spine, katana_width, katana_thick, single=True, back=0.04, samples=28)
inlay(T.part("blade_katana_hamon", "glow"), katana_spine, katana_width, katana_thick, 0.03, 0.88, frac=0.55,
      w=0.03, lift=0.006)


def tsurugi_spine(t):
    return (0.0, BY + 2.9 * t)


def tsurugi_width(t):
    return smooth_profile([(0, 0.16), (0.85, 0.17), (1, 0.0)], t)


def tsurugi_thick(t):
    return smooth_profile([(0, 0.06), (1, 0.02)], t)


T.part("blade_tsurugi", "blade").blade(tsurugi_spine, tsurugi_width, tsurugi_thick, samples=16)
inlay(T.part("blade_tsurugi_inlay", "glow"), tsurugi_spine, tsurugi_width, tsurugi_thick, 0.03, 0.82, w=0.04)

mokko = []
for k in range(4):  # four-lobed mokko tsuba, seen from above (XZ plane)
    c = math.radians(45 + k * 90)
    cx, cz = 0.2 * math.cos(c), 0.2 * math.sin(c)
    mokko += arc_pts(cx, cz, 0.24, math.degrees(c) - 75, math.degrees(c) + 75, 8)
g = T.part("guard_mokko", "trim")
g.plate(mokko, 0.07, at=cf(0, GY + 0.04, 0, rx=deg(90)), bevel=0.02)
g.box((0.16, 0.12, 0.12), cf(0, GY + 0.12, 0), bevel=0.02)  # habaki
T.part("guard_mokko_gem", "glow").torus(0.32, 0.02, cf(0, GY + 0.04, 0), segments=24, sides=4)

g = T.part("guard_round", "trim")
g.cyl(0.07, 0.36, cf(0, GY + 0.04, 0), segments=28)
g.torus(0.36, 0.035, cf(0, GY + 0.04, 0), segments=28, sides=6)
g.box((0.16, 0.12, 0.12), cf(0, GY + 0.12, 0), bevel=0.02)
T.part("guard_round_gem", "gem").ball(0.05, cf(0.2, GY + 0.08, -0.15), segments=6)

grip = T.part("grip", "grip")
grip.revolve([(-GY, 0.0), (-GY, 0.11), (GY, 0.12), (GY, 0.0)], segments=10, scale=(1, 0.75))
for sgn in (-1, 1):  # crossing ito wrap
    pts = []
    for i in range(41):
        t = i / 40
        a = sgn * t * 2 * math.pi * 6
        pts.append((0.122 * math.cos(a), lerp(-GY + 0.05, GY - 0.05, t), 0.095 * math.sin(a)))
    grip.sweep(pts, 0.02, sides=4)
T.part("pommel_kashira", "trim").revolve([(-GY + 0.04, 0.12), (-GY - 0.05, 0.13), (-GY - 0.1, 0.1),
                                          (-GY - 0.12, 0.0)], segments=12, scale=(1, 0.78))
p = T.part("pommel_tassel", "trim")
p.revolve([(-GY + 0.04, 0.12), (-GY - 0.05, 0.12), (-GY - 0.08, 0.0)], segments=12, scale=(1, 0.78))
p.torus(0.07, 0.025, cf(0, -GY - 0.12, 0, rx=deg(90)), segments=10, sides=5)
T.part("pommel_tassel_cord", "cloth").sweep([(0, -GY - 0.18, 0), (0.05, -GY - 0.4, -0.02), (0.02, -GY - 0.62, 0.02),
                                            (0.08, -GY - 0.78, 0)], 0.04, sides=6, radii=[0.03, 0.04, 0.05, 0.07])



def nodachi_spine(t):
    return (0.3 * t * t, BY + 4.1 * t)


def nodachi_width(t):
    return smooth_profile([(0, 0.17), (0.88, 0.14), (0.94, 0.13), (1, 0.0)], t)


T.part("blade_nodachi", "blade").blade(nodachi_spine, nodachi_width, katana_thick, single=True, back=0.045,
                                       samples=32)
inlay(T.part("blade_nodachi_hamon", "glow"), nodachi_spine, nodachi_width, katana_thick, 0.03, 0.9, frac=0.55,
      w=0.03, lift=0.006)


def chokuto_spine(t):
    return (0.0, BY + 2.9 * t)


def chokuto_width(t):  # straight single edge with an angled kissaki
    return smooth_profile([(0, 0.17), (0.9, 0.17), (1, 0.0)], t)


T.part("blade_chokuto", "blade").blade(chokuto_spine, chokuto_width, tsurugi_thick, single=True, back=0.045,
                                       samples=14)
inlay(T.part("blade_chokuto_hamon", "glow"), chokuto_spine, chokuto_width, tsurugi_thick, 0.03, 0.88, frac=0.55,
      w=0.03, lift=0.006)

T.kit("sword", {
    "blade": {"katana": ["blade_katana", "blade_katana_hamon"], "tsurugi": ["blade_tsurugi", "blade_tsurugi_inlay"],
              "nodachi": ["blade_nodachi", "blade_nodachi_hamon"], "chokuto": ["blade_chokuto", "blade_chokuto_hamon"]},
    "guard": {"mokko": ["guard_mokko", "guard_mokko_gem"], "round": ["guard_round", "guard_round_gem"]},
    "grip": {"ito": ["grip"]},
    "pommel": {"kashira": ["pommel_kashira"], "tassel": ["pommel_tassel", "pommel_tassel_cord"]},
}, flair=cf(0, 1.1, 0, s=0.65))

# -- shields ------------------------------------------------------------------------
SD = 0.15
B = 6.0
tate = [(-1.0, -1.6), (1.0, -1.6), (1.05, 1.5), (0.0, 1.62), (-1.05, 1.5)]
body = T.part("shield_tate", "body")
for i in range(4):  # four lacquered planks
    x0 = -1.05 + i * 0.525 + 0.012
    x1 = x0 + 0.5
    top0 = 1.5 + 0.12 * (1 - abs(x0) / 1.05)
    top1 = 1.5 + 0.12 * (1 - abs(x1) / 1.05)
    body.shell([(x0, -1.6), (x1, -1.6), (x1, top1), (x0, top0)], SD, bend_x=B, cuts=4, bevel=0.025)
rim = T.part("shield_tate_rim", "trim")
for y in (-1.3, 1.25):
    rim.shell([(-1.1, -0.07), (1.1, -0.07), (1.1, 0.07), (-1.1, 0.07)], 0.05, bend_x=B, at=cf(0, y, -SD / 2 - 0.02),
              cuts=8)
for x in (-1.08, 1.08):
    rim.box((0.08, 3.1, 0.2), cf(x, -0.05, x * x / (2 * B)), bevel=0.03)

lames = T.part("shield_lames", "body")
for i in range(7):
    y = -1.45 + i * 0.45
    lames.shell([(-1.0, -0.26), (1.0, -0.26), (1.0, 0.26), (-1.0, 0.26)], 0.08, bend_x=3.0,
                at=cf(0, y, 0.03 * (i % 2), rx=deg(-6)), cuts=6, bevel=0.03)
lace = T.part("shield_lames_lace", "cloth")
for x in (-0.7, -0.25, 0.25, 0.7):
    lace.sweep([bend((x, y, -0.08), 3.0) for y in (-1.65, -0.6, 0.4, 1.45)], 0.035, sides=4)
h = T.part("shield_handle", "grip")
h.box((0.18, 0.9, 0.12), cf(0, 0, 0.34), bevel=0.03)
for y in (-0.38, 0.38):
    h.box((0.18, 0.12, 0.3), cf(0, y, 0.2), bevel=0.02)

EZ = -SD / 2 - 0.05
tomoe = T.part("emblem_tomoe", "glow")
for k in range(3):  # three-comma mon
    a0 = math.radians(k * 120)
    head = [(0.18 * math.cos(a), 0.18 * math.sin(a)) for a in [2 * math.pi * i / 12 for i in range(12)]]
    pts = []
    for i in range(10):  # tail sweeping round
        t = i / 9
        a = a0 + t * 2.2
        r = lerp(0.36, 0.62, t)
        pts.append((r * math.cos(a), r * math.sin(a)))
    cx, cy = 0.36 * math.cos(a0), 0.36 * math.sin(a0)
    tomoe.shell([(cx + x, cy + y) for x, y in head], 0.05, bend_x=B, at=cf(0, 0.2, EZ), cuts=3, bevel=0.015)
    tomoe.sweep([bend((x, y + 0.2, EZ), B) for x, y in pts], 0.06, sides=6,
                radii=[lerp(0.15, 0.015, i / 9) for i in range(10)])
tomoe.sweep([bend((0.75 * math.cos(a), 0.75 * math.sin(a) + 0.2, EZ), B) for a in
             [2 * math.pi * i / 36 for i in range(36)]], 0.04, sides=5, closed=True)

hexmon = T.part("emblem_kikko", "glow")
hexr = [(0.62 * math.cos(math.radians(30 + 60 * i)), 0.62 * math.sin(math.radians(30 + 60 * i)) + 0.2)
        for i in range(6)]
hexmon.sweep([bend((x, y, EZ), B) for x, y in hexr], 0.06, sides=5, closed=True)
for k in range(3):
    a = math.radians(90 + k * 120)
    petal = [(0, 0), (0.15, 0.12), (0.12, 0.34), (0, 0.42), (-0.12, 0.34), (-0.15, 0.12)]
    c, s_ = math.cos(a - math.pi / 2), math.sin(a - math.pi / 2)
    hexmon.shell([(x * c - y * s_, x * s_ + y * c + 0.2) for x, y in petal], 0.05, bend_x=B, at=cf(0, 0, EZ),
                 cuts=2, bevel=0.012)
T.part("emblem_kikko_gem", "gem").ball(0.09, cf(0, 0.2, EZ - 0.04), segments=8)

T.part("shield_maru", "body").shell(circle(1.45, 36), SD, bend_x=B, bend_y=B, cuts=10)
mr = T.part("shield_maru_rim", "trim")
mr.sweep([bend((x, y, 0), B, B) for x, y in circle(1.49, 36)], 0.09, sides=6, closed=True)
for i in range(8):  # studs around the rim
    a = 2 * math.pi * i / 8 + 0.2
    mr.ball(0.07, cf(*bend((1.25 * math.cos(a), 1.25 * math.sin(a), -SD / 2 - 0.02), B, B)), segments=6)

T.kit("shield", {
    "body": {"tate": ["shield_tate", "shield_tate_rim", "shield_handle"],
             "maru": ["shield_maru", "shield_maru_rim", "shield_handle"],
             "lames": ["shield_lames", "shield_lames_lace", "shield_handle"]},
    "emblem": {"tomoe": ["emblem_tomoe"], "kikko": ["emblem_kikko", "emblem_kikko_gem"]},
}, flair=cf(0, 0.2, -0.3, rx=deg(90), s=1.3))

# -- staffs ---------------------------------------------------------------------------
TOP = 3.0
shaft = T.part("staff_shaft", "body")
shaft.revolve([(-2.7, 0.0), (-2.7, 0.07)] + [(y, 0.075 + (0.012 if k % 2 else 0)) for k, y in
                                             enumerate([lerp(-2.6, TOP - 0.1, i / 9) for i in range(10)])]
              + [(TOP, 0.07), (TOP, 0.0)], segments=10)  # lacquered bamboo
fit = T.part("staff_fittings", "trim")
fit.cyl(0.25, 0.1, cf(0, TOP - 0.1, 0), segments=10)
fit.cyl(0.3, 0.09, cf(0, -2.7, 0), r2=0.06, segments=10)

mag = T.part("mage_magatama", "glow")
for k in range(3):
    a = math.radians(k * 120)
    pos = Vector((0.42 * math.cos(a), TOP + 0.7, 0.42 * math.sin(a)))
    jewel = [(0.1 * math.cos(t), 0.1 * math.sin(t)) for t in [2 * math.pi * i / 10 for i in range(10)]]
    mag.ball(0.11, cf(*pos), segments=10)
    tail = [pos + Vector((0.11 * math.cos(a + 1.6 + u * 1.4), -0.05 - u * 0.12, 0.11 * math.sin(a + 1.6 + u * 1.4)))
            for u in (0, 0.5, 1)]
    mag.sweep([tuple(v) for v in tail], 0.07, sides=6, radii=[0.08, 0.05, 0.015])
mo = T.part("mage_magatama_frame", "trim")
mo.torus(0.42, 0.025, cf(0, TOP + 0.7, 0), segments=24, sides=5)
for k in range(3):
    a = math.radians(k * 120 + 60)
    mo.sweep([(0, TOP, 0), (0.25 * math.cos(a), TOP + 0.35, 0.25 * math.sin(a)),
              (0.42 * math.cos(a), TOP + 0.7, 0.42 * math.sin(a))], 0.025, sides=4)
T.part("mage_magatama_orb", "gem").ball(0.18, cf(0, TOP + 0.7, 0), segments=14)

lan = T.part("mage_lantern", "trim")
lan.revolve([(TOP - 0.02, 0.09), (TOP + 0.1, 0.12), (TOP + 0.18, 0.3), (TOP + 0.24, 0.3)], segments=6)
lan.revolve([(TOP + 0.62, 0.32), (TOP + 0.7, 0.42), (TOP + 0.85, 0.2), (TOP + 1.0, 0.06), (TOP + 1.1, 0.0)],
            segments=6)  # roof
for k in range(6):
    a = math.radians(30 + k * 60)
    lan.box((0.05, 0.42, 0.05), cf(0.27 * math.cos(a), TOP + 0.44, 0.27 * math.sin(a)), bevel=0.01)
T.part("mage_lantern_light", "gem").revolve([(TOP + 0.24, 0.22), (TOP + 0.64, 0.22)], segments=6)

shak = T.part("healer_shakujo", "trim")
shak.sweep([(0.32 * math.sin(a), TOP + 0.55 + 0.5 * (1 - math.cos(a)) * 0.9 - 0.2, 0) for a in
            [lerp(-math.pi * 0.95, math.pi * 0.95, i / 24) for i in range(25)]], 0.045, sides=6)
shak.cyl(0.4, 0.05, cf(0, TOP + 0.55, 0), segments=8)
shak.gem(0.07, 0.3, cf(0, TOP + 1.38, 0), sides=6)
for k, y in enumerate((TOP + 0.55, TOP + 0.85, TOP + 1.1)):
    for sgn in (-1, 1):
        shak.torus(0.1, 0.02, cf(sgn * (0.31 - 0.03 * k), y - 0.14, 0, rx=deg(90), rz=deg(sgn * 10)), segments=12,
                   sides=4)
T.part("healer_shakujo_gem", "gem").ball(0.13, cf(0, TOP + 0.95, 0), segments=10)

gohei = T.part("healer_gohei", "cloth")
for sgn in (-1, 1):  # zigzag shide streamers
    zig = [(sgn * 0.08, TOP + 0.3), (sgn * 0.28, TOP + 0.3), (sgn * 0.28, TOP + 0.05), (sgn * 0.42, TOP + 0.05),
           (sgn * 0.42, TOP - 0.25), (sgn * 0.56, TOP - 0.25), (sgn * 0.56, TOP - 0.6), (sgn * 0.44, TOP - 0.6),
           (sgn * 0.44, TOP - 0.38), (sgn * 0.3, TOP - 0.38), (sgn * 0.3, TOP - 0.08), (sgn * 0.16, TOP - 0.08),
           (sgn * 0.16, TOP + 0.18), (sgn * 0.08, TOP + 0.18)]
    gohei.plate(zig if sgn > 0 else zig[::-1], 0.03, bevel=0.008)
gh = T.part("healer_gohei_top", "trim")
gh.cyl(0.5, 0.07, cf(0, TOP + 0.4, 0), segments=8)
gh.gem(0.08, 0.3, cf(0, TOP + 0.8, 0), sides=4)
T.part("healer_gohei_gem", "gem").ball(0.12, cf(0, TOP + 0.38, -0.06), segments=10)

# Mage is Japan's affinity role: two extra heads.
kb = T.part("mage_kitsune_branch", "trim")
kb.sweep([(0, TOP - 0.1, 0), (0.1, TOP + 0.3, 0), (0.05, TOP + 0.7, 0), (-0.25, TOP + 1.0, 0), (-0.5, TOP + 0.95, 0)],
         0.05, sides=6, radii=[0.07, 0.06, 0.05, 0.04, 0.02])
for (x, y), ln in (((0.08, TOP + 0.45), 0.3), ((-0.12, TOP + 0.88), 0.28)):
    kb.sweep([(x, y, 0), (x + 0.2, y + ln * 0.7, 0.02), (x + 0.3, y + ln, 0)], 0.03, sides=5, radii=[0.035, 0.025, 0.01])
kf = T.part("mage_kitsune_fire", "gem")  # three fox-fire wisps hanging off the branch
for x, y in ((0.38, TOP + 0.6), (-0.5, TOP + 0.75), (0.2, TOP + 1.25)):
    kf.revolve([(y - 0.15, 0.0), (y - 0.1, 0.11), (y + 0.02, 0.13), (y + 0.15, 0.08), (y + 0.3, 0.0)],
               segments=10, lobes=(4, 0.2), at=cf(x, 0, 0))
fan = T.part("mage_gunbai", "trim")
gourd = [(0.0, 0.0), (0.14, 0.04), (0.42, 0.2), (0.52, 0.48), (0.46, 0.8), (0.26, 1.02), (0.0, 1.08)]
fan.plate(mirror_x(gourd[::-1]), 0.06, at=cf(0, TOP + 0.05, 0), bevel=0.02)
T.part("mage_gunbai_mon", "glow").torus(0.22, 0.035, cf(0, TOP + 0.62, -0.05, rx=deg(90)), segments=20, sides=5)
T.part("mage_gunbai_gem", "gem").ball(0.11, cf(0, TOP + 0.62, -0.05), segments=10, scale=(1, 1, 0.5))

T.kit("mage_staff", {
    "shaft": {"bamboo": ["staff_shaft", "staff_fittings"]},
    "head": {"magatama": ["mage_magatama", "mage_magatama_frame", "mage_magatama_orb"],
             "lantern": ["mage_lantern", "mage_lantern_light"],
             "kitsune": ["mage_kitsune_branch", "mage_kitsune_fire"],
             "gunbai": ["mage_gunbai", "mage_gunbai_mon", "mage_gunbai_gem"]},
}, flair=cf(0, TOP + 0.7, 0, s=0.85))
sz = T.part("healer_suzu", "trim")  # kagura bell tree
for y, r in ((TOP + 0.2, 0.34), (TOP + 0.55, 0.26), (TOP + 0.85, 0.18)):
    sz.torus(r, 0.025, cf(0, y, 0), segments=18, sides=4)
sz.cyl(1.15, 0.05, cf(0, TOP + 0.55, 0), segments=8)
sz.gem(0.06, 0.24, cf(0, TOP + 1.2, 0), sides=4)
bells = T.part("healer_suzu_bells", "gem")
for y, r, n in ((TOP + 0.2, 0.34, 7), (TOP + 0.55, 0.26, 5), (TOP + 0.85, 0.18, 3)):
    for i in range(n):
        a = 2 * math.pi * i / n
        bells.ball(0.065, cf(r * math.cos(a), y - 0.07, r * math.sin(a)), segments=8)

T.kit("healer_staff", {
    "shaft": {"bamboo": ["staff_shaft", "staff_fittings"]},
    "head": {"shakujo": ["healer_shakujo", "healer_shakujo_gem"],
             "gohei": ["healer_gohei", "healer_gohei_top", "healer_gohei_gem"],
             "suzu": ["healer_suzu", "healer_suzu_bells"]},
}, flair=cf(0, TOP + 0.7, 0, s=0.8))

# -- armour ----------------------------------------------------------------------------
kab = T.part("helm_kabuto", "body")
kab.revolve([(4.55, 0.7), (4.95, 0.72), (5.2, 0.6), (5.38, 0.32), (5.45, 0.0)], segments=32, lobes=(16, 0.025))
for k in range(4):  # shikoro: flared neck guard, open at the face
    y = 4.5 - k * 0.18
    r = 0.76 + k * 0.1
    kab.revolve([(y - 0.16, r + 0.08), (y, r)], segments=16, cap=False, arc=250, at=cf(ry=deg(180)))
for sgn in (-1, 1):  # fukigaeshi turnbacks
    kab.shell([(-0.18, -0.2), (0.18, -0.2), (0.2, 0.2), (-0.2, 0.22)], 0.05, bend_x=0.6,
              at=cf(sgn * 0.76, 4.45, -0.45, ry=deg(sgn * 55)), cuts=3)
kt = T.part("helm_kuwagata", "trim")
for sgn in (-1, 1):
    kt.sweep([(sgn * 0.06, 4.95, -0.76), (sgn * 0.28, 5.25, -0.82), (sgn * 0.45, 5.7, -0.8), (sgn * 0.42, 6.05, -0.74)],
             0.05, sides=6, radii=[0.07, 0.06, 0.045, 0.015])
kt.torus(0.73, 0.04, cf(0, 4.62, 0, ry=deg(35)), segments=24, sides=5, arc=290)
T.part("helm_crest_gem", "gem").ball(0.11, cf(0, 4.95, -0.78), segments=10, scale=(1, 1, 0.6))

do = T.part("chest_do", "body")
for i, y in enumerate((2.35, 2.62, 2.89, 3.16, 3.43, 3.7)):
    rings = [ellipse_ring(0, yy, 1.1 + 0.012 * i, 0.62 + 0.012 * i, n=28) for yy in (y - 0.12, y + 0.14)]
    do.loft(rings, cap=(False, False), thickness=-0.04)
do.loft([ellipse_ring(0, 3.82, 1.1, 0.62, n=28), ellipse_ring(0, 4.0, 0.72, 0.5, n=28)], cap=(False, False),
        thickness=-0.04)
lace = T.part("chest_lacing", "cloth")
for k in range(-3, 4):
    a = -math.pi / 2 + k * 0.32
    lace.sweep([(1.18 * math.cos(a), y, 0.7 * math.sin(a)) for y in (2.25, 3.0, 3.8)], 0.03, sides=4)
for side, sgn in (("l", -1), ("r", 1)):
    sode = T.part(f"shoulder_{side}", "body")
    for k in range(4):
        sode.shell([(-0.5, -0.12), (0.5, -0.12), (0.5, 0.12), (-0.5, 0.12)], 0.06, bend_x=1.2,
                   at=orient(sgn * (1.62 + 0.04 * k), 4.0 - 0.26 * k, 0, ("Y", sgn * 90), ("Z", -sgn * 12)),
                   cuts=4, bevel=0.02)
    T.part(f"shoulder_{side}_cord", "cloth").sweep(
        [(sgn * (1.6 + 0.04 * k), 4.15 - 0.26 * k, -0.42) for k in range(4)], 0.035, sides=4)
ks = T.part("waist_kusazuri", "body")
for k in range(5):
    a = -math.pi / 2 + (k - 2) * 0.62
    for j in range(3):
        ks.shell([(-0.34, -0.11), (0.34, -0.11), (0.36, 0.11), (-0.36, 0.11)], 0.05, bend_x=1.3,
                 at=cf((1.12 + 0.05 * j) * math.cos(a), 2.05 - 0.27 * j, (0.64 + 0.05 * j) * math.sin(a),
                       ry=-a - math.pi / 2), cuts=3, bevel=0.02)
T.part("waist_obi", "cloth").loft([ellipse_ring(0, y, 1.1, 0.62, n=24) for y in (2.08, 2.3)], cap=(False, False),
                                  thickness=-0.05)

T.kit("armour", {
    "helm": {"kabuto": ["helm_kabuto", "helm_kuwagata", "helm_crest_gem"]},
    "chest": {"do": ["chest_do", "chest_lacing"]},
    "shoulders": {"sode": ["shoulder_l", "shoulder_l_cord", "shoulder_r", "shoulder_r_cord"]},
    "waist": {"kusazuri": ["waist_kusazuri", "waist_obi"]},
}, frame="character")


# -- armour set B: Onmyoji ---------------------------------------------------------
# The court diviner's robes, not armour: a tall lacquered eboshi with a fox mask
# pushed to the side of the head, a pale kariginu with huge hanging sleeves and the
# five-point seal on the chest, puffed sashinuki trousers and paper charms. The
# Mage's set: bigger spells, less health.
eb = T.part("eboshi", "ebony")
eb.loft([[(v.x, v.y, v.z + dz) for v in square_ring(0, y, hx, n=24, p=3.0, half_z=hz)] for y, hx, hz, dz in
         ((5.05, 0.66, 0.66, 0.0), (5.4, 0.56, 0.64, 0.04), (5.85, 0.44, 0.6, 0.16), (6.2, 0.36, 0.5, 0.3),
          (6.32, 0.24, 0.36, 0.36))], cap=(False, True), thickness=-0.03)
eb.loft([square_ring(0, y, 0.64, n=24, p=3.0) for y in (4.92, 5.12)], cap=(False, False), thickness=-0.03)
ebc = T.part("eboshi_cord", "linen")
for sgn in (-1, 1):  # chin cord
    ebc.sweep([(sgn * 0.6, 5.0, 0.0), (sgn * 0.62, 4.5, -0.1), (sgn * 0.45, 4.08, -0.3), (0, 4.0, -0.55)], 0.02,
              sides=4)
km = T.part("kitsune_mask", "linen")  # the fox mask pushed up onto the side of the head
MASK = orient(0.6, 4.98, -0.42, ("Y", 52), ("Z", -12), s=1.25)
km.shell([(-0.26, 0.24), (0.26, 0.24), (0.3, -0.05), (0.12, -0.3), (-0.12, -0.3), (-0.3, -0.05)], 0.05,
         bend_x=0.5, bend_y=0.8, at=MASK, cuts=4)
km.revolve([(0.0, 0.14), (0.22, 0.07), (0.34, 0.0)], segments=8, scale=(1.0, 0.8),
           at=MASK @ orient(0, -0.08, -0.05, ("X", -90)))  # muzzle
for sgn in (-1, 1):
    km.shell([(-0.09, 0.0), (0.09, 0.0), (0.0, 0.26)], 0.04, at=MASK @ orient(sgn * 0.18, 0.22, 0.03, ("Z", -sgn * 12)),
             cuts=2, bevel=0.01)
kmk = T.part("kitsune_marks", "trim")
for sgn in (-1, 1):
    kmk.sweep([tuple(MASK @ Vector((sgn * x, y, -0.065))) for x, y in ((0.06, 0.18), (0.14, 0.1), (0.24, 0.12))],
              0.016, sides=4)
T.part("kitsune_eyes", "glow").ball(0.035, MASK @ cf(-0.11, 0.04, -0.07), segments=6, scale=(1.6, 0.6, 0.6)).ball(
    0.035, MASK @ cf(0.11, 0.04, -0.07), segments=6, scale=(1.6, 0.6, 0.6))

robe = T.part("kariginu", "linen")
robe.loft([square_ring(0, y, hx, n=32, p=3.0, half_z=hz) for y, hx, hz in
           ((1.2, 1.24, 0.74), (1.8, 1.16, 0.66), (2.6, 1.08, 0.58), (3.4, 1.08, 0.58), (3.95, 1.07, 0.57))],
          cap=(False, False), thickness=-0.04)
robe.torus(0.62, 0.09, cf(0, 4.0, 0), segments=24, sides=6)  # the high round collar
robe.box((0.5, 1.5, 0.04), cf(-0.2, 1.95, -0.74, ry=deg(4)), bevel=0.01)  # front panel overlap
seal = T.part("seiman_seal", "glow")
SC = (0, 3.35, -0.62)
pts = [(SC[0] + 0.24 * math.cos(math.pi / 2 + 4 * math.pi * k / 5), SC[1] + 0.24 * math.sin(math.pi / 2 + 4 * math.pi * k / 5),
        SC[2] - 0.02) for k in range(6)]
seal.sweep(pts, 0.018, sides=4)
seal.torus(0.27, 0.018, cf(*SC, rx=deg(90)), segments=24, sides=4)
for side, sgn in (("l", -1), ("r", 1)):
    sl = T.part(f"sleeve_{side}", "linen")
    sl.loft([[(v.x, v.y - (0.25 * max(0.0, -((v.z) / hz))) * (y < 3) , v.z) for v in
              square_ring(sgn * 1.52, y, hx, n=24, p=3.0, half_z=hz)] for y, hx, hz in
             ((4.05, 0.58, 0.58), (3.4, 0.62, 0.72), (2.6, 0.64, 0.88), (1.85, 0.6, 0.92))], cap=(False, False),
            thickness=-0.03)
    T.part(f"sleeve_{side}_cord", "trim").sweep(
        [tuple(v) for v in square_ring(sgn * 1.52, 1.9, 0.63, n=24, p=3.0, half_z=0.95)], 0.025, sides=4, closed=True)
ofu = T.part("ofuda", "linen")
og = T.part("ofuda_ink", "glow")
for k, (x, ang) in enumerate(((-0.7, 8), (-0.45, -4), (0.62, -8))):  # paper charms tucked in the sash
    ofu.box((0.16, 0.62, 0.012), cf(x, 1.85, -0.72 - 0.01 * k, rz=deg(ang)), bevel=0.003)
    for j in range(3):
        og.box((0.07, 0.035, 0.006), cf(x + math.sin(deg(-ang)) * (0.17 - 0.14 * j), 1.85 + 0.17 - 0.14 * j,
                                        -0.735 - 0.01 * k, rz=deg(ang)), bevel=0.0)
hk = T.part("sashinuki", "cloth")
for sgn in (-1, 1):  # puffed trousers, gathered at the ankle
    hk.loft([square_ring(sgn * 0.5, y, hx, n=20, p=2.6) for y, hx in
             ((2.0, 0.56), (1.5, 0.66), (0.85, 0.68), (0.35, 0.58), (0.18, 0.52))], cap=(False, False), thickness=-0.03)
sash = T.part("onmyoji_sash", "trim")
sash.loft([square_ring(0, y, 1.1, n=32, p=3.0, half_z=0.6) for y in (2.08, 2.28)], cap=(False, False), thickness=-0.04)
sash.sweep([(0.35, 2.18, -0.64), (0.42, 1.8, -0.68), (0.38, 1.4, -0.7)], 0.03, sides=4)  # knot tails
sash.sweep([(0.35, 2.18, -0.64), (0.25, 1.75, -0.68), (0.28, 1.45, -0.7)], 0.03, sides=4)
T.part("onmyoji_bell", "gem").ball(0.08, cf(0.38, 1.36, -0.7), segments=8)

T.full_set("armour", "onmyoji", {
    "helm": ["eboshi", "eboshi_cord", "kitsune_mask", "kitsune_marks", "kitsune_eyes"],
    "chest": ["kariginu", "seiman_seal"],
    "shoulders": ["sleeve_l", "sleeve_l_cord", "sleeve_r", "sleeve_r_cord"],
    "waist": ["sashinuki", "onmyoji_sash", "onmyoji_bell", "ofuda", "ofuda_ink"],
}, "Onmyoji")


def _shard(part, at):
    """Mythic orbit shard: a magatama jewel."""
    part.ball(0.09, at, segments=8)
    part.sweep([tuple(at @ Vector(v)) for v in ((0.06, -0.04, 0), (0.1, -0.14, 0), (0.05, -0.22, 0))], 0.05,
               sides=5, radii=[0.06, 0.04, 0.012])


T.make_flair(_shard)
