"""Loot: Dead Pager (0.8 x 0.4 x 1.2 studs). A scuffed black pager: grippy
sides, a green LCD behind a scratched window, three rubber buttons, a belt
clip, a stub aerial. Baked wear and grime."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

body = kit.Mesh("Body", "worn_plastic", (40, 40, 44))
body.box((0.78, 0.3, 1.16), cf(0, 0.17, 0), bevel=0.12, segments=4)
for i in range(7):  # grip ridges down each side
    for x in (-0.395, 0.395):
        body.box((0.02, 0.18, 0.04), cf(x, 0.17, 0.2 + i * 0.06), bevel=0.008)
body.cyl(0.14, 0.055, cf(-0.25, 0.2, -0.62, ry=deg(90)), segments=12, bevel=0.02)  # stub aerial
body.ball(0.06, cf(-0.25, 0.2, -0.7), segments=10)
bezel = kit.Mesh("Bezel", "worn_plastic", (24, 24, 26))
bezel.box((0.62, 0.03, 0.42), cf(0, 0.32, -0.15), bevel=0.02, segments=2)
screen = kit.Mesh("Screen", "worn_plastic", (98, 118, 86))
screen.box((0.52, 0.03, 0.3), cf(0, 0.335, -0.15), bevel=0.01)
buttons = kit.Mesh("Buttons", "rubber", (70, 70, 72))
for x in (-0.22, 0, 0.22):
    buttons.box((0.15, 0.05, 0.11), cf(x, 0.33, 0.36), bevel=0.03, segments=2)
clip = kit.Mesh("Clip", "brushed_metal", (120, 120, 118))
clip.box((0.42, 0.025, 0.56), cf(0, -0.0, 0.15), bevel=0.012, segments=2)
clip.box((0.3, 0.06, 0.06), cf(0, 0.03, 0.42), bevel=0.02)
kit.finish([body, bezel, screen, buttons, clip], "item_pager", budget=6000, bake=True)
