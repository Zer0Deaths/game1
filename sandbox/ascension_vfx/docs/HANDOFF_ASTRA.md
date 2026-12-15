---
title: Glyph Orb VFX handoff (ASCENSION DEMO)
status: prototype, not yet run in Studio
date: 2026-12-15
---

# Glyph Orb VFX: handoff for Astra

**What it is.** A signature effect for the Mage's Skill, **Glyph Orb** ("lobbed area blast, element
follows the tower: sun fire in Egypt", from the Ascension design doc). There is no fighter or ability
code yet, so this is a **standalone demo**. The hitbox and timings are placeholders. The sun-disc
with ray "palms" (an abstract nod to Aten rays) is a **demo-only Egyptian motif**, not canon.

**Why this one.** It's the only area attack in the doc's kits, so it tests the hard part: making
the danger area match the hitbox. Its look follows the doc's Egypt identity (sandstone, lapis, gold).

## Files (all under `sandbox/ascension_vfx/`)

| What | Path |
|---|---|
| Gameplay numbers + hit test (VFX reads these, never owns them) | `src/shared/GlyphOrbConfig.luau` |
| Every editable look setting: textures, tints, alphas, tiers, timings | `src/shared/GlyphOrbLayers.luau` |
| Client playback | `src/shared/GlyphOrbVfx.luau` |
| Demo server: casts, hit test, dummies, NPC Mage | `src/server/GlyphOrbDemo.server.luau` |
| Preview trigger + HUD (keys T, R, G, H, 1/2/3/0, B) | `src/client/GlyphOrbPreview.client.luau` |
| Separate place project | `sandbox.project.json` |
| Texture source (edit numbers, re-run) | `tools/make_glyph_orb_layers.py` |
| Vector copies of the hard-edged layers | `assets/svg/*.svg` |
| Exported white-on-transparent PNGs | `assets/png/glyphorb_*.png` |
| Offline frames (not Studio captures) | `docs/frames/*.png`, `docs/frames/contact_sheet.png` |
| Hitbox-vs-ring test (Lune) | `tests/hitbox_matches_ring.luau` |
| Setup, preview keys, Studio checklist, asset ID map | `docs/SETUP.md` |

## Cue timings (t = 0 at the cast; impact = `WINDUP` = 0.75 s)

| t (s) | Cue | Source |
|---|---|---|
| 0.00 | Server fires `Cue("windup", {id, origin, target, castAt, impactAt})` | server |
| 0.00-0.08 | Warning ring fades in at FULL hitbox size; orb leaves the hand | client |
| 0.00-0.75 | Timer disc grows 0 to 100% of the hitbox; ring spins 30 deg/s; orb arcs (apex 7 studs) | client |
| 0.60 | Last call: ring flips gold to near-white | client |
| 0.75 | **Impact**: server runs the hit test, fires `Cue("impact", id, hits)`. Client stamps at `impactAt` server time, or on the cue if it comes first | server + client |
| 0.75-0.81 | Sun stamp grows from 20% to exactly 100% of the hitbox (ease out) | client |
| 0.75-0.93 | Glow fades (full only) | client |
| 0.75-0.97 | Sun shaft (Beam, 22 studs) fades (full only) | client |
| 0.83-1.13 | Stamp, rim and core fade, stamp turns 25 deg | client |
| 1.35 | Every instance destroyed (`cleanup` 0.6 s after impact) | client |

## Attachment and instance names

- Everything lives in `Workspace.GlyphOrbVfx`.
- `GlyphOrbWarn`: invisible flat Part with a `SurfaceGui` (Top face, LightInfluence 0) holding ImageLabels `UnderRing`, `Fill`, `Ring`.
- `GlyphOrbImpact`: same, with `glow`, `shape`, `rim`, `core`; an `Attachment` at the centre (sparks, dust, shaft root) and one 22 studs up (shaft top); Beam `Shaft`.
- `GlyphOrb`: Neon ball. Two Attachments at +/- half the trail width carry the `Trail`, and the top one carries the orb glow emitter.
- `GlyphOrbCast`: hand puff holder, gone after 0.4 s.
- Remotes: `ReplicatedStorage.GlyphOrbRemotes.Cast` and `.Cue`.

## Editable layer settings (`GlyphOrbLayers.luau`)

| Layer | Texture | Tint | Alpha | Tier (cut order) |
|---|---|---|---|---|
| Under-ring | warn_ring @ 100% | lapis 46,92,220 | 0.9 | warning (never cut) |
| Timer disc | warn_fill, 0 to 100% | gold 255,196,64 | 0.32 | warning |
| Ring | warn_ring @ 97% | gold, then near-white 255,244,214 | 1.0 | warning |
| Stamp | shape | gold | 1.0 | warning |
| Rim | rim | near-white | 1.0 | core (kept on Low) |
| Core | core | ember 255,170,40 | 1.0 | core |
| Glow | glow | gold | 0.55 | decor (cut first) |
| Orb glow, trail, hand puff, sparks, dust, shaft | glow/trail/spark/shaft | gold / sand | see file | decor |

SurfaceGui Brightness: wind-up 1.0, impact 1.6. Quality: `full`, `low` (Studio graphics 1-3 or key
2), `silhouette` (the "before" preview).

**Canvas contract:** every ground layer is 512x512 with 16 px padding, so a radius of 240 px is
the hitbox edge. The ground Part is `2 * RADIUS * 256/240` studs wide. Change the canvas or padding
and `CANVAS_TO_HITBOX` has to change with it.

## To wire it to the real Mage later

Have the real ability's server fire the same two cues, point `GlyphOrbVfx` at the real config's
radius and windup, and delete `GlyphOrbDemo.server.luau` and `GlyphOrbConfig.luau`. The VFX never
changes damage, hitbox, input, timing or server authority.

## Status

- Verified offline: Luau types (luau-lsp, Roblox defs), `rojo build`, hitbox test (11/11), the rim's
  edge at 240 px, mockup frames from the real PNGs.
- **Not yet verified in Studio:** see the checklist in `docs/SETUP.md`.
- Workflow note: the SyphoDev roblox-vfx skill's rules were applied (born from a point, saturated
  core, scrolling beam, preload at join, no camera effects). Its reference-stills and storyboard
  gates were skipped for this prototype.
