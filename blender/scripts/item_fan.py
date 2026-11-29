"""Loot: Desk Fan (1.8 x 1.8 x 0.8 studs). A cream enamel office fan: a wire
cage of rings and spokes with its badge, four pressed blades, a domed motor
with vents, a tilt knuckle, a heavy round foot, a cloth cord. Baked:
chipped enamel, rust bloom, dust on the top of everything."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

C = 0.95  # height of the hub
guard = kit.Mesh("Guard", "painted_metal", (196, 190, 168))
for z, r in ((-0.3, 0.82), (-0.28, 0.6), (-0.25, 0.38), (0.1, 0.82)):
    guard.torus(r, 0.022, cf(0, C, z, ry=deg(90)), segments=48, sides=6)
for k in range(24):  # cage wires, front to back over the rim
    a = k * math.pi / 12
    d = (-math.sin(a), math.cos(a))
    pts = [(d[0] * 0.12, C + d[1] * 0.12, -0.31), (d[0] * 0.8, C + d[1] * 0.8, -0.28), (d[0] * 0.84, C + d[1] * 0.84, -0.1), (d[0] * 0.8, C + d[1] * 0.8, 0.1)]
    guard.pipe(pts, 0.012, segments=4, joints=False)
guard.cyl(0.04, 0.12, cf(0, C, -0.33, ry=deg(90)), segments=20, bevel=0.01)  # badge
blades = kit.Mesh("Blades", "painted_metal", (170, 166, 150))
for k in range(4):
    a = k * math.pi / 2 + 0.4
    b = blades
    b.ball(0.33, cf(-math.sin(a) * 0.4, C + math.cos(a) * 0.4, -0.12, rz=a, ry=deg(20)), segments=16, scale=(0.75, 1.0, 0.07))
blades.cyl(0.16, 0.12, cf(0, C, -0.12, ry=deg(90)), segments=16, bevel=0.03)
body = kit.Mesh("Body", "painted_metal", (196, 190, 168))
body.lathe((0, C, 0.0), (0, C, 0.42), [(0.0, 0.18), (0.2, 0.26), (0.7, 0.25), (1.0, 0.12)], segments=28)  # motor
for i in range(6):  # vents round the back of the motor
    a = i * math.pi / 3
    body.box((0.03, 0.12, 0.06), cf(math.cos(a) * 0.255, C + math.sin(a) * 0.255, 0.3, rz=a), bevel=0.01)
body.ball(0.09, cf(0, C - 0.28, 0.2), segments=14)  # tilt knuckle
body.cyl(0.62, 0.05, cf(0, 0.58, 0.2, rz=deg(90)), segments=14, bevel=0.01)  # the stem
body.lathe((0, 0.0, 0.18), (0, 0.24, 0.18), [(0, 0.5), (0.3, 0.48), (0.7, 0.3), (1, 0.1)], segments=36, flat=(1.0, 0.82))  # heavy round foot
knob = kit.Mesh("Knob", "worn_plastic", (40, 36, 32))
knob.cyl(0.08, 0.06, cf(0, 0.14, -0.22, rx=0, rz=0), segments=14, bevel=0.015)
cord = kit.Mesh("Cord", "fabric", (90, 74, 52))
cord.pipe([(0, 0.08, 0.6), (0.1, 0.03, 0.75), (0.35, 0.03, 0.8), (0.55, 0.03, 0.62)], 0.02, segments=6)
kit.finish([guard, blades, body, knob, cord], "item_fan", budget=12000, bake=True)
