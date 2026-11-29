"""Loot: Rusted Stapler (0.6 x 0.6 x 1.6 studs). A heavy old desk stapler,
its red enamel flaking off rusted steel: a curved top arm, a rubber foot,
the hinge with its pin, the anvil plate. Baked rust and chips."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

base = kit.Mesh("Base", "rust", (70, 60, 52))
base.box((0.5, 0.1, 1.5), cf(0, 0.07, 0), bevel=0.04, segments=2)
base.box((0.3, 0.3, 0.32), cf(0, 0.22, 0.6), bevel=0.06, segments=2)  # hinge block
base.cyl(0.46, 0.06, cf(0, 0.36, 0.64), segments=14, bevel=0.015)  # hinge pin
base.box((0.34, 0.04, 0.28), cf(0, 0.135, -0.6), bevel=0.012)  # anvil plate
foot = kit.Mesh("Foot", "rubber", (30, 28, 26))
foot.box((0.54, 0.04, 1.54), cf(0, 0.02, 0), bevel=0.02, segments=2)
arm = kit.Mesh("Arm", "painted_metal", (122, 34, 30))
arm.lathe((0, 0.42, 0.68), (0, 0.4, -0.74), [(0, 0.12), (0.15, 0.17), (0.6, 0.18), (0.9, 0.16), (1, 0.08)], segments=20, flat=(1.3, 0.55))  # the curved top
mag = kit.Mesh("Magazine", "brushed_metal", (130, 128, 120))
mag.box((0.26, 0.12, 1.24), cf(0, 0.27, -0.04), bevel=0.02, segments=2)
mag.box((0.22, 0.06, 0.12), cf(0, 0.22, -0.66), bevel=0.015)  # the nose
kit.finish([base, foot, arm, mag], "item_stapler", budget=6000, bake=True)
