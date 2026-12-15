# ASCENSION UI sandbox: player HUD and shop (DEMO)

The player UI and the shop menu for Ascension, built as working Roblox UI in Luau, in its own
place. Separate from the SHIFT place in `src/`, the Glyph Orb sandbox and the gear kit.
Nothing here is uploaded or published, and no Developer Products exist yet.

![Contact sheet](docs/mockups/contact_sheet.png)

The pictures are offline mockups drawn from the same layout numbers as the Luau (`tools/mockups.html`).
They are not Studio captures. Nobody has run this in Studio yet: the checklist is in [docs/SETUP.md](docs/SETUP.md).

## What's in it

| Screen | What it does |
|---|---|
| **Combat HUD** | Player card (role crest, health, 4-segment ultimate charge, level, aura god pips), crew list with downed timers, boss bar (name, phase diamonds, health, stagger, STAGGERED window), telegraph cue that closes as the hit lands, Ankh counter, settings. |
| **Action cluster** | Attack (hold for heavy), Skill, Ultimate, Dodge, plus small Jump and target Switch. Thumb arc in the bottom right; mirrors for left-handed players; S / M / L sizes. Cooldowns fill and count down; the ultimate fills up and pulses when ready. |
| **Lock-on** | Locks the nearest enemy, brackets sized to the target, tap an enemy or press Switch to change. |
| **Hub bar** | Role picker (crest shapes), SHOP and BAG buttons. |
| **Shop: Robux store** (green) | Featured direct cosmetics, Ascent Pass (cosmetics and titles only), VIP server info. |
| **Shop: Temple Treasury** (gold) | Chests with odds on every card and a pity counter, the Shard Shop (pick the exact item), the Bag (filter, inspect, equip). |
| **Chest reveal** | Rarity beam, NEW or DUPLICATE (+Shards), Equip / Open another / Done. One short flash on Legendary and Mythic, which respects the Flashing setting. |
| **Settings** | Button size, left-handed, flashing, effects detail, reduce motion. |

## The hard rule, enforced in code

Chests hold real power gear (Jason, 15 Dec), so **chests, keys, Ankhs and Shards can never be bought
with Robux, or with anything Robux buys.** Otherwise chests become paid random items.

- `Catalog.validate()` refuses any Robux item that grants Ankhs, keys, Shards, chests, gear, relics,
  aura tiers, checkpoints or XP, any Robux price on a chest, and any Ascent Pass reward that looks like
  an Ankh, key, chest, shard or relic. `ShopServer` will not start if it fails.
- `ProcessReceipt` can only grant cosmetics.
- The two stores never share a page: Robux pages never show the Ankh wallet, and every page states its rule.
- `tests/shop_rules.luau` proves the validator catches each breach and that chest rolls match the odds shown.

## Files

| Path | What |
|---|---|
| `src/shared/Theme.luau` | Every colour, font and size. Red is the boss's only. |
| `src/shared/Catalog.luau` | Robux items, the pass, VIP, chests, odds, Shard prices, `validate()` |
| `src/shared/GearCatalog.luau` | Turns the gear manifest into items, rolls drops (half biased to your role) |
| `src/shared/GearManifest.luau` | Copy of `sandbox/ascension_gear/src/GearManifest.luau` (PR 66) |
| `src/server/ShopServer.server.luau` | Wallet, chests, pity, duplicates to Shards, Shard Shop, equip, receipts |
| `src/server/CombatDemo.server.luau` | Stand-in fight that feeds the HUD. Not the combat system. Its header lists the attributes the real game must set. |
| `src/client/Main.client.luau` | Wires it all up |
| `src/client/UI/Hud.luau`, `Shop.luau`, `Settings.luau`, `Widgets.luau` | The UI |
| `docs/mockups/` | Mockup PNGs and the contact sheet |
| `docs/HANDOFF_ASTRA.md` | How to drop this into the main Ascension build |

## Commands

```sh
rojo build sandbox/ascension_ui/sandbox.project.json -o AscensionUI_Sandbox.rbxlx   # build the place
rojo serve sandbox/ascension_ui/sandbox.project.json --port 34874                  # live sync
python3 sandbox/ascension_ui/tools/run_tests.py path/to/luau                        # shop rule checks
node sandbox/ascension_ui/tools/render_mockups.js                                   # re-render mockups
```
