-- Hub and matchmaking tests (roadmap item 6), headless, from the repo root:
--   lune run sandbox/ascension_combat/tests/hub.test.luau
-- A fake MemoryStore (TTL, sort keys, atomic update, outages) is shared by several fake
-- hub servers and run servers on one virtual clock. A fake TeleportService records who
-- went where and can fail on demand.

local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src/server/Hub/"
local C = H.require(ROOT .. "HubConfig.luau")
local RunTicket = H.require(ROOT .. "RunTicket.luau")
local RunLauncher = H.require(ROOT .. "RunLauncher.luau")
local RunGate = H.require(ROOT .. "RunGate.luau")
local CrewReturn = H.require(ROOT .. "CrewReturn.luau")
local Matchmaker = H.require(ROOT .. "Matchmaker.luau")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed += 1 print("  ok   " .. name)
	else failed += 1 print("  FAIL " .. name .. "\n       " .. tostring(err)) end
end
local function yes(c, msg) if not c then error(msg or "expected true", 2) end end
local function eq(a, b, msg) if a ~= b then error(`{msg or "values differ"}: {tostring(a)} vs {tostring(b)}`, 2) end end

-- world ------------------------------------------------------------------------------
local function deep(v)
	if type(v) ~= "table" then return v end
	local o = {}
	for k, x in v do o[k] = deep(x) end
	return o
end

local function World()
	local w = { t = 1000, maps = {}, down = false, ops = 0, guidN = 0 }
	function w.clock() return w.t end
	function w.wait(s) w.t += s end
	function w.guid() w.guidN += 1 return string.format("run-%08d", w.guidN) end
	local function map(name) w.maps[name] = w.maps[name] or {} return w.maps[name] end
	local function live(m, k)
		local e = m[k]
		if e and e.exp <= w.t then m[k] = nil e = nil end
		return e
	end
	local store = {}
	function store:get(name, key)
		w.ops += 1
		if w.down then return nil, "down" end
		local e = live(map(name), key)
		return e and deep(e.value)
	end
	function store:set(name, key, value, ttl, sortKey)
		w.ops += 1
		if w.down then return false, "down" end
		map(name)[key] = { value = deep(value), exp = w.t + ttl, sort = sortKey or 0 }
		return true
	end
	function store:update(name, key, fn, ttl, sortKey)
		w.ops += 1
		if w.down then return nil, "down" end
		local m = map(name)
		local e = live(m, key)
		local new = fn(e and deep(e.value))
		if new == nil then return nil end
		m[key] = { value = deep(new), exp = w.t + ttl, sort = sortKey or (e and e.sort) or 0 }
		return deep(new)
	end
	function store:remove(name, key)
		w.ops += 1
		if w.down then return false, "down" end
		map(name)[key] = nil
		return true
	end
	function store:range(name, count)
		w.ops += 1
		if w.down then return nil, "down" end
		local m, out = map(name), {}
		for k in m do
			local e = live(m, k)
			if e then table.insert(out, { key = k, value = deep(e.value), sort = e.sort }) end
		end
		table.sort(out, function(a, b) if a.sort == b.sort then return a.key < b.key end return a.sort < b.sort end)
		while #out > count do table.remove(out) end
		return out
	end
	w.store = store
	-- teleports
	w.sent = {} -- list of { players, runId, data }
	w.failNext = 0
	local tp = {}
	function tp:send(players, runId, data)
		if w.failNext > 0 then w.failNext -= 1 return false, "Flooded" end
		table.insert(w.sent, { players = players, runId = runId, data = data })
		return true
	end
	w.teleport = tp
	return w
end

local function member(uid, role, cap)
	return { player = "P" .. uid, userId = uid, name = "Player" .. uid, role = role or "Warrior", curseCap = cap or 0 }
end

local function launcher(w, studio)
	return RunLauncher.new({ store = w.store, teleport = w.teleport, clock = w.clock, wait = w.wait, guid = w.guid, isStudio = studio })
end

local function crew(members, extra)
	local c = { tower = "egypt", mode = "Medium", curse = 0, leader = members[1].userId, members = members }
	for k, v in extra or {} do c[k] = v end
	return c
end

-- RunTicket ---------------------------------------------------------------------------
print("RunTicket")
test("valid ticket round trips and checks", function()
	local t = RunTicket.new({ id = "run-00000001", tower = "egypt", mode = "Hard", curse = 2, leader = 1,
		members = { member(1, "Warrior", 3), member(2, "Healer", 2) }, now = 0 })
	yes(t) eq(RunTicket.check(t), nil) eq(#RunTicket.userIds(t), 2)
end)
test("refuses closed tower, bad mode, 5 players, dupes, missing leader", function()
	local base = { id = "run-00000001", tower = "egypt", mode = "Medium", curse = 0, leader = 1, now = 0 }
	local function try(over, members)
		local a = table.clone(base) for k, v in over do a[k] = v end
		a.members = members or { member(1) }
		return select(2, RunTicket.new(a))
	end
	yes(try({ tower = "japan" }), "japan isn't open")
	yes(try({ tower = "atlantis" }))
	yes(try({ mode = "Insane" }))
	yes(try({}, { member(1), member(2), member(3), member(4), member(5) }))
	yes(try({}, { member(1), member(1) }))
	yes(try({ leader = 9 }))
	yes(try({}, { member(1, "Bard") }))
end)
test("Curse above any member's unlock is refused", function()
	local _, err = RunTicket.new({ id = "run-00000001", tower = "egypt", mode = "Medium", curse = 3, leader = 1,
		members = { member(1, "Warrior", 5), member(2, "Mage", 1) }, now = 0 })
	yes(err and err:find("Curse"), tostring(err))
end)
test("Quick Play tickets must be Curse 0", function()
	local _, err = RunTicket.new({ id = "run-00000001", tower = "egypt", mode = "Medium", curse = 1, kind = "quick",
		leader = 1, members = { member(1, "Warrior", 5) }, now = 0 })
	yes(err)
end)

-- RunLauncher -------------------------------------------------------------------------
print("RunLauncher")
test("launch writes ticket + Rejoin marks, teleports whole crew to its own server", function()
	local w = World()
	local L = launcher(w)
	local runId = L:launch(crew({ member(1), member(2, "Mage") }))
	yes(runId)
	eq(#w.sent, 1) eq(w.sent[1].runId, runId) eq(#w.sent[1].players, 2)
	local t = w.store:get(C.MAP_RUNS, runId)
	eq(RunTicket.check(t), nil) eq(t.state, "waiting")
	eq(w.store:get(C.MAP_ACTIVE, "2").run, runId)
end)
test("two crews on one hub server get two different run servers", function()
	local w = World()
	local L = launcher(w)
	local a = L:launch(crew({ member(1) }))
	local b = L:launch(crew({ member(2) }))
	yes(a and b and a ~= b)
end)
test("MemoryStore down: nobody moves, friendly error", function()
	local w = World() w.down = true
	local L = launcher(w)
	local runId, err = L:launch(crew({ member(1) }))
	eq(runId, nil) yes(err) eq(#w.sent, 0)
end)
test("teleport flood is retried with backoff, then succeeds", function()
	local w = World() w.failNext = 2
	local L = launcher(w)
	local t0 = w.t
	yes(L:launch(crew({ member(1) })))
	eq(#w.sent, 1) eq(w.t - t0, 6, "waited 2+4 s")
end)
test("teleport that never works: crew stays, Rejoin marks cleared", function()
	local w = World() w.failNext = 99
	local L = launcher(w)
	local runId, err = L:launch(crew({ member(1) }))
	eq(runId, nil) yes(err)
	eq(w.store:get(C.MAP_ACTIVE, "1"), nil)
	eq(L.inFlight[1], nil)
end)
test("a player already heading into a run can't be launched again", function()
	local w = World()
	local L = launcher(w)
	yes(L:launch(crew({ member(1) })))
	local again, err = L:launch(crew({ member(1) }))
	eq(again, nil) yes(err)
	L:departed(1)
end)
test("late TeleportInitFailed: transient retries, then gives up", function()
	local w = World()
	local L = launcher(w)
	local runId = L:launch(crew({ member(1) }))
	eq(L:teleportFailed(1, true), "retry")
	eq(#w.sent, 2) eq(w.sent[2].runId, runId)
	eq(L:teleportFailed(1, false), "gave_up")
	eq(w.store:get(C.MAP_ACTIVE, "1"), nil)
end)
test("Studio launches locally (TeleportService doesn't work there)", function()
	local w = World()
	eq(launcher(w, true):launch(crew({ member(1) })), "local")
	eq(#w.sent, 0)
end)
test("hand-made request for a closed tower is refused before anything is written", function()
	local w = World()
	local runId, err = launcher(w):launch(crew({ member(1) }, { tower = "japan" }))
	eq(runId, nil) yes(err) eq(w.ops, 0)
end)

-- RunGate -----------------------------------------------------------------------------
print("RunGate")
local function bootRun(w, members, extra)
	local L = launcher(w)
	local runId = L:launch(crew(members, extra))
	local G = RunGate.new({ store = w.store, teleport = w.teleport, clock = w.clock, wait = w.wait, privateServerId = runId })
	return G, runId, L
end
test("public server boots as hub; reserved server with ticket boots as run", function()
	local w = World()
	eq(RunGate.new({ store = w.store, teleport = w.teleport, clock = w.clock, privateServerId = "" }):boot(), "hub")
	local G = bootRun(w, { member(1) })
	eq(G:boot(), "run")
end)
test("reserved server with no or forged ticket is an orphan", function()
	local w = World()
	eq(RunGate.new({ store = w.store, teleport = w.teleport, clock = w.clock, wait = w.wait, privateServerId = "nope-nope-nope" }):boot(), "orphan")
	w.store:set(C.MAP_RUNS, "run-forged1", { v = 1, id = "run-forged1", tower = "egypt", mode = "Medium", curse = 0, kind = "crew", leader = 1, members = { { userId = 1, role = "God" } } }, 60)
	eq(RunGate.new({ store = w.store, teleport = w.teleport, clock = w.clock, wait = w.wait, privateServerId = "run-forged1" }):boot(), "orphan")
end)
test("strangers are refused, roster members admitted with their role", function()
	local w = World()
	local G = bootRun(w, { member(1), member(2, "Healer") }) G:boot()
	yes(not G:admit(99))
	local ok, m = G:admit(2) yes(ok) eq(m.role, "Healer")
end)
test("starts the moment the whole crew is in", function()
	local w = World()
	local G = bootRun(w, { member(1), member(2) }) G:boot()
	G:arrived(1) eq(G:tick(), nil)
	G:arrived(2) eq(G:tick(), "start")
	eq(w.store:get(C.MAP_RUNS, G.ticket.id).state, "live")
end)
test("starts without a no-show after ARRIVAL_WAIT", function()
	local w = World()
	local G = bootRun(w, { member(1), member(2), member(3) }) G:boot()
	G:arrived(1) G:arrived(2)
	w.t += C.ARRIVAL_WAIT - 1 eq(G:tick(), nil)
	w.t += 1 eq(G:tick(), "start")
end)
test("nobody ever arrives: closes after BOOT_GIVEUP", function()
	local w = World()
	local G = bootRun(w, { member(1) }) G:boot()
	w.t += C.BOOT_GIVEUP eq(G:tick(), "close")
end)
test("dropped player keeps their seat, can rejoin from the hub, marks stay fresh", function()
	local w = World()
	local G, runId, L = bootRun(w, { member(1), member(2) }) G:boot()
	G:arrived(1) G:arrived(2) G:tick()
	G:left(2)
	w.t += C.HEARTBEAT G:tick()
	eq(L:activeRun(2), runId)
	eq(L:rejoin("P2", 2), runId)
	yes(G:admit(2))
	G:arrived(2)
	eq(next(G:heldSeats()), nil)
end)
test("everyone gone for EMPTY_CLOSE: run closes and Rejoin stops offering it", function()
	local w = World()
	local G, runId, L = bootRun(w, { member(1) }) G:boot()
	G:arrived(1) G:tick()
	G:left(1)
	w.t += C.EMPTY_CLOSE - 1 eq(G:tick(), nil)
	w.t += 1 eq(G:tick(), "close")
	eq(L:activeRun(1), nil)
end)
test("finish sends the crew home together and leaves the crew to rebuild", function()
	local w = World()
	local G, runId, L = bootRun(w, { member(1), member(2, "Mage"), member(3, "Healer") }, { mode = "Hard" }) G:boot()
	G:arrived(1) G:arrived(2) G:arrived(3) G:tick()
	G:left(3) -- quit mid-run
	yes(G:finish({ { player = "P1", userId = 1 }, { player = "P2", userId = 2 } }))
	local home = w.sent[#w.sent]
	eq(home.runId, nil, "public hub") eq(#home.players, 2) eq(home.data.crew, G.ticket.crewId)
	local rec = w.store:get(C.MAP_CREW, G.ticket.crewId)
	eq(#rec.members, 2) eq(rec.mode, "Hard")
	eq(L:activeRun(1), nil, "no Rejoin after the run ended")
	yes(not G:admit(3), "ended run refuses late joiners")
end)
test("leader quit before the end: next player back leads", function()
	local w = World()
	local G = bootRun(w, { member(1), member(2) }) G:boot()
	G:arrived(1) G:arrived(2) G:tick() G:left(1)
	G:finish({ { player = "P2", userId = 2 } })
	eq(w.store:get(C.MAP_CREW, G.ticket.crewId).leader, 2)
end)

-- CrewReturn --------------------------------------------------------------------------
print("CrewReturn")
test("first back creates the crew, the rest join it, outsiders get nothing", function()
	local w = World()
	local G = bootRun(w, { member(1), member(2, "Shield") }, { mode = "Easy" }) G:boot()
	G:arrived(1) G:arrived(2) G:tick()
	G:finish({ { player = "P1", userId = 1 }, { player = "P2", userId = 2 } })
	local R = CrewReturn.new({ store = w.store, clock = w.clock })
	local a = R:arrive(2, G.ticket.crewId)
	eq(a.op, "create") eq(a.role, "Shield") eq(a.plan.mode, "Easy") eq(a.public, false)
	local b = R:arrive(1, G.ticket.crewId)
	eq(b.op, "join") eq(b.leader, 2)
	eq(R:arrive(77, G.ticket.crewId), nil, "spoofed TeleportData crew id")
	eq(R:arrive(1, string.rep("x", 200)), nil)
end)

-- Matchmaker --------------------------------------------------------------------------
print("Matchmaker")
local function hub(w, job)
	return {
		M = Matchmaker.new({ store = w.store, clock = w.clock, guid = w.guid, jobId = job }),
		L = launcher(w),
	}
end
local function party(id, ...)
	return { id = id, tower = "egypt", mode = "Medium", members = { ... } }
end
local function pollAll(hubs, runs)
	for _, h in hubs do
		for _, a in h.M:poll() do
			table.insert(runs, a)
		end
	end
end

test("four solo players on four servers land in one run straight away", function()
	local w = World()
	local hubs = { hub(w, "A"), hub(w, "B"), hub(w, "C"), hub(w, "D") }
	local roles = { "Warrior", "Mage", "Shield", "Healer" }
	for i, h in hubs do yes(h.M:enqueue(party("p" .. i, member(i, roles[i])))) w.t += 1 end
	local acts = {}
	pollAll(hubs, acts) pollAll(hubs, acts)
	eq(#acts, 4)
	for _, a in acts do eq(a.runId, acts[1].runId) end
	local t = w.store:get(C.MAP_RUNS, acts[1].runId)
	eq(#t.members, 4) eq(t.kind, "quick") eq(t.curse, 0)
end)
test("duo + solo wait for a 4th, then go as 3 after 20 s", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("duo", member(1), member(2, "Healer")))
	B.M:enqueue(party("solo", member(3, "Mage")))
	local acts = {}
	pollAll({ A, B }, acts) eq(#acts, 0)
	w.t += 20 pollAll({ A, B }, acts) pollAll({ A, B }, acts)
	eq(#acts, 2)
	eq(#w.store:get(C.MAP_RUNS, acts[1].runId).members, 3)
end)
test("a lone player goes alone after 60 s", function()
	local w = World()
	local A = hub(w, "A")
	A.M:enqueue(party("solo", member(1)))
	for _ = 1, 19 do w.t += 3 eq(#A.M:poll(), 0) end
	w.t += 3 eq(#A.M:poll(), 1)
end)
test("never overfills: trio + duo don't share a run", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("trio", member(1), member(2, "Mage"), member(3, "Healer")))
	w.t += 1
	B.M:enqueue(party("duo", member(4), member(5, "Shield")))
	local acts = {}
	w.t += 20 pollAll({ A, B }, acts) pollAll({ A, B }, acts)
	eq(#acts, 1) eq(acts[1].partyId, "trio")
end)
test("role preference: picks the party that brings a missing role", function()
	local w = World()
	local A, B, C2 = hub(w, "A"), hub(w, "B"), hub(w, "C")
	A.M:enqueue(party("lead", member(1, "Warrior"), member(2, "Warrior"), member(3, "Mage")))
	w.t += 1 B.M:enqueue(party("anotherWarrior", member(4, "Warrior")))
	w.t += 1 C2.M:enqueue(party("healer", member(5, "Healer")))
	local acts = {}
	pollAll({ A, B, C2 }, acts) pollAll({ A, B, C2 }, acts)
	local ids = {}
	for _, a in acts do ids[a.partyId] = a.runId end
	yes(ids.lead and ids.healer and ids.lead == ids.healer, "healer joined") eq(ids.anotherWarrior, nil)
end)
test("different difficulties never mix", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("med", member(1)))
	B.M:enqueue({ id = "hard", tower = "egypt", mode = "Hard", members = { member(2, "Mage") } })
	local acts = {}
	w.t += 40 pollAll({ A, B }, acts)
	w.t += 30 pollAll({ A, B }, acts)
	eq(#acts, 2) yes(acts[1].runId ~= acts[2].runId)
end)
test("cancel before a match: entry gone, nobody waits on it", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("a", member(1)))
	B.M:enqueue(party("b", member(2, "Mage"), member(3, "Healer"), member(4, "Shield")))
	eq(A.M:cancel("a"), "cancelled")
	local acts = {}
	w.t += 20 pollAll({ A, B }, acts) pollAll({ A, B }, acts)
	eq(#acts, 1) eq(acts[1].partyId, "b")
end)
test("cancel after the claim: told to go anyway (no half-empty surprise)", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("a", member(1)))
	w.t += 1
	B.M:enqueue(party("b", member(2, "Mage"), member(3, "Healer"), member(4, "Shield")))
	A.M:poll() -- A owns oldest, builds and claims both
	local r = B.M:cancel("b")
	yes(r ~= "cancelled", "too late, got " .. tostring(r))
end)
test("crashed server's entries are skipped after QP_STALE and expire", function()
	local w = World()
	local Dead, A = hub(w, "dead"), hub(w, "A")
	Dead.M:enqueue(party("ghost", member(1)))
	w.t += 1
	A.M:enqueue(party("real", member(2, "Mage")))
	-- Dead never polls again
	local acts = {}
	for _ = 1, 25 do w.t += 3 pollAll({ A }, acts) end
	eq(#acts, 1) eq(acts[1].partyId, "real")
	eq(#w.store:get(C.MAP_RUNS, acts[1].runId).members, 1)
end)
test("MemoryStore outage mid-search: nobody is lost, search resumes", function()
	local w = World()
	local A, B = hub(w, "A"), hub(w, "B")
	A.M:enqueue(party("a", member(1)))
	B.M:enqueue(party("b", member(2, "Mage")))
	w.down = true
	for _ = 1, 5 do w.t += 3 pollAll({ A, B }, {}) end
	w.down = false
	local acts = {}
	for _ = 1, 15 do w.t += 3 pollAll({ A, B }, acts) end
	eq(#acts, 2) eq(acts[1].runId, acts[2].runId)
end)
test("refuses full crews, closed towers and roleless players", function()
	local w = World()
	local A = hub(w, "A")
	yes(not A.M:enqueue(party("full", member(1), member(2), member(3), member(4))))
	yes(not A.M:enqueue({ id = "j", tower = "japan", mode = "Medium", members = { member(5) } }))
	yes(not A.M:enqueue(party("r", member(6, "Bard"))))
end)

-- soak: many servers, random parties, random cancels, racing polls
test("soak: 8 servers, 300 parties, no player in two runs, no run over 4, all placed", function()
	local w = World()
	local hubs = {}
	for i = 1, 8 do hubs[i] = hub(w, "S" .. i) end
	local roles = { "Warrior", "Mage", "Shield", "Healer" }
	math.randomseed(6)
	local rng = { NextInteger = function(_, a, b) return math.random(a, b) end, NextNumber = function() return math.random() end }
	local uid, queued, cancelled = 0, {}, {}
	local runOf, runSize, parties = {}, {}, 0
	local function addParty()
		local n = rng:NextInteger(1, 3)
		local members = {}
		for _ = 1, n do uid += 1 table.insert(members, member(uid, roles[rng:NextInteger(1, 4)])) end
		local h = hubs[rng:NextInteger(1, #hubs)]
		local modes = { "Easy", "Medium", "Hard" }
		local p = { id = "q" .. uid, tower = "egypt", mode = modes[rng:NextInteger(1, 3)], members = members }
		assert(h.M:enqueue(p))
		queued[p.id] = { hub = h, party = p, at = w.t }
		parties += 1
	end
	local waits, placed
	local function handle(a)
		local q = queued[a.partyId]
		assert(q, "go for unknown party " .. a.partyId)
		queued[a.partyId] = nil
		waits = (waits or 0) + (w.t - q.at) placed = (placed or 0) + 1
		for _, m in q.party.members do
			assert(runOf[m.userId] == nil, "player in two runs")
			runOf[m.userId] = a.runId
		end
		runSize[a.runId] = (runSize[a.runId] or 0) + #q.party.members
		assert(runSize[a.runId] <= 4, "run over 4")
	end
	for step = 1, 520 do
		w.t += 1
		if parties < 300 and rng:NextNumber() < 0.8 then addParty() end
		-- shuffle poll order so servers race
		local order = table.clone(hubs)
		for i = #order, 2, -1 do local j = rng:NextInteger(1, i) order[i], order[j] = order[j], order[i] end
		for _, h in order do
			if step % 3 == 0 then
				for _, a in h.M:poll() do handle(a) end
			end
		end
		if rng:NextNumber() < 0.03 then
			for id, q in queued do
				local r = q.hub.M:cancel(id)
				if r == "cancelled" then queued[id] = nil cancelled[id] = true else handle({ partyId = id, runId = r }) end
				break
			end
		end
	end
	local left = 0 for _ in queued do left += 1 end
	eq(left, 0, "parties still waiting")
	-- every run ticket matches who was sent
	for runId, n in runSize do
		eq(#w.store:get(C.MAP_RUNS, runId).members, n, "ticket roster = players sent")
	end
	local runs = 0 for _ in runSize do runs += 1 end
	local full = 0 for _, n in runSize do if n == 4 then full += 1 end end
	print(`       {parties} parties, {uid} players, {runs} runs ({full} full), avg wait {math.floor(waits / placed)} s, {w.ops} store ops`)
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then error("hub tests failed") end
