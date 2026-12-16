---
title: Gear stats
status: re-scaled 16 Dec (gear big, levels small), sim-tested; not in Studio
date: 2026-12-16
tags: [ascension, combat, gear, balance]
---

# Gear stats (roadmap item 3)

What each of the 720 chest items does in a fight, balanced against the combat core and the Sobek fight sim.
Code: `src/shared/Combat/GearStats.luau` (the table), `Stats.luau` (how it stacks), `CombatService.luau` (the new stat hooks).
Tests: `tests/gear.test.luau` (7 rules), 6 more fight checks in `tests/combat.test.luau`, and the balance runs in `tests/sobek.sim.luau -- gear`.

## 16 Dec re-scale: gear is the big power source

Jason, 16 Dec: levels should be a small edge, and gear should be a lot stronger. Rare is the +15 to 20% step, and Mythic should carry players to very high floors. Robux can buy fixed gear, but never chests. The full design is in the vault note **Levelling and Auras**.

- **Ladder:** every `gain` x `BASE_SCALE` 1.6, rarity x1 / 2.5 / 6.25 / 11.25 / 18.75 (was x1 / 1.5 / 2.1 / 2.8 / 3.5). A full kit is about Common +8%, Rare +20%, Epic +50%, Legendary +90%, Mythic +150%. A Mythic weapon about doubles its main stat.
- **Caps raised:** attack speed x1.8, reach x1.8, guard break x2.5, cover x2.5, cooldowns no lower than 50%. Armour stays at 60%. `describe()` clips a card's numbers to the caps (Mythic Swift reads "+80% Attack speed").
- **Levels:** `Stats.PER_LEVEL` 0.03 to 0.002 (+0.2% per level).
- Drawbacks, types and the 5% home affinity are unchanged. 140 tests pass.

**Sobek sim, home-tower weapon + armour, 12 fights per row**

| Solo | No gear | Common | Rare | Epic | Legendary | Mythic |
|---|---|---|---|---|---|---|
| Warrior: won by try 3 | 8% | 54% | 99% | 100% | 100% | 100% |
| Warrior: 25%-skill bot wins | 0% | 0% | 0% | 100% | 100% | 100% |
| Warrior: fight length | 2.8 min | 2.4 | 2.2 | 1.7 | 1.3 | 1.0 |
| Mage: 25%-skill bot wins | 0% | 0% | 17% | 50% | 100% | 100% |
| Healer: 25%-skill bot wins | 0% | 0% | 0% | 0% | 8% | 92% |
| Shield: 25%-skill bot wins | 0% | 0% | 0% | 42% | 100% | 100% |
| Crew of 4: 25%-skill bot wins | 25% | 58% | 92% | 100% | 100% | 100% |

**What it means:** up to Rare, Sobek still has to be learned. From Epic up, a player who ignores most tells beats him, and a Mythic Warrior kills him in a minute. That's by design (Sobek is floor 10, and Mythic is for the deep floors), but it has two knock-on effects:

1. **The first chest is guaranteed Epic or better** ([[Reward Chests]]), and Epic gear can be bought for Robux, so a new player can skip learning Sobek. Suggest dropping the first-chest promise to Rare.
2. **Later gods and the Ascent must be tuned for geared players**, not ungeared ones: Anubis, Ra and the floors past 30 (+4% enemy health per floor, no loop) are where Epic to Mythic gear gets tested.


> The sections below describe the original (halved) ladder from earlier on 16 Dec.

## The rules

1. **Rarity:** Common, Rare, Epic, Legendary, **Mythic** (Mythic is the top, as in the gear kit's paint table). Rarity multiplies an item's strengths: Common x1, Rare x1.5, Epic x2.1, Legendary x2.8, Mythic x3.5. A drawback never grows, so every step up is strictly better than the one below.
2. **Type:** each item's type comes from the part you can see from across the arena: the blade, the shield's shape, the staff's head, or which tower the armour is from. Guards, pommels and shield faces are looks only.
3. **Every tower has every type for every role.** No type is locked to one mythology.
4. **Home mythology:** a weapon from your role's home tower (Norse Warrior, Greek Shield, Japan Mage, Egypt Healer) adds **+5%** to the role's main stat. The gear kit suggested 8%. On top of gear, 8% was worth more than a whole rarity step, so it's now 5%.
5. **Gear never touches the dodge.** The dodge's cooldown and i-frames stay the same for everyone, because every fight is tuned around them.
6. **Hard caps** stop any future Relic or Blessing from stacking out of control: attack speed x1.3, reach x1.4, guard break x1.6, cooldowns no lower than 75%, armour 60%.

## Weapon types: what each is best at

| Role | Type | Best at | Drawback | Which models |
|---|---|---|---|---|
| Warrior | **Swift** | Attack speed | -5% reach | scorpion, seax, xiphos, chokuto |
| Warrior | **Duelist** | Parry counters, a bit of ultimate charge | none | khopesh, longsword, makhaira, katana |
| Warrior | **Heavy** | Damage and guard break (fills a god's stagger bar) | -3% attack speed | obelisk, bearded, kopis, tsurugi |
| Warrior | **Long** | Reach (hit from safer spots) | -2% attack speed | sun blade, greatsword, hero leaf, nodachi |
| Shield | **Bulwark** | Health, damage taken, covers allies further away | -3% bash speed | tall, kite, tower, Dipylon, tate |
| Shield | **Buckler** | Perfect-block reflect, quicker bash | none | sun, round, aspis, maru |
| Shield | **Striker** | Bash damage and guard break | none | leaf, planks, pelte, lames |
| Mage | **Focus** | Spell damage | none | was, runestone, thunderbolt, magatama |
| Mage | **Flow** | Cast speed and cooldowns | none | scarab, claw, brazier, kitsune |
| Mage | **Wide** | Blast and beam size | none | sun disc, frost, Helios, lantern, gunbai |
| Healer | **Mender** | Heals on allies (the crew pick) | none | ankh, lotus, world tree, Asclepius, gohei |
| Healer | **Reaper** | Damage, so faster fights (the solo pick) | -1.5% healing | Isis wings, antlers, chalice, shakujo |
| Healer | **Chanter** | Ultimate charge (Sanctuary more often), cooldowns | none | sistrum, apple, laurel, suzu |

**Armour** (any role, one set per tower): Norse **Berserker** = most health, Greek **Hoplite** = less damage from every hit, Japan **Ronin** = shorter skill cooldowns, Egypt **Pharaoh** = faster ultimate charge.

## Full table (what the item card shows)

| Type | Common | Rare | Epic | Legendary | Mythic |
|---|---|---|---|---|---|
| **Swift** | +2% Damage, +4% Attack speed, -5% Reach | +2%, +5%, -5% | +3%, +7%, -5% | +4%, +10%, -5% | +5% Damage, +12% Attack speed, -5% Reach |
| **Duelist** | +3% Damage, +8% Parry counter, +1% Ult | +5%, +12%, +2% | +6%, +17%, +2% | +8%, +22%, +3% | +11% Damage, +28% Parry counter, +4% Ult |
| **Heavy** | +4% Damage, +6% Guard break, -3% Speed | +6%, +9% | +8%, +13% | +11%, +17% | +14% Damage, +21% Guard break, -3% Speed |
| **Long** | +3% Damage, +6% Reach, -2% Speed | +5%, +9% | +6%, +13% | +8%, +17% | +11% Damage, +21% Reach, -2% Speed |
| **Bulwark** | +4% Health, -2% Damage taken, +6% Ally cover, -3% Speed | +5%, -3%, +9% | +7%, -4%, +13% | +10%, -6%, +17% | +12% Health, -7% Damage taken, +21% Ally cover, -3% Speed |
| **Buckler** | +2% Damage, +3% Speed, +20% Reflect | +2%, +5%, +30% | +3%, +6%, +42% | +4%, +8%, +56% | +5% Damage, +11% Speed, +70% Reflect |
| **Striker** | +4% Damage, +5% Guard break | +6%, +8% | +8%, +11% | +11%, +14% | +14% Damage, +18% Guard break |
| **Focus** | +4% Damage | +5% | +7% | +10% | +12% Damage |
| **Flow** | +1% Cast speed, -2% Cooldowns | +2%, -3% | +2%, -4% | +3%, -6% | +4% Cast speed, -7% Cooldowns |
| **Wide** | +1% Damage, +4% Reach | +2%, +6% | +2%, +8% | +3%, +11% | +4% Damage, +14% Reach |
| **Mender** | +3% Healing | +5% | +6% | +8% | +11% Healing |
| **Reaper** | +2% Damage, -2% Healing | +3% | +4% | +6% | +7% Damage, -2% Healing |
| **Chanter** | +4% Ult charge, -2% Cooldowns | +5%, -2% | +7%, -3% | +10%, -4% | +12% Ult charge, -5% Cooldowns |
| **Berserker** | +4% Health | +6% | +8% | +11% | +14% Health |
| **Hoplite** | +2% Health, -2% Damage taken | +3%, -2% | +4%, -3% | +6%, -4% | +7% Health, -5% Damage taken |
| **Ronin** | +2% Health, -3% Cooldowns | +3%, -5% | +4%, -6% | +6%, -8% | +7% Health, -11% Cooldowns |
| **Pharaoh** | +2% Health, +4% Ult charge | +3%, +6% | +4%, +8% | +6%, +11% | +7% Health, +14% Ult charge |

A full Mythic kit (weapon and armour) is about **+15 to 20%** in a fight compared with no gear. The numbers look small on purpose. The first pass was twice as strong, and with Epic gear Sobek became a first-try win.

## Sobek sim results

Bots play the whole fight. "Skill" is the share of telegraphs they answer, and a learning player gets better each try. Kits use the home tower's weapon plus armour, the strongest case. Each row is 12 fights.

| Solo | Gear | 1st try wins | Won by try 3 | Won by try 5 | Bot that ignores 3 in 4 tells | Fight |
|---|---|---|---|---|---|---|
| Warrior | none | 0% | 8% | 64% | 0% | 2.8 min |
| | Common | 0% | 16% | 89% | 0% | 2.5 min |
| | Epic | 17% | 81% | 100% | 0% | 2.4 min |
| | Mythic | 58% | 99% | 100% | 0% | 2.2 min |
| Mage | none | 8% | 55% | 100% | 0% | 3.6 min |
| | Mythic | 58% | 94% | 100% | 0% | 3.0 min |
| Healer | none | 25% | 85% | 100% | 0% | 5.1 min |
| | Mythic | 58% | 98% | 100% | 0% | 4.8 min |
| Shield | none | 25% | 97% | 100% | 0% | 6.5 min |
| | Mythic | 67% | 100% | 100% | 0% | 5.8 min |

**What this means:** gear saves you one or two tries, and nobody wins without learning the tells. A bot that answers only 1 in 4 telegraphs beats Sobek at most once in 12 solo fights, even in full Mythic.

**Types at Epic, solo** (skill 0.6, 24 fights each): Warrior Swift 54%, Heavy 46%, Duelist 42%, Long 42%. Mage Flow 79%, Wide 75%, Focus 67%. Healer Reaper 96%, Chanter 92%, Mender 79% (Mender's job is healing allies, so it shows up in crews, not solo). Shield 96 to 100% for all three (measured before the Shield bot's blocks got sloppier). Buckler kills fastest and Bulwark is the safest and slowest. These are within the sim's noise (about ±10 points), so no type is a trap.

## Fixes made to the base kit along the way (open to veto)

- **The dodge isn't affected by gear** (cooldowns gear only shortens skills).
- **Solo Healer:** self-heal is 5% of the damage it deals (was 10%), and Healing gear doesn't raise it. Healing gear works on allies, the Ankh and Sanctuary. Before this, a solo Healer won 83% of first tries with no gear, and Healing gear let a bot that ignored most tells win.
- **Mage base damage is now 1.0 (was 1.1).** With no gear, a solo Mage won half its first tries.
- **The sim's Shield now blocks** (it used to only dodge). Raising Bulwark before impact is the Shield's real answer (about half its good blocks are perfect and reflect). With it, a solo Shield went from 8% to 100% won by try 5, so "can't win" was the bot. "Too slow" is still real: a solo Shield fight takes 6.5 minutes against the Warrior's 2.8. Striker and Buckler shields are the gear answer, and the base kit may need more bash damage after a playtest.

## Open problems (honest)

- **Crews of 4 are too easy.** With the Shield blocking, a bot crew that ignores 3 in 4 tells still wins 25% of fights with no gear and 92% in full Mythic. That's Sobek's crew health and damage (boss tuning), and it needs a real 4-player playtest before retuning. Use a Mythic crew as the stress case when it's tuned.
- **Not in Studio yet.** Everything here is headless (Lune). The client scales each attack's effect with reach (visual size equals hitbox), but that hasn't been seen on screen.
- **Mender only shows up in crews.** The sim measures solo, so Mender's real value is a guess until crews are tuned.
- **Role levels** still add +3% health and damage per level (up to x2.47 at level 50). Levelling is roadmap item 8, and it will need the same sim check, because levels now outweigh gear.
- **The item card shows small numbers** (Mythic Focus is "+12% Damage"). If that reads as weak to players, Astra can show an item rating as well (for example Common 100 up to Mythic 135) without changing the maths.
- The gear kit's `palette.py` still says `AFFINITY_BONUS = 0.08`. Combat now reads `GearStats.AFFINITY_BONUS` (0.05). Change palette.py the next time the gear kit is rebuilt.

## Run it

```sh
sh sandbox/ascension_combat/tools/run_tests.sh                            # 81 rule tests
lune run sandbox/ascension_combat/tests/sobek.sim.luau -- gear            # ladder + types, about 6 min
lune run sandbox/ascension_combat/tests/sobek.sim.luau -- gear probe Mage flow mythic 0.5 24
```
