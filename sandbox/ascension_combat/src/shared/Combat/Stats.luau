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
-- Gear numbers live in GearStats.luau (roadmap item 3): each item's TYPE (blade, shield
-- shape, staff head, armour tower) decides what it's good at, its RARITY scales that,
-- and the home mythology adds +5% to the role's main stat (GearStats.AFFINITY_BONUS),
-- kept small so mixing towers for looks stays viable (vault: Monetisation and Fairness).

local Moves = require(script.Parent.Moves)
local GearManifest = require(script.Parent.GearManifest) :: any
local GearStats = require(script.Parent.GearStats)

local Stats = {}

export type Stats = {
	maxHp: number,
	power: number, -- multiplies every base damage number
	armor: number, -- fraction of incoming damage removed (capped)
	healPower: number, -- multiplies every heal
	ultCharge: number, -- multiplies ultimate charge gained
	haste: number, -- multiplies cooldowns (lower is faster)
	speed: number, -- attack and heavy animation speed (higher is faster)
	reach: number, -- scales your attack hitboxes (and their visuals)
	stagger: number, -- multiplies stagger you deal
	cover: number, -- Shield: how far a raised shield covers allies
	reflect: number, -- Shield: perfect-block reflect damage
	parry: number, -- Warrior: parry counter damage
}

Stats.ARMOR_CAP = 0.6

local function make(maxHp: number, power: number, armor: number): Stats
	return { maxHp = maxHp, power = power, armor = armor, healPower = 1, ultCharge = 1, haste = 1,
		speed = 1, reach = 1, stagger = 1, cover = 1, reflect = 1, parry = 1 }
end

local BASE: { [string]: Stats } = {
	Warrior = make(1000, 1.1, 0.15), -- 1.0 -> 1.1: top one-target damage (vault: The Four Roles)
	Mage = make(750, 1.0, 0.05), -- was 1.1: a solo Mage won half its first tries on Sobek (gear sim)
	Shield = make(1300, 0.85, 0.3),
	Healer = make(850, 0.9, 0.1),
}
Stats.BASE = BASE

-- Enemies are built from the same table shape.
function Stats.enemy(maxHp: number, power: number?, armor: number?): Stats
	return make(maxHp, power or 1, armor or 0)
end

Stats.PER_LEVEL = 0.002 -- +0.2% health and power per role level: levels are a small edge, gear is the big one (16 Dec, vault: Levelling and Auras)
Stats.MAX_LEVEL = 50

local RARITY_STEP: { [string]: number } = { common = 0, rare = 1, epic = 2, legendary = 3, mythic = 4 }
Stats.RARITY_STEP = RARITY_STEP

local KIT_ROLE: { [string]: string } = { sword = "Warrior", shield = "Shield", mage_staff = "Mage", healer_staff = "Healer" }
Stats.KIT_ROLE = KIT_ROLE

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
		local typeId = GearStats.typeOf(item.tower, item.kit, item.variant)
		if not typeId then
			table.insert(ignored, `{id}: no gear type`)
			return
		end
		GearStats.apply(s, GearStats.bonuses(typeId, item.rarity))
		-- the home mythology's weapon raises the role's main stat by the affinity bonus
		if not isArmour and isHome(role, item.tower) then
			(s :: any)[main] *= 1 + GearStats.AFFINITY_BONUS
		end
	end
	if loadout then
		apply(loadout.weapon, "weapon")
		apply(loadout.armour, "armour")
	end
	s.armor = math.min(s.armor, Stats.ARMOR_CAP)
	local caps = GearStats.CAPS
	s.speed = math.min(s.speed, caps.speed)
	s.reach = math.min(s.reach, caps.reach)
	s.stagger = math.min(s.stagger, caps.stagger)
	s.cover = math.min(s.cover, caps.cover)
	s.haste = math.max(s.haste, caps.haste)
	s.maxHp = math.floor(s.maxHp + 0.5)
	return s, ignored
end

return Stats
