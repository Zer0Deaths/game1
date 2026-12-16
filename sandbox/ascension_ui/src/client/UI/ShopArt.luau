--!strict
-- ShopArt: the look of the shop, drawn from frames so nothing needs uploading.
-- ASCENSION UI SANDBOX. Style follows Jason's reference (16 Dec): a bold tilted
-- title, a tab row along the top, big glowing angled offer cards with a ribbon
-- name, a season badge and a chunky price button under each, a currency bar
-- along the bottom and a big Back button. Themed for Ascension: lapis and gold,
-- four-pointed stars, an obelisk slash, a winged sun disc and dunes.
--
-- Card art: every card has an `art` key. Until Jason uploads painted card art,
-- the procedural pieces below draw it. To use an image, put an rbxassetid in the
-- catalog's `art` field and ShopArt.art() shows it instead.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local C = Theme.colour
local hex = Color3.fromHex
local ShopArt = {}

-- Display face: heavy italic, like the reference's sticker lettering.
ShopArt.FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
ShopArt.OUTLINE = hex("1A0B3D")

type Accent = { top: Color3, bottom: Color3, glow: Color3, ribbon: Color3, ink: Color3 }
ShopArt.ACCENTS = {
	violet = { top = hex("F08CFF"), bottom = hex("7A2CD6"), glow = hex("E26BFF"), ribbon = hex("FFE6FF"), ink = hex("8B1FC9") },
	lapis = { top = hex("8FD3FF"), bottom = hex("2B4FD6"), glow = hex("5FB8FF"), ribbon = hex("E6F6FF"), ink = hex("1F47C8") },
	amber = { top = hex("FFD27A"), bottom = hex("E8731C"), glow = hex("FFB347"), ribbon = hex("FFF3DC"), ink = hex("D2560F") },
	gold = { top = hex("FFF0A8"), bottom = hex("D9961A"), glow = hex("FFD24A"), ribbon = hex("FFF8DC"), ink = hex("A8650A") },
	crimson = { top = hex("FF8FB0"), bottom = hex("B3123F"), glow = hex("FF4F7F"), ribbon = hex("FFE3EC"), ink = hex("A3123B") },
	teal = { top = hex("9CFFE9"), bottom = hex("12A38A"), glow = hex("3FF0CB"), ribbon = hex("E3FFF8"), ink = hex("0E7F6C") },
	slate = { top = hex("C9D2E8"), bottom = hex("5A6788"), glow = hex("A9B7D8"), ribbon = hex("F1F4FB"), ink = hex("3F4B6B") },
} :: { [string]: Accent }

-- Rarity -> accent, for gear cards and chest reveals.
ShopArt.RARITY_ACCENT = { common = "slate", rare = "lapis", epic = "violet", legendary = "amber", mythic = "crimson" } :: { [string]: string }

local function seq(points: { { number } }): NumberSequence
	local keys = {}
	for _, p in points do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(keys)
end

local function cseq(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new(a, b)
end

-- Sticker text: heavy italic, thick dark outline, optional gradient fill.
function ShopArt.display(props: { [string]: any }, outline: number?, gradient: ColorSequence?): TextLabel
	local p = table.clone(props)
	p.BackgroundTransparency = 1
	p.FontFace = ShopArt.FONT
	p.TextColor3 = p.TextColor3 or C.white
	p.TextXAlignment = p.TextXAlignment or Enum.TextXAlignment.Center
	local t = W.new("TextLabel", p) :: TextLabel
	W.new("UIStroke", { Parent = t, Color = ShopArt.OUTLINE, Thickness = outline or 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round })
	if gradient then
		W.new("UIGradient", { Parent = t, Color = gradient, Rotation = 90 })
	end
	return t
end

-- Background --------------------------------------------------------------------

function ShopArt.background(parent: GuiObject)
	local bg = W.frame({ Parent = parent, Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, ZIndex = 0 })
	W.new("UIGradient", { Parent = bg, Rotation = 35, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hex("2A1C7A")),
		ColorSequenceKeypoint.new(0.55, hex("4B2BB0")),
		ColorSequenceKeypoint.new(1, hex("1C2F86")),
	}) })
	-- Scattered four-pointed stars (the Ascension Mark motif), fixed seed so it never shimmers.
	local rng = Random.new(31)
	for _ = 1, 46 do
		local s = rng:NextInteger(8, 16)
		local star = W.star4(bg, s, UDim2.fromScale(rng:NextNumber(), rng:NextNumber()), hex("B8A6FF"))
		star.BackgroundTransparency = 1
		for _, bar in star:GetChildren() do
			if bar:IsA("Frame") then
				bar.BackgroundTransparency = 0.55
			end
		end
	end
	-- Obelisk slash down the left: the reference's lightning, as a gold-edged obelisk edge.
	local slash = W.frame({ Parent = bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 70, 0.5, 0), Size = UDim2.new(0, 46, 1.6, 0), Rotation = 16, BackgroundColor3 = hex("1A0B3D") })
	W.frame({ Parent = slash, Position = UDim2.fromOffset(6, 0), Size = UDim2.new(0, 10, 1, 0), BackgroundColor3 = C.gold })
	W.frame({ Parent = slash, Position = UDim2.fromOffset(22, 0), Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = hex("C9A2FF") })
	-- Winged sun disc, top right, partly off screen (the reference's cloud corner).
	local sun = W.frame({ Parent = bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -22, 0, 12), Size = UDim2.fromOffset(150, 70), BackgroundTransparency = 1 })
	W.new("UIScale", { Parent = sun, Scale = 0.72 })
	for side = -1, 1, 2 do
		for i = 0, 2 do
			W.frame({ Parent = sun, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, side * (40 + i * 6), 0.5, 4 + i * 8), Size = UDim2.fromOffset(70 - i * 12, 12), Rotation = side * (12 + i * 6), BackgroundColor3 = hex("F6E3B4") }, { W.round(), W.stroke(ShopArt.OUTLINE, 3) })
		end
	end
	W.frame({ Parent = sun, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = C.gold }, { W.round(), W.stroke(ShopArt.OUTLINE, 3.5) })
	-- Dunes and a pyramid, bottom left.
	for i, d in { { -30, 60, 200 }, { 60, 40, 150 } } do
		W.frame({ Parent = bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, d[1], 1, d[2] - 20), Size = UDim2.fromOffset(d[3], d[3]), Rotation = 45, BackgroundColor3 = if i == 1 then hex("F6E3B4") else hex("E9C98A") }, { W.corner(18), W.stroke(ShopArt.OUTLINE, 3.5) })
	end
	return bg
end

-- Title ("SHOP"), tilted, gold, outlined, with a sparkle.
function ShopArt.title(parent: GuiObject, text: string): TextLabel
	local t = ShopArt.display({ Parent = parent, Name = "Title", Position = UDim2.fromOffset(28, 14), Size = UDim2.fromOffset(190, 64), Text = text, TextSize = 56, Rotation = -7, TextXAlignment = Enum.TextXAlignment.Left }, 4, ColorSequence.new({
		ColorSequenceKeypoint.new(0, hex("FFFFFF")),
		ColorSequenceKeypoint.new(0.45, hex("FFE27A")),
		ColorSequenceKeypoint.new(1, hex("FF9F1C")),
	}))
	W.star4(parent, 26, UDim2.fromOffset(34, 22), C.white)
	return t
end

-- Season / pity badge: a diamond on the card's bottom-left corner plus a line of text.
function ShopArt.badge(parent: GuiObject, top: string, bottom: string, line: string?, clock: boolean?)
	local d = W.frame({ Parent = parent, Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 14, 1, -16), Size = UDim2.fromOffset(42, 42), Rotation = 45, BackgroundColor3 = hex("8E5CF0"), ZIndex = 8 }, { W.corner(6), W.stroke(C.white, 2) })
	local holder = W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 14, 1, -16), Size = UDim2.fromOffset(56, 28), BackgroundTransparency = 1, ZIndex = 9 })
	ShopArt.display({ Parent = holder, Size = UDim2.new(1, 0, 0.5, 0), Text = top, TextSize = 9, ZIndex = 9 }, 1.5)
	ShopArt.display({ Parent = holder, Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0.5, 0), Text = bottom, TextSize = 9, ZIndex = 9 }, 1.5)
	if line then
		local l = ShopArt.display({ Parent = parent, Position = UDim2.new(0, 42, 1, -27), Size = UDim2.fromOffset(110, 20), Text = line, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 9 }, 2)
		if clock then
			local c = W.frame({ Parent = l, Position = UDim2.new(0, l.TextBounds.X + 6, 0.5, -7), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ZIndex = 9 }, { W.round(), W.stroke(C.white, 2) })
			W.frame({ Parent = c, Position = UDim2.fromOffset(6, 2), Size = UDim2.fromOffset(2, 6), BackgroundColor3 = C.white, ZIndex = 9 })
			W.frame({ Parent = c, Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(4, 2), BackgroundColor3 = C.white, ZIndex = 9 })
		end
	end
	return d
end

-- "15D 9H" until a unix time.
function ShopArt.countdown(endsAt: number, now: number): string
	local left = math.max(0, endsAt - now)
	local d = math.floor(left / 86400)
	local h = math.floor((left % 86400) / 3600)
	if d > 0 then
		return `{d}D {h}H`
	end
	return `{h}H {math.floor((left % 3600) / 60)}M`
end

-- Recolour an icon built from frames (keys are gold by default).
function ShopArt.tint(icon: Frame, colour: Color3): Frame
	for _, d in icon:GetDescendants() do
		if d:IsA("Frame") and d.BackgroundTransparency < 1 then
			d.BackgroundColor3 = colour
		elseif d:IsA("UIStroke") then
			d.Color = colour
		end
	end
	return icon
end

-- Chunky price button. kind: "robux" (lime, Roblox's own green family), "marks" (gold),
-- "key" (gold, key icon), "gold" (gold, no icon), "off" (disabled grey), "info" (violet, not a purchase).
function ShopArt.priceButton(parent: GuiObject, centre: UDim2, size: Vector2, kind: string, text: string, onClick: (() -> ())?): TextButton
	local face = ({ robux = hex("8EE51F"), marks = hex("FFC83D"), key = hex("FFC83D"), gold = hex("FFC83D"), off = hex("8A8FA8"), info = hex("9C6BFF") } :: any)[kind] or hex("8EE51F")
	local edge = ({ robux = hex("3E8A0A"), marks = hex("A8650A"), key = hex("A8650A"), gold = hex("A8650A"), off = hex("4C5068"), info = hex("5A2CC0") } :: any)[kind] or hex("3E8A0A")
	local b = W.button({ Parent = parent, Name = "Price", AnchorPoint = Vector2.new(0.5, 0.5), Position = centre, Size = UDim2.fromOffset(size.X, size.Y), Text = "", BackgroundColor3 = edge, ZIndex = 10 }, onClick)
	W.corner(6).Parent = b
	W.stroke(ShopArt.OUTLINE, 2.5).Parent = b
	local top = W.frame({ Parent = b, Size = UDim2.new(1, 0, 1, -5), BackgroundColor3 = face, ZIndex = 10 }, { W.corner(6) })
	W.new("UIGradient", { Parent = top, Rotation = 90, Transparency = seq({ { 0, 0 }, { 0.5, 0 }, { 1, 0.15 } }), Color = cseq(C.white, Color3.fromRGB(225, 225, 225)) })
	W.frame({ Parent = top, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 4), BackgroundColor3 = C.white, BackgroundTransparency = 0.55, ZIndex = 11 }, { W.round() })
	local row = W.frame({ Parent = top, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 11 })
	W.new("UIListLayout", { Parent = row, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6) })
	local iconSize = math.floor(size.Y * 0.5)
	if kind == "robux" then
		ShopArt.display({ Parent = row, Size = UDim2.fromOffset(iconSize + 2, iconSize), Text = Theme.ROBUX, TextSize = iconSize, LayoutOrder = 1, ZIndex = 12 }, 2)
	elseif kind == "marks" then
		local m = W.mark(row, iconSize, nil)
		m.LayoutOrder = 1
		m.ZIndex = 12
	elseif kind == "key" then
		local k = ShopArt.tint(W.key(row, iconSize, nil), ShopArt.OUTLINE)
		k.LayoutOrder = 1
	end
	local label = ShopArt.display({ Parent = row, Size = UDim2.fromOffset(10, size.Y), AutomaticSize = Enum.AutomaticSize.X, Text = text, TextSize = math.floor(size.Y * 0.5), LayoutOrder = 2, ZIndex = 12 }, 2.5)
	label.TextXAlignment = Enum.TextXAlignment.Left
	return b
end

-- Back button, bottom right: a bold arrow and BACK, tilted like the title.
-- Each arrow part is drawn twice: dark and a little bigger first, then white on top.
function ShopArt.back(parent: GuiObject, onClick: () -> ()): TextButton
	local b = W.button({ Parent = parent, Name = "Back", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -6), Size = UDim2.fromOffset(84, 72), Text = "", BackgroundTransparency = 1, Rotation = -8, ZIndex = 20 }, onClick)
	for layer = 1, 2 do
		local grow = if layer == 1 then 4 else 0
		local colour = if layer == 1 then ShopArt.OUTLINE else C.white
		W.frame({ Parent = b, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(30 - grow, 24), Size = UDim2.fromOffset(46 + grow * 2, 14 + grow * 2), BackgroundColor3 = colour, ZIndex = 20 + layer }, { W.corner(5) })
		W.frame({ Parent = b, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(30, 24), Size = UDim2.fromOffset(28 + grow * 2, 28 + grow * 2), Rotation = 45, BackgroundColor3 = colour, ZIndex = 20 + layer }, { W.corner(4) })
	end
	ShopArt.display({ Parent = b, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(84, 30), Text = "BACK", TextSize = 26, ZIndex = 23 }, 3.5)
	return b
end

-- Card art ------------------------------------------------------------------------

local function body(parent: Instance, colour: Color3, x: number, y: number, w: number, h: number, z: number?)
	return W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), BackgroundColor3 = colour, ZIndex = z or 4 }, { W.corner(4), W.stroke(ShopArt.OUTLINE, 2) })
end

-- Blocky avatar wearing an outfit (colours: robe, trim, sash).
local function outfit(parent: Instance, robe: Color3, trim: Color3, sash: Color3, x: number, y: number, k: number)
	local skin = hex("C9A27A")
	body(parent, skin, x, y - 0.30 * k, 0.16 * k, 0.15 * k) -- head
	body(parent, trim, x, y - 0.385 * k, 0.2 * k, 0.05 * k) -- headdress band
	body(parent, robe, x, y - 0.06 * k, 0.3 * k, 0.3 * k) -- torso
	body(parent, robe, x - 0.21 * k, y - 0.06 * k, 0.11 * k, 0.3 * k) -- arms
	body(parent, robe, x + 0.21 * k, y - 0.06 * k, 0.11 * k, 0.3 * k)
	body(parent, sash, x, y + 0.06 * k, 0.31 * k, 0.05 * k) -- belt
	body(parent, robe, x - 0.075 * k, y + 0.26 * k, 0.14 * k, 0.32 * k) -- legs / kilt
	body(parent, robe, x + 0.075 * k, y + 0.26 * k, 0.14 * k, 0.32 * k)
	body(parent, trim, x, y - 0.19 * k, 0.32 * k, 0.05 * k) -- collar
end

local function sword(parent: Instance, blade: Color3, glow: Color3, x: number, y: number, k: number, rot: number)
	local f = W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(0.2 * k, 0.7 * k), Rotation = rot, BackgroundTransparency = 1, ZIndex = 5 })
	W.frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, -0.04), Size = UDim2.fromScale(0.9, 0.78), BackgroundColor3 = glow, BackgroundTransparency = 0.6, ZIndex = 4 }, { W.round() })
	W.frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.42, 0.7), BackgroundColor3 = blade, ZIndex = 5 }, { W.corner(6), W.stroke(ShopArt.OUTLINE, 2) })
	W.frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.fromScale(1, 0.07), BackgroundColor3 = C.gold, ZIndex = 6 }, { W.corner(3), W.stroke(ShopArt.OUTLINE, 2) })
	W.frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.75), Size = UDim2.fromScale(0.26, 0.22), BackgroundColor3 = hex("5A3A22"), ZIndex = 5 }, { W.corner(3), W.stroke(ShopArt.OUTLINE, 2) })
end

-- Reliquary chest (Reward Chests: an Egyptian reliquary with five seals).
local function reliquary(parent: Instance, a: Accent, x: number, y: number, k: number)
	local base = body(parent, a.bottom, x, y + 0.1 * k, 0.62 * k, 0.36 * k, 5)
	local lid = body(parent, a.top, x, y - 0.13 * k, 0.68 * k, 0.16 * k, 6)
	;(lid:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0, 14)
	body(parent, C.gold, x, y + 0.02 * k, 0.1 * k, 0.56 * k, 7)
	-- Five seals along the band.
	for i = -2, 2 do
		W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x + i * 0.1 * k, y + 0.2 * k), Size = UDim2.fromScale(0.055 * k, 0.055 * k), Rotation = 45, BackgroundColor3 = a.ribbon, ZIndex = 8 }, { W.stroke(ShopArt.OUTLINE, 1.5) })
	end
	W.frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y - 0.02 * k), Size = UDim2.fromScale(0.12 * k, 0.12 * k), Rotation = 45, BackgroundColor3 = ShopArt.OUTLINE, ZIndex = 8 }, { W.stroke(C.gold, 2) })
	return base
end

-- Draws the art for a card. `key` is a procedural key or an rbxassetid.
function ShopArt.art(canvas: GuiObject, key: string, a: Accent)
	if string.find(key, "^rbxassetid://") then
		W.new("ImageLabel", { Parent = canvas, Size = UDim2.fromScale(0.86, 0.72), Position = UDim2.fromScale(0.5, 0.46), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = key, ScaleType = Enum.ScaleType.Fit, ZIndex = 5 })
		return
	end
	if key == "outfit_sword" then
		outfit(canvas, hex("F4EBD6"), C.gold, hex("2B4FD6"), 0.4, 0.46, 1.05)
		sword(canvas, hex("2A2238"), hex("C08BFF"), 0.72, 0.4, 0.9, 28)
	elseif key == "outfit_trail" then
		for i = 0, 2 do
			W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.34 - i * 0.05, 0.5 + i * 0.1), Size = UDim2.fromScale(0.5, 0.05), Rotation = -12, BackgroundColor3 = hex("FFE6B0"), BackgroundTransparency = 0.2 + i * 0.2, ZIndex = 4 }, { W.round() })
		end
		outfit(canvas, hex("E7B46A"), hex("FFF3DC"), hex("B0471A"), 0.58, 0.46, 1)
	elseif key == "pass" then
		-- Winged sun disc over a big 50.
		for side = -1, 1, 2 do
			W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + side * 0.24, 0.17), Size = UDim2.fromScale(0.3, 0.07), Rotation = side * 10, BackgroundColor3 = hex("F6E3B4"), ZIndex = 5 }, { W.round(), W.stroke(ShopArt.OUTLINE, 2) })
		end
		W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.17), Size = UDim2.fromScale(0.2, 0.2), BackgroundColor3 = C.gold, ZIndex = 6 }, { W.round(), W.stroke(ShopArt.OUTLINE, 2.5) })
		ShopArt.display({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromScale(0.9, 0.46), Text = "50", TextScaled = true, ZIndex = 6 }, 4, ColorSequence.new(C.white, hex("FFE27A")))
		ShopArt.display({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.88), Size = UDim2.fromScale(1, 0.14), Text = "TIERS OF LOOKS", TextScaled = true, ZIndex = 6 }, 2.5)
	elseif key == "vip" then
		-- A gate: two pylons and a lintel, with a crew of four tiny crests in it.
		body(canvas, hex("F6E3B4"), 0.3, 0.5, 0.16, 0.5, 5)
		body(canvas, hex("F6E3B4"), 0.7, 0.5, 0.16, 0.5, 5)
		body(canvas, C.gold, 0.5, 0.25, 0.62, 0.1, 6)
		for i, role in Theme.roleOrder do
			W.roleCrest(canvas, role, 20, UDim2.new(0.5, (i - 2.5) * 23 - 10, 0.62, -10)).ZIndex = 6
		end
	elseif key == "emote" then
		outfit(canvas, a.bottom, C.gold, a.ribbon, 0.5, 0.48, 1)
		for i = 0, 2 do
			W.star4(canvas, 16 + i * 6, UDim2.fromScale(0.2 + i * 0.3, 0.2 + (i % 2) * 0.1), C.white).ZIndex = 6
		end
	elseif key == "title" then
		body(canvas, hex("F6E3B4"), 0.5, 0.48, 0.8, 0.26, 5)
		ShopArt.display({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.72, 0.16), Text = "THE UNBOWED", TextScaled = true, ZIndex = 7 }, 2, ColorSequence.new(C.gold, hex("FF9F1C")))
	elseif key == "skin" then
		sword(canvas, hex("2A2238"), hex("C08BFF"), 0.5, 0.46, 1.2, 30)
	elseif key == "aura" then
		for i = 0, 2 do
			W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.fromScale(0.75 - i * 0.18, 0.16 - i * 0.03), BackgroundTransparency = 1, ZIndex = 4 + i }, { W.round(), W.stroke(hex("B98CFF"), 4 - i) })
		end
		outfit(canvas, hex("3A2A6A"), hex("B98CFF"), hex("F6E3B4"), 0.5, 0.42, 0.9)
	elseif key == "trail" then
		for i = 0, 3 do
			W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.45 - i * 0.04, 0.35 + i * 0.1), Size = UDim2.fromScale(0.7, 0.05), Rotation = -18, BackgroundColor3 = hex("BFE6FF"), BackgroundTransparency = i * 0.18, ZIndex = 5 }, { W.round() })
		end
		W.star4(canvas, 26, UDim2.fromScale(0.78, 0.22), C.white).ZIndex = 6
	elseif string.sub(key, 1, 6) == "chest_" then
		reliquary(canvas, a, 0.5, 0.42, 1.25)
	end
end

-- Offer card ------------------------------------------------------------------------

ShopArt.FOOTER_Y = 0.62 -- art above this line, the card's text band below it

export type CardOpts = {
	centre: UDim2, -- where the card's centre sits in `parent`
	size: Vector2,
	rotation: number?,
	accent: string,
	ribbon: string,
	art: string,
	badge: { top: string, bottom: string, line: string?, clock: boolean? }?,
	price: { kind: string, text: string, onClick: (() -> ())? }?,
	footer: ((GuiObject) -> ())?, -- extra content drawn on the card's lower half (odds, lists)
	selected: boolean?,
}

-- A glowing angled card: glow, gradient body with rays and lattice, art, ribbon on top,
-- a badge on the corner and a chunky price button under it.
function ShopArt.card(parent: GuiObject, o: CardOpts): Frame
	local a = ShopArt.ACCENTS[o.accent] or ShopArt.ACCENTS.violet
	local w, h = o.size.X, o.size.Y
	local holder = W.frame({ Parent = parent, Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = o.centre, Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Rotation = o.rotation or 0 })
	-- Glow: two soft layers behind.
	for i, grow in { 22, 10 } do
		W.frame({ Parent = holder, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, grow, 1, grow), BackgroundColor3 = a.glow, BackgroundTransparency = if i == 1 then 0.82 else 0.6, ZIndex = 1 }, { W.corner(14) })
	end
	local canvas = W.new("CanvasGroup", { Parent = holder, Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2 }, { W.corner(8) }) :: CanvasGroup
	-- The gradient lives on a fill frame, not the CanvasGroup: a UIGradient on a
	-- CanvasGroup tints everything inside it, art included.
	local fill = W.frame({ Parent = canvas, Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, ZIndex = 1 })
	W.new("UIGradient", { Parent = fill, Rotation = 90, Color = cseq(a.top, a.bottom) })
	-- Art sits in a square zone over the top part of the card, so shapes never stretch.
	local zoneH = math.floor(h * ShopArt.FOOTER_Y)
	local side = math.min(w - 10, zoneH - 6)
	local zone = W.frame({ Parent = canvas, Name = "Art", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6 + math.floor((zoneH - 6 - side) / 2)), Size = UDim2.fromOffset(side, side), BackgroundTransparency = 1, ZIndex = 4 })
	-- Sunburst rays from the art's centre.
	for i = 0, 7 do
		local ray = W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 6 + zoneH / 2), Size = UDim2.new(1.8, 0, 0, math.floor(h * 0.08)), Rotation = i * 22.5, BackgroundColor3 = C.white, BackgroundTransparency = 0.78, ZIndex = 2 })
		W.new("UIGradient", { Parent = ray, Transparency = seq({ { 0, 1 }, { 0.5, 0.2 }, { 1, 1 } }) })
	end
	-- Diamond lattice over the lower half.
	local step = 26
	for gx = 0, math.ceil(w / step) do
		for gy = 0, math.ceil(h * 0.45 / step) do
			W.frame({ Parent = canvas, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, gx * step + (gy % 2) * step / 2, ShopArt.FOOTER_Y - 0.08, gy * step), Size = UDim2.fromOffset(step * 0.7, step * 0.7), Rotation = 45, BackgroundTransparency = 1, ZIndex = 2 }, { W.stroke(C.white, 1.5, 0.75) })
		end
	end
	ShopArt.art(zone, o.art, a)
	if o.footer then
		o.footer(canvas)
	end
	-- Rim: white inner line, dark outer line.
	W.stroke(C.white, 3).Parent = canvas
	local rim = W.frame({ Parent = holder, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, { W.corner(9), W.stroke(ShopArt.OUTLINE, if o.selected then 4 else 2) })
	if o.selected then
		(rim:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = C.white
	end
	-- Ribbon name on top.
	local ribbon = W.frame({ Parent = holder, Name = "Ribbon", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 8, 0, 6), Size = UDim2.new(0.86, 0, 0, math.max(26, math.floor(h * 0.14))), BackgroundColor3 = C.white, ZIndex = 6 }, { W.corner(4), W.stroke(ShopArt.OUTLINE, 2.5) })
	W.new("UIGradient", { Parent = ribbon, Rotation = 0, Color = cseq(C.white, a.ribbon) })
	local rt = ShopArt.display({ Parent = ribbon, Size = UDim2.fromScale(1, 1), Text = string.upper(o.ribbon), TextScaled = true, TextColor3 = a.ink, ZIndex = 7 }, 2)
	W.new("UITextSizeConstraint", { Parent = rt, MaxTextSize = 24 })
	W.new("UIPadding", { Parent = rt, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) })
	-- Corner badge.
	if o.badge then
		ShopArt.badge(holder, o.badge.top, o.badge.bottom, o.badge.line, o.badge.clock)
	end
	-- Price button: outside the rotation, under the card.
	if o.price then
		local pos = o.centre
		ShopArt.priceButton(parent, UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + h / 2 + 27), Vector2.new(math.floor(w * 0.82), 40), o.price.kind, o.price.text, o.price.onClick)
	end
	return holder
end

return ShopArt
