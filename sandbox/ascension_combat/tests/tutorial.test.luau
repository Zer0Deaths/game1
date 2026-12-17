-- First Ascent tutorial (roadmap item 11), run headless from the repo root:
--   lune run sandbox/ascension_combat/tests/tutorial.test.luau
-- Vault: Ascension/Design/First Ascent Tutorial.md. Covers the saved progress rules
-- (TutorialService), the save field (SaveSchema), the free first chest (ChestService.grant)
-- and The Threshold room on the real combat core (ThresholdDirector).

local H = require("./harness")
local ROOT = "sandbox/ascension_combat/src"
local V = H.Vector3.new
local CombatService = H.server("CombatService")
local Config = H.shared("Config")
local ChestConfig = H.require(ROOT .. "/shared/Chests/ChestConfig.luau")
local ChestLoot = H.require(ROOT .. "/shared/Chests/ChestLoot.luau")
local ChestService = H.require(ROOT .. "/server/Chests/ChestService.luau")
local SaveSchema = H.require(ROOT .. "/server/Save/SaveSchema.luau")
local TutorialConfig = H.require(ROOT .. "/shared/Tutorial/TutorialConfig.luau")
local TutorialService = H.require(ROOT .. "/server/Tutorial/TutorialService.luau")
local Director = H.require(ROOT .. "/server/Tutorial/ThresholdDirector.luau")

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
local function eq(a, b, msg: string?)
	if a ~= b then
		error(`{msg or "expected equal"}: got {tostring(a)}, want {tostring(b)}`, 2)
	end
end
local function yes(c, msg: string?)
	if not c then
		error(msg or "expected true", 2)
	end
end

math.randomseed(20261217)
local rng = function()
	return math.random()
end
local RANK = ChestConfig.RANK

local function fresh()
	return SaveSchema.sanitize(nil)
end
-- a save sitting on step n
local function at(n: number)
	local d = fresh()
	d.Tutorial.step = n
	return d
end

------------------------------------------------------------------- a fake world

local function world(role: string?, step: number?)
	local w = { t = 100, events = {}, tut = {}, results = {}, ids = 100 }
	w.adapter = {
		now = function()
			return w.t
		end,
		emit = function(kind, payload, onlyTo)
			table.insert(w.events, { kind = kind, p = payload, to = onlyTo })
			if kind == "tutorial" then
				table.insert(w.tut, payload)
			end
			if w.dir then
				w.dir:event(kind, payload)
			end
		end,
		position = function(e)
			return e.pos
		end,
		facing = function(e)
			return e.facing
		end,
		halfPing = function()
			return 0
		end,
		grantMotion = function() end,
		setEnemyPosition = function() end,
		knockback = function() end,
		onDeath = function() end,
	}
	w.cs = CombatService.new(w.adapter)
	w.d = at(step or 1)
	w.role = role or "Warrior"
	w.me = w.cs:addPlayer(1, w.role, { pos = V(0, 0, 0) })
	w.dir = Director.new(w.cs, {
		player = 1,
		role = w.role,
		data = function()
			return w.d
		end,
		nextId = function()
			w.ids += 1
			return w.ids
		end,
		rng = rng,
		onResult = function(r)
			table.insert(w.results, r)
		end,
	})
	function w.run(seconds: number)
		local steps = math.max(1, math.floor(seconds * 60 + 0.5))
		for _ = 1, steps do
			w.t += seconds / steps
			w.cs:step()
			w.dir:tick()
		end
	end
	function w.press(button: string)
		w.t += 0.001
		return w.cs:intent(1, "press", button, #w.events + 1, w.t, nil)
	end
	function w.release(button: string)
		w.t += 0.001
		return w.cs:intent(1, "release", button, 0, w.t, nil)
	end
	function w.step(): number
		return w.d.Tutorial.step
	end
	function w.foes(tag: string): { any }
		local out = {}
		for id, t in w.dir.foes do
			local e = w.cs:get(id)
			if t == tag and e then
				table.insert(out, e)
			end
		end
		return out
	end
	function w.kill(e: any)
		w.cs:applyDamage(w.me, e, e.hp + 1, nil, nil)
	end
	function w.lastTut(kind: string): any
		for i = #w.tut, 1, -1 do
			if w.tut[i].kind == kind then
				return w.tut[i]
			end
		end
		return nil
	end
	w.dir:begin()
	return w
end

print("save field")

test("a brand-new save starts the tutorial at step 0", function()
	local d = fresh()
	eq(d.Tutorial.step, 0)
	eq(d.Tutorial.done, false)
	eq(d.Tutorial.chest, false)
	yes(TutorialService.shouldRun(d), "new players go to The Threshold")
end)

test("a save from before the tutorial counts as done (veterans never see it)", function()
	for _, old in { { Warrior = 50 }, { ChestsOpened = 2 }, { Best = 3 }, { Inventory = { gear = { ["egypt:khopesh:1:rare"] = 1 }, slots = {} } } } do
		local d = SaveSchema.sanitize(old)
		eq(d.Tutorial.done, true)
		eq(d.Tutorial.chest, true, "no free chest for a veteran")
		eq(TutorialService.shouldRun(d), false)
	end
end)

test("an empty old save with no play is a new player", function()
	local d = SaveSchema.sanitize({ Marks = 0, Created = 1765000000 })
	eq(d.Tutorial.done, false)
end)

test("progress survives a save and junk is cleaned", function()
	local d = fresh()
	d.Tutorial.step = 6
	d.Tutorial.hints = { amber = 1, bad = "x" }
	local again = SaveSchema.sanitize(SaveSchema.plain(d))
	eq(again.Tutorial.step, 6)
	eq(again.Tutorial.hints.amber, 1)
	eq(again.Tutorial.hints.bad, nil)
	local junk = SaveSchema.sanitize({ Tutorial = { step = 99, done = "yes", item = 5 } })
	eq(junk.Tutorial.step, 10)
	eq(junk.Tutorial.done, false)
	eq(junk.Tutorial.item, "")
	-- a started tutorial with some XP is NOT re-marked as a veteran
	local mid = SaveSchema.sanitize({ Warrior = 40, Tutorial = { step = 4 } })
	eq(mid.Tutorial.done, false)
	eq(mid.Tutorial.step, 4)
end)

print("steps")

test("a crew invite skips the prologue for good, hints on, no chest", function()
	local d = fresh()
	eq(TutorialService.shouldRun(d, true), false)
	local out = TutorialService.joinedByInvite(d)
	yes(out.changed)
	eq(out.funnel, TutorialConfig.FUNNEL_SKIP)
	eq(d.Tutorial.done, true)
	eq(d.Tutorial.firstRun, true)
	eq(d.Tutorial.chest, false)
	eq(d.ChestsOpened, 0, "their first real chest keeps the first-chest rule")
end)

test("role pick: only the four roles, then step 1, funnel 2", function()
	local d = fresh()
	eq(TutorialService.pickRole(d, "Ninja").ok, false)
	eq(TutorialService.pickRole(d, 3).ok, false)
	local out = TutorialService.pickRole(d, "Healer")
	yes(out.ok)
	eq(out.funnel, 2)
	eq(out.funnelName, "Role picked")
	eq(d.Tutorial.step, 1)
end)

test("a step can't be completed out of order", function()
	local d = at(2)
	eq(TutorialService.complete(d, "chest").ok, false)
	eq(TutorialService.complete(d, "move").ok, false)
	yes(TutorialService.complete(d, "attack").ok)
	eq(d.Tutorial.step, 3)
end)

test("prompt shows the role's own trick and SKIP only from step 3", function()
	eq(TutorialService.prompt(at(2), "Mage").canSkip, false)
	eq(TutorialService.prompt(at(3), "Mage").canSkip, true)
	local p = TutorialService.prompt(at(5), "Shield")
	eq(p.prompt, TutorialConfig.TRICKS.Shield.prompt)
	eq(p.button, "skill")
	eq(TutorialService.prompt(at(4), "Mage").button, "dodge")
	local done = fresh()
	done.Tutorial.done = true
	eq(TutorialService.prompt(done, "Mage"), nil)
end)

test("skip: refused before the first fight, then done with no chest", function()
	local d = at(2)
	eq(TutorialService.skip(d).ok, false)
	d.Tutorial.step = 3
	local out = TutorialService.skip(d)
	yes(out.ok)
	eq(out.funnel, TutorialConfig.FUNNEL_SKIP)
	eq(d.Tutorial.done, true)
	eq(d.Tutorial.skipped, true)
	eq(d.Tutorial.chest, false)
	eq(d.Tutorial.firstRun, true)
	eq(TutorialService.skip(d).ok, false, "can't skip twice")
end)

print("the free chest")

test("ChestService.grant is free and still follows the first-chest rule", function()
	for _ = 1, 300 do
		local d = fresh()
		d.Marks = 0
		local out = ChestService.grant(d, "Warrior", "wayfarer", rng)
		yes(out.ok, out.reason)
		eq(d.Marks, 0, "costs nothing")
		local r = d.ChestReveal.rarity
		yes(RANK[r] >= RANK.rare and RANK[r] <= RANK.epic, "first chest is Rare or Epic, got " .. r)
		eq(d.ChestsOpened, 1)
	end
	local d = fresh()
	ChestService.grant(d, "Warrior", "wayfarer", rng)
	eq(ChestService.grant(d, "Warrior", "wayfarer", rng).ok, false, "not while a reveal is open")
	eq(ChestService.grant(fresh(), "Warrior", "nope", rng).ok, false)
end)

test("the prologue chest: only on step 8, once ever, any weapon or armour", function()
	eq(TutorialService.grantChest(at(7), "Mage", rng).ok, false)
	local kinds = {}
	for _ = 1, 200 do
		local d = at(8)
		local out = TutorialService.grantChest(d, "Mage", rng)
		yes(out.ok, out.reason)
		eq(d.Tutorial.chest, true)
		eq(d.Tutorial.item, d.ChestReveal.item)
		local card = ChestLoot.describe(d.Tutorial.item)
		kinds[card.type or "?"] = true
		-- asking again (a rejoin) resumes the same reveal, no second chest
		local again = TutorialService.grantChest(d, "Mage", rng)
		yes(again.ok and again.resume, "resumes")
		eq(d.ChestsOpened, 1)
	end
	local n = 0
	for _ in kinds do
		n += 1
	end
	yes(n >= 3, "items come from many kinds, got " .. n)
end)

test("chest done only after the last seal; then equip or keep", function()
	local d = at(8)
	TutorialService.grantChest(d, "Warrior", rng)
	eq(TutorialService.chestFinished(d).ok, false, "seals still closed")
	for _ = 1, ChestConfig.HITS do
		ChestService.hit(d)
	end
	local out = TutorialService.chestFinished(d)
	yes(out.ok)
	eq(d.Tutorial.step, 9)
	eq(TutorialService.answerCard(d, "equip", "egypt:not:mine:rare").ok, false)
	eq(TutorialService.answerCard(d, "sell").ok, false)
	yes(TutorialService.answerCard(d, "keep").ok)
	eq(d.Tutorial.step, 10)
	local last = TutorialService.startClimb(d)
	yes(last.ok)
	eq(last.funnelName, "Climb started")
	eq(d.Tutorial.done, true)
	eq(d.Tutorial.firstRun, true)
end)

test("equip counts only for the chest's own item", function()
	local d = at(8)
	TutorialService.grantChest(d, "Warrior", rng)
	ChestService.skip(d)
	TutorialService.chestFinished(d)
	yes(TutorialService.answerCard(d, "equip", d.Tutorial.item).ok)
end)

print("first run and lobby")

test("hints: first run only, at most twice each, off after the run", function()
	local d = fresh()
	eq(TutorialService.canHint(d, "amber"), false, "not before the climb")
	d.Tutorial.done, d.Tutorial.firstRun = true, true
	yes(TutorialService.shown(d, "amber").ok)
	yes(TutorialService.shown(d, "amber").ok)
	eq(TutorialService.canHint(d, "amber"), false, "twice is the limit")
	yes(TutorialService.canHint(d, "god"))
	eq(TutorialService.canHint(d, "made-up"), false)
	TutorialService.runEnded(d)
	eq(TutorialService.canHint(d, "god"), false)
end)

test("lobby guide: web, then loadout, then climb, each once", function()
	local d = fresh()
	eq(TutorialService.lobbyGuide(d, 1, true), nil, "not during the tutorial")
	d.Tutorial.done = true
	eq(TutorialService.lobbyGuide(d, 0, false), "climb", "nothing to spend: straight to climb")
	eq(TutorialService.lobbyGuide(d, 1, true), "web")
	TutorialService.guided(d, "web")
	eq(TutorialService.lobbyGuide(d, 1, true), "loadout")
	TutorialService.guided(d, "loadout")
	TutorialService.guided(d, "climb")
	eq(TutorialService.lobbyGuide(d, 3, true), nil)
	eq(TutorialService.guided(d, "web").ok, false, "once")
end)

test("hint watcher: three hits in a row means amber; a dodge resets it; idle skill", function()
	local wt = TutorialService.watch(1, 0)
	eq(wt:event("hit", { to = 1, kind = "damage", amount = 10, move = "E_HuskSwing" }), nil)
	eq(wt:event("hit", { to = 1, kind = "perfect", amount = 0 }), nil)
	eq(wt:event("hit", { to = 1, kind = "damage", amount = 10, move = "E_HuskSwing" }), nil)
	eq(wt:event("hit", { to = 1, kind = "damage", amount = 10, move = "E_HuskSwing" }), nil)
	eq(wt:event("hit", { to = 1, kind = "damage", amount = 10, move = "E_HuskSwing" }), "amber")
	eq(wt:event("down", { id = 1 }), "revive")
	eq(wt:tick(10, true, false), nil)
	eq(wt:tick(31, true, false), "skill")
	eq(wt:tick(60, true, false), nil, "pulses once")
	eq(TutorialService.runHint("wipeEarly", 3), "easy")
	eq(TutorialService.runHint("wipeEarly", 8), nil)
end)

print("The Threshold room")

test("move: done after 12 studs", function()
	local w = world("Warrior", 1)
	w.me.pos = V(0, 0, -8)
	w.run(0.1)
	eq(w.step(), 1)
	w.me.pos = V(0, 0, -13)
	w.run(0.1)
	eq(w.step(), 2)
	eq(#w.foes("scarab"), 3, "the scarabs come in")
	eq(w.results[1].funnelName, "Moved")
end)

test("attack: three scarabs, done when all three die", function()
	local w = world("Warrior", 2)
	local s = w.foes("scarab")
	w.kill(s[1])
	w.kill(s[2])
	eq(w.step(), 2)
	w.kill(s[3])
	eq(w.step(), 3)
	yes(w.dir.stepState.jackal, "lock step set up")
end)

test("lock-on: the jackal must be targeted with NEXT before it counts", function()
	local w = world("Warrior", 3)
	local jackal = w.cs:get(w.dir.stepState.jackal)
	w.me.pos = jackal.pos + V(0, 0, 6)
	w.kill(jackal)
	eq(w.step(), 3, "killed without switching")
	local again = w.cs:get(w.dir.stepState.jackal)
	yes(again and again ~= jackal, "a new jackal")
	yes(w.cs:intent(1, "lock", again.id, 0, w.t, nil))
	w.run(0.05)
	w.kill(again)
	eq(w.step(), 4)
end)

test("dodge: the first slam holds at the telegraph until DODGE, then can't hurt", function()
	local w = world("Warrior", 4)
	local guard = w.cs:get(w.dir.stepState.guard)
	w.me.pos = guard.pos + V(0, 0, 6)
	w.run(5)
	yes(w.dir.stepState.holding, "hold placed")
	yes(w.lastTut("hold"), "client told to hold the amber ring")
	local hp = w.me.hp
	w.run(5)
	eq(w.me.hp, hp, "no slam while it waits")
	eq(guard.run, nil)
	w.press("dodge")
	w.run(0.5)
	eq(w.me.hp, hp, "the held slam lands inside the dodge")
	yes(w.lastTut("release"))
	eq(w.step(), 4, "the held one doesn't count: one real dodge does")
end)

test("dodge: one real dodge through an unfrozen slam finishes the step", function()
	local w = world("Warrior", 4)
	local guard = w.cs:get(w.dir.stepState.guard)
	w.me.pos = guard.pos + V(0, 0, 6)
	w.run(5)
	w.press("dodge")
	w.run(0.2)
	-- wait for the next real slam to start, then dodge just before it lands
	local started = nil
	for _ = 1, 600 do
		w.run(1 / 60)
		if guard.run and guard.run.def.id == "T_GuardSlam" then
			started = w.t
			break
		end
	end
	yes(started, "the guard slams on its own after the hold")
	w.me.pos = guard.pos + V(0, 0, 6) -- (the dash in tests doesn't move; iframes do the work)
	w.run(1.3 - 0.25)
	w.press("dodge")
	w.run(0.6)
	eq(w.step(), 5)
end)

test("taking the slam doesn't pass the step, and nobody dies in the prologue", function()
	local w = world("Warrior", 4)
	local guard = w.cs:get(w.dir.stepState.guard)
	w.me.pos = guard.pos + V(0, 0, 6)
	w.run(5)
	w.press("dodge")
	w.run(0.5)
	for _ = 1, 6 do
		w.run(3) -- stand in every slam
	end
	eq(w.step(), 4)
	yes(not w.me.down and w.me.hp > 0, "can't go down")
	w.cs:applyDamage(guard, w.me, 99999, nil, nil)
	yes(not w.me.down and w.me.hp >= 1, "the floor holds")
	w.run(0.05)
	eq(w.me.hp, w.me.stats.maxHp, "refilled")
end)

test("Warrior trick: the guard can't die until a parry", function()
	local w = world("Warrior", 5)
	local guard = w.cs:get(w.dir.stepState.guard)
	w.cs:applyDamage(w.me, guard, 99999, nil, nil)
	yes(w.cs:get(guard.id), "floored at 1 HP")
	eq(w.step(), 5)
	w.me.pos = guard.pos + V(0, 0, 6)
	local parried = false
	for _ = 1, 600 do
		w.run(1 / 60)
		if guard.run and guard.run.def.id == "T_GuardSlam" and not parried then
			w.run(1.3 - 0.1)
			w.press("dodge")
			w.run(0.3)
			-- the parry's counter can finish a guard on 1 HP, which ends the step at once
			parried = w.dir.stepState.trick == true or w.step() == 6
			if parried then
				break
			end
		end
	end
	yes(parried, "parry seen")
	if w.cs:get(guard.id) then
		w.kill(guard)
	end
	eq(w.step(), 6)
	eq(#w.foes("pack"), 6)
end)

test("Healer trick: hits heal Sefet, who foes can't target", function()
	local w = world("Healer", 5)
	local sefet = w.cs:get(w.dir.stepState.sefet)
	yes(sefet and sefet.untargetable, "Sefet is there")
	local guard = w.cs:get(w.dir.stepState.guard)
	for _, f in w.cs:foesOf(guard) do
		yes(f.id ~= sefet.id, "foes can't pick Sefet")
	end
	local before = sefet.hp
	w.me.pos = guard.pos + V(0, 0, 3)
	w.me.facing = V(0, 0, -1)
	w.cs:intent(1, "lock", guard.id, 0, w.t, nil)
	for _ = 1, 4 do
		w.press("attack")
		w.release("attack")
		w.run(0.5)
	end
	yes(sefet.hp > before, "Sefet healed")
	yes(w.dir.stepState.trick, "trick done")
end)

test("Mage trick: Blink, then a Lance hit", function()
	local w = world("Mage", 5)
	local guard = w.cs:get(w.dir.stepState.guard)
	w.me.pos = guard.pos + V(0, 0, 12)
	w.me.facing = V(0, 0, -1)
	w.cs:intent(1, "lock", guard.id, 0, w.t, nil)
	w.event = nil
	w.dir:event("hit", { from = 1, to = guard.id, kind = "damage", amount = 10, move = "M_Lance" })
	eq(w.dir.stepState.trick, nil, "Lance alone isn't the trick")
	w.press("dodge")
	w.run(0.4)
	yes(w.dir.stepState.blinked)
	w.dir:event("hit", { from = 1, to = guard.id, kind = "damage", amount = 10, move = "M_Lance" })
	yes(w.dir.stepState.trick)
end)

test("skill: one cast must hit three of the pack; a pack cleared early comes back", function()
	local w = world("Warrior", 6)
	local pack = w.foes("pack")
	for _, f in pack do
		w.kill(f)
	end
	eq(w.step(), 6, "no skill yet")
	eq(#w.foes("pack"), 6, "a new pack")
	w.me.pos = w.dir:at("pack") + V(0, 0, 2) -- (no lunge motion in tests)
	w.me.facing = V(0, 0, -1)
	w.press("skill")
	w.run(1)
	-- one Lunge Cleave through the pack: three or more hit (and scarabs are soft, so the
	-- whole pack usually drops and the step ends there)
	for _, f in w.foes("pack") do
		w.kill(f)
	end
	eq(w.step(), 7)
	yes(w.me.ult >= TutorialConfig.ULT_START, "ult meter at 70 or more for the Sentinel")
end)

test("Shield skill: a Bulwark block counts", function()
	local w = world("Shield", 6)
	w.dir:event("hit", { from = 999, to = 1, by = 1, kind = "block", amount = 0 })
	yes(w.dir.stepState.skillOk)
end)

test("ult: the Sentinel's death opens the chest, granted once", function()
	local w = world("Warrior", 7)
	local sentinel = w.cs:get(w.dir.stepState.sentinel)
	w.kill(sentinel)
	eq(w.step(), 8)
	yes(w.d.ChestReveal, "chest granted by the server")
	yes(w.lastTut("chest"), "client told to show the seals")
	eq(w.d.ChestsOpened, 1)
	-- a rejoin on step 8 resumes, never a second chest
	local again = world("Warrior", 8)
	again.d = w.d
	again.dir.stepNo = -1
	again.dir:begin()
	eq(w.d.ChestsOpened, 1)
	yes(again.lastTut("chest").resume, "resumed")
end)

test("rejoin after the seals were all broken moves straight on to equip", function()
	local w = world("Warrior", 7)
	w.kill(w.cs:get(w.dir.stepState.sentinel))
	ChestService.skip(w.d)
	w.dir.stepNo = -1
	w.dir:begin()
	eq(w.step(), 9)
end)

test("full prologue as a Warrior, saved after every step", function()
	local w = world("Warrior", 0)
	yes(TutorialService.pickRole(w.d, "Warrior").ok)
	w.dir:begin()
	w.me.pos = V(0, 0, -14)
	w.run(0.1)
	for _, f in w.foes("scarab") do
		w.kill(f)
	end
	local jackal = w.cs:get(w.dir.stepState.jackal)
	w.me.pos = jackal.pos + V(0, 0, 5)
	w.cs:intent(1, "lock", jackal.id, 0, w.t, nil)
	w.run(0.05)
	w.kill(jackal)
	eq(w.step(), 4)
	w.dir:complete("dodge")
	w.dir:trickDone()
	w.kill(w.cs:get(w.dir.stepState.guard))
	w.dir.stepState.skillOk = true
	for _, f in w.foes("pack") do
		w.kill(f)
	end
	w.kill(w.cs:get(w.dir.stepState.sentinel))
	eq(w.step(), 8)
	ChestService.skip(w.d)
	yes(TutorialService.chestFinished(w.d).ok)
	yes(TutorialService.answerCard(w.d, "keep").ok)
	yes(TutorialService.startClimb(w.d).ok)
	w.dir:begin()
	eq(w.d.Tutorial.done, true)
	yes(w.lastTut("done"))
	eq(w.me.hpFloor, nil, "the real climb can kill you")
	local names = {}
	for _, r in w.results do
		if r.funnelName then
			table.insert(names, r.funnelName)
		end
	end
	yes(#names >= 7, "funnel steps logged: " .. table.concat(names, ", "))
	-- the saved data is still a valid save
	local saved = SaveSchema.sanitize(SaveSchema.plain(w.d))
	eq(saved.Tutorial.done, true)
	eq(saved.ChestsOpened, 1)
end)

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	error("tutorial tests failed")
end
