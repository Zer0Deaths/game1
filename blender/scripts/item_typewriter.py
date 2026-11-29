"""Loot: Typewriter (2 x 1 x 1.6 studs). A black office machine gone grey with
dust: round keycaps on stems in four stepped rows, the fan of type bars
behind them, a carriage with knurled knobs and a return lever, ribbon
spools, and a sheet still in the platen, half typed. Baked wear: paint
chipped to steel on the edges, grime in every gap."""
import math
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent.parent / "lib"))

import kit  # noqa: E402
from kit import cf, deg  # noqa: E402

body = kit.Mesh("Body", "painted_metal", (30, 34, 30))
body.box((2.0, 0.22, 1.5), cf(0, 0.11, 0.05), bevel=0.08, segments=3)  # base plate
body.lathe((0, 0.2, 0.25), (0, 0.62, 0.3), [(0, 0.98), (0.6, 0.92), (1, 0.82)], segments=32, flat=(1.0, 0.62))  # the body shell, rounded
body.box((1.6, 0.3, 0.5), cf(0, 0.32, -0.35, rx=deg(-18)), bevel=0.05, segments=2)  # keyboard deck, sloping
body.box((1.86, 0.2, 0.42), cf(0, 0.68, 0.52), bevel=0.06, segments=2)  # carriage rail
for x in (-0.82, 0.82):
    body.box((0.12, 0.08, 0.6), cf(x, 0.24, -0.55), bevel=0.03, segments=2)  # side arms of the deck
platen = kit.Mesh("Platen", "rubber", (26, 26, 26))
platen.cyl(1.7, 0.14, cf(0, 0.84, 0.52), segments=24, bevel=0.03)
for x in (-0.93, 0.93):
    platen.cyl(0.12, 0.13, cf(x, 0.84, 0.52), segments=20, bevel=0.03)  # knobs
metal = kit.Mesh("Chrome", "brushed_metal", (150, 148, 140))
metal.pipe([(-0.86, 0.8, 0.36), (-0.98, 0.98, 0.2), (-1.0, 1.0, -0.02)], 0.028, segments=8)  # carriage return lever
metal.box((0.36, 0.06, 0.02), cf(0, 0.48, -0.62, rx=deg(-18)), bevel=0.01)  # maker's plate
for i in range(13):  # type bars, fanned in their basket
    a = deg(-60 + i * 10)
    metal.box((0.018, 0.012, 0.36), cf(math.sin(a) * 0.2, 0.62, 0.1 - math.cos(a) * 0.2, ry=a), bevel=0.0)
metal.cyl(0.6, 0.012, cf(0, 0.92, 0.4), segments=6, bevel=0.0)  # paper bail
spools = kit.Mesh("Spools", "rubber", (110, 30, 28))
for x in (-0.55, 0.55):
    spools.cyl(0.06, 0.13, cf(x, 0.66, 0.08, rz=deg(90)), segments=16, bevel=0.015)
keys = kit.Mesh("Keys", "worn_plastic", (210, 202, 176))
stems = kit.Mesh("Stems", "brushed_metal", (110, 108, 100))
for row in range(4):
    n = 10 if row < 3 else 9
    for k in range(n):
        x = -0.68 + k * 0.15 + row * 0.04
        y = 0.4 + row * 0.07
        z = -0.7 + row * 0.12
        stems.cyl(0.14, 0.012, cf(x, y - 0.07, z + 0.03, rz=deg(90)), segments=5, bevel=0.0)
        keys.cyl(0.035, 0.055, cf(x, y, z, rz=deg(90)), segments=10, bevel=0.012)
        keys.torus(0.055, 0.008, cf(x, y + 0.01, z, rz=deg(90)), segments=10, sides=3)  # the raised rim
keys.box((0.8, 0.04, 0.08), cf(0, 0.34, -0.82), bevel=0.02, segments=2)  # space bar
paper = kit.Mesh("Paper", "paper", (226, 222, 206))
paper.sheet(1.2, 0.62, cf(0, 1.16, 0.58, rx=deg(-10)), curl=0.04, nx=8, ny=6, seed=5)
kit.finish([body, platen, metal, spools, keys, stems, paper], "item_typewriter", budget=9000, bake=True)
