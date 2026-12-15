--!strict
-- Shop: the hub menu. Two stores that never share a screen, plus the Bag.
-- ASCENSION UI SANDBOX.
--
--   ROBUX STORE (green)            TEMPLE TREASURY (gold, earned only)
--     Featured  direct cosmetics      Chests      Ankhs or god keys -> power gear
--     Ascent Pass  cosmetics only     Shard Shop  pick the exact item
--     VIP server                      Bag         your gear, equip it
--
-- Every Robux page carries the line "Robux buys looks only", every Treasury
-- page carries "Earned in the climb", and the Robux pages never show the
-- Ankh wallet, so the two currencies can't be confused. Odds are on every
-- chest card before you open it.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local GearCatalog = require(Shared:WaitForChild("GearCatalog"))
local W = require(script.Parent:WaitForChild("Widgets"))

local C = Theme.colour
local player = Players.LocalPlayer

export type Api = {
	invoke: (action: string, ...any) -> any,
	toast: (text: string) -> (),
	onClose: () -> (),
}

local Shop = {}

local PAGES = {
	{ id = "featured", label = "Featured", store = "robux" },
	{ id = "pass", label = "Ascent Pass", store = "robux" },
	{ id = "vip", label = "VIP Server", store = "robux" },
	{ id = "chests", label = "Chests", store = "treasury" },
	{ id = "shards", label = "Shard Shop", store = "treasury" },
	{ id = "bag", label = "Bag", store = "treasury" },
}

local KIND_LABEL = {
	outfit = "OUTFIT",
	weaponSkin = "WEAPON SKIN",
	emote = "EMOTE",
	auraColourway = "AURA COLOURWAY",
	title = "TITLE",
	trail = "TRAIL",
}

function Shop.new(gui: ScreenGui, api: Api)
	local self = {}
	local page = "chests"
	local state: any = { gear = {}, equipped = {}, cosmetics = {} }
	local selected: string? = nil
	local bagFilter = "all"
	local shardTower = "egypt"
	local shardRarity = "rare"

	local root = W.frame({ Parent = gui, Name = "Shop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.ink, BackgroundTransparency = 0.35, Visible = false, ZIndex = 50 })
	local blocker = W.new("TextButton", { Parent = root, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }) -- swallow taps behind the panel
	blocker.ZIndex = 50
	local panel = W.frame({ Parent = root, Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(880, 400), BackgroundColor3 = C.ink, BackgroundTransparency = W.alpha(0.04), ZIndex = 51 }, { W.corner(16), W.stroke(C.line, 1) })
	local uiScale = W.new("UIScale", { Parent = panel })

	-- Rail ----------------------------------------------------------------------
	local rail = W.frame({ Parent = panel, Name = "Rail", Size = UDim2.new(0, 170, 1, 0), BackgroundColor3 = C.night, ZIndex = 52 }, { W.corner(16) })
	local railButtons: { [string]: TextButton } = {}
	local y = 14
	local function railHeader(text: string, sub: string, colour: Color3)
		W.text({ Parent = rail, Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(150, 14), Text = text, TextSize = 11, Font = Theme.font.black, TextColor3 = colour, ZIndex = 53 })
		W.text({ Parent = rail, Position = UDim2.fromOffset(16, y + 14), Size = UDim2.fromOffset(150, 12), Text = sub, TextSize = 9, Font = Theme.font.body, TextColor3 = C.mute, ZIndex = 53 })
		y += 32
	end
	local function railButton(p: { id: string, label: string, store: string })
		local colour = if p.store == "robux" then C.robux else C.gold
		local b = W.button({ Parent = rail, Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(150, 36), Text = "   " .. p.label, TextXAlignment = Enum.TextXAlignment.Left, TextSize = 14, BackgroundColor3 = C.night, ZIndex = 53 }, function()
			self.open(p.id)
		end)
		W.corner(8).Parent = b
		W.frame({ Parent = b, Name = "Mark", Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(4, 20), BackgroundColor3 = colour, Visible = false, ZIndex = 54 }, { W.corner(2) })
		railButtons[p.id] = b
		y += 40
	end
	railHeader(Theme.ROBUX .. " ROBUX STORE", "Looks only. Never power.", C.robux)
	for _, p in PAGES do
		if p.store == "robux" then
			railButton(p)
		end
	end
	y += 8
	W.frame({ Parent = rail, Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(138, 1), BackgroundColor3 = C.line, ZIndex = 53 })
	y += 12
	railHeader("TEMPLE TREASURY", "Earned in the climb only.", C.gold)
	for _, p in PAGES do
		if p.store == "treasury" then
			railButton(p)
		end
	end

	-- Header --------------------------------------------------------------------
	local header = W.frame({ Parent = panel, Position = UDim2.fromOffset(186, 12), Size = UDim2.new(1, -200, 0, 44), BackgroundTransparency = 1, ZIndex = 52 })
	local title = W.text({ Parent = header, Size = UDim2.fromOffset(260, 30), TextSize = 26, Font = Theme.font.title, ZIndex = 53 })
	local rule = W.text({ Parent = header, Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(420, 14), TextSize = 10, Font = Theme.font.bold, ZIndex = 53 })
	local walletRow = W.frame({ Parent = header, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 2), Size = UDim2.fromOffset(300, 30), BackgroundTransparency = 1, ZIndex = 53 })
	W.new("UIListLayout", { Parent = walletRow, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8) })
	local function pill(order: number, icon: (Instance) -> (), colour: Color3): TextLabel
		local p = W.frame({ Parent = walletRow, Size = UDim2.fromOffset(86, 28), BackgroundColor3 = C.night, LayoutOrder = order, ZIndex = 53 }, { W.corner(14) })
		local holder = W.frame({ Parent = p, Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, ZIndex = 54 })
		icon(holder)
		return W.text({ Parent = p, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -34, 1, 0), TextSize = 13, Font = Theme.font.black, TextColor3 = colour, ZIndex = 54 })
	end
	local ankhPill = pill(1, function(h)
		W.ankh(h, 20, UDim2.fromOffset(3, 0))
	end, C.gold)
	local shardPill = pill(2, function(h)
		W.shard(h, 18, UDim2.fromOffset(3, 3))
	end, Color3.fromHex("8FD8FF"))
	local keyPill = pill(3, function(h)
		W.key(h, 20)
	end, C.gold)
	W.button({ Parent = panel, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(36, 36), Text = "✕", TextSize = 18, BackgroundColor3 = C.night, ZIndex = 55 }, function()
		self.close()
	end)

	local content = W.frame({ Parent = panel, Name = "Content", Position = UDim2.fromOffset(186, 62), Size = UDim2.new(1, -200, 1, -74), BackgroundTransparency = 1, ZIndex = 52 })

	-- Helpers -------------------------------------------------------------------
	local function clear()
		content:ClearAllChildren()
	end

	local function z(inst: GuiObject, n: number)
		inst.ZIndex = n
		for _, d in inst:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = math.max(d.ZIndex, n)
			end
		end
	end

	local function scroller(height: number?): ScrollingFrame
		local s = W.new("ScrollingFrame", { Parent = content, Position = UDim2.fromOffset(0, (height and 0) or 0), Size = UDim2.new(1, 0, 1, -(height or 0)), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.line, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 53 }) :: ScrollingFrame
		return s
	end

	local function chips(parent: Instance, pos: UDim2, list: { { string } }, current: string, onPick: (string) -> ())
		local row = W.frame({ Parent = parent, Position = pos, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1 })
		W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) })
		for i, item in list do
			local on = item[1] == current
			local b = W.button({ Parent = row, Size = UDim2.fromOffset(math.max(56, #item[2] * 8 + 18), 26), Text = item[2], TextSize = 11, BackgroundColor3 = if on then C.lapis else C.night, TextColor3 = if on then C.white else C.mute, LayoutOrder = i }, function()
				onPick(item[1])
			end)
			W.corner(13).Parent = b
		end
		z(row, 54)
		return row
	end

	-- An item card: rarity shows as border colour AND symbol AND word.
	local function itemCard(parent: Instance, id: string, footer: string?, onTap: (() -> ())?): GuiObject?
		local item = GearCatalog.parse(id)
		if not item then
			return nil
		end
		local r = Theme.rarities[item.rarity]
		local equipped = state.equipped.weapon == id or state.equipped.armour == id
		local card = W.button({ Parent = parent, Size = UDim2.fromOffset(124, 150), Text = "", BackgroundColor3 = C.night }, onTap)
		W.corner(10).Parent = card
		W.stroke(r.colour, if selected == id then 3 else 1.5).Parent = card
		W.frame({ Parent = card, Size = UDim2.new(1, 0, 0, 70), BackgroundColor3 = r.colour, BackgroundTransparency = 0.82 }, { W.corner(10) })
		W.kitIcon(card, item.kit, 44, r.colour, UDim2.fromOffset(62, 42))
		W.text({ Parent = card, Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(110, 12), Text = `{r.symbol} {string.upper(r.name)}`, TextSize = 9, Font = Theme.font.black, TextColor3 = r.colour })
		if item.home then
			W.text({ Parent = card, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 54), Size = UDim2.fromOffset(40, 12), Text = "HOME", TextSize = 8, Font = Theme.font.black, TextColor3 = Theme.towers[item.tower].accent, TextXAlignment = Enum.TextXAlignment.Right })
		end
		W.text({ Parent = card, Position = UDim2.fromOffset(8, 74), Size = UDim2.fromOffset(110, 30), Text = item.name, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		W.text({ Parent = card, Position = UDim2.fromOffset(8, 104), Size = UDim2.fromOffset(110, 12), Text = `{Theme.towers[item.tower].name} · {item.role or "Any role"}`, TextSize = 9, TextColor3 = C.mute, Font = Theme.font.body })
		W.text({ Parent = card, Position = UDim2.fromOffset(8, 128), Size = UDim2.fromOffset(110, 14), Text = footer or (if equipped then "EQUIPPED" else `PWR {item.power}`), TextSize = 11, Font = Theme.font.black, TextColor3 = if equipped then C.gold else C.sand })
		return card
	end

	local function grid(parent: Instance)
		W.new("UIGridLayout", { Parent = parent, CellSize = UDim2.fromOffset(124, 150), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder })
		W.new("UIPadding", { Parent = parent, PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 2) })
	end

	local function refreshWallet()
		ankhPill.Text = W.num((player:GetAttribute("Ankhs") :: number?) or 0)
		shardPill.Text = W.num((player:GetAttribute("Shards") :: number?) or 0)
		keyPill.Text = tostring((player:GetAttribute("Keys") :: number?) or 0)
	end

	-- Chest reveal --------------------------------------------------------------
	local reveal = W.frame({ Parent = panel, Name = "Reveal", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.ink, BackgroundTransparency = 0.08, Visible = false, ZIndex = 80 }, { W.corner(16) })
	local flash = W.frame({ Parent = root, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, BackgroundTransparency = 1, ZIndex = 99 })

	local renderPage: () -> ()

	local function showReveal(result: any, chestId: string)
		reveal:ClearAllChildren()
		W.corner(16).Parent = reveal
		local item = GearCatalog.parse(result.item) :: GearCatalog.Item
		local r = Theme.rarities[item.rarity]
		-- Light beam behind the card, in the rarity colour.
		local beam = W.frame({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(300, 380), BackgroundColor3 = r.colour })
		W.new("UIGradient", { Parent = beam, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 1) }) })
		local holder = W.frame({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.43), Size = UDim2.fromOffset(124, 150), BackgroundTransparency = 1 })
		local cardScale = W.new("UIScale", { Parent = holder, Scale = 0.6 })
		itemCard(holder, result.item)
		W.tween(cardScale, 0.35, { Scale = 1.45 })
		local headline = if result.duplicate then `DUPLICATE  ·  +{result.shards} SHARDS` else `NEW  ·  {r.symbol} {string.upper(r.name)}`
		W.text({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(440, 18), Size = UDim2.fromOffset(600, 34), Text = headline, TextSize = 26, Font = Theme.font.title, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = r.colour })
		W.text({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(440, 52), Size = UDim2.fromOffset(600, 16), Text = item.detail, TextSize = 12, Font = Theme.font.body, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.mute })
		local row = W.frame({ Parent = reveal, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(500, 44), BackgroundTransparency = 1 })
		W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 10) })
		local canEquip = not result.duplicate and (item.role == nil or item.role == player:GetAttribute("Role"))
		if canEquip then
			W.corner(10).Parent = W.button({ Parent = row, Size = UDim2.fromOffset(140, 44), Text = "EQUIP", TextSize = 15, Font = Theme.font.black, BackgroundColor3 = C.gold, TextColor3 = C.ink, LayoutOrder = 1 }, function()
				local res = api.invoke("equip", result.item)
				if not res.ok then
					api.toast(res.reason)
				end
				reveal.Visible = false
			end)
		end
		W.corner(10).Parent = W.button({ Parent = row, Size = UDim2.fromOffset(160, 44), Text = "OPEN ANOTHER", TextSize = 15, Font = Theme.font.black, BackgroundColor3 = C.night, LayoutOrder = 2 }, function()
			reveal.Visible = false
			self.openChest(chestId, nil)
		end)
		W.corner(10).Parent = W.button({ Parent = row, Size = UDim2.fromOffset(120, 44), Text = "DONE", TextSize = 15, Font = Theme.font.black, BackgroundColor3 = C.night, LayoutOrder = 3 }, function()
			reveal.Visible = false
		end)
		z(reveal, 80)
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

	-- Pages ---------------------------------------------------------------------
	local pages: { [string]: () -> () } = {}

	local function robuxButton(parent: Instance, pos: UDim2, size: UDim2, price: number, id: string)
		local owned = state.cosmetics[id]
		local b = W.button({ Parent = parent, Position = pos, Size = size, Text = if owned then "OWNED" else `{Theme.ROBUX} {price}`, TextSize = 15, Font = Theme.font.black, BackgroundColor3 = if owned then C.night else C.robux, TextColor3 = C.white }, function()
			if owned then
				return
			end
			local res = api.invoke("robux", id)
			if not res.ok then
				api.toast(res.reason)
			end
		end)
		W.corner(8).Parent = b
		return b
	end

	function pages.featured()
		local s = scroller(16)
		W.new("UIGridLayout", { Parent = s, CellSize = UDim2.fromOffset(214, 150), CellPadding = UDim2.fromOffset(10, 10) })
		for i, item in Catalog.robuxFeatured do
			local accent = if item.tower then Theme.towers[item.tower].accent else C.sand
			local card = W.frame({ Parent = s, BackgroundColor3 = C.night, LayoutOrder = i }, { W.corner(10), W.stroke(C.robuxDeep, 1.5) })
			W.frame({ Parent = card, Size = UDim2.new(0, 4, 1, -20), Position = UDim2.fromOffset(0, 10), BackgroundColor3 = accent }, { W.corner(2) })
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(190, 12), Text = KIND_LABEL[item.kind] or item.kind, TextSize = 9, Font = Theme.font.black, TextColor3 = C.robux })
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 24), Size = UDim2.fromOffset(190, 22), Text = item.name, TextSize = 16, Font = Theme.font.title })
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 50), Size = UDim2.fromOffset(190, 40), Text = item.blurb, TextSize = 11, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
			robuxButton(card, UDim2.fromOffset(14, 104), UDim2.fromOffset(186, 34), item.price, item.id)
		end
		W.text({ Parent = content, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 12), Text = "Rotates daily. Direct purchases: you see exactly what you get.", TextSize = 9, TextColor3 = C.mute, Font = Theme.font.body })
	end

	function pages.pass()
		local pass = Catalog.ascentPass
		W.text({ Parent = content, Size = UDim2.fromOffset(440, 24), Text = pass.name, TextSize = 20, Font = Theme.font.title })
		W.text({ Parent = content, Position = UDim2.fromOffset(0, 26), Size = UDim2.fromOffset(440, 30), Text = pass.blurb, TextSize = 11, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		robuxButton(content, UDim2.new(1, -170, 0, 4), UDim2.fromOffset(170, 44), pass.price, pass.id)
		local tableFrame = W.frame({ Parent = content, Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 0, 230), BackgroundColor3 = C.night }, { W.corner(10) })
		local cols: { any } = { { "TIER", 0, 70 }, { "FREE TRACK", 70, 280 }, { "PREMIUM TRACK", 350, 330 } }
		for _, col in cols do
			W.text({ Parent = tableFrame, Position = UDim2.fromOffset(14 + col[2], 10), Size = UDim2.fromOffset(col[3], 14), Text = col[1], TextSize = 10, Font = Theme.font.black, TextColor3 = if col[1] == "PREMIUM TRACK" then C.robux else C.mute })
		end
		for i, row in pass.preview do
			local ry = 10 + i * 38
			W.frame({ Parent = tableFrame, Position = UDim2.fromOffset(10, ry - 6), Size = UDim2.new(1, -20, 0, 1), BackgroundColor3 = C.line })
			W.text({ Parent = tableFrame, Position = UDim2.fromOffset(14, ry), Size = UDim2.fromOffset(60, 24), Text = tostring(row.tier), TextSize = 18, Font = Theme.font.title, TextColor3 = C.gold })
			W.text({ Parent = tableFrame, Position = UDim2.fromOffset(84, ry), Size = UDim2.fromOffset(270, 24), Text = row.free, TextSize = 13 })
			W.text({ Parent = tableFrame, Position = UDim2.fromOffset(364, ry), Size = UDim2.fromOffset(310, 24), Text = row.premium, TextSize = 13 })
		end
		W.text({ Parent = content, Position = UDim2.fromOffset(0, 302), Size = UDim2.new(1, 0, 0, 14), Text = "Tiers come from playing. The pass never gives Ankhs, keys, chests, gear or XP.", TextSize = 10, TextColor3 = C.robux, Font = Theme.font.bold })
	end

	function pages.vip()
		local v = Catalog.vip
		local card = W.frame({ Parent = content, Size = UDim2.fromOffset(420, 200), BackgroundColor3 = C.night }, { W.corner(12), W.stroke(C.robuxDeep, 1.5) })
		W.text({ Parent = card, Position = UDim2.fromOffset(18, 16), Size = UDim2.fromOffset(380, 26), Text = v.name, TextSize = 22, Font = Theme.font.title })
		W.text({ Parent = card, Position = UDim2.fromOffset(18, 46), Size = UDim2.fromOffset(380, 20), Text = `{Theme.ROBUX} {v.price} a {v.period}`, TextSize = 16, Font = Theme.font.black, TextColor3 = C.robux })
		W.text({ Parent = card, Position = UDim2.fromOffset(18, 76), Size = UDim2.fromOffset(384, 60), Text = v.blurb, TextSize = 12, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		W.text({ Parent = card, Position = UDim2.fromOffset(18, 150), Size = UDim2.fromOffset(384, 30), Text = "Roblox sells private servers from the game page, not in game. This card tells players where to go.", TextSize = 10, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true })
	end

	local function chestArt(parent: Instance, chestId: string)
		local body, trim = Color3.fromHex("8A6A44"), Color3.fromHex("C8875A")
		if chestId == "gilded" then
			body, trim = Color3.fromHex("B8862B"), C.gold
		elseif chestId == "divine" then
			body, trim = C.lapis, Color3.fromHex("F5F1E6")
		end
		local f = W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(110, 74), BackgroundTransparency = 1 })
		W.frame({ Parent = f, Position = UDim2.fromOffset(6, 30), Size = UDim2.fromOffset(98, 44), BackgroundColor3 = body }, { W.corner(4), W.stroke(trim, 2) })
		W.frame({ Parent = f, Position = UDim2.fromOffset(2, 8), Size = UDim2.fromOffset(106, 26), BackgroundColor3 = body }, { W.corner(12), W.stroke(trim, 2) })
		W.frame({ Parent = f, Position = UDim2.fromOffset(48, 8), Size = UDim2.fromOffset(14, 66), BackgroundColor3 = trim })
		W.frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(55, 38), Size = UDim2.fromOffset(16, 16), Rotation = 45, BackgroundColor3 = C.ink }, { W.stroke(trim, 2) })
	end

	function pages.chests()
		local pity = (player:GetAttribute("Pity") :: number?) or 0
		local row = W.frame({ Parent = content, Size = UDim2.new(1, 0, 1, -16), BackgroundTransparency = 1 })
		W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 12) })
		for i, chest in Catalog.chests do
			local card = W.frame({ Parent = row, Size = UDim2.fromOffset(212, 306), BackgroundColor3 = C.night, LayoutOrder = i }, { W.corner(12), W.stroke(C.goldDeep, 1.5) })
			chestArt(card, chest.id)
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 92), Size = UDim2.fromOffset(184, 22), Text = chest.name, TextSize = 18, Font = Theme.font.title, TextXAlignment = Enum.TextXAlignment.Center })
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 114), Size = UDim2.fromOffset(184, 14), Text = chest.source, TextSize = 10, Font = Theme.font.body, TextColor3 = C.mute, TextXAlignment = Enum.TextXAlignment.Center })
			-- Odds, always visible before opening.
			local oy = 134
			for _, key in Theme.rarityOrder do
				local p = chest.odds[key] or 0
				if p > 0 then
					local r = Theme.rarities[key]
					W.text({ Parent = card, Position = UDim2.fromOffset(20, oy), Size = UDim2.fromOffset(120, 14), Text = `{r.symbol}  {r.name}`, TextSize = 11, TextColor3 = r.colour })
					local pct = p * 100
					W.text({ Parent = card, Position = UDim2.fromOffset(120, oy), Size = UDim2.fromOffset(72, 14), Text = if pct < 1 then string.format("%.1f%%", pct) else string.format("%g%%", math.floor(pct * 10 + 0.5) / 10), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right })
					oy += 16
				end
			end
			W.text({ Parent = card, Position = UDim2.fromOffset(14, 218), Size = UDim2.fromOffset(184, 12), Text = `Legendary+ guaranteed within {Catalog.PITY - pity}`, TextSize = 9, Font = Theme.font.body, TextColor3 = C.mute, TextXAlignment = Enum.TextXAlignment.Center })
			-- Buttons
			if chest.id == "divine" then
				local have = (player:GetAttribute("DivineChests") :: number?) or 0
				local b = W.button({ Parent = card, Position = UDim2.fromOffset(14, 256), Size = UDim2.fromOffset(184, 38), Text = if have > 0 then `OPEN  ({have})` else "EARN IT IN THE CLIMB", TextSize = 13, Font = Theme.font.black, BackgroundColor3 = if have > 0 then C.gold else C.ink, TextColor3 = if have > 0 then C.ink else C.mute }, function()
					self.openChest("divine")
				end)
				W.corner(8).Parent = b
			else
				local b = W.button({ Parent = card, Position = UDim2.fromOffset(14, 256), Size = UDim2.fromOffset(184, 38), Text = "", BackgroundColor3 = C.gold }, function()
					self.openChest(chest.id, nil)
				end)
				W.corner(8).Parent = b
				W.text({ Parent = b, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -30, 1, 0), Text = `OPEN  ·  {W.num(chest.ankhs :: number)}`, TextSize = 14, Font = Theme.font.black, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center })
				W.ankh(b, 22, UDim2.new(1, -36, 0, 8), C.ink)
				if chest.keys then
					local k = W.button({ Parent = card, Position = UDim2.fromOffset(14, 230), Size = UDim2.fromOffset(184, 22), Text = `or use a god key  ({player:GetAttribute("Keys") or 0})`, TextSize = 11, BackgroundColor3 = C.ink, TextColor3 = C.gold }, function()
						self.openChest(chest.id, "key")
					end)
					W.corner(6).Parent = k
				end
			end
		end
		W.text({ Parent = content, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 12), Text = "Chests hold real gear. Ankhs, keys and chests are earned only and can never be bought with Robux.", TextSize = 9, TextColor3 = C.gold, Font = Theme.font.bold })
	end

	function pages.shards()
		local role = (player:GetAttribute("Role") :: string?) or "Warrior"
		local towers = {}
		for _, t in Theme.towerOrder do
			table.insert(towers, { t, Theme.towers[t].name })
		end
		chips(content, UDim2.fromOffset(0, 0), towers, shardTower, function(t)
			shardTower = t
			renderPage()
		end)
		local rarities = {}
		for _, r in Theme.rarityOrder do
			table.insert(rarities, { r, Theme.rarities[r].symbol .. " " .. Theme.rarities[r].name })
		end
		chips(content, UDim2.fromOffset(0, 32), rarities, shardRarity, function(r)
			shardRarity = r
			renderPage()
		end)
		local s = scroller(66)
		s.Position = UDim2.fromOffset(0, 66)
		grid(s)
		local n = 0
		for _, b in GearCatalog.bases() do
			local kitRole = GearCatalog.kitRole[b.kit]
			if b.tower == shardTower and (kitRole == role or kitRole == nil) then
				local id = `{b.tower}:{b.kit}:{b.variant}:{shardRarity}`
				if not state.gear[id] then
					n += 1
					local price = Catalog.shardPrice[shardRarity]
					local card = itemCard(s, id, `{W.num(price)} SHARDS`, function()
						local res = api.invoke("shardBuy", id)
						api.toast(if res.ok then "Bought. It's in your Bag." else res.reason)
					end)
					if card then
						card.LayoutOrder = n
					end
				end
			end
		end
		W.text({ Parent = content, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(260, 14), Text = `Showing {role} gear and armour you don't own`, TextSize = 10, Font = Theme.font.body, TextColor3 = C.mute, TextXAlignment = Enum.TextXAlignment.Right })
	end

	function pages.bag()
		local filters = { { "all", "All" }, { "sword", "Swords" }, { "shield", "Shields" }, { "mage_staff", "Mage" }, { "healer_staff", "Healer" }, { "armour", "Armour" } }
		chips(content, UDim2.fromOffset(0, 0), filters, bagFilter, function(f)
			bagFilter = f
			renderPage()
		end)
		local s = scroller(34)
		s.Position = UDim2.fromOffset(0, 34)
		s.Size = UDim2.new(1, -222, 1, -34)
		grid(s)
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
			return a.power > b.power
		end)
		for i, item in items do
			local card = itemCard(s, item.id, nil, function()
				selected = item.id
				renderPage()
			end)
			if card then
				card.LayoutOrder = i
			end
		end
		-- Detail panel
		local detail = W.frame({ Parent = content, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 34), Size = UDim2.new(0, 212, 1, -34), BackgroundColor3 = C.night }, { W.corner(12) })
		local item = selected and GearCatalog.parse(selected)
		if not item then
			W.text({ Parent = detail, Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(184, 60), Text = "Tap an item to see it and equip it.", TextSize = 12, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
			return
		end
		local r = Theme.rarities[item.rarity]
		W.stroke(r.colour, 1.5).Parent = detail
		W.kitIcon(detail, item.kit, 80, r.colour, UDim2.fromOffset(106, 56))
		W.text({ Parent = detail, Position = UDim2.fromOffset(14, 104), Size = UDim2.fromOffset(184, 14), Text = `{r.symbol} {string.upper(r.name)}`, TextSize = 11, Font = Theme.font.black, TextColor3 = r.colour })
		W.text({ Parent = detail, Position = UDim2.fromOffset(14, 120), Size = UDim2.fromOffset(184, 22), Text = item.name, TextSize = 18, Font = Theme.font.title })
		W.text({ Parent = detail, Position = UDim2.fromOffset(14, 144), Size = UDim2.fromOffset(184, 28), Text = item.detail, TextSize = 10, Font = Theme.font.body, TextColor3 = C.mute, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		W.text({ Parent = detail, Position = UDim2.fromOffset(14, 176), Size = UDim2.fromOffset(184, 18), Text = `Power {item.power}  (placeholder)`, TextSize = 13 })
		local tower = Theme.towers[item.tower]
		local affinity = if item.role == nil then "Fits every role" elseif item.home then `Home gear: +8% for {item.role}` else `{tower.name}'s home role is {tower.home}`
		W.text({ Parent = detail, Position = UDim2.fromOffset(14, 196), Size = UDim2.fromOffset(184, 14), Text = affinity, TextSize = 10, TextColor3 = if item.home then tower.accent else C.mute, Font = Theme.font.bold })
		local equipped = state.equipped.weapon == item.id or state.equipped.armour == item.id
		local b = W.button({ Parent = detail, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14), Size = UDim2.new(1, -28, 0, 40), Text = if equipped then "EQUIPPED" else "EQUIP", TextSize = 15, Font = Theme.font.black, BackgroundColor3 = if equipped then C.ink else C.gold, TextColor3 = if equipped then C.gold else C.ink }, function()
			if equipped then
				return
			end
			local res = api.invoke("equip", item.id)
			if not res.ok then
				api.toast(res.reason)
			end
		end)
		W.corner(8).Parent = b
	end

	renderPage = function()
		clear()
		local p: any = PAGES[1]
		for _, entry in PAGES do
			if entry.id == page then
				p = entry
			end
		end
		local robux = p.store == "robux"
		title.Text = p.label
		rule.Text = if robux then "Robux buys looks only. Never gear, chests, Ankhs or keys." else "Earned in the climb. Ankhs, keys and chests can't be bought with Robux."
		rule.TextColor3 = if robux then C.robux else C.gold
		walletRow.Visible = not robux -- the Ankh wallet never sits on a Robux page
		for id, b in railButtons do
			local on = id == page
			b.BackgroundColor3 = if on then C.ink else C.night
			b.TextColor3 = if on then C.white else C.mute
			;(b:FindFirstChild("Mark") :: Frame).Visible = on
		end
		refreshWallet()
		pages[page]()
		z(content, 53)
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
		uiScale.Scale = math.min(size.X / 910, size.Y / 420)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(self.fit)

	return self
end

return Shop
