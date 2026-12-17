--!strict
-- ChestConfig: every number the reward chests use. ASCENSION, roadmap item 4.
--
-- HOW A CHEST OPENS (Jason, 16 Dec): a chest arrives at its starting rarity with five
-- seals on it. The player hits it five times; each hit breaks a seal, and each hit MAY
-- raise the chest one rarity (Common > Rare > Epic > Legendary > Mythic). Nobody can tell
-- which hit will do it: every hit at the same rarity has the same chance, and the server
-- decided the whole sequence when the chest was opened, so tap timing changes nothing.
--
-- THE RULE (Jason, 15 Dec): chests hold real power gear, so chests, keys, Marks and
-- Shards are EARNED ONLY. Nothing here may have a Robux price or come from anything
-- Robux buys. ChestConfig.validate() refuses a config that breaks this, and the
-- player-facing odds come straight from these tables (ChestOdds.display).
--
-- All odds below are tuning numbers, open to Jason's veto. docs/CHESTS.md has the why.

local ChestConfig = {}

ChestConfig.RARITIES = { "common", "rare", "epic", "legendary", "mythic" }
ChestConfig.RANK = { common = 1, rare = 2, epic = 3, legendary = 4, mythic = 5 } :: { [string]: number }
ChestConfig.HITS = 5 -- hits per chest, always

-- Where a chest may come from. Every source is something you do in the game.
-- validate() refuses any other source, so a "robux" or "pass" source can't slip in.
ChestConfig.EARNED_SOURCES = {
	marks = true, -- bought with Marks earned on floors and gods
	godKey = true, -- a Gilded key: a chance on every god kill (ChestRewards)
	cursedGod = true, -- a Cursed god kill drops one directly
	mythicKey = true, -- a very rare drop from god kills (ChestRewards)
}

export type Chest = {
	id: string,
	name: string,
	start: string, -- rarity the chest arrives at
	floor: string?, -- the chest is promised at least this (the sequence is drawn with that promise)
	-- Chance that one hit raises the chest one step, by the rarity it is at when hit.
	-- The top rarity has no entry: Mythic can't go higher.
	upgrade: { [string]: number },
	-- Cursed Divine chests: each Curse level above 1 adds this to the Legendary -> Mythic chance.
	curseMythicStep: number?,
	sources: { { kind: string, cost: number?, label: string } },
}

ChestConfig.chests = {
	{
		-- The everyday chest. Starts Common; every hit has a 1 in 10 chance to wake it up,
		-- and once it's moving it climbs a little more readily (Rare 15%), so a hot chest
		-- feels hot. Final odds match the GDD's Temple chest (60/28/10/2/0.1).
		id = "wayfarer",
		name = "Wayfarer Chest",
		start = "common",
		upgrade = { common = 0.10, rare = 0.15, epic = 0.15, legendary = 0.10 },
		sources = { { kind = "marks", cost = 500, label = "500 Marks" } },
	},
	{
		-- The god chest. Starts Rare, so never a Common. Mostly from Gilded keys (a chance
		-- on each god kill, better in harder towers); Marks can buy one, but dearly, so a
		-- better chest stays a grind (Jason, 16 Dec: 1 to 2 better chests an hour).
		id = "gilded",
		name = "Gilded Chest",
		start = "rare",
		upgrade = { rare = 0.13, epic = 0.14, legendary = 0.10 },
		sources = {
			{ kind = "godKey", cost = 1, label = "1 Gilded key" },
			{ kind = "marks", cost = 4000, label = "4,000 Marks" },
		},
	},
	{
		-- Cursed gods only. Starts Epic and is promised at least one upgrade, so it always
		-- ends Legendary or Mythic, but which hit delivers it is still hidden.
		id = "divine",
		name = "Divine Chest",
		start = "epic",
		floor = "legendary",
		upgrade = { epic = 0.20, legendary = 0.03 },
		curseMythicStep = 0.01,
		sources = { { kind = "cursedGod", label = "Defeat a Cursed god" } },
	},
	{
		-- Key only (Jason, 16 Dec). Mythic keys are a rare god-kill drop (ChestRewards). It
		-- starts Epic, is promised Legendary, and has the best Mythic odds in the game.
		id = "mythic",
		name = "Mythic Chest",
		start = "epic",
		floor = "legendary",
		upgrade = { epic = 0.35, legendary = 0.15 },
		sources = { { kind = "mythicKey", cost = 1, label = "1 Mythic key" } },
	},
} :: { Chest }

-- PITY. Counted per player across every chest. Each open adds 1; reaching the rarity resets it.
-- When the counter would reach the limit, that chest is promised the rarity: its hits are
-- drawn with that promise (ChestOdds.sequence), so the reveal still plays out over hidden hits.
ChestConfig.PITY = {
	legendary = 40, -- the GDD's number: a Legendary or better within 40 chests
	mythic = 150, -- a Mythic within 150 chests, see docs/CHESTS.md for the hours this means
}

-- A player's very first chest is promised at least FIRST_CHEST and never goes past
-- FIRST_CHEST_MAX (Jason, 17 Dec: "the first chest should be rare-epic"), so the first
-- reveal climbs but gear doesn't carry a new player past learning the first gods. The item
-- can be any weapon for the opener's role or any armour, from any tower. nil turns it off.
-- The cap only applies to chests that start below it (Wayfarer, Gilded).
ChestConfig.FIRST_CHEST = "rare" :: string?
ChestConfig.FIRST_CHEST_MAX = "epic" :: string?

-- DUPLICATES. An item is tower:kit:variant:rarity (720 in all).
--  * Legendary and Mythic never repeat while you're missing any item of that rarity in the
--    pool the roll picked from: the picker skips what you own.
--  * Common to Epic can repeat; a repeat becomes Shards, and the Shard Shop sells the
--    exact item you pick. Numbers kept from the live build's Catalog.
ChestConfig.NO_REPEAT_FROM = "legendary"
ChestConfig.SHARDS_FOR_DUPLICATE = { common = 5, rare = 15, epic = 40, legendary = 120, mythic = 300 } :: { [string]: number }
ChestConfig.SHARD_PRICE = { common = 30, rare = 90, epic = 240, legendary = 720, mythic = 1800 } :: { [string]: number }

-- Half of all drops are the opening player's own role (or armour), so a Healer isn't
-- buried in swords. Same knob as the live build's GearCatalog.ROLE_BIAS.
ChestConfig.ROLE_BIAS = 0.5

function ChestConfig.chest(id: string): Chest?
	for _, c in ChestConfig.chests do
		if c.id == id then
			return c
		end
	end
	return nil
end

-- Returns a list of problems; empty means the config obeys the rules.
function ChestConfig.validate(): { string }
	local problems = {}
	local seen = {}
	for _, c in ChestConfig.chests do
		if seen[c.id] then
			table.insert(problems, `duplicate chest id {c.id}`)
		end
		seen[c.id] = true
		local start = ChestConfig.RANK[c.start]
		if not start then
			table.insert(problems, `{c.id}: unknown start rarity {c.start}`)
			continue
		end
		if c.floor and not ChestConfig.RANK[c.floor] then
			table.insert(problems, `{c.id}: unknown floor rarity {c.floor}`)
		end
		for rarity, p in c.upgrade do
			local r = ChestConfig.RANK[rarity]
			if not r or r >= 5 then
				table.insert(problems, `{c.id}: no upgrade from {rarity}`)
			elseif r < start then
				table.insert(problems, `{c.id}: upgrade from {rarity} is below its start`)
			end
			if type(p) ~= "number" or p < 0 or p >= 1 then
				table.insert(problems, `{c.id}: upgrade chance from {rarity} must be in [0, 1)`)
			end
		end
		if c.floor and ChestConfig.RANK[c.floor] then
			-- the promise must be reachable in HITS hits
			local need = ChestConfig.RANK[c.floor] - start
			if need > ChestConfig.HITS then
				table.insert(problems, `{c.id}: floor {c.floor} can't be reached in {ChestConfig.HITS} hits`)
			end
			for r = start, ChestConfig.RANK[c.floor] - 1 do
				if (c.upgrade[ChestConfig.RARITIES[r]] or 0) <= 0 then
					table.insert(problems, `{c.id}: floor {c.floor} needs an upgrade chance from {ChestConfig.RARITIES[r]}`)
				end
			end
		end
		-- pity must always be able to deliver Mythic, so every step from the start up needs a chance
		for r = start, 4 do
			if (c.upgrade[ChestConfig.RARITIES[r]] or 0) <= 0 then
				table.insert(problems, `{c.id}: needs an upgrade chance from {ChestConfig.RARITIES[r]} (pity has to reach Mythic)`)
			end
		end
		if #c.sources == 0 then
			table.insert(problems, `{c.id}: no way to earn it`)
		end
		for _, s in c.sources do
			if not ChestConfig.EARNED_SOURCES[s.kind] then
				table.insert(problems, `{c.id}: source '{s.kind}' is not an earned source (chests are earned only)`)
			end
		end
		local raw = c :: any
		if raw.robux or raw.productId or raw.gamePassId then
			table.insert(problems, `{c.id} has a Robux price: chests are earned only`)
		end
	end
	return problems
end

return ChestConfig
