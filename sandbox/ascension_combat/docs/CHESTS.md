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
| `src/server/Chests/ChestService.luau` | `open / hit / skip / resume / cards` on the saved profile table. No Instances. |
| `tests/chests.test.luau` | 22 rule tests (in `tools/run_tests.sh`). |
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
5. **First chest.** A player's first chest ever is promised Epic or better (`FIRST_CHEST`).
6. **Duplicates.** An item is `tower:kit:variant:rarity` (720). Legendary and Mythic never
   repeat while the pool has one you don't own. Common/Rare/Epic repeats pay 5/15/40 Shards
   (Legendary 120, Mythic 300 once a set is complete). Shard Shop prices unchanged (30 to 1,800).
7. **Role bias.** Half the drops come from your role's weapon kit or armour.
8. **Earned only.** Sources are `marks`, `godKey` and `cursedGod`; anything else fails
   `validate()`, as does a `robux`, `productId` or `gamePassId` field on a chest.

## The numbers (what the chest card shows)

| Chest | How you get it | Starts | Chance one hit lifts it | Final odds |
| --- | --- | --- | --- | --- |
| Wayfarer | 500 Marks | Common | C 10%, R 15%, E 15%, L 10% | C 59%, R 29.4%, E 9.77%, L 1.72%, M 0.101% |
| Gilded | 1 god key or 1,500 Marks | Rare | R 13%, E 14%, L 10% | R 49.8%, E 36.4%, L 12.3%, M 1.5% |
| Divine | Cursed god kill | Epic, promised Legendary+ | E 20%, L 5% (+1% per Curse level above 1) | Curse 1: L 88.5%, M 11.5%; Curse 5: L 80.1%, M 19.9% |

Wayfarer matches the GDD's shown Temple odds (60/28/10/2/0.1). Rare-and-up climb a little
more readily than Common, so a chest that has started glowing feels hot.

## Sim (2,000 players x 80 h, live build earn rates)

Earn model from the Convergence build's `reward()`: a 35-minute run of 9 floors (10-20 Marks
x tier) and a god (150/300/500 Marks + 1 key); tier 1 to 3 h, tier 2 to 10 h, tier 3 after;
from 15 h one run in three is Cursed (Divine chest, curse 1-3). Assumptions until real data.

| | Spends Marks on Wayfarers | Saves Marks for Gilded |
| --- | --- | --- |
| Chests per hour | 5.1 | 3.2 |
| First Legendary, median / unluckiest 10% | 2.3 h / 8.2 h | 2.3 h / 7.0 h |
| First Legendary weapon for your role | 4.7 h / 14.6 h | 4.7 h / 13.4 h |
| First Mythic | 16.9 h / 32.1 h | 16.3 h / 29.2 h |
| Legendary+ per 10 h (share from pity) | 7.7 (1%) | 8.5 (0%) |
| Shards per hour | 37 | 34 |

**Finding:** the live economy gives ~5 chests an hour, twice the GDD's target (a Wayfarer
every 25 minutes), mostly because every god kill gives a Gilded key. With that flow pity
almost never fires; it's the safety net for Marks-only and early players. If chests feel
too generous in playtests, cut the key flow (e.g. a key on a god's first clear per day)
before touching the odds.

## Open calls (Jason's veto)

- Per-hit chances, pity 40/150, first-chest Epic, Divine curse scaling.
- Gilded no longer has Commons (the old card had 15%).
- God key per kill (economy, Astra's build).
- 50% role bias (kept from the live build).

## For Astra (UI owner)

The UI asks the server; the server decides. Wire the Treasury `open` action to
`ChestService.open(d, role, chestId, pay, rng)` (rng = `function() return random:NextNumber() end`),
then one `hit` RemoteFunction call per tap returning `{ hit, rarity, up }`; the fifth also
returns `item`, `duplicate`, `shards`, `pity` and `card` (name + GearStats lines). Show the
odds card from `ChestService.cards(d)`, which already includes pity and the first-chest
promise. Keep the per-tap animation short and never block on it: the result is already saved.
Profile fields added: `ChestPity { legendary, mythic }`, `ChestReveal`, `ChestsOpened`,
optional `DivineCurses` (list of curse levels, one per Divine chest). The old `Pity` number is
read once and kept in step. Readability: each hit's result is also text (rarity name), the
upgrade ring respects Reduce Motion, and no full-screen flash.
