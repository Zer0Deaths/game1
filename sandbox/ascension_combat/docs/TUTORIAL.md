# First Ascent tutorial: server code

Roadmap item 11. The design and the 12 mock frames are in the vault: `Ascension/Design/First Ascent Tutorial.md` (approved by Jason, 17 Dec 2026). This is the hard part: step tracking, the save field, the scripted room and the one-time chest. Astra builds the room, the prompt UI and the polish on top.

## Files

| File | What it does |
|---|---|
| `src/shared/Tutorial/TutorialConfig.luau` | Steps 0 to 10 with prompt text and the HUD button to pulse, each role's trick line, hints, lobby guides, funnel numbers, the room's foes and their moves, room points |
| `src/server/Tutorial/TutorialService.luau` | Progress on `d.Tutorial`: role pick, complete a step, skip, crew-invite skip, the free chest, equip/keep, START CLIMB, first-run hints, the lobby guide, the hint watcher |
| `src/server/Tutorial/ThresholdDirector.luau` | Runs The Threshold on a `CombatService`: spawns each step's foes, watches the combat events, holds the first slam, can't-die, ult at 70, grants the chest |
| `src/server/Chests/ChestService.luau` | New `grant(d, role, chestId, rng)`: a free chest from the server, same first-chest rule (Rare or Epic, any weapon or armour) |
| `src/server/Save/SaveSchema.luau` | New `Tutorial` field. A save from before the tutorial (any XP, chest, floor, win or gear) is marked done, so veterans never see it |
| `tests/tutorial.test.luau` | 30 tests, in `tools/run_tests.sh` (170 in all) |

## The save field

```
Tutorial = { v = 1, step = 0..10, done, skipped, chest, item, firstRun, hints = { id = times }, guided = { web, loadout, climb } }
```

No schema version bump: unknown fields are kept and `sanitize()` fills this one. `chest = true` is set in the same change as the chest open, so commit the profile right after (as after any chest open).

## What the room does

| Step | Director |
|---|---|
| 0 role | the client sends the pick: `TutorialService.pickRole(d, role)`, then add the player to combat with that role |
| 1 move | done after 12 studs from where the step began |
| 2 attack | 3 scarabs; done when all 3 die |
| 3 lock | 2 scarabs plus a jackal behind them. Done when the player locked the jackal (NEXT) and it died. A jackal killed without the lock comes back |
| 4 dodge | Tomb Guard. When it reaches the player it HOLDS: emits `tutorial {kind="hold"}` and freezes until DODGE, then the slam lands 0.1 s later, inside the dodge. One real dodge through a later slam (no damage) ends the step |
| 5 trick | same guard on a 1 HP floor until the trick: Warrior parry, Shield reflect (or 3 blocks), Mage Blink then a Lance hit, Healer heals Sefet (a hurt ally foes can't target). Then the guard can die |
| 6 skill | a pack of 6. One skill cast must hit 3 (or 3 casts; Shield: a Bulwark block). A pack killed without that comes back |
| 7 ult | Gate Sentinel, ult meter set to at least 70 |
| 8 chest | the server grants a free Wayfarer through `ChestService.grant`. The client plays the normal five-seal reveal (`ChestService.hit`/`skip`); call `TutorialService.chestFinished(d)` after the last seal |
| 9 equip | client answers the card: `TutorialService.answerCard(d, "equip" or "keep", equippedItem)`. Run the game's own equip first; a weapon for another role can only be kept |
| 10 climb | `TutorialService.startClimb(d)`, then the normal floor 1 join |

All through the prologue the player can't go down: health floors at 1 and refills below 25%.

## Wiring it (Astra)

1. On join, after the save loads: if the player came from a crew invite, call `joinedByInvite(d)`; otherwise if `shouldRun(d)` is true, send them to The Threshold.
2. In The Threshold, make one `CombatService` per prologue player (or share one; the director only touches its own foes). Create `ThresholdDirector.new(cs, { player, role, data, nextId, rng, origin, onResult })`, call `dir:begin()`, forward every adapter `emit` to `dir:event(kind, payload)` and call `dir:tick()` on Heartbeat.
3. `onResult(result)`: commit the profile through `SaveService`, and when `result.funnel` is set call `AnalyticsService:LogOnboardingFunnelStepEvent(player, result.funnel, result.funnelName)`. Log step 1 ("Joined") yourself on arrival.
4. Client: show `tutorial` events. `prompt` = the banner plus a pulse on `prompt.button` (`stick`, `attack`, `lock`, `dodge`, `skill`, `ult`), pips = `prompt.pips` of `prompt.of`, SKIP TRAINING when `prompt.canSkip`. `hold` = keep the amber ring up and freeze the guard's pose. `release` = play the slam. `repeat` = the same prompt, bigger pulse. `nice` = a short tick. `refill` = a soft heal flash. `chest` = open the chest stage (or resume it). `done` = hide everything.
5. Remotes from the client: pick role, skip, equip/keep, START CLIMB. Rate-limit them like the shop remotes. Never let the client report kills, dodges or chest results.
6. First run: make a `TutorialService.watch(id, now)` per player, feed it the combat emits and `:tick(now, skillReady, usedSkill)`, and use `runHint(...)` for Blessing, level up, first god and wipes. Show a hint only if `canHint(d, id)`, then call `shown(d, id)`. Call `runEnded(d)` when the first run ends.
7. Lobby: on each return, `lobbyGuide(d, webPoints, betterGear)` gives `web`, `loadout` or `climb` (or nil). Show it, then `guided(d, id)`.
8. Settings: Replay training = a director on a copy of the data with `step = 1` that is never saved, and stop it at step 8 (no chest).

Room points are in `TutorialConfig.POINTS` relative to `origin`. Move them to match the built room. The room's foe models: dress them as Astra's Scarab, Jackal Sentinel, Tomb Guard and Gate Sentinel (`spec.model`).

Not tested in Studio or on a phone yet.
