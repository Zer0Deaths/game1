# ASCENSION gear kit (swords, shields, staffs, armour)

Chest equipment for the four towers, built in Blender 5.3 from code. Nothing
here is uploaded or published, and nothing touches the SHIFT place.

![Heroes](renders/0_heroes.jpg)

## What's in it

Every role gets gear from **every** mythology, and the shapes follow where each piece comes from. Each mythology is best at one role, its **affinity**, so it has the most variants for that role. Its gear also gives that role +8% to its main stat. The bonus is kept small so mixing towers for looks stays viable, in line with the vault's "fair if weapons are sidegrades" rule.

| | Egypt (affinity: Healer) | Norse (affinity: Warrior) | Greek (affinity: Shield) | Japan (affinity: Mage) |
|---|---|---|---|---|
| Blades | khopesh, sun blade, obelisk, scorpion | longsword, seax, greatsword, bearded | xiphos, kopis, makhaira, hero leaf | katana, tsurugi, nodachi, chokuto |
| Guards | crescent, falcon wings | bar, curved, **knot** | flared, discs | mokko, round |
| Pommels | lotus, scarab | lobed, nut, **hammer** | disc, ring | kashira, tassel |
| **Swords** | 16 | **36** | 16 | 16 |
| Shield shapes | tall, leaf, sun | round, planks, kite | aspis, Dipylon, **pelte, tower** | tate, lames, round |
| Shield faces | winged sun, eye | pinwheel, iron straps | laurel, thunderbolt, **trident** | tomoe, kikko |
| **Shields** | 6 | 6 | **12** | 6 |
| Mage heads | sun disc, was, scarab | claw crystal, runestone, frost | brazier, thunderbolt, helios | magatama, lantern, **kitsune, gunbai** |
| Healer heads | ankh, lotus, **sistrum, Isis wings** | world tree, antlers, Idunn's apple | Asclepius, laurel, chalice | shakujo, gohei, suzu bells |
| Armour set | nemes, broad collar, wing pauldrons, kilt | spangenhelm, lamellar and fur, domed pauldrons, tassets | Corinthian, muscle cuirass, flaps, pteruges | kabuto, laced do, sode, kusazuri |

**The numbers:** 233 meshes make 144 variants. With 5 rarities each, that's **720 items**: 700 weapons and 20 armour sets.

![Warrior line-up](renders/01_role_warrior.jpg)
![Shield line-up](renders/02_role_shield.jpg)
![Mage line-up](renders/03_role_mage.jpg)
![Healer line-up](renders/04_role_healer.jpg)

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
| `renders/*.jpg` | Role line-ups (each role in all four mythologies), affinity heroes, and for each tower a rarity ladder, every variant and the armour |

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
- Triangles per item: swords up to 2,110, shields up to 4,170, staffs up to
  2,090, a full armour set up to 6,900.

## Not done yet (be honest about these)

- **Not tested in Studio.** FBX sizes were checked by re-importing them in
  Blender: they match the manifest in studs. Import one in Studio with Scale
  Unit = Studs to confirm.
- **Armour fits only the default blocky R15.** Rthro and other body shapes
  need scaling per body part, or a later move to layered clothing.
- **No texture maps.** Materials are Roblox Material plus colour. That is cheap
  on mobile, but it means no engraving detail.
- **Kite shield plus pinwheel face:** the pinwheel was drawn for round shields, so it hangs past the kite's edge. It needs a kite-specific face or a rule that bans that pair.
- **One armour set per tower.** The kit supports more variants per slot.
  Armour B sets are the next cheapest way to add variety.
- **Flair should spin in the game.** The ring and orbit are static meshes.
- **No game code yet.** Nothing builds items from `GearManifest.luau`, and
  there are no drop tables or stats.
