-- Sobek's fight, run headless:  lune run sandbox/ascension_combat/tests/sobek.test.luau
-- (from the repo root). Covers the attack data (telegraphs, no one-shots, decks), crew
-- scaling, every phase mechanic and the finale. tests/sobek.sim.luau plays whole fights.

local H = require("./harness")
local V = H.Vector3.new
local Config = H.shared("Config")
local Moves = H.shared("Moves")
local Stats = H.shared("Stats")
local Sobek = H.shared("Bosses/Sobek")
local Arena = H.shared("Bosses/SobekArena")
local Brain = H.server("Bosses/SobekBrain")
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
	function w.sobek(crew: number?, pos: Vector3?)
		local spec = { name = "Sobek", boss = true, brain = Brain, crewSize = crew or 1, seed = 3, maxHp = 1, radius = Sobek.RADIUS,
			speed = 0, range = 0, moves = {} }
		return w.cs:addEnemy(900, spec, pos or V(0, 0, 0))
	end
	return w
end

-- start a specific Sobek attack on a target right now
local function cast(w, boss, moveId, target)
	boss.brain:attack(w.cs, boss, moveId, target, w.t)
end

print("ASCENSION Sobek tests")

-------------------------------------------------------------------------- attack data
test("every Sobek row is registered and every deck card exists", function()
	for _, row in Sobek.ROWS do
		eq(Moves.byId[row.id], row, row.id)
		eq(row.boss, "Sobek")
	end
	for i, phase in Sobek.PHASES do
		for _, id in phase.deck do
			yes(Moves.byId[id], `phase {i}: {id} has no row`)
			yes(Sobek.ATTACKS[id], `phase {i}: {id} has no ATTACKS entry`)
		end
	end
end)

test("every damaging attack telegraphs 0.85 to 1.0 s (GDD: 0.6 to 1.0)", function()
	for _, row in Sobek.ROWS do
		local t = Sobek.telegraphOf(row.id)
		if t then
			yes(row.telegraph, row.id .. " must draw a telegraph")
			yes(t >= 0.85 and t <= 1.0, `{row.id} telegraph {t}`)
		end
	end
end)

test("nothing one-shots: every hit is under 20% of the frailest role solo, 35% in a full crew", function()
	local frailest = math.huge
	for role, b in Stats.BASE do
		frailest = math.min(frailest, b.maxHp)
	end
	for _, row in Sobek.ROWS do
		for _, h in row.hits do
			yes(h.damage * Sobek.CREW[1].power <= 0.2 * frailest, `{row.id} hits for {h.damage}`)
			yes(h.damage * Sobek.CREW[4].power <= 0.35 * frailest, `{row.id} in a crew of 4`)
		end
	end
	-- and the Death Roll, all ticks and the bite together, stays under half a Mage
	local roll = Moves.byId.SOB_DeathRoll.hits[1].damage + Sobek.GRAB.tickDamage * math.floor(Sobek.GRAB.maxTime / Sobek.GRAB.tickEvery)
	yes(roll <= 0.5 * frailest, "full death roll " .. roll)
end)

test("every phase deck can answer a near and a far target", function()
	for i, phase in Sobek.PHASES do
		local nearOk, farOk = false, false
		for _, id in phase.deck do
			nearOk = nearOk or Sobek.ATTACKS[id].near
			farOk = farOk or Sobek.ATTACKS[id].far
		end
		yes(nearOk and farOk, "phase " .. i)
	end
end)

test("the deck never repeats an attack three times and respects range", function()
	local w = world()
	local boss = w.sobek(1)
	local b = boss.brain
	b.phase = 3
	for _ = 1, 200 do
		local d = if b.random() < 0.5 then 5 else 30
		local id = b:draw(d)
		if d > Sobek.FAR then
			yes(Sobek.ATTACKS[id].far, id .. " drawn for a far target")
		else
			yes(Sobek.ATTACKS[id].near, id .. " drawn for a near target")
		end
		local n = #b.history
		yes(not (b.history[n] == id and b.history[n - 1] == id), "three in a row: " .. id)
		table.insert(b.history, id)
	end
end)

-------------------------------------------------------------------------- crew scaling
test("health scales with crew size (32 / 95 / 130 / 165%, tuned by the simulation)", function()
	for n, want in { 0.32, 0.95, 1.30, 1.65 } do
		local w = world()
		local boss = w.sobek(n)
		eq(boss.stats.maxHp, math.floor(Sobek.BASE_HP * want + 0.5), "crew " .. n)
		eq(boss.hp, boss.stats.maxHp)
	end
end)

test("bigger crews get a bigger stagger bar, a faster, harder-hitting Sobek and a harder Death Roll", function()
	for n = 2, 4 do
		local a, b = Sobek.CREW[n - 1], Sobek.CREW[n]
		yes(b.poise > a.poise and b.rest < a.rest and b.breakDamage > a.breakDamage and b.power > a.power, "crew " .. n)
	end
	-- poise grows slower than crew damage, so a crew still staggers him more often (a reward)
	yes(Sobek.CREW[4].poise < 4 * Sobek.CREW[1].poise)
end)

test("a player leaving keeps his health fraction at the new size", function()
	local w = world()
	local boss = w.sobek(4)
	boss.hp = math.floor(boss.stats.maxHp * 0.5)
	boss.brain:applyScale(w.cs, boss, 2)
	eq(boss.stats.maxHp, math.floor(Sobek.BASE_HP * Sobek.CREW[2].hp + 0.5))
	near(boss.hp / boss.stats.maxHp, 0.5, 0.001)
	eq(boss.spec.poise, Sobek.CREW[2].poise)
end)

test("in a crew, Mud Spit lobs a glob at every player and he hunts revivers", function()
	local w = world()
	local boss = w.sobek(3)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 30) })
	local b = w.cs:addPlayer(2, "Mage", { pos = V(25, 0, 10) })
	local c = w.cs:addPlayer(3, "Healer", { pos = V(-25, 0, 10) })
	cast(w, boss, "SOB_MudSpit", a)
	eq(boss.run.def.id, "SOB_MudSpit", "the spit stays his move")
	w.run(1.1)
	yes(b.hp < b.stats.maxHp and c.hp < c.stats.maxHp, "globs landed on the others")
	-- a downed ally and someone kneeling over them
	a.down = true
	c.pos = a.pos + V(3, 0, 0)
	eq(boss.brain:pickTarget(w.cs, boss, w.t), c)
end)

-------------------------------------------------------------------------- attacks against defences
test("Tail Sweep: standing takes it, a timed dodge doesn't, a jump clears it", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 8) })
	local b = w.cs:addPlayer(2, "Mage", { pos = V(8, 0, 0) })
	local c = w.cs:addPlayer(3, "Healer", { pos = V(-8, 0, 0) })
	cast(w, boss, "SOB_TailSweep", a)
	w.run(0.8)
	w.press(2, "dodge") -- 0.1 s before impact
	w.air[3] = true
	w.run(0.3)
	eq(a.hp, a.stats.maxHp - math.floor(95 * (1 - a.stats.armor) + 0.5), "stood in it")
	eq(b.hp, b.stats.maxHp, "dodged")
	eq(c.hp, c.stats.maxHp, "jumped")
	eq(#w.find("hit", function(p) return p.kind == "jumped" end), 1)
end)

test("Jaw Lunge: a line you step out of; he lunges along it after the bite", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 18) })
	cast(w, boss, "SOB_JawLunge", a)
	w.run(0.5)
	a.pos = V(8, 0, 18) -- steps aside during the telegraph
	w.run(0.6)
	eq(a.hp, a.stats.maxHp)
	yes(boss.pos.Z > 10, "lunged forward along the line")
end)

test("Mud Spit: three blobs where you WERE; a hit slows you", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 30) })
	cast(w, boss, "SOB_MudSpit", a)
	w.run(1.1)
	yes(a.hp < a.stats.maxHp, "hit")
	near(w.cs:speedMult(a), Sobek.MUD.slow, 1e-6, "slowed")
	w.run(Sobek.MUD.time)
	eq(w.cs:speedMult(a), 1, "slow wears off")
	-- the flank blobs land 8 studs either side
	local b = w.cs:addPlayer(2, "Mage", { pos = V(8, 0, 30) })
	cast(w, boss, "SOB_MudSpit", a)
	a.pos = V(-20, 0, 50)
	w.run(1.1)
	yes(b.hp < b.stats.maxHp, "flank blob")
end)

test("a raised Bulwark blocks his bite for the Shield and the ally behind it", function()
	local w = world()
	local boss = w.sobek(2)
	local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 10) })
	local h = w.cs:addPlayer(2, "Healer", { pos = V(0, 0, 16) })
	s.facing = V(0, 0, -1)
	w.press(1, "skill") -- hold Bulwark
	w.run(0.4)
	cast(w, boss, "SOB_JawLunge", s)
	w.run(1.1)
	eq(h.hp, h.stats.maxHp, "covered")
	yes(#w.find("hit", function(p) return p.kind == "block" or p.kind == "reflect" end) >= 1)
end)

-------------------------------------------------------------------------- phases
test("the court is solid: the pools slow you, and at 60% he roars and the pools spill wider", function()
	local w = world()
	local boss = w.sobek(1)
	local pool = Arena.POOLS[1]
	local r = pool[3]
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 20) }) -- open floor
	local b = w.cs:addPlayer(2, "Mage", { pos = V(pool[1], 0, pool[2]) }) -- in a pool
	-- just past the pool's edge: dry now, under water once the flood spills
	local edge = V(pool[1], 0, pool[2]) + V(pool[1], 0, pool[2]).Unit * (r + Arena.FLOOD_GROW / 2)
	local c = w.cs:addPlayer(3, "Shield", { pos = edge })
	w.run(0.5)
	eq(w.cs:speedMult(a), 1, "the floor is solid ground")
	near(w.cs:speedMult(b), Sobek.WADE.slow, 1e-6, "wading in a pool")
	eq(w.cs:speedMult(c), 1, "the pool edge is dry before the flood")
	boss.hp = math.floor(boss.stats.maxHp * 0.59)
	w.run(0.5)
	eq(boss.phase, 2)
	yes(boss.flooded)
	local ph = w.find("boss_phase")
	eq(#ph, 1)
	eq(ph[1].flood, true)
	eq(w.cs:speedMult(a), 1, "the open floor never floods")
	near(w.cs:speedMult(c), Sobek.WADE.slow, 1e-6, "the spill reaches the pool edge")
end)

test("River Charge: a long lane, a sidestep clears it, and he ends up across the court", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 20) }) -- in the lane
	local b = w.cs:addPlayer(2, "Mage", { pos = V(9, 0, 20) }) -- beside it
	local start = boss.pos
	cast(w, boss, "SOB_Charge", a)
	w.run(1.4)
	yes(a.hp < a.stats.maxHp, "in the lane: hit")
	eq(b.hp, b.stats.maxHp, "beside the lane: safe")
	yes((boss.pos - start).Magnitude >= 30, "he charged " .. math.floor((boss.pos - start).Magnitude) .. " studs")
end)

test("Pool Dive: he goes into the nearest pool and erupts from a different one", function()
	local w = world()
	local boss = w.sobek(1)
	local p1, p3 = Arena.POOLS[1], Arena.POOLS[3]
	boss.pos = V(p1[1] * 0.8, 0, p1[2] * 0.8) -- next to pool 1
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(p3[1], 0, p3[2]) }) -- standing in pool 3
	a.lock = boss.id
	cast(w, boss, "SOB_PoolDive", a)
	w.run(0.5)
	yes(boss.untargetable, "under")
	near(boss.pos.X, p1[1], 0.01, "in the entry pool")
	w.run(1.4)
	yes(#w.find("boss_ripple") >= 5, "ripples run between the pools")
	local er = w.find("move", function(p) return p.move == "SOB_Erupt" end)
	eq(#er, 1, "eruption telegraph")
	near(boss.pos.X, p3[1], 0.01, "out of the target's pool")
	w.run(1.2)
	yes(a.hp < a.stats.maxHp, "stayed in the pool: erupted on")
	yes(not boss.untargetable, "surfaced")
end)

test("restless: he never camps one spot; after a while he charges or dives elsewhere", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 9) }) -- hugging him all fight
	a.lock = boss.id
	local moved = false
	for _ = 1, 40 do
		w.run(1)
		a.hp = a.stats.maxHp
		a.down = false
		if #w.find("move", function(p) return p.move == "SOB_Charge" or p.move == "SOB_PoolDive" end) > 0 then
			moved = true
			break
		end
	end
	yes(moved, "relocated within 40 s")
end)

test("Submerge: untargetable, ripples hunt you, the Ambush ring lands where he stops", function()
	local w = world()
	local boss = w.sobek(1)
	boss.brain.phase = 2
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 30) })
	a.lock = boss.id
	cast(w, boss, "SOB_Submerge", a)
	w.run(0.5)
	yes(boss.untargetable, "under the water")
	eq(w.cs:lockTarget(a), nil, "can't be locked")
	local before = boss.hp
	w.tap(1, "attack")
	w.run(0.3)
	eq(boss.hp, before, "can't be hit")
	w.run(1.3)
	local ripples = w.find("boss_ripple")
	yes(#ripples >= 6, "ripples: " .. #ripples)
	yes(ripples[#ripples].pos.Z > ripples[1].pos.Z, "ripples move toward the player")
	local amb = w.find("move", function(p) return p.move == "SOB_Ambush" end)
	eq(#amb, 1, "ambush telegraph")
	w.run(1.2)
	yes(a.hp < a.stats.maxHp, "stood still: ambushed")
	yes(not boss.untargetable, "surfaced")
	yes(boss.openUntil > w.t, "open after surfacing")
end)

test("Death Roll grabs; the held player's struggles break it and leave him open", function()
	local w = world()
	local boss = w.sobek(1)
	boss.brain.phase = 3
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 12) })
	cast(w, boss, "SOB_DeathRoll", a)
	w.run(1.05)
	eq(a.heldBy, boss.id, "grabbed")
	eq(w.held[1], boss.id, "the place pins them")
	eq(w.cs:speedMult(a), 0)
	eq(w.press(1, "dodge"), false, "can't dodge out")
	for _ = 1, 8 do
		w.press(1, "attack")
		w.run(0.1)
	end
	eq(a.heldBy, nil, "broke free")
	yes(#w.find("boss_grab_end", function(p) return p.broken end) == 1)
	yes(boss.openUntil > w.t + 1.5, "thrown open")
	yes(a.hp >= a.stats.maxHp - 60 - 2 * Sobek.GRAB.tickDamage, "struggling early saves ticks")
end)

test("Death Roll: crew damage breaks it; unbroken it rolls for every tick", function()
	local w = world()
	local boss = w.sobek(2)
	boss.brain.phase = 3
	local a = w.cs:addPlayer(1, "Mage", { pos = V(0, 0, 12) })
	local b = w.cs:addPlayer(2, "Warrior", { pos = V(5, 0, 3) })
	cast(w, boss, "SOB_DeathRoll", a)
	w.run(1.05)
	eq(a.heldBy, boss.id)
	boss.brain:onDamaged(w.cs, boss, b, Sobek.CREW[2].breakDamage)
	eq(a.heldBy, nil, "crew broke it")

	local w2 = world()
	local boss2 = w2.sobek(1)
	boss2.brain.phase = 3
	local c = w2.cs:addPlayer(1, "Shield", { pos = V(0, 0, 12) })
	cast(w2, boss2, "SOB_DeathRoll", c)
	w2.run(1.05 + Sobek.GRAB.maxTime + 0.1)
	eq(c.heldBy, nil, "released at the end")
	local ticks = math.floor(Sobek.GRAB.maxTime / Sobek.GRAB.tickEvery)
	local bite = math.floor(60 * (1 - c.stats.armor) + 0.5)
	eq(c.hp, c.stats.maxHp - bite - ticks * Sobek.GRAB.tickDamage)
	yes(c.iframesUntil > w2.t, "a moment of safety after release")
end)

test("Death Roll: a Shield's block stops the grab outright (GDD)", function()
	local w = world()
	local boss = w.sobek(1)
	boss.brain.phase = 3
	local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 12) })
	s.facing = V(0, 0, -1)
	w.press(1, "skill")
	w.run(0.3)
	cast(w, boss, "SOB_DeathRoll", s)
	w.run(1.1)
	eq(s.heldBy, nil)
	eq(#w.find("boss_grab"), 0)
end)

test("stagger fills fast only in the open window after his last hit", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 30) })
	cast(w, boss, "SOB_JawLunge", a)
	local hit = { damage = 10, stagger = 20 }
	local run = { def = Moves.byId.W_Light1, rank = 1, facing = V(0, 0, -1) }
	w.cs:damageFoe(a, boss, hit, run, a.pos)
	near(boss.stagger, 20 * Config.STAGGER_CLOSED_MULT, 1e-6, "windup is closed")
	w.run(1.0)
	w.cs:damageFoe(a, boss, hit, run, a.pos)
	near(boss.stagger, 20 * Config.STAGGER_CLOSED_MULT + 20, 1e-6, "recovery is open")
end)

-------------------------------------------------------------------------- finale
test("the last 5% is the finale: a killing blow, the cinematic and the aura", function()
	local w = world()
	local boss = w.sobek(2)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 7) })
	local b = w.cs:addPlayer(2, "Healer", { pos = V(4, 0, 7) })
	boss.hp = boss.hpFloor + 20
	local hit = { damage = 500, stagger = 0 }
	local run = { def = Moves.byId.W_Light1, rank = 1, facing = V(0, 0, -1) }
	w.cs:damageFoe(a, boss, hit, run, a.pos)
	eq(boss.hp, boss.hpFloor, "held at 5%")
	local ready = w.find("boss_finale_ready")
	eq(#ready, 1)
	w.run(1)
	eq(#w.deaths, 0, "waits for the blow")
	w.cs:damageFoe(b, boss, hit, run, b.pos)
	local fin = w.find("boss_finale")
	eq(#fin, 1)
	eq(fin[1].killer, 2, "the Healer landed it")
	eq(fin[1].cinematic, Sobek.FINALE.cinematic)
	local aura = w.find("aura_unlock")
	eq(#aura, 1)
	eq(aura[1].layer, "sobek")
	eq(#aura[1].crew, 2, "the whole crew evolves")
	eq(w.deaths[1], boss.id)
end)

test("if nobody strikes, the finale lands itself after the window", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Mage", { pos = V(0, 0, 30) })
	boss.hp = boss.hpFloor + 1
	w.cs:damageFoe(a, boss, { damage = 50, stagger = 0 }, { def = Moves.byId.M_Bolt, rank = 1, facing = V(0, 0, -1) }, a.pos)
	w.run(Sobek.FINALE.window + 0.2)
	eq(#w.find("boss_finale"), 1)
	eq(w.find("boss_finale")[1].killer, 1)
	eq(#w.deaths, 1)
end)

test("he never attacks during the finale", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 6) })
	boss.hp = boss.hpFloor + 1
	w.cs:damageFoe(a, boss, { damage = 50, stagger = 0 }, { def = Moves.byId.W_Light1, rank = 1, facing = V(0, 0, -1) }, a.pos)
	local hp = a.hp
	w.run(4)
	eq(a.hp, hp)
	eq(#w.find("move", function(p) return p.id == boss.id end), 0)
end)

-------------------------------------------------------------------------- the loop
test("left alone he walks in, attacks and keeps a fair pace", function()
	local w = world()
	local boss = w.sobek(1)
	local a = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 40) })
	a.hp = 1e9
	a.stats.maxHp = 1e9
	w.run(60)
	local moves = w.find("move", function(p) return p.id == boss.id end)
	yes(#moves >= 12 and #moves <= 26, "attacks per minute: " .. #moves)
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed")
end
