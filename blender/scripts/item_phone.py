"""Loot: Rotary Phone (1.4 x 0.9 x 1.2 studs). Heavy red bakelite gone dull
and chalky: a sloped body, the handset in its cradle, a chrome finger-stop
dial over a cream number ring, a coiled cord. Baked: edges rubbed pale,
grime in the seams, scratches."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

RED = (128, 34, 30)
body = kit.Mesh("Body", "worn_plastic", RED)
body.lathe((0, 0.0, 0.02), (0, 0.5, 0.06), [(0, 0.7), (0.15, 0.72), (0.6, 0.62), (1, 0.42)], segments=32, flat=(1.0, 0.86))  # the domed body
for x in (-0.46, 0.46):
    body.box((0.16, 0.24, 0.3), cf(x, 0.56, 0.18), bevel=0.06, segments=2)  # cradle forks
    body.box((0.14, 0.05, 0.12), cf(x, 0.69, 0.18), bevel=0.02)  # hook switch
body.box((1.3, 0.04, 1.08), cf(0, 0.02, 0.02), bevel=0.02)  # base plate
handset = kit.Mesh("Handset", "worn_plastic", RED)
handset.pipe([(-0.5, 0.8, 0.18), (-0.25, 0.86, 0.18), (0.25, 0.86, 0.18), (0.5, 0.8, 0.18)], 0.075, segments=14)  # grip
for x in (-0.6, 0.6):
    handset.lathe((x * 0.86, 0.78, 0.18), (x, 0.7, 0.18), [(0, 0.08), (0.5, 0.17), (1, 0.18)], segments=20)  # ear and mouth cups
    handset.cyl(0.03, 0.17, cf(x, 0.69, 0.18, rz=deg(90)), segments=20, bevel=0.01)
dial = kit.Mesh("Dial", "brushed_metal", (170, 166, 156))
at = cf(0, 0.42, -0.42, rx=deg(-38))
dial.cyl(0.04, 0.27, at @ cf(rz=deg(90)), segments=32, bevel=0.012)  # finger wheel
dial.box((0.03, 0.03, 0.12), at @ cf(0.2, 0.04, 0.17, ry=deg(30)), bevel=0.008)  # finger stop
ring = kit.Mesh("NumberRing", "worn_plastic", (214, 204, 180))
ring.cyl(0.02, 0.3, at @ cf(0, -0.02, 0, rz=deg(90)), segments=32, bevel=0.0)
ring.cyl(0.02, 0.09, at @ cf(0, 0.035, 0, rz=deg(90)), segments=20, bevel=0.005)  # centre card
holes = kit.Mesh("Holes", "rubber", (22, 20, 18))
for k in range(10):
    a = deg(40 + k * 27)
    holes.cyl(0.03, 0.04, at @ cf(math.sin(a) * 0.19, 0.03, math.cos(a) * 0.19, rz=deg(90)), segments=10, bevel=0.0)
cord = kit.Mesh("Cord", "rubber", (30, 26, 24))
pts = []
for i in range(90):  # a coiled cord from the handset curling down the back
    t = i / 89
    a = t * 2 * math.pi * 14
    cx, cy, cz = -0.66 - 0.05 * t, 0.7 - 0.62 * t, 0.2 + 0.3 * math.sin(t * 2.5)
    pts.append((cx + math.cos(a) * 0.035, cy, cz + math.sin(a) * 0.035))
cord.pipe(pts, 0.014, segments=5, joints=False)
kit.finish([body, handset, dial, ring, holes, cord], "item_phone", budget=9000, bake=True)
