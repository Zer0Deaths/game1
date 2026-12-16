--!strict
-- SobekFx: the client side of the Sobek fight. Driven only by server events (boss_* and
-- aura_unlock); it never decides anything about the fight.
--
--   * attack callouts: the move's label ("TAIL SWEEP / jump or dodge") over the red telegraph
--   * phase banners and the Roar
--   * water ripples while he is submerged, and his model hidden (locally) while under
--   * the Death Roll: "TAP ATTACK" for the held player, a shared break bar for the crew
--   * the finisher: "STRIKE" prompt, then the ONE camera takeover in the fight: a short locked
--     slow-motion swing after the killing blow, then the camera goes back exactly where it was
--     (Jason's call: never during the fight, only this ~3 s finale)
--   * aura_unlock: the Tidal Ring at the killer's feet and a banner
--
-- Also draws Anubis's and Ra's relocation markers (boss_vanish / boss_trail / boss_appear).
--
-- Placeholder visuals (Parts + BillboardGuis) so Astra can swap in final VFX without touching rules.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Combat")
local Moves = require(Shared:WaitForChild("Moves")) :: any

local SobekFx = {}

local player = Players.LocalPlayer
local CYAN = Color3.fromRGB(70, 240, 230)
local GOLD = Color3.fromRGB(255, 200, 70)
local WHITE = Color3.fromRGB(255, 250, 235)

local gui: ScreenGui = Instance.new("ScreenGui")
gui.Name = "SobekFx"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Parent = player:WaitForChild("PlayerGui")

local function label(text: string, y: number, size: number, colour: Color3): TextLabel
	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, y)
	t.Size = UDim2.fromScale(0.9, size)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = colour
	t.TextStrokeTransparency = 0.3
	t.Text = text
	t.Parent = gui
	return t
end

local function flashText(text: string, y: number, size: number, colour: Color3, hold: number)
	local t = label(text, y, size, colour)
	task.delay(hold, function()
		TweenService:Create(t, TweenInfo.new(0.35), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.4)
		t:Destroy()
	end)
end

local function ring(pos: Vector3, radius: number, colour: Color3, seconds: number, grow: number?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Transparency = 0.35
	p.Size = Vector3.new(0.15, radius * 2, radius * 2)
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = workspace
	local g = grow or 1.6
	TweenService:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.15, radius * 2 * g, radius * 2 * g),
		Transparency = 1,
	}):Play()
	task.delay(seconds + 0.05, function()
		p:Destroy()
	end)
end

local function setHidden(model: Model?, hidden: boolean)
	if not model then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

---------------------------------------------------------------------------- callouts

-- The server's "move" event for a Sobek row: show its label for the telegraph's length.
function SobekFx.onMove(p: any)
	local def = Moves.byId[p.move]
	if not def or def.boss ~= "Sobek" or not def.label or def.label == "MUD" then
		return
	end
	flashText(def.label, 0.2, 0.06, WHITE, 0.9)
end

---------------------------------------------------------------------------- the Death Roll

local grab: { bar: Frame?, fill: Frame?, prompt: TextLabel?, pulse: RBXScriptConnection? } = {}

local function endGrab()
	if grab.pulse then
		grab.pulse:Disconnect()
	end
	if grab.bar then
		grab.bar:Destroy()
	end
	if grab.prompt then
		grab.prompt:Destroy()
	end
	grab = {}
end

local function startGrab(isMe: boolean)
	endGrab()
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.78)
	bar.Size = UDim2.fromScale(0.42, 0.028)
	bar.BackgroundColor3 = Color3.fromRGB(10, 25, 35)
	bar.BorderSizePixel = 0
	bar.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = CYAN
	fill.BorderSizePixel = 0
	fill.Parent = bar
	grab.bar, grab.fill = bar, fill
	-- the held player mashes; everyone else is told to hit him to free them
	local prompt = label(if isMe then "TAP ATTACK!" else "HIT SOBEK - FREE YOUR ALLY", 0.71, 0.06, GOLD)
	grab.prompt = prompt
	local t0 = os.clock()
	grab.pulse = RunService.RenderStepped:Connect(function()
		local k = 0.5 + 0.5 * math.sin((os.clock() - t0) * 14)
		prompt.TextTransparency = 0.3 * k
	end)
end

---------------------------------------------------------------------------- the finisher

local strike: TextLabel? = nil

-- The ONE camera takeover in the fight. Saves the camera, swings round the killing blow in
-- slow motion for `cinematic` seconds, then puts it back exactly as it was.
local cinematic = false
local function finaleCamera(pos: Vector3, seconds: number, slowmo: number, bossModel: Model?)
	if cinematic then
		return
	end
	cinematic = true
	local cam = workspace.CurrentCamera
	local savedType, savedCFrame, savedFov, savedSubject = cam.CameraType, cam.CFrame, cam.FieldOfView, cam.CameraSubject
	-- slow every animation on the boss (players keep their own speed so the server stays the truth)
	local tracks = {}
	local animator = bossModel and bossModel:FindFirstChildWhichIsA("Animator", true)
	if animator then
		for _, tr in (animator :: Animator):GetPlayingAnimationTracks() do
			table.insert(tracks, { tr = tr, speed = tr.Speed })
			tr:AdjustSpeed(tr.Speed * slowmo)
		end
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local look = pos + Vector3.new(0, 9, 0)
	local startAngle = math.atan2(savedCFrame.Position.X - pos.X, savedCFrame.Position.Z - pos.Z)
	local t0 = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = k * k * (3 - 2 * k)
		local a = startAngle + e * math.rad(110)
		local dist = 34 - 10 * e
		local eye = pos + Vector3.new(math.sin(a) * dist, 7 + 5 * e, math.cos(a) * dist)
		cam.CFrame = CFrame.lookAt(eye, look)
		cam.FieldOfView = savedFov - 12 * math.sin(math.pi * k)
		if k >= 1 then
			(conn :: RBXScriptConnection):Disconnect()
			for _, t in tracks do
				t.tr:AdjustSpeed(t.speed)
			end
			cam.CameraType = savedType
			cam.CameraSubject = savedSubject
			cam.FieldOfView = savedFov
			cam.CFrame = savedCFrame
			cinematic = false
		end
	end)
end

---------------------------------------------------------------------------- entry point

-- Called from CombatClient for every server event. modelOf maps an entity id to its model.
function SobekFx.onEvent(kind: string, p: any, modelOf: (id: number?) -> Model?, myId: number?)
	if kind == "boss_phase" then
		flashText(string.upper(p.name), 0.32, 0.09, if p.flood then CYAN else GOLD, 1.8)
		if p.flood then
			flashText("THE POOLS SPILL - STAY ON THE STONE FLOOR", 0.4, 0.04, WHITE, 2.2)
		end
	elseif kind == "boss_submerge" then
		setHidden(modelOf(p.id), p.on)
		if p.on then
			flashText("HE'S UNDER - WATCH THE RIPPLES", 0.3, 0.045, CYAN, 1.6)
		end
	elseif kind == "boss_ripple" then
		ring(p.pos + Vector3.new(0, 0.2, 0), 2.5, CYAN, 0.8, 2.2)
	elseif kind == "boss_grab" then
		startGrab(p.victim == myId)
	elseif kind == "boss_grab_bar" then
		if grab.fill then
			grab.fill.Size = UDim2.fromScale(math.clamp(p.bar / 100, 0, 1), 1)
		end
	elseif kind == "boss_grab_end" then
		endGrab()
		if p.broken then
			flashText("BROKE FREE!", 0.3, 0.07, CYAN, 1.0)
		end
	elseif kind == "boss_finale_ready" then
		if strike then
			strike:Destroy()
		end
		strike = label("STRIKE!", 0.3, 0.11, GOLD)
		local s = strike
		task.delay(math.max(0.5, p.untilTime - workspace:GetServerTimeNow()), function()
			if s then
				s:Destroy()
			end
		end)
	elseif kind == "boss_finale" then
		if strike then
			strike:Destroy()
			strike = nil
		end
		endGrab()
		finaleCamera(p.pos, p.cinematic, p.slowmo, modelOf(p.id))
	elseif kind == "aura_unlock" then
		task.delay(3.5, function()
			flashText("AURA UNLOCKED: " .. string.upper(p.name), 0.3, 0.07, CYAN, 2.5)
			local r = (modelOf(myId) :: any)
			local hrp = r and r:FindFirstChild("HumanoidRootPart")
			if hrp then
				for i = 0, 2 do
					task.delay(i * 0.35, function()
						ring(hrp.Position - Vector3.new(0, 2.8, 0), 3, CYAN, 1.4, 2)
					end)
				end
			end
		end)
	elseif kind == "boss_vanish" then
		-- Anubis / Ra relocating (BossMovement): hide him and mark where he will reappear
		setHidden(modelOf(p.id), true)
		local col = if string.sub(p.style or "", 1, 3) == "ANU" then Color3.fromRGB(170, 90, 255) else GOLD
		local left = math.max(0.3, (p.arriveAt or 0) - workspace:GetServerTimeNow())
		ring(p.to + Vector3.new(0, 0.2, 0), 3, col, left, 2.4)
	elseif kind == "boss_trail" then
		local col = if string.sub(p.style or "", 1, 3) == "ANU" then Color3.fromRGB(170, 90, 255) else GOLD
		ring(p.pos + Vector3.new(0, 0.2, 0), 2, col, 0.6, 1.8)
	elseif kind == "boss_appear" then
		setHidden(modelOf(p.id), false)
	elseif kind == "boss_wipe" then
		endGrab()
		flashText("THE NILE TAKES YOU", 0.32, 0.08, WHITE, 2.0)
	end
end

return SobekFx
