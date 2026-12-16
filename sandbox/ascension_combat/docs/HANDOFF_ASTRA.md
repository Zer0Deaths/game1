# Handoff to Astra: the combat core

Jason's plan: the hard systems get built properly here, and Astra does the finishing. This note says what's solid, what's placeholder, and how to drop it into the main Ascension build without losing anything.

## What's solid (don't rewrite it, tune it)

- **CombatService** (`src/server/Combat/CombatService.luau`): server-authoritative rules, lag-compensated player hits, defender-favoured enemy hits, i-frames, parry, blocks that cover allies, perfect block and reflect, stagger and flinch, ultimate charge, heal-by-damage, downs and revives, and the four role kits at launch scope.
- **34 headless tests** (`tests/combat.test.luau`, run with `tools/run_tests.sh`). If you change a rule, change its test. If a test breaks, the rule broke.
- **Data-driven moves** (`Moves.luau`). Adding Skill 2 or 3, Ultimate 2 or a boss attack is a new row, plus a `special` handler only if it does something new.
- **The gear hook** (`Stats.luau`). Gear ids from the shop flow straight into combat stats.

## What's placeholder (yours to polish)

| Thing | Now | Polish |
|---|---|---|
| Move VFX | Grey-box: the exact hitbox shape flashes in the role colour | `CombatFx.register(fxName, handler)` per move. Keep sizes from Hitbox data (visual size = hitbox) |
| Enemy telegraphs | Red fill plus a white timer growing to the edge | Recipes 3 and 4 in the vault. Keep red for enemies only |
| Animations | None (no uploads allowed) | Play them in each fx handler. Hit-stop already freezes every Animator track on hits involving you |
| Sound | None | Play on the server's `move` start and `hit` events. Audio uploads are paused (DRONE takedown) |
| HUD | Minimal bars | PR 67's HUD reads the attributes this server already writes (see below) |
| Touch buttons | Plain circles | PR 67's action cluster: call the same `onPress`/`onRelease` |
| Enemy models | Blocks with eyes | Any model with a `CombatId` attribute in `workspace.Targets` |

## Fx hook contract

```lua
local Fx = require(path.to.CombatFx)
Fx.register("mage.glyph_orb", function(ctx)
	-- ctx.payload: start, origin, facing, aim, rank, timeScale, target, seq
	-- ctx.def: the Moves row (hits[i].at, hits[i].shape, ...)
	-- ctx.at(t): server time of move-relative time t
	-- ctx.model, ctx.isLocal (allies should play quieter: 50% particles, 60% opacity)
	local stop = GlyphOrbVfx.play(...) -- PR 65 module, timed with ctx.at(def.hits[1].at)
	return stop -- called if the move is cancelled or replaced
end)
```

Every `fx` name is listed in `Moves.luau`: `warrior.crescent`, `warrior.crescent_wide`, `warrior.overhead`, `warrior.dash`, `warrior.lunge`, `warrior.warpath`, `mage.bolt`, `mage.lance`, `mage.blink`, `mage.glyph_orb`, `mage.pillar`, `shield.bash`, `shield.charge`, `shield.brace`, `shield.bulwark`, `shield.aegis`, `healer.strike`, `healer.strike_rise`, `healer.siphon`, `healer.step`, `healer.ankh`, `healer.sanctuary`, `enemy.swing`, `enemy.slam`.

Server reactions arrive as events: `hit` (kinds `damage`, `heal`, `block`, `parry`, `perfect`, `reflect`, `immune`), `stagger`, `flinch`, `zone`, `beam`, `channel`, `buff`, `down`, `revive`, `death`. `heal.pos` is the enemy the life came from, so draw the life wisp from there.

## Dropping it into the main build (the Codex project in Documents/Codex/.../Ascension)

That build already plays. Its `src/server/init.server.luau` runs encounters, boss rotations and progression, and its combat is distance checks against the nearest enemy, with damage applied the instant you press. Its enemies are already position tables rendered by the client, which is exactly what CombatService's adapter expects. Suggested order:

1. Copy `src/shared/Combat` to `ReplicatedStorage.Combat` and `src/server/Combat` beside the server script.
2. Create one CombatService per encounter. In the adapter, `position(e)` returns the encounter's `e.pos` for enemies and the character root for players. `setEnemyPosition` writes back to the encounter table.
3. Replace `hit()` / `damage()` / the `attack`, `dodge`, `skill` and `ult` branches of `Action.OnServerEvent` with `service:intent(...)`. Keep the encounter director (`warnAttack`/`resolve`) but express each boss attack as a `Moves` row with `telegraph = true`. Then dodge, parry, block and grace apply to bosses automatically.
4. Keep the god mechanics that aren't plain damage (Weighing of the Heart, Death Roll grab, Ra's shade) in the director. Route their damage through `service:damagePlayer` so defences stay consistent.
5. Replace `Path.build` stats with `Stats.compute`, or feed talents and relics into it as more multipliers.
6. Move names: the main build still uses GDD names (Berserk, direct-heal Ankh). The move sets doc replaced them (Warpath, heal-by-damage Ankh and Sanctuary), and this core follows the doc.

## HUD contract (PR 67) already filled by CombatMain

Player attributes: `Role`, `Level`, `HP`, `MaxHP`, `Ult`, `SkillReadyAt`, `DodgeReadyAt`, `DownUntil` and `Mode`. Each enemy in `workspace.Targets` has `Title`, `HP`, `MaxHP`, `Stagger`, `IsBoss`, `StaggeredUntil`, `Telegraph`, `TelegraphAt`, `Phase` and `Phases`. All times are `GetServerTimeNow()`.

## Rules not to break

- Never move the player's camera. That means no shake and no FOV kick on your own camera (Jason, move sets doc). Sell hits with hit-stop, world shockwaves and target reactions.
- Red is reserved for enemies and bosses.
- Visual size equals hitbox. If a tier makes a move bigger, change `Config.RANK_SIZE`, not just the effect.
- No uploads or publishing without Jason's OK.

## Not done, and why

- **Not run in Studio.** I worked from a cloud container without Studio, and Jason asked for no screen control. The rules are proven headless; feel, animation timing and phone performance need Studio and a phone. See `SETUP.md`.
- **Skills 2 and 3 and Ultimate 2** per role are out of launch scope (move sets doc). They're rows to add.
- **Skill Points and earning ranks** are progression (roadmap item 6). Combat already reads `ranks`.
- **Enemy pool and scaling** belong to roadmap item 3 (tower floors). The sandbox enemies are test targets.
