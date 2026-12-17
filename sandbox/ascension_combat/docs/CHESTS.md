# Reward chests: five seals (roadmap item 4)

16 Dec 2026. Jason's brief: hit the chest five times; any hit may or may not raise its
rarity (Common, Rare, Epic, Legendary, Mythic) and you can't tell which hit will do it.
Inspired by tap-to-open card-game chests, but our own: an Egyptian reliquary with five
seals, one broken per hit. Power gear inside (Jason, 15 Dec), so **earned only**.

## Files

| File | What it is |
| --- | --- |
| `src/shared/Chests/ChestConfig.luau` | Every number: chests, per-hit chances, pity, Shards, role bias. `validate()` refuses Robux prices or non-earned sources. |
| `src/shared/Chests/ChestOdds.luau` | Exact final odds, the hit sampler, the odds card text, pity counters. Pure functions. |
| `src/shared/Chests/ChestLoot.luau` | Picks the item once the rarity is known; no Legendary/Mythic repeats; item card lines from `GearStats`. |
| `src/shared/Chests/ChestRewards.luau` | What floors and gods pay toward chests, by tower (Marks multiplier, Gilded and Mythic key chances, Divine on Cursed kills). |
| `src/server/Chests/ChestService.luau` | `open / hit / skip / resume / cards` on the saved profile table. No Instances. |
| `tests/chests.test.luau` | 25 rule tests (in `tools/run_tests.sh`). |
| `tests/chests.sim.luau` | Prints every chest card and simulates 2,000 players x 80 h. |
| `tools/export_chest_data.luau` | JSON of the numbers and 144 item cards, used by the mock. |
| `docs/chest_reveal_mock.html` | Clickable reveal mock (open in a browser). Not the game UI. |

## The rules

1. **Five hits, always.** Each hit raises the chest one step with the chance for the rarity
   it is at. Every hit at a given rarity has the same chance, so no hit is "the lucky one".
2. **Decided at open.** The server draws all five hits and the item when the chest is opened,
   puts the item in the Bag and charges for it. The client gets one hit per `hit()` call, so
   nobody can read ahead, and closing the game mid-reveal loses nothing and rerolls nothing.
   `resume()` picks up an unfinished reveal; `skip()` shows the rest at once.
3. **Promises without a tell.** A chest that must end at a rarity (Divine, pity, first chest)
   draws its hits from the promised distribution hit by hit, so the upgrades can land on any
   seal with the right odds. Nothing is bolted onto hit 5.
4. **Pity.** Legendary or better within 40 chests, Mythic within 150, counted across all
   chests. The odds card switches to the promised odds before you open it.
5. **First chest.** A player's first chest ever is always **Rare or Epic** (Jason, 17 Dec): `FIRST_CHEST` = rare is the floor and `FIRST_CHEST_MAX` = epic the ceiling, so gear doesn't carry a new player past the first gods. The item can be any weapon (any role's) or any armour, from any tower; the reveal card offers a role switch if it's another role's weapon. A first Wayfarer shows Rare 75% / Epic 25% on its card; a first Gilded Rare 57.8% / Epic 42.2%. The cap doesn't touch chests that start at Epic or above.
6. **Duplicates.** An item is `tower:kit:variant:rarity` (720). Legendary and Mythic never
   repeat while the pool has one you don't own. Common/Rare/Epic repeats pay 5/15/40 Shards
   (Legendary 120, Mythic 300 once a set is complete). Shard Shop prices unchanged (30 to 1,800).
7. **Role bias.** Half the drops come from your role's weapon kit or armour.
8. **Earned only (Jason, 16 Dec: "Robux buys looks only").** Sources are `marks`, `godKey`,
   `cursedGod` and `mythicKey`; anything else fails `validate()`, as does a `robux`,
   `productId` or `gamePassId` field on a chest. Since 26 May 2026 Roblox treats anything
   random bought directly or indirectly with Robux as a paid random item: odds for every
   outcome, pity effects shown, and blocked for players where `ArePaidRandomItemsRestricted`
   is true (UK, Brazil, Netherlands, Belgium, Australia named). Earned-only keeps us out.
9. **Harder towers pay more.** Unlock order Egypt, Japan, Norse, Rome (`ChestRewards`).

## The numbers (what the chest card shows)

| Chest | How you get it | Starts | Chance one hit lifts it | Final odds |
| --- | --- | --- | --- | --- |
| Wayfarer | 500 Marks | Common | C 10%, R 15%, E 15%, L 10% | C 59%, R 29.4%, E 9.77%, L 1.72%, M 0.101% |
| Gilded | 1 Gilded key or 4,000 Marks | Rare | R 13%, E 14%, L 10% | R 49.8%, E 36.4%, L 12.3%, M 1.5% |
| Divine | Cursed god kill | Epic, promised Legendary+ | E 20%, L 3% (+1% per Curse level above 1) | Curse 1: L 92.9%, M 7.1%; Curse 5: L 84.2%, M 15.8% |
| Mythic | 1 Mythic key only | Epic, promised Legendary+ | E 35%, L 15% | L 64.9%, M 35.1% |

Wayfarer matches the GDD's shown Temple odds (60/28/10/2/0.1).

## Tower rewards (ChestRewards)

| Tower | Marks x | Gilded key per god kill | Mythic key per god kill |
| --- | --- | --- | --- |
| Egypt | 1.0 | 45% | 1.5% |
| Japan | 1.4 | 60% | 2.5% |
| Norse | 1.8 | 75% | 3.5% |
| Rome | 2.2 | 90% | 5% |

Floors keep the live formula (10-20 Marks x god tier) times the tower. Gods pay 150/300/500 x
the tower. A Cursed god drops a Divine chest instead of rolling a Gilded key, and adds 0.5%
per Curse level to the Mythic key chance. This replaces "a key on every god kill".

## Sim (2,000 players per case)

A run is 9 floors + a god, about 35 minutes, cycling the tower's three gods; one run in four
Cursed (curse 1-3). Assumptions until real play data.

| Tower | Common chests/h | Better chests/h (saver) | Mythic keys/10h | Legendary+/10h | Mythic items/10h |
| --- | --- | --- | --- | --- | --- |
| Egypt | 2.0 | 1.03 (1.30) | 0.28 | 5.8 | 0.58 |
| Japan | 2.8 | 1.26 (1.60) | 0.46 | 6.4 | 0.75 |
| Norse | 3.6 | 1.46 (1.91) | 0.69 | 7.1 | 0.89 |
| Rome | 4.4 | 1.69 (2.23) | 0.90 | 7.7 | 1.00 |

"Better" = Gilded + Divine + Mythic. "Saver" spends Marks on Gilded instead of Wayfarers.
New player journey (Egypt to 10 h, Japan to 25 h, Norse to 45 h, Rome): first Legendary median
3.5 h (unluckiest 10%: 7 h), first Legendary weapon for your role 5.8 h, first Mythic 14 h
(unluckiest 10%: 36 h). Pity delivers 1-2% of Legendaries: it's the safety net, not the source.

## Open calls (Jason's veto)

- Per-hit chances, pity 40/150, first-chest Rare to Epic, Divine curse scaling.
- Gilded no longer has Commons (the old card had 15%) and costs 4,000 Marks (was 1,500).
- Key chances and tower multipliers; one Cursed run in four is a guess.
- Mythic pity counts chests, so a player who opens few chests waits longer in hours.
- 50% role bias (kept from the live build).

## For Astra (UI owner)

The UI asks the server; the server decides. Wire the Treasury `open` action to
`ChestService.open(d, role, chestId, pay, rng)` (rng = `function() return random:NextNumber() end`),
then one `hit` RemoteFunction call per tap returning `{ hit, rarity, up }`; the fifth also
returns `item`, `duplicate`, `shards`, `pity` and `card` (name + GearStats lines). Show the
odds card from `ChestService.cards(d)`, which already includes pity and the first-chest
promise. Keep the per-tap animation short and never block on it: the result is already saved.
Replace the god-kill `d.Keys += 1` and `DivineChests += 1` in `reward()` with
`ChestRewards.grant(d, ChestRewards.clear(tower, tier, boss, curse, rng, int))`, and floor
Marks with the same call (it applies the tower multiplier). Profile fields added:
`MythicKeys`, `ChestPity { legendary, mythic }`, `ChestReveal`, `ChestsOpened`,
optional `DivineCurses` (list of curse levels, one per Divine chest). The old `Pity` number is
read once and kept in step. Readability: each hit's result is also text (rarity name), the
upgrade ring respects Reduce Motion, and no full-screen flash.
