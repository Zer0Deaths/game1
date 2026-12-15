# Glyph Orb VFX sandbox: Studio setup (ASCENSION DEMO)

This is a **separate place**, not the SHIFT place. Nothing here is uploaded or published.

## 1. Put the textures where Studio can see them (no upload)

The effect points at `rbxasset://textures/ascension/glyphorb_*.png`, which is Studio's own local
content folder. Copy the PNGs there once:

- **Mac:** `bash sandbox/ascension_vfx/tools/install_textures_mac.sh`
  (copies to `/Applications/RobloxStudio.app/Contents/Resources/content/textures/ascension/`)
- **Windows:** `powershell -ExecutionPolicy Bypass -File sandbox\ascension_vfx\tools\install_textures_windows.ps1`

A Studio update wipes them; run the script again. If a texture is missing, the HUD shows
`TEXTURES MISSING` and Output prints which one, because a bad `rbxasset://` path draws nothing and
raises no error.

## 2. Open the sandbox place

Either:

- **File:** open `AscensionVFX_Sandbox.rbxlx` (built by
  `rojo build sandbox/ascension_vfx/sandbox.project.json -o AscensionVFX_Sandbox.rbxlx`), or
- **Live sync:** open a new Baseplate, then in a terminal in the repo:
  `rojo serve sandbox/ascension_vfx/sandbox.project.json --port 34873` and Connect with the Rojo
  plugin on port 34873. A different port, so it never clashes with a SHIFT `rojo serve` on 34872.

## 3. Play (F5) and use the preview keys

| Key | What it does |
|---|---|
| **T** | Cast at the test pad. Same spot every time: use this for recordings |
| **R** | Auto-replay T every 2.5 s (toggle) |
| **G** | Cast at your mouse (you are the attacker) |
| **H** | The demo Mage NPC lobs one at you (you are the opponent: move out to dodge) |
| **1 / 2 / 3** | Quality: full / low / silhouette (the "before") |
| **0** | Quality follows your graphics slider (1-3 = low) |
| **B** | Draw the true server hitbox as a thin red circle, to compare with the ring |

Output prints one line per cast: `[GlyphOrb] #n impact at ..., hit k: Centre, Inside1, ...`.
The four `Inside` dummies stand 0.5 studs inside the edge and must be hit; the four `Outside`
dummies stand outside it and must not be.

## 4. Checks still to do in Studio

Nobody has run this in Studio yet. Everything below is unverified until you tick it:

1. Output shows `textures: 9 of 9 loaded` and no `TEXTURES MISSING`.
2. **T**: Output says hit 5 (Centre + Inside1-4), never an `Outside` dummy.
3. **B** then **T**: the red circle sits on the outer edge of the lapis ring and the sun stamp's
   rim, never inside or outside it.
4. Attacker view, default zoom, 20-40 studs away: you can see where it will land and when, from
   the first frame of the wind-up.
5. Opponent view (**H**): you can tell it's coming at you and step out in time. Standing still,
   your character flashes on impact; stepping out, nothing.
6. Sound off (mute Studio): the ring and timer disc alone tell you where and when.
7. Low graphics (press **2**, or set Studio's graphics quality to 1-3): ring, timer disc, stamp,
   rim and core stay; glow, shaft, sparks, dust, trail and hand puff are gone.
8. **3** silhouette: shape alone still reads as the sun disc.
9. No full-screen flash and no camera movement at any point.
10. After each cast, `Workspace.GlyphOrbVfx` empties within about 0.6 s of impact.
11. MicroProfiler (Ctrl+F6) during **R** auto-replay: no spike on impact frames.
12. Things the offline mockup can't show: ParticleEmitter sizes (Studio draws about 2x the Size
    value), the dust and shaft look, the bloom amount, and whether the stock Studio sounds exist.

## 5. When you want real asset IDs (later, your call)

Nothing needs uploading for the sandbox. To use it in a published game, import these 9 files with
Asset Manager > Import (that uploads them to your account), then paste each ID into
`src/shared/GlyphOrbLayers.luau`, `TEXTURES`, as `"rbxassetid://<id>"`:

| File | `TEXTURES` key |
|---|---|
| `assets/png/glyphorb_shape.png` | `shape` |
| `assets/png/glyphorb_core.png` | `core` |
| `assets/png/glyphorb_rim.png` | `rim` |
| `assets/png/glyphorb_glow.png` | `glow` |
| `assets/png/glyphorb_warn_ring.png` | `warnRing` |
| `assets/png/glyphorb_warn_fill.png` | `warnFill` |
| `assets/png/glyphorb_spark.png` | `spark` |
| `assets/png/glyphorb_trail.png` | `trail` |
| `assets/png/glyphorb_shaft.png` | `shaft` |

The sounds are Studio's own placeholders (`rbxasset://sounds/...`). Swap them for licensed CC0
uploads in `SOUNDS` when there's a real kit.
