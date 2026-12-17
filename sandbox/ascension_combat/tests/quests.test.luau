-- Side quest tests (roadmap item 9), headless, from the repo root:
--   lune run sandbox/ascension_combat/tests/quests.test.luau

local serde = require("@lune/serde")
local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local Config = H.require(ROOT .. "/shared/Quests/QuestConfig.luau")
local Clock = H.require(ROOT .. "/shared/Quests/QuestClock.luau")
local Trials = H.require(ROOT .. "/shared/Quests/Trials.luau")
local Petitions = H.require(ROOT .. "/shared/Quests/Petitions.luau")
local QuestBoard = H.require(ROOT .. "/server/Quests/QuestBoard.luau")
local QuestService = H.require(ROOT .. "/server/Quests/QuestService.luau")
local SaveSchema = H.require(ROOT .. "/server/Save/SaveSchema.luau")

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
local function eq(a, b, msg: string?)
	if a ~= b then
		error(`{msg or "values differ"}: {tostring(a)} vs {tostring(b)}`, 2)
	end
end

local DAY = 86400
-- Wed 16 Dec 2026 12:00 UTC
local T0 = 1797422400

-- A tiny game: players are tables, saves are SaveSchema defaults.
local function world(seed: number?)
	local w = { clock = T0, saves = {}, notes = {}, commits = 0, relics = {} }
	local r = seed or 1
	w.deps = {
		now = function() return w.clock end,
		rng = function()
			r = (r * 1103515245 + 12345) % 2147483648
			return r / 2147483648
		end,
		data = function(p) return w.saves[p] end,
		userId = function(p) return p.id end,
		commit = function() w.commits += 1 end,
		notify = function(p, kind, t) table.insert(w.notes, { p = p, kind = kind, t = t }) end,
		relic = function(p, god)
			local k = p.id .. god
			if (w.relics[k] or 0) >= 5 then
				return false
			end
			w.relics[k] = (w.relics[k] or 0) + 1
			return true
		end,
	}
	w.qs = QuestService.new(w.deps)
	function w.player(id: number, patch: { [string]: any }?)
		local p = { id = id }
		local d = SaveSchema.defaults()
		for k, v in patch or {} do
			d[k] = v
		end
		w.saves[p] = d
		return p
	end
	return w
end

local function board(w, p)
	return w.saves[p].Quests.board
end
local function has(w, p, id: string)
	for _, e in board(w, p) do
		if e.id == id and not e.done then
			return e
		end
	end
	return nil
end

print("config")

test("config validates", function()
	local problems = Config.validate(Petitions)
	eq(#problems, 0, problems[1])
end)

test("validate refuses a Robux or Gem reward", function()
	local old = Config.TRIAL_PAY
	Config.TRIAL_PAY = { divine = 1, gems = 50 }
	local problems = Config.validate(Petitions)
	Config.TRIAL_PAY = old
	yes(#problems == 1 and string.find(problems[1], "gems") ~= nil, "gems should be refused")
end)

test("paying a forbidden kind throws instead of paying", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	local ok = pcall(function()
		w.qs:_pay(p, w.saves[p], { robux = 10 }, "Warrior", "test")
	end)
	yes(not ok)
end)

test("level curve matches Floor Rewards (L10 at 2,173 XP, L50 at 215,533)", function()
	eq(Config.level(2172), 9)
	eq(Config.level(2173), 10)
	eq(Config.level(215533), 50)
	eq(Config.level(1e9), 50)
end)

print("clock")

test("days roll at 00:00 UTC and weeks on Monday", function()
	eq(Clock.day(0), 0)
	eq(Clock.week(0), 0) -- Thu 1 Jan 1970
	eq(Clock.week(3 * DAY + DAY - 1), 0) -- Sun 4 Jan, 23:59:59
	eq(Clock.week(4 * DAY), 1) -- Mon 5 Jan
	eq(Clock.untilDay(T0), DAY / 2)
	-- T0 is a Wednesday noon: 4.5 days to Monday 00:00
	eq(Clock.untilWeek(T0), 4 * DAY + DAY / 2)
end)

print("daily omens")

test("a new player gets 3 omens, one per slot, nothing they can't do yet", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	eq(#board(w, p), 3)
	for i, e in board(w, p) do
		eq(e.slot, i)
		yes(e.id ~= "hard" and e.id ~= "deep" and e.id ~= "cursed" and e.id ~= "second", "offered " .. e.id)
	end
end)

test("the board is the same after rejoining (hash, not a stored seed)", function()
	local w = world()
	local p = w.player(77)
	w.qs:state(p)
	local first = {}
	for _, e in board(w, p) do
		table.insert(first, e.id)
	end
	w.saves[p].Quests = nil
	w.qs:state(p)
	for i, e in board(w, p) do
		eq(e.id, first[i])
	end
end)

test("different players get different boards (over 50 players)", function()
	local w = world()
	local seen = {}
	local n = 0
	for id = 1, 50 do
		local p = w.player(id, { Tide = 1, Shadow = 1, Sun = 1, Warrior = 50000, CurseUnlock = { egypt = 2 } })
		w.qs:state(p)
		local key = ""
		for _, e in board(w, p) do
			key ..= e.id .. ","
		end
		if not seen[key] then
			seen[key] = true
			n += 1
		end
	end
	yes(n >= 15, "only " .. n .. " distinct boards")
end)

test("unfinished omens wait: a missed day keeps yesterday's, never more than 6", function()
	local w = world()
	local p = w.player(5)
	w.qs:state(p)
	w.clock += 6 * DAY -- away for 6 days
	w.qs:state(p)
	eq(#board(w, p), Config.BOARD_MAX)
	local days = {}
	for _, e in board(w, p) do
		days[e.day] = true
	end
	local today = Clock.day(w.clock)
	yes(days[today] and days[today - 1], "today and yesterday should be on the board")
end)

test("no omen appears twice on one board", function()
	local w = world()
	for id = 1, 40 do
		local p = w.player(id, { Tide = 1 })
		w.qs:state(p)
		w.clock += DAY
		w.qs:state(p)
		local seen = {}
		for _, e in board(w, p) do
			yes(not seen[e.id], "duplicate " .. e.id)
			seen[e.id] = true
		end
		w.clock -= DAY
	end
end)

test("the server clock going backwards changes nothing", function()
	local w = world()
	local p = w.player(9)
	w.qs:state(p)
	local before = #board(w, p)
	w.clock -= 3 * DAY
	w.qs:state(p)
	eq(#board(w, p), before)
	eq(w.saves[p].Quests.day, Clock.day(T0))
end)

test("kills count, capped per event, and the omen pays once on finishing", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	local e = board(w, p)[1]
	e.id = "slay"
	local marks = w.saves[p].Marks
	w.qs:record(p, { type = "kill", count = 500, role = "Warrior" }) -- capped at 40 a event
	eq(e.n, 40)
	yes(e.done)
	local p2 = w.player(2)
	w.qs:state(p2)
	local e2 = board(w, p2)[1]
	e2.id = "slay"
	w.qs:record(p2, { type = "kill", count = 39 })
	w.qs:record(p2, { type = "kill", count = 5 })
	eq(e2.n, 40, "progress never passes the goal")
	eq(w.saves[p].Marks - marks, 100)
	eq(w.saves[p].Warrior, 100)
	w.qs:record(p, { type = "kill", count = 25, role = "Warrior" })
	eq(w.saves[p].Marks - marks, 100, "paid twice")
	yes(w.commits > 0, "a payout should commit the save")
end)

test("finished omens leave at the next reset", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	board(w, p)[1].done = true
	w.clock += DAY
	w.qs:state(p)
	eq(#board(w, p), 5)
end)

test("'Reach floor 15' counts the best floor, not a total", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	w.qs:state(p)
	local e = board(w, p)[3]
	e.id = "deep"
	board(w, p)[1].id = "skills"
	for f = 1, 9 do
		w.qs:record(p, { type = "floor", floor = f, mode = "medium", role = "Mage" })
	end
	eq(e.n, 9)
	w.qs:record(p, { type = "floor", floor = 3, mode = "medium", role = "Mage" })
	eq(e.n, 9)
	w.qs:record(p, { type = "floor", floor = 15, mode = "medium", role = "Mage" })
	yes(e.done)
	eq(w.saves[p].Mage, 250)
end)

test("conditions: an untouched floor needs zero hits, a crew floor needs 2+", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	local a, b = board(w, p)[1], board(w, p)[2]
	a.id, a.slot = "untouched", 2
	b.id = "crew"
	w.qs:record(p, { type = "floor", floor = 1, hitsTaken = 3, crew = 1, mode = "easy" })
	eq(a.n, 0)
	eq(b.n, 0)
	w.qs:record(p, { type = "floor", floor = 2, hitsTaken = 0, crew = 3, mode = "easy" })
	eq(a.n, 1)
	eq(b.n, 1)
end)

test("an unknown difficulty is ignored, not guessed", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	board(w, p)[1].id = "floors"
	w.qs:record(p, { type = "floor", floor = 1, mode = "nightmare" })
	eq(board(w, p)[1].n, 0)
end)

test("one free reroll a day, only on an untouched omen, never the same omen", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	local e1, e2 = board(w, p)[1], board(w, p)[2]
	e2.n = 1
	local ok, err = w.qs:reroll(p, e2.key)
	yes(not ok and string.find(err, "untouched") ~= nil, tostring(err))
	local was = e1.id
	ok = w.qs:reroll(p, e1.key)
	yes(ok)
	yes(e1.id ~= was)
	eq(e1.slot, 1)
	ok, err = w.qs:reroll(p, board(w, p)[3].key)
	yes(not ok and string.find(err, "No rerolls") ~= nil, tostring(err))
	w.clock += DAY
	w.qs:state(p)
	ok, err = w.qs:reroll(p, board(w, p)[4].key)
	yes(ok, "a new day gives a new reroll: " .. tostring(err))
end)

test("reroll rejects junk keys from the client", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	for _, junk in { 5, {}, string.rep("x", 200), "99999-1" } do
		local ok = w.qs:reroll(p, junk)
		yes(not ok)
	end
end)

test("omen pay scales with the highest tower unlocked", function()
	local w = world()
	local p = w.player(1, { TowerUnlock = { japan = true, norse = true, rome = true } })
	w.qs:state(p)
	local pay = QuestService.omenPay(w.saves[p], 3)
	eq(pay.marks, math.round(275 * 2.2))
	eq(pay.xp, 500)
end)

print("first blood and the weekly trial")

test("First Blood: one Gilded key a day for a Medium or Hard god, never Easy", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "easy", curse = 0, falls = 0 })
	eq(w.saves[p].Keys, 0)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", curse = 0, falls = 0 })
	eq(w.saves[p].Keys, 1)
	w.qs:record(p, { type = "god", god = "Anubis", mode = "hard", curse = 0, falls = 0 })
	eq(w.saves[p].Keys, 1)
	w.clock += DAY
	w.qs:record(p, { type = "god", god = "Sobek", mode = "hard", curse = 0, falls = 0 })
	eq(w.saves[p].Keys, 2)
end)

test("Trial: Divine chest once a week, Medium or Hard, rule on", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	local rule, done = w.qs:trial(p)
	yes(rule ~= nil and not done)
	local week = Clock.week(w.clock)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "easy", trialWeek = week })
	eq(w.saves[p].DivineChests, 0)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium" }) -- rule off
	eq(w.saves[p].DivineChests, 0)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", trialWeek = week })
	eq(w.saves[p].DivineChests, 1)
	eq(w.saves[p].DivineCurses[1], 0)
	w.qs:record(p, { type = "god", god = "Ra", mode = "hard", trialWeek = week })
	eq(w.saves[p].DivineChests, 1)
	_, done = w.qs:trial(p)
	yes(done)
end)

test("Trial: a run that began before Monday's reset still pays for its week", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	local week = Clock.week(w.clock)
	w.clock += Clock.untilWeek(w.clock) + 60 -- crossed into the next week mid-run
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", trialWeek = week })
	eq(w.saves[p].DivineChests, 1)
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", trialWeek = week + 1 })
	eq(w.saves[p].DivineChests, 2, "the new week's Trial pays too")
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", trialWeek = week - 5 })
	eq(w.saves[p].DivineChests, 2, "an old week never pays")
end)

test("Trial needs a beaten god first", function()
	local w = world()
	local p = w.player(1)
	local rule = w.qs:trial(p)
	eq(rule, nil)
end)

test("the Trial rule never repeats two weeks running and every rule comes up", function()
	local seen = {}
	for wk = 2900, 2960 do
		yes(Trials.rule(wk).id ~= Trials.rule(wk + 1).id)
		seen[Trials.rule(wk).id] = true
	end
	for _, r in Trials.RULES do
		yes(seen[r.id], r.id .. " never comes up")
		yes((r.mods.minTelegraph or 0.6) >= 0.6, "readability")
	end
end)

print("petitions")

test("a Petition opens the first time its god is beaten", function()
	local w = world()
	local p = w.player(1)
	w.qs:state(p)
	eq(w.saves[p].Quests.petitions.sobek, nil)
	w.saves[p].Tide = 1
	w.qs:state(p)
	eq(w.saves[p].Quests.petitions.sobek.step, 1)
	eq(w.saves[p].Quests.petitions.anubis, nil)
end)

test("Omen sites: pity guarantees one by the 5th eligible floor, one per run", function()
	local w = world(42)
	w.deps.rng = function() return 0.99 end -- never lucky
	local p = w.player(1, { Tide = 1 })
	local plan = w.qs:runPlan({ p })
	local got
	for f = 1, 5 do
		got = w.qs:floorSite({ p }, plan)
		if got then
			eq(f, 5)
		end
	end
	eq(got, "sobek")
	eq(w.qs:floorSite({ p }, plan), nil, "only one site a run")
end)

test("Omen site chance is about 18% per floor", function()
	local w = world(7)
	local p = w.player(1, { Tide = 1 })
	w.qs:state(p)
	local hits, n = 0, 4000
	for _ = 1, n do
		w.saves[p].Quests.petitions.sobek.pity = 0
		if w.qs:floorSite({ p }, { sites = 0 }) then
			hits += 1
		end
	end
	local rate = hits / n
	yes(rate > 0.15 and rate < 0.21, "rate " .. rate)
end)

test("The Drowned Oath end to end: find, carry (a fall resets), Oathbound Sobek", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	w.qs:state(p)
	local s = w.saves[p].Quests.petitions.sobek
	w.qs:record(p, { type = "site", petition = "sobek", role = "Shield" })
	eq(s.step, 2)
	local plan = w.qs:runPlan({ p })
	eq(plan.bearers[p][1], "sobek")
	eq(plan.god, nil, "nothing called yet")
	w.qs:record(p, { type = "floor", floor = 1, mode = "medium", role = "Shield" })
	w.qs:record(p, { type = "floor", floor = 2, mode = "medium", role = "Shield" })
	eq(s.n, 2)
	w.qs:record(p, { type = "floor", floor = 3, mode = "medium", fell = true, role = "Shield" })
	eq(s.n, 0, "the bearer fell")
	for f = 4, 6 do
		w.qs:record(p, { type = "floor", floor = f, mode = "medium", role = "Shield" })
	end
	eq(s.step, 3)
	plan = w.qs:runPlan({ p })
	eq(plan.god, "Sobek")
	eq(plan.godMods.bossHealth, 1.3)
	-- beating Sobek without the oath, or on Easy, doesn't count
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", role = "Shield" })
	w.qs:record(p, { type = "god", god = "Sobek", mode = "easy", oath = "sobek", role = "Shield" })
	eq(s.step, 3)
	local keys, marks = w.saves[p].Keys, w.saves[p].Marks
	w.qs:record(p, { type = "god", god = "Sobek", mode = "medium", oath = "sobek", role = "Shield" })
	eq(s.step, 4)
	eq(w.saves[p].Keys - keys, 2 + 0, "2 Gilded keys (First Blood already paid today)")
	yes(w.saves[p].Marks - marks >= 1500)
	eq(w.saves[p].Cosmetics.owned["title:Oathkeeper of the Nile"], 1)
	eq(w.saves[p].Cosmetics.owned["engrave:drowned-oath"], 1)
	eq(w.relics["1Sobek"], 1)
	eq(Petitions.step(Petitions.get("sobek"), s), nil)
	eq(w.qs:runPlan({ p }).god, nil, "a finished Petition calls nothing")
end)

test("Relics complete: the final pays Shards instead", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	w.relics["1Sobek"] = 5
	w.qs:state(p)
	local s = w.saves[p].Quests.petitions.sobek
	s.step = 3
	w.qs:record(p, { type = "god", god = "Sobek", mode = "hard", oath = "sobek", role = "Mage" })
	eq(w.saves[p].Shards, 300)
end)

test("Anubis: carry counts Elite floors only; the challenge fails if anyone falls", function()
	local w = world()
	local p = w.player(1, { Shadow = 1 })
	w.qs:state(p)
	local s = w.saves[p].Quests.petitions.anubis
	for _ = 1, 3 do
		w.qs:record(p, { type = "site", petition = "anubis" })
	end
	eq(s.step, 2)
	w.qs:record(p, { type = "floor", floor = 4, mode = "medium" })
	eq(s.n, 0)
	w.qs:record(p, { type = "floor", floor = 5, elite = true, mode = "medium" })
	w.qs:record(p, { type = "floor", floor = 8, elite = true, mode = "medium" })
	eq(s.step, 3)
	w.qs:record(p, { type = "god", god = "Anubis", mode = "medium", oath = "anubis", falls = 1 })
	eq(s.step, 3)
	w.qs:record(p, { type = "god", god = "Anubis", mode = "medium", oath = "anubis", falls = 0 })
	eq(s.step, 4)
end)

test("Ra's challenge needs Hard or a Curse", function()
	local w = world()
	local p = w.player(1, { Sun = 1 })
	w.qs:state(p)
	local s = w.saves[p].Quests.petitions.ra
	s.step = 3
	w.qs:record(p, { type = "god", god = "Ra", mode = "medium", oath = "ra", curse = 0 })
	eq(s.step, 3)
	w.qs:record(p, { type = "god", god = "Ra", mode = "medium", oath = "ra", curse = 1 })
	eq(s.step, 4)
end)

test("crew: a mate without that find step gets Witness Marks; the finder doesn't", function()
	local w = world()
	local a = w.player(1, { Tide = 1 })
	local b = w.player(2)
	w.qs:state(a)
	w.qs:state(b)
	local ma, mb = w.saves[a].Marks, w.saves[b].Marks
	for _, p in { a, b } do
		w.qs:record(p, { type = "site", petition = "sobek" })
	end
	eq(w.saves[b].Marks - mb, Config.WITNESS_MARKS)
	eq(w.saves[a].Marks - ma, 300, "step pay only")
end)

test("crew: one member on a challenge calls the god for the whole crew", function()
	local w = world()
	local a = w.player(1)
	local b = w.player(2, { Tide = 1 })
	w.qs:state(b)
	w.saves[b].Quests.petitions.sobek.step = 3
	local plan = w.qs:runPlan({ a, b })
	eq(plan.god, "Sobek")
	eq(plan.oath, "sobek")
end)

print("saving and abuse")

test("quest state survives a JSON round trip (DataStore safe)", function()
	local w = world()
	local p = w.player(1, { Tide = 1, Shadow = 1 })
	w.qs:state(p)
	w.qs:record(p, { type = "kill", count = 10 })
	local before = serde.encode("json", w.saves[p].Quests)
	local loaded = serde.decode("json", before)
	local clean = QuestBoard.sanitize(loaded)
	eq(serde.encode("json", clean), before)
end)

test("sanitize drops junk: unknown omens, bad numbers, unknown petitions", function()
	local q = QuestBoard.sanitize({
		v = 1, day = "x", board = { { id = "nope", key = "1-1", day = 1 }, { id = "slay", key = "2-1", day = 2, n = 1e9 }, 5 },
		petitions = { sobek = { step = 99, n = -4 }, zeus = { step = 1 } }, rerolls = 0 / 0,
	})
	eq(q.day, 0)
	eq(#q.board, 1)
	eq(q.board[1].n, 40)
	eq(q.petitions.sobek.step, 4)
	eq(q.petitions.sobek.n, 0)
	eq(q.petitions.zeus, nil)
	eq(q.rerolls, 0)
end)

test("a player whose save hasn't loaded is ignored", function()
	local w = world()
	local p = { id = 3 }
	eq(#w.qs:record(p, { type = "kill", count = 5 }), 0)
	eq(w.qs:view(p), nil)
end)

test("fuzz: 20,000 random events never break the save or overpay", function()
	local w = world(99)
	local p = w.player(1, { Tide = 1, Shadow = 1, Sun = 1, CurseUnlock = { egypt = 3 } })
	local types = { "kill", "floor", "god", "skill", "ult", "perfectDodge", "stagger", "blessing", "site", "junk" }
	local modes = { "easy", "medium", "hard", "bad" }
	local gods = { "Sobek", "Anubis", "Ra" }
	local pets = { "sobek", "anubis", "ra", "zeus" }
	local r = w.deps.rng
	local days = 0
	for i = 1, 20000 do
		if i % 500 == 0 then
			w.clock += DAY
			days += 1
		end
		local ev = {
			type = types[math.floor(r() * #types) + 1], count = math.floor(r() * 100) - 10,
			amount = r() * 9000, floor = math.floor(r() * 40), elite = r() < 0.3, hitsTaken = math.floor(r() * 3),
			fell = r() < 0.1, crew = math.floor(r() * 4) + 1, mode = modes[math.floor(r() * #modes) + 1],
			curse = math.floor(r() * 3), falls = math.floor(r() * 2), god = gods[math.floor(r() * 3) + 1],
			petition = pets[math.floor(r() * 4) + 1], oath = pets[math.floor(r() * 4) + 1],
			trialWeek = Clock.week(w.clock), role = "Healer",
		}
		w.qs:record(p, ev)
		local d = w.saves[p]
		yes(#d.Quests.board <= Config.BOARD_MAX)
		for _, e in d.Quests.board do
			local o = Config.omen(e.id)
			yes(e.n >= 0 and e.n <= o.goal)
		end
	end
	local d = w.saves[p]
	-- upper bound: every omen, first blood and trial paid every day, all petitions finished
	local maxKeys = (days + 1) * 1 + 3 * 2
	yes(d.Keys <= maxKeys, `keys {d.Keys} > {maxKeys}`)
	local weeks = math.ceil((days + 1) / 7) + 1
	yes(d.DivineChests <= weeks, `divine {d.DivineChests} > {weeks}`)
	yes(d.Marks > 0 and d.Marks == math.floor(d.Marks))
	serde.encode("json", d.Quests)
end)

test("the client view has no functions and only what the HUD needs", function()
	local w = world()
	local p = w.player(1, { Tide = 1 })
	local v = w.qs:view(p)
	serde.encode("json", v) -- would throw on a function or Instance
	eq(#v.omens, 3)
	eq(v.rerollsLeft, 1)
	yes(v.trial.name ~= nil)
	eq(v.petitions[1].name, "The Drowned Oath")
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("quest tests failed")
end
