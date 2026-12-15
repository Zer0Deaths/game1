--!strict
-- GearCatalog: turns the gear kit's manifest (PR 66) into items the UI can list.
-- ASCENSION UI SANDBOX.
--
-- GearManifest.luau here is a straight copy of sandbox/ascension_gear/src/GearManifest.luau.
-- When the gear kit merges, point this require at that file instead.
--
-- An item id is "tower:kit:variant:rarity", e.g. "egypt:sword:khopesh-wings-lotus:epic".
-- Power numbers are PLACEHOLDERS until the stat system exists. Only the shape of
-- the system is real: rarity sets the base, and gear from a mythology's home role
-- gets the manifest's affinity bonus (+8%).

local GearManifest = require(script.Parent.GearManifest) :: any

local GearCatalog = {}

GearCatalog.KITS = { "sword", "shield", "mage_staff", "healer_staff", "armour" }
GearCatalog.kitRole = ({
	sword = "Warrior",
	shield = "Shield",
	mage_staff = "Mage",
	healer_staff = "Healer",
	armour = nil, -- any role
} :: any) :: { [string]: string? }
GearCatalog.kitName = {
	sword = "Sword",
	shield = "Shield",
	mage_staff = "Mage staff",
	healer_staff = "Healer staff",
	armour = "Armour",
}
GearCatalog.slotOf = {
	sword = "weapon",
	shield = "weapon",
	mage_staff = "weapon",
	healer_staff = "weapon",
	armour = "armour",
}

local BASE_POWER: { [string]: number } = { common = 100, rare = 130, epic = 165, legendary = 205, mythic = 250 }
local ADJECTIVE: { [string]: string } = { egypt = "Egyptian", norse = "Norse", greek = "Greek", japan = "Japanese" }
local NOUN: { [string]: string } = { sword = "Blade", shield = "Shield", mage_staff = "Staff", healer_staff = "Staff" }

export type Item = {
	id: string,
	tower: string,
	kit: string,
	variant: string,
	rarity: string,
	name: string,
	detail: string,
	role: string?, -- nil for armour
	slot: string,
	power: number,
	home: boolean, -- this mythology's affinity role matches the kit's role
}

local function cap(s: string): string
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

local function pretty(variant: string): string
	local words = {}
	for w in string.gmatch(variant, "[^%-]+") do
		table.insert(words, cap(w))
	end
	return table.concat(words, " / ")
end

function GearCatalog.parse(id: string): Item?
	local tower, kit, variant, rarity = string.match(id, "^(%w+):([%w_]+):([%w%-]+):(%w+)$")
	if not (tower and kit and variant and rarity) then
		return nil
	end
	local t = GearManifest.towers[tower]
	if not t or not t.kits[kit] or not t.kits[kit].variants[variant] or not BASE_POWER[rarity] then
		return nil
	end
	local role = GearCatalog.kitRole[kit]
	local home = role ~= nil and GearManifest.affinity[tower] == string.lower(role)
	local first = string.match(variant, "^[^%-]+") or variant
	local name = if kit == "armour"
		then `{ADJECTIVE[tower]} Armour`
		else `{cap(first)} {NOUN[kit]}`
	local power = BASE_POWER[rarity]
	if home then
		power = math.floor(power * (1 + GearManifest.affinityBonus) + 0.5)
	end
	return {
		id = id,
		tower = tower,
		kit = kit,
		variant = variant,
		rarity = rarity,
		name = name,
		detail = `{ADJECTIVE[tower]} {GearCatalog.kitName[kit]} · {pretty(variant)}`,
		role = role,
		slot = GearCatalog.slotOf[kit],
		power = power,
		home = home,
	}
end

-- Every (tower, kit, variant) in the manifest, without rarity.
function GearCatalog.bases(): { { tower: string, kit: string, variant: string } }
	local out: { { tower: string, kit: string, variant: string } } = {}
	for _, tower in { "egypt", "norse", "greek", "japan" } do
		local t = GearManifest.towers[tower]
		if t then
			for _, kit in GearCatalog.KITS do
				local k = t.kits[kit]
				if k then
					local names = {}
					for v in k.variants do
						table.insert(names, v)
					end
					table.sort(names)
					for _, v in names do
						table.insert(out, { tower = tower, kit = kit, variant = v })
					end
				end
			end
		end
	end
	return out
end

-- Rolls one chest drop. `rng` is a Random, `odds` rarity -> chance.
-- With `role`, half of all drops are that role's weapon or armour, so a Healer
-- isn't buried in swords. (Tuning knob, not a decision yet.)
GearCatalog.ROLE_BIAS = 0.5
function GearCatalog.roll(rng: Random, odds: { [string]: number }, role: string?): string
	local r = rng:NextNumber()
	local rarity = "common"
	local acc = 0
	for _, key in { "common", "rare", "epic", "legendary", "mythic" } do
		acc += odds[key] or 0
		if r < acc then
			rarity = key
			break
		end
		rarity = key
	end
	local bases = GearCatalog.bases()
	if role and rng:NextNumber() < GearCatalog.ROLE_BIAS then
		local mine: { any } = {}
		for _, b in bases do
			local kr = GearCatalog.kitRole[b.kit]
			if kr == role or kr == nil then
				table.insert(mine, b)
			end
		end
		if #mine > 0 then
			bases = mine
		end
	end
	local b = bases[rng:NextInteger(1, #bases)]
	return `{b.tower}:{b.kit}:{b.variant}:{rarity}`
end

return GearCatalog
