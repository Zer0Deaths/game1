--!strict
-- Shop: the hub menu, restyled to Jason's reference (16 Dec): a full-screen store
-- with a tilted SHOP title, tabs along the top, big glowing offer cards with a
-- ribbon name, a season badge and a chunky price button, a currency strip along
-- the bottom and a big BACK button. ASCENSION UI SANDBOX.
--
--   ROBUX TABS (lime price buttons)     EARNED TABS (gold price buttons)
--     Featured     bundles + cosmetics     Chests   Wayfarer, Gilded, Divine, Mythic
--     Ascent Pass  cosmetics only          Shards   pick the exact item
--     VIP          where to buy it          Bag      your gear, equip it
--
-- The rule never bends: Robux buys looks only. Robux tabs never show the Marks
-- wallet and carry "Robux buys looks only" in the bottom strip; every chest card
-- shows its odds before you open it. Art is drawn by ShopArt (no uploads needed).
--
-- API is unchanged from the first version so Astra can port it:
--   Shop.new(gui, { invoke, toast, onClose }) -> { open, close, isOpen, refresh, fit, openChest }

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local GearCatalog = require(Shared:WaitForChild("GearCatalog"))
local W = require(script.Parent:WaitForChild("Widgets"))
local Art = require(script.Parent:WaitForChild("ShopArt"))

local C = Theme.colour
local hex = Color3.fromHex
local player = Players.LocalPlayer

local STAGE = Vector2.new(900, 420) -- design canvas, scaled to fit any screen
local LILAC = hex("CDBBFF")
local LIME = hex("8EE51F")

export type Api = {
	invoke: (action: string, ...any) -> any,
	toast: (text: string) -> (),
	onClose: () -> (),
}

local Shop = {}

local PAGES = {
	{ id = "featured", label = "FEATURED", store = "robux" },
	{ id = "pass", label = "ASCENT PASS", store = "robux" },
	{ id = "vip", label = "VIP", store = "robux" },
	{ id = "chests", label = "CHESTS", store = "earned" },
	{ id = "shards", label = "SHARDS", store = "earned" },
	{ id = "bag", label = "BAG", store = "earned" },
}

local KIND = {
	outfit = { label = "OUTFIT", art = "emote", accent = "violet" },
	weaponSkin = { label = "WEAPON SKIN", art = "skin", accent = "lapis" },
	emote = { label = "EMOTE", art = "emote", accent = "teal" },
	auraColourway = { label = "AURA COLOURWAY", art = "aura", accent = "violet" },
	title = { label = "TITLE", art = "title", accent = "amber" },
	trail = { label = "TRAIL", art = "trail", accent = "lapis" },
} :: { [string]: { label: string, art: string, accent: string } }
-- Per-item art overrides (the robes read better as an outfit than as the emote pose).
local ITEM_ART = { outfit_sunpriest = "outfit_sword" } :: { [string]: string }

local function pct(p: number): string
	local v = p * 100
	if v < 1 then
		return string.format("%.1f%%", v)
	end
	return string.format("%g%%", math.floor(v * 10 + 0.5) / 10)
end

function Shop.new(gui: ScreenGui, api: Api)
	local self = {}
	local page = "chests"
	local state: any = { gear = {}, equipped = {}, cosmetics = {} }
	local selected: string? = nil
	local bagFilter = "all"
	local shardTower = "egypt"
	local shardRarity = "rare"

	-- Shell ----------------------------------------------------------------------
	local root = W.frame({ Parent = gui, Name = "Shop", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 50 })
	local blocker = W.new("TextButton", { Parent = root, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }) -- swallow taps behind the shop
	blocker.ZIndex = 50
	Art.background(root)
	local stage = W.frame({ Parent = root, Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(STAGE.X, STAGE.Y), BackgroundTransparency = 1 })
	local uiScale = W.new("UIScale", { Parent = stage })

	Art.title(stage, "SHOP")

	-- Tabs: two groups, each sized to its text, split by a gold slash, each with its rule underneath.
	local tabs: { [string]: { label: TextLabel, bar: Frame } } = {}
	local tabRow = W.frame({ Parent = stage, Name = "Tabs", Position = UDim2.fromOffset(222, 12), Size = UDim2.fromOffset(580, 58), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = tabRow, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), VerticalAlignment = Enum.VerticalAlignment.Top, SortOrder = Enum.SortOrder.LayoutOrder })
	local function group(order: number, store: string, rule: string, colour: Color3)
		local g = W.frame({ Parent = tabRow, Size = UDim2.fromOffset(10, 58), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, LayoutOrder = order })
		local row = W.frame({ Parent = g, Size = UDim2.fromOffset(10, 40), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 })
		W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 16), SortOrder = Enum.SortOrder.LayoutOrder })
		Art.display({ Parent = g, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.new(1, 0, 0, 12), Text = rule, TextSize = 9, TextColor3 = colour }, 1.5)
		for i, p in PAGES do
			if p.store == store then
				local b = W.button({ Parent = row, Name = "Tab_" .. p.id, Size = UDim2.fromOffset(10, 40), AutomaticSize = Enum.AutomaticSize.X, Text = "", BackgroundTransparency = 1, LayoutOrder = i }, function()
					self.open(p.id)
				end)
				local label = Art.display({ Parent = b, Size = UDim2.fromOffset(10, 36), AutomaticSize = Enum.AutomaticSize.X, Text = p.label, TextSize = 17 }, 2.5)
				local bar = W.frame({ Parent = b, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.new(0.8, 0, 0, 5), BackgroundColor3 = if store == "robux" then LIME else C.gold }, { W.round(), W.stroke(Art.OUTLINE, 1.5) })
				tabs[p.id] = { label = label, bar = bar }
			end
		end
	end
	group(1, "robux", Theme.ROBUX .. "  ROBUX · LOOKS ONLY", LIME)
	W.frame({ Parent = tabRow, Size = UDim2.fromOffset(4, 32), Rotation = 12, BackgroundColor3 = C.gold, LayoutOrder = 2 }, { W.round(), W.stroke(Art.OUTLINE, 1.5) })
	group(3, "earned", "EARNED IN THE CLIMB · NEVER SOLD", C.gold)

	local content = W.frame({ Parent = stage, Name = "Content", Position = UDim2.fromOffset(16, 74), Size = UDim2.fromOffset(868, 296), BackgroundTransparency = 1 })

	-- Bottom strip: the wallet on earned tabs, the rule on Robux tabs.
	local strip = W.frame({ Parent = stage, Name = "Strip", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(440, 378), Size = UDim2.fromOffset(560, 34), BackgroundColor3 = hex("1A0B3D"), BackgroundTransparency = 0.25 }, { W.round(), W.stroke(LILAC, 2, 0.3) })
	local wallet = W.frame({ Parent = strip, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = wallet, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 22) })
	local function walletChip(order: number, icon: (Instance) -> (), name: string): TextLabel
		local chip = W.frame({ Parent = wallet, Size = UDim2.fromOffset(110, 28), BackgroundTransparency = 1, LayoutOrder = order })
		local holder = W.frame({ Parent = chip, Position = UDim2.fromOffset(0, 3), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1 })
		icon(holder)
		local t = Art.display({ Parent = chip, Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -28, 1, 0), Text = "0", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left }, 2)
		W.text({ Parent = chip, Position = UDim2.fromOffset(28, 22), Size = UDim2.new(1, -28, 0, 9), Text = name, TextSize = 7, Font = Theme.font.black, TextColor3 = LILAC })
		return t
	end
	local marksText = walletChip(1, function(h)
		W.mark(h, 22)
	end, "MARKS")
	local shardsText = walletChip(2, function(h)
		W.shard(h, 22, UDim2.fromOffset(4, 4))
	end, "SHARDS")
	local keysText = walletChip(3, function(h)
		W.key(h, 22)
	end, "GILDED KEYS")
	local mythicText = walletChip(4, function(h)
		Art.tint(W.key(h, 22), Art.ACCENTS.crimson.glow)
	end, "MYTHIC KEYS")
	local ruleText = Art.display({ Parent = strip, Size = UDim2.fromScale(1, 1), Text = `{Theme.ROBUX}  Robux buys looks only · never gear, chests, Marks or keys`, TextSize = 14, TextColor3 = C.white }, 2)

	Art.back(stage, function()
		self.close()
	end)

	-- Helpers --------------------------------------------------------------------
	local renderPage: () -> ()

	local function clear()
		content:ClearAllChildren()
	end

	local function refreshWallet()
		marksText.Text = W.num((player:GetAttribute("Marks") :: number?) or 0)
		shardsText.Text = W.num((player:GetAttribute("Shards") :: number?) or 0)
		keysText.Text = tostring((player:GetAttribute("Keys") :: number?) or 0)
		mythicText.Text = tostring((player:GetAttribute("MythicKeys") :: number?) or 0)
	end

	local function sideScroller(width: number): ScrollingFrame
		return W.new("ScrollingFrame", { Parent = content, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = LILAC, ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.fromOffset(width, 0), ClipsDescendants = true }) :: ScrollingFrame
	end

	-- Sticker chips (filters).
	local function chips(parent: Instance, pos: UDim2, list: { { string } }, current: string, onPick: (string) -> ())
		local row = W.frame({ Parent = parent, Position = pos, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1 })
		W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
		for i, item in list do
			local on = item[1] == current
			local b = W.button({ Parent = row, Size = UDim2.fromOffset(math.max(58, #item[2] * 8 + 22), 26), Text = "", BackgroundColor3 = if on then C.white else hex("1A0B3D"), BackgroundTransparency = if on then 0 else 0.3, LayoutOrder = i }, function()
				onPick(item[1])
			end)
			W.round().Parent = b
			W.stroke(Art.OUTLINE, 2).Parent = b
			Art.display({ Parent = b, Size = UDim2.fromScale(1, 1), Text = string.upper(item[2]), TextSize = 11, TextColor3 = if on then hex("4B2BB0") else LILAC }, if on then 0 else 1.5)
		end
		return row
	end

	-- A gear card in the new style: rarity shows as colour AND symbol AND word.
	local function gearCard(parent: Instance, id: string, footer: string?, onTap: (() -> ())?): GuiObject?
		local item = GearCatalog.parse(id)
		if not item then
			return nil
		end
		local r = Theme.rarities[item.rarity]
		local a = Art.ACCENTS[Art.RARITY_ACCENT[item.rarity]]
		local equipped = state.equipped.weapon == id or state.equipped.armour == id
		local card = W.button({ Parent = parent, Size = UDim2.fromOffset(124, 150), Text = "", BackgroundTransparency = 1 }, onTap)
		local body = W.new("CanvasGroup", { Parent = card, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0 }, { W.corner(8) }) :: CanvasGroup
		local fill = W.frame({ Parent = body, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white }) -- gradient on a fill, never on the CanvasGroup
		W.new("UIGradient", { Parent = fill, Rotation = 90, Color = ColorSequence.new(a.top, a.bottom) })
		for i = 0, 3 do
			W.frame({ Parent = body, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(62, 50), Size = UDim2.fromOffset(240, 10), Rotation = i * 45, BackgroundColor3 = C.white, BackgroundTransparency = 0.8 })
		end
		W.kitIcon(body, item.kit, 50, C.white, UDim2.fromOffset(62, 50))
		W.frame({ Parent = body, Position = UDim2.new(0, 0, 1, -58), Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = Art.OUTLINE, BackgroundTransparency = 0.25 })
		W.text({ Parent = body, Position = UDim2.fromOffset(7, 92), Size = UDim2.fromOffset(112, 26), Text = item.name, TextSize = 11, Font = Theme.font.black, TextColor3 = C.white, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		W.text({ Parent = body, Position = UDim2.fromOffset(7, 117), Size = UDim2.fromOffset(112, 11), Text = `{Theme.towers[item.tower].name} · {item.role or "Any role"}`, TextSize = 8, Font = Theme.font.bold, TextColor3 = LILAC })
		W.text({ Parent = body, Position = UDim2.fromOffset(7, 131), Size = UDim2.fromOffset(112, 14), Text = footer or (if equipped then "EQUIPPED" else `PWR {item.power}`), TextSize = 11, Font = Theme.font.black, TextColor3 = if equipped or footer then C.gold else C.sand })
		W.stroke(C.white, 2).Parent = body
		W.frame({ Parent = card, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, { W.corner(9), W.stroke(if selected == id then C.white else Art.OUTLINE, if selected == id then 4 else 2) })
		-- Rarity tag sits on the top edge like a mini ribbon.
		local tag = W.frame({ Parent = card, Position = UDim2.fromOffset(6, -7), Size = UDim2.fromOffset(84, 16), BackgroundColor3 = C.white }, { W.corner(3), W.stroke(Art.OUTLINE, 2) })
		Art.display({ Parent = tag, Size = UDim2.fromScale(1, 1), Text = `{r.symbol} {string.upper(r.name)}`, TextSize = 10, TextColor3 = a.ink }, 0)
		if item.home then
			local home = W.frame({ Parent = card, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -5, 0, 74), Size = UDim2.fromOffset(38, 13), BackgroundColor3 = Theme.towers[item.tower].accent }, { W.corner(3), W.stroke(Art.OUTLINE, 1.5) })
			Art.display({ Parent = home, Size = UDim2.fromScale(1, 1), Text = "HOME", TextSize = 8 }, 1)
		end
		return card
	end

	local function gearGrid(parent: Instance)
		W.new("UIGridLayout", { Parent = parent, CellSize = UDim2.fromOffset(124, 150), CellPadding = UDim2.fromOffset(12, 16), SortOrder = Enum.SortOrder.LayoutOrder })
		W.new("UIPadding", { Parent = parent, PaddingTop = UDim.new(0, 10), PaddingLeft = UDim.new(0, 4) })
	end

	local function gridScroller(pos: UDim2, size: UDim2): ScrollingFrame
		return W.new("ScrollingFrame", { Parent = content, Position = pos, Size = size, BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = LILAC, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }) :: ScrollingFrame
	end

	-- Card footers: small text on a dark band in the card's lower half.
	local function band(canvas: GuiObject, y: number, h: number): Frame
		return W.frame({ Parent = canvas, Position = UDim2.new(0, 0, y, 0), Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Art.OUTLINE, BackgroundTransparency = 0.3, ZIndex = 7 })
	end

	local function robuxPrice(id: string, price: number): any
		local owned = state.cosmetics[id]
		return {
			kind = if owned then "off" else "robux",
			text = if owned then "OWNED" else W.num(price),
			onClick = function()
				if owned then
					return
				end
				local res = api.invoke("robux", id)
				if not res.ok then
					api.toast(res.reason)
				end
			end,
		}
	end

	local function seasonBadge(): any
		return { top = "SEASON", bottom = "ENDS", line = Art.countdown(Catalog.season.endsAt, os.time()), clock = true }
	end

	-- Chest reveal -----------------------------------------------------------------
	local reveal = W.frame({ Parent = root, Name = "Reveal", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Art.OUTLINE, BackgroundTransparency = 0.12, Visible = false, ZIndex = 80 })
	local revealStage = W.frame({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(STAGE.X, STAGE.Y), BackgroundTransparency = 1 })
	local revealScale = W.new("UIScale", { Parent = revealStage })
	local flash = W.frame({ Parent = root, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, BackgroundTransparency = 1, ZIndex = 99 })

	local function showReveal(result: any, chestId: string)
		revealStage:ClearAllChildren()
		revealScale.Parent = revealStage
		local item = GearCatalog.parse(result.item) :: GearCatalog.Item
		local r = Theme.rarities[item.rarity]
		local a = Art.ACCENTS[Art.RARITY_ACCENT[item.rarity]]
		-- Sunburst in the rarity colour behind the card.
		for i = 0, 7 do
			local ray = W.frame({ Parent = revealStage, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(450, 196), Size = UDim2.fromOffset(900, 34), Rotation = i * 22.5, BackgroundColor3 = a.glow, BackgroundTransparency = 0.55 })
			W.new("UIGradient", { Parent = ray, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 1) }) })
		end
		local holder = W.frame({ Parent = revealStage, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(450, 200), Size = UDim2.fromOffset(124, 150), BackgroundTransparency = 1 })
		local cardScale = W.new("UIScale", { Parent = holder, Scale = if W.reducedMotion() then 1.45 else 0.6 })
		gearCard(holder, result.item)
		W.tween(cardScale, 0.35, { Scale = 1.45 })
		local headline = if result.duplicate then `DUPLICATE · +{result.shards} SHARDS` else `NEW! {r.symbol} {string.upper(r.name)}`
		Art.display({ Parent = revealStage, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(450, 10), Size = UDim2.fromOffset(700, 48), Text = headline, TextSize = 40, Rotation = -3 }, 4, ColorSequence.new(C.white, a.glow))
		W.text({ Parent = revealStage, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(450, 60), Size = UDim2.fromOffset(600, 16), Text = item.detail, TextSize = 12, Font = Theme.font.bold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = LILAC })
		local canEquip = not result.duplicate and (item.role == nil or item.role == player:GetAttribute("Role"))
		local x = if canEquip then 260 else 350
		if canEquip then
			Art.priceButton(revealStage, UDim2.fromOffset(x, 372), Vector2.new(160, 46), "gold", "EQUIP", function()
				local res = api.invoke("equip", result.item)
				if not res.ok then
					api.toast(res.reason)
				end
				reveal.Visible = false
			end)
			x += 190
		end
		Art.priceButton(revealStage, UDim2.fromOffset(x, 372), Vector2.new(200, 46), "info", "OPEN ANOTHER", function()
			reveal.Visible = false
			self.openChest(chestId, nil)
		end)
		Art.priceButton(revealStage, UDim2.fromOffset(x + 190, 372), Vector2.new(140, 46), "off", "DONE", function()
			reveal.Visible = false
		end)
		reveal.Visible = true
		-- One short flash for Legendary and Mythic only, and only if flashing is allowed.
		if (item.rarity == "legendary" or item.rarity == "mythic") and W.prefs.flashing ~= "Off" then
			flash.BackgroundTransparency = if W.prefs.flashing == "Reduced" then 0.85 else 0.6
			task.delay(0.08, function()
				flash.BackgroundTransparency = 1
			end)
		end
	end

	function self.openChest(chestId: string, payWith: string?)
		local res = api.invoke("open", chestId, payWith)
		if not res.ok then
			api.toast(res.reason)
			return
		end
		showReveal(res, chestId)
	end

	-- Pages ------------------------------------------------------------------------
	local pages: { [string]: () -> () } = {}

	-- Featured: bundles first (season badge), then the single cosmetics. Scrolls sideways.
	function pages.featured()
		local CARD = Vector2.new(190, 214)
		local GAP = 214
		local offers: { any } = {}
		for _, b in Catalog.bundles do
			local lines = {}
			for _, c in b.contents do
				table.insert(lines, "+ " .. c.name)
			end
			table.insert(offers, { id = b.id, name = b.name, price = b.price, accent = b.accent, art = b.art, kind = "BUNDLE", lines = lines, season = true })
		end
		for _, item in Catalog.robuxFeatured do
			local k = KIND[item.kind]
			table.insert(offers, { id = item.id, name = item.name, price = item.price, accent = k.accent, art = ITEM_ART[item.id] or k.art, kind = k.label, lines = { item.blurb } })
		end
		local s = sideScroller(40 + #offers * GAP)
		for i, o in offers do
			local cx = 112 + (i - 1) * GAP
			Art.card(s, {
				centre = UDim2.fromOffset(cx, 137),
				size = CARD,
				rotation = ({ -3, 2, -2, 3 })[(i - 1) % 4 + 1],
				accent = o.accent,
				ribbon = o.name,
				art = o.art,
				badge = if o.season then seasonBadge() else { top = "ROTATES", bottom = "DAILY" },
				price = robuxPrice(o.id, o.price),
				footer = function(canvas)
					local f = band(canvas, Art.FOOTER_Y, 40)
					W.text({ Parent = f, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 10), Text = o.kind, TextSize = 8, Font = Theme.font.black, TextColor3 = LIME, ZIndex = 7 })
					W.text({ Parent = f, Position = UDim2.fromOffset(10, 14), Size = UDim2.new(1, -20, 0, 24), Text = table.concat(o.lines, "  "), TextSize = 9, Font = Theme.font.bold, TextColor3 = C.white, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 7 })
				end,
			})
		end
	end

	-- Ascent Pass: hero card on the left, the reward track on the right.
	function pages.pass()
		local pass = Catalog.ascentPass
		Art.card(content, {
			centre = UDim2.fromOffset(138, 137),
			size = Vector2.new(210, 214),
			rotation = -3,
			accent = "violet",
			ribbon = "Ascent Pass",
			art = "pass",
			badge = seasonBadge(),
			price = robuxPrice(pass.id, pass.price),
			footer = function(canvas)
				local f = band(canvas, Art.FOOTER_Y, 40)
				W.text({ Parent = f, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 10), Text = "SEASON PASS", TextSize = 8, Font = Theme.font.black, TextColor3 = LIME, ZIndex = 7 })
				W.text({ Parent = f, Position = UDim2.fromOffset(10, 14), Size = UDim2.new(1, -20, 0, 24), Text = "Unlocks the premium track. Looks and titles only.", TextSize = 9, Font = Theme.font.bold, TextColor3 = C.white, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 7 })
			end,
		})
		local track = W.frame({ Parent = content, Position = UDim2.fromOffset(286, 10), Size = UDim2.fromOffset(480, 246), BackgroundColor3 = Art.OUTLINE, BackgroundTransparency = 0.35 }, { W.corner(12), W.stroke(LILAC, 2, 0.4) })
		Art.display({ Parent = track, Position = UDim2.fromOffset(84, 8), Size = UDim2.fromOffset(200, 18), Text = "FREE TRACK", TextSize = 14, TextColor3 = LILAC, TextXAlignment = Enum.TextXAlignment.Left }, 1.5)
		Art.display({ Parent = track, Position = UDim2.fromOffset(280, 8), Size = UDim2.fromOffset(190, 18), Text = "PREMIUM TRACK", TextSize = 14, TextColor3 = LIME, TextXAlignment = Enum.TextXAlignment.Left }, 1.5)
		for i, row in pass.preview do
			local y = 32 + (i - 1) * 42
			local d = W.frame({ Parent = track, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(42, y + 18), Size = UDim2.fromOffset(30, 30), Rotation = 45, BackgroundColor3 = C.gold }, { W.corner(4), W.stroke(Art.OUTLINE, 2) })
			d.Name = "Tier"
			Art.display({ Parent = track, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(42, y + 18), Size = UDim2.fromOffset(30, 30), Text = tostring(row.tier), TextSize = 15 }, 2)
			for col, text in { row.free, row.premium } do
				local plate = W.frame({ Parent = track, Position = UDim2.fromOffset(if col == 1 then 76 else 274, y), Size = UDim2.fromOffset(190, 36), BackgroundColor3 = if col == 1 then hex("3A2A8A") else hex("2F6B12"), BackgroundTransparency = 0.1 }, { W.corner(6), W.stroke(Art.OUTLINE, 2) })
				W.text({ Parent = plate, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), Text = text, TextSize = 12, Font = Theme.font.black, TextColor3 = C.white })
			end
		end
		W.text({ Parent = content, Position = UDim2.fromOffset(286, 262), Size = UDim2.fromOffset(480, 28), Text = "Tiers come from playing. The pass never gives Marks, keys, chests, gear or XP.", TextSize = 11, Font = Theme.font.bold, TextColor3 = C.white, TextWrapped = true })
	end

	-- VIP: one card. Roblox sells private servers from the game page, so the button says where.
	function pages.vip()
		local v = Catalog.vip
		Art.card(content, {
			centre = UDim2.fromOffset(170, 137),
			size = Vector2.new(240, 214),
			rotation = -2,
			accent = "teal",
			ribbon = v.name,
			art = "vip",
			badge = { top = Theme.ROBUX .. " " .. v.price, bottom = "/ " .. string.upper(v.period) },
			price = { kind = "info", text = "SERVERS TAB", onClick = function()
				api.toast("Private servers are bought from the Servers tab on the game page.")
			end },
			footer = function(canvas)
				local f = band(canvas, Art.FOOTER_Y, 40)
				W.text({ Parent = f, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 10), Text = "PRIVATE SERVER", TextSize = 8, Font = Theme.font.black, TextColor3 = LIME, ZIndex = 7 })
				W.text({ Parent = f, Position = UDim2.fromOffset(10, 14), Size = UDim2.new(1, -20, 0, 24), Text = v.blurb, TextSize = 9, Font = Theme.font.bold, TextColor3 = C.white, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 7 })
			end,
		})
		local perks = { "Your own hub and runs for your crew", "Invite friends, no randoms", "Same rewards as public servers: VIP never boosts power" }
		for i, perk in perks do
			local y = 20 + (i - 1) * 72
			local p = W.frame({ Parent = content, Position = UDim2.fromOffset(340, y), Size = UDim2.fromOffset(430, 56), Rotation = if i % 2 == 0 then 1 else -1, BackgroundColor3 = C.white }, { W.corner(8), W.stroke(Art.OUTLINE, 3) })
			W.new("UIGradient", { Parent = p, Rotation = 0, Color = ColorSequence.new(C.white, Art.ACCENTS.teal.ribbon) })
			W.star4(p, 26, UDim2.fromOffset(28, 28), Art.ACCENTS.teal.ink)
			Art.display({ Parent = p, Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -62, 1, 0), Text = string.upper(perk), TextSize = 14, TextColor3 = Art.ACCENTS.teal.ink, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }, 0)
		end
	end

	-- Chests: the four Reward Chests, odds on the card, pity on the badge.
	function pages.chests()
		local pity = (player:GetAttribute("Pity") :: number?) or 0
		local keys = (player:GetAttribute("Keys") :: number?) or 0
		local mythicKeys = (player:GetAttribute("MythicKeys") :: number?) or 0
		local divine = (player:GetAttribute("DivineChests") :: number?) or 0
		for i, chest in Catalog.chests do
			local cx = 100 + (i - 1) * 203
			local price: any
			if chest.mythicKeys then
				price = { kind = if mythicKeys > 0 then "key" else "off", text = if mythicKeys > 0 then "OPEN" else "NEED A KEY" }
			elseif chest.id == "divine" then
				price = { kind = if divine > 0 then "gold" else "off", text = if divine > 0 then `OPEN ({divine})` else "BEAT A GOD" }
			else
				price = { kind = "marks", text = W.num(chest.marks :: number) }
			end
			price.onClick = function()
				self.openChest(chest.id, nil)
			end
			local card = Art.card(content, {
				centre = UDim2.fromOffset(cx, 137),
				size = Vector2.new(180, 214),
				rotation = ({ -3, 2, -2, 3 })[i],
				accent = chest.accent or "gold",
				ribbon = chest.name,
				art = "chest_" .. chest.id,
				badge = { top = "PITY", bottom = tostring(math.max(0, Catalog.PITY - pity)), line = "TO LEGENDARY+" },
				price = price,
				footer = function(canvas)
					local f = band(canvas, Art.FOOTER_Y, 40)
					W.text({ Parent = f, Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 11), Text = string.upper(chest.source), TextSize = 9, Font = Theme.font.black, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
					-- Odds row: one cell per rarity the chest can drop.
					local shown = {}
					for _, key in Theme.rarityOrder do
						if (chest.odds[key] or 0) > 0 then
							table.insert(shown, key)
						end
					end
					for j, key in shown do
						local r = Theme.rarities[key]
						local cell = W.frame({ Parent = f, Position = UDim2.new((j - 1) / #shown, 0, 0, 16), Size = UDim2.new(1 / #shown, 0, 0, 24), BackgroundTransparency = 1, ZIndex = 7 })
						W.text({ Parent = cell, Size = UDim2.new(1, 0, 0, 11), Text = r.symbol, TextSize = 10, Font = Theme.font.black, TextColor3 = r.colour, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
						W.text({ Parent = cell, Position = UDim2.fromOffset(0, 11), Size = UDim2.new(1, 0, 0, 11), Text = pct(chest.odds[key]), TextSize = 9, Font = Theme.font.black, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
					end
				end,
			})
			-- Gilded: the key option sits on the card's top-right corner.
			if chest.keys then
				local k = W.button({ Parent = card, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 28), Size = UDim2.fromOffset(74, 22), Text = "", BackgroundColor3 = Art.OUTLINE, ZIndex = 9 }, function()
					self.openChest(chest.id, "key")
				end)
				W.round().Parent = k
				W.stroke(C.gold, 2).Parent = k
				W.key(k, 14, UDim2.fromOffset(7, 4))
				Art.display({ Parent = k, Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -28, 1, 0), Text = `KEY ({keys})`, TextSize = 10, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Left }, 1)
			end
		end
	end

	-- Shards: pick the exact item. Filters as sticker chips, cards in the new style.
	function pages.shards()
		local role = (player:GetAttribute("Role") :: string?) or "Warrior"
		local towers = {}
		for _, t in Theme.towerOrder do
			table.insert(towers, { t, Theme.towers[t].name })
		end
		chips(content, UDim2.fromOffset(0, 8), towers, shardTower, function(t)
			shardTower = t
			renderPage()
		end)
		local rarities = {}
		for _, r in Theme.rarityOrder do
			table.insert(rarities, { r, Theme.rarities[r].symbol .. " " .. Theme.rarities[r].name })
		end
		chips(content, UDim2.fromOffset(0, 40), rarities, shardRarity, function(r)
			shardRarity = r
			renderPage()
		end)
		Art.display({ Parent = content, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(300, 16), Text = `{string.upper(role)} GEAR YOU DON'T OWN`, TextSize = 12, TextColor3 = LILAC, TextXAlignment = Enum.TextXAlignment.Right }, 1.5)
		local s = gridScroller(UDim2.fromOffset(0, 72), UDim2.new(1, 0, 1, -72))
		gearGrid(s)
		local n = 0
		for _, b in GearCatalog.bases() do
			local kitRole = GearCatalog.kitRole[b.kit]
			if b.tower == shardTower and (kitRole == role or kitRole == nil) then
				local id = `{b.tower}:{b.kit}:{b.variant}:{shardRarity}`
				if not state.gear[id] then
					n += 1
					local price = Catalog.shardPrice[shardRarity]
					local card = gearCard(s, id, `◆ {W.num(price)} SHARDS`, function()
						local res = api.invoke("shardBuy", id)
						api.toast(if res.ok then "Bought. It's in your Bag." else res.reason)
					end)
					if card then
						card.LayoutOrder = n
					end
				end
			end
		end
	end

	-- Bag: your gear on the left, the selected item as a big card on the right.
	function pages.bag()
		local filters = { { "all", "All" }, { "sword", "Swords" }, { "shield", "Shields" }, { "mage_staff", "Mage" }, { "healer_staff", "Healer" }, { "armour", "Armour" } }
		chips(content, UDim2.fromOffset(0, 8), filters, bagFilter, function(f)
			bagFilter = f
			renderPage()
		end)
		local s = gridScroller(UDim2.fromOffset(0, 40), UDim2.new(1, -316, 1, -40))
		gearGrid(s)
		local items: { GearCatalog.Item } = {}
		for id in state.gear do
			local item = GearCatalog.parse(id)
			if item and (bagFilter == "all" or item.kit == bagFilter) then
				table.insert(items, item)
			end
		end
		table.sort(items, function(a, b)
			local ra, rb = Theme.rarities[a.rarity].order, Theme.rarities[b.rarity].order
			if ra ~= rb then
				return ra > rb
			end
			return (a.power :: number) > (b.power :: number)
		end)
		for i, item in items do
			local card = gearCard(s, item.id, nil, function()
				selected = item.id
				renderPage()
			end)
			if card then
				card.LayoutOrder = i
			end
		end
		-- Detail card
		local item = selected and GearCatalog.parse(selected)
		local accent = if item then Art.ACCENTS[Art.RARITY_ACCENT[item.rarity]] else Art.ACCENTS.slate
		local detail = W.frame({ Parent = content, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -90, 0, 14), Size = UDim2.fromOffset(216, 220), Rotation = 2, BackgroundColor3 = C.white }, { W.corner(10), W.stroke(Art.OUTLINE, 3) })
		W.new("UIGradient", { Parent = detail, Rotation = 90, Color = ColorSequence.new(accent.top, accent.bottom) })
		if not item then
			Art.display({ Parent = detail, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0), Text = "TAP AN ITEM TO SEE IT AND EQUIP IT", TextSize = 18, TextWrapped = true }, 2.5)
			return
		end
		local r = Theme.rarities[item.rarity]
		W.kitIcon(detail, item.kit, 74, C.white, UDim2.fromOffset(108, 52))
		local band2 = W.frame({ Parent = detail, Position = UDim2.fromOffset(0, 100), Size = UDim2.new(1, 0, 0, 120), BackgroundColor3 = Art.OUTLINE, BackgroundTransparency = 0.25 }, { W.corner(10) })
		Art.display({ Parent = band2, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 14), Text = `{r.symbol} {string.upper(r.name)}`, TextSize = 12, TextColor3 = accent.top, TextXAlignment = Enum.TextXAlignment.Left }, 1)
		Art.display({ Parent = band2, Position = UDim2.fromOffset(12, 22), Size = UDim2.new(1, -24, 0, 22), Text = string.upper(item.name), TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, TextScaled = true }, 2)
		W.text({ Parent = band2, Position = UDim2.fromOffset(12, 46), Size = UDim2.new(1, -24, 0, 26), Text = item.detail, TextSize = 9, Font = Theme.font.bold, TextColor3 = LILAC, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		local tower = Theme.towers[item.tower]
		local affinity = if item.role == nil then "Fits every role" elseif item.home then `Home gear: +8% for {item.role}` else `{tower.name}'s home role is {tower.home}`
		W.text({ Parent = band2, Position = UDim2.fromOffset(12, 74), Size = UDim2.new(1, -24, 0, 12), Text = `Power {item.power} (placeholder) · {affinity}`, TextSize = 9, Font = Theme.font.black, TextColor3 = if item.home then tower.accent else C.white, TextWrapped = true })
		local equipped = state.equipped.weapon == item.id or state.equipped.armour == item.id
		Art.priceButton(content, UDim2.new(1, -198, 0, 266), Vector2.new(180, 40), if equipped then "off" else "gold", if equipped then "EQUIPPED" else "EQUIP", function()
			if equipped then
				return
			end
			local res = api.invoke("equip", item.id)
			if not res.ok then
				api.toast(res.reason)
			end
		end)
	end

	renderPage = function()
		clear()
		local robux = false
		for _, p in PAGES do
			local on = p.id == page
			if on then
				robux = p.store == "robux"
			end
			local t = tabs[p.id]
			t.label.TextColor3 = if on then C.white else LILAC
			t.label.TextSize = if on then 19 else 17
			t.bar.Visible = on
		end
		wallet.Visible = not robux -- the Marks wallet never sits on a Robux page
		ruleText.Visible = robux
		refreshWallet()
		pages[page]()
	end

	function self.open(tab: string?)
		page = tab or page
		root.Visible = true
		reveal.Visible = false
		self.fit()
		local res = api.invoke("state")
		if res then
			state = res
		end
		renderPage()
	end

	function self.close()
		root.Visible = false
		api.onClose()
	end

	function self.isOpen(): boolean
		return root.Visible
	end

	function self.refresh()
		if not root.Visible then
			return
		end
		local res = api.invoke("state")
		if res then
			state = res
		end
		if not reveal.Visible then
			renderPage()
		else
			refreshWallet()
		end
	end

	function self.fit()
		local size = gui.AbsoluteSize
		if size.X < 10 then
			return
		end
		local s = math.min(size.X / STAGE.X, size.Y / STAGE.Y)
		uiScale.Scale = s
		revealScale.Scale = s
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(self.fit)

	return self
end

return Shop
