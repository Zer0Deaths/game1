--!nonstrict
-- SobekPlace: puts Sobek's fight into a Roblox place. ASCENSION COMBAT SANDBOX.
--
-- Builds a grey-box of Sobek's Court from SobekArena (the same layout as the Blender
-- meshes), spawns Sobek when a crew walks in, scales him to the crew, raises the water
-- on the flood (the pools spill), pins a Death Roll victim to his jaws and respawns him after a win or
-- a wipe. If ServerStorage holds a Model named "Sobek" (Astra's Sobek model) it is
-- used as his body; otherwise a part-built stand-in in the same colours is.
--
-- Nothing here uploads or publishes anything.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Combat")
local Bosses = Shared:WaitForChild("Bosses")
local Sobek = require(Bosses:WaitForChild("Sobek")) :: any
local Arena = require(Bosses:WaitForChild("SobekArena")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local Brain = require(script.Parent:WaitForChild("SobekBrain")) :: any

local SobekPlace = {}

-- the bright palette (Jason, 15 Dec: Astra's colours, "nice and colourful and bright")
local C = {
	hide = Color3.fromRGB(14, 92, 112),
	belly = Color3.fromRGB(160, 150, 96),
	gold = Color3.fromRGB(255, 190, 60),
	lapis = Color3.fromRGB(18, 40, 130),
	cyan = Color3.fromRGB(60, 255, 240),
	stone = Color3.fromRGB(176, 132, 86),
	water = Color3.fromRGB(20, 120, 120),
	plume = Color3.fromRGB(235, 242, 255),
}

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- a flat cylinder (Roblox cylinders run along X, so turn it upright)
local function drum(name, centre: Vector3, radius: number, top: number, colour, material, parent)
	return part({ Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(top, radius * 2, radius * 2),
		CFrame = CFrame.new(centre + Vector3.new(0, top / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = colour, Material = material or Enum.Material.Sandstone }, parent)
end

function SobekPlace.buildArena(origin: Vector3): Model
	Arena.CENTRE = origin
	local m = Instance.new("Model")
	m.Name = "SobekCourt"
	local R = Arena.RADIUS
	-- the court: one solid floor to the wall (every role can always reach him)
	drum("Floor", origin - Vector3.new(0, 1, 0), R + 2, 1, C.stone, Enum.Material.Sandstone, m)
	for _, r in { 20, 44 } do
		part({ Name = "Inlay", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, r * 2 + 2.4, r * 2 + 2.4),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = C.lapis, Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false }, m)
		part({ Name = "InlayFloor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, r * 2, r * 2),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.025, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = C.stone, Material = Enum.Material.Sandstone, CanCollide = false, CanQuery = false }, m)
	end
	-- invisible wall and columns round the edge
	for i = 0, 31 do
		local a = i / 32 * math.pi * 2
		part({ Name = "Wall", Size = Vector3.new(2 * math.pi * R / 32 + 1, 40, 2), Transparency = 1,
			CFrame = CFrame.new(origin) * CFrame.Angles(0, a, 0) * CFrame.new(0, 20, -R - 1) }, m)
		if i % 2 == 0 and math.abs(i - 16) > 1 then
			part({ Name = "Column", Shape = Enum.PartType.Cylinder, Size = Vector3.new(32, 4.8, 4.8), Color = C.stone,
				CFrame = CFrame.new(origin) * CFrame.Angles(0, a, 0) * CFrame.new(0, 16, -(R - 5.5)) * CFrame.Angles(0, 0, math.pi / 2),
				Material = Enum.Material.Sandstone }, m)
		end
	end
	drum("Dais", origin, Arena.DAIS.radius, Arena.DAIS.top, C.stone, nil, m)
	part({ Name = "DaisGlyph", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, (Arena.DAIS.radius - 3.6) * 2, (Arena.DAIS.radius - 3.6) * 2),
		CFrame = CFrame.new(origin + Vector3.new(0, Arena.DAIS.top + 0.03, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = C.cyan, Material = Enum.Material.Neon, Transparency = 0.5, CanCollide = false, CanQuery = false }, m)
	-- the pools: a hole needs CSG, so the grey-box shows each pool as a gold kerb ring and
	-- walk-through water; the slow comes from the rules (Arena.inPool), not from the parts
	SobekPlace.pools = {}
	for i, pool in Arena.POOLS do
		local c = origin + Vector3.new(pool[1], 0, pool[2])
		part({ Name = "PoolKerb", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, pool[3] * 2 + 1.6, pool[3] * 2 + 1.6),
			CFrame = CFrame.new(c + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = C.gold, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, m)
		local w = part({ Name = "PoolWater" .. i, Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, pool[3] * 2, pool[3] * 2),
			CFrame = CFrame.new(c + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = C.water, Material = Enum.Material.Glass, Transparency = 0.25, CanCollide = false, CanQuery = false }, m)
		table.insert(SobekPlace.pools, { part = w, radius = pool[3] })
	end
	m.Parent = workspace
	return m
end

-- The flood: each pool's water spills FLOOD_GROW wider (the same zone the rules slow you in).
function SobekPlace.flood(on: boolean)
	for _, p in SobekPlace.pools or {} do
		local d = (p.radius + (if on then Arena.FLOOD_GROW else 0)) * 2
		TweenService:Create(p.part, TweenInfo.new(2.2, Enum.EasingStyle.Sine), { Size = Vector3.new(0.35, d, d) }):Play()
	end
end

-- Stand-in body in the bright palette, if the imported rig isn't in ServerStorage.
-- Pivot at the entity position (3 studs up, like a player root), facing -Z.
function SobekPlace.buildBody(pos: Vector3): Model
	local imported = ServerStorage:FindFirstChild("Sobek")
	if imported and imported:IsA("Model") then
		local m = imported:Clone()
		m:PivotTo(CFrame.new(pos))
		return m
	end
	local m = Instance.new("Model")
	m.Name = "Sobek"
	local base = CFrame.new(pos + Vector3.new(0, -3, 0))
	local function add(name, size, cf, colour, material, shape)
		local p = part({ Name = name, Size = size, CFrame = base * cf, Color = colour, Material = material or Enum.Material.SmoothPlastic,
			CanCollide = false }, m)
		if shape then
			p.Shape = shape
		end
		return p
	end
	local torso = add("Torso", Vector3.new(6, 6, 3.6), CFrame.new(0, 11.5, 0), C.hide)
	add("Belly", Vector3.new(3.6, 5, 0.4), CFrame.new(0, 10.8, -1.85), C.belly)
	add("Collar", Vector3.new(7, 0.6, 4.4), CFrame.new(0, 14.2, -0.1), C.cyan, Enum.Material.Neon)
	add("Kilt", Vector3.new(5.6, 3, 3.8), CFrame.new(0, 7.2, 0), C.lapis)
	add("Belt", Vector3.new(5.8, 0.6, 4), CFrame.new(0, 8.8, 0), C.gold, Enum.Material.Metal)
	for _, s in { -1, 1 } do
		add("Arm", Vector3.new(1.6, 6.5, 1.6), CFrame.new(s * 4, 10.5, -0.6) * CFrame.Angles(math.rad(-15), 0, math.rad(s * 12)), C.hide)
		add("Bracer", Vector3.new(1.8, 1, 1.8), CFrame.new(s * 4.6, 8.6, -1.2), C.gold, Enum.Material.Metal)
		add("Leg", Vector3.new(2, 7, 2), CFrame.new(s * 1.6, 3.5, 0), C.hide)
		add("Claws", Vector3.new(1.4, 0.8, 1.2), CFrame.new(s * 4.9, 6.9, -1.6), C.gold, Enum.Material.Metal)
	end
	add("Neck", Vector3.new(2.6, 2.4, 2.6), CFrame.new(0, 15, -0.4), C.hide)
	add("Skull", Vector3.new(3, 2, 3), CFrame.new(0, 16.1, -1), C.hide)
	add("Snout", Vector3.new(2, 1, 5), CFrame.new(0, 15.6, -4.4), C.hide)
	add("Jaw", Vector3.new(1.8, 0.5, 4.6), CFrame.new(0, 14.9, -4.2), C.belly)
	for _, s in { -1, 1 } do
		add("Eye", Vector3.new(0.5, 0.4, 0.5), CFrame.new(s * 0.9, 16.9, -1.8), C.cyan, Enum.Material.Neon)
		add("Plume", Vector3.new(1.2, 6, 0.2), CFrame.new(s * 0.7, 20, 0.2), C.plume)
		add("Horn", Vector3.new(2.6, 0.4, 0.4), CFrame.new(s * 2, 17.1, -0.4), C.gold, Enum.Material.Metal)
	end
	add("SunDisc", Vector3.new(0.4, 3, 3), CFrame.new(0, 18.6, 0) * CFrame.Angles(0, math.pi / 2, 0), C.gold, Enum.Material.Neon, Enum.PartType.Cylinder)
	for i = 1, 6 do
		add("Tail", Vector3.new(2.4 - i * 0.3, 1.6 - i * 0.15, 3), CFrame.new(0, 7 - i * 1.1, 2 + i * 2.6), C.hide)
		add("Ridge", Vector3.new(0.4, 0.5, 1.6), CFrame.new(0, 7.9 - i * 1.15, 2 + i * 2.6), C.cyan, Enum.Material.Neon)
	end
	m.PrimaryPart = torso
	m.WorldPivot = CFrame.new(pos)
	return m
end

-- ctx: { service, models, newId, targets, adapterHooks }
function SobekPlace.start(ctx, origin: Vector3)
	SobekPlace.buildArena(origin)
	local service = ctx.service
	local state = { boss = nil, respawnAt = 0 }
	SobekPlace.state = state

	local function inArena(p: Player): boolean
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		return r ~= nil and (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(origin.X, 0, origin.Z)).Magnitude <= Arena.RADIUS
	end
	local function crewCount(): number
		local n = 0
		for _, p in Players:GetPlayers() do
			if inArena(p) then
				n += 1
			end
		end
		return n
	end

	local function spawn()
		local id = ctx.newId()
		local pos = origin + Arena.BOSS_SPAWN + Vector3.new(0, 3, 0)
		local spec = { name = Sobek.TITLE, boss = true, brain = Brain, crewSize = math.max(1, crewCount()), seed = os.time(),
			maxHp = 1, radius = Sobek.RADIUS, speed = 0, range = 0, moves = {} }
		local e = service:addEnemy(id, spec, pos)
		e.facing = Vector3.new(0, 0, 1) -- toward the entry
		local m = SobekPlace.buildBody(pos)
		m:PivotTo(CFrame.lookAt(pos, pos + e.facing))
		m:SetAttribute(Net.ID_ATTRIBUTE, id)
		m:SetAttribute("Title", Sobek.TITLE)
		m:SetAttribute("MaxHP", e.stats.maxHp)
		m:SetAttribute("HP", e.hp)
		m:SetAttribute("IsBoss", true)
		m:SetAttribute("Phase", 1)
		m:SetAttribute("Phases", #Sobek.PHASES)
		m:SetAttribute("Stagger", 0)
		m:SetAttribute("StaggeredUntil", 0)
		m:SetAttribute("Radius", Sobek.RADIUS)
		m.Parent = ctx.targets
		ctx.models[id] = m
		state.boss = e
		SobekPlace.flood(false)
	end
	state.spawn = spawn

	-- events the place reacts to (the client draws the rest)
	ctx.on("boss_phase", function(p)
		SobekPlace.flood(p.flood)
		local m = ctx.models[p.id]
		if m then
			m:SetAttribute("Phase", p.phase)
		end
	end)
	ctx.on("boss_submerge", function(p)
		local m = ctx.models[p.id]
		if m then
			m:SetAttribute("Submerged", p.on)
		end
	end)
	ctx.on("death", function(p)
		if state.boss and p.id == state.boss.id then
			state.boss = nil
			state.respawnAt = os.clock() + 12
		end
	end)

	-- each heartbeat: spawn when a crew walks in, rescale on joins/leaves, reset on a wipe
	return function()
		local n = crewCount()
		local e = state.boss
		if not e then
			if n > 0 and os.clock() >= state.respawnAt then
				spawn()
			end
			return
		end
		local standing = 0
		for _, p in Players:GetPlayers() do
			local pe = inArena(p) and ctx.entityOf(p)
			if pe and not pe.down then
				standing += 1
			end
		end
		if n > 0 and standing == 0 then
			-- a wipe: everyone stands back up at the entry and Sobek resets
			service:emit("boss_wipe", { id = e.id })
			for _, p in Players:GetPlayers() do
				local pe = inArena(p) and ctx.entityOf(p)
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if pe then
					pe.heldBy = nil
					service:reviveNow(pe)
					pe.hp = pe.stats.maxHp
				end
				if r then
					r.Anchored = false
					r.CFrame = CFrame.new(origin + Arena.ENTRY + Vector3.new(0, 3, 0))
				end
			end
			n = 0
		end
		if n == 0 then
			-- everyone left or wiped: reset the fight
			service:remove(e.id)
			local m = ctx.models[e.id]
			ctx.models[e.id] = nil
			if m then
				m:Destroy()
			end
			state.boss = nil
			state.respawnAt = os.clock() + 3
			SobekPlace.flood(false)
			return
		end
		if n ~= e.brain.crewSize then
			e.brain:applyScale(service, e, n)
			local m = ctx.models[e.id]
			if m then
				m:SetAttribute("MaxHP", e.stats.maxHp)
			end
		end
	end
end

-- Death Roll: pin the held player in his jaws (the server owns them while held)
function SobekPlace.hold(victimRoot: BasePart?, boss: any?)
	if not victimRoot then
		return
	end
	if boss then
		victimRoot.Anchored = true
		victimRoot.CFrame = CFrame.lookAt(boss.pos + boss.facing * 6 + Vector3.new(0, 1, 0), boss.pos)
	else
		victimRoot.Anchored = false
	end
end

return SobekPlace
