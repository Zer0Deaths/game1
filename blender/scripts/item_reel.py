"""Loot: Film Reel (0.4 x 1.6 x 1.6 studs). A steel cine reel, pressed
flanges with cut-outs, wound with brown film, a tail of film hanging
loose. Baked: tarnish, grime in the cut-outs, scratches."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

R = 0.8
metal = kit.Mesh("Flanges", "brushed_metal", (130, 130, 134))
for x in (-0.17, 0.17):
    metal.torus(R - 0.05, 0.045, cf(x, R, 0), segments=48, sides=8)  # rolled rims
    metal.cyl(0.03, 0.22, cf(x, R, 0), segments=24, bevel=0.01)  # hub plate
    for k in range(5):  # spokes between the cut-outs
        a = k * 2 * math.pi / 5
        metal.box((0.025, R - 0.24, 0.1), cf(x, R + math.cos(a) * (R / 2 + 0.04), math.sin(a) * (R / 2 + 0.04), rx=a), bevel=0.01)
metal.cyl(0.42, 0.1, cf(0, R, 0), segments=20, bevel=0.02)  # spindle
metal.box((0.44, 0.05, 0.05), cf(0, R + 0.09, 0), bevel=0.01)  # the key slot
film = kit.Mesh("Film", "worn_plastic", (52, 40, 30))
film.cyl(0.3, 0.56, cf(0, R, 0), segments=40, bevel=0.01)
film.sheet(0.28, 0.42, cf(0, R - 0.5, -0.5, rx=deg(-35)), curl=0.05, wave=0.02, nx=4, ny=8, seed=3)  # loose tail
kit.finish([metal, film], "item_reel", budget=7000, bake=True)
