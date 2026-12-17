-- Gear stat rules (roadmap item 3), run headless:
--   lune run sandbox/ascension_combat/tests/gear.test.luau      (from the repo root)
-- The fight-level checks (speed, reach, stagger, cover, parry, reflect in the engine)
-- are in combat.test.luau; the Sobek balance runs are in gear.sim.luau.

local H = require("./harness")
local Stats = H.shared("Stats")
local GearStats = H.shared("GearStats")
local GearManifest = H.shared("GearManifest")

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end
local function yes(c, msg: string?)
	if not c then
		error(msg or "expected true", 2)
	end
end

local ROLE_OF = { sword = "Warrior", shield = "Shield", mage_staff = "Mage", healer_staff = "Healer" }

-- How much each stat is worth, in "% of a fight", for a paper sanity check. A judgement
-- call written down so it can be argued with; the Sobek fight sim (sobek.sim.luau -- gear)
-- is the real referee for whether types are even.
local WORTH = { power = 1, speed = 1, reach = 0.45, stagger = 0.4, armor = 1.3, maxHp = 1, haste = 0.6,
	ultCharge = 0.5, healPower = 0.8, cover = 0.3, reflect = 0.2, parry = 0.25 }
local function worth(typeId: string, rarity: string): number
	local v = 0
	for stat, x in GearStats.bonuses(typeId, rarity) do
		v += x * assert(WORTH[stat], stat)
	end
	return v
end

test("all 740 items have a type and give stats to their role", function()
	local n = 0
	for tower, t in GearManifest.towers do
		for kit, k in t.kits do
			for variant in k.variants do
				for _, rarity in GearManifest.rarities do
					n += 1
					local id = `{tower}:{kit}:{variant}:{rarity}`
					local typeId = GearStats.typeOf(tower, kit, variant)
					yes(typeId ~= nil, id .. " has no type")
					local role = ROLE_OF[kit] or "Warrior"
					local slot = if kit == "armour" then { armour = id } else { weapon = id }
					local _, ignored = Stats.compute(role, 1, slot)
					yes(#ignored == 0, id .. ": " .. table.concat(ignored, ", "))
				end
			end
		end
	end
	yes(n == 740, "expected 740 items (720 + armour set B), got " .. n)
end)

test("every tower has every weapon type for every role (no type is locked to a mythology)", function()
	for tower, t in GearManifest.towers do
		for kit, k in t.kits do
			if kit ~= "armour" then
				local have = {}
				for variant in k.variants do
					have[GearStats.typeOf(tower, kit, variant) :: string] = true
				end
				for id, def in GearStats.TYPES do
					if def.kit == kit then
						yes(have[id], `{tower} has no {def.name} {kit}`)
					end
				end
			end
		end
	end
end)

test("a higher rarity is always better: every strength grows, drawbacks never do", function()
	for id, def in GearStats.TYPES do
		local last = nil
		for _, rarity in GearStats.RARITY_ORDER do
			local b = GearStats.bonuses(id, rarity)
			if last then
				for stat in def.gain do
					yes(b[stat] > last[stat], `{id} {stat} at {rarity}`)
				end
				if def.cost then
					for stat, v in def.cost do
						if not def.gain[stat] then
							yes(b[stat] == v, `{id} drawback {stat} changed at {rarity}`)
						end
					end
				end
			end
			last = b
		end
	end
end)

test("every item helps, even a Common with a drawback (on paper; gear.sim is the referee)", function()
	for id in GearStats.TYPES do
		for _, rarity in GearStats.RARITY_ORDER do
			yes(worth(id, rarity) > 0, `{id} {rarity} is worth {worth(id, rarity)}`)
		end
	end
end)

test("each type is the best in its kit at something", function()
	for id, def in GearStats.TYPES do
		local b = GearStats.bonuses(id, "epic")
		local best = false
		for stat, v in b do
			local top = true
			for other, odef in GearStats.TYPES do
				if other ~= id and odef.kit == def.kit then
					local ov = GearStats.bonuses(other, "epic")[stat] or 0
					if ov >= v then
						top = false
					end
				end
			end
			best = best or top
		end
		yes(best, id .. " is not the best at anything")
	end
end)

test("full Mythic kit roughly doubles a role's main stats (vs full Common, 16 Dec ladder)", function()
	for role, kit in { Warrior = "norse:sword:bearded-bar-lobed", Mage = "japan:mage_staff:magatama", Shield = "greek:shield:pelte-bolt", Healer = "egypt:healer_staff:ankh" } do
		local armour = ({ Warrior = "norse", Mage = "japan", Shield = "greek", Healer = "egypt" })[role] .. ":armour:base"
		local c = Stats.compute(role, 1, { weapon = kit .. ":common", armour = armour .. ":common" })
		local m = Stats.compute(role, 1, { weapon = kit .. ":mythic", armour = armour .. ":mythic" })
		local top = 0
		for _, stat in { "power", "maxHp", "healPower", "speed" } do
			local r = (m :: any)[stat] / (c :: any)[stat]
			yes(r <= 2.6, `{role} {stat} x{r}: too far past the ladder`)
			top = math.max(top, r)
		end
		yes(top >= 1.7, `{role}: Mythic's best stat is only x{top} over Common`)
	end
end)

test("armour set B: one per tower, home-role lean, and no Mythic kit runs away (17 Dec)", function()
	local SET_B = { norse = "wolfskin", greek = "myrmidon", japan = "onmyoji", egypt = "jackal" }
	for tower, vid in SET_B do
		yes(GearManifest.towers[tower].kits.armour.variants[vid] ~= nil, tower .. " has no " .. vid)
		yes(GearStats.typeOf(tower, "armour", vid) == vid, vid .. " type")
		yes(GearStats.typeOf(tower, "armour", "base") == tower .. "_armour", tower .. " set A keeps its type")
	end
	yes(GearStats.typeOf("norse", "armour", "jackal") == "jackal", "a set's type follows the set, not the tower")
	-- weapon + set B at Mythic vs the same at Common: a home-role lean stacks a little past set A's x2.6 line (Mender + Jackal Healing is x3.05)
	for role, kit in { Warrior = "norse:sword:bearded-bar-lobed", Mage = "japan:mage_staff:magatama", Shield = "greek:shield:pelte-bolt", Healer = "egypt:healer_staff:ankh" } do
		for tower, vid in SET_B do
			local c = Stats.compute(role, 1, { weapon = kit .. ":common", armour = `{tower}:armour:{vid}:common` })
			local m = Stats.compute(role, 1, { weapon = kit .. ":mythic", armour = `{tower}:armour:{vid}:mythic` })
			for _, stat in { "power", "maxHp", "healPower", "speed" } do
				local r = (m :: any)[stat] / (c :: any)[stat]
				yes(r <= 3.1, `{role} in {vid} {stat} x{r}`)
			end
			yes(m.maxHp >= c.maxHp, `{role} in {vid}: Mythic must not have less health than Common`)
		end
	end
end)

test("item cards: describe() lists strengths and the drawback", function()
	local lines = GearStats.describe("swift", "mythic")
	yes(lines[1] == "+45% Damage" and lines[2] == "+80% Attack speed" and lines[3] == "-5% Reach", table.concat(lines, ", "))
	local armour = GearStats.describe("greek_armour", "rare")
	yes(table.find(armour, "-6% Damage taken") ~= nil, table.concat(armour, ", "))
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed")
end
