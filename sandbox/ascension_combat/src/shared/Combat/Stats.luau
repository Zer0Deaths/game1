--!strict
-- Stats: role base stats, level scaling and the GEAR HOOK. ASCENSION COMBAT CORE.
--
-- Combat only ever reads a Stats table. Where the numbers come from (role, level,
-- equipped gear, later Relics and Blessings) is decided here, so roadmap item 4
-- (armour and weapon stats) only has to edit this file and the GEAR table below.
--
-- Gear item ids are the UI sandbox's format (PR 67): "tower:kit:variant:rarity",
-- e.g. "norse:sword:longsword-knot-hammer:legendary". They are checked against the
-- gear kit's GearManifest (PR 66), so a made-up item gives nothing.
--
-- The numbers are PLACEHOLDERS with the right shape:
--   * rarity steps are small (+6% each), so a Mythic is +24% over a Common, not 3x;
--   * the home mythology adds +8% to the role's main stat (GearManifest.affinityBonus),
--     kept small so mixing towers for looks stays viable (vault: Monetisation and Fairness).

local Moves = require(script.Parent.Moves)
local GearManifest = require(script.Parent.GearManifest) :: any

local Stats = {}

export type Stats = {
	maxHp: number,
	power: number, -- multiplies every base damage number
	armor: number, -- fraction of incoming damage removed (capped)
	healPower: number, -- multiplies every heal
	ultCharge: number, -- multiplies ultimate charge gained
	haste: number, -- multiplies cooldowns (lower is faster)
}

Stats.ARMOR_CAP = 0.6

local BASE: { [string]: Stats } = {
	Warrior = { maxHp = 1000, power = 1.0, armor = 0.15, healPower = 1, ultCharge = 1, haste = 1 },
	Mage = { maxHp = 750, power = 1.1, armor = 0.05, healPower = 1, ultCharge = 1, haste = 1 },
	Shield = { maxHp = 1300, power = 0.85, armor = 0.3, healPower = 1, ultCharge = 1, haste = 1 },
	Healer = { maxHp = 850, power = 0.9, armor = 0.1, healPower = 1, ultCharge = 1, haste = 1 },
}
Stats.BASE = BASE

-- Enemies are built from the same table shape.
function Stats.enemy(maxHp: number, power: number?, armor: number?): Stats
	return { maxHp = maxHp, power = power or 1, armor = armor or 0, healPower = 1, ultCharge = 1, haste = 1 }
end

Stats.PER_LEVEL = 0.03 -- +3% health and power per role level (tune with item 4)
Stats.MAX_LEVEL = 50

local RARITY_STEP: { [string]: number } = { common = 0, rare = 1, epic = 2, legendary = 3, mythic = 4 }
Stats.RARITY_STEP = RARITY_STEP

local KIT_ROLE: { [string]: string } = { sword = "Warrior", shield = "Shield", mage_staff = "Mage", healer_staff = "Healer" }
Stats.KIT_ROLE = KIT_ROLE

-- What one rarity step of each kit adds. Placeholders for item 4.
local GEAR = {
	sword = { power = 0.06 },
	shield = { armor = 0.02, power = 0.03 },
	mage_staff = { power = 0.06 },
	healer_staff = { healPower = 0.06, power = 0.03 },
	armour = { maxHp = 0.06, armor = 0.01 },
}
Stats.GEAR = GEAR

export type Item = { id: string, tower: string, kit: string, variant: string, rarity: string }

function Stats.parseItem(id: string): (Item?, string?)
	local tower, kit, variant, rarity = string.match(id, "^(%w+):([%w_]+):([%w%-]+):(%w+)$")
	if not (tower and kit and variant and rarity) then
		return nil, "bad id"
	end
	local t = GearManifest.towers[tower]
	if not t then
		return nil, "unknown tower"
	end
	local k = t.kits[kit]
	if not k or not k.variants[variant] then
		return nil, "not in the gear manifest"
	end
	if RARITY_STEP[rarity] == nil then
		return nil, "unknown rarity"
	end
	return { id = id, tower = tower, kit = kit, variant = variant, rarity = rarity }, nil
end

local function isHome(role: string, tower: string): boolean
	return GearManifest.affinity[tower] == string.lower(role)
end
Stats.isHome = isHome

export type Loadout = { weapon: string?, armour: string? }

-- Final stats for a player. Returns the stats and a list of ignored items with reasons.
function Stats.compute(role: string, level: number, loadout: Loadout?): (Stats, { string })
	local base = BASE[role]
	assert(base, "unknown role " .. tostring(role))
	local s: Stats = table.clone(base)
	local lv = math.clamp(math.floor(level), 1, Stats.MAX_LEVEL)
	local grow = 1 + Stats.PER_LEVEL * (lv - 1)
	s.maxHp *= grow
	s.power *= grow

	local ignored = {}
	local main = Moves.kits[role].mainStat
	local function apply(id: string?, slot: string)
		if not id then
			return
		end
		local item, why = Stats.parseItem(id)
		if not item then
			table.insert(ignored, `{id}: {why}`)
			return
		end
		local isArmour = item.kit == "armour"
		if slot == "armour" and not isArmour or slot == "weapon" and isArmour then
			table.insert(ignored, `{id}: wrong slot`)
			return
		end
		if not isArmour and KIT_ROLE[item.kit] ~= role then
			table.insert(ignored, `{id}: a {KIT_ROLE[item.kit]} weapon`)
			return
		end
		local steps = RARITY_STEP[item.rarity]
		local add = (GEAR :: any)[item.kit] :: { [string]: number }
		-- every item gives one base step even at Common, so equipping anything helps
		for stat, per in add do
			local amount = per * (1 + steps)
			if stat == "armor" then
				(s :: any)[stat] += amount
			else
				(s :: any)[stat] *= 1 + amount
			end
		end
		-- the home mythology's weapon raises the role's main stat by the affinity bonus
		if not isArmour and isHome(role, item.tower) then
			(s :: any)[main] *= 1 + GearManifest.affinityBonus
		end
	end
	if loadout then
		apply(loadout.weapon, "weapon")
		apply(loadout.armour, "armour")
	end
	s.armor = math.min(s.armor, Stats.ARMOR_CAP)
	s.maxHp = math.floor(s.maxHp + 0.5)
	return s, ignored
end

return Stats
