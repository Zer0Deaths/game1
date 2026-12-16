# Handoff for Astra: Ascension HUD and shop

For whoever wires this into the main Ascension build. Read with `AI START HERE.md` in the vault.

## Important: there are two Ascension codebases

Jason's local build (`~/Documents/Codex/2026-12-15/new/outputs/Ascension`) already has a HUD in
`src/client/Hud.luau`: a lobby panel, a role picker, a boss bar, a 4-button action cluster and a
"Temple Treasury" with Temple and Gilded chests that sell **dyes**. This sandbox is a fuller,
separate version. Nothing in his local build was changed. Merging them is a decision for Jason.

What this sandbox adds over the local HUD:

- A real shop split into a **Robux store** and an **earned-only Temple Treasury**, with the
  no-Robux-for-chests rule enforced in code (`Catalog.validate()`).
- **Power gear in chests** from the gear kit (720 items), a Shard Shop and a Bag with equip.
- Odds on every chest card, pity counter, duplicates to Shards.
- Crew list, telegraph cue, aura pips, 4-segment ultimate, low-health colour that isn't red.
- Phone comfort: safe-area insets, left-handed mirror, button sizes, Reduce Motion, flashing setting.

## How to plug it in

The UI modules only read **attributes** and call two functions. Replace the sandbox server, keep the UI.

**Player attributes the HUD reads:** `Role`, `Level`, `HP`, `MaxHP`, `Ult` (0-100), `SkillReadyAt`,
`DodgeReadyAt`, `DownUntil` (0 when up), `Mode` (`"Hub"` or `"Combat"`), `Floor`, `Curse`,
`Auras` (`"sobek:gold,anubis:bronze"`), `Marks`, `Shards`, `Keys`, `MythicKeys`, `Pity`, `DivineChests`.
Times are `workspace:GetServerTimeNow()`.

**Targets:** models in `workspace.Targets` with `Title`, `HP`, `MaxHP`, `Stagger` (0-100),
`StaggeredUntil`, `Phase`, `Phases`, `IsBoss`, `Telegraph` (text) and `TelegraphAt`.

**Crew:** `ReplicatedStorage.AscensionUIState.Crew`, one Configuration per ally with
`DisplayName`, `Role`, `HP`, `MaxHP`, `DownUntil`.

**Calls:** `Hud.new(gui, { send, openShop, openSettings, earn, toast })` where `send(action, target)`
fires `attack | heavy | skill | ult | dodge | role | mode`. `Shop.new(gui, { invoke, toast, onClose })`
where `invoke` calls the server with `state | open | shardBuy | equip | robux`.

The local build's `H.refresh(...)` already has most of these numbers (`me.hp`, `me.max`, `me.ult`,
`me.skill`, `me.dodge`, `e.stagger`, `e.phase`, `e.pose`); setting them as attributes is the bridge.

## Rules to keep

1. Red is the boss's. Player and crew health never turn red.
2. No Robux path may touch Marks, keys, Shards, chests or gear, bundles included. Keep `Catalog.validate()` running at server start.
3. Chests open in the hub. Leaving the hub closes the shop.
4. Every state has text or shape as well as colour (rarity symbols, role crest shapes, phase diamonds).
5. Nothing in the UI moves the camera.

## Open questions for Jason

- Merge this into the local build's HUD, or keep the local lobby and only add the shop?
- Shard Shop prices, Shard values for duplicates and the 50% role bias on drops are guesses.
- Revive-for-Robux and the 2x XP pass are left out of the shop until he decides (GDD open questions).
- Item power numbers are placeholders until the stat system exists.

## 16 Dec: shop restyle

Jason asked for every store page to look like his reference (a purple storefront with a tilted title,
tabs on top, glowing offer cards with ribbons, season badges, chunky price buttons, a wallet strip and a
big BACK button), with our own categories and chests. What changed:

- `UI/ShopArt.luau` is new: all of the look lives there. `UI/Shop.luau` was rewritten on top of it.
  The API is the same: `Shop.new(gui, { invoke, toast, onClose })` returns `open`, `close`, `isOpen`,
  `refresh`, `fit`, `openChest`.
- The shop is full screen now. A 900 x 420 design stage is scaled to fit (`fit()`).
- Catalog: `Catalog.bundles` (Pharaoh 799, Rookie 199; cosmetics only, each item validated),
  `Catalog.season.endsAt` (placeholder 1 Jan 2027) and the four Reward Chests with Marks prices.
- Your build has its own `Shop.luau`, `TreasuryView.luau`, `Exhibit.luau`, `ChestConfig` and the
  five-seal reveal. Keep those: take `ShopArt.luau` and restyle your views with its pieces
  (`card`, `priceButton`, `badge`, `title`, `background`, `back`, `display`). `ChestConfig` stays the
  source of truth for prices and odds.
- A UIGradient on a CanvasGroup tints everything inside it, so card gradients sit on a "Fill" frame.
- Card art is drawn from frames for now. Put an rbxassetid in an item's `art` field once Jason has
  painted art uploaded; nothing was uploaded.
