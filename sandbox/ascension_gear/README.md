# ASCENSION gear kit (swords, shields, staffs, armour)

Chest equipment for the four towers, built in Blender 5.3 from code. Nothing
here is uploaded or published, and nothing touches the SHIFT place.

![Heroes](renders/0_heroes.jpg)

## What's in it

| | Egypt | Norse | Greek | Japan |
|---|---|---|---|---|
| Blades | khopesh, sun blade | longsword, seax | xiphos, kopis | katana, tsurugi |
| Guards | crescent, falcon wings | bar, curved | flared, discs | mokko tsuba, round tsuba |
| Pommels | lotus, scarab | five-lobed, nut | disc, ring | kashira, tassel |
| Shields | tall, leaf | round, planks | aspis, Dipylon | tate, lames |
| Shield faces | winged sun, eye | pinwheel, iron straps | laurel, thunderbolt | tomoe, kikko |
| Mage heads | sun disc, was | claw crystal, runestone | brazier, thunderbolt | magatama ring, lantern |
| Healer heads | ankh, lotus | world tree, antlers | rod of Asclepius, laurel | shakujo, gohei |
| Armour (helm, chest, shoulders, waist) | nemes, broad collar, wing pauldrons, kilt | spangenhelm, lamellar and fur, domed pauldrons, tassets | Corinthian, muscle cuirass, shoulder flaps, pteruges | kabuto, laced do, sode, kusazuri |

**The numbers:** 181 meshes make 68 variants (per tower: 8 swords, 4 shields,
2 mage staffs, 2 healer staffs, 1 armour set). Each comes in 5 rarities, so
**340 items** from 181 meshes.

## How the variety is built

1. **Modular parts.** A sword is blade + guard + grip + pommel. Two of each
   slot is already 8 swords. All parts of an item share one item frame, so
   the game places every part's MeshPart at the same CFrame.
2. **Rarity is paint, not new meshes.** Every part has one role (blade, trim,
   grip, body, gem, glow, fur, cloth). `blender/lib/palette.py` paints each
   role per tower and rarity:
   - Common: dull iron and leather, no glow.
   - Rare: clean steel, tower colours (lapis, painted wood, bronze, red lacquer), blue gems.
   - Epic: gilded trim, purple gems that glow faintly.
   - Legendary: gold, orange Neon inlays, plus a glyph ring around the item.
   - Mythic: the tower's divine material (obsidian, frost steel, celestial marble, blood-moon steel), red Neon, plus an orbit of tower shards (pyramids, rune stones, laurel leaves, magatama).
3. **Cheap growth.** One new blade mesh adds 4 swords x 5 rarities = 20 items.
   A new tower adds about 45 meshes and 85 items. Mixing parts across towers
   would add many more, but it muddies tower identity, so I left it out.

Because Jason chose power gear in chests: chests, keys and Ankhs must never be
buyable with Robux or with anything Robux buys. If they are, Roblox treats the
chests as paid random items.

## Files

| Path | What |
|---|---|
| `blender/build.py` | Builds everything: FBX, manifest, .blend files, renders |
| `blender/lib/gear.py` | Modelling kit (blades, shells, sweeps, lofts) in studs and Roblox axes |
| `blender/lib/palette.py` | Paint table by tower, rarity and role |
| `blender/lib/common.py` | Kits, slots and variants, plus the legendary and mythic flair |
| `blender/towers/*.py` | One file per tower |
| `exports/<tower>/*.fbx` | One MeshPart per file, in studs (SHIFT's checked export settings) |
| `exports/manifest.json` | Every part's size, centre, role and triangle count, and every kit's variants |
| `src/GearManifest.luau` | The same plus the paint table, for the game |
| `blend/<tower>.blend` | Every variant in every rarity, laid out, with materials |
| `renders/*.jpg` | Preview sheets: rarity ladder, all variants and armour for each tower, plus the heroes |

## Rebuild

```sh
python3.13 -m venv venv && venv/bin/pip install bpy==5.3.1
venv/bin/python sandbox/ascension_gear/blender/build.py              # everything, about 5 minutes
venv/bin/python sandbox/ascension_gear/blender/build.py -- norse --fast   # one tower, quick renders
```

Desktop Blender 5.3 also works: `blender --background --factory-startup --python sandbox/ascension_gear/blender/build.py`.

## Frames and sizes

- Weapons: origin at the centre of the grip (the hand), blade or head up +Y,
  front -Z. Swords are about 4.5 studs long, shields about 3 x 3.2, staffs
  about 6.8.
- Armour: character frame around a default-scale blocky R15 body standing on
  y = 0 (`BODY` in `gear.py`). In the game, weld each piece to its body part
  using the offset from the manifest.
- Triangles per item: swords up to 2,070, shields up to 4,170, staffs up to
  1,470, a full armour set up to 8,500.

## Not done yet (be honest about these)

- **Not tested in Studio.** FBX sizes were checked by re-importing them in
  Blender: they match the manifest in studs. Import one in Studio with Scale
  Unit = Studs to confirm.
- **Armour fits only the default blocky R15.** Rthro and other body shapes
  need scaling per body part, or a later move to layered clothing.
- **No texture maps.** Materials are Roblox Material plus colour. That is cheap
  on mobile, but it means no engraving detail.
- **One armour set per tower.** The kit supports more variants per slot.
  Armour B sets are the next cheapest way to add variety.
- **Flair should spin in the game.** The ring and orbit are static meshes.
- **No game code yet.** Nothing builds items from `GearManifest.luau`, and
  there are no drop tables or stats.
