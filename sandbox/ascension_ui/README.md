# ASCENSION UI sandbox: player HUD and shop (DEMO)

The player UI and the shop menu for Ascension, built as working Roblox UI in Luau, in its own
place. Separate from the SHIFT place in `src/`, the Glyph Orb sandbox and the gear kit.
Nothing here is uploaded or published, and no Developer Products exist yet.

![Shop contact sheet](docs/mockups/shop_contact_sheet.png)

**16 Dec restyle.** The shop follows Jason's reference: a tilted SHOP title, tabs along the top, big glowing
offer cards with a ribbon name, a season (or pity) badge and a chunky price button, a wallet strip along the
bottom and a big BACK button. Every page has the look: Featured (bundles and cosmetics), Ascent Pass, VIP,
Chests (Wayfarer, Gilded, Divine, Mythic), Shards and Bag. The currency is Ascension Marks.

The shop pictures are **rendered from the real Luau**: `tools/preview/` runs `Shop.luau` in the `luau` CLI
against small Roblox stand-ins, dumps the GUI tree and draws it in Chromium with Roblox's layout rules.
Fonts are stand-ins (Montserrat for Gotham), and the Robux icon shows as "R$". The HUD pictures (01, 02)
are older HTML mockups. Nobody has run this in Studio yet: the checklist is in [docs/SETUP.md](docs/SETUP.md).

## What's in it

| Screen | What it does |
|---|---|
| **Combat HUD** | Player card (role crest, health, 4-segment ultimate charge, level, aura god pips), crew list with downed timers, boss bar (name, phase diamonds, health, stagger, STAGGERED window), telegraph cue that closes as the hit lands, Ankh counter, settings. |
| **Action cluster** | Attack (hold for heavy), Skill, Ultimate, Dodge, plus small Jump and target Switch. Thumb arc in the bottom right; mirrors for left-handed players; S / M / L sizes. Cooldowns fill and count down; the ultimate fills up and pulses when ready. |
| **Lock-on** | Locks the nearest enemy, brackets sized to the target, tap an enemy or press Switch to change. |
| **Hub bar** | Role picker (crest shapes), SHOP and BAG buttons. |
| **Shop: Robux tabs** (lime price buttons) | Featured bundles and direct cosmetics with a season timer, Ascent Pass (cosmetics and titles only), VIP server info. The bottom strip says "Robux buys looks only" and the Marks wallet never shows. |
| **Shop: earned tabs** (gold price buttons) | The four Reward Chests with odds on every card and a pity badge, the Shard Shop (pick the exact item), the Bag (filter, inspect, equip). |
| **Chest reveal** | Rarity sunburst, NEW or DUPLICATE (+Shards), Equip / Open another / Done. One short flash on Legendary and Mythic, which respects the Flashing setting. Astra's build has the five-seal reveal; this one is the sandbox stand-in. |
| **Settings** | Button size, left-handed, flashing, effects detail, reduce motion. |

## The hard rule, enforced in code

Chests hold real power gear (Jason, 15 Dec), so **chests, keys, Marks and Shards can never be bought
with Robux, or with anything Robux buys.** Otherwise chests become paid random items. Jason, 16 Dec:
"Robux buys looks only."

- `Catalog.validate()` refuses any Robux item that grants Marks, keys, Shards, chests, gear, relics,
  aura tiers, checkpoints or XP, any such item hidden inside a bundle, any Robux price on a chest, and any
  Ascent Pass reward that looks like a Mark, key, chest, shard or relic. `ShopServer` will not start if it fails.
- `ProcessReceipt` can only grant cosmetics.
- Robux tabs never show the Marks wallet, and both tab groups carry their rule under the tabs.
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
| `src/client/UI/ShopArt.luau` | The shop's look: backdrop, title, offer cards, badges, price buttons, Back, and procedural card art. A catalog `art` field can hold an rbxassetid once painted card art exists. |
| `tools/preview/` | Runs the real shop Luau headless and renders it to PNG |
| `docs/mockups/` | HUD mockups (01, 02) and shop renders (10 to 16) with a contact sheet |
| `docs/HANDOFF_ASTRA.md` | How to drop this into the main Ascension build |

## Commands

```sh
rojo build sandbox/ascension_ui/sandbox.project.json -o AscensionUI_Sandbox.rbxlx   # build the place
rojo serve sandbox/ascension_ui/sandbox.project.json --port 34874                  # live sync
python3 sandbox/ascension_ui/tools/run_tests.py path/to/luau                        # shop rule checks
python3 sandbox/ascension_ui/tools/preview/build_preview.py path/to/luau            # run the shop headless
node sandbox/ascension_ui/tools/preview/render.js                                   # render the shop PNGs
node sandbox/ascension_ui/tools/render_mockups.js                                   # re-render HUD mockups
```
