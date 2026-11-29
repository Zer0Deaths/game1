"""Loot: Locked Cash Box (1.6 x 0.9 x 1.2 studs). A green enamelled steel
cash box with a rolled lip, a hinged lid on two hinges, a fold-down
handle, a brass lock plate and keyhole, dented corners. Baked: enamel
chipped to steel and rust, grime in the seams."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

box = kit.Mesh("Box", "painted_metal", (58, 78, 58))
box.box((1.56, 0.56, 1.16), cf(0, 0.29, 0), bevel=0.05, segments=3)
box.box((1.6, 0.05, 1.2), cf(0, 0.57, 0), bevel=0.02, segments=2)  # rolled lip
box.box((1.6, 0.22, 1.2), cf(0, 0.71, 0), bevel=0.07, segments=3)  # lid
box.box((1.4, 0.03, 1.0), cf(0, 0.83, 0), bevel=0.03, segments=2)  # pressed panel in the lid
for x in (-0.5, 0.5):
    box.cyl(0.3, 0.035, cf(x, 0.6, 0.6), segments=12, bevel=0.01)  # hinges
handle = kit.Mesh("Handle", "brushed_metal", (120, 120, 112))
handle.pipe([(-0.36, 0.86, 0.0), (-0.32, 0.92, 0.0), (0.32, 0.92, 0.0), (0.36, 0.86, 0.0)], 0.028, segments=10)
for x in (-0.38, 0.38):
    handle.box((0.1, 0.05, 0.12), cf(x, 0.85, 0), bevel=0.02, segments=2)
lock = kit.Mesh("Lock", "brushed_metal", (176, 140, 74))
lock.box((0.34, 0.28, 0.03), cf(0, 0.52, -0.6), bevel=0.012, segments=2)
for x in (-0.13, 0.13):
    lock.cyl(0.02, 0.02, cf(x, 0.62, -0.62, ry=deg(90)), segments=8, bevel=0.005)  # rivets
hole = kit.Mesh("Keyhole", "rubber", (12, 10, 8))
hole.cyl(0.02, 0.035, cf(0, 0.54, -0.62, ry=deg(90)), segments=12, bevel=0.0)
hole.box((0.025, 0.07, 0.02), cf(0, 0.5, -0.62), bevel=0.0)
kit.finish([box, handle, lock, hole], "item_cashbox", budget=6000, bake=True)
