# Handoff to Astra: the Sobek fight and the boss arenas

Jason picked **your Sobek model**. Claude built the fight logic and the arenas. Your job is to make them look and feel finished in the main build. Read `HANDOFF_ASTRA.md` (the combat core) first: this sits on top of it.

## What's here

- **Fight data**: `src/shared/Combat/Bosses/Sobek.luau`. Every attack is a `Moves` row (telegraph, hits, label). Also holds phases, crew scaling, timings, the finale and the aura.
- **Director**: `src/server/Combat/Bosses/SobekBrain.luau`. Picks the attack and target; runs the dives, Death Roll grab, restless rule and finisher.
- **Arena rules**: `SobekArena.luau` (Sobek's Court: pools that slow you, `Arena.inPool`). `SobekIslandsArena.luau` is the old island arena, kept only for solo or ranged levels and not wired in.
- **Studio wiring**: `src/server/Combat/Bosses/SobekPlace.luau` builds a grey-box court, spawns and scales Sobek, and handles wipes. It uses `ServerStorage.Sobek` (your model) if it's there.
- **Client effects**: `src/client/Combat/SobekFx.luau`. Placeholder callouts, ripples, the Death Roll bar, the STRIKE prompt, the finale camera and the aura ring.
- **Tests**: `tests/sobek.test.luau` (26) plus `tests/combat.test.luau` (35). The bot fight sim is `tests/sobek.sim.luau`. Design and numbers are in `docs/SOBEK.md`.
- **Arena references** (Desktop/Ascension/08_Boss_Arenas, vault Art/Boss Arenas): Sobek's Court, Anubis's Hall of Judgement and Ra's sun barque, as renders plus Blender scripts.

## Yours to polish

| Thing | Now | Polish |
|---|---|---|
| Sobek's look | `ServerStorage.Sobek` = your model | Rig it so `SobekPlace.hold` can pin a Death Roll victim in the jaws |
| Attack VFX | Red fill + white timer (placeholder) | `CombatFx.register("sobek.tail_sweep", ...)` etc. Fx names: `sobek.tail_sweep`, `sobek.tail_sweep2`, `sobek.jaw_lunge`, `sobek.mud_spit`, `sobek.mud_glob`, `sobek.submerge`, `sobek.ambush`, `sobek.death_roll`, `sobek.charge`, `sobek.pool_dive`, `sobek.erupt`, `sobek.roar` |
| Animations | None | One per row, timed to `hits[i].at` |
| The court | Grey-box parts | Build it from the Sobek's Court render. Keep the pools where `SobekArena.POOLS` says |
| Server events | `boss_phase`, `boss_submerge`, `boss_ripple`, `boss_grab`, `boss_grab_bar`, `boss_grab_end`, `boss_finale_ready`, `boss_finale`, `aura_unlock`, `boss_wipe` | Hook sound and VFX to these |

## Anubis and Ra movement (16 Dec)

Their movement attacks are built too (`docs/GOD_MOVEMENT.md`): Shadow Step, Jackal Leap and Jackal Dash for Anubis, and Solar Glide, Sun Dive and Flare Step for Ra. Shared code is `BossMovement.luau`, started by `GodMoves.start`, with 8 tests in `tests/godmoves.test.luau`. Their full fights aren't built yet.

## Rules not to break

- The finale camera is the ONLY time the player's camera moves: a short locked swing after the killing blow, then it returns exactly (Jason's call). Nothing else touches the camera.
- Red is for boss telegraphs only. Every attack has a readable tell of 0.85 to 1.0 s.
- Sobek must keep moving round the court: River Charge, Pool Dive and the restless rule (Jason, 16 Dec).
- Arenas need solid floors with room to roll and dodge (Jason, 16 Dec).
- If you change a number, run `tools/run_tests.sh`. If a test breaks, the rule broke.
- No uploads or publishing without Jason's OK.
