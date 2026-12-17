-- Role damage ladder: each role taps Attack as fast as the game allows on a dummy for 30 s
-- (basic attacks only, no skills, no gear, level 1). Prints sustained one-target damage,
-- Warrior = 100. Targets from the vault note "The Four Roles": Warrior 100, Mage 70,
-- Healer 60, Shield 50.   lune run sandbox/ascension_combat/tests/roles.ladder.luau
local H = require("./harness")
local V = H.Vector3.new
local CombatService = H.server("CombatService")

local DUMMY = { name = "Dummy", maxHp = 1e7, radius = 1.5, dummy = true, speed = 0, range = 0, moves = {} }

local function dps(role: string, crewSize: number): number
	local w = { t = 100 }
	local adapter = {
		now = function() return w.t end,
		emit = function() end,
		position = function(e) return e.pos end,
		facing = function(e) return e.facing end,
		halfPing = function() return 0 end,
		grantMotion = function() end,
		setEnemyPosition = function() end,
		knockback = function() end,
		onDeath = function() end,
	}
	local cs = CombatService.new(adapter)
	cs:addPlayer(1, role, { pos = V(0, 0, 0) })
	for i = 2, crewSize do
		cs:addPlayer(i, "Warrior", { pos = V(30 * i, 0, 30) })
	end
	local d = cs:addEnemy(10, DUMMY, V(0, 0, -4))
	cs.entities[1].lock = 10
	local seconds, step = 30, 1 / 60
	local n = 0
	for _ = 1, math.floor(seconds / step) do
		w.t += step
		n += 1
		if n % 2 == 0 then
			cs:intent(1, "press", "attack", n, w.t, nil)
		elseif n % 2 == 1 then
			cs:intent(1, "release", "attack", 0, w.t, nil)
		end
		cs:step()
	end
	return (DUMMY.maxHp - d.hp) / seconds
end

local roles = { "Warrior", "Mage", "Healer", "Shield" }
local target = { Warrior = 100, Mage = 70, Healer = 60, Shield = 50 }
for _, crew in { 2, 1 } do
	local base = dps("Warrior", crew)
	print(if crew == 1 then "\nSolo" else "In a crew")
	for _, r in roles do
		local v = dps(r, crew)
		print(string.format("  %-8s %6.1f dmg/s   index %3d   (target %d)", r, v, math.floor(v / base * 100 + 0.5), target[r]))
	end
end
