--!strict
-- GearStats: what every chest item does in a fight. ASCENSION, roadmap item 3.
--
-- 720 items = 144 variants x 5 rarities (gear kit, PR 66). Two things decide an item's
-- stats, and nothing else does:
--
--   1. its TYPE, read from the part of the model you can see from across the arena
--      (the blade, the shield's shape, the staff's head, the armour's tower). Each type
--      is good at one thing and, for most, pays for it with a small fixed drawback.
--      Guards, pommels and shield faces are looks only.
--   2. its RARITY, which multiplies the type's strengths (never its drawback), so a
--      higher rarity is always better than a lower one of the same type. Since 16 Dec
--      (Jason: levels small, gear big) the ladder is steep: a full kit is about
--      Common +8%, Rare +20%, Epic +50%, Legendary +90%, Mythic +150%.
--
-- Every tower has every type for every role, so no type is locked to one mythology.
-- The tower a weapon comes from only adds the +8% affinity bonus (Stats.luau).
--
-- Stats this file can touch (all multipliers on the role's base, see Stats.luau):
--   power   damage dealt            speed   attack and heavy animation speed
--   reach   size of your hitboxes   stagger how fast you fill a boss's stagger bar
--   armor   flat damage reduction   maxHp   health
--   haste   cooldown multiplier     ultCharge  ultimate charge gained
--   healPower  heals                cover   how far a raised shield covers allies
--   reflect perfect-block reflect   parry   Warrior parry counter damage
--
-- Numbers are tuned against the Sobek fight sim (tests/gear.sim.luau). See
-- docs/GEAR_STATS.md for the reasoning and the results.

local GearStats = {}

-- Rarity multiplies a type's strengths. Common is the floor, Mythic the top.
-- 16 Dec re-scale (vault: Levelling and Auras): was x1 / 1.5 / 2.1 / 2.8 / 3.5 with a full
-- Mythic kit about +17%. Gear is now the main power source and levels are a small edge.
GearStats.RARITY = { common = 1.0, rare = 2.5, epic = 6.25, legendary = 11.25, mythic = 18.75 }
-- Every `gain` in TYPES is multiplied by this too (Common went from about +5% to +8%).
GearStats.BASE_SCALE = 1.6
GearStats.RARITY_ORDER = { "common", "rare", "epic", "legendary", "mythic" }

-- A weapon from the role's home mythology (Norse Warrior, Greek Shield, Japan Mage, Egypt
-- Healer) raises the role's main stat by this much. The gear kit suggested 8%; the sim
-- showed that, on top of gear, it was worth more than a whole rarity step, so it's 5%:
-- a reason to chase your tower, small enough that mixing towers for looks stays fine.
GearStats.AFFINITY_BONUS = 0.05

-- Hard caps after everything stacks (gear, affinity, level). Keep these even if the
-- table below changes, so a future Relic or Blessing can't break a fight.
-- Raised 16 Dec so the steep ladder isn't eaten by the caps (was speed 1.3, reach 1.4,
-- stagger 1.6, haste 0.75, cover 1.5). Armour stays capped at 60% in Stats.luau.
GearStats.CAPS = { speed = 1.8, reach = 1.8, stagger = 2.5, haste = 0.5, cover = 2.5 }

export type TypeDef = {
	name: string, -- shown to players
	kit: string,
	blurb: string, -- one line for the item card
	gain: { [string]: number }, -- at Common before BASE_SCALE; x the rarity multiplier
	cost: { [string]: number }?, -- fixed drawback, the same at every rarity
}

-- `gain` and `cost` use one convention for every stat: +0.07 means "7% more" (for
-- armor it's 7 points of damage reduction; for haste it's 7% shorter cooldowns).
local TYPES: { [string]: TypeDef } = {
	---------------------------------------------------------------- Warrior swords
	swift = { name = "Swift", kit = "sword", blurb = "Fastest swings. Shorter reach.",
		gain = { speed = 0.035, power = 0.015 }, cost = { reach = -0.05 } },
	duelist = { name = "Duelist", kit = "sword", blurb = "Parries hit back much harder. Charges your ultimate faster.",
		gain = { power = 0.03, parry = 0.08, ultCharge = 0.01 } },
	heavy = { name = "Heavy", kit = "sword", blurb = "Biggest hits. Breaks a god's guard fastest. Slower swings.",
		gain = { power = 0.04, stagger = 0.06 }, cost = { speed = -0.03 } },
	long = { name = "Long", kit = "sword", blurb = "Longest reach, so you can hit from safer spots. Slightly slower.",
		gain = { reach = 0.06, power = 0.03 }, cost = { speed = -0.02 } },

	---------------------------------------------------------------- Shields
	bulwark = { name = "Bulwark", kit = "shield", blurb = "Toughest wall. Covers allies from further away. Slower bash.",
		gain = { armor = 0.02, maxHp = 0.035, cover = 0.06 }, cost = { speed = -0.025 } },
	buckler = { name = "Buckler", kit = "shield", blurb = "Perfect blocks reflect much more damage. Quicker bash.",
		gain = { reflect = 0.2, speed = 0.03, power = 0.015 } },
	striker = { name = "Striker", kit = "shield", blurb = "The attacking shield: harder bashes that break a god's guard.",
		gain = { power = 0.04, stagger = 0.05 } },

	---------------------------------------------------------------- Mage staffs
	focus = { name = "Focus", kit = "mage_staff", blurb = "Hardest-hitting spells.",
		gain = { power = 0.035 } },
	flow = { name = "Flow", kit = "mage_staff", blurb = "Faster casts and shorter cooldowns.",
		gain = { haste = 0.02, speed = 0.01 } },
	wide = { name = "Wide", kit = "mage_staff", blurb = "Bigger blasts and longer beams.",
		gain = { reach = 0.04, power = 0.01 } },

	---------------------------------------------------------------- Healer staffs
	mender = { name = "Mender", kit = "healer_staff", blurb = "Strongest heals.",
		gain = { healPower = 0.03 } },
	reaper = { name = "Reaper", kit = "healer_staff", blurb = "Hits harder (so heals through damage), but each heal is a little weaker.",
		gain = { power = 0.02 }, cost = { healPower = -0.015 } },
	chanter = { name = "Chanter", kit = "healer_staff", blurb = "Sanctuary comes round faster. Shorter cooldowns.",
		gain = { ultCharge = 0.035, haste = 0.015 } },

	---------------------------------------------------------------- Armour (any role)
	norse_armour = { name = "Berserker", kit = "armour", blurb = "Most health.",
		gain = { maxHp = 0.04 } },
	greek_armour = { name = "Hoplite", kit = "armour", blurb = "Takes less damage from every hit.",
		gain = { armor = 0.015, maxHp = 0.02 } },
	japan_armour = { name = "Ronin", kit = "armour", blurb = "Light: skills come back sooner.",
		gain = { maxHp = 0.02, haste = 0.03 } },
	egypt_armour = { name = "Pharaoh", kit = "armour", blurb = "Charges your ultimate faster.",
		gain = { maxHp = 0.02, ultCharge = 0.04 } },

	-- Armour set B (roadmap item 13, 17 Dec): one more set per tower, each leaning to
	-- the tower's home role. Any role can wear them. Set A soaks; set B specialises.
	wolfskin = { name = "Wolfskin", kit = "armour", blurb = "Hit harder and faster, with less health. The solo damage pick.",
		gain = { power = 0.012, speed = 0.008 }, cost = { maxHp = -0.025 } },
	myrmidon = { name = "Myrmidon", kit = "armour", blurb = "Shields reflect more and cover allies further. Takes less damage.",
		gain = { armor = 0.01, maxHp = 0.01, reflect = 0.1, cover = 0.05 } },
	onmyoji = { name = "Onmyoji", kit = "armour", blurb = "More damage, shorter cooldowns, bigger spells. Less health.",
		gain = { power = 0.015, haste = 0.012, reach = 0.02 }, cost = { maxHp = -0.03 } },
	jackal = { name = "Jackal Priest", kit = "armour", blurb = "Stronger heals and a faster ultimate. The crew Healer's pick.",
		gain = { healPower = 0.025, ultCharge = 0.03, maxHp = 0.015 } },
}
GearStats.TYPES = TYPES

-- Which type each model is, by the first word of its variant id (the part you see).
-- Picked to match the shape: the longest blade in each tower is Long, the shortest or
-- slimmest is Swift, the chopping one is Heavy, the classic sword is Duelist.
local BY_PART: { [string]: { [string]: string } } = {
	sword = {
		-- Egypt: the khopesh hooks a blade aside (parry), the sun blade is the longest
		khopesh = "duelist", sunblade = "long", obelisk = "heavy", scorpion = "swift",
		long = "duelist", great = "long", bearded = "heavy", seax = "swift", -- Norse
		makhaira = "duelist", hero = "long", kopis = "heavy", xiphos = "swift", -- Greek
		katana = "duelist", nodachi = "long", tsurugi = "heavy", chokuto = "swift", -- Japan
	},
	shield = {
		tall = "bulwark", sun = "buckler", leaf = "striker", -- Egypt
		kite = "bulwark", round = "buckler", planks = "striker", -- Norse
		tower = "bulwark", dipylon = "bulwark", aspis = "buckler", pelte = "striker", -- Greek (4 shapes)
		tate = "bulwark", maru = "buckler", lames = "striker", -- Japan
	},
	mage_staff = {
		was = "focus", scarab = "flow", sundisc = "wide", -- Egypt
		runestone = "focus", claw = "flow", frost = "wide", -- Norse
		bolt = "focus", brazier = "flow", helios = "wide", -- Greek
		magatama = "focus", kitsune = "flow", lantern = "wide", gunbai = "wide", -- Japan (4 heads)
	},
	healer_staff = {
		ankh = "mender", lotus = "mender", sistrum = "chanter", isis = "reaper", -- Egypt (4 heads)
		worldtree = "mender", antlers = "reaper", apple = "chanter", -- Norse
		asclepius = "mender", chalice = "reaper", laurel = "chanter", -- Greek
		gohei = "mender", shakujo = "reaper", suzu = "chanter", -- Japan
	},
}
GearStats.BY_PART = BY_PART

-- The type id of a (tower, kit, variant), or nil if the model isn't known.
function GearStats.typeOf(tower: string, kit: string, variant: string): string?
	if kit == "armour" then
		-- set A is the variant "base" (one type per tower); set B's variant id is its type
		local id = if variant == "base" then tower .. "_armour" else variant
		local t = TYPES[id]
		return if t and t.kit == "armour" then id else nil
	end
	local map = BY_PART[kit]
	if not map then
		return nil
	end
	local head = string.match(variant, "^([%w]+)")
	return head and map[head] or nil
end

-- The stat changes of one item: { stat = amount } in the gain/cost convention above.
function GearStats.bonuses(typeId: string, rarity: string): { [string]: number }
	local t = TYPES[typeId]
	local mult = GearStats.RARITY[rarity]
	assert(t and mult, "unknown gear type or rarity")
	mult *= GearStats.BASE_SCALE
	local out = {}
	for stat, v in t.gain do
		out[stat] = (out[stat] or 0) + v * mult
	end
	if t.cost then
		for stat, v in t.cost do
			out[stat] = (out[stat] or 0) + v
		end
	end
	return out
end

-- Apply one item's bonuses to a Stats table (mutates it).
function GearStats.apply(s: any, bonus: { [string]: number })
	for stat, v in bonus do
		if stat == "armor" then
			s.armor += v
		elseif stat == "haste" then
			s.haste *= math.max(0, 1 - v) -- lower haste = shorter cooldowns (capped in Stats)
		else
			s[stat] *= 1 + v
		end
	end
end

local LABEL = {
	power = "Damage", speed = "Attack speed", reach = "Reach", stagger = "Guard break",
	armor = "Armour", maxHp = "Health", haste = "Cooldowns", ultCharge = "Ultimate charge",
	healPower = "Healing", cover = "Ally cover", reflect = "Reflect", parry = "Parry counter",
}
GearStats.LABEL = LABEL
local ORDER = { "power", "speed", "reach", "stagger", "healPower", "maxHp", "armor", "haste", "ultCharge", "cover", "reflect", "parry" }

-- Item card lines, e.g. Swift at Mythic: { "+45% Damage", "+80% Attack speed", "-5% Reach" }
-- (its speed bonus is clipped to the x1.8 cap).
function GearStats.describe(typeId: string, rarity: string): { string }
	local b = GearStats.bonuses(typeId, rarity)
	-- Show what the item can actually do: a bonus past a hard cap is clipped to it.
	local caps = GearStats.CAPS
	for stat, cap in caps do
		local v = b[stat]
		if v then
			b[stat] = if stat == "haste" then math.min(v, 1 - cap) else math.min(v, cap - 1)
		end
	end
	local lines = {}
	for _, stat in ORDER do
		local v = b[stat]
		if v and math.abs(v) > 1e-9 then
			local pct = math.floor(math.abs(v) * 100 + 0.5)
			if stat == "haste" then
				table.insert(lines, (if v > 0 then "-" else "+") .. pct .. "% " .. LABEL[stat])
			elseif stat == "armor" then
				-- armor is a flat cut to every hit, so say it the way a player feels it
				table.insert(lines, (if v > 0 then "-" else "+") .. pct .. "% Damage taken")
			else
				table.insert(lines, (if v > 0 then "+" else "-") .. pct .. "% " .. LABEL[stat])
			end
		end
	end
	return lines
end

return GearStats
