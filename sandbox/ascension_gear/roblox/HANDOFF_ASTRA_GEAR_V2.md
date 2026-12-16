# Gear v2 toon look: handoff for Astra

16 Dec 2026. Jason said the chest gear "looked great when you sent it but looks terrible now". He picked **fix rendering + restyle to match the store**. Nothing here is uploaded or published.

## Why it looked bad in game

Your import kept every triangle and normal, so the geometry was fine. Here's what got lost:

1. **ViewportFrames.** The store, bag and chest reveal light the gear with Ambient plus one directional light. There are no reflections, shadows or bloom, so metal turns into flat grey plastic. On top of that, the current values (Ambient 164,167,189 + LightColor 255,242,220) add up to over 1.6x, so light colours clip to white.
2. **Paint.** Only Enum.Material and Color were kept from the old palette. Roughness, metalness and glow were dropped, Glass became plastic, and the runes became flat Neon.
3. **No UVs, and no shadows** (CastShadow was false).
4. **Style.** Your UI is bright, chunky cartoon. The gear was thin, realistic metal.

## What v2 changes

The source is `sandbox/ascension_gear/blender` (build.py, lib/toon.py, lib/palette.py).

- **Chunkier.** Swords are 1.45x wider and 1.6x thicker. Shields are 1.7x thicker. Staffs are 1.4x thicker, and their heads are 1.45x bigger and sit on the shaft. Lengths are unchanged, so your hand poses still fit.
- **Toon palette.** It's bright and saturated, and mostly SmoothPlastic, with Foil for gold and Neon for glow from Epic up. The paint table keeps the same shape: `{material, rgb, rough, metal, glow}`.
- **Baked shading.** Each vertex now carries a shade value (`c`, 0-255) covering ambient occlusion, darker creases, bright bevels and a soft top light. Roblox multiplies vertex colours by Part.Color, so one mesh still serves all five rarities.
- **Outline.** Each module carries `o`, the outline width in studs (0 for glow parts). The forge builds an inverted hull from `v` and `f`: it pushes every vertex out along its smoothed normal, flips the faces and paints them near-black. Back-face culling means only a dark rim shows, and that works in ViewportFrames too. The manifest's `tris`, `size` and `centre` already include the hull. The worst item is 13,780 tris (Norse armour), which is under the 20k cap.
- **UVs.** Each module carries `uv`, box-projected at 1 tile = 4 studs.

## Files

| File | What |
|---|---|
| `src/geometry/<tower>/<part>.luau` | Your geometry format (`centre`, `v`, `n`, `f`) plus `c`, `uv` and `o`. Drop-in for your `src/geometry`. |
| `src/shared/GearManifest.luau` | The new sizes, tris and paint table. Drop-in for `AscensionUI.GearManifest`. |
| `src/server/GearForge.server.luau` | Your forge plus vertex colours, UVs, the hull and CastShadow on. |
| `src/shared/GearModel.luau` | Your GearModel with the v2 material mapping (SmoothPlastic, Foil or Neon). |
| `src/client/GearViewer.client.luau` | Test-place viewer: a ViewportFrame grid. `L` switches between v2 and your old lighting. |
| `src/server/GearGallery.server.luau` | Test-place world gallery, plus a sword in your hand. |
| `AscensionGear_Test.rbxlx` | Standalone test place built from the above (`rojo build gear_test.project.json`). |

## Wiring it into the Convergence build

1. Replace `src/geometry` with the v2 folder, and replace `GearManifest` with the v2 one.
2. In `forge.server.luau`'s `bake`, add the vertex colours, UVs and hull exactly as `GearForge.server.luau` does. Also set `template.CastShadow = true` and `template.Color = white`.
3. In `GearModel.luau`, map paint to SmoothPlastic, Foil or Neon (copy `material()` from the v2 file). Drop the Glass special case.
4. In `Exhibit.luau` (and any other gear ViewportFrame), set `Ambient = 115,112,135` and `LightColor = 165,158,145`.
5. In `HeldGear.luau`, no change is needed: the grip frame and lengths are unchanged.

## Not done yet

- Nothing has been tested in Studio yet. The previews in `renders/roblox/` are a Blender simulation of ViewportFrame lighting.
- Armour still fits the blocky R15 body only.
- The kite shield + pinwheel face still clips (a known v1 issue).
