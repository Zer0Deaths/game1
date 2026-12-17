-- Combat core rules, run headless:  lune run sandbox/ascension_combat/tests/combat.test.luau
-- (from the repo root). Every rule in docs/COMBAT.md has at least one check here.

local H = require("./harness")
local V = H.Vector3.new
local Config = H.shared("Config")
local Hitbox = H.shared("Hitbox")
local LockOn = H.shared("LockOn")
local Stats = H.shared("Stats")
local Moves = H.shared("Moves")
local History = H.server("History")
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
	local w = { t = 100, events = {}, motions = {}, ping = {}, deaths = {} }
	w.adapter = {
		now = function()
			return w.t
		end,
		emit = function(kind, payload, onlyTo)
			table.insert(w.events, { kind = kind, p = payload, to = onlyTo })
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
		grantMotion = function(e, kind, distance, dir, time)
			table.insert(w.motions, { id = e.id, kind = kind, distance = distance, dir = dir })
		end,
		setEnemyPosition = function(e, pos, facing) end,
		knockback = function(e, push, launch)
			e.pos += push
		end,
		onDeath = function(e)
			table.insert(w.deaths, e.id)
		end,
	}
	w.cs = CombatService.new(w.adapter)
	-- advance time in small steps like Heartbeat
	function w.run(seconds: number)
		local steps = math.max(1, math.floor(seconds / (1 / 60) + 0.5))
		for _ = 1, steps do
			w.t += seconds / steps
			w.cs:step()
		end
	end
	function w.press(id, button, dir, clientTime)
		return w.cs:intent(id, "press", button, #w.events + 1, clientTime or w.t - (w.ping[id] or 0), dir)
	end
	function w.release(id, button, clientTime)
		return w.cs:intent(id, "release", button, 0, clientTime or w.t - (w.ping[id] or 0), nil)
	end
	function w.tap(id, button)
		w.press(id, button)
		w.run(0.05)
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
	function w.clear()
		w.events = {}
	end
	return w
end

local DUMMY = { name = "Dummy", maxHp = 50000, radius = 1.5, dummy = true, speed = 0, range = 0, moves = {} }
local HUSK = { name = "Husk", maxHp = 600, radius = 1.6, speed = 14, range = 3.5, moves = { "E_HuskSwing" }, rest = 0.6, firstDelay = 0.2 }
local BRUTE = { name = "Brute", maxHp = 3000, radius = 3.2, speed = 10, range = 5, moves = { "E_BruteSlam" }, boss = true, firstDelay = 99 }

print("ASCENSION combat core tests")

-------------------------------------------------------------------------- geometry
test("arc hits in front, misses behind and out of range", function()
	local o, f = V(0, 0, 0), V(0, 0, -1)
	yes(Hitbox.inArc(o, f, 6, 110, V(0, 0, -5), 1))
	yes(not Hitbox.inArc(o, f, 6, 110, V(0, 0, 5), 1), "behind")
	yes(not Hitbox.inArc(o, f, 6, 110, V(0, 0, -7.5), 1), "too far")
	yes(Hitbox.inArc(o, f, 6, 110, V(0, 0, -6.9), 1), "body radius extends reach")
	yes(not Hitbox.inArc(o, f, 6, 110, V(0, 20, -5), 1), "vertical reach")
end)
test("arc edge counts the target's body width", function()
	local o, f = V(0, 0, 0), V(0, 0, -1)
	-- 60 degrees off-centre with a 110 degree arc (55 half): only a body wide enough counts
	local p = V(math.sin(math.rad(60)) * 5, 0, -math.cos(math.rad(60)) * 5)
	yes(not Hitbox.inArc(o, f, 6, 110, p, 0.1), "thin body misses")
	yes(Hitbox.inArc(o, f, 6, 110, p, 1), "wider body clips the edge")
end)
test("circle, line and rank scaling", function()
	yes(Hitbox.inCircle(V(0, 0, 0), 8, V(8.5, 0, 0), 1))
	yes(not Hitbox.inCircle(V(0, 0, 0), 8, V(9.5, 0, 0), 1))
	yes(Hitbox.inLine(V(0, 0, 0), V(0, 0, -1), 45, 3, V(1, 0, -40), 1))
	yes(not Hitbox.inLine(V(0, 0, 0), V(0, 0, -1), 45, 3, V(3, 0, -40), 1))
	local s = Hitbox.scaled({ kind = "arc", radius = 6.5, angle = 110 }, Config.RANK_SIZE[5])
	near(s.radius, 9.1, 1e-6, "rank 5 is 140%")
end)
test("history rewinds with interpolation", function()
	local h = History.new(1)
	h:push(0, V(0, 0, 0))
	h:push(0.1, V(10, 0, 0))
	near(h:sample(0.05).X, 5, 1e-6)
	near(h:sample(-5).X, 0, 1e-6, "clamps to oldest")
	near(h:sample(9).X, 10, 1e-6, "clamps to newest")
	for i = 1, 200 do
		h:push(0.1 + i * 0.01, V(i, 0, 0))
	end
	yes(#h.times <= 102, "old samples dropped")
end)

-------------------------------------------------------------------------- lock-on
test("lock-on picks the nearest, nudged toward the camera", function()
	local c = {
		{ id = 1, pos = V(0, 0, -20), alive = true },
		{ id = 2, pos = V(0, 0, 18), alive = true }, -- nearer but behind
		{ id = 3, pos = V(0, 0, -5), alive = false },
	}
	eq(LockOn.pick(V(0, 0, 0), V(0, 0, -1), c), 1, "in front beats slightly nearer behind")
	eq(LockOn.pick(V(0, 0, 0), V(0, 0, 1), c), 2)
	local n = LockOn.cycle(V(0, 0, 0), c, 1)
	eq(n, 2, "cycle moves to the next living target")
	eq(LockOn.cycle(V(0, 0, 0), c, 2), 1, "and wraps")
end)

-------------------------------------------------------------------------- stats and gear
test("stats: level, gear type and rarity, affinity and bad items", function()
	local GearStats = H.shared("GearStats")
	local base = Stats.compute("Warrior", 1, nil)
	eq(base.maxHp, 1000)
	local lv10 = Stats.compute("Warrior", 10, nil)
	near(lv10.power, Stats.BASE.Warrior.power * 1.018, 1e-6, "+0.2% per level")
	-- the bearded axe-sword is Heavy: +11% power at Common, x2.2 at Legendary
	local norse = Stats.compute("Warrior", 1, { weapon = "norse:sword:bearded-bar-lobed:legendary" })
	local greek = Stats.compute("Warrior", 1, { weapon = "greek:sword:kopis-flared-disc:legendary" })
	near(greek.power, Stats.BASE.Warrior.power * (1 + GearStats.TYPES.heavy.gain.power * GearStats.BASE_SCALE * GearStats.RARITY.legendary), 1e-6, "Heavy legendary power")
	near(norse.power, greek.power * (1 + GearStats.AFFINITY_BONUS), 1e-6, "home mythology bonus to the main stat")
	near(greek.speed, 1 + GearStats.TYPES.heavy.cost.speed, 1e-6, "Heavy's drawback is fixed")
	local _, ignored = Stats.compute("Mage", 1, { weapon = "norse:sword:long-bar-lobed:legendary", armour = "greek:armour:fake:rare" })
	eq(#ignored, 2, "a sword on a Mage and a fake armour are ignored")
	local shield = Stats.compute("Shield", 1, { weapon = "greek:shield:tower-laurel:mythic", armour = "greek:armour:base:mythic" })
	yes(shield.armor <= Stats.ARMOR_CAP, "armour is capped")
	local mythic = Stats.compute("Warrior", 1, { weapon = "egypt:sword:obelisk-crescent-lotus:mythic" })
	local ratio = mythic.power / base.power
	yes(ratio > 1.9 and ratio < 2.5, "a Mythic weapon about doubles its main stat: " .. ratio)
end)

-------------------------------------------------------------------------- gear in a fight
local function geared(role: string, weapon: string?, armour: string?, pos)
	local w = world()
	local p = w.cs:addPlayer(1, role, { pos = pos or V(0, 0, 0), loadout = { weapon = weapon, armour = armour } })
	return w, p
end
test("gear speed: a Swift sword finishes the 3-hit combo sooner than a Heavy one", function()
	local function comboTime(weapon)
		local w, p = geared("Warrior", weapon)
		w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
		p.lock = 10
		w.tap(1, "attack")
		local m = w.find("move")[1]
		return p.busyUntil - m.start
	end
	local swift = comboTime("norse:sword:seax-bar-lobed:mythic")
	local heavy = comboTime("norse:sword:bearded-bar-lobed:mythic")
	near(swift, 0.36 / Stats.compute("Warrior", 1, { weapon = "norse:sword:seax-bar-lobed:mythic" }).speed, 1e-6)
	yes(swift < 0.36 and heavy > 0.36, `swift {swift} < 0.36 < heavy {heavy}`)
end)
test("gear reach: a Long blade hits a dummy that a Swift blade can't reach", function()
	local function hits(weapon)
		local w, p = geared("Warrior", weapon)
		local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -7.9))
		p.lock = 10
		w.tap(1, "attack")
		w.run(0.5)
		local mv = w.find("move")[1]
		return 50000 - d.hp, mv.reach
	end
	local long, reachL = hits("japan:sword:nodachi-round-tassel:mythic")
	local swift, reachS = hits("japan:sword:chokuto-round-tassel:mythic")
	yes(long > 0, "Long reaches")
	eq(swift, 0, "Swift is too short")
	yes(reachL > 1 and reachS < 1, "the move event carries reach for the visuals")
end)
test("gear guard break: a Heavy blade fills a god's stagger bar faster", function()
	local function bar(weapon)
		local w, p = geared("Warrior", weapon)
		local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
		p.lock = 10
		w.tap(1, "attack")
		w.run(0.5)
		return d.stagger
	end
	yes(bar("egypt:sword:obelisk-wings-lotus:epic") > bar("egypt:sword:scorpion-wings-lotus:epic"))
end)
test("gear Bulwark: a raised shield covers allies further away than a Buckler's", function()
	local bul = Stats.compute("Shield", 1, { weapon = "japan:shield:tate-tomoe:mythic" })
	local buc = Stats.compute("Shield", 1, { weapon = "japan:shield:maru-tomoe:mythic" })
	yes(bul.cover > 1 and buc.cover == 1)
	-- engine: an ally 16 studs behind (past the base 14) is covered only by the Bulwark
	local function covered(weapon)
		local w = world()
		local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 0), loadout = { weapon = weapon } })
		local ally = w.cs:addPlayer(2, "Mage", { pos = V(0, 0, 16) })
		local brute = w.cs:addEnemy(10, { name = "Spitter", maxHp = 3000, radius = 2, speed = 0, range = 0, moves = {}, boss = true, firstDelay = 99 }, V(0, 0, -6))
		s.facing = V(0, 0, -1)
		w.press(1, "skill")
		w.run(0.5)
		brute.lock = 2
		local spit = { id = "T_Spit", name = "Spit", role = "Enemy", button = "enemy", duration = 1, cancelFrom = 1, fx = "enemy.swing",
			hits = { { at = 0.5, shape = { kind = "circle", radius = 3 }, center = "aim", damage = 80, stagger = 0 } } }
		w.cs:startMove(brute, spit, w.t, 0, nil, nil)
		w.run(1)
		return ally.hp == ally.stats.maxHp
	end
	yes(covered("japan:shield:tate-tomoe:mythic"), "Bulwark covers at 16 studs")
	yes(not covered("japan:shield:maru-tomoe:mythic"), "Buckler does not")
end)
-------------------------------------------------------------------------- attacks
test("Warrior: three taps run the 3-hit combo and damage the dummy", function()
	local w = world()
	w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	w.cs.entities[1].lock = 10
	for _ = 1, 3 do
		w.tap(1, "attack")
		w.run(0.45)
	end
	local moves = w.find("move", function(p)
		return p.id == 1
	end)
	eq(#moves, 3)
	eq(moves[1].move, "W_Light1")
	eq(moves[2].move, "W_Light2")
	eq(moves[3].move, "W_Light3")
	local wp = Stats.BASE.Warrior.power
	eq(d.hp, 50000 - math.floor(30 * wp + 0.5) - math.floor(32 * wp + 0.5) - math.floor(48 * wp + 0.5), "30 + 32 + 48 damage x Warrior power")
end)
test("Warrior: holding Attack starts the heavy by itself", function()
	local w = world()
	w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -5))
	w.cs.entities[1].lock = 10
	w.press(1, "attack")
	w.run(1.2)
	local m = w.find("move")
	eq(#m, 1)
	eq(m[1].move, "W_Heavy")
	eq(50000 - d.hp, math.floor(95 * Stats.BASE.Warrior.power + 0.5))
	w.release(1, "attack")
	w.run(0.2)
	eq(#w.find("move"), 1, "release after a heavy does not add a light")
end)
test("lag compensation: a 100 ms player hits where they SAW the enemy", function()
	local function attempt(ping: number)
		local w = world()
		w.ping[1] = ping
		w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
		local e = w.cs:addEnemy(10, DUMMY, V(0, 0, -5))
		w.cs.entities[1].lock = 10
		w.run(0.5)
		-- the player presses (stamped ping ago); from now on the enemy flees at 60 studs/s
		w.press(1, "attack")
		local function flee(seconds)
			local steps = math.floor(seconds * 60 + 0.5)
			for _ = 1, steps do
				w.t += 1 / 60
				e.pos += V(0, 0, -1)
				w.cs:step()
			end
		end
		flee(0.05)
		w.release(1, "attack")
		flee(0.4)
		return e.hp < 50000
	end
	yes(attempt(0.1), "rewound: the hit lands where the player saw the enemy")
	yes(not attempt(0.0), "control: with no ping the same timing misses (the enemy really left)")
end)
test("lag compensation is capped: 1 s of ping cannot rewind 1 s", function()
	local w = world()
	w.ping[1] = 1.0
	w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local e = w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	w.cs.entities[1].lock = 10
	w.run(0.5)
	e.pos = V(0, 0, -40) -- teleport far away and stay there
	w.run(0.4)
	w.tap(1, "attack")
	w.run(0.6)
	eq(e.hp, 50000, "no hit from 400 ms in the past")
end)
test("Mage: bolt homes onto the lock; Glyph Orb lands where the target WAS", function()
	local w = world()
	local m = w.cs:addPlayer(1, "Mage", { pos = V(0, 0, 0) })
	local e = w.cs:addEnemy(10, DUMMY, V(0, 0, -30))
	m.lock = 10
	w.tap(1, "attack")
	w.run(0.6)
	eq(50000 - e.hp, math.floor(23 * Stats.BASE.Mage.power + 0.5), "bolt damage")
	local before = e.hp
	w.press(1, "skill")
	w.run(0.3)
	e.pos = V(20, 0, -30) -- walks out of the ring during the flight
	w.run(1.0)
	eq(e.hp, before, "the orb missed: it is dodgeable")
	m.skillReady = 0
	e.pos = V(0, 0, -30)
	w.run(0.3) -- let the client's (interpolated) view catch up with the teleport
	w.press(1, "skill")
	w.run(1.3)
	yes(e.hp < before, "standing still, the orb lands")
end)
test("skills respect cooldowns; Ultimate needs full charge", function()
	local w = world()
	local m = w.cs:addPlayer(1, "Mage", { pos = V(0, 0, 0) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -10))
	m.lock = 10
	yes(w.press(1, "skill"))
	w.run(0.6)
	yes(not w.press(1, "skill"), "second Glyph Orb refused")
	eq(#w.find("reject", function(p)
		return p.reason == "skill cooldown"
	end), 1)
	yes(not w.press(1, "ult"), "ult refused at 0%")
	m.ult = 100
	yes(w.press(1, "ult"))
	eq(m.ult, 0, "ult spent")
end)
test("input buffer: a press near the end of a move runs right after it", function()
	local w = world()
	w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	w.cs.entities[1].lock = 10
	w.tap(1, "attack")
	w.run(0.2) -- light 1 lasts 0.36 s; we're at ~0.25
	w.tap(1, "attack")
	w.run(0.6)
	eq(#w.find("move"), 2, "buffered second hit ran")
end)
test("rate limit drops a flood of intents", function()
	local w = world()
	w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local accepted = 0
	for _ = 1, 100 do
		if w.cs:intent(1, "lock", 0, 0, w.t, nil) then
			accepted += 1
		end
	end
	yes(accepted <= Config.MAX_INTENTS_PER_SECOND, "at most one bucket accepted")
end)

-------------------------------------------------------------------------- defence
local function huskVs(role: string, ping: number?)
	local w = world()
	w.ping[1] = ping or 0
	local p = w.cs:addPlayer(1, role, { pos = V(0, 0, 0) })
	local h = w.cs:addEnemy(10, HUSK, V(0, 0, -4.5))
	p.lock = 10
	p.facing = V(0, 0, -1)
	-- run until the husk starts its swing
	for _ = 1, 120 do
		w.run(1 / 60)
		if #w.find("move", function(x)
			return x.id == 10
		end) > 0 then
			break
		end
	end
	local swing = w.find("move", function(x)
		return x.id == 10
	end)[1]
	assert(swing, "husk never swung")
	local impact = swing.start + Moves.byId.E_HuskSwing.hits[1].at
	return w, p, h, impact
end
test("no defence: the Husk's claw lands (armour applied)", function()
	local w, p, _, impact = huskVs("Mage")
	w.run(impact - w.t + 0.05)
	eq(p.stats.maxHp - p.hp, math.floor(70 * (1 - 0.05) + 0.5))
end)
test("dodge early in the windup: immune but not perfect", function()
	local w, p, _, impact = huskVs("Mage")
	w.run(impact - w.t - 0.26)
	w.press(1, "dodge", V(1, 0, 0))
	w.run(0.4)
	eq(p.hp, p.stats.maxHp)
	eq(#w.find("hit", function(x)
		return x.kind == "immune"
	end), 1)
	eq(w.motions[1].kind, "blink", "Mage dodge is a blink")
end)
test("dodge just before impact: perfect dodge charges the ultimate", function()
	local w, p, _, impact = huskVs("Mage")
	w.run(impact - w.t - 0.1)
	w.press(1, "dodge", V(1, 0, 0))
	w.run(0.3)
	eq(p.hp, p.stats.maxHp)
	eq(#w.find("hit", function(x)
		return x.kind == "perfect"
	end), 1)
	near(p.ult, Config.PERFECT_DODGE_ULT, 1e-6)
end)
test("Warrior parry: perfect Dash Step staggers and counters", function()
	local w, p, h, impact = huskVs("Warrior")
	w.run(impact - w.t - 0.1)
	w.press(1, "dodge")
	w.run(0.3)
	eq(p.hp, p.stats.maxHp)
	eq(#w.find("hit", function(x)
		return x.kind == "parry"
	end), 1)
	yes(h.hp < 600, "counter damage")
	yes(h.openUntil > w.t, "attacker left open")
	yes(p.ult >= Config.PARRY_ULT, "parry charges ult")
end)
test("gear: Duelist parries hit back harder than Heavy ones; Bucklers reflect more", function()
	local due = Stats.compute("Warrior", 1, { weapon = "greek:sword:makhaira-flared-disc:legendary" })
	local hvy = Stats.compute("Warrior", 1, { weapon = "greek:sword:kopis-flared-disc:legendary" })
	yes(due.parry > hvy.parry)
	local function counter(stats)
		local w, p, h, impact = huskVs("Warrior")
		p.stats = stats
		w.run(impact - w.t - 0.1)
		w.press(1, "dodge")
		w.run(0.3)
		return 1000 - h.hp
	end
	local dc, hc = counter(due), counter(hvy)
	yes(dc > hc, `duelist counter {dc} > heavy counter {hc} despite Heavy's power`)
	local buc = Stats.compute("Shield", 1, { weapon = "norse:shield:round-straps:legendary" })
	local bul = Stats.compute("Shield", 1, { weapon = "norse:shield:kite-straps:legendary" })
	yes(buc.reflect > bul.reflect)
end)
test("defender grace: a 80 ms player's in-time dodge arriving late still counts", function()
	local w, p, _, impact = huskVs("Healer", 0.08)
	-- on the player's screen they dodged 0.05 s BEFORE impact; it reaches the server 0.03 s after
	w.run(impact - w.t + 0.03)
	w.press(1, "dodge", nil, impact - 0.05)
	w.run(0.3)
	eq(p.hp, p.stats.maxHp, "favoured the defender")
end)
test("defender grace cannot be faked: an old timestamp is clamped", function()
	local w, p, _, impact = huskVs("Healer", 0.0)
	w.run(impact - w.t + 0.06)
	w.press(1, "dodge", nil, impact - 0.2) -- claims a dodge 260 ms ago with 0 ping
	w.run(0.3)
	yes(p.hp < p.stats.maxHp, "late dodge did not count")
end)
test("Shield: Bulwark blocks, heals, and covers an ally behind", function()
	local w = world()
	local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 0) })
	local ally = w.cs:addPlayer(2, "Mage", { pos = V(0, 0, 3) })
	local side = w.cs:addPlayer(3, "Healer", { pos = V(7, 0, -2) })
	w.cs:addEnemy(10, BRUTE, V(0, 0, -6))
	s.facing, ally.facing, side.facing = V(0, 0, -1), V(0, 0, -1), V(0, 0, -1)
	s.lock = 10
	s.hp -= 100
	w.press(1, "skill")
	w.run(0.5) -- raised long before the hit: a normal block, not perfect
	local brute = w.cs.entities[10]
	brute.lock = 1
	w.cs:startMove(brute, Moves.byId.E_BruteSlam, w.t, 0, nil, nil)
	w.run(1.5)
	eq(ally.hp, ally.stats.maxHp, "ally behind the wall is covered")
	yes(side.hp < side.stats.maxHp, "ally off to the side is not")
	yes(s.hp > s.stats.maxHp - 100, "blocking restored health")
	yes(#w.find("hit", function(x)
		return x.kind == "block"
	end) >= 2)
	w.release(1, "skill")
	yes(s.skillReady > w.t, "cooldown starts on release")
end)
test("Shield: a block raised just before impact is perfect and reflects", function()
	local w = world()
	local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 0) })
	local brute = w.cs:addEnemy(10, BRUTE, V(0, 0, -6))
	s.facing = V(0, 0, -1)
	s.lock = 10
	brute.lock = 1
	w.cs:startMove(brute, Moves.byId.E_BruteSlam, w.t, 0, nil, nil)
	w.run(1.15)
	w.press(1, "skill")
	w.run(0.4)
	eq(#w.find("hit", function(x)
		return x.kind == "reflect"
	end), 1)
	yes(brute.hp < 3000, "reflected damage")
end)
test("Shield: Aegis halves damage in the dome and taunts", function()
	local w = world()
	local s = w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 0) })
	local m = w.cs:addPlayer(2, "Mage", { pos = V(2, 0, 2) })
	local brute = w.cs:addEnemy(10, BRUTE, V(2, 0, -3))
	s.ult = 100
	w.press(1, "ult")
	w.run(0.1)
	eq(brute.taunt, 1, "taunted")
	brute.lock = 2
	w.cs:startMove(brute, Moves.byId.E_BruteSlam, w.t, 0, nil, nil)
	w.run(1.5)
	local full = math.floor(140 * (1 - 0.05) + 0.5)
	eq(m.stats.maxHp - m.hp, math.floor(140 * (1 - 0.05) * 0.5 + 0.5), "half of " .. full)
end)

-------------------------------------------------------------------------- healer
test("Healer alone heals itself for SOLO_HEAL_FRACTION of damage dealt", function()
	local w = world()
	local h = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 0) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	h.lock = 10
	h.hp = 500
	w.tap(1, "attack")
	w.run(0.4)
	local dealt = math.floor(22 * 0.9 + 0.5)
	eq(h.hp, 500 + math.floor(dealt * Config.SOLO_HEAL_FRACTION + 0.5))
end)
test("Healer in a crew heals the lowest ally for ALLY_HEAL_FRACTION", function()
	local w = world()
	local h = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 0) })
	local hurt = w.cs:addPlayer(2, "Warrior", { pos = V(30, 0, 0) })
	local fine = w.cs:addPlayer(3, "Mage", { pos = V(-30, 0, 0) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	h.lock = 10
	hurt.hp = 300
	fine.hp = fine.stats.maxHp - 10
	w.tap(1, "attack")
	w.run(0.4)
	local dealt = math.floor(22 * 0.9 + 0.5)
	eq(hurt.hp, 300 + math.floor(dealt * Config.ALLY_HEAL_FRACTION + 0.5))
	eq(#w.find("hit", function(x)
		return x.kind == "heal" and x.to == 2
	end), 1, "a heal event (life wisp) went to the hurt ally")
end)
test("Healer Siphon drains while held and stops on release", function()
	local w = world()
	local h = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 0) })
	local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -20))
	h.lock = 10
	w.press(1, "attack")
	w.run(1.42) -- 0.42 s to start, then 1 s = 4 ticks
	local after = 50000 - d.hp
	yes(after >= 3 * 14 and after <= 5 * 15, "about four ticks, got " .. after)
	w.release(1, "attack")
	local hpAtRelease = d.hp
	w.run(1)
	eq(d.hp, hpAtRelease, "stopped on release")
end)
test("Sanctuary: crew damage on enemies inside heals the crew inside", function()
	local w = world()
	local h = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 0) })
	local war = w.cs:addPlayer(2, "Warrior", { pos = V(0, 0, 3) })
	local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	h.ult = 100
	w.press(1, "ult")
	w.run(0.1)
	war.hp = 400
	war.lock = 10
	w.tap(2, "attack")
	w.run(0.6)
	yes(war.hp > 400, "warrior healed by its own damage in the zone")
	yes(d.hp < 50000)
end)

-------------------------------------------------------------------------- stagger, ult, downs
test("boss stagger fills slowly when closed, fully when open; staggered takes +50%", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local b = w.cs:addEnemy(10, BRUTE, V(0, 0, -5))
	p.lock = 10
	w.press(1, "attack")
	w.run(1.2) -- heavy: 25 stagger
	near(b.stagger, 25 * Config.STAGGER_CLOSED_MULT, 1e-6, "closed window")
	b.openUntil = w.t + 10
	b.stagger = 90
	w.release(1, "attack")
	w.press(1, "attack")
	w.run(1.2)
	yes(b.staggeredUntil > w.t, "staggered")
	eq(#w.find("stagger"), 1)
	local hp = b.hp
	w.release(1, "attack")
	w.tap(1, "attack")
	w.run(0.4)
	eq(hp - b.hp, math.floor(30 * Stats.BASE.Warrior.power * 1.5 + 0.5), "+50% while staggered")
end)
test("minions flinch out of their attack when poise breaks", function()
	local w, p, h, impact = huskVs("Warrior")
	h.stagger = 95 -- one light hit (6 stagger) from breaking
	w.tap(1, "attack") -- lands at ~0.19 s, well before the claw at 0.8 s
	w.run(impact - w.t + 0.2)
	eq(#w.find("flinch"), 1, "flinched")
	eq(p.hp, p.stats.maxHp, "the interrupted claw never landed")
end)
test("a minion's smaller poise bar (spec.poise) breaks after a few hits", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local spec = table.clone(HUSK)
	spec.poise = 12
	spec.firstDelay = 99
	w.cs:addEnemy(10, spec, V(0, 0, -4))
	p.lock = 10
	w.tap(1, "attack")
	w.run(0.45)
	w.tap(1, "attack")
	w.run(0.45)
	eq(#w.find("flinch"), 1, "two light hits (6 + 6) break a 12 poise bar")
end)
test("ultimate charges from damage dealt", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
	p.lock = 10
	w.tap(1, "attack")
	w.run(0.4)
	near(p.ult, 30 * Stats.BASE.Warrior.power * Config.ULT_PER_DAMAGE, 1e-6)
end)
test("solo Shield bashes for SOLO_SHIELD_DAMAGE x; in a crew, normal damage", function()
	local function bash(crewSize: number): number
		local w = world()
		w.cs:addPlayer(1, "Shield", { pos = V(0, 0, 0) })
		if crewSize > 1 then
			w.cs:addPlayer(2, "Warrior", { pos = V(40, 0, 40) })
		end
		local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -4))
		w.cs.entities[1].lock = 10
		w.tap(1, "attack")
		w.run(0.5)
		return 50000 - d.hp
	end
	local p = Stats.BASE.Shield.power
	eq(bash(2), math.floor(26 * p + 0.5), "crew bash")
	eq(bash(1), math.floor(26 * p * Config.SOLO_SHIELD_DAMAGE + 0.5), "solo bash")
end)
test("Warpath: longer reach and harder hits for 8 s", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local d = w.cs:addEnemy(10, DUMMY, V(0, 0, -11)) -- out of normal reach (6.5 + 1.5)
	p.lock = 10
	p.ult = 100
	w.press(1, "ult")
	w.run(0.5)
	w.tap(1, "attack")
	w.run(0.4)
	eq(50000 - d.hp, math.floor(30 * Stats.BASE.Warrior.power * 1.3 + 0.5), "spectral blade reached and hit harder")
	w.run(8)
	local hp = d.hp
	w.tap(1, "attack")
	w.run(0.4)
	eq(d.hp, hp, "buff expired: out of reach again")
end)
test("a downed player is revived by an ally standing near for 5 s", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Mage", { pos = V(0, 0, 0) })
	w.cs:addPlayer(2, "Warrior", { pos = V(0, 0, 4) })
	p.hp = 1
	w.cs:applyDamage({ id = 99 }, p, 10, nil, nil)
	yes(p.down, "downed")
	yes(not w.press(1, "attack"), "can't act while down")
	w.run(5.1)
	yes(not p.down, "revived")
	eq(p.hp, math.floor(p.stats.maxHp * Config.REVIVE_HEALTH))
end)
test("Ankh Throw revives a downed ally across its path", function()
	local w = world()
	local h = w.cs:addPlayer(1, "Healer", { pos = V(0, 0, 0) })
	local downed = w.cs:addPlayer(2, "Mage", { pos = V(0, 0, -12) })
	w.cs:addEnemy(10, DUMMY, V(0, 0, -20))
	h.lock = 10
	downed.hp = 0
	downed.down = true
	w.press(1, "skill")
	w.run(1)
	yes(not downed.down, "revived by the returning ankh")
end)
test("enemies die, are removed and reported", function()
	local w = world()
	local p = w.cs:addPlayer(1, "Warrior", { pos = V(0, 0, 0) })
	local h = w.cs:addEnemy(10, HUSK, V(0, 0, -4))
	p.lock = 10
	h.hp = 10
	w.tap(1, "attack")
	w.run(0.3)
	eq(#w.deaths, 1)
	eq(w.cs:get(10), nil)
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed")
end
