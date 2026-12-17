"""Design sheets for armour set B (roadmap item 13): the four sets in Mythic with their
home weapons, and for each tower set A next to set B (front) plus set B from behind.

    python sandbox/ascension_gear/blender/armour_b_sheets.py -- [--fast]
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build as B  # noqa: E402
import palette  # noqa: E402
from mathutils import Matrix  # noqa: E402

SET_B = {"norse": "wolfskin", "greek": "myrmidon", "japan": "onmyoji", "egypt": "jackal"}
NAME = {"wolfskin": "WOLFSKIN", "myrmidon": "MYRMIDON", "onmyoji": "ONMYOJI", "jackal": "JACKAL PRIEST"}
ORDER = ("norse", "greek", "japan", "egypt")
HELD = {t: held for t, _, _, held in B.HEROES}
ROLE = {t: role for t, role, _, _ in B.HEROES}


def figure(meshes, kits, tkey, vid, rarity, x, turn, coll, held=()):
    meshes["__mannequin__"] = {"mesh": MANN, "role": "cloth"}
    base = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    arm = kits["armour"]
    objs = B.place_item(meshes, tkey, arm["variants"][vid] + ["__mannequin__"], rarity, base, arm, coll)
    for kind, v, where in held:
        objs += B.place_item(meshes, tkey, kits[kind]["variants"][v], rarity, base @ B.rb(B.hold(where)), kits[kind], coll)
    for o in objs:
        if "__mannequin__" in o.name:
            o.material_slots[0].material = B.mannequin_material()
    return objs


def caption(objs, text, sub, colour, coll):
    lo, hi = B.world_bounds(objs)
    cx = (lo.x + hi.x) / 2
    out = [B.label(text, (cx, -0.6, lo.z - 0.12), 0.11, colour, coll)]
    if sub:
        out.append(B.label(sub, (cx, -0.6, lo.z - 0.27), 0.08, (200, 195, 185), coll))
    return out


B.reset()
everything = {}
for key in ORDER:
    tower, info, kits, raw = B.build_tower(key)
    everything[key] = ({n: {"mesh": raw[n], "role": info[n]["role"]} for n in raw}, kits)
MANN = B.mannequin()
OUT = B.RENDERS

# 1. the four set B in Mythic, home weapon in hand
B.clear_scene()
coll = B.new_coll("b_heroes")
objs = []
for i, t in enumerate(ORDER):
    meshes, kits = everything[t]
    g = figure(meshes, kits, t, SET_B[t], "mythic", (i - 1.5) * 5.4 * B.STUD, 14, coll, HELD[t])
    objs += g + caption(g, NAME[SET_B[t]], f"{t.upper()}  ·  {ROLE[t].upper()} SET  ·  MYTHIC", B.RC["mythic"], coll)
B.stage(objs, OUT / "5_armour_b_mythic.jpg", samples=96)

# 2. per tower: set A front, set B front, set B back (Epic)
for t in ORDER:
    meshes, kits = everything[t]
    B.clear_scene()
    coll = B.new_coll(f"{t}_ab")
    objs = []
    a_name = {"norse": "BERSERKER (SET A)", "greek": "HOPLITE (SET A)", "japan": "RONIN (SET A)", "egypt": "PHARAOH (SET A)"}[t]
    for i, (vid, turn, cap) in enumerate((("base", 16, a_name), (SET_B[t], 16, NAME[SET_B[t]] + " (SET B)"),
                                          (SET_B[t], 200, "SET B  ·  BACK"))):
        g = figure(meshes, kits, t, vid, "epic", (i - 1) * 5.6 * B.STUD, turn, coll)
        objs += g + caption(g, cap, "EPIC", (235, 225, 205) if i else (170, 165, 155), coll)
    B.stage(objs, OUT / f"{t}_5_armour_a_vs_b.jpg", samples=80, pad=0.16)

    # 3. set B rarity ladder (front)
    B.clear_scene()
    coll = B.new_coll(f"{t}_b_ladder")
    objs = []
    for i, r in enumerate(palette.RARITIES):
        g = figure(meshes, kits, t, SET_B[t], r, (i - 2) * 4.6 * B.STUD, 18, coll)
        objs += g + caption(g, r.upper(), None, B.RC[r], coll)
    B.stage(objs, OUT / f"{t}_4_armour_{SET_B[t]}.jpg", samples=64, pad=0.12)
