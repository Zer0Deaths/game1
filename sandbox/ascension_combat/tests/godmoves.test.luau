-- Anubis's and Ra's movement (BossMovement + GodMoves), run headless:
--   lune run sandbox/ascension_combat/tests/godmoves.test.luau   (from the repo root)

local H = require("./harness")
local V = H.Vector3.new
local Moves = H.shared("Moves")
local Stats = H.shared("Stats")
local Anubis = H.shared("Bosses/Anubis")
local Ra = H.shared("Bosses/Ra")
local GodMoves = H.server("Bosses/GodMoves")
local CombatService = H.server("CombatService")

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
local function near(a: number, b: number, tol: number, msg: string?)
	if math.abs(a - b) > tol then
		error(`{msg or "expected near"}: got {a}, want {b} +- {tol}`, 2)
	end
end
local function yes(c, msg: string?)
	if not c then
		error(msg or "expected true", 2)
	end
end

------------------------------------------------------------------- a fake world

local function world()
	local w = { t = 100, events = {}, motions = {}, ping = {}, deaths = {}, air = {}, held = {} }
	w.adapter = {
		now = function()
			return w.t
		end,
		emit = function(kind, payload)
			table.insert(w.events, { kind = kind, p = payload })
		end,
		position = function(e)
			return e.pos
		end,
		facing = function(e)
			return e.facing
		end,
		halfPing = function(e)
			return w.ping[e.id] or 0
		end,
		grantMotion = function(e, kind, distance, dir)
			table.insert(w.motions, { id = e.id, kind = kind, distance = distance, dir = dir })
		end,
		setEnemyPosition = function() end,
		knockback = function() end,
		onDeath = function(e)
			table.insert(w.deaths, e.id)
		end,
		airborne = function(e)
			return w.air[e.id] == true
		end,
		hold = function(victim, boss)
			w.held[victim.id] = boss and boss.id or nil
		end,
	}
	w.cs = CombatService.new(w.adapter)
	function w.run(seconds: number)
		local steps = math.max(1, math.floor(seconds / (1 / 60) + 0.5))
		for _ = 1, steps do
			w.t += seconds / steps
			w.cs:step()
		end
	end
	function w.press(id, button)
		return w.cs:intent(id, "press", button, #w.events + 1, w.t, nil)
	end
	function w.release(id, button)
		return w.cs:intent(id, "release", button, 0, w.t, nil)
	end
	function w.tap(id, button)
		w.press(id, button)
		w.run(0.03)
		w.release(id, button)
	end
	function w.find(kind, pred)
		local out = {}
		for _, ev in w.events do
			if ev.kind == kind and (not pred or pred(ev.p)) then
				table.insert(out, ev.p)
			end
		end
		return out
	end
	function w.god(pos)
		return w.cs:addEnemy(900, { name = "God", boss = true, maxHp = 50000, radius = 4, speed = 0, range = 0, moves = {} }, pos or V(0, 0, 0))
	end
	return w
end


local function go(w, boss, id, target, crew)
	return GodMoves.start(w.cs, boss, id, target, w.t, crew)
end
local function inside(p, A, margin)
	return math.abs(p.X) <= A.halfWidth - margin + 1e-6 and math.abs(p.Z) <= A.halfLength - margin + 1e-6
end

print("ASCENSION Anubis and Ra movement tests")

test("every new row: a 0.85 to 1.0 s tell, nothing over 150 damage, red telegraph", function()
	for _, rows in { Anubis.ROWS, Ra.ROWS } do
		for _, row in rows do
			yes(row.telegraph, row.id .. " telegraphs")
			for _, hit in row.hits do
				yes(hit.at >= 0.85 and hit.at <= 1.0, row.id .. " tell " .. hit.at)
				yes(hit.damage <= 150, row.id .. " damage " .. hit.damage)
			end
		end
	end
end)

test("Anubis Shadow Step: he vanishes, rises BEHIND his target, and the Reap ring is dodgeable", function()
	local w = world()
	local boss = w.god(V(0, 0, -20))
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 10) })
	local b = w.cs:addPlayer(2, "Mage", { pos = V(20, 0, 10) }) -- well clear of where he rises
	go(w, boss, "ANU_ShadowStep", a)
	w.run(0.4)
	yes(boss.untargetable, "in the shadow")
	eq(#w.find("boss_vanish"), 1, "the glyph shows where he rises")
	w.run(1.0)
	yes(boss.pos.Z > a.pos.Z, "behind the target (z " .. boss.pos.Z .. ")")
	eq(#w.find("move", function(p) return p.move == "ANU_Reap" end), 1, "Reap telegraph")
	w.run(1.0)
	yes(a.hp < a.stats.maxHp, "stood still: reaped")
	eq(b.hp, b.stats.maxHp, "out of the ring: safe")
	yes(not boss.untargetable, "risen")
	yes(boss.openUntil > w.t, "open after")
end)

test("Anubis Jackal Leap: onto the pan nearest the target, never the one he's on", function()
	local w = world()
	local L, R = Anubis.ARENA.pans[1], Anubis.ARENA.pans[2]
	local boss = w.god(V(L[1], 0, L[2])) -- standing on the left pan
	local a = w.cs:addPlayer(1, "Shield", { pos = V(L[1] + 3, 0, L[2]) }) -- also on the left pan
	local b = w.cs:addPlayer(2, "Healer", { pos = V(R[1], 0, R[2]) }) -- on the right pan
	go(w, boss, "ANU_JackalLeap", a)
	w.run(1.3)
	near(boss.pos.X, R[1], 0.01, "leapt to the other pan")
	w.run(1.1)
	yes(b.hp < b.stats.maxHp, "on that pan: slammed")
	eq(a.hp, a.stats.maxHp, "on the other pan: safe")
end)

test("Anubis Jackal Dash: a lane, and he ends up across the hall (inside the walls)", function()
	local w = world()
	local boss = w.god(V(0, 0, -20))
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local b = w.cs:addPlayer(2, "Mage", { pos = V(8, 0, 0) })
	go(w, boss, "ANU_JackalDash", a)
	w.run(1.3)
	yes(a.hp < a.stats.maxHp, "in the lane: hit")
	eq(b.hp, b.stats.maxHp, "beside it: safe")
	yes((boss.pos - V(0, 0, -20)).Magnitude >= 30, "dashed " .. math.floor((boss.pos - V(0, 0, -20)).Magnitude))
	yes(inside(boss.pos, Anubis.ARENA, Anubis.ARENA.margin), "inside the hall")
end)

test("Ra Solar Glide: a 70-stud lane down the deck, and he glides to the far end", function()
	local w = world()
	local boss = w.god(V(0, 0, -50))
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local b = w.cs:addPlayer(2, "Healer", { pos = V(12, 0, 0) })
	go(w, boss, "RA_SolarGlide", a)
	w.run(1.3)
	yes(a.hp < a.stats.maxHp, "in his path: hit")
	eq(b.hp, b.stats.maxHp, "out of it: safe")
	yes(boss.pos.Z > 0, "glided down the deck (z " .. math.floor(boss.pos.Z) .. ")")
	yes(inside(boss.pos, Ra.ARENA, Ra.ARENA.margin), "still on the deck")
end)

test("Ra Sun Dive: the mark follows you while he's up, then he crashes where it is", function()
	local w = world()
	local boss = w.god(V(0, 0, -40))
	local a = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 20) })
	go(w, boss, "RA_SunDive", a)
	w.run(0.6)
	yes(boss.untargetable, "up in the sun")
	a.pos = V(-15, 0, 30) -- the target runs while he's up
	w.run(1.5)
	near(boss.pos.X, -15, 0.01, "landed on the target's new spot")
	a.pos = V(10, 0, 30) -- then gets out of the ring before the crash
	w.run(1.2)
	eq(a.hp, a.stats.maxHp, "ran out of the ring: safe")
	yes(not boss.untargetable, "landed")
end)

test("Ra Flare Step: he flashes to the far side of the deck from the crew", function()
	local w = world()
	local boss = w.god(V(0, 0, 10))
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(-5, 0, 20) })
	local b = w.cs:addPlayer(2, "Mage", { pos = V(5, 0, 30) })
	go(w, boss, "RA_FlareStep", a, { a, b })
	w.run(0.7)
	yes(boss.pos.Z < -20, "across the deck (z " .. math.floor(boss.pos.Z) .. ")")
	yes(inside(boss.pos, Ra.ARENA, Ra.ARENA.margin), "on the deck")
end)

test("restless: after standing in one spot too long a movement attack is due", function()
	local r = GodMoves.restless("Anubis")
	r:update(V(0, 0, 0), 0)
	r:update(V(5, 0, 0), 10)
	yes(not r:due(10), "10 s near one spot: not yet")
	r:update(V(3, 0, 0), Anubis.RESTLESS.time)
	yes(r:due(Anubis.RESTLESS.time), "after " .. Anubis.RESTLESS.time .. " s: due")
	yes(not r:due(Anubis.RESTLESS.time, true), "solo waits longer")
	r:update(V(40, 0, 0), 16)
	yes(not r:due(17), "moved away: the clock restarts")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	error("tests failed")
end
