# ASCENSION VFX sandbox: Glyph Orb (DEMO)

A standalone, clearly labelled demo of the Mage's **Glyph Orb** signature effect, built with the
white-layer workflow. Separate place; it shares no code with the SHIFT place in `src/`.

- Setup, preview keys and the Studio checklist: [docs/SETUP.md](docs/SETUP.md)
- Handoff (files, cue timings, attachment names, layer settings): [docs/HANDOFF_ASTRA.md](docs/HANDOFF_ASTRA.md)
- Frames: [docs/frames/contact_sheet.png](docs/frames/contact_sheet.png) (offline mockups, not Studio captures)

Rebuild textures: `python sandbox/ascension_vfx/tools/make_glyph_orb_layers.py`
Re-render frames: `python sandbox/ascension_vfx/tools/render_preview_frames.py`
Hitbox test: `lune run sandbox/ascension_vfx/tests/hitbox_matches_ring.luau`
Build the place: `rojo build sandbox/ascension_vfx/sandbox.project.json -o AscensionVFX_Sandbox.rbxlx`
