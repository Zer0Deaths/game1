--!strict
-- ChestLoot: once the hits have decided the rarity, which item is it?
--
-- An item id is "tower:kit:variant:rarity" (the live build's GearCatalog format), e.g.
-- "egypt:sword:khopesh-wings-lotus:epic". 144 variants x 5 rarities = 720 items.
--
--  1. Role bias: ROLE_BIAS of drops come from the opener's own role (their weapon kit
--     or armour, which every role wears). The rest come from everything.
--  2. No repeats from Legendary up: the pick skips items the player already owns at that
--     rarity, as long as the pool still has one they don't. Only once every Legendary in
--     the pool is owned can a Legendary repeat (and pay Shards).
--  3. Common to Epic can repeat; ChestService turns a repeat into Shards.

local ChestConfig = require(script.Parent.ChestConfig)
local Combat = game:GetService("ReplicatedStorage"):WaitForChild("Combat")
local GearManifest = require(Combat:WaitForChild("GearManifest")) :: any
local GearStats = require(Combat:WaitForChild("GearStats"))

local ChestLoot = {}

ChestLoot.KITS = { "sword", "shield", "mage_staff", "healer_staff", "armour" }
ChestLoot.TOWERS = { "egypt", "norse", "greek", "japan" }
ChestLoot.NOUN = { sword = "Sword", shield = "Shield", mage_staff = "Staff", healer_staff = "Staff", armour = "Armour" } :: { [string]: string }
ChestLoot.KIT_ROLE = { sword = "Warrior", shield = "Shield", mage_staff = "Mage", healer_staff = "Healer" } :: { [string]: string }

export type Base = { tower: string, kit: string, variant: string }

-- Every (tower, kit, variant), sorted so a seeded roll is repeatable.
local BASES: { Base } = {}
for _, tower in ChestLoot.TOWERS do
	local t = GearManifest.towers[tower]
	if t then
		for _, kit in ChestLoot.KITS do
			local k = t.kits[kit]
			if k then
				local names = {}
				for v in k.variants do
					table.insert(names, v)
				end
				table.sort(names)
				for _, v in names do
					table.insert(BASES, { tower = tower, kit = kit, variant = v })
				end
			end
		end
	end
end
ChestLoot.BASES = BASES

function ChestLoot.id(b: Base, rarity: string): string
	return `{b.tower}:{b.kit}:{b.variant}:{rarity}`
end

function ChestLoot.parse(id: string): (Base?, string?)
	local tower, kit, variant, rarity = string.match(id, "^(%w+):([%w_]+):([%w%-]+):(%w+)$")
	if not (tower and kit and variant and rarity) or not ChestConfig.RANK[rarity] then
		return nil, nil
	end
	local t = GearManifest.towers[tower]
	if not t or not t.kits[kit] or not t.kits[kit].variants[variant] then
		return nil, nil
	end
	return { tower = tower, kit = kit, variant = variant }, rarity
end

-- Does this base belong to the role's pool? Armour fits every role.
local function forRole(b: Base, role: string?): boolean
	return role == nil or b.kit == "armour" or ChestLoot.KIT_ROLE[b.kit] == role
end

-- Picks the item. `owned` is the player's gear set (id -> 1).
-- Returns the id and whether the player already owned it.
-- `ownRole` forces the pool to the opener's weapons and all armour (the first chest).
function ChestLoot.pick(rarity: string, role: string?, owned: { [string]: any }, rng: () -> number, ownRole: boolean?): (string, boolean)
	local useRole = role ~= nil and (ownRole == true or rng() < ChestConfig.ROLE_BIAS)
	local pool: { Base } = {}
	for _, b in BASES do
		if not useRole or forRole(b, role) then
			table.insert(pool, b)
		end
	end
	if ChestConfig.RANK[rarity] >= ChestConfig.RANK[ChestConfig.NO_REPEAT_FROM] then
		local fresh: { Base } = {}
		for _, b in pool do
			if not owned[ChestLoot.id(b, rarity)] then
				table.insert(fresh, b)
			end
		end
		if #fresh > 0 then
			pool = fresh
		end
	end
	local b = pool[math.floor(rng() * #pool) + 1]
	local id = ChestLoot.id(b, rarity)
	return id, owned[id] ~= nil
end

-- One line for the reveal card: the item's type and what it's good at (from GearStats).
function ChestLoot.describe(id: string): { name: string, type: string?, lines: { string } }?
	local b, rarity = ChestLoot.parse(id)
	if not b or not rarity then
		return nil
	end
	local typeId = GearStats.typeOf(b.tower, b.kit, b.variant)
	local t = typeId and GearStats.TYPES[typeId]
	return {
		name = if t then `{t.name} {ChestLoot.NOUN[b.kit]}` else b.variant,
		type = typeId,
		lines = if typeId then GearStats.describe(typeId, rarity) else {},
	}
end

return ChestLoot
