-- Reward chest long-run sim (roadmap item 4). From the repo root:
--   lune run sandbox/ascension_combat/tests/chests.sim.luau
-- Prints the odds every chest card shows, then plays thousands of players through
-- the live build's earn rates to see how long a Legendary and a Mythic really take.
--
-- Earn model: ChestRewards (the live build's Marks formula x the tower, key chances per
--   god kill). A run is 9 floors + a god, about 35 minutes, cycling the tower's three gods.
--   One run in four is Cursed (curse 1-3) once the player has played 5 hours.
--   Journey: Egypt to 10 h, Japan to 25 h, Norse to 45 h, Rome after. Assumptions until
--   real play data exists.

local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local ChestConfig = H.require(ROOT .. "/shared/Chests/ChestConfig.luau")
local ChestOdds = H.require(ROOT .. "/shared/Chests/ChestOdds.luau")
local ChestService = H.require(ROOT .. "/server/Chests/ChestService.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")
local ChestRewards = H.require(ROOT .. "/shared/Chests/ChestRewards.luau")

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
local PLAYERS = tonumber((process and process.env and process.env.PLAYERS) or "") or 2000
local int = function(a, b)
	return math.random(a, b)
end
local BETTER = { gilded = true, divine = true, mythic = true }

-- Plays `hours` of runs. `towerAt(h)` says which tower the player is climbing at hour h.
local function play(strategy: string, role: string, hours: number, towerAt: (number) -> string, cursedFrom: number)
	local d = { Marks = 0, Keys = 0, MythicKeys = 0, DivineChests = 0, DivineCurses = {}, Shards = 0, Inventory = { gear = {}, slots = {} } }
	local out = { firstLeg = math.huge, firstMyth = math.huge, firstRoleLeg = math.huge, legs = 0, myths = 0, pityLegs = 0, chests = 0, opened = {}, mythicKeys = 0 }
	local minutes, run = 0, 0
	local function open(id, pay)
		local o = ChestService.open(d, role, id, pay, rng)
		assert(o.ok, o.reason)
		local res = ChestService.skip(d)
		out.chests += 1
		out.opened[id] = (out.opened[id] or 0) + 1
		local h = minutes / 60
		if RANK[res.rarity] >= RANK.legendary then
			out.legs += 1
			if res.pity then
				out.pityLegs += 1
			end
			out.firstLeg = math.min(out.firstLeg, h)
			local b = ChestLoot.parse(res.item)
			if b.kit ~= "armour" and ChestLoot.KIT_ROLE[b.kit] == role then
				out.firstRoleLeg = math.min(out.firstRoleLeg, h)
			end
		end
		if res.rarity == "mythic" then
			out.myths += 1
			out.firstMyth = math.min(out.firstMyth, h)
		end
	end
	while minutes < hours * 60 do
		minutes += RUN_MIN
		run += 1
		local h = minutes / 60
		local tower = towerAt(h)
		local tier = (run - 1) % 3 + 1
		local curse = if h > cursedFrom and math.random() < 0.25 then math.random(1, 3) else 0
		for _ = 1, 9 do
			ChestRewards.grant(d, ChestRewards.clear(tower, tier, false, 0, rng, int))
		end
		local god = ChestRewards.clear(tower, tier, true, curse, rng, int)
		out.mythicKeys += god.mythicKeys
		ChestRewards.grant(d, god)
		while d.Keys > 0 do
			open("gilded", "godKey")
		end
		while d.DivineChests > 0 do
			open("divine")
		end
		while d.MythicKeys > 0 do
			open("mythic")
		end
		if strategy == "saver" then
			while d.Marks >= 4000 do
				open("gilded", "marks")
			end
		else
			while d.Marks >= 500 do
				open("wayfarer")
			end
		end
	end
	return out
end

local function sorted(t)
	table.sort(t)
	return t
end
local function q(t, f, cap)
	local v = t[math.max(1, math.ceil(#t * f))]
	return if v == math.huge then `>{cap}h` else string.format("%.1fh", v)
end
local ROLES = { "Warrior", "Shield", "Mage", "Healer" }

print("\nPER TOWER, settled in (40 h of play each, 1 run in 4 Cursed)")
print("  tower   | common/h | better/h (saver) | Mythic keys/10h | Legendary+/10h | Mythic items/10h")
for _, tower in ChestRewards.ORDER do
	local res = {}
	for _, strategy in { "spender", "saver" } do
		local n = PLAYERS // 4
		local acc = { w = 0, b = 0, k = 0, l = 0, m = 0 }
		for i = 1, n do
			local r = play(strategy, ROLES[i % 4 + 1], 40, function()
				return tower
			end, 0)
			acc.w += r.opened.wayfarer or 0
			for id, c in r.opened do
				if BETTER[id] then
					acc.b += c
				end
			end
			acc.k += r.mythicKeys
			acc.l += r.legs
			acc.m += r.myths
		end
		local per = n * 40
		res[strategy] = { w = acc.w / per, b = acc.b / per, k = acc.k / per * 10, l = acc.l / per * 10, m = acc.m / per * 10 }
	end
	local s, v = res.spender, res.saver
	print(string.format("  %-7s |   %.1f    |    %.2f (%.2f)    |      %.2f       |      %.1f       |      %.2f", ChestRewards.TOWERS[tower].name, s.w, s.b, v.b, s.k, s.l, s.m))
end

local HOURS = 80
local journey = function(h)
	return if h <= 10 then "egypt" elseif h <= 25 then "japan" elseif h <= 45 then "norse" else "rome"
end
for _, strategy in { "spender", "saver" } do
	local fl, fm, fr = {}, {}, {}
	local legs, pity = 0, 0
	for i = 1, PLAYERS do
		local r = play(strategy, ROLES[i % 4 + 1], HOURS, journey, 5)
		table.insert(fl, r.firstLeg)
		table.insert(fm, r.firstMyth)
		table.insert(fr, r.firstRoleLeg)
		legs += r.legs
		pity += r.pityLegs
	end
	sorted(fl)
	sorted(fm)
	sorted(fr)
	print(`\nNEW PLAYER JOURNEY, {if strategy == "saver" then "saves Marks for Gilded (4,000)" else "spends Marks on Wayfarers"} ({PLAYERS} players: Egypt to 10h, Japan to 25h, Norse to 45h, Rome)`)
	print(`  first Legendary (any):            median {q(fl, 0.5, HOURS)}, unluckiest 10% {q(fl, 0.9, HOURS)}`)
	print(`  first Legendary weapon for role:  median {q(fr, 0.5, HOURS)}, unluckiest 10% {q(fr, 0.9, HOURS)}`)
	print(`  first Mythic:                     median {q(fm, 0.5, HOURS)}, unluckiest 10% {q(fm, 0.9, HOURS)}, worst {q(fm, 1, HOURS)}`)
	print(string.format("  share of Legendary+ from pity: %.0f%%", pity / math.max(1, legs) * 100))
end
