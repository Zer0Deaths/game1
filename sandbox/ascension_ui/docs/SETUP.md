# Ascension UI sandbox: Studio setup

A **separate place**. Nothing is uploaded or published. No textures or images are needed: every icon
is drawn from frames.

## Open it

- **File:** open `sandbox/ascension_ui/AscensionUI_Sandbox.rbxlx` in Studio, or
- **Live sync:** open a new Baseplate, run
  `rojo serve sandbox/ascension_ui/sandbox.project.json --port 34874` and connect the Rojo plugin on
  port 34874 (the Glyph Orb sandbox uses 34873 and SHIFT 34872, so none clash).

## Test it

Press Play (F5). You start in **Combat** next to a Sobek training idol and a Jackal Sentinel.

| Key / button | What it does |
|---|---|
| Hold **F** or the ATTACK button | Tap for a hit, hold 0.45 s for a heavy (ring thickens, says HEAVY) |
| **E** / SKILL | 6 s cooldown, counts down on the button |
| **R** / ULT | Works at 100%. Charges from hits |
| **Q** / DODGE | Dodge the boss's hit: press it while the red "⚠" cue is closing |
| **Tab** / SWITCH, or tap an enemy | Change lock-on target |
| **H** or the SANDBOX button | Switch between Combat and Hub |
| **M** (hub) / SHOP | Opens the Temple Treasury on Chests |
| **B** / BAG | Opens the Bag |
| Hub: +Floor, +God, +Divine | Studio only: earn 20 Ankhs, 150 Ankhs plus a key, or a Divine chest |

To test the phone layout: Studio's **Device emulator** (Test tab), pick a phone in landscape.

## Checks (nobody has run these yet)

1. Output shows `[AscensionUI] HUD ready` and no errors. If `ShopServer` errors with "Catalog breaks
   the no-Robux-for-chests rule", the catalog was edited into breaking the rule: that's working as designed.
2. Phone emulator: nothing overlaps the notch or the home bar; the boss bar never touches the player
   card or the Ankh counter; the action buttons don't cover the Roblox thumbstick.
3. Hold ATTACK: the fill rises and HEAVY shows at full. Let go: the boss loses more health than a tap.
4. Let the boss hit you: your health bar turns sand-white below 30%, never red. Go down: the DOWN timer
   shows and you come back at half health.
5. Shop > Chests: odds are visible before opening. Open a Temple chest: Ankhs drop by 500, the reveal shows
   NEW or DUPLICATE (+Shards). Legendary: one short flash; with Settings > Flashing Off, none.
6. Shop > Featured: tapping a price says "Sandbox: no Developer Product set up yet. Nothing was charged".
7. Bag: equip a weapon for another role and get "That's Mage gear. Switch role in the hub to use it".
8. Settings > Combat buttons: Left moves the cluster to the left side; Button size L makes it bigger.
9. Turn on Roblox's Reduce Motion: the ultimate stops pulsing, buttons stop squashing, the reveal card snaps.
