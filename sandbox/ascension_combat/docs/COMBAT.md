# Ascension combat core: how it works

The rules, the netcode and the numbers. Code is in `src/`, and every rule below has a test in `tests/combat.test.luau`.

## The split

| Layer | Where | Owns |
|---|---|---|
| Rules | `src/server/Combat/CombatService.luau` | Health, timing, hitboxes, i-frames, parry, block, stagger, ultimate charge, heal-by-damage, downs and revives, enemy AI |
| Data | `src/shared/Combat/Moves.luau`, `Config.luau`, `Stats.luau` | Every move's timeline and shape, every global number, role stats and the gear hook |
| Geometry | `src/shared/Combat/Hitbox.luau` | Arc, circle and line tests. The server uses them to decide hits; the client uses the same numbers to draw |
| Wiring | `src/server/CombatMain.server.luau` | Remotes, characters, enemy models, ping, movement checks, HUD attributes |
| Look and feel | `src/client/...` | Input, lock-on, prediction, VFX hooks, hit-stop, numbers |

CombatService never touches an Instance. The place feeds it positions and receives events through an **adapter**, which is why the whole rule set runs headless in Lune, and why it can drop into another build.

## A move's life

```
press ──► windup ──► hit(s) at fixed times ──► recovery ──► free
          │                                   │
          committed until cancelFrom ─────────┘ (Dodge can cancel after it)
```

- A move is data: `duration`, `cancelFrom`, `hits[]` (each with `at`, `shape`, `damage`, `stagger`), and optional `iframes`, `motion`, `cooldown`, `special` and `fx`.
- **Light and heavy:** the light attack starts when you release Attack. If you hold past `kit.holdTime` (0.42 s, or 0.8 s for the Mage's Lance), the heavy starts by itself, so you never wait on a release.
- **Combo:** each tap advances the role's combo (Warrior and Healer have 3 hits) if it comes within 0.6 s of the last hit ending.
- **Input buffer:** a press in the last 0.18 s of a move runs as soon as the move ends. Earlier presses are refused, so mashing doesn't queue a long chain.
- **Dodge cancel:** Dodge can cancel any move except an Ultimate once its `cancelFrom` has passed.
- **Snap:** moves marked `snap` turn to the lock target at the start. Melee keeps tracking the target up to 45° during the windup. That's forgiving on a phone, but you can still whiff a target that rolls behind you.
- **In-flight hits:** a projectile, or a hit that lands after the move ends (the Glyph Orb), is released at its launch time. Dodging after the release doesn't cancel it.

## Lock-on

- On Attack, Skill or Ultimate with no lock, you lock the nearest threat, weighted toward what's in front of the camera (`LockOn.pick`). You can also tap an enemy, press Lock or Tab to cycle clockwise, or hold Lock or press T to release.
- Locking turns your **character**, never your camera. Jason's rule is that nothing moves his aim.
- The lock breaks past 90 studs or when the target dies. The server validates every lock (alive, an enemy, within 70 studs).

## Defence

Defences are checked in this order at the moment of impact:

1. **Dodge i-frames.** Each role's dodge gives about 0.3 s of invulnerability from its start. A dodge that started within **0.18 s before impact is perfect**. For the Warrior, a perfect Dash Step is a **Parry**: no damage, the attacker is left open for 2.2 s with +35 stagger, a counter hit of 1.4× the parried damage, +12 ultimate and an 80 ms hit-stop. Other roles get a Perfect Dodge for +8 ultimate.
2. **Block (Shield).** While Bulwark is raised, hits from the front 120° are blocked. The block also covers **allies standing behind the Shield** (within 14 studs, with the hit's line passing within 4.5 studs of the Shield). Every block restores 3% of the Shield's max health ("blocking restores health", from the GDD) and charges the ultimate. If the block was raised, or a Brace Step was taken, within **0.22 s before impact, it's a Perfect Block**: the hit is reflected at 1.5×.
3. **Aegis dome.** Allies inside take half damage.
4. **Armour.** Each role's armour removes a fraction of the damage, capped at 60%.

Players are not interrupted by hits. Mobile players lose control too easily already, and being stun-locked is the fastest way to lose them. Bosses that grab use their own rules, as Sobek's Death Roll does.

## Netcode (the hard part)

Clients send **intents only**: button down or up, a lock id, a stick direction and their `GetServerTimeNow()` stamp. The client never sends a hit, a damage number or a position the server should trust.

**Player attacks are lag-compensated.** A move starts at the press's stamp, clamped so it can't be earlier than the player's ping explains. Its hits are tested against enemy positions **rewound** by the player's half ping plus the 100 ms interpolation delay, which is what they were looking at. The rewind is capped at 250 ms, so a laggy player can't hit through a wall of time. Tested: a 100 ms player hits an enemy that has since fled, and the same timing with no ping misses.

**Enemy hits favour the defender.** The hit is held for the victim's half ping (capped at 120 ms), so a dodge, block or parry that was in time **on the victim's screen** still counts when it reaches the server a moment later. A stamp older than the measured ping is clamped, so a cheater can't claim a dodge "back in time". Both cases are tested.

**Ping** is measured from the client's own stamps (receive time minus stamp, smoothed) and **capped by Roblox's `GetNetworkPing()`**, so a client can't claim extra lag to buy rewind.

**Prediction:** your own effects and dashes play the instant you press, tagged with a `seq`. The server's `move` event, carrying the same seq, confirms them. A `reject` (cooldown, busy, stagger) cancels the predicted effect. Damage numbers only ever come from the server.

**Movement:** Roblox characters are client-owned, so the server checks displacement every 0.25 s. Walking speed times 1.6, plus 3 studs, plus any granted dash, lunge, charge, blink or knockback distance is allowed. Anything more snaps you back.

**Anti-spam:** a token bucket allows 24 intents per second per player. Bad types, NaN times and unknown buttons are dropped.

**Bandwidth:** reliable events go out only when something happens (`move`, `hit`, `zone` and so on). Health, meters and cooldowns go in a 12 Hz **unreliable** snapshot.

## Damage, healing and charge

```
damage = base × attacker Power × (Warpath 1.3) × (target staggered 1.5) × (1 − target armour)
```

- **Healer (the role's one rule):** every point of Healer damage heals the **lowest-health ally for 30%**, or **the Healer itself for 100% when alone** (GDD). Every heal emits a `heal` event whose `pos` is the enemy that was hit, so the client draws the **life wisp** from the enemy to the ally.
- **Sanctuary:** crew damage on enemies inside it heals everyone inside for 25%. It also ticks damage on enemies. It has no direct heal, so it follows the doc's rework.
- **Ankh Throw:** hits up to 4 enemies, then on return heals allies near the Healer for 60% of what it dealt, and revives a downed ally lying across its path.
- **Ultimate charge:** 0.05% per point dealt, 0.06% per point healed, 0.08% per point blocked, +8 for a perfect dodge and +12 for a parry. That's about one ultimate per 45 s of steady fighting (tune).

## Stagger

- Each hit adds stagger. **Bosses** fill at a quarter rate unless they're **open**: the recovery after one of their attacks, or after being parried. A full bar staggers the boss for 4 s, interrupting its attack, and it takes +50% damage (GDD).
- **Minions** flinch when their bar fills: their current attack is cancelled for 0.35 s. Tested: a Husk's claw never lands if you break it first.

## Ranks (VFX tiers)

Each move has a rank from 1 to 5 (`entity.ranks[moveId]`). **Rank scales the hitbox exactly as much as the visual** (100% to 140%), and the client's hit-stop grows with it (0, 30, 40, 60 and 80 ms). Rank never adds damage, so a high-level player looks and feels stronger without breaking fairness. Earning ranks (Skill Points) is a progression job for later.

## Gear stats hook

`Stats.compute(role, level, { weapon = id, armour = id })` turns gear item ids (`"norse:sword:long-bar-lobed:legendary"`, the UI sandbox's format) into the stats combat reads. Items are checked against the gear kit's manifest, so fake ids do nothing and the reason is logged. Weapons must match the role. The numbers are in `GearStats.luau` (roadmap item 3): each item's type (blade, shield shape, staff head, armour tower) decides what it's good at, rarity scales it, and the home mythology adds +5% to the main stat. Gear can raise power, attack speed (attacks and heavies only), reach (hitbox and its visual, sent as `reach` on the `move` event), guard break, health, armour, healing, skill cooldowns, ultimate charge, ally cover, reflect and parry counter. It never changes the dodge. See [GEAR_STATS.md](GEAR_STATS.md).

## Move list (launch scope: Attack, Dodge, Skill 1, Ultimate 1)

| Role | Attack (tap / hold) | Dodge | Skill | Ultimate |
|---|---|---|---|---|
| Warrior | 3-hit combo 30/32/48 (hit 3 is twice as wide) / Overhead 95 | Dash Step 9 studs, **parry** | Lunge Cleave: closes up to 20 studs, 180° slash for 70, 7 s cooldown | Warpath: 8 s, +30% damage, 33% faster, **reach ×2** |
| Mage | Arcane Bolt 26, homing / Lance 90, 45-stud piercing line | Blink 10 studs | Glyph Orb: 0.75 s lob, 8-stud blast for 120 at where the target **was** | Pillar of the Gods: 0.5 s sky glyph, then a 3 s beam that follows the lock |
| Shield | Bash 22 with knockback / Shoulder Charge 12 studs for 40 | Brace Step 6 studs, opens a Perfect Block | Bulwark (hold): block and cover allies, perfect = reflect | Aegis: 6 s dome, halves crew damage, taunts, shatters for 150 |
| Healer | 3-hit staff 24/24/34 / Siphon channel, up to 3 s | Spirit Step 9 studs | Ankh Throw: 4 targets, heals on return, revives | Sanctuary: 8 s zone, crew damage heals the crew |

Damage numbers are base points before Power. They're starting values; item 4 balances them against real fights.

## Enemies in the sandbox

- **Training Dummy** (×2): 50,000 health, back to full 4 s after the last hit. Use it to read damage numbers.
- **Husk** (×2): walks up, 0.8 s red-arc claw for 70. Practise dodges, parries and flinches on it. Respawns after 5 s.
- **Tomb Brute**: boss rules (open windows, real stagger), a 1.3 s slam circle and a 1.0 s sweep. Practise blocks, covering allies and Aegis on it.

## Numbers to tune first

These are all in `Config.luau`: `PARRY_WINDOW` (0.18), `DODGE_IFRAMES` (0.32), `HEAVY_HOLD` (0.42), `INPUT_BUFFER` (0.18), `MAX_DEFENDER_GRACE` (0.12) and `ULT_PER_DAMAGE` (0.05). Test them on a real phone at 100 to 150 ms ping.
