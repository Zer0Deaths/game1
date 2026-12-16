# Anubis and Ra: movement

Jason, 16 Dec: bosses must not stay in one area. Sobek has River Charge and Pool Dive. These are
the same idea for the other two gods, built for their arenas (`Art/Boss Arenas` in the vault).
Movement only: their full fights come later and call `GodMoves.start` from their own directors.
Which floors they go on is still open.

## Anubis: Hall of Judgement

| Move | What happens | Answer | Damage |
|---|---|---|---|
| Shadow Step | He sinks into his shadow. A purple glyph marks where he rises: **behind his target**, 7 studs past them. Then Reap, an 8-stud ring, 0.9 s | Turn round and leave the ring. He's open for 1.2 s | 100 |
| Jackal Leap | He bounds onto a **scale pan**: the one nearest his target, never the one he's on. Then Scale Slam, a ring the size of the pan, 1.0 s | Get off the glowing pan. He's open for 1.5 s | 110, launch |
| Jackal Dash | A low sprint down a 40-stud lane, 0.9 s. He ends at the far end, leaving afterimages | Step out of the lane. He's open for 1.8 s | 95 |

No camping: within 14 studs of one spot for 15 s (22 s solo) and a movement attack is due.

## Ra: the sun barque

| Move | What happens | Answer | Damage |
|---|---|---|---|
| Solar Glide | Wings spread, and he glides 64 studs down the deck along a 70 x 10 lane, 1.0 s | Get out of his path. He lands open for 2.2 s | 110 |
| Sun Dive | He soars up into the sun (untargetable). A **burning mark follows his target** for 1.6 s, then he crashes where it is: a 14-stud ring, 1.0 s | Keep running, then clear the ring. He's open for 1.6 s | 130, launch |
| Flare Step | A blinding flash, and he is on the **far side of the deck from the crew** (at least 40 studs). Then Flare, a 9-stud ring, 0.9 s | Turn and close the gap. He's open for 1 s | 80 |

No camping: within 16 studs of one spot for 14 s (20 s solo).

## Rules (same as Sobek)

Every tell is 0.85 to 1.0 s and red. No hit is over 150. Every landing ends in an open window, so
melee can catch up. He never lands within 6 studs of a wall or off the deck.

## Code

- `src/server/Combat/Bosses/BossMovement.luau`: shared building blocks. `relocate` (vanish, marker,
  optional trail and follow, arrival attack, open window), `lane` (end up at the far end of a lane)
  and the `restless` tracker.
- `src/server/Combat/Bosses/GodMoves.luau`: starts each god's movement attacks.
- `src/shared/Combat/Bosses/Anubis.luau`, `Ra.luau`: the move rows, timings and arena shapes.
- `tests/godmoves.test.luau`: 8 tests (tells, damage cap, every move, the restless rule).
- Client: `SobekFx.luau` draws the placeholder markers (`boss_vanish`, `boss_trail`, `boss_appear`).
- Server events for Astra's VFX: `boss_vanish { style, from, to, arriveAt }`, `boss_trail { pos, style }`,
  `boss_appear { style, pos }`. FX names: `anubis.shadow_step`, `anubis.reap`, `anubis.leap`,
  `anubis.scale_slam`, `anubis.dash`, `ra.glide`, `ra.sun_dive`, `ra.sun_crash`, `ra.flare_step`, `ra.flare`.
