--!strict
-- Hud: the in-run combat HUD and the hub bar, mobile first.
-- ASCENSION UI SANDBOX.
--
-- Layout (design pixels on a 900 x 420 landscape phone, scaled by UIScale,
-- inside the device safe area):
--
--   [crest] Warrior Lv14  S A R          FLOOR 10 · CURSE 0                 [☥ 2,400] [⚙]
--   [=====HP=====] 182/240             SOBEK, THE TIDE-JAW   ◆◆◇
--   [ult ▮▮▮▯]                         [================ boss HP ================]
--   crew: Nefer ====                   [=== stagger ===]
--         Bjorn ====                        ⚠ TAIL SWEEP  (closing timer bar)
--         Kaito DOWN 4
--                                                                   (lock)
--                                                                  Ult  Dodge
--   (Roblox thumbstick, untouched)                          Jump  Skill  ATTACK
--
-- Rules: nothing on the HUD moves the camera; red only appears for the boss;
-- every state has text or shape as well as colour; Reduce Motion stops pulses.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local C = Theme.colour
local player = Players.LocalPlayer

export type Api = {
	send: (action: string, arg: any?) -> (),
	openShop: (tab: string?) -> (),
	openSettings: () -> (),
	earn: (what: string) -> (),
	toast: (text: string) -> (),
}

local Hud = {}

local GOD_LETTER = { sobek = "S", anubis = "A", ra = "R" }
local TIER_COLOUR = {
	bronze = Color3.fromHex("C8875A"),
	gold = Color3.fromHex("FFC83D"),
	divine = Color3.fromHex("FFFFFF"),
}
local HEAVY_AFTER = 0.45 -- hold Attack this long for a heavy

local function now(): number
	return workspace:GetServerTimeNow()
end

function Hud.new(gui: ScreenGui, api: Api)
	local self = {}
	local S = Theme.size

	local field = W.frame({ Parent = gui, Name = "Hud", BackgroundTransparency = 1, Size = UDim2.fromOffset(900, 420) })
	local uiScale = W.new("UIScale", { Parent = field })

	------------------------------------------------------------------ player card
	local card = W.frame({ Parent = field, Name = "PlayerCard", Position = UDim2.fromOffset(S.edge, S.edge), Size = UDim2.fromOffset(250, 78), BackgroundTransparency = W.alpha(0.35) }, { W.corner(12) })
	local crestHolder = W.frame({ Parent = card, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1 })
	local crestRole = ""
	local roleText = W.text({ Parent = card, Position = UDim2.fromOffset(68, 6), Size = UDim2.fromOffset(120, 18), TextSize = 14, Font = Theme.font.black })
	local auraRow = W.frame({ Parent = card, Position = UDim2.fromOffset(186, 7), Size = UDim2.fromOffset(58, 16), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = auraRow, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 3) })
	local hp = W.bar(card, UDim2.fromOffset(174, 14), UDim2.fromOffset(68, 28), Theme.roles.Warrior.colour)
	local hpText = W.text({ Parent = hp.frame, Size = UDim2.fromScale(1, 1), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.4, ZIndex = 3 })
	-- Ultimate charge in 4 segments, so "almost ready" reads at a glance.
	local ultSegs = {}
	for i = 1, 4 do
		ultSegs[i] = W.bar(card, UDim2.fromOffset(41, 6), UDim2.fromOffset(68 + (i - 1) * 44.3, 48), C.gold)
	end
	local levelText = W.text({ Parent = card, Position = UDim2.fromOffset(68, 57), Size = UDim2.fromOffset(176, 14), TextSize = 11, TextColor3 = C.mute, Font = Theme.font.body })

	------------------------------------------------------------------ crew list
	local crewList = W.frame({ Parent = field, Name = "Crew", Position = UDim2.fromOffset(S.edge, S.edge + 86), Size = UDim2.fromOffset(190, 96), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = crewList, Padding = UDim.new(0, 4) })
	local crewRows: { [Instance]: any } = {}

	local function crewRow(cfg: Instance)
		local row = W.frame({ Parent = crewList, Size = UDim2.fromOffset(190, 26), BackgroundTransparency = W.alpha(0.45) }, { W.corner(8) })
		local role = cfg:GetAttribute("Role") :: string
		W.roleCrest(row, role, 20, UDim2.fromOffset(3, 3))
		local name = W.text({ Parent = row, Position = UDim2.fromOffset(28, 1), Size = UDim2.fromOffset(150, 13), TextSize = 11, Text = cfg:GetAttribute("DisplayName") :: string })
		local bar = W.bar(row, UDim2.fromOffset(154, 6), UDim2.fromOffset(28, 16), Theme.roles[role].colour)
		local down = W.text({ Parent = row, Position = UDim2.fromOffset(28, 12), Size = UDim2.fromOffset(154, 12), TextSize = 10, TextColor3 = C.sand, Font = Theme.font.black, Visible = false })
		crewRows[cfg] = { row = row, name = name, bar = bar, down = down, role = role }
	end

	------------------------------------------------------------------ boss bar
	local bossFrame = W.frame({ Parent = field, Name = "Boss", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, S.edge - 4), Size = UDim2.fromOffset(340, 70), BackgroundTransparency = 1 })
	local floorText = W.text({ Parent = bossFrame, Size = UDim2.new(1, 0, 0, 12), TextSize = 10, TextColor3 = C.mute, TextXAlignment = Enum.TextXAlignment.Center, Font = Theme.font.bold })
	local bossName = W.text({ Parent = bossFrame, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, -70, 0, 22), TextScaled = true, TextSize = 19, Font = Theme.font.title, TextStrokeTransparency = 0.5 })
	local phaseRow = W.frame({ Parent = bossFrame, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 16), Size = UDim2.fromOffset(80, 14), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = phaseRow, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 4) })
	local phasePips = {}
	for i = 1, 3 do
		phasePips[i] = W.frame({ Parent = phaseRow, Size = UDim2.fromOffset(10, 10), Rotation = 45, BackgroundColor3 = C.boss, LayoutOrder = i }, { W.stroke(C.white, 1, 0.3) })
	end
	local bossHp = W.bar(bossFrame, UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 37), C.boss)
	local stagger = W.bar(bossFrame, UDim2.new(1, 0, 0, 5), UDim2.fromOffset(0, 52), C.stagger)
	local staggerTag = W.text({ Parent = bossFrame, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 12), TextSize = 10, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Center, Font = Theme.font.black })

	-- Telegraph cue: the 4th, optional channel from the vault's readability rules.
	-- Text plus a bar that closes as the hit lands, so it reads with sound off.
	local cue = W.frame({ Parent = field, Name = "Telegraph", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, S.edge + 78), Size = UDim2.fromOffset(200, 30), BackgroundColor3 = C.ink, BackgroundTransparency = W.alpha(0.2), Visible = false }, { W.corner(8), W.stroke(C.boss, 2) })
	local cueText = W.text({ Parent = cue, Size = UDim2.new(1, 0, 0, 22), TextSize = 14, Font = Theme.font.black, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.white })
	local cueBar = W.frame({ Parent = cue, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 23), Size = UDim2.new(1, -16, 0, 3), BackgroundColor3 = C.boss })

	------------------------------------------------------------------ top right
	local topRight = W.frame({ Parent = field, Name = "TopRight", AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(200, 40), BackgroundTransparency = 1 })
	local wallet = W.frame({ Parent = topRight, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -48, 0, 0), Size = UDim2.fromOffset(112, 36), BackgroundTransparency = W.alpha(0.3) }, { W.corner(18), W.stroke(C.goldDeep, 1) })
	W.ankh(wallet, 22, UDim2.fromOffset(12, 7))
	local ankhText = W.text({ Parent = wallet, Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -40, 1, 0), TextSize = 15, Font = Theme.font.black, TextColor3 = C.gold })
	W.button({ Parent = topRight, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(40, 36), Text = "⚙", TextSize = 20, BackgroundTransparency = W.alpha(0.3), BackgroundColor3 = C.ink }, function()
		api.openSettings()
	end).Name = "Settings"

	------------------------------------------------------------------ action cluster
	local cluster = W.frame({ Parent = field, Name = "Actions", AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(280, 260), BackgroundTransparency = 1 })
	local clusterScale = W.new("UIScale", { Parent = cluster })
	local attackC = Vector2.new(280 - S.attack / 2, 260 - S.attack / 2) -- attack centre inside the cluster
	local touch = UserInputService.TouchEnabled

	type Action = { button: CanvasGroup, fill: Frame, name: TextLabel, timer: TextLabel, stroke: UIStroke }
	local actions: { [string]: Action } = {}

	local function actionButton(key: string, label: string, hint: string, size: number, offset: Vector2, colour: Color3): Action
		local centre = attackC + offset
		local holder = W.frame({ Parent = cluster, Name = key, Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(centre.X, centre.Y), BackgroundTransparency = 1 })
		local group = W.new("CanvasGroup", { Parent = holder, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.night, BackgroundTransparency = W.alpha(0.2), BorderSizePixel = 0 }, { W.round() }) :: CanvasGroup
		-- Cooldown/charge fill rises from the bottom. CanvasGroup clips it to the circle.
		local fill = W.frame({ Parent = group, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = colour, BackgroundTransparency = 0.55 })
		local stroke = W.stroke(colour, 2.5)
		stroke.Parent = holder
		W.round().Parent = holder
		local name = W.text({ Parent = holder, Size = UDim2.fromScale(1, 1), Text = label, TextSize = if size > 80 then 15 elseif size < 50 then 9 else 11, Font = Theme.font.black, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 3 })
		local timer = W.text({ Parent = holder, Size = UDim2.fromScale(1, 1), Text = "", TextSize = 22, Font = Theme.font.black, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 4 })
		if not touch and hint ~= "" then
			W.text({ Parent = holder, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(30, 12), Text = hint, TextSize = 10, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
		end
		local a = { button = group, fill = fill, name = name, timer = timer, stroke = stroke }
		actions[key] = a
		-- One transparent hit target on top, larger than the art (fat-finger margin).
		local hit = W.new("TextButton", { Parent = holder, Name = "Hit", Text = "", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 10, 1, 10), ZIndex = 5 })
		;(a :: any).hit = hit
		return a
	end

	local roleColour = Theme.roles.Warrior.colour
	actionButton("attack", "ATTACK", "F", S.attack, Vector2.zero, roleColour)
	actionButton("skill", "SKILL", "E", S.action, Vector2.new(-90, 6), C.white)
	actionButton("ult", "ULT", "R", S.action, Vector2.new(-66, -64), C.gold)
	actionButton("dodge", "DODGE", "Q", S.action, Vector2.new(4, -92), C.white)
	actionButton("jump", "JUMP", "␣", S.small, Vector2.new(-168, 20), C.mute)
	actionButton("lock", "LOCK", "Tab", S.small, Vector2.new(-46, -150), C.white)

	------------------------------------------------------------------ hub bar
	local hub = W.frame({ Parent = field, Name = "HubBar", AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(300, 120), BackgroundTransparency = 1, Visible = false })
	W.button({ Parent = hub, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(150, 58), Text = "SHOP", TextSize = 20, Font = Theme.font.black, BackgroundColor3 = C.gold, TextColor3 = C.ink }, function()
		api.openShop("chests")
	end).Name = "Shop"
	W.button({ Parent = hub, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -160, 1, 0), Size = UDim2.fromOffset(110, 58), Text = "BAG", TextSize = 18, Font = Theme.font.black, BackgroundColor3 = C.night }, function()
		api.openShop("bag")
	end).Name = "Bag"
	-- Role picker: hub only, under the player card.
	local rolePicker = W.frame({ Parent = field, Name = "RolePicker", Position = UDim2.fromOffset(S.edge, S.edge + 86), Size = UDim2.fromOffset(250, 56), BackgroundTransparency = W.alpha(0.35), Visible = false }, { W.corner(12) })
	W.new("UIListLayout", { Parent = rolePicker, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center })
	for i, role in Theme.roleOrder do
		local b = W.button({ Parent = rolePicker, Size = UDim2.fromOffset(50, 46), Text = "", BackgroundTransparency = 1, LayoutOrder = i }, function()
			api.send("role", role)
		end)
		W.roleCrest(b, role, 30, UDim2.fromOffset(10, 0))
		W.text({ Parent = b, Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(50, 12), Text = Theme.roles[role].short, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.mute })
	end

	------------------------------------------------------------------ sandbox strip
	local sandbox = W.frame({ Parent = field, Name = "SandboxStrip", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(330, 26), BackgroundTransparency = 1 })
	W.new("UIListLayout", { Parent = sandbox, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center })
	local modeButton = W.button({ Parent = sandbox, Size = UDim2.fromOffset(120, 24), Text = "SANDBOX: to Hub", TextSize = 10, BackgroundColor3 = C.lapis }, function()
		api.send("mode", if player:GetAttribute("Mode") == "Hub" then "Combat" else "Hub")
	end)
	local earnButtons = {}
	for _, row in { { "floor", "+Floor" }, { "god", "+God" }, { "cursed", "+Divine" } } do
		local b = W.button({ Parent = sandbox, Size = UDim2.fromOffset(60, 24), Text = row[2], TextSize = 10, BackgroundColor3 = C.night }, function()
			api.earn(row[1])
		end)
		table.insert(earnButtons, b)
	end

	------------------------------------------------------------------ downed overlay
	local downed = W.frame({ Parent = field, Name = "Downed", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.ink, BackgroundTransparency = 0.55, Visible = false, ZIndex = 20 })
	local downedText = W.text({ Parent = downed, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(400, 60), TextSize = 30, Font = Theme.font.title, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
	W.text({ Parent = downed, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(400, 20), TextSize = 13, TextColor3 = C.mute, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21, Text = "A crewmate can revive you. Hold on." })

	------------------------------------------------------------------ lock-on
	local lockTarget: Model? = nil
	local reticle = W.new("BillboardGui", { Name = "LockReticle", AlwaysOnTop = true, Size = UDim2.fromOffset(84, 84), LightInfluence = 0, Enabled = false, Parent = player:WaitForChild("PlayerGui") }) :: BillboardGui
	local corners = {}
	for i = 0, 3 do
		local a = math.rad(i * 90 + 45)
		local c = W.frame({ Parent = reticle, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.cos(a) * 30, 0.5, math.sin(a) * 30), Size = UDim2.fromOffset(16, 16), Rotation = (i * 90 + 180) % 360, BackgroundTransparency = 1 })
		W.frame({ Parent = c, Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = C.white })
		W.frame({ Parent = c, Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = C.white })
		corners[i + 1] = c
	end
	local reticleName = W.text({ Parent = reticle, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2), Size = UDim2.fromOffset(160, 14), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3 })
	reticle.ClipsDescendants = false

	local function alive(m: Model?): boolean
		return m ~= nil and m.Parent ~= nil and ((m:GetAttribute("HP") :: number?) or 0) > 0
	end

	local function targets(): { Model }
		local folder = workspace:FindFirstChild("Targets")
		local out = {}
		if folder then
			for _, m in folder:GetChildren() do
				if m:IsA("Model") and alive(m) then
					table.insert(out, m)
				end
			end
		end
		return out
	end

	local function myPos(): Vector3?
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		return root and root.Position
	end

	local function nearest(): Model?
		local pos = myPos()
		if not pos then
			return nil
		end
		local best, bestD = nil, math.huge
		for _, m in targets() do
			local d = (m:GetPivot().Position - pos).Magnitude
			if d < bestD then
				best, bestD = m, d
			end
		end
		return best
	end

	local function setLock(m: Model?)
		lockTarget = m
		reticle.Adornee = if m then m.PrimaryPart else nil
		reticle.Enabled = m ~= nil
		if m then
			reticleName.Text = m:GetAttribute("IsBoss") and "" or (m:GetAttribute("Title") :: string)
			-- Brackets hug the target: BillboardGui scale units are studs.
			local size = m:GetExtentsSize()
			local studs = math.max(size.X, size.Y) * 0.9
			reticle.Size = UDim2.new(studs, 0, studs, 0)
			for i, c in corners do
				local a = math.rad((i - 1) * 90 + 45)
				c.Position = UDim2.new(0.5 + math.cos(a) * 0.42, 0, 0.5 + math.sin(a) * 0.42, 0)
			end
		end
	end

	-- Lock button cycles to the next target by distance.
	local function cycleLock()
		local list = targets()
		local pos = myPos()
		if #list == 0 or not pos then
			setLock(nil)
			return
		end
		table.sort(list, function(a, b)
			return (a:GetPivot().Position - pos).Magnitude < (b:GetPivot().Position - pos).Magnitude
		end)
		local idx = table.find(list, lockTarget :: any) or 0
		setLock(list[idx % #list + 1])
	end

	-- Tap an enemy to lock it (GDD: "tap another enemy to switch").
	UserInputService.TouchTap:Connect(function(positions, processed)
		if processed or #positions == 0 then
			return
		end
		local cam = workspace.CurrentCamera
		local ray = cam:ViewportPointToRay(positions[1].X, positions[1].Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace:FindFirstChild("Targets") :: Instance }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if hit then
			local m = hit.Instance:FindFirstAncestorOfClass("Model")
			if m and alive(m) then
				setLock(m)
			end
		end
	end)

	------------------------------------------------------------------ input
	local attackDownAt: number? = nil

	local function fire(action: string)
		if player:GetAttribute("Mode") ~= "Combat" then
			return
		end
		if not alive(lockTarget) then
			setLock(nearest())
		end
		if action == "jump" then
			local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if h then
				h.Jump = true
			end
			return
		elseif action == "lock" then
			cycleLock()
			return
		end
		api.send(action, lockTarget)
	end

	local function attackBegin()
		attackDownAt = os.clock()
	end
	local function attackEnd()
		if attackDownAt then
			local held = os.clock() - attackDownAt
			attackDownAt = nil
			fire(if held >= HEAVY_AFTER then "heavy" else "attack")
		end
	end

	for key, a in actions do
		local hit = (a :: any).hit :: TextButton
		if key == "attack" then
			hit.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					attackBegin()
				end
			end)
			hit.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					attackEnd()
				end
			end)
		else
			hit.Activated:Connect(function()
				fire(key)
			end)
		end
	end

	local KEYS: { [Enum.KeyCode]: string } = {
		[Enum.KeyCode.E] = "skill",
		[Enum.KeyCode.R] = "ult",
		[Enum.KeyCode.Q] = "dodge",
		[Enum.KeyCode.Tab] = "lock",
		[Enum.KeyCode.ButtonX] = "skill",
		[Enum.KeyCode.ButtonY] = "ult",
		[Enum.KeyCode.ButtonB] = "dodge",
		[Enum.KeyCode.ButtonR3] = "lock",
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 then
			attackBegin()
		elseif KEYS[input.KeyCode] then
			fire(KEYS[input.KeyCode])
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 then
			attackEnd()
		end
	end)

	------------------------------------------------------------------ layout
	function self.fit()
		local size = gui.AbsoluteSize
		if size.X < 10 or size.Y < 10 then
			return
		end
		local s = math.clamp(size.Y / S.designHeight, 0.7, 2.4)
		if not touch then
			s = math.clamp(size.Y / 560, 0.7, 2) -- PC: smaller HUD, more screen for the fight
		end
		uiScale.Scale = s
		local w, h = size.X / s, size.Y / s
		field.Size = UDim2.fromOffset(w, h)
		topRight.Position = UDim2.fromOffset(w - S.edge, S.edge)
		-- Boss bar stays centred between the player card (ends at x 266) and the
		-- wallet (starts 216 from the right), so it never overlaps either.
		bossFrame.Size = UDim2.fromOffset(math.clamp(w - 2 * 280, 200, 380), 70)
		local left = W.prefs.leftHanded
		cluster.AnchorPoint = if left then Vector2.new(0, 1) else Vector2.new(1, 1)
		cluster.Position = if left then UDim2.fromOffset(S.edge, h - S.edge) else UDim2.fromOffset(w - S.edge, h - S.edge)
		-- Left-handed mirrors the cluster: flip every button's X inside it.
		for _, child in cluster:GetChildren() do
			if child:IsA("Frame") then
				local base = child:GetAttribute("BaseX") :: number?
				if not base then
					base = child.Position.X.Offset
					child:SetAttribute("BaseX", base)
				end
				child.Position = UDim2.fromOffset(if left then 280 - base else base, child.Position.Y.Offset)
			end
		end
		clusterScale.Scale = Theme.buttonScale[W.prefs.buttonSize] or 1
		hub.Position = UDim2.fromOffset(w - S.edge, h - S.edge)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(self.fit)
	self.fit()

	------------------------------------------------------------------ per-frame update
	local function setAction(key: string, ready: boolean, fillK: number, timerText: string?)
		local a = actions[key]
		a.fill.Size = UDim2.fromScale(1, math.clamp(fillK, 0, 1))
		a.timer.Visible = timerText ~= nil
		a.timer.Text = timerText or ""
		a.name.Visible = timerText == nil
		a.button.GroupTransparency = if ready then 0 else 0.35
	end

	local pulse = 0
	RunService.RenderStepped:Connect(function(dt)
		local t = now()
		local mode = player:GetAttribute("Mode") or "Combat"
		local inCombat = mode == "Combat"
		local role = (player:GetAttribute("Role") :: string?) or "Warrior"
		local rc = Theme.roles[role].colour

		-- Player card
		if crestRole ~= role then
			crestRole = role
			crestHolder:ClearAllChildren()
			W.roleCrest(crestHolder, role, 52)
			actions.attack.stroke.Color = rc
			actions.attack.fill.BackgroundColor3 = rc
		end
		roleText.Text = string.upper(role)
		levelText.Text = `Lv {player:GetAttribute("Level") or 1}  ·  Floor {player:GetAttribute("Floor") or 1}`
		local maxHp = (player:GetAttribute("MaxHP") :: number?) or 100
		local cur = (player:GetAttribute("HP") :: number?) or maxHp
		hp.set(cur / maxHp)
		hp.colour(if cur / maxHp < 0.3 then C.low else rc) -- low health goes bright, never red
		hpText.Text = `{math.ceil(cur)} / {maxHp}`
		local ult = (player:GetAttribute("Ult") :: number?) or 0
		for i, seg in ultSegs do
			seg.set(math.clamp((ult - (i - 1) * 25) / 25, 0, 1))
		end

		-- Aura pips: one letter per god beaten, coloured by Curse tier, with the tier initial.
		local auras = (player:GetAttribute("Auras") :: string?) or ""
		if auraRow:GetAttribute("Built") ~= auras then
			auraRow:SetAttribute("Built", auras)
			for _, c in auraRow:GetChildren() do
				if c:IsA("TextLabel") then
					c:Destroy()
				end
			end
			for god, tier in string.gmatch(auras, "(%a+):(%a+)") do
				W.text({ Parent = auraRow, Size = UDim2.fromOffset(16, 16), Text = GOD_LETTER[god] or "?", TextSize = 12, Font = Theme.font.title, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = TIER_COLOUR[tier] or C.sand })
			end
		end

		-- Wallet
		ankhText.Text = W.num((player:GetAttribute("Ankhs") :: number?) or 0)

		-- Mode switches
		crewList.Visible = inCombat
		bossFrame.Visible = inCombat
		cluster.Visible = inCombat
		hub.Visible = not inCombat
		rolePicker.Visible = not inCombat
		hp.frame.Visible = true
		modeButton.Text = if inCombat then "SANDBOX: to Hub" else "SANDBOX: to Combat"
		for _, b in earnButtons do
			b.Visible = not inCombat and RunService:IsStudio()
		end
		reticle.Enabled = inCombat and lockTarget ~= nil and alive(lockTarget)

		-- Crew
		local folder = game:GetService("ReplicatedStorage"):FindFirstChild("AscensionUIState")
		local crewFolder = folder and folder:FindFirstChild("Crew")
		if crewFolder then
			for _, cfg in crewFolder:GetChildren() do
				if not crewRows[cfg] then
					crewRow(cfg)
				end
				local r = crewRows[cfg]
				local downUntil = (cfg:GetAttribute("DownUntil") :: number?) or 0
				local isDown = downUntil > t
				local m = (cfg:GetAttribute("MaxHP") :: number?) or 1
				local k = ((cfg:GetAttribute("HP") :: number?) or 0) / m
				r.bar.frame.Visible = not isDown
				r.bar.set(k)
				r.bar.colour(if k < 0.3 then C.low else Theme.roles[r.role].colour)
				r.down.Visible = isDown
				r.down.Text = `DOWN · REVIVE {string.format("%.0f", downUntil - t)}s`
				r.row.BackgroundColor3 = if isDown then C.down else C.ink
			end
		end

		if not inCombat then
			downed.Visible = false
			cue.Visible = false
			return
		end

		-- Keep a lock while anything is alive.
		if not alive(lockTarget) then
			setLock(nearest())
		end

		-- Boss bar: the boss if there is one, else the locked target.
		local bossModel: Model? = nil
		for _, m in targets() do
			if m:GetAttribute("IsBoss") then
				bossModel = m
			end
		end
		local shown = bossModel or lockTarget
		bossFrame.Visible = shown ~= nil
		if shown then
			local m = shown :: Model
			local floor = player:GetAttribute("Floor") or 1
			local curse = player:GetAttribute("Curse") or 0
			floorText.Text = `FLOOR {floor}  ·  CURSE {curse}`
			bossName.Text = m:GetAttribute("Title") :: string
			local phases = (m:GetAttribute("Phases") :: number?) or 1
			local phase = (m:GetAttribute("Phase") :: number?) or 1
			for i, pip in phasePips do
				pip.Visible = phases > 1 and i <= phases
				-- Filled diamond = phase still to come; hollow = phase done. Shape, not just colour.
				pip.BackgroundTransparency = if i >= phase then 0 else 1
			end
			bossHp.set((m:GetAttribute("HP") :: number) / (m:GetAttribute("MaxHP") :: number))
			local staggeredUntil = (m:GetAttribute("StaggeredUntil") :: number?) or 0
			if staggeredUntil > t then
				stagger.set((staggeredUntil - t) / 4)
				staggerTag.Text = "STAGGERED  ·  FREE DAMAGE"
			else
				stagger.set(((m:GetAttribute("Stagger") :: number?) or 0) / 100)
				staggerTag.Text = ""
			end
			-- Telegraph cue
			local tele = (m:GetAttribute("Telegraph") :: string?) or ""
			local at = (m:GetAttribute("TelegraphAt") :: number?) or 0
			cue.Visible = tele ~= "" and at > t
			if cue.Visible then
				cueText.Text = "⚠ " .. tele
				cueBar.Size = UDim2.new(math.clamp((at - t) / 0.8, 0, 1), -16, 0, 3)
			end
		end

		-- Downed
		local downUntil = (player:GetAttribute("DownUntil") :: number?) or 0
		downed.Visible = downUntil > t
		if downed.Visible then
			downedText.Text = `DOWN  ·  {string.format("%.1f", downUntil - t)}`
		end

		-- Actions
		local skillLeft = ((player:GetAttribute("SkillReadyAt") :: number?) or 0) - t
		local dodgeLeft = ((player:GetAttribute("DodgeReadyAt") :: number?) or 0) - t
		setAction("skill", skillLeft <= 0, math.max(0, skillLeft) / 6, if skillLeft > 0 then string.format("%.0f", math.ceil(skillLeft)) else nil)
		setAction("dodge", dodgeLeft <= 0, math.max(0, dodgeLeft) / 1.2, if dodgeLeft > 0 then string.format("%.1f", dodgeLeft) else nil)
		-- Ult fills UP as it charges (opposite of cooldowns), with the % while charging.
		local ultReady = ult >= 100
		setAction("ult", ultReady, ult / 100, if ultReady then nil else `{math.floor(ult)}%`)
		actions.ult.timer.TextSize = 14
		pulse += dt
		if ultReady and not W.reducedMotion() then
			actions.ult.stroke.Thickness = 2.5 + (math.sin(pulse * 6) + 1) * 1.5
		else
			actions.ult.stroke.Thickness = if ultReady then 4 else 2.5
		end
		-- Attack: hold shows the heavy charge; full ring + HEAVY when it's ready.
		if attackDownAt then
			local k = math.clamp((os.clock() - attackDownAt) / HEAVY_AFTER, 0, 1)
			actions.attack.fill.Size = UDim2.fromScale(1, k)
			actions.attack.name.Text = if k >= 1 then "HEAVY" else "ATTACK"
			actions.attack.stroke.Thickness = 2.5 + k * 3
		else
			actions.attack.fill.Size = UDim2.fromScale(1, 0)
			actions.attack.name.Text = "ATTACK"
			actions.attack.stroke.Thickness = 2.5
		end
		setAction("jump", true, 0, nil)
		setAction("lock", true, 0, nil)
		actions.lock.name.Text = if lockTarget then "SWITCH" else "LOCK"
	end)

	return self
end

return Hud
