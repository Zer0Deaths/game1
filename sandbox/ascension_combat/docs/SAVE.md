---
title: Save System
updated: 2026-12-16
tags: [ascension, save, datastore, progression]
---

# Save System (roadmap item 7)

Every player's progress lives in **one DataStore record per player**, protected by a **session lock**. Only one server can write a save at a time, a chest open lands whole or not at all, and a save from a newer game version is never downgraded. Built by Claude Code on 16 Dec 2026 and tested headless with a fake DataStore (34 tests). It has **not** run in Studio or against live Roblox yet. Nothing was uploaded or published.

Code: `sandbox/ascension_combat/src/server/Save/` in the repo (branch `claude/project-thread-qcerfl`) and in `~/Desktop/Ascension/15_Save_System`.

| File | What it does |
|---|---|
| `SaveSchema.luau` | What a save holds, defaults, cleaning bad values, version upgrades (migrations) |
| `SaveStore.luau` | Session lock, load, save, commit, release, retries, receipts. No Roblox objects, so it's tested in Lune |
| `SaveService.luau` | Roblox wiring: join, leave, autosave every 60 s, shutdown, kicks, Robux receipts, Studio memory mode |
| `Collection.luau` | Owned-set tracking (`Sets`): records when a player completes a set |
| `tests/save.test.luau` | 34 tests with a fake DataStore |

## What is saved

The save keeps the live build's own field names, so existing `profiles[p].data` code keeps working. Fields the schema doesn't know are **kept**, not deleted (Found3, Dye2, WarriorRelic1, WarriorPick1 and so on).

| Area | Fields |
|---|---|
| Wallet (earned only) | `Marks`, `Shards`, `Keys` (Gilded), `MythicKeys`, `DivineChests` + `DivineCurses` (curse level of each unopened Divine chest) |
| Chests | `ChestsOpened`, `ChestPity {legendary, mythic}`, `Pity` (the live counter; `ChestPity.legendary` copies it), `ChestReveal` (an unfinished five-hit reveal) |
| Gear | `Inventory.gear` (item id → 1), `Inventory.slots` (equipped per role + armour), `Sets` (set → time completed) |
| XP and levels | `Warrior`, `Mage`, `Healer`, `Shield` = role XP (level comes from `Path.level`), `<Role>skill`, `<Role>ult` |
| Climb | `Best`, `Gate`, `Wins`, `Endless`, `Tide`, `Shadow`, `Sun` (aura layers), `CurseUnlock {egypt, japan, norse, rome}` (highest Curse allowed, 0 to 5) |
| Looks (Robux buys looks only) | `Tint`, `Dye1`..`Dye5`, `Cosmetics {owned, equipped}` |
| Meta | `Created`, `LastSeen`; the record also keeps the lock, save count and the last 100 Robux receipt ids |

## How it stays safe

- **Session lock.** When a server loads a player it writes its own lock into the record. Every save checks the lock inside the same `UpdateAsync`. Another server that wants the player waits for the lock to be released (on leave or shutdown). It only takes the lock over if the holder hasn't refreshed it for 3 minutes (crashed) or after 20 s of waiting (hung). After a takeover the old server's writes are refused and that copy kicks the player. Two servers can never both land progress.
- **No dupes on a crash mid-chest.** The key payment, the item, the pity counters and the reveal are in one record and written by one call. If the server dies before the write, the player still has the key and no item. If it dies after, they have the item and the reveal resumes where it was saved. A 300-case crash test checks that keys spent always equals chests opened.
- **Commit before showing.** `Save.commit(player)` writes now and waits. Call it after a chest open or a Robux purchase, before answering the client.
- **Retries.** Every DataStore call is retried 5 times with backoff (1, 2, 4, 8 s) and waits for request budget. During an outage the save stays in memory and the next autosave writes it.
- **Versions.** The record has a version number. Old saves are upgraded on load, in order. A save written by a newer server build is refused, with a "please rejoin" kick, so an old server never overwrites new data.
- **Old saves are imported.** The first time a player loads with no new record, the live build's old store `Ascension_Egypt_v1` is read once, read-only, and upgraded: Ankhs become Marks, Pity becomes the Legendary counter, the Curse unlock comes from the highest god layer, and everything else is kept. If that read fails, nothing is created, so an old save can't be hidden by a blank one.
- **Clean data.** Loaded values are cleaned: negative, NaN or infinite numbers, wrong types, equipped items you don't own, and reveals whose item isn't in the Bag are fixed or dropped. Instances and functions never reach the DataStore.
- **Size limit.** A save over Roblox's 4 MB key limit is refused and logged; over 3 MB is a warning.
- **Robux receipts.** Each purchase id is granted once, even when Roblox retries, and `PurchaseGranted` is only returned after the grant is saved.
- **Shutdown.** `BindToClose` releases every player within 25 s.
- **Studio.** Saves stay in memory, like the current build. To test real saves in Studio, turn on *Enable Studio Access to API Services* and set `workspace:SetAttribute("LiveSavesInStudio", true)`. They then go to a separate `_Studio` store, so tests never touch real players.

Claude's tuning, open to Jason's veto: lock takeover after 3 minutes stale or 20 s of waiting, autosave every 60 s, last 100 receipts kept, old Divine chests with no recorded curse count as Curse 1, a player who can't load is kicked with a rejoin message rather than playing without saves.

## Tests

`sh sandbox/ascension_combat/tools/run_tests.sh` now runs 140 tests (34 new). The save tests cover: defaults, cleaning, the old-store import, refusing newer and corrupt records, retries, writes that land but report an error, `UpdateAsync` running twice, budget waits, overlapping saves, lock hand-over, takeover from a hung or crashed server, a failed release, a racing double load, chest crashes (plus the 300-case fuzz), receipts, shutdown, the size limit, erase and set completion.

## For Astra: how to wire it into the Convergence build

Read this note, [[Reward Chests]] and [[Gear Stats]] first. Only `src/server/init.server.luau` and `src/server/Treasury.luau` change; Claude edited nothing in the Codex build.

1. **Copy the code.** Copy `15_Save_System/Save/` to `sandbox/ascension_combat/src/server/Save/` in the working project. Add this to `default.project.json` under `ServerScriptService`: `"Save": { "$path": "sandbox/ascension_combat/src/server/Save" }`. `Collection.luau` needs `ReplicatedStorage.Chests`, so only require it once the chest code from [[Reward Chests]] is mapped.
2. **Start it** near the top of `init.server.luau`:
   ```lua
   local Save = require(game.ServerScriptService.Save.SaveService)
   Save.start()
   ```
3. **Delete the old save code:** the `saveStore` block (about line 39), the body of `save(p)`, the autosave loop and the `BindToClose` (about lines 141 to 151). Keep a `save` name for the existing calls:
   ```lua
   local function save(p) return Save.commit(p) end
   ```
4. **Load in `added(p)`.** Replace the `GetAsync` block with:
   ```lua
   local d = Save.waitFor(p)
   if not d then return end -- they left, or were kicked because saves are down
   a.data = d
   d.Inventory = Treasury.restore(d.Inventory) -- keeps the catalogue check
   a.loaded = true
   ```
   **Never replace `profiles[p].data` with a new table after this.** Edit its fields, as the code does now. The save system writes that exact table.
5. **Leaving.** In `PlayerRemoving`, remove `save(p)`. SaveService releases the save itself.
6. **Chest opens: commit before the reveal.** In `Treasury.bind`, replace `task.defer(save,p)` with a waited commit before `return result`:
   ```lua
   if action == "open" then Save.commit(p) else task.defer(save, p) end
   ```
   With `ChestService` (the five-hit chest), do the same after `ChestService.open`, then call `Collection.refresh(d, os.time(), { d.ChestReveal.item })`. The hits need no commit. On join, if `ChestService.resume(d)` returns something, show the reveal from there.
7. **Curse picker.** Allow Curse 0 to `d.CurseUnlock.egypt`. When a god is beaten on Curse c, set `d.CurseUnlock[tower] = math.max(d.CurseUnlock[tower], math.min(5, c + 1))`. `Tide`/`Shadow`/`Sun` stay as the aura layers.
8. **Keys.** Mythic keys go in `d.MythicKeys`. When a cursed god gives a Divine chest, also add the curse level: `table.insert(d.DivineCurses, curse)`.
9. **Robux (looks only).** When purchases are switched on:
   ```lua
   MarketplaceService.ProcessReceipt = function(info)
       return Save.receipt(info, function(d) d.Cosmetics.owned[LOOK_FOR[info.ProductId]] = 1 end)
   end
   ```
   Never grant Marks, keys, Shards, chests or gear from a receipt.
10. **New fields later** (levelling and auras, side quests): add the default to `SaveSchema.defaults()`. If an old value has to change shape, raise `SaveSchema.VERSION` and add `MIGRATIONS[n]`. Never edit a migration that has shipped. Run the tests.
11. **Test in Studio** with live saves on (see Studio above): join, earn Marks, open a chest, Stop, Play again and check everything came back. Then open a chest and stop the server during the reveal. On the next Play the key must be spent, the item in the Bag and the reveal resumable. Close Studio afterwards.

Nothing here uploads, publishes or turns on Robux purchases.

Back to [[Ascension Hub]] · [[Decision Log]]
