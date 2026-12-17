---
title: Side quests (Omens, First Blood, Weekly Trial, Petitions)
status: approved by Jason 17 Dec 01:04. Code and tests built in the sandbox; not wired into the Convergence build
date: 2026-12-17
tags: [ascension, progression, quests, retention]
---

# Side quests: why you come back between climbs

> **Approved 17 Dec 2026 (01:04).** Defaults kept: 00:00 UTC reset, a full Gilded key for First Blood, the Trial as an opt-in rule on a floor-1 climb, Petition titles and engravings never sold. Astra: build from **For Astra** at the bottom.

![[Side_Quests_board.png]]

Roadmap item 9. Builds on [[Floor Rewards]], [[Reward Chests]], [[Levelling and Auras]], [[Every Run Starts at Floor 1]], [[Save System]], [[Hub and Matchmaking]] and the vault's [[Progression and Return Loops]] (timed restocks yes, punishing absence no).

**The problem.** Astra's build has no quests at all. The only reason to come back tomorrow is "climb again". The GDD promised 3 dailies and a Weekly Trial, but a plain "kill 50 mobs" checklist is what every Roblox game has. It keeps people for a week, then it's a chore.

**The answer: four layers, each on its own clock, all done inside normal climbs.** No separate menu grind, and nothing can be skipped with Robux.

| Layer | Clock | What it is | What it pays (Egypt) |
|---|---|---|---|
| **Daily Omens** | Every day, 00:00 UTC | 3 small goals inside your climbs: a Hunt, a Craft (play well or differently), a Trial (a god or a deep run) | 550 Marks + 500 role XP a day, about 25 min of Medium play |
| **First Blood** | Every day | The first god you kill each day on Medium or Hard | 1 Gilded key |
| **Weekly Trial** | Every Monday | One twisted rule for everyone that week. Tick "Take the Trial" at the gate, climb from floor 1, beat any god with it on | 1 Divine chest, once a week |
| **Petitions** | Once, forever | A 3-step questline for each god, found inside runs. Ends in an empowered rematch | A title and weapon engraving nobody can buy, the god's Relic, 2 Gilded keys, 2,100 Marks, 1,500 XP |

## 1. Daily Omens

Three Omens a day, one from each slot. A Hunt takes about 10 minutes, a Craft about 20, a Trial about 40, so one normal session clears all three.

| Slot | Pool (the player gets one) | Pays |
|---|---|---|
| **Hunt** | Slay 40 foes · Clear 4 floors · Clear an Elite floor · Land 20 skills · Take a Blessing at a Shrine | 100 Marks, 100 XP |
| **Craft** | Dodge 15 attacks at the last moment · Clear 2 floors without taking a hit · Unleash 3 ultimates · Stagger 6 enemies · Clear 4 floors with a role 10+ levels below your best · Clear 5 floors in a crew of 2+ | 175 Marks, 150 XP |
| **Trial** | Defeat a god · Reach floor 15 in one run · Defeat a god with nobody falling · Defeat a god on Hard · Defeat a Cursed god | 275 Marks, 250 XP |

- **Pay scales with your best tower** (Japan x1.4 Marks / x1.3 XP, Norse x1.8 / x1.6, Rome x2.2 / x2), so dailies stay worth doing at level 45.
- **Paid the moment they finish**, in the run. Nothing to claim, so a disconnect never eats a reward.
- **Missed a day? Yesterday's Omens wait.** Unfinished Omens stay, and logging in adds today's and yesterday's. The board holds 6 at most. No streaks to lose, no punishment for a weekend away.
- **One free reroll a day**, on an untouched Omen. Never sold.
- **You're only offered what you can do.** A new player never gets "Defeat a god on Hard". The second-role Omen only appears after level 12, and it pushes players into the Veteran boost, which crews need (more Shields and Healers).
- Every Omen except "crew" can be done solo by any role. The crew one is there on purpose: it nudges solos into Quick Play.
- Omens count on every difficulty, Easy included. They're the casual layer.

## 2. First Blood of the Day

The first god you kill each day on **Medium or Hard** drops a guaranteed Gilded key. Floor Rewards left this budget for item 9. Easy doesn't count, so the Easy Sobek farm stays shut.

## 3. Weekly Trial

You said every run starts at floor 1, so there's **no boss-only trial mode**. Instead, one rule changes every Monday for everyone (so Discord and crews talk about the same thing):

| Rule | What it does |
|---|---|
| Glass Gods | Gods hit 50% harder but take 30% more damage |
| Swift Judgement | Everything attacks 25% faster. Telegraphs never drop under 0.6 s (vault readability rule) |
| Iron Pact | No revives. Your crew deals 25% more damage |
| Sun Tax | Skills cool down 30% slower, ultimates charge 50% faster |
| The Horde | Every floor brings a second wave. Gods summon guards each phase |
| Blood Price | Healing halved. Every kill heals the killer 2% |

The crew ticks **Take the Trial** at the gate. The rule is on for the whole run, and the first god they beat on Medium or Hard pays **one Divine chest**, once a week. It unlocks after your first god. Replays are allowed, the chest pays once. A run that started before Monday's reset still pays for its own week. The same rule never comes up two weeks running.

## 4. Petitions (the real side quests)

This is the part that isn't generic. Each god has a questline from a hub NPC that opens **the first time you beat that god**, and every step happens **inside a normal climb**:

1. **Find.** A glowing Omen site sometimes appears on a normal combat floor (18% a floor; the 5th eligible floor without one always gets one; one a run). Touch it.
2. **Carry.** You start each run bearing the god's relic, shown on your back to the crew. Clear floors without falling. If the bearer falls, the relic slips away and the count restarts. The crew has a reason to protect one player.
3. **Challenge.** The relic **calls its god**: your crew's next god floor is that god, empowered. That fixes the random god roll problem: you never wait on luck to meet the right god.

| God | Petition (giver) | Find | Carry | Challenge |
|---|---|---|---|---|
| Sobek | **The Drowned Oath** (the Ferryman) | the Drowned Shrine | Oath-stone through 3 floors | Sobek Oathbound: +30% HP, enraged from half health |
| Anubis | **The Unweighed Heart** (the Scribe) | 3 Heart Scarabs, one a run | Feather of Truth through 2 Elite floors | Anubis +20% HP, and nobody in the crew may fall |
| Ra | **The Last Dawn** (the Sun Priestess) | 3 Sun Braziers, one a run | Sun-Disc through 4 floors | Ra +25% HP, +15% damage, on Hard or at Curse 1+ |

- Steps 1 and 2 pay 300 Marks each. The finish pays **title** (Oathkeeper of the Nile, Weigher of Hearts, Bringer of the Last Dawn), a **weapon engraving**, the god's **Relic** (300 Shards if you have all 5), **2 Gilded keys**, 1,500 Marks and 1,500 XP (x tower).
- **Titles and engravings are earned-only.** Robux can buy gear now, so these become the flex money can't touch: the same idea as aura tiers.
- **Crews:** everyone on the same step progresses together. A crew mate without that step who's there at a site gets 100 "Witness" Marks, so helping a friend is never wasted.
- Every new tower adds three Petitions, so each content drop ships its own side story.

## The money line (checked in code)

Chests, keys, Marks and Shards stay earned-only, so:
- **Nothing in quests is sold:** no paid rerolls, no skips, no "complete now", no Ascent Pass quest skips.
- **Bought XP or Marks boosts never multiply quest pay.** Quests pay straight into the save, outside the boosted floor path.
- `QuestConfig.validate()` refuses any reward that isn't Marks, XP, keys, Mythic keys, Divine chests, Shards, a Relic, a title or a cosmetic. `QuestService` refuses again at payout (a test tries to pay `robux` and `gems`).

## What it does to the economy (Medium, Egypt)

| Plays a day | Wayfarer chests a day (before, then with quests) | Better chests a day (Gilded + Divine) | Role XP |
|---|---|---|---|
| 30 min | 1.4, then **2.5** | 0.6, then **1.8** | +80% |
| 1 h | 2.7, then **3.8** | 1.2, then **2.4** | +40% |
| 2 h | 5.4, then **6.5** | 2.5, then **3.6** | +20% |
| 3 h | 8.1, then **9.2** | 3.7, then **4.8** | +13% |

Quests are a daily boost, worth the most to short sessions. That's the point (Roblox ranks play days per user highly). Per hour of play it stays inside your bands for 2 h+ players (commons about 3/h, better chests about 1.8/h). For a 30-minute player it's about 1.8 better chests a day, mostly from First Blood. If that's too generous, the lever is First Blood at a 50% key chance. Petitions are one-off: about 6,300 Marks, 6 keys and 4,500 XP for all three Egypt ones.

Hours to level 50 barely move (dailies are capped). A 1 h/day player gets about 40% more XP a day early on, which matters most in the first week, where retention is decided.

## Settled by default (say if you want any changed)

1. Reset at **00:00 UTC** (midnight UK in winter). Weeks start Monday.
2. **First Blood pays a full Gilded key** on Medium or Hard.
3. **Weekly Trial is an opt-in rule on a normal floor-1 climb**, not a boss-only mode.
4. **Petition titles and engravings are never sold.**
5. Omens are paid instantly, missed days wait (up to 6 on the board), 1 free reroll a day.

## For Astra (wiring into the Convergence build)

The code is in `~/Desktop/Ascension/31_Side_Quests/code`. The server decides everything. The client only shows what it's sent. Don't write your own quest logic.

1. **Copy the modules.** `Quests/QuestConfig, QuestClock, Trials, Petitions` into ReplicatedStorage as a `Quests` folder. `Quests/QuestBoard, QuestService` into ServerScriptService as a `Quests` folder.
2. **Create one service** in `init.server.luau` after saves load: `QuestService.new({ now = os.time, rng = function() return draw:NextNumber() end, data = function(p) return profiles[p] and profiles[p].data end, userId = function(p) return p.UserId end, giveXp = <your XP path in reward(), so level-up Marks and keys still fire>, relic = <grant a missing <Role>Relic of that god, return true>, commit = <SaveService commit>, notify = function(p, k, t) Signal:FireClient(p, "quests", k, t) end })`. Call `quests:view(p)` on join and send it.
3. **Report events with `quests:record(p, ev)`** for every crew member who is alive and not idle (same rule as floor pay). Put `role` (the role they're playing) and `mode` ("easy"/"medium"/"hard") on every event.
   - `kill {count}` when an enemy dies (the whole crew gets it).
   - `floor {floor, elite, hitsTaken, fell, crew, veteran, mode, curse}` when a floor clears (`fell` = this player fell on it; `veteran` = their role is 10+ levels below their best).
   - `god {god, mode, curse, falls, trialWeek, oath}` in `reward(true)`. `falls` = crew total.
   - `skill`, `ult` in `cast()`; `perfectDodge` when a dodge avoids a hit in its last 0.2 s; `stagger` when an enemy is staggered; `blessing` when a Shrine pick is made.
4. **Run start** (`deploy()`, or the run server once Hub is wired): `plan = quests:runPlan(crew)`. If `plan.god` is set, the next god floor is that god (skip the random roll) with `plan.godMods` applied (`bossHealth` and `bossDamage` multiply, `enrageAt` = enrage at that health fraction). Put `oath = plan.oath` on that god's event only. Show each `plan.bearers[p]` relic on that player.
5. **Omen sites.** On each normal combat floor (not Elite 5/8/9, not a god floor) call `quests:floorSite(crew, plan)`. If it returns an id, place that Petition's site model (Drowned Shrine, Heart Scarab, Sun Brazier) somewhere reachable. Touching it sends `site {petition = id}` for every crew member.
6. **Weekly Trial.** The gate panel shows "Take the Trial" when `quests:trial(p)` returns a rule. Save `trialWeek = QuestClock.week(os.time())` on the run (and in the Hub RunTicket), apply the rule's `mods` to the run, and send `trialWeek` with god events. Quick Play never mixes Trial and non-Trial players.
7. **UI.** Lobby panel: Omen cards (text, progress bar, reward, a "Yesterday" tag, Reroll button calling a RemoteFunction to `quests:reroll(p, key)`), a First Blood flag, the Trial card with its countdown, and a Petition journal. Petition givers are hub NPCs (presentation only). Toast on every `reward` notice. No camera moves.
8. **Save.** `d.Quests` is a new field. SaveSchema keeps unknown fields, so there's no migration. `QuestBoard.sanitize` cleans it on load.
9. **Never** add a Robux or Gems product that rerolls, skips or progresses a quest, and never route quest pay through the boost multiplier. Extend `Catalog.validate()` to refuse any product that touches `Quests`.
10. **Analytics** (server only, published only): `omen_complete(id)`, `first_blood`, `trial_clear(rule)`, `petition_step(id, step)`.
11. **Test.** `tools/run_tests.sh` runs 38 quest tests, among them every rule above, a 20,000-event fuzz, a JSON round trip and the Robux refusal.
