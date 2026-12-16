--!strict
-- Widgets: small builders shared by the HUD, shop, bag and settings.
-- ASCENSION UI SANDBOX. No images: every icon is drawn from frames, so nothing
-- needs uploading. Swap in real art later by replacing the icon functions only.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))

local C = Theme.colour
local W = {}

-- Comfort settings the whole UI reads. Settings.luau writes them.
W.prefs = {
	buttonSize = "M",
	leftHanded = false,
	flashing = "On", -- On | Reduced | Off
	vfx = "High", -- High | Low
	reducedMotion = false, -- our own toggle, OR'd with Roblox's setting
}

function W.reducedMotion(): boolean
	return W.prefs.reducedMotion or GuiService.ReducedMotionEnabled
end

-- Background transparency that respects Roblox's "prefer opaque" setting.
function W.alpha(t: number): number
	return t * GuiService.PreferredTransparency
end

function W.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function W.corner(r: number?): UICorner
	return W.new("UICorner", { CornerRadius = UDim.new(0, r or Theme.size.corner) })
end

function W.round(): UICorner
	return W.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function W.stroke(colour: Color3?, thickness: number?, transparency: number?): UIStroke
	return W.new("UIStroke", {
		Color = colour or C.line,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function W.pad(px: number): UIPadding
	local u = UDim.new(0, px)
	return W.new("UIPadding", { PaddingLeft = u, PaddingRight = u, PaddingTop = u, PaddingBottom = u })
end

function W.frame(props: { [string]: any }, children: { Instance }?): Frame
	local p = table.clone(props)
	p.BorderSizePixel = 0
	if p.BackgroundColor3 == nil then
		p.BackgroundColor3 = C.ink
	end
	return W.new("Frame", p, children)
end

function W.text(props: { [string]: any }): TextLabel
	local p = table.clone(props)
	p.BackgroundTransparency = 1
	p.Font = p.Font or Theme.font.bold
	p.TextColor3 = p.TextColor3 or C.sand
	p.TextSize = p.TextSize or 14
	p.TextXAlignment = p.TextXAlignment or Enum.TextXAlignment.Left
	return W.new("TextLabel", p)
end

-- A tappable button with a press squash (skipped under Reduce Motion).
function W.button(props: { [string]: any }, onActivate: (() -> ())?): TextButton
	local p = table.clone(props)
	p.AutoButtonColor = false
	p.BorderSizePixel = 0
	p.Font = p.Font or Theme.font.bold
	p.TextColor3 = p.TextColor3 or C.sand
	p.TextSize = p.TextSize or 14
	p.BackgroundColor3 = p.BackgroundColor3 or C.night
	local b = W.new("TextButton", p) :: TextButton
	local scale = W.new("UIScale", { Parent = b })
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not W.reducedMotion() then
				scale.Scale = 0.94
			end
		end
	end)
	b.InputEnded:Connect(function()
		scale.Scale = 1
	end)
	if onActivate then
		b.Activated:Connect(function()
			onActivate()
		end)
	end
	return b
end

export type Bar = { frame: Frame, fill: Frame, set: (number) -> (), colour: (Color3) -> () }

function W.bar(parent: Instance, size: UDim2, pos: UDim2, colour: Color3, back: Color3?): Bar
	local frame = W.frame({ Parent = parent, Size = size, Position = pos, BackgroundColor3 = back or C.ink, BackgroundTransparency = W.alpha(0.15) }, { W.corner(3) })
	local fill = W.frame({ Parent = frame, Size = UDim2.fromScale(1, 1), BackgroundColor3 = colour }, { W.corner(3) })
	return {
		frame = frame,
		fill = fill,
		set = function(k: number)
			fill.Size = UDim2.fromScale(math.clamp(k, 0, 1), 1)
			fill.Visible = k > 0.001
		end,
		colour = function(c: Color3)
			fill.BackgroundColor3 = c
		end,
	}
end

-- Role crest: the role's SHAPE in its colour, so roles read without colour.
-- Warrior crescent, Mage ring, Shield hexagon, Healer petals.
function W.roleCrest(parent: Instance, role: string, size: number, pos: UDim2?): Frame
	local r = Theme.roles[role] or Theme.roles.Warrior
	local col = r.colour
	local holder = W.frame({ Parent = parent, Size = UDim2.fromOffset(size, size), Position = pos or UDim2.new(), BackgroundColor3 = C.ink, BackgroundTransparency = W.alpha(0.1), Name = "Crest" }, { W.round(), W.stroke(col, math.max(1, size / 24)) })
	local inner = size * 0.56
	local centre = UDim2.fromScale(0.5, 0.5)
	local anchor = Vector2.new(0.5, 0.5)
	if r.shape == "crescent" then
		W.frame({ Parent = holder, Size = UDim2.fromOffset(inner, inner), Position = centre, AnchorPoint = anchor, BackgroundColor3 = col }, { W.round() })
		W.frame({ Parent = holder, Size = UDim2.fromOffset(inner * 0.82, inner * 0.82), Position = UDim2.new(0.5, inner * 0.24, 0.5, -inner * 0.12), AnchorPoint = anchor, BackgroundColor3 = C.ink }, { W.round() })
	elseif r.shape == "ring" then
		W.frame({ Parent = holder, Size = UDim2.fromOffset(inner, inner), Position = centre, AnchorPoint = anchor, BackgroundTransparency = 1 }, { W.round(), W.stroke(col, math.max(2, size / 14)) })
		W.frame({ Parent = holder, Size = UDim2.fromOffset(inner * 0.3, inner * 0.3), Position = centre, AnchorPoint = anchor, BackgroundColor3 = col }, { W.round() })
	elseif r.shape == "hex" then
		for i = 0, 2 do
			W.frame({ Parent = holder, Size = UDim2.fromOffset(inner * 0.58, inner), Position = centre, AnchorPoint = anchor, Rotation = i * 60, BackgroundColor3 = col })
		end
		W.frame({ Parent = holder, Size = UDim2.fromOffset(inner * 0.3, inner * 0.3), Position = centre, AnchorPoint = anchor, BackgroundColor3 = C.ink, Rotation = 0 }, { W.round() })
	else -- petal
		for i = 0, 1 do
			W.frame({ Parent = holder, Size = UDim2.fromOffset(inner * 0.42, inner), Position = centre, AnchorPoint = anchor, Rotation = 45 + i * 90, BackgroundColor3 = col }, { W.round() })
		end
	end
	return holder
end

-- Ankh currency icon from frames (a loop, a crossbar and a stem).
function W.ankh(parent: Instance, size: number, pos: UDim2?, colour: Color3?): Frame
	local col = colour or C.gold
	local f = W.frame({ Parent = parent, Size = UDim2.fromOffset(size * 0.62, size), Position = pos or UDim2.new(), BackgroundTransparency = 1, Name = "Ankh" })
	W.frame({ Parent = f, Size = UDim2.new(0.62, 0, 0.42, 0), Position = UDim2.fromScale(0.5, 0), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1 }, { W.round(), W.stroke(col, math.max(1.5, size / 9)) })
	W.frame({ Parent = f, Size = UDim2.new(1, 0, 0, math.max(2, size / 8)), Position = UDim2.fromScale(0.5, 0.48), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = col })
	W.frame({ Parent = f, Size = UDim2.new(0, math.max(2, size / 7), 0.55, 0), Position = UDim2.fromScale(0.5, 1), AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = col })
	return f
end

-- Four-pointed star: the sparkle in the shop art.
function W.star4(parent: Instance, size: number, pos: UDim2?, colour: Color3?): Frame
	local col = colour or C.white
	local f = W.frame({ Parent = parent, Size = UDim2.fromOffset(size, size), Position = pos or UDim2.new(), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Name = "Star" })
	for i = 0, 1 do
		local bar = W.frame({ Parent = f, Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = i * 90, BackgroundColor3 = col }, { W.round() })
		W.new("UIGradient", { Parent = bar, Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0.9) }) })
	end
	return f
end

-- Ascension Mark: the earned currency, a gold coin with a four-pointed star.
function W.mark(parent: Instance, size: number, pos: UDim2?, colour: Color3?): Frame
	local col = colour or C.gold
	local coin = W.frame({ Parent = parent, Size = UDim2.fromOffset(size, size), Position = pos or UDim2.new(), BackgroundColor3 = col, Name = "Mark" }, { W.round(), W.stroke(Color3.fromHex("8A5A12"), math.max(1, size / 12)) })
	local s = W.star4(coin, size * 0.78, UDim2.fromScale(0.5, 0.5), Color3.fromHex("FFF4D6"))
	s.AnchorPoint = Vector2.new(0.5, 0.5)
	return coin
end

-- Small shard icon (a diamond) and key icon.
function W.shard(parent: Instance, size: number, pos: UDim2?): Frame
	return W.frame({ Parent = parent, Size = UDim2.fromOffset(size * 0.7, size * 0.7), Position = pos or UDim2.new(), Rotation = 45, BackgroundColor3 = Color3.fromHex("8FD8FF") }, { W.corner(2) })
end

function W.key(parent: Instance, size: number, pos: UDim2?): Frame
	local col = C.gold
	local f = W.frame({ Parent = parent, Size = UDim2.fromOffset(size, size), Position = pos or UDim2.new(), BackgroundTransparency = 1, Name = "Key" })
	W.frame({ Parent = f, Size = UDim2.fromOffset(size * 0.45, size * 0.45), Position = UDim2.fromScale(0, 0.5), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1 }, { W.round(), W.stroke(col, math.max(1.5, size / 9)) })
	W.frame({ Parent = f, Size = UDim2.new(0.58, 0, 0, math.max(2, size / 8)), Position = UDim2.fromScale(0.42, 0.5), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = col })
	W.frame({ Parent = f, Size = UDim2.new(0, math.max(2, size / 8), 0.25, 0), Position = UDim2.fromScale(0.86, 0.5), BackgroundColor3 = col })
	return f
end

-- Gear silhouette per kit, tinted by rarity. Stand-in until real thumbnails exist.
function W.kitIcon(parent: Instance, kit: string, size: number, colour: Color3, pos: UDim2?): Frame
	local f = W.frame({ Parent = parent, Size = UDim2.fromOffset(size, size), Position = pos or UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Name = "KitIcon" })
	local function bar(w: number, h: number, x: number, y: number, rot: number?, round: boolean?)
		W.frame({ Parent = f, Size = UDim2.fromScale(w, h), Position = UDim2.fromScale(x, y), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = rot or 0, BackgroundColor3 = colour }, { if round then W.round() else W.corner(2) })
	end
	if kit == "sword" then
		bar(0.12, 0.62, 0.5, 0.38, 0)
		bar(0.46, 0.08, 0.5, 0.7, 0)
		bar(0.08, 0.2, 0.5, 0.84, 0)
		f.Rotation = 35
	elseif kit == "shield" then
		W.frame({ Parent = f, Size = UDim2.fromScale(0.7, 0.82), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = colour }, { W.corner(math.floor(size * 0.22)) })
		W.frame({ Parent = f, Size = UDim2.fromScale(0.24, 0.24), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.ink }, { W.round() })
	elseif kit == "mage_staff" or kit == "healer_staff" then
		bar(0.08, 0.78, 0.5, 0.58, 0)
		if kit == "mage_staff" then
			W.frame({ Parent = f, Size = UDim2.fromScale(0.34, 0.34), Position = UDim2.fromScale(0.5, 0.2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1 }, { W.round(), W.stroke(colour, math.max(2, size / 14)) })
		else
			bar(0.16, 0.3, 0.4, 0.2, -35, true)
			bar(0.16, 0.3, 0.6, 0.2, 35, true)
		end
		f.Rotation = 20
	else -- armour
		bar(0.52, 0.5, 0.5, 0.58, 0)
		bar(0.3, 0.16, 0.26, 0.34, -20, true)
		bar(0.3, 0.16, 0.74, 0.34, 20, true)
		W.frame({ Parent = f, Size = UDim2.fromScale(0.2, 0.12), Position = UDim2.fromScale(0.5, 0.36), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.ink }, { W.round() })
	end
	return f
end

-- Tween that becomes a snap under Reduce Motion.
function W.tween(inst: Instance, seconds: number, goal: { [string]: any })
	if W.reducedMotion() then
		for k, v in goal do
			(inst :: any)[k] = v
		end
		return
	end
	TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), goal):Play()
end

-- Format 2400 as "2,400".
function W.num(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

return W
