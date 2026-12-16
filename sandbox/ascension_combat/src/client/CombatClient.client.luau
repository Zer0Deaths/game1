--!nonstrict
-- CombatClient: input, lock-on, prediction and server-event playback.
-- ASCENSION COMBAT SANDBOX.
--
-- Prediction: your own Dodge, Skill, Ultimate and attacks play their effect and
-- movement the instant you press, numbered by `seq`. The server answers with a "move"
-- event carrying the same seq (confirmed) or a "reject" (the predicted effect is
-- cancelled). Damage numbers only ever come from the server.
-- Camera: never touched. Locking on turns your CHARACTER toward the target; your
-- camera stays yours (Jason's rule: nothing moves his aim).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Combat")
local Config = require(Shared:WaitForChild("Config")) :: any
local Moves = require(Shared:WaitForChild("Moves")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local LockOn = require(Shared:WaitForChild("LockOn")) :: any
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any

local CombatFolder = script.Parent:WaitForChild("Combat")
local Fx = require(CombatFolder:WaitForChild("CombatFx")) :: any
local SobekFx = require(CombatFolder:WaitForChild("SobekFx")) :: any
local Controls = require(CombatFolder:WaitForChild("Controls")) :: any

local remotes = ReplicatedStorage:WaitForChild(Net.FOLDER)
local Intent = remotes:WaitForChild(Net.INTENT) :: RemoteEvent
local Event = remotes:WaitForChild(Net.EVENT) :: RemoteEvent
local State = remotes:WaitForChild(Net.STATE) :: UnreliableRemoteEvent
local PickRole = remotes:WaitForChild("PickRole") :: RemoteEvent

local player = Players.LocalPlayer
local targets = workspace:WaitForChild("Targets")

local function now(): number
	return workspace:GetServerTimeNow()
end

------------------------------------------------------------------------------ state
local myId: number? = nil
local lockId: number? = nil
local seq = 0
local predicted: { [number]: { move: string, cancel: () -> () } } = {}
local mine = { ult = 0, skillReady = 0, dodgeReady = 0, hp = 1, maxHp = 1, down = false }
local combo = { step = 0, expires = 0, busyUntil = 0 }
local holding: { [string]: number } = {}
local holdSeq = 0 -- the server keys a tap's move to its PRESS seq

local function myRole(): string
	return player:GetAttribute("Role") or "Warrior"
end
local function myKit()
	return Moves.kits[myRole()]
end

local function character(): Model?
	return player.Character
end
local function root(): BasePart?
	local c = character()
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Model for an entity id (players' characters, or enemies in workspace.Targets)
local function modelOf(id: number?): Model?
	if not id then
		return nil
	end
	for _, p in Players:GetPlayers() do
		if p:GetAttribute(Net.ID_ATTRIBUTE) == id then
			return p.Character
		end
	end
	for _, m in targets:GetChildren() do
		if m:GetAttribute(Net.ID_ATTRIBUTE) == id then
			return m :: Model
		end
	end
	return nil
end

local function candidates(): { any }
	local list = {}
	for _, m in targets:GetChildren() do
		local id = m:GetAttribute(Net.ID_ATTRIBUTE)
		if id and m:IsA("Model") then
			table.insert(list, { id = id, pos = m:GetPivot().Position, alive = (m:GetAttribute("HP") or 0) > 0 })
		end
	end
	return list
end

local function flatLook(): Vector3
	local r = root()
	return if r then Hitbox.flatUnit(r.CFrame.LookVector) else Vector3.new(0, 0, -1)
end

local function send(op: string, button: any, dir: Vector3?): number
	seq += 1
	Intent:FireServer(op, button, seq, now(), dir)
	return seq
end

------------------------------------------------------------------------------ lock-on
local bracket = Instance.new("BillboardGui")
bracket.Name = "LockBracket"
bracket.AlwaysOnTop = true
bracket.Size = UDim2.fromOffset(70, 70)
do
	for i, pos in { UDim2.fromScale(0, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0, 1), UDim2.fromScale(1, 1) } do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(if i % 2 == 1 then 0 else 1, if i <= 2 then 0 else 1)
		f.Position = pos
		f.Size = UDim2.fromOffset(18, 18)
		f.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 3
		stroke.Parent = f
		f.Parent = bracket
	end
end

local controls: any

local function setLock(id: number?)
	lockId = id
	send("lock", id or 0)
	local m = modelOf(id)
	bracket.Adornee = m and (m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")) or nil
	bracket.Parent = if m then player:WaitForChild("PlayerGui") else nil
	if controls then
		controls.setLocked(id ~= nil)
	end
end

local function ensureLock()
	local r = root()
	if lockId or not r then
		return
	end
	local id = LockOn.pick(r.Position, workspace.CurrentCamera.CFrame.LookVector, candidates())
	if id then
		setLock(id)
	end
end

-- tap an enemy in the world to lock it (GDD)
UserInputService.TouchTapInWorld:Connect(function(position, processed)
	if processed then
		return
	end
	local ray = workspace.CurrentCamera:ScreenPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { targets }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 200, params)
	local m = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	local id = m and m:GetAttribute(Net.ID_ATTRIBUTE)
	if id then
		setLock(id)
	end
end)

-- face the lock target (character only, never the camera)
RunService.RenderStepped:Connect(function()
	local c = character()
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local r = root()
	local m = modelOf(lockId)
	if lockId and (not m or (m:GetAttribute("HP") or 0) <= 0) then
		setLock(nil)
		m = nil
	end
	if hum and r then
		if m then
			local t = m:GetPivot().Position
			local d = Vector3.new(t.X - r.Position.X, 0, t.Z - r.Position.Z)
			if d.Magnitude > Config.LOCK_BREAK_RANGE then
				setLock(nil)
				hum.AutoRotate = true
			elseif d.Magnitude > 0.5 then
				hum.AutoRotate = false
				r.CFrame = CFrame.lookAt(r.Position, r.Position + d)
			end
		else
			hum.AutoRotate = true
		end
	end
end)

------------------------------------------------------------------------------ predicted motion
local function dash(dir: Vector3, distance: number, time: number)
	local r = root()
	if not r or distance <= 0 then
		return
	end
	if time <= 0 then
		-- blink: teleport (the server granted the distance)
		r.CFrame = r.CFrame + dir * distance
		return
	end
	local att = Instance.new("Attachment")
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * (distance / time)
	lv.MaxForce = math.huge
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = r
	task.delay(time, function()
		lv:Destroy()
		att:Destroy()
	end)
end

local function predictMotion(def: any, stickDir: Vector3?)
	local m = def.motion
	local r = root()
	if not m or not r then
		return
	end
	local target = modelOf(lockId)
	local tpos = target and target:GetPivot().Position
	if m.kind == "lunge" or m.kind == "charge" then
		local dir = if tpos then Hitbox.flatUnit(tpos - r.Position) else flatLook()
		local distance = m.distance
		if m.kind == "lunge" and tpos then
			local radius = (target :: Model):GetAttribute("Radius") or 2
			distance = math.clamp(Hitbox.flat(tpos - r.Position).Magnitude - radius - Config.PLAYER_RADIUS, 0, m.distance)
		end
		dash(dir, distance, m.time)
	else
		local dir: Vector3
		if stickDir and stickDir.Magnitude > 0.1 then
			dir = Hitbox.flatUnit(stickDir)
		elseif tpos then
			dir = Hitbox.flatUnit(r.Position - tpos)
		else
			dir = -flatLook()
		end
		task.delay(m.at, function()
			dash(dir, m.distance, m.time)
		end)
	end
end

local function predict(moveId: string, s: number, stickDir: Vector3?)
	local def = Moves.byId[moveId]
	local r = root()
	if not def or not r then
		return
	end
	local target = modelOf(lockId)
	local tpos = target and target:GetPivot().Position
	local facing = if def.snap and tpos then Hitbox.flatUnit(tpos - r.Position) else flatLook()
	local payload = {
		id = myId,
		move = moveId,
		start = now(),
		seq = s,
		origin = r.Position,
		facing = facing,
		aim = tpos or (r.Position + facing * 18),
		rank = 1,
		timeScale = 1,
	}
	predicted[s] = { move = moveId, cancel = Fx.playMove(payload, character(), true) }
	predictMotion(def, stickDir)
	combo.busyUntil = now() + def.duration
end

------------------------------------------------------------------------------ buttons
local function stick(): Vector3?
	local c = character()
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	return hum and hum.MoveDirection or nil
end

local function onPress(button: string)
	if mine.down then
		return
	end
	local kit = myKit()
	if button ~= "dodge" then
		ensureLock()
	end
	if button == "attack" then
		holding.attack = now()
		local pressedAt = holding.attack
		local s = send("press", "attack", flatLook())
		holdSeq = s
		-- the heavy starts by itself after the hold time (server does the same)
		task.delay(kit.holdTime, function()
			if holding.attack == pressedAt then
				holding.attack = -1 -- fired
				predict(kit.heavy, s, nil)
			end
		end)
	elseif button == "dodge" then
		local dir = stick()
		local s = send("press", "dodge", dir)
		if now() >= mine.dodgeReady then
			predict(kit.dodge, s, dir)
			mine.dodgeReady = now() + Config.DODGE_COOLDOWN
		end
	elseif button == "skill" then
		local s = send("press", "skill", flatLook())
		if now() >= mine.skillReady then
			predict(kit.skill, s, nil)
		end
	elseif button == "ult" then
		local s = send("press", "ult", flatLook())
		if mine.ult >= 100 then
			predict(kit.ult, s, nil)
		end
	end
end

local function onRelease(button: string)
	local kit = myKit()
	if button == "attack" then
		local pressedAt = holding.attack
		holding.attack = nil
		send("release", "attack")
		local s = holdSeq
		if pressedAt and pressedAt > 0 then
			-- a tap: predict the next combo step (mirrors the server's rule)
			local t = now()
			local step = if t <= combo.expires then (combo.step % #kit.combo) + 1 else 1
			if t >= combo.busyUntil - Config.INPUT_BUFFER then
				combo.step = step
				local def = Moves.byId[kit.combo[step]]
				combo.expires = math.max(t, combo.busyUntil) + def.duration + kit.comboWindow
				predict(kit.combo[step], s, nil)
			end
		end
	elseif button == "skill" then
		send("release", "skill")
	end
end

------------------------------------------------------------------------------ hud (minimal)
local gui = Instance.new("ScreenGui")
gui.Name = "AscensionCombat"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Parent = player:WaitForChild("PlayerGui")

local function bar(name: string, pos: UDim2, size: UDim2, colour: Color3): (Frame, TextLabel)
	local back = Instance.new("Frame")
	back.Name = name
	back.Position = pos
	back.Size = size
	back.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
	back.BackgroundTransparency = 0.2
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = colour
	fill.BorderSizePixel = 0
	fill.Parent = back
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.ZIndex = 2
	label.Parent = back
	return fill, label
end

local hpFill, hpText = bar("Health", UDim2.fromOffset(16, 16), UDim2.fromOffset(260, 22), Color3.fromRGB(70, 200, 110))
local ultFill, ultText = bar("Ult", UDim2.fromOffset(16, 42), UDim2.fromOffset(260, 10), Color3.fromRGB(255, 200, 60))
local tgtFill, tgtText = bar("Target", UDim2.new(0.5, -170, 0, 16), UDim2.fromOffset(340, 20), Color3.fromRGB(220, 60, 60))
local stgFill, _ = bar("Stagger", UDim2.new(0.5, -170, 0, 38), UDim2.fromOffset(340, 6), Color3.fromRGB(255, 240, 200))
local info = Instance.new("TextLabel")
info.BackgroundTransparency = 1
info.Position = UDim2.fromOffset(16, 58)
info.Size = UDim2.fromOffset(420, 18)
info.Font = Enum.Font.Gotham
info.TextSize = 13
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextColor3 = Color3.new(1, 1, 1)
info.TextStrokeTransparency = 0.5
info.Parent = gui

controls = Controls.new(gui, {
	onPress = onPress,
	onRelease = onRelease,
	onSwitch = function()
		local r = root()
		if not r then
			return
		end
		if lockId then
			setLock(LockOn.cycle(r.Position, candidates(), lockId))
		else
			ensureLock()
		end
	end,
	onUnlock = function()
		setLock(nil)
	end,
	onRole = function(role: string)
		PickRole:FireServer(role)
		combo.step, combo.expires, combo.busyUntil = 0, 0, 0
	end,
})

RunService.RenderStepped:Connect(function()
	local t = now()
	hpFill.Size = UDim2.fromScale(math.clamp(mine.hp / math.max(mine.maxHp, 1), 0, 1), 1)
	hpText.Text = `{myRole()}  {math.floor(mine.hp)} / {math.floor(mine.maxHp)}` .. (if mine.down then "  DOWN" else "")
	ultFill.Size = UDim2.fromScale(mine.ult / 100, 1)
	ultText.Text = ""
	controls.setUlt(mine.ult)
	controls.setCooldown("skill", mine.skillReady - t, (Moves.byId[myKit().skill].cooldown or 1))
	controls.setCooldown("dodge", mine.dodgeReady - t, Config.DODGE_COOLDOWN)
	local m = modelOf(lockId)
	local tgtBack = tgtFill.Parent :: Frame
	local stgBack = stgFill.Parent :: Frame
	tgtBack.Visible = m ~= nil
	stgBack.Visible = m ~= nil
	if m then
		local hp, max = m:GetAttribute("HP") or 0, m:GetAttribute("MaxHP") or 1
		tgtFill.Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1)
		local staggered = (m:GetAttribute("StaggeredUntil") or 0) > t
		tgtText.Text = `{m:GetAttribute("Title") or m.Name}  {math.floor(hp)}` .. (if staggered then "  STAGGERED" else "")
		stgFill.Size = UDim2.fromScale(if staggered then 1 else (m:GetAttribute("Stagger") or 0) / 100, 1)
	end
	local ping = math.floor(player:GetNetworkPing() * 1000)
	info.Text = `Ping {ping} ms · Lock {lockId or "none"} · F/click attack (hold heavy) · Q dodge · E skill · R ult · Tab switch · T unlock`
end)

------------------------------------------------------------------------------ server events
State.OnClientEvent:Connect(function(rows)
	for _, row in rows do
		if row.id == myId then
			mine.hp, mine.maxHp, mine.ult, mine.down = row.hp, row.maxHp, row.ult, row.down
			mine.skillReady = row.skillReady
			-- keep a locally predicted dodge cooldown if it's later
			mine.dodgeReady = math.max(row.dodgeReady, if mine.dodgeReady - now() < Config.DODGE_COOLDOWN then mine.dodgeReady else 0)
		end
	end
end)

Event.OnClientEvent:Connect(function(kind: string, p: any)
	if kind == "move" then
		if p.id == myId and p.seq and predicted[p.seq] then
			local pred = predicted[p.seq]
			predicted[p.seq] = nil
			if pred.move == p.move then
				return -- already playing; the server agreed
			end
			pred.cancel() -- the server ran something else for this press
		end
		if now() - p.start > 1.5 then
			return -- too old to be worth showing
		end
		if p.id == myId and p.move then
			local def = Moves.byId[p.move]
			if def and def.cooldown then
				mine.skillReady = p.start + def.cooldown
			end
		end
		Fx.playMove(p, modelOf(p.id), p.id == myId)
		SobekFx.onMove(p)
	elseif string.sub(kind, 1, 5) == "boss_" or kind == "aura_unlock" then
		SobekFx.onEvent(kind, p, modelOf, myId)
	elseif kind == "reject" then
		local pred = predicted[p.seq]
		if pred then
			predicted[p.seq] = nil
			pred.cancel()
		end
	elseif kind == "hit" then
		Fx.onHit(p, modelOf, myId)
	elseif kind == "zone" then
		Fx.onZone(p)
	elseif kind == "beam" then
		Fx.onBeam(p)
	elseif kind == "channel" then
		Fx.onChannel(p, modelOf)
	elseif kind == "knock" then
		local r = root()
		if r then
			r.AssemblyLinearVelocity += p.push * 8 + Vector3.new(0, p.launch * 10, 0)
		end
	elseif kind == "stagger" or kind == "flinch" then
		local m = modelOf(p.id)
		if m then
			Fx.number(m:GetPivot().Position, if kind == "stagger" then "STAGGERED" else "FLINCH", Color3.fromRGB(255, 240, 200), kind == "stagger")
		end
	elseif kind == "down" and p.id == myId then
		mine.down = true
	elseif kind == "revive" and p.id == myId then
		mine.down = false
	end
end)

-- predicted entries the server never answered (lost packet): drop after 2 s
task.spawn(function()
	while true do
		task.wait(2)
		local cutoff = seq - 40
		for s in predicted do
			if s < cutoff then
				predicted[s] = nil
			end
		end
	end
end)

local function track()
	myId = player:GetAttribute(Net.ID_ATTRIBUTE)
end
player:GetAttributeChangedSignal(Net.ID_ATTRIBUTE):Connect(track)
track()
print("[AscensionCombat] client ready")
