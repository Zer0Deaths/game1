--!nonstrict
-- CombatMain: wires CombatService into a Roblox place. ASCENSION COMBAT SANDBOX.
--
-- Everything Roblox-specific lives here (remotes, characters, enemy models, ping,
-- movement sanity, HUD attributes); the rules live in Combat/CombatService.luau.
-- The arena, role picker and enemy roster are SANDBOX ONLY. To use the combat core in
-- the main game, copy the adapter (makeAdapter) and the remote wiring, and replace
-- the sandbox spawner with the game's own encounters (docs/INTEGRATION.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Combat")
local Config = require(Shared:WaitForChild("Config")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local Moves = require(Shared:WaitForChild("Moves")) :: any
local CombatService = require(script.Parent:WaitForChild("Combat"):WaitForChild("CombatService")) :: any
local SobekPlace = require(script.Parent:WaitForChild("Combat"):WaitForChild("Bosses"):WaitForChild("SobekPlace")) :: any

local function now(): number
	return workspace:GetServerTimeNow()
end

------------------------------------------------------------------------------ remotes
local folder = Instance.new("Folder")
folder.Name = Net.FOLDER
local intentRemote = Instance.new("RemoteEvent")
intentRemote.Name = Net.INTENT
intentRemote.Parent = folder
local eventRemote = Instance.new("RemoteEvent")
eventRemote.Name = Net.EVENT
eventRemote.Parent = folder
local stateRemote = Instance.new("UnreliableRemoteEvent")
stateRemote.Name = Net.STATE
stateRemote.Parent = folder
local pickRole = Instance.new("RemoteEvent") -- sandbox only
pickRole.Name = "PickRole"
pickRole.Parent = folder
folder.Parent = ReplicatedStorage

------------------------------------------------------------------------------ arena (sandbox)
local function part(props: { [string]: any }, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent or workspace
	return p
end

do
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		base:Destroy()
	end
	part({ Name = "Floor", Size = Vector3.new(220, 2, 220), Position = Vector3.new(0, -1, 0), Material = Enum.Material.Sandstone, Color = Color3.fromRGB(150, 118, 82) })
	-- 10-stud floor grid so ranges can be judged by eye (vault: test on a marked floor)
	for i = -10, 10 do
		part({ Name = "GridX", Size = Vector3.new(220, 0.05, 0.15), Position = Vector3.new(0, 0.03, i * 10), Color = Color3.fromRGB(120, 92, 64), CanCollide = false, CanQuery = false })
		part({ Name = "GridZ", Size = Vector3.new(0.15, 0.05, 220), Position = Vector3.new(i * 10, 0.03, 0), Color = Color3.fromRGB(120, 92, 64), CanCollide = false, CanQuery = false })
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, 0.5, 30)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = workspace
	Lighting.ClockTime = 16.5
	Lighting.Brightness = 2
end

------------------------------------------------------------------------------ service + adapter
local entityOfPlayer: { [Player]: number } = {}
local playerOfEntity: { [number]: Player } = {}
local models: { [number]: Model } = {}
local nextId = 0
local function newId(): number
	nextId += 1
	return nextId
end

local oneWay: { [Player]: number } = {} -- smoothed (receive - client stamp)
local lastSanity: { [Player]: { pos: Vector3, t: number } } = {}
local budgets: { [Player]: { amount: number, untilTime: number } } = {}

local targetsFolder = Instance.new("Folder")
targetsFolder.Name = "Targets" -- the UI sandbox HUD (PR 67) reads enemies from here
targetsFolder.Parent = workspace

local service: any
local respawnEnemy: (spec: any, pos: Vector3) -> ()

local function rootOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function grant(e: any, distance: number)
	local p = playerOfEntity[e.id]
	if not p then
		return
	end
	local b = budgets[p]
	local t = now()
	if b and b.untilTime > t then
		b.amount += distance
		b.untilTime = t + Config.MOVE_BUDGET_TIME
	else
		budgets[p] = { amount = distance, untilTime = t + Config.MOVE_BUDGET_TIME }
	end
end

local listeners: { [string]: { (any) -> () } } = {}
local function on(kind: string, fn: (any) -> ())
	listeners[kind] = listeners[kind] or {}
	table.insert(listeners[kind], fn)
end

local adapter = {
	now = now,
	emit = function(kind: string, payload: { [string]: any }, onlyTo: number?)
		for _, fn in listeners[kind] or {} do
			task.spawn(fn, payload)
		end
		-- telegraph attributes for the HUD's warning cue (PR 67 contract)
		if kind == "move" and payload.telegraph then
			local m = models[payload.id]
			local def = Moves.byId[payload.move]
			if m and def and def.hits[1] then
				m:SetAttribute("Telegraph", def.name)
				m:SetAttribute("TelegraphAt", payload.start + def.hits[1].at)
			end
		end
		if onlyTo then
			local p = playerOfEntity[onlyTo]
			if p then
				eventRemote:FireClient(p, kind, payload)
			end
			return
		end
		eventRemote:FireAllClients(kind, payload)
	end,
	position = function(e: any): Vector3?
		if e.kind == "player" then
			local p = playerOfEntity[e.id]
			local r = p and rootOf(p)
			return r and r.Position or nil
		end
		return e.pos
	end,
	facing = function(e: any): Vector3?
		if e.kind == "player" then
			local p = playerOfEntity[e.id]
			local r = p and rootOf(p)
			return r and r.CFrame.LookVector or nil
		end
		return e.facing
	end,
	-- One-way latency, measured from the client's own server-clock stamps and capped
	-- by Roblox's ping so a client can't claim more lag to buy rewind.
	halfPing = function(e: any): number
		local p = playerOfEntity[e.id]
		if not p then
			return 0
		end
		local measured = oneWay[p] or 0
		local cap = p:GetNetworkPing() + 0.03
		return math.clamp(measured, 0, cap)
	end,
	grantMotion = function(e: any, _kind: string, distance: number, _dir: Vector3, _time: number)
		grant(e, distance)
	end,
	setEnemyPosition = function(e: any, pos: Vector3, facing: Vector3)
		local m = models[e.id]
		if m then
			m:PivotTo(CFrame.lookAt(pos, pos + facing))
		end
	end,
	knockback = function(e: any, push: Vector3, launch: number)
		if e.kind == "enemy" then
			e.pos += push
			local m = models[e.id]
			if m then
				m:PivotTo(CFrame.lookAt(e.pos, e.pos + e.facing))
			end
		else
			-- players own their character's physics: the client applies it
			local p = playerOfEntity[e.id]
			if p then
				eventRemote:FireClient(p, "knock", { push = push, launch = launch })
				grant(e, push.Magnitude)
			end
		end
	end,
	-- jumpable hits (Sobek's Tail Sweep) pass under a player in the air
	airborne = function(e: any): boolean
		local p = playerOfEntity[e.id]
		local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.FloorMaterial == Enum.Material.Air
	end,
	-- Sobek's Death Roll pins the held player in his jaws
	hold = function(victim: any, boss: any?)
		local p = playerOfEntity[victim.id]
		SobekPlace.hold(p and rootOf(p), boss)
	end,
	onDeath = function(e: any)
		local m = models[e.id]
		models[e.id] = nil
		if m then
			m:SetAttribute("HP", 0)
			task.delay(0.6, function()
				m:Destroy()
			end)
		end
		if e.spec and e.spec.respawn then
			task.delay(e.spec.respawn, function()
				respawnEnemy(e.spec, e.home)
			end)
		end
	end,
}
service = CombatService.new(adapter :: any)

------------------------------------------------------------------------------ enemies (sandbox)
local SPECS = {
	Dummy = { name = "Training Dummy", maxHp = 50000, radius = 1.5, dummy = true, speed = 0, range = 0, moves = {}, colour = Color3.fromRGB(196, 170, 120), size = Vector3.new(3, 6, 3) },
	Husk = { name = "Husk", maxHp = 600, radius = 1.6, speed = 13, range = 3.5, moves = { "E_HuskSwing" }, poise = 30, rest = 0.7, firstDelay = 1.5, respawn = 5, colour = Color3.fromRGB(70, 60, 58), size = Vector3.new(3, 5.5, 2.4) },
	Brute = { name = "Tomb Brute", maxHp = 4000, armor = 0.1, radius = 3.2, speed = 9, range = 5, moves = { "E_BruteSlam", "E_BruteSweep" }, rest = 1.0, firstDelay = 2, boss = true, respawn = 8, colour = Color3.fromRGB(52, 44, 60), size = Vector3.new(6.5, 10, 5) },
}

local function buildEnemyModel(spec: any, id: number, pos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = spec.name
	local body = part({
		Name = "Body",
		Size = spec.size,
		CFrame = CFrame.new(pos + Vector3.new(0, spec.size.Y / 2 - 3, 0)),
		Color = spec.colour,
		Material = Enum.Material.Slate,
		CanCollide = false,
	}, m)
	local head = part({
		Name = "Head",
		Size = Vector3.new(spec.size.X * 0.6, spec.size.X * 0.5, spec.size.Z * 0.6),
		CFrame = body.CFrame * CFrame.new(0, spec.size.Y / 2 + spec.size.X * 0.25, 0),
		Color = spec.colour,
		Material = Enum.Material.Slate,
		CanCollide = false,
	}, m)
	-- a "face" so facing reads (front is -Z)
	part({
		Name = "Eyes",
		Size = Vector3.new(spec.size.X * 0.4, 0.3, 0.1),
		CFrame = head.CFrame * CFrame.new(0, 0, -head.Size.Z / 2 - 0.05),
		Color = Color3.fromRGB(255, 240, 200),
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, m)
	m.PrimaryPart = body
	-- pivot at the entity's position (body centre height 3 = player root height)
	m.WorldPivot = CFrame.new(pos)
	m:SetAttribute(Net.ID_ATTRIBUTE, id)
	m:SetAttribute("Title", spec.name)
	m:SetAttribute("MaxHP", spec.maxHp)
	m:SetAttribute("HP", spec.maxHp)
	m:SetAttribute("IsBoss", spec.boss == true)
	m:SetAttribute("Phase", 1)
	m:SetAttribute("Phases", 1)
	m:SetAttribute("Stagger", 0)
	m:SetAttribute("StaggeredUntil", 0)
	m:SetAttribute("Radius", spec.radius)
	m.Parent = targetsFolder
	return m
end

respawnEnemy = function(spec: any, pos: Vector3)
	local id = newId()
	local e = service:addEnemy(id, spec, pos)
	models[id] = buildEnemyModel(spec, id, pos)
	return e
end

respawnEnemy(SPECS.Dummy, Vector3.new(-20, 3, -10))
respawnEnemy(SPECS.Dummy, Vector3.new(-30, 3, -10))
respawnEnemy(SPECS.Husk, Vector3.new(15, 3, -25))
respawnEnemy(SPECS.Husk, Vector3.new(25, 3, -20))
respawnEnemy(SPECS.Brute, Vector3.new(0, 3, -55))

------------------------------------------------------------------------------ Sobek (roadmap item 2)
-- The Flooded Temple sits north of the training floor. Step on the gold pad to go in.
local SOBEK_ORIGIN = Vector3.new(0, 0, -300)
local sobekTick = SobekPlace.start({
	service = service,
	models = models,
	newId = newId,
	targets = targetsFolder,
	on = on,
	entityOf = function(p: Player)
		local id = entityOfPlayer[p]
		return id and service:get(id)
	end,
}, SOBEK_ORIGIN)
do
	local pad = part({ Name = "ToSobek", Size = Vector3.new(10, 0.4, 10), Position = Vector3.new(0, 0.2, -90), Color = Color3.fromRGB(255, 190, 60),
		Material = Enum.Material.Neon, CanCollide = false })
	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromOffset(240, 50)
	label.StudsOffset = Vector3.new(0, 4, 0)
	label.AlwaysOnTop = true
	label.Parent = pad
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "SOBEK  /  step in"
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 220, 140)
	text.Parent = label
	local Arena = require(Shared:WaitForChild("Bosses"):WaitForChild("SobekArena")) :: any
	pad.Touched:Connect(function(hit)
		local p = Players:GetPlayerFromCharacter(hit.Parent)
		local r = p and rootOf(p)
		if r then
			local dest = SOBEK_ORIGIN + Arena.ENTRY + Vector3.new(0, 3, 0)
			r.CFrame = CFrame.lookAt(dest, SOBEK_ORIGIN + Vector3.new(0, dest.Y, 0))
			lastSanity[p] = nil
		end
	end)
end

------------------------------------------------------------------------------ players
local function attachPlayer(p: Player, role: string)
	local old = entityOfPlayer[p]
	if old then
		service:remove(old)
		playerOfEntity[old] = nil
	end
	local id = newId()
	entityOfPlayer[p] = id
	playerOfEntity[id] = p
	local level = p:GetAttribute("Level") or 1
	local root = rootOf(p)
	-- Gear comes from the shop/bag (PR 67) via the "Weapon" and "Armour" attributes.
	local e = service:addPlayer(id, role, {
		level = level,
		userId = p.UserId,
		pos = root and root.Position or Vector3.zero,
		loadout = { weapon = p:GetAttribute("Weapon"), armour = p:GetAttribute("Armour") },
	})
	for _, why in e.ignoredGear do
		warn("[AscensionCombat] gear ignored: " .. why)
	end
	p:SetAttribute(Net.ID_ATTRIBUTE, id)
	p:SetAttribute("Role", role)
	p:SetAttribute("Level", level)
	p:SetAttribute("Mode", "Combat")
	if p.Character then
		p.Character:SetAttribute(Net.ID_ATTRIBUTE, id)
	end
end

local function onPlayer(p: Player)
	p.CharacterAdded:Connect(function(char)
		char:WaitForChild("HumanoidRootPart")
		attachPlayer(p, p:GetAttribute("Role") or "Warrior")
	end)
	if p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
		attachPlayer(p, p:GetAttribute("Role") or "Warrior")
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(p)
	local id = entityOfPlayer[p]
	if id then
		service:remove(id)
		playerOfEntity[id] = nil
	end
	entityOfPlayer[p] = nil
	oneWay[p] = nil
	budgets[p] = nil
end)

pickRole.OnServerEvent:Connect(function(p, role)
	if type(role) == "string" and Moves.kits[role] then
		p:SetAttribute("Role", role)
		attachPlayer(p, role)
	end
end)

intentRemote.OnServerEvent:Connect(function(p, op, button, seq, clientTime, dir)
	local id = entityOfPlayer[p]
	if not id or type(op) ~= "string" or not Net.OPS[op] then
		return
	end
	if type(seq) ~= "number" then
		seq = 0
	end
	if type(clientTime) == "number" and clientTime == clientTime then
		local sample = math.clamp(now() - clientTime, 0, 0.5)
		oneWay[p] = if oneWay[p] then oneWay[p] * 0.8 + sample * 0.2 else sample
	else
		clientTime = nil
	end
	if typeof(dir) ~= "Vector3" then
		dir = nil
	end
	service:intent(id, op, button, seq, clientTime, dir)
end)

------------------------------------------------------------------------------ the loop
local lastState = 0

RunService.Heartbeat:Connect(function()
	service:step()
	sobekTick()
	local t = now()

	for p, id in entityOfPlayer do
		local e = service:get(id)
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = rootOf(p)
		if not (e and hum and root) then
			continue
		end
		hum.WalkSpeed = 18 * service:speedMult(e)
		if e.heldBy then
			lastSanity[p] = nil -- pinned in a Death Roll: the server moved them
		end
		hum.JumpPower = if e.down then 0 else 46

		-- movement sanity: client-owned characters can't move further than walking
		-- plus any dash/lunge/knockback the server granted
		local last = lastSanity[p]
		if not last then
			lastSanity[p] = { pos = root.Position, t = t }
		elseif t - last.t >= 0.25 then
			local dt = t - last.t
			local moved = Vector3.new(root.Position.X - last.pos.X, 0, root.Position.Z - last.pos.Z).Magnitude
			local b = budgets[p]
			local extra = if b and b.untilTime > t then b.amount else 0
			local allowed = 18 * dt * Config.MOVE_TOLERANCE + Config.MOVE_SLACK + extra
			if moved > allowed then
				root.CFrame = CFrame.new(last.pos) * root.CFrame.Rotation
				root.AssemblyLinearVelocity = Vector3.zero
			else
				last.pos = root.Position
				if b and b.untilTime > t then
					b.amount = math.max(0, b.amount - math.max(0, moved - 18 * dt))
				end
			end
			last.t = t
		end
	end

	if t - lastState >= 1 / Config.STATE_HZ then
		lastState = t
		local rows = service:snapshot()
		stateRemote:FireAllClients(rows)
		-- attributes for the UI sandbox HUD contract (PR 67)
		for _, row in rows do
			local p = playerOfEntity[row.id]
			if p then
				p:SetAttribute("HP", row.hp)
				p:SetAttribute("MaxHP", row.maxHp)
				p:SetAttribute("Ult", row.ult)
				p:SetAttribute("SkillReadyAt", row.skillReady)
				p:SetAttribute("DodgeReadyAt", row.dodgeReady)
				p:SetAttribute("DownUntil", if row.down then t + Config.DOWNED_REVIVE_TIME else 0)
			else
				local m = models[row.id]
				if m then
					m:SetAttribute("HP", row.hp)
					m:SetAttribute("Stagger", row.stagger)
					m:SetAttribute("StaggeredUntil", row.staggeredUntil)
				end
			end
		end
	end
end)

print("[AscensionCombat] sandbox ready: Dummy x2, Husk x2, Tomb Brute; Sobek through the gold pad")
