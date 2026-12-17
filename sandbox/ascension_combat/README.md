# ASCENSION combat core (sandbox)

The core combat system for Ascension: mobile-first third-person combat with lock-on, light and heavy attacks, dodge with i-frames, parry, block, 4 touch buttons, and the four role kits from the move sets doc, including the Healer's heal-by-damage. The server is authoritative, player hits are lag-compensated, and enemy hits favour the defender.

It's a separate place. It doesn't touch SHIFT, the Glyph Orb sandbox (PR 65), the gear kit (PR 66) or the UI sandbox (PR 67), and it uploads and publishes nothing.

**Status:** the rules are proven by **35 headless tests** that pass. Running it in Studio and on a phone hasn't happened yet: see [docs/SETUP.md](docs/SETUP.md).

## Read this first

| Doc | For |
|---|---|
| [docs/COMBAT.md](docs/COMBAT.md) | How it works: move timeline, lock-on, defence order, netcode, damage, stagger, ranks, gear hook, move list |
| [docs/HANDOFF_ASTRA.md](docs/HANDOFF_ASTRA.md) | What's solid and what's placeholder, the VFX hook contract, and how to drop it into the main build |
| [docs/SETUP.md](docs/SETUP.md) | A 10-minute Studio checklist |

## Files

| Path | What |
|---|---|
| `src/shared/Combat/Config.luau` | Every global number (windows, i-frames, rewind caps, charge rates) |
| `src/shared/Combat/Moves.luau` | Every move as data, the role kits, and the specials' numbers |
| `src/shared/Combat/Hitbox.luau` | Arc, circle and line geometry shared by server and client |
| `src/shared/Combat/Stats.luau` | Role stats, level scaling, **gear stats hook** |
| `src/shared/Combat/GearStats.luau` | **What every chest item does**: 17 types x 5 rarities ([docs/GEAR_STATS.md](docs/GEAR_STATS.md)) |
| `src/shared/Combat/LockOn.luau` | Target picking and cycling |
| `src/shared/Combat/Net.luau` | Remote names and every message shape |
| `src/shared/Combat/GearManifest.luau` | Copy of the gear kit's manifest (PR 66) |
| `src/server/Combat/CombatService.luau` | The rules (no Instances: testable headless) |
| `src/server/Combat/History.luau` | Position history for lag compensation |
| `src/server/CombatMain.server.luau` | Wiring into a place, plus the sandbox arena and enemies |
| `src/client/CombatClient.client.luau` | Input, lock-on, prediction, server events, minimal HUD |
| `src/client/Combat/CombatFx.luau` | **The VFX hook layer** and grey-box placeholders, hit-stop, numbers, life wisps |
| `src/client/Combat/Controls.luau` | Touch buttons, keyboard and gamepad |
| `src/client/Combat/Shapes.luau` | Draws hitbox shapes on the floor |
| `src/server/Save/` | **Save system** (roadmap item 7): session-locked DataStore saves, migrations, receipts. See `docs/SAVE.md` |
| `src/server/Hub/` | **Hub and matchmaking** (roadmap item 6): private run servers, cross-server Quick Play, rejoin, crew return. See `docs/HUB.md` |
| `tests/` | Lune harness and rule tests (`save.test.luau`: 34 save tests on a fake DataStore; `hub.test.luau`: 36 hub/matchmaking tests on a fake MemoryStore) |

## Commands

```sh
rojo build sandbox/ascension_combat/sandbox.project.json -o AscensionCombat_Sandbox.rbxlx
rojo serve sandbox/ascension_combat/sandbox.project.json      # port 34875
sandbox/ascension_combat/tools/run_tests.sh                    # needs Lune
```
