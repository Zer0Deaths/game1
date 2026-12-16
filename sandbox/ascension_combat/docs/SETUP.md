# Testing the combat sandbox in Studio (Mac)

Nothing here uploads or publishes. It's a separate place file, not the main game.

## Open it

Either:

- **The quick way.** Open `AscensionCombat_Sandbox.rbxlx` in Roblox Studio (File > Open from File), then press Play (F5).
- **Live sync.** Run `rojo serve sandbox/ascension_combat/sandbox.project.json` (port 34875, so it never clashes with the other sandboxes), open an empty Baseplate, connect the Rojo plugin, and press Play.

## Ten-minute checklist

1. **Role buttons** (top right): switch between Warrior, Mage, Shield and Healer. Your health bar shows the role.
2. **Dummies** (left): click or press F to attack. White numbers float up. Three quick taps as Warrior: the third slash is twice as wide. Hold F: the overhead starts by itself.
3. **Lock-on**: Tab cycles targets and T unlocks. Your character turns to the target. **Check that your camera never moves on its own.**
4. **Husks** (right): wait for the red arc. Press Q in the first half of the arc and you'll see "DODGE". Press Q just before the white timer reaches the edge: as Warrior you get "PARRY", otherwise "PERFECT".
5. **Flinch**: hit a Husk a few times quickly and its claw cancels ("FLINCH").
6. **Tomb Brute** (far end): as Shield, hold E to raise Bulwark and face it. The slam shows "BLOCK". Raise it right before impact for "REFLECT".
7. **Healer**: let a Husk hit you, then attack the dummy. Green "+n" numbers and a green wisp fly from the dummy to you. Hold F for Siphon, a green tether.
8. **Ultimates**: fight until the ULT bar fills, then press R. Warrior's Warpath reaches about twice as far. Shield's Aegis shows a dome. Healer's Sanctuary shows a ring. Mage's Pillar is a beam that follows your target.
9. **Phone controls**: in Studio's Device Emulator pick a phone. The 4 round buttons and LOCK appear bottom right. Holding ATK triggers the heavy, and tapping an enemy locks it.
10. **Lag**: Studio > File > Studio Settings > Network > Incoming Replication Lag = 0.15. Dodges should still feel fair. A dodge that was in time on your screen shouldn't take damage.

Record what feels off (too slow, too floaty, hard to read). The numbers live in `src/shared/Combat/Config.luau` and `Moves.luau`.

## Rules tests (no Studio needed)

```sh
sandbox/ascension_combat/tools/run_tests.sh     # needs Lune: rokit add lune-org/lune
```
