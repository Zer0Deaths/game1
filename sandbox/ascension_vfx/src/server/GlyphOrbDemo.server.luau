--!strict
-- GlyphOrbDemo: the SANDBOX stand-in for the Mage's Glyph Orb ability.
-- ASCENSION DEMO ONLY. Not the real ability: there is no fighter code yet.
--
-- The server owns everything that matters: it accepts a cast, clamps the
-- target, schedules the impact, runs the hit test (GlyphOrbConfig.isHit)
-- and tells every client. Clients only draw. When the real Mage kit exists,
-- its server should fire the same two cues and this file goes away.
--
-- Cues on ReplicatedStorage.GlyphOrbRemotes.Cue:
--   ("windup", { id, origin, target, castAt, impactAt })   at the cast
--   ("impact", id, hits: { Model })                        at impactAt
--
-- Also builds the test arena: a dark sandstone floor, a test pad with
-- dummies just inside and just outside the hitbox, and a demo Mage NPC
-- that lobs the orb at you (so you can watch it from the receiving end).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GlyphOrbConfig = require(Shared:WaitForChild("GlyphOrbConfig"))

local R = GlyphOrbConfig.RADIUS
local PAD = Vector3.new(0, 0, -30) -- the test pad's centre (on the floor)
local NPC_AT = Vector3.new(30, 0, -30)

-- Remotes ------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "GlyphOrbRemotes"
local castRemote = Instance.new("RemoteEvent")
castRemote.Name = "Cast" -- client -> server: ("player", target) | ("pad") | ("npc")
castRemote.Parent = remotes
local cueRemote = Instance.new("RemoteEvent")
cueRemote.Name = "Cue"
cueRemote.Parent = remotes
remotes.Parent = ReplicatedStorage

-- Arena --------------------------------------------------------------------
local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = workspace
	return p
end

local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate then
	baseplate:Destroy()
end
part({ Name = "Floor", Size = Vector3.new(220, 2, 220), Position = Vector3.new(0, -1, 0), Material = Enum.Material.Sandstone, Color = Color3.fromRGB(196, 160, 112) })
for i = 0, 7 do
	local a = i / 8 * math.pi * 2
	part({
		Name = "Pillar",
		Size = Vector3.new(4, 26, 4),
		Position = Vector3.new(math.cos(a) * 60, 13, math.sin(a) * 60 - 15),
		Material = Enum.Material.Sandstone,
		Color = Color3.fromRGB(120, 92, 64),
	})
end
-- A thin marker on the pad's centre so you can find it (not the hitbox).
part({ Name = "TestPadCentre", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 1, 1), CFrame = CFrame.new(PAD + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(40, 40, 40), CanCollide = false })

-- Moody temple light: low ambient so the effect has to carry itself.
Lighting.Ambient = Color3.fromRGB(95, 84, 72)
Lighting.OutdoorAmbient = Color3.fromRGB(120, 104, 88)
Lighting.Brightness = 2
Lighting.ClockTime = 17.6
if not Lighting:FindFirstChildOfClass("BloomEffect") then
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 20
	bloom.Threshold = 0.95
	bloom.Parent = Lighting
end

local spawnLoc = Instance.new("SpawnLocation")
spawnLoc.Anchored = true
spawnLoc.Size = Vector3.new(6, 1, 6)
-- 18 studs from the pad, facing it (-Z): a mid-range cast, the distance
-- the wind-up has to read at.
spawnLoc.Position = Vector3.new(3, 0.5, -12)
spawnLoc.Transparency = 1
spawnLoc.CanCollide = false
spawnLoc.Neutral = true
spawnLoc.Parent = workspace

-- Dummies ------------------------------------------------------------------
local dummies = Instance.new("Folder")
dummies.Name = "GlyphOrbDummies"
dummies.Parent = workspace

local function makeDummy(name: string, at: Vector3, facing: Vector3): Model
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
	end)
	local m: Model
	if ok and model then
		m = model
	else
		-- Offline fallback: a block dummy with a Humanoid.
		m = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.Transparency = 1
		root.Parent = m
		local body = Instance.new("Part")
		body.Name = "Torso"
		body.Size = Vector3.new(2, 4, 1)
		body.Parent = m
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(1.2, 1.2, 1.2)
		head.Parent = m
		for _, p in { body, head } do
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = root
		end
		head.CFrame = root.CFrame * CFrame.new(0, 2.6, 0)
		Instance.new("Humanoid").Parent = m
		m.PrimaryPart = root
	end
	m.Name = name
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- no name clutter over the effect
	end
	-- Light grey dummies so they read against the dark floor and the gold.
	local bodyColors = m:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors:Destroy()
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.Color = if name == "DemoMage" then Color3.fromRGB(40, 70, 160) else Color3.fromRGB(150, 150, 155)
		end
	end
	local root = m:FindFirstChild("HumanoidRootPart") :: BasePart
	m.PrimaryPart = root
	m:PivotTo(CFrame.lookAt(at + Vector3.new(0, 3, 0), at + facing + Vector3.new(0, 3, 0)))
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == root
		end
	end
	m.Parent = dummies
	return m
end

-- Just inside / just outside the edge, on four sides, plus one dead centre.
-- A dummy is "inside" by its HumanoidRootPart, which is what isHit tests.
local INSIDE, OUTSIDE = R - 0.5, R + 1.5
makeDummy("Centre", PAD, Vector3.new(0, 0, 1))
for i, dir in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
	makeDummy("Inside" .. i, PAD + dir * INSIDE, -dir)
	makeDummy("Outside" .. i, PAD + dir * OUTSIDE + Vector3.new(dir.Z, 0, dir.X) * 3, -dir)
end
local npc = makeDummy("DemoMage", NPC_AT, PAD - NPC_AT)

-- Ground under a point (casts land on the floor, never in mid-air).
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function ground(at: Vector3): Vector3
	local exclude: { Instance } = { dummies }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	groundParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(at + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), groundParams)
	return if hit then hit.Position else Vector3.new(at.X, 0, at.Z)
end

-- The ability --------------------------------------------------------------
local nextId = 0
local lastCast: { [any]: number } = {}

local function targets(): { Model }
	local list: { Model } = {}
	for _, m in dummies:GetChildren() do
		if m:IsA("Model") and m ~= npc then
			table.insert(list, m)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

local function cast(caster: Model, from: Vector3, target: Vector3)
	local now = workspace:GetServerTimeNow()
	if now - (lastCast[caster] or 0) < GlyphOrbConfig.COOLDOWN then
		return
	end
	lastCast[caster] = now
	nextId += 1
	local id = nextId
	local flat = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	if flat.Magnitude > GlyphOrbConfig.RANGE then
		target = from + flat.Unit * GlyphOrbConfig.RANGE
	end
	target = ground(target)
	local cue = { id = id, origin = from, target = target, castAt = now, impactAt = now + GlyphOrbConfig.WINDUP }
	cueRemote:FireAllClients("windup", cue)
	task.wait(GlyphOrbConfig.WINDUP)

	-- THE attack event. The hit test is the config's, nothing visual.
	local hits: { Model } = {}
	for _, m in targets() do
		local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = m:FindFirstChildOfClass("Humanoid")
		if m ~= caster and root and hum and GlyphOrbConfig.isHit(target, root.Position) then
			table.insert(hits, m)
			if m.Parent == dummies then
				hum.Health = math.max(1, hum.Health - GlyphOrbConfig.DAMAGE)
				task.delay(1.5, function()
					hum.Health = hum.MaxHealth
				end)
			end
		end
	end
	local names = {}
	for _, m in hits do
		table.insert(names, m.Name)
	end
	print(("[GlyphOrb] #%d impact at %s, hit %d: %s"):format(id, tostring(target), #hits, table.concat(names, ", ")))
	cueRemote:FireAllClients("impact", id, hits)
end

local function handOf(m: Model): Vector3
	local hand = m:FindFirstChild("RightHand") or m:FindFirstChild("HumanoidRootPart")
	return (hand :: BasePart).Position + Vector3.new(0, 1, 0)
end

castRemote.OnServerEvent:Connect(function(player: Player, mode: unknown, target: unknown)
	local character = player.Character
	if mode == "player" and typeof(target) == "Vector3" and character then
		task.spawn(cast, character, handOf(character), target)
	elseif mode == "pad" and character then
		task.spawn(cast, character, handOf(character), PAD)
	elseif mode == "npc" and character then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			-- The NPC aims at where you stand now; move and it misses.
			task.spawn(cast, npc, handOf(npc), root.Position)
		end
	end
end)

print(("[GlyphOrb] DEMO sandbox ready. Radius %d, windup %.2fs. Press the keys shown on screen."):format(R, GlyphOrbConfig.WINDUP))
