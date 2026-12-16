--!strict
-- Collection: owned-set tracking for the save. A "set" is every variant of one kit from
-- one tower at one rarity, e.g. all Egypt swords at Legendary ("egypt:sword:legendary").
-- d.Sets[set] = os.time() when the player first completed it. It only ever grows, so a
-- set stays completed for rankings and titles even if gear is ever removed.
--
-- Call Collection.refresh(d, now) after the Bag changes (chest open, Shard buy). It's
-- cheap: it only looks at the sets the new items belong to unless `full` is true.

local Chests = game:GetService("ReplicatedStorage"):WaitForChild("Chests")
local ChestLoot = require(Chests:WaitForChild("ChestLoot"))
local ChestConfig = require(Chests:WaitForChild("ChestConfig"))

local Collection = {}

-- "tower:kit" -> list of variants
local VARIANTS: { [string]: { string } } = {}
for _, b in ChestLoot.BASES do
	local k = b.tower .. ":" .. b.kit
	VARIANTS[k] = VARIANTS[k] or {}
	table.insert(VARIANTS[k], b.variant)
end

local RARITIES: { string } = {}
for name in ChestConfig.RANK do
	table.insert(RARITIES, name)
end
table.sort(RARITIES, function(a, b)
	return ChestConfig.RANK[a] < ChestConfig.RANK[b]
end)

function Collection.setOf(itemId: string): string?
	local b, rarity = ChestLoot.parse(itemId)
	if not b or not rarity then
		return nil
	end
	return `{b.tower}:{b.kit}:{rarity}`
end

-- How many of a set the player owns, and its size.
function Collection.progress(d: any, set: string): (number, number)
	local tower, kit, rarity = string.match(set, "^(%w+):([%w_]+):(%w+)$")
	if not (tower and kit and rarity) then
		return 0, 0
	end
	local list = VARIANTS[tower .. ":" .. kit]
	if not list then
		return 0, 0
	end
	local gear = if type(d.Inventory) == "table" and type(d.Inventory.gear) == "table" then d.Inventory.gear else {}
	local owned = 0
	for _, v in list do
		if gear[`{tower}:{kit}:{v}:{rarity}`] then
			owned += 1
		end
	end
	return owned, #list
end

-- Marks newly completed sets. `items` limits the check to the sets those items are in;
-- nil checks every set. Returns the sets completed by this call.
function Collection.refresh(d: any, now: number, items: { string }?): { string }
	if type(d.Sets) ~= "table" then
		d.Sets = {}
	end
	local check: { [string]: boolean } = {}
	if items then
		for _, id in items do
			local s = Collection.setOf(id)
			if s then
				check[s] = true
			end
		end
	else
		for k in VARIANTS do
			for _, r in RARITIES do
				check[k .. ":" .. r] = true
			end
		end
	end
	local done = {}
	for set in check do
		if not d.Sets[set] then
			local owned, size = Collection.progress(d, set)
			if size > 0 and owned >= size then
				local sets = table.clone(d.Sets)
				sets[set] = now
				d.Sets = sets
				table.insert(done, set)
			end
		end
	end
	table.sort(done)
	return done
end

return Collection
