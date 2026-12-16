-- Writes the chest numbers and every item's card lines to JSON for the reveal mock
-- (docs/chest_reveal_mock.html reads them inlined). From the repo root:
--   lune run sandbox/ascension_combat/tools/export_chest_data.luau > /tmp/chest_data.json
local H = require("../tests/harness")
local serde = require("@lune/serde")
local ROOT = "sandbox/ascension_combat/src"
local ChestConfig = H.require(ROOT .. "/shared/Chests/ChestConfig.luau")
local ChestOdds = H.require(ROOT .. "/shared/Chests/ChestOdds.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")

local chests = {}
for _, c in ChestConfig.chests do
	local curses = {}
	for curse = 1, (if c.curseMythicStep then 5 else 1) do
		curses[curse] = { chances = ChestOdds.chances(c, curse), card = ChestOdds.display(c, curse) }
	end
	table.insert(chests, { id = c.id, name = c.name, start = c.start, floor = c.floor, sources = c.sources, curses = curses })
end
local items = {}
for _, b in ChestLoot.BASES do
	local d = ChestLoot.describe(ChestLoot.id(b, "common"))
	local lines = {}
	for _, r in ChestConfig.RARITIES do
		lines[r] = (ChestLoot.describe(ChestLoot.id(b, r)) :: any).lines
	end
	table.insert(items, { tower = b.tower, kit = b.kit, variant = b.variant, name = d.name, lines = lines })
end
print(serde.encode("json", {
	rarities = ChestConfig.RARITIES,
	hits = ChestConfig.HITS,
	pity = ChestConfig.PITY,
	first = ChestConfig.FIRST_CHEST,
	roleBias = ChestConfig.ROLE_BIAS,
	shards = ChestConfig.SHARDS_FOR_DUPLICATE,
	chests = chests,
	items = items,
}))
