-- Save system tests (roadmap item 7), headless, from the repo root:
--   lune run sandbox/ascension_combat/tests/save.test.luau
-- A fake DataStore stands in for Roblox: JSON round trips, outages, writes that land but
-- report an error, UpdateAsync calling the transform twice, and several "servers" sharing
-- one store with a virtual clock.

local serde = require("@lune/serde")
local task = require("@lune/task")
local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local SaveSchema = H.require(ROOT .. "/server/Save/SaveSchema.luau")
local SaveStore = H.require(ROOT .. "/server/Save/SaveStore.luau")
local Collection = H.require(ROOT .. "/server/Save/Collection.luau")
local ChestService = H.require(ROOT .. "/server/Chests/ChestService.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")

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

math.randomseed(20261216)

---------------------------------------------------------------- fakes

local clock = 1_800_000_000
local function now()
	return clock
end
local function vwait(s: number)
	clock += s
	task.wait()
end

local function json(v)
	return if v == nil then nil else serde.decode("json", serde.encode("json", v))
end

-- A DataStore that behaves like Roblox's where it matters here.
local function fakeStore()
	local s = {
		rows = {},
		fail = 0, -- next N calls error before doing anything
		ghost = 0, -- next N writes land, then error anyway (ambiguous failure)
		down = false, -- every call errors
		double = false, -- run the transform twice (contention retry)
		reads = 0,
		writes = 0,
	}
	function s:UpdateAsync(key, fn)
		task.wait() -- every call yields, so servers interleave
		if self.down or self.fail > 0 then
			self.fail = math.max(0, self.fail - 1)
			error("502: fake DataStore outage")
		end
		local new = fn(self:raw(key), {})
		if self.double then
			new = fn(self:raw(key), {})
		end
		if new ~= nil then
			self.rows[key] = serde.encode("json", new) -- must survive JSON, like the real thing
			self.writes += 1
			if self.ghost > 0 then
				self.ghost -= 1
				error("timeout: write may have landed")
			end
		end
		return json(new)
	end
	function s:GetAsync(key)
		task.wait()
		self.reads += 1
		if self.down or self.fail > 0 then
			self.fail = math.max(0, self.fail - 1)
			error("502: fake DataStore outage")
		end
		local raw = self.rows[key]
		return if raw then serde.decode("json", raw) else nil
	end
	function s:RemoveAsync(key)
		self.rows[key] = nil
	end
	function s:raw(key)
		local r = self.rows[key]
		return if r then serde.decode("json", r) else nil
	end
	function s:put(key, value)
		self.rows[key] = serde.encode("json", value)
	end
	return s
end

local jobs = 0
local logs = {}
local function server(store, legacy, extra: { [string]: any }?)
	jobs += 1
	local opts = {
		store = store,
		legacy = legacy,
		jobId = "job" .. jobs,
		placeId = 1,
		now = now,
		wait = vwait,
		session = function()
			return tostring(math.random(1, 1e9))
		end,
		encode = function(v)
			return serde.encode("json", v)
		end,
		log = function(m)
			table.insert(logs, m)
		end,
	}
	for k, v in extra or {} do
		opts[k] = v
	end
	return SaveStore.new(opts)
end

local function count(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- the live build's first store, as its init.server.luau wrote it
local function legacyRecord()
	return {
		Inventory = { gear = { ["egypt:sword:khopesh-wings-lotus:epic"] = 1 }, slots = { Warrior = "egypt:sword:khopesh-wings-lotus:epic" } },
		DivineChests = 2, Ankhs = 900, Keys = 3, Tide = 3, Shadow = 1, Sun = 0, Best = 10, Gate = 1,
		Shards = 45, Wins = 4, Pity = 12, Tint = 2, Warrior = 1500, Mage = 0, Healer = 80, Shield = 0,
		Found3 = 1, WarriorRelic1 = 3, Dye3 = 1, Warriorskill = 2, Warriorult = 1, WarriorPick1 = 2,
	}
end

local rng = function()
	return math.random()
end

print("Save system")

---------------------------------------------------------------- schema

test("schema: one migration per version, defaults survive sanitize", function()
	eq(#SaveSchema.validate(), 0, "problems")
	local d = SaveSchema.sanitize(nil)
	eq(d.Marks, 0)
	eq(d.Warriorskill, 1)
	eq(d.CurseUnlock.rome, 0)
	yes(type(d.Inventory.gear) == "table" and type(d.Cosmetics.owned) == "table")
end)

test("sanitize: bad numbers, negatives and wrong types are fixed; unknown keys kept", function()
	local d = SaveSchema.sanitize({
		Marks = -50, Shards = 0 / 0, Keys = "7", MythicKeys = 2.9, Warrior = math.huge,
		Found7 = 1, MageRelic2 = 4, NewThing = { a = 1 }, fn = function() end,
		Inventory = { gear = { ["a:b:c:rare"] = 1, bad = 2 }, slots = { Mage = "a:b:c:rare", Healer = "notowned" } },
		ChestPity = { legendary = -3, mythic = 9 },
		DivineCurses = { 2, "x", 9 },
	})
	eq(d.Marks, 0, "negative")
	eq(d.Shards, 0, "NaN")
	eq(d.Keys, 0, "string")
	eq(d.MythicKeys, 2, "floored")
	eq(d.Warrior, 0, "inf")
	eq(d.Found7, 1, "unknown kept")
	eq(d.MageRelic2, 4)
	eq(d.NewThing.a, 1)
	eq(d.fn, nil, "function dropped")
	eq(d.Inventory.gear.bad, nil)
	eq(d.Inventory.slots.Mage, "a:b:c:rare")
	eq(d.Inventory.slots.Healer, nil, "slot for unowned item")
	eq(d.ChestPity.legendary, 0, "follows Pity")
	eq(d.ChestPity.mythic, 9)
	local moved = SaveSchema.sanitize({ Pity = 7, ChestPity = { legendary = 2, mythic = 1 } })
	eq(moved.ChestPity.legendary, 7, "old Treasury moved Pity only: Pity wins")
	eq(#d.DivineCurses, 2)
	eq(d.DivineCurses[2], 5, "curse capped")
end)

test("sanitize: an unfinishable chest reveal is dropped, a good one kept", function()
	local item = "egypt:sword:khopesh-wings-lotus:epic"
	local good = { hits = { { rarity = "rare" }, { rarity = "epic" } }, shown = 1, item = item, chest = "gilded" }
	local d = SaveSchema.sanitize({ Inventory = { gear = { [item] = 1 } }, ChestReveal = good })
	yes(d.ChestReveal ~= nil, "kept")
	d = SaveSchema.sanitize({ Inventory = { gear = {} }, ChestReveal = good })
	eq(d.ChestReveal, nil, "item not in Bag")
	d = SaveSchema.sanitize({ Inventory = { gear = { [item] = 1 } }, ChestReveal = { hits = {}, shown = 0, item = item } })
	eq(d.ChestReveal, nil, "no hits")
end)

test("migration 0 -> 1 imports the live build's save", function()
	local d = assert(SaveSchema.upgrade(legacyRecord(), nil))
	eq(d.Marks, 900, "Ankhs -> Marks")
	eq(d.Ankhs, nil)
	eq(d.ChestPity.legendary, 12)
	eq(d.ChestPity.mythic, 0)
	eq(d.Pity, 12)
	eq(d.CurseUnlock.egypt, 3, "highest aura layer")
	eq(#d.DivineCurses, 2)
	eq(d.ChestsOpened, 1, "has one item")
	eq(d.Inventory.slots.Warrior, "egypt:sword:khopesh-wings-lotus:epic")
	eq(d.Found3, 1)
	eq(d.WarriorRelic1, 3)
	eq(d.WarriorPick1, 2)
	eq(d.Warriorskill, 2)
	-- both wallets present: Marks wins
	local both = legacyRecord()
	both.Marks = 50
	eq(assert(SaveSchema.upgrade(both, 0)).Marks, 50)
end)

test("a save from a newer build is refused, not downgraded", function()
	local d, why = SaveSchema.upgrade({ Marks = 5 }, SaveSchema.VERSION + 1)
	eq(d, nil)
	eq(why, "newer")
end)

---------------------------------------------------------------- load / save

test("new player: defaults, locked, written as current version", function()
	local store = fakeStore()
	local s = server(store, fakeStore())
	local p = assert(s:load(101))
	eq(p.data.Marks, 0)
	local rec = store:raw("p101")
	eq(rec.v, SaveSchema.VERSION)
	eq(rec.meta.lock.job, s.opts.jobId)
	yes(rec.meta.created > 0)
	p.data.Marks = 250
	yes(s:release(p), "release")
	rec = store:raw("p101")
	eq(rec.data.Marks, 250)
	eq(rec.meta.lock, nil, "unlocked")
	yes(not p.active)
	yes(not s:save(p), "no writes after release")
end)

test("old store is imported once and never written", function()
	local store, legacy = fakeStore(), fakeStore()
	legacy:put("p202", legacyRecord())
	local before = legacy.rows.p202
	local s = server(store, legacy)
	local p = assert(s:load(202))
	yes(p.imported, "imported")
	eq(p.data.Marks, 900)
	eq(p.data.CurseUnlock.egypt, 3)
	p.data.Marks = 100
	s:release(p)
	eq(legacy.rows.p202, before, "legacy untouched")
	local reads = legacy.reads
	local p2 = assert(server(store, legacy):load(202))
	eq(legacy.reads, reads, "not read again")
	eq(p2.data.Marks, 100, "new store wins")
	yes(not p2.imported)
end)

test("if the old store can't be read, no fresh save is created over it", function()
	local store, legacy = fakeStore(), fakeStore()
	legacy:put("p203", legacyRecord())
	legacy.down = true
	local p, why = server(store, legacy):load(203)
	eq(p, nil)
	eq(why, "error")
	eq(store:raw("p203"), nil, "nothing written")
	legacy.down = false
	local p2 = assert(server(store, legacy):load(203))
	eq(p2.data.Marks, 900, "imported once it's back")
end)

test("a newer-version record isn't loaded or touched", function()
	local store = fakeStore()
	store:put("p204", { v = SaveSchema.VERSION + 1, data = { Marks = 77 }, meta = {} })
	local p, why = server(store):load(204)
	eq(p, nil)
	eq(why, "newer")
	eq(store:raw("p204").data.Marks, 77)
end)

test("a corrupt record is refused and left as it is", function()
	local store = fakeStore()
	store:put("p205", { v = 1, data = "oops" })
	local p, why = server(store):load(205)
	eq(p, nil)
	eq(why, "corrupt")
	eq(store:raw("p205").data, "oops")
end)

test("Instances, functions and NaN never reach the store", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(206))
	p.data.Bad = { f = function() end, n = 0 / 0, ok = 3 }
	p.data.Pos = H.Vector3.new(1, 2, 3)
	yes(s:commit(p), "commit")
	local rec = store:raw("p206")
	eq(rec.data.Bad.ok, 3)
	eq(rec.data.Bad.f, nil)
	eq(rec.data.Pos, nil)
end)

---------------------------------------------------------------- retries

test("outage: retries with backoff, then lands", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(301))
	p.data.Marks = 10
	store.fail = 3
	yes(s:commit(p), "landed after 3 failures")
	eq(store:raw("p301").data.Marks, 10)
end)

test("long outage: save fails, data stays in memory, next save lands", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(302))
	p.data.Marks = 40
	store.down = true
	yes(not s:commit(p), "fails while down")
	yes(p.active, "still active")
	store.down = false
	p.data.Marks += 5
	yes(s:commit(p))
	eq(store:raw("p302").data.Marks, 45)
end)

test("write that lands but reports an error is retried safely", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(303))
	p.data.Shards = 12
	store.ghost = 1
	yes(s:commit(p))
	eq(store:raw("p303").data.Shards, 12)
	yes(not p.lost, "retry still owns the lock")
end)

test("UpdateAsync running the transform twice changes nothing", function()
	local store = fakeStore()
	store.double = true
	local s = server(store)
	local p = assert(s:load(304))
	p.data.Marks = 3
	yes(s:commit(p))
	eq(store:raw("p304").data.Marks, 3)
	eq(store:raw("p304").meta.loads, 1, "load counted once")
end)

test("request budget: waits instead of erroring", function()
	local store = fakeStore()
	local budget = 0
	local s = server(store, nil, {
		budget = function()
			budget += 1
			return if budget > 3 then 10 else 0
		end,
	})
	local t0 = clock
	assert(s:load(305))
	yes(clock - t0 >= 3, "waited for budget")
end)

test("saves of one player never overlap", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(306))
	local done = 0
	for i = 1, 5 do
		task.spawn(function()
			p.data.Marks = i
			s:commit(p)
			done += 1
		end)
	end
	while done < 5 do
		task.wait()
	end
	eq(store:raw("p306").data.Marks, 5, "last state wins")
	eq(p.saves, 5)
end)

---------------------------------------------------------------- session lock

test("second server waits for the first to release, then gets its final save", function()
	local store = fakeStore()
	local a, b = server(store), server(store)
	local pa = assert(a:load(401))
	pa.data.Marks = 500
	local pb
	task.spawn(function()
		pb = b:load(401)
	end)
	task.wait()
	task.wait()
	yes(pb == nil, "b is waiting")
	pa.data.Marks = 650 -- last change on A, made while B waits
	yes(a:release(pa))
	while pb == nil do
		task.wait()
	end
	eq(pb.data.Marks, 650)
	yes(not pb.stole, "clean hand-over")
end)

test("hung server: lock taken after LOCK_WAIT, old server's writes refused and told", function()
	local store = fakeStore()
	local a, b = server(store), server(store)
	local pa = assert(a:load(402))
	pa.data.Marks = 100
	yes(a:commit(pa))
	pa.data.Marks = 999 -- unsaved on A when it hangs
	local lostCalled = false
	pa.onLost = function()
		lostCalled = true
	end
	local t0 = clock
	local pb = assert(b:load(402))
	yes(pb.stole, "stole")
	yes(clock - t0 >= SaveStore.LOCK_WAIT, "waited first")
	eq(pb.data.Marks, 100, "last good save")
	-- A wakes up and tries to save
	yes(not a:save(pa), "A refused")
	task.wait()
	yes(pa.lost and lostCalled, "A told to stop")
	eq(store:raw("p402").data.Marks, 100, "A didn't overwrite")
	pb.data.Marks = 120
	yes(b:commit(pb))
	eq(store:raw("p402").data.Marks, 120)
end)

test("crashed server (lock not refreshed for LOCK_STALE): taken at once", function()
	local store = fakeStore()
	local a = server(store)
	local pa = assert(a:load(403))
	pa.data.Marks = 30
	a:commit(pa)
	clock += SaveStore.LOCK_STALE + 1
	local t0 = clock
	local pb = assert(server(store):load(403))
	yes(pb.stole)
	yes(clock - t0 < 2, "no waiting")
	eq(pb.data.Marks, 30)
end)

test("autosave refreshes the lock so a live server isn't treated as crashed", function()
	local store = fakeStore()
	local a = server(store)
	local pa = assert(a:load(404))
	for _ = 1, 5 do
		clock += 60
		yes(a:commit(pa))
	end
	eq(store:raw("p404").meta.lock.at, clock)
end)

test("same server, player rejoins before the release lands: waits, no double load", function()
	local store = fakeStore()
	local a = server(store)
	local p1 = assert(a:load(405))
	p1.data.Marks = 8
	local _, why = a:load(405)
	eq(why, "busy")
	local released = false
	task.spawn(function()
		released = a:release(p1)
	end)
	local p2 = assert(a:load(405))
	yes(released)
	eq(p2.data.Marks, 8)
end)

test("release fails (outage at shutdown): next load takes over with the last good save", function()
	local store = fakeStore()
	local a = server(store)
	local pa = assert(a:load(407))
	pa.data.Marks = 60
	a:commit(pa)
	pa.data.Marks = 61
	store.down = true
	yes(not a:release(pa), "release failed")
	store.down = false
	yes(a.profiles[407] == nil, "dropped locally")
	local t0 = clock
	local pb = assert(server(store):load(407))
	yes(clock - t0 >= SaveStore.LOCK_WAIT, "waited for the stuck lock")
	eq(pb.data.Marks, 60)
end)

test("two servers racing to load: one gets it, the other waits its turn", function()
	local store = fakeStore()
	local a, b = server(store), server(store)
	local pa, pb
	task.spawn(function()
		pa = a:load(406)
	end)
	task.spawn(function()
		pb = b:load(406)
	end)
	while pa == nil and pb == nil do
		task.wait()
	end
	local first = pa or pb
	local firstServer = if pa then a else b
	first.data.Marks = 77
	firstServer:release(first)
	while pa == nil or pb == nil do
		task.wait()
	end
	local second = if first == pa then pb else pa
	eq(second.data.Marks, 77)
	yes(not second.stole)
end)

---------------------------------------------------------------- chests

local function openChest(s, p, role)
	local r = ChestService.open(p.data, role, "gilded", "godKey", rng)
	assert(r.ok, r.reason)
	Collection.refresh(p.data, now(), { p.data.ChestReveal.item })
	return r
end

test("chest opened and committed, server crashes mid-reveal: item kept, key spent, reveal resumes", function()
	local store = fakeStore()
	local a = server(store)
	local pa = assert(a:load(501))
	pa.data.Keys = 2
	openChest(a, pa, "Warrior")
	local item = pa.data.ChestReveal.item
	yes(a:commit(pa), "commit before the reveal")
	ChestService.hit(pa.data) -- one hit shown, then the server dies
	clock += SaveStore.LOCK_STALE + 1
	local pb = assert(server(store):load(501))
	eq(pb.data.Keys, 1)
	eq(pb.data.Inventory.gear[item], 1)
	eq(pb.data.ChestsOpened, 1)
	local resume = assert(ChestService.resume(pb.data))
	eq(resume.shown, 0, "resumes from the saved point")
	local last
	for _ = 1, resume.hits do
		last = ChestService.hit(pb.data)
	end
	eq(last.item, item, "same item, no re-roll")
	eq(pb.data.ChestReveal, nil)
end)

test("chest opened but not saved, server crashes: key back, no item (no dupe, no loss)", function()
	local store = fakeStore()
	local a = server(store)
	local pa = assert(a:load(502))
	pa.data.Keys = 1
	a:commit(pa)
	openChest(a, pa, "Mage")
	clock += SaveStore.LOCK_STALE + 1
	local pb = assert(server(store):load(502))
	eq(pb.data.Keys, 1)
	eq(count(pb.data.Inventory.gear), 0)
	eq(pb.data.ChestReveal, nil)
	eq(pb.data.ChestsOpened, 0)
end)

test("crash fuzz: 300 random crashes around chest opens never dupe or lose", function()
	local store = fakeStore()
	for i = 1, 300 do
		local id = 10_000 + i
		local a = server(store)
		local pa = assert(a:load(id))
		pa.data.Keys = math.random(1, 4)
		a:commit(pa)
		local keys0 = pa.data.Keys
		local opens = 0
		local crash = math.random(1, 4) -- 1 before commit, 2 commit fails, 3 after commit, 4 lock stolen
		for _ = 1, math.random(1, keys0) do
			openChest(a, pa, "Healer")
			if crash == 2 then
				store.down = true
			end
			if crash ~= 1 then
				a:commit(pa)
			end
			store.down = false
			ChestService.skip(pa.data)
			opens += 1
		end
		if crash == 4 then
			local pb = assert(server(store, nil, { lockWait = 0 }):load(id))
			pb.data.Marks = 1
			yes(not a:commit(pa), `case {i}: old server refused`)
		end
		clock += SaveStore.LOCK_STALE + 1
		local pc = assert(server(store):load(id))
		local d = pc.data
		local spent = keys0 - d.Keys
		eq(spent, d.ChestsOpened, `case {i}: keys spent vs chests opened`)
		local owned, shards = count(d.Inventory.gear), d.Shards
		yes(owned >= 1 or spent == 0, `case {i}: a spent key has an item`)
		yes(owned <= spent, `case {i}: no more items than keys`)
		if crash == 1 or crash == 2 then
			eq(spent, 0, `case {i}: nothing landed`)
		else
			eq(spent, opens, `case {i}: everything landed`)
		end
		yes(shards >= 0)
	end
end)

---------------------------------------------------------------- receipts

test("Robux receipt granted once, even when Roblox retries", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(601))
	local applied = 0
	local function apply(d)
		applied += 1
		d.Cosmetics.owned.dye_gold = 1
	end
	yes(s:grant(p, "R1", apply))
	yes(s:grant(p, "R1", apply))
	eq(applied, 1)
	s:release(p)
	-- Roblox retries the same receipt on a later server: still applied only once
	local s2 = server(store)
	local p2 = assert(s2:load(601))
	eq(p2.data.Cosmetics.owned.dye_gold, 1)
	yes(table.find(p2.receipts, "R1") ~= nil, "receipt id saved")
	yes(s2:grant(p2, "R1", apply))
	eq(applied, 1)
end)

test("receipt whose save fails: not granted to Roblox, not applied twice on retry", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(602))
	local applied = 0
	local function apply(d)
		applied += 1
		d.Cosmetics.owned.aura_violet = 1
	end
	store.down = true
	yes(not s:grant(p, "R2", apply), "NotProcessedYet")
	store.down = false
	yes(s:grant(p, "R2", apply), "granted on retry")
	eq(applied, 1)
end)

test("receipt list keeps the newest 100", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(603))
	for i = 1, 105 do
		table.insert(p.receipts, "X" .. i)
	end
	s:grant(p, "LAST", function() end)
	eq(#p.receipts, SaveStore.MAX_RECEIPTS)
	eq(p.receipts[#p.receipts], "LAST")
end)

---------------------------------------------------------------- the rest

test("saveAll releases every player (shutdown)", function()
	local store = fakeStore()
	local s = server(store)
	for id = 701, 704 do
		local p = assert(s:load(id))
		p.data.Wins = id
	end
	eq(s:saveAll(true), 4)
	for id = 701, 704 do
		local rec = store:raw("p" .. id)
		eq(rec.data.Wins, id)
		eq(rec.meta.lock, nil)
	end
	eq(next(s.profiles), nil)
end)

test("oversized save is not written (4 MB limit)", function()
	local store = fakeStore()
	local s = server(store)
	local p = assert(s:load(705))
	p.data.Huge = string.rep("x", SaveStore.MAX_BYTES + 10)
	yes(not s:commit(p))
	eq(store:raw("p705").data.Huge, nil)
end)

test("erase removes the save", function()
	local store = fakeStore()
	local s = server(store)
	s:release(assert(s:load(706)))
	yes(s:erase(706))
	eq(store:raw("p706"), nil)
end)

test("collection: a set completes once every variant at that rarity is owned", function()
	local d = SaveSchema.sanitize(nil)
	local tower, kit = ChestLoot.BASES[1].tower, ChestLoot.BASES[1].kit
	local items = {}
	for _, b in ChestLoot.BASES do
		if b.tower == tower and b.kit == kit then
			table.insert(items, ChestLoot.id(b, "legendary"))
		end
	end
	for i = 1, #items - 1 do
		d.Inventory.gear[items[i]] = 1
	end
	eq(#Collection.refresh(d, 5, items), 0, "one missing")
	d.Inventory.gear[items[#items]] = 1
	local done = Collection.refresh(d, 6, { items[#items] })
	eq(done[1], `{tower}:{kit}:legendary`)
	eq(d.Sets[done[1]], 6)
	eq(#Collection.refresh(d, 7), 0, "only once")
	local owned, size = Collection.progress(d, done[1])
	eq(owned, size)
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("save tests failed")
end
