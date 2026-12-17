-- Reward chest rules (roadmap item 4), run headless from the repo root:
--   lune run sandbox/ascension_combat/tests/chests.test.luau
-- The long-run sim (hours to a Legendary / Mythic, Shard flow) is chests.sim.luau.

local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local ChestConfig = H.require(ROOT .. "/shared/Chests/ChestConfig.luau")
local ChestOdds = H.require(ROOT .. "/shared/Chests/ChestOdds.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")
local ChestService = H.require(ROOT .. "/server/Chests/ChestService.luau")
local ChestRewards = H.require(ROOT .. "/shared/Chests/ChestRewards.luau")
local GearStats = H.shared("GearStats")

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end
local function yes(c, msg: string?)
	if not c then
		error(msg or "expected true", 2)
	end
end
local function near(a: number, b: number, tol: number, msg: string)
	if math.abs(a - b) > tol then
		error(`{msg}: {a} vs {b} (tol {tol})`, 2)
	end
end

math.randomseed(20261216)
local rng = function()
	return math.random()
end
local RANK = ChestConfig.RANK

local function newProfile(extra: { [string]: any }?): any
	local d = { Marks = 0, Keys = 0, DivineChests = 0, Shards = 0, Inventory = { gear = {}, slots = {} } }
	for k, v in extra or {} do
		d[k] = v
	end
	return d
end

-- opens one chest and plays all five hits; returns the final answer
local function openAll(d: any, role: string?, id: string, pay: string?): any
	local o = ChestService.open(d, role, id, pay, rng)
	assert(o.ok, o.reason)
	local last
	for _ = 1, ChestConfig.HITS do
		last = ChestService.hit(d)
		assert(last.ok)
	end
	return last
end

print("chest config")

test("the shipped config passes validate()", function()
	local p = ChestConfig.validate()
	yes(#p == 0, table.concat(p, "; "))
end)

test("validate() refuses a Robux price, a bought source, or a chest pity can't finish", function()
	local saved = ChestConfig.chests
	local function try(chest): { string }
		ChestConfig.chests = { chest }
		local p = ChestConfig.validate()
		ChestConfig.chests = saved
		return p
	end
	local base = table.clone(ChestConfig.chest("wayfarer") :: any)
	local robux = table.clone(base)
	robux.robux = 99
	yes(#try(robux) > 0, "robux price accepted")
	local product = table.clone(base)
	product.productId = 123
	yes(#try(product) > 0, "productId accepted")
	local bought = table.clone(base)
	bought.sources = { { kind = "robux", cost = 99, label = "99 Robux" } }
	yes(#try(bought) > 0, "robux source accepted")
	local pass = table.clone(base)
	pass.sources = { { kind = "ascentPass", label = "Pass tier 10" } }
	yes(#try(pass) > 0, "pass source accepted")
	local dead = table.clone(base)
	dead.upgrade = { common = 0.1, rare = 0.1, epic = 0.1 } -- no way to Mythic
	yes(#try(dead) > 0, "chest that can't reach Mythic accepted")
	local sure = table.clone(base)
	sure.upgrade = { common = 1, rare = 0.1, epic = 0.1, legendary = 0.1 }
	yes(#try(sure) > 0, "a 100% hit accepted (then hits stop being a surprise)")
end)

print("odds")

test("final odds add up to 1 for every chest, curse and promise", function()
	for _, c in ChestConfig.chests do
		for curse = 1, 5 do
			for _, promise in { nil, "legendary", "mythic" } do
				local f = ChestOdds.final(c, promise, curse)
				local sum = 0
				for _, p in f do
					sum += p
				end
				near(sum, 1, 1e-9, `{c.id} c{curse} {promise}`)
			end
		end
	end
end)

test("the Wayfarer chest matches the GDD's shown odds (60 / 28 / 10 / ~2 / ~0.1)", function()
	local f = ChestOdds.final(ChestConfig.chest("wayfarer") :: any)
	near(f.common, 0.60, 0.02, "common")
	near(f.rare, 0.28, 0.02, "rare")
	near(f.epic, 0.10, 0.015, "epic")
	near(f.legendary, 0.019, 0.006, "legendary")
	yes(f.mythic > 0 and f.mythic < 0.002, "mythic " .. f.mythic)
end)

test("better chests are better: Gilded has no Common, Divine is always Legendary+", function()
	local g = ChestOdds.final(ChestConfig.chest("gilded") :: any)
	local dv = ChestOdds.final(ChestConfig.chest("divine") :: any)
	local w = ChestOdds.final(ChestConfig.chest("wayfarer") :: any)
	yes(g.common == 0)
	yes(dv.common == 0 and dv.rare == 0 and dv.epic == 0)
	yes(g.legendary > w.legendary * 4 and g.mythic > w.mythic * 10)
	yes(dv.mythic > g.mythic)
end)

test("higher Curses raise the Divine chest's Mythic chance", function()
	local dv = ChestConfig.chest("divine") :: any
	local last = 0
	for curse = 1, 5 do
		local m = ChestOdds.final(dv, nil, curse).mythic
		yes(m > last, `curse {curse}`)
		last = m
	end
end)

test("2.4 million drawn chests match the shown odds", function()
	for _, c in ChestConfig.chests do
		for _, promise in { nil, "legendary" } do
			local N = 400000
			local count = {}
			for _ = 1, N do
				local _, r = ChestOdds.sequence(c, rng, promise)
				count[r] = (count[r] or 0) + 1
			end
			for rarity, p in ChestOdds.final(c, promise) do
				local got = (count[rarity] or 0) / N
				local sd = math.sqrt(p * (1 - p) / N)
				near(got, p, 5 * sd + 1e-6, `{c.id} {promise} {rarity}`)
			end
		end
	end
end)

test("you can't tell which hit will upgrade: each hit at a rarity has the same chance", function()
	local c = ChestConfig.chest("wayfarer") :: any
	local p = ChestOdds.chances(c)
	-- per hit index: how often a hit at Common went up
	local tries, ups = table.create(5, 0), table.create(5, 0)
	for _ = 1, 300000 do
		local hits = ChestOdds.sequence(c, rng)
		local before = "common"
		for i, h in hits do
			if before == "common" then
				tries[i] += 1
				if h.up then
					ups[i] += 1
				end
			end
			before = h.rarity
		end
	end
	for i = 1, 5 do
		local rate = ups[i] / tries[i]
		local sd = math.sqrt(p[1] * (1 - p[1]) / tries[i])
		near(rate, p[1], 5 * sd, `hit {i}`)
	end
end)

test("a promised chest (Divine, pity) spreads its upgrades over all five hits", function()
	for _, case in { { "divine", nil }, { "wayfarer", "legendary" }, { "gilded", "mythic" } } do
		local c = ChestConfig.chest(case[1]) :: any
		local at = table.create(5, 0)
		local total = 0
		for _ = 1, 100000 do
			local hits, r = ChestOdds.sequence(c, rng, case[2])
			yes(RANK[r] >= RANK[case[2] or c.floor], "promise broken")
			for i, h in hits do
				if h.up then
					at[i] += 1
					total += 1
				end
			end
		end
		for i = 1, 5 do
			local share = at[i] / total
			yes(share > 0.08 and share < 0.4, `{case[1]} {case[2]}: hit {i} carries {share} of upgrades`)
		end
	end
end)

test("hits only ever go up one step, and the last hit's rarity is the result", function()
	for _, c in ChestConfig.chests do
		for _ = 1, 20000 do
			local hits, r = ChestOdds.sequence(c, rng, if math.random() < 0.3 then "mythic" else nil, math.random(1, 5))
			yes(#hits == ChestConfig.HITS)
			local before = RANK[c.start]
			for _, h in hits do
				local now = RANK[h.rarity]
				yes(now == before or (now == before + 1 and h.up))
				before = now
			end
			yes(hits[#hits].rarity == r)
		end
	end
end)

test("shown percentages never say 0% or 100% for something that can or can't happen", function()
	yes(ChestOdds.percent(0.0000001) == "<0.001%")
	yes(ChestOdds.percent(0.9999999) == ">99.9%")
	yes(ChestOdds.percent(0.6) == "60%")
	yes(ChestOdds.percent(0.0004) == "0.04%")
	yes(ChestOdds.percent(0) == "0%")
	local card = ChestOdds.display(ChestConfig.chest("wayfarer") :: any)
	yes(#card.odds == 5 and #card.perHit == 4 and card.promise == nil)
	local sum = 0
	for _, row in card.odds do
		sum += row.chance
	end
	near(sum, 1, 1e-9, "card odds")
end)

print("pity")

test("40th chest without a Legendary is promised one, and the card says so first", function()
	local saw = 0
	for _ = 1, 200 do
		local d = newProfile({ Marks = 500 * 8, ChestPity = { legendary = 34, mythic = 0 }, ChestsOpened = 5 })
		for i = 1, 8 do
			local before = ChestService.pity(d).legendary
			local card = ChestService.cards(d)[1]
			local due = before == ChestConfig.PITY.legendary - 1
			if due then
				saw += 1
				yes(card.promise == "legendary" or card.promise == "mythic", "card didn't warn")
				yes(card.odds[1].rarity == "legendary")
			end
			local res = openAll(d, "Warrior", "wayfarer")
			yes(before < ChestConfig.PITY.legendary, "counter went past the limit")
			if due then
				yes(RANK[res.rarity] >= RANK.legendary and res.pity ~= nil, `chest {i} broke the promise`)
			end
		end
	end
	yes(saw > 50, "pity case barely exercised: " .. saw)
end)

test("a player's very first chest is Rare or Epic, any weapon or armour", function()
	if not ChestConfig.FIRST_CHEST then
		return
	end
	local seen, kinds = {}, {}
	for _ = 1, 600 do
		local d = newProfile({ Marks = 1000 })
		local first = openAll(d, "Mage", "wayfarer")
		yes(RANK[first.rarity] >= RANK[ChestConfig.FIRST_CHEST], "first chest " .. first.rarity)
		yes(RANK[first.rarity] <= RANK[ChestConfig.FIRST_CHEST_MAX :: string], "first chest above the cap: " .. first.rarity)
		yes(d.ChestsOpened == 1)
		seen[first.rarity] = true
		local kit = string.split(first.item, ":")[2]
		kinds[kit] = true
	end
	yes(seen.rare and seen.epic, "first chest should land on both Rare and Epic")
	yes(kinds.mage_staff and kinds.sword and kinds.shield and kinds.healer_staff and kinds.armour, "first chest should range over every weapon kit and armour")
	-- the card shows the same range
	local card = ChestService.cards(newProfile({ Marks = 1000 }))[1]
	for _, o in card.odds do
		yes(RANK[o.rarity] >= RANK.rare and RANK[o.rarity] <= RANK.epic, "card shows " .. o.rarity)
	end
	-- the second chest is back to normal odds
	local d = newProfile({ Marks = 1000, ChestsOpened = 1 })
	yes(#ChestService.cards(d)[1].odds >= 4, "cap must only apply to the first chest")
end)

test("10,000 players never go more than 40 chests without a Legendary or 150 without a Mythic", function()
	for _ = 1, 10000 do
		local pity = { legendary = 0, mythic = 0 }
		local dryL, dryM = 0, 0
		for _ = 1, 160 do
			local c = ChestConfig.chests[if math.random() < 0.7 then 1 else 2]
			local _, r = ChestOdds.sequence(c, rng, ChestOdds.pityPromise(pity))
			pity = ChestOdds.advancePity(pity, r)
			dryL = if RANK[r] >= 4 then 0 else dryL + 1
			dryM = if RANK[r] >= 5 then 0 else dryM + 1
			yes(dryL < ChestConfig.PITY.legendary and dryM < ChestConfig.PITY.mythic)
		end
	end
end)

test("an old save's numeric Pity carries over as the Legendary counter", function()
	local d = newProfile({ Pity = 39, Marks = 500, ChestsOpened = 3 })
	yes(ChestService.pity(d).legendary == 39)
	local res = openAll(d, "Mage", "wayfarer")
	yes(RANK[res.rarity] >= RANK.legendary and res.pity ~= nil)
	yes(d.Pity == 0 and d.ChestPity.legendary == 0)
end)

print("opening")

test("open() takes payment, banks the item at once, and hides every hit", function()
	local d = newProfile({ Marks = 600 })
	local o = ChestService.open(d, "Healer", "wayfarer", nil, rng)
	yes(o.ok and o.start == "common" and o.hits == 5)
	yes(o.item == nil and o.rarity == nil and o.hits ~= nil and type(o.hits) == "number", "open leaked the result")
	yes(d.Marks == 100)
	local owned = 0
	for _ in d.Inventory.gear do
		owned += 1
	end
	yes(owned == 1, "item not banked at open")
	yes(not ChestService.open(d, "Healer", "wayfarer", nil, rng).ok, "second open while revealing")
	local h1 = ChestService.hit(d)
	yes(h1.ok and h1.hit == 1 and h1.item == nil, "hit 1 leaked the item")
	local r = ChestService.resume(d)
	yes(r and r.shown == 1 and r.rarity == h1.rarity)
	for i = 2, 5 do
		local h = ChestService.hit(d)
		yes(h.hit == i)
		if i == 5 then
			yes(h.item and d.Inventory.gear[h.item] == 1 and h.card)
		end
	end
	yes(d.ChestReveal == nil and not ChestService.hit(d).ok)
end)

test("skip() shows the rest at once and ends the reveal", function()
	local d = newProfile({ Keys = 1 })
	ChestService.open(d, "Shield", "gilded", "godKey", rng)
	ChestService.hit(d)
	local s = ChestService.skip(d)
	yes(s.ok and #s.hits == 4 and s.item and d.ChestReveal == nil)
end)

test("payment: Marks, keys and Divine chests are checked and spent", function()
	local d = newProfile({ Marks = 499 })
	yes(not ChestService.open(d, "Mage", "wayfarer", nil, rng).ok)
	d = newProfile({ Marks = 4000, Keys = 1 })
	openAll(d, "Mage", "gilded") -- key first when you have one
	yes(d.Keys == 0 and d.Marks == 4000)
	openAll(d, "Mage", "gilded")
	yes(d.Marks == 0)
	yes(not ChestService.open(d, "Mage", "gilded", "godKey", rng).ok)
	yes(not ChestService.open(d, "Mage", "divine", nil, rng).ok)
	d = newProfile({ DivineChests = 1, DivineCurses = { 4 } })
	local res = openAll(d, "Mage", "divine")
	yes(d.DivineChests == 0 and #d.DivineCurses == 0 and RANK[res.rarity] >= RANK.legendary)
	yes(not ChestService.open(newProfile({ Marks = 9999 }), "Mage", "wayfarer", "robux", rng).ok)
	yes(not ChestService.open(newProfile({ Marks = 9999 }), "Mage", "divine", "marks", rng).ok, "Divine bought with Marks")
end)

test("the Mythic chest opens only with a Mythic key and always gives Legendary+", function()
	local c = ChestConfig.chest("mythic") :: any
	yes(#c.sources == 1 and c.sources[1].kind == "mythicKey")
	yes(not ChestService.open(newProfile({ Marks = 1e6, Keys = 99, DivineChests = 9 }), "Mage", "mythic", nil, rng).ok)
	local d = newProfile({ MythicKeys = 1 })
	local res = openAll(d, "Mage", "mythic")
	yes(d.MythicKeys == 0 and RANK[res.rarity] >= RANK.legendary)
	local f = ChestOdds.final(c)
	for _, other in ChestConfig.chests do
		if other.id ~= "mythic" then
			yes(f.mythic > ChestOdds.final(other, nil, 5).mythic, "Mythic chest must have the best Mythic odds")
		end
	end
end)

print("tower rewards")

test("each tower in unlock order pays more Marks and drops more keys", function()
	local last
	for _, id in ChestRewards.ORDER do
		local t = ChestRewards.TOWERS[id]
		if last then
			yes(t.marks > last.marks and t.gildedKey > last.gildedKey and t.mythicKey > last.mythicKey, id)
		end
		yes(t.gildedKey <= 1 and t.mythicKey < 0.1, id .. ": Mythic keys must stay rare")
		last = t
	end
end)

test("floors pay Marks only; gods roll keys; a Cursed god drops a Divine chest", function()
	for _ = 1, 2000 do
		local f = ChestRewards.clear("rome", 3, false, 0, rng, math.random)
		yes(f.keys == 0 and f.mythicKeys == 0 and f.divine == 0 and f.marks >= 66 and f.marks <= 132)
		local g = ChestRewards.clear("egypt", 2, true, 3, rng, math.random)
		yes(g.divine == 1 and g.curse == 3 and g.keys == 0 and g.marks == 300)
	end
	local keys, myth, n = 0, 0, 200000
	for _ = 1, n do
		local g = ChestRewards.clear("egypt", 1, true, 0, rng, math.random)
		keys += g.keys
		myth += g.mythicKeys
	end
	near(keys / n, ChestRewards.TOWERS.egypt.gildedKey, 0.01, "gilded key rate")
	near(myth / n, ChestRewards.TOWERS.egypt.mythicKey, 0.002, "mythic key rate")
	local d = newProfile()
	ChestRewards.grant(d, { marks = 10, keys = 1, mythicKeys = 1, divine = 1, curse = 2 })
	yes(d.Marks == 10 and d.Keys == 1 and d.MythicKeys == 1 and d.DivineChests == 1 and d.DivineCurses[1] == 2)
end)

print("items and duplicates")

test("every item a chest can give exists in the gear kit and has GearStats", function()
	yes(#ChestLoot.BASES == 148, "bases " .. #ChestLoot.BASES) -- 144 + armour set B (17 Dec)
	for _, b in ChestLoot.BASES do
		yes(GearStats.typeOf(b.tower, b.kit, b.variant) ~= nil, ChestLoot.id(b, "common"))
		for _, rarity in ChestConfig.RARITIES do
			local base, r = ChestLoot.parse(ChestLoot.id(b, rarity))
			yes(base and r == rarity)
		end
	end
	local card = ChestLoot.describe("egypt:sword:khopesh-wings-lotus:mythic")
	yes(card and card.name == "Duelist Sword" and #card.lines > 0)
	local b = ChestLoot.describe("egypt:armour:jackal:epic")
	yes(b and #b.lines > 0, "set B armour card")
end)

test("Legendary and Mythic never repeat while the pool has one you don't own", function()
	local owned = {}
	local count = 0
	for _ = 1, #ChestLoot.BASES do
		local id, dup = ChestLoot.pick("legendary", nil, owned, rng)
		yes(not dup, "repeat Legendary after " .. count)
		owned[id] = 1
		count += 1
	end
	local _, dup = ChestLoot.pick("legendary", nil, owned, rng)
	yes(dup, "the whole set is owned, so this one must repeat")
end)

test("a repeat Common pays Shards and keeps the Bag the same size", function()
	local d = newProfile({ Marks = 500 * 400 })
	local repeats, shards = 0, 0
	for _ = 1, 400 do
		local res = openAll(d, "Warrior", "wayfarer")
		if res.duplicate then
			repeats += 1
			shards += res.shards
			yes(res.shards == ChestConfig.SHARDS_FOR_DUPLICATE[res.rarity])
			yes(RANK[res.rarity] < RANK.legendary, "high-rarity repeat with the set incomplete")
		end
	end
	yes(repeats > 0 and d.Shards == shards)
end)

test("half the drops lean to your role: a Healer gets far more Healer gear than its share", function()
	local healer, all = 0, 0
	for _ = 1, 20000 do
		local id = ChestLoot.pick("common", "Healer", {}, rng)
		local b = ChestLoot.parse(id) :: any
		all += 1
		if b.kit == "healer_staff" or b.kit == "armour" then
			healer += 1
		end
	end
	local share = 0
	for _, b in ChestLoot.BASES do
		if b.kit == "healer_staff" or b.kit == "armour" then
			share += 1
		end
	end
	share /= #ChestLoot.BASES
	near(healer / all, 0.5 + 0.5 * share, 0.02, "healer share")
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("chest tests failed")
end
