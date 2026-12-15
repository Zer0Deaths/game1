--!nonstrict
-- CombatDemo: a stand-in fight so the HUD has live numbers to show.
-- ASCENSION UI SANDBOX ONLY. This is not the combat system. It exists so every
-- HUD element (health, ultimate charge, cooldowns, lock-on, boss bar, stagger,
-- phases, telegraph cue, crew list, downed state) can be seen moving in Studio.
--
-- What the HUD reads (the contract the real game must fill):
--   Player attributes: Role, Level, HP, MaxHP, Ult (0-100), SkillReadyAt, DodgeReadyAt,
--                      DownUntil (0 = up), Mode ("Hub" | "Combat"), Floor, Curse,
--                      Auras ("sobek:gold,anubis:bronze" = god layer: tier)
--   Each target in workspace.Targets: Title, HP, MaxHP, Stagger (0-100), Phase, Phases,
--                      IsBoss, StaggeredUntil, Telegraph (text), TelegraphAt (server time)
--   ReplicatedStorage.AscensionUIState.Crew: one Configuration per ally with
--                      DisplayName, Role, HP, MaxHP, DownUntil
-- All times are workspace:GetServerTimeNow().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local now = function()
	return workspace:GetServerTimeNow()
end

local ROLES = { Warrior = 240, Mage = 170, Shield = 300, Healer = 190 } -- max HP
local SKILL_CD, DODGE_CD = 6, 1.2
local HIT, HEAVY, SKILL_HIT, ULT_HIT = 14, 30, 45, 160

local remotes = ReplicatedStorage:FindFirstChild("AscensionUIRemotes") or Instance.new("Folder")
remotes.Name = "AscensionUIRemotes"
remotes.Parent = ReplicatedStorage
local combat = Instance.new("RemoteEvent")
combat.Name = "Combat"
combat.Parent = remotes

-- Arena -------------------------------------------------------------------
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

local base = workspace:FindFirstChild("Baseplate")
if base then
	base:Destroy()
end
part({ Name = "Floor", Size = Vector3.new(200, 2, 200), Position = Vector3.new(0, -1, 0), Material = Enum.Material.Sandstone, Color = Color3.fromRGB(150, 118, 82) })
for i = 0, 7 do
	local a = i / 8 * math.pi * 2
	part({ Name = "Pillar", Size = Vector3.new(5, 30, 5), Position = Vector3.new(math.cos(a) * 70, 15, math.sin(a) * 70), Material = Enum.Material.Sandstone, Color = Color3.fromRGB(120, 92, 64) })
end
local spawn = Instance.new("SpawnLocation")
spawn.Anchored = true
spawn.Size = Vector3.new(8, 1, 8)
spawn.Position = Vector3.new(0, 0.5, 30)
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Parent = workspace
Lighting.ClockTime = 18.2
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(70, 62, 80)

local targets = Instance.new("Folder")
targets.Name = "Targets"
targets.Parent = workspace

local function makeTarget(name: string, title: string, at: Vector3, size: Vector3, colour: Color3, hp: number, boss: boolean): Model
	local m = Instance.new("Model")
	m.Name = name
	local body = part({ Name = "Body", Size = size, Position = at + Vector3.new(0, size.Y / 2, 0), Color = colour, Material = Enum.Material.Slate }, m)
	m.PrimaryPart = body
	m:SetAttribute("Title", title)
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m:SetAttribute("Stagger", 0)
	m:SetAttribute("StaggeredUntil", 0)
	m:SetAttribute("Phase", 1)
	m:SetAttribute("Phases", boss and 3 or 1)
	m:SetAttribute("IsBoss", boss)
	m:SetAttribute("Telegraph", "")
	m:SetAttribute("TelegraphAt", 0)
	m.Parent = targets
	return m
end

local boss = makeTarget("Sobek", "SOBEK, THE TIDE-JAW", Vector3.new(0, 0, -25), Vector3.new(14, 18, 10), Color3.fromRGB(46, 74, 58), 4000, true)
makeTarget("Jackal", "Jackal Sentinel", Vector3.new(-26, 0, -8), Vector3.new(4, 8, 4), Color3.fromRGB(40, 36, 44), 600, false)

-- Crew stand-ins -------------------------------------------------------------
local state = Instance.new("Folder")
state.Name = "AscensionUIState"
state.Parent = ReplicatedStorage
local crewFolder = Instance.new("Folder")
crewFolder.Name = "Crew"
crewFolder.Parent = state
local crew = {}
for i, row in { { "Nefer", "Healer" }, { "Bjorn", "Shield" }, { "Kaito", "Mage" } } do
	local c = Instance.new("Configuration")
	c.Name = "Ally" .. i
	c:SetAttribute("DisplayName", row[1])
	c:SetAttribute("Role", row[2])
	c:SetAttribute("MaxHP", ROLES[row[2]])
	c:SetAttribute("HP", ROLES[row[2]])
	c:SetAttribute("DownUntil", 0)
	c.Parent = crewFolder
	crew[i] = c
end

-- Players --------------------------------------------------------------------
local function setRole(player: Player, role: string)
	if not ROLES[role] then
		return
	end
	player:SetAttribute("Role", role)
	player:SetAttribute("MaxHP", ROLES[role])
	player:SetAttribute("HP", ROLES[role])
end

local function setup(player: Player)
	setRole(player, "Warrior")
	player:SetAttribute("Level", 14)
	player:SetAttribute("Ult", 35)
	player:SetAttribute("SkillReadyAt", 0)
	player:SetAttribute("DodgeReadyAt", 0)
	player:SetAttribute("DodgeAt", 0)
	player:SetAttribute("DownUntil", 0)
	player:SetAttribute("Mode", "Combat")
	player:SetAttribute("Floor", 10)
	player:SetAttribute("Curse", 0)
	player:SetAttribute("Auras", "sobek:gold,anubis:bronze")
end
Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end

local function addUlt(player: Player, n: number)
	player:SetAttribute("Ult", math.min(100, (player:GetAttribute("Ult") or 0) + n))
end

local function hurt(target: Model, dmg: number, stagger: number)
	local staggered = (target:GetAttribute("StaggeredUntil") :: number) > now()
	if staggered then
		dmg *= 1.5
	end
	local maxHp = target:GetAttribute("MaxHP") :: number
	local hp = math.max(0, (target:GetAttribute("HP") :: number) - dmg)
	target:SetAttribute("HP", hp)
	if not staggered then
		local s = (target:GetAttribute("Stagger") :: number) + stagger
		if s >= 100 then
			s = 0
			target:SetAttribute("StaggeredUntil", now() + 4)
		end
		target:SetAttribute("Stagger", s)
	end
	if target:GetAttribute("IsBoss") then
		local phase = if hp <= maxHp * 0.25 then 3 elseif hp <= maxHp * 0.6 then 2 else 1
		target:SetAttribute("Phase", phase)
	end
	if hp <= 0 then
		task.delay(3, function()
			target:SetAttribute("HP", maxHp)
			target:SetAttribute("Phase", 1)
			target:SetAttribute("Stagger", 0)
		end)
	end
end

local function targetFrom(arg: any): Model?
	if typeof(arg) == "Instance" and arg:IsA("Model") and arg.Parent == targets then
		return arg
	end
	return nil
end

combat.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	local t = now()
	local down = (player:GetAttribute("DownUntil") or 0) > t
	if action == "role" and typeof(arg) == "string" then
		setRole(player, arg)
		return
	elseif action == "mode" and (arg == "Hub" or arg == "Combat") then
		player:SetAttribute("Mode", arg)
		return
	end
	if down then
		return
	end
	local target = targetFrom(arg)
	if action == "attack" or action == "heavy" then
		if target and (target:GetAttribute("HP") :: number) > 0 then
			local heavy = action == "heavy"
			hurt(target, heavy and HEAVY or HIT, heavy and 12 or 5)
			addUlt(player, heavy and 9 or 4)
		end
	elseif action == "skill" then
		if t >= (player:GetAttribute("SkillReadyAt") or 0) then
			player:SetAttribute("SkillReadyAt", t + SKILL_CD)
			if target then
				hurt(target, SKILL_HIT, 18)
				addUlt(player, 10)
			end
		end
	elseif action == "dodge" then
		if t >= (player:GetAttribute("DodgeReadyAt") or 0) then
			player:SetAttribute("DodgeReadyAt", t + DODGE_CD)
			player:SetAttribute("DodgeAt", t)
		end
	elseif action == "ult" then
		if (player:GetAttribute("Ult") or 0) >= 100 then
			player:SetAttribute("Ult", 0)
			if target then
				hurt(target, ULT_HIT, 40)
			end
		end
	end
end)

-- The boss's attack loop: telegraph 0.8 s, then hit everyone who didn't dodge.
local MOVES = { "TAIL SWEEP", "BITE LUNGE", "MUD SPIT", "DEATH ROLL" }
task.spawn(function()
	local i = 0
	while true do
		task.wait(5)
		i += 1
		local move = MOVES[(i - 1) % #MOVES + 1]
		local at = now() + 0.8
		boss:SetAttribute("Telegraph", move)
		boss:SetAttribute("TelegraphAt", at)
		task.wait(0.8)
		boss:SetAttribute("Telegraph", "")
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("Mode") ~= "Combat" then
				continue
			end
			local dodged = now() - (player:GetAttribute("DodgeAt") or 0) < 0.6
			local isDown = (player:GetAttribute("DownUntil") or 0) > now()
			if not dodged and not isDown then
				local hp = (player:GetAttribute("HP") :: number) - 38
				if hp <= 0 then
					hp = 0
					player:SetAttribute("DownUntil", now() + 5) -- "revived" after 5 s
					task.delay(5, function()
						player:SetAttribute("HP", math.floor((player:GetAttribute("MaxHP") :: number) * 0.5))
						player:SetAttribute("DownUntil", 0)
					end)
				end
				player:SetAttribute("HP", hp)
			end
		end
	end
end)

-- Crew stand-ins drift so the crew list moves; Kaito goes down now and then.
task.spawn(function()
	local rng = Random.new()
	while true do
		task.wait(0.5)
		for _, c in crew do
			if (c:GetAttribute("DownUntil") :: number) > now() then
				continue
			end
			local maxHp = c:GetAttribute("MaxHP") :: number
			local hp = math.clamp((c:GetAttribute("HP") :: number) + rng:NextInteger(-14, 12), 0, maxHp)
			if hp <= 0 then
				c:SetAttribute("DownUntil", now() + 6)
				task.delay(6, function()
					c:SetAttribute("HP", math.floor(maxHp * 0.4))
					c:SetAttribute("DownUntil", 0)
				end)
			end
			c:SetAttribute("HP", hp)
		end
		-- Regenerate slowly so players and the elite don't stay low.
		for _, player in Players:GetPlayers() do
			if (player:GetAttribute("DownUntil") or 0) <= now() then
				local maxHp = player:GetAttribute("MaxHP") :: number
				player:SetAttribute("HP", math.min(maxHp, (player:GetAttribute("HP") :: number) + 1))
			end
		end
	end
end)

print("[AscensionUI] Combat stand-in ready: Sobek idol and a Jackal Sentinel in workspace.Targets")
