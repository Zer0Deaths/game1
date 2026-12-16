-- Reward chest long-run sim (roadmap item 4). From the repo root:
--   lune run sandbox/ascension_combat/tests/chests.sim.luau
-- Prints the odds every chest card shows, then plays thousands of players through
-- the live build's earn rates to see how long a Legendary and a Mythic really take.
--
-- Earn model (the live Convergence build, init.server.luau reward()):
--   a run is 9 floors + a god, about 35 minutes; each floor pays 10-20 Marks x tier,
--   the god 150 / 300 / 500 Marks and one god key. Tier 1 for the first 3 hours,
--   tier 2 to 10 hours, tier 3 after. From 15 hours, 1 run in 3 is Cursed (curse 1-3)
--   and drops a Divine chest. These are assumptions until real play data exists.

local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local ChestConfig = H.require(ROOT .. "/shared/Chests/ChestConfig.luau")
local ChestOdds = H.require(ROOT .. "/shared/Chests/ChestOdds.luau")
local ChestService = H.require(ROOT .. "/server/Chests/ChestService.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")

math.randomseed(16122026)
local rng = function()
	return math.random()
end
local RANK = ChestConfig.RANK

print("WHAT THE CHEST CARDS SHOW")
for _, c in ChestConfig.chests do
	for _, curse in (if c.curseMythicStep then { 1, 3, 5 } else { 1 }) :: { number } do
		local card = ChestOdds.display(c, curse)
		local odds, hit = {}, {}
		for _, row in card.odds do
			table.insert(odds, `{row.rarity} {row.text}`)
		end
		for _, row in card.perHit do
			table.insert(hit, `{row.rarity}->next {row.text}`)
		end
		local tag = if c.curseMythicStep then ` (Curse {curse})` else ""
		print(`  {c.name}{tag}: starts {c.start}`)
		print(`     final:   {table.concat(odds, " | ")}`)
		print(`     per hit: {table.concat(hit, " | ")}`)
	end
end

local RUN_MIN = 35
local HOURS = 80
local PLAYERS = tonumber((process and process.env and process.env.PLAYERS) or "") or 2000

local function sorted(t)
	table.sort(t)
	return t
end
local function q(t, f)
	if #t == 0 then
		return "never"
	end
	local v = t[math.max(1, math.ceil(#t * f))]
	return if v == math.huge then `>{HOURS}h` else string.format("%.1fh", v)
end

local function play(strategy: string, role: string)
	local d = { Marks = 0, Keys = 0, DivineChests = 0, DivineCurses = {}, Shards = 0, Inventory = { gear = {}, slots = {} } }
	local firstLeg, firstMyth, firstRoleLeg = math.huge, math.huge, math.huge
	local legs, pityLegs, chests, opened = 0, 0, 0, {}
	local minutes = 0
	local function open(id, pay)
		local o = ChestService.open(d, role, id, pay, rng)
		assert(o.ok, o.reason)
		local res = ChestService.skip(d)
		chests += 1
		opened[id] = (opened[id] or 0) + 1
		local h = minutes / 60
		if RANK[res.rarity] >= RANK.legendary then
			legs += 1
			if res.pity then
				pityLegs += 1
			end
			firstLeg = math.min(firstLeg, h)
			local b = ChestLoot.parse(res.item)
			if b.kit ~= "armour" and ChestLoot.KIT_ROLE[b.kit] == role then
				firstRoleLeg = math.min(firstRoleLeg, h)
			end
		end
		if res.rarity == "mythic" then
			firstMyth = math.min(firstMyth, h)
		end
	end
	while minutes < HOURS * 60 do
		minutes += RUN_MIN
		local h = minutes / 60
		local tier = if h <= 3 then 1 elseif h <= 10 then 2 else 3
		for _ = 1, 9 do
			d.Marks += math.random(10, 20) * tier
		end
		d.Marks += ({ 150, 300, 500 })[tier]
		d.Keys += 1
		if h > 15 and math.random() < 1 / 3 then
			d.DivineChests += 1
			table.insert(d.DivineCurses, math.random(1, 3))
		end
		while d.Keys > 0 do
			open("gilded", "godKey")
		end
		while d.DivineChests > 0 do
			open("divine")
		end
		if strategy == "saver" then
			while d.Marks >= 1500 do
				open("gilded", "marks")
			end
		else
			while d.Marks >= 500 do
				open("wayfarer")
			end
		end
	end
	return {
		firstLeg = firstLeg,
		firstMyth = firstMyth,
		firstRoleLeg = firstRoleLeg,
		legs = legs,
		pityLegs = pityLegs,
		chests = chests,
		shards = d.Shards,
		opened = opened,
	}
end

for _, strategy in { "spender", "saver" } do
	local fl, fm, fr = {}, {}, {}
	local legs, pity, chests, shards = 0, 0, 0, 0
	local mix = {}
	for i = 1, PLAYERS do
		local role = ({ "Warrior", "Shield", "Mage", "Healer" })[(i % 4) + 1]
		local r = play(strategy, role)
		table.insert(fl, r.firstLeg)
		table.insert(fm, r.firstMyth)
		table.insert(fr, r.firstRoleLeg)
		legs += r.legs
		pity += r.pityLegs
		chests += r.chests
		shards += r.shards
		for k, v in r.opened do
			mix[k] = (mix[k] or 0) + v
		end
	end
	sorted(fl)
	sorted(fm)
	sorted(fr)
	local per = PLAYERS * HOURS
	print(`\nPLAYER WHO {if strategy == "saver" then "SAVES Marks for Gilded chests" else "SPENDS Marks on Wayfarer chests"} ({PLAYERS} players, {HOURS}h each)`)
	print(string.format("  chests per hour %.2f  (wayfarer %.2f, gilded %.2f, divine %.2f)", chests / per, (mix.wayfarer or 0) / per, (mix.gilded or 0) / per, (mix.divine or 0) / per))
	print(`  first Legendary (any):            median {q(fl, 0.5)}, unluckiest 10% {q(fl, 0.9)}, worst {q(fl, 1)}`)
	print(`  first Legendary weapon for role:  median {q(fr, 0.5)}, unluckiest 10% {q(fr, 0.9)}`)
	print(`  first Mythic:                     median {q(fm, 0.5)}, unluckiest 10% {q(fm, 0.9)}, worst {q(fm, 1)}`)
	print(string.format("  Legendary+ per 10 hours %.1f, of which %.0f%% came from pity", legs / per * 10, pity / math.max(1, legs) * 100))
	print(string.format("  Shards from repeats per hour %.0f (a Legendary costs %d in the Shard Shop)", shards / per, ChestConfig.SHARD_PRICE.legendary))
end
