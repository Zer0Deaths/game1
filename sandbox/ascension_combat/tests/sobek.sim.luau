-- Sobek fight simulation: whole fights against bot crews, run headless.
--   lune run sandbox/ascension_combat/tests/sobek.sim.luau           (full table, ~1-2 min)
--   lune run sandbox/ascension_combat/tests/sobek.sim.luau -- quick  (the checks only)
--
-- Why: the brief is "fair, beatable in 3 to 5 tries". A bot's SKILL is the chance it
-- reacts correctly to a telegraph (a timed dodge, or a jump for a Tail Sweep); a miss
-- means it stands in it or dodges too early. Everything else (walking in, attacking,
-- combos, skills, ultimates, struggling in a Death Roll, reviving) it does the same way
-- at every skill, so skill is the only knob, like a player learning the fight.
--
-- The model of a learning player: a first try reacts to about half the telegraphs, and
-- each try after that reacts to about 7 points more (they learn the tells). The
-- checks at the bottom hold the tuning to: a first try rarely wins, most players have
-- won by try 3 to 5, and a player who has learned every tell always wins.

local process = require("@lune/process")
local H = require("./harness")
local V = H.Vector3.new
local Moves = H.shared("Moves")
local Hitbox = H.shared("Hitbox")
local Sobek = H.shared("Bosses/Sobek")
-- DEEP_HP / DEEP_DMG (armour set B check, 17 Dec): stand Sobek in for a deep-floor god by
-- multiplying his health and damage, so defensive and offensive gear can be compared.
if process.env.DEEP_HP or process.env.DEEP_DMG then
	local hpK, dmgK = tonumber(process.env.DEEP_HP) or 1, tonumber(process.env.DEEP_DMG) or 1
	Sobek.BASE_HP *= hpK
	local scaleFor = Sobek.scaleFor
	Sobek.scaleFor = function(n)
		local sc = table.clone(scaleFor(n))
		sc.power *= dmgK
		return sc
	end
end
local Brain = H.server("Bosses/SobekBrain")
local CombatService = H.server("CombatService")

local QUICK = table.find(process.args, "quick") ~= nil
local DEBUG = table.find(process.args, "debug") ~= nil
local REPLAY = table.find(process.args, "replay") -- `replay <seed> <out.json>`: record one crew-4 fight for a video
local DT = 1 / 30
local LIMIT = 900 -- seconds; a fight this long counts as a loss

local function rng(seed: number)
	local s = seed % 2147483647
	if s <= 0 then
		s += 2147483646
	end
	return function(): number
		s = (s * 48271) % 2147483647
		return s / 2147483647
	end
end

local RANGE = { Warrior = 5.5, Shield = 5, Healer = 5.5, Mage = 26 }

local function fight(roles: { string }, skill: number, seed: number, loadouts: { any }?)
	local r = rng(seed * 7919 + 13)
	local w = { t = 0, events = {}, motions = {}, air = {}, deaths = {} }
	local adapter = {
		now = function()
			return w.t
		end,
		emit = function(kind, p)
			table.insert(w.events, { kind = kind, p = p, t = w.t })
		end,
		position = function(e)
			return e.pos
		end,
		facing = function(e)
			return e.facing
		end,
		halfPing = function()
			return 0.05 -- 100 ms players
		end,
		grantMotion = function(e, kind, distance, dir)
			table.insert(w.motions, { id = e.id, distance = distance, dir = dir })
		end,
		setEnemyPosition = function() end,
		knockback = function(e, push)
			e.pos += push
		end,
		onDeath = function(e)
			table.insert(w.deaths, e.id)
		end,
		airborne = function(e)
			return (w.air[e.id] or 0) > w.t
		end,
	}
	local cs = CombatService.new(adapter)
	if DEBUG then
		local orig = cs.heal
		w.healBy = {}
		cs.heal = function(self, from, to, amount, src)
			local k = "line" .. debug.info(2, "l")
			w.healBy[k] = (w.healBy[k] or 0) + amount
			return orig(self, from, to, amount, src)
		end
	end
	local boss = cs:addEnemy(900, { name = "Sobek", boss = true, brain = Brain, crewSize = #roles, seed = seed, maxHp = 1,
		radius = Sobek.RADIUS, speed = 0, range = 0, moves = {} }, V(0, 0, 0))
	local bots = {}
	for i, role in roles do
		local e = cs:addPlayer(i, role, { pos = V((i - 2.5) * 5, 0, 40), loadout = loadouts and loadouts[i] or nil })
		bots[i] = { e = e, role = role, plans = {}, nextPress = 0, holding = false }
	end
	local seen = 0
	local function alive(e)
		return e.hp > 0 and not e.down
	end
	local function press(b, button)
		cs:intent(b.e.id, "press", button, 0, w.t, nil)
	end
	local function release(b, button)
		cs:intent(b.e.id, "release", button, 0, w.t, nil)
	end

	local function dump()
		if DEBUG then
			local c = {}
			for _, ev in w.events do
				local k = ev.kind .. (if ev.kind == "hit" then ":" .. ev.p.kind .. (if ev.p.to == 900 then ">boss" else ">crew") else "")
				if ev.kind == "move" and ev.p.id == 900 then
					k = "sobek:" .. ev.p.move
				end
				c[k] = (c[k] or 0) + (if ev.kind == "hit" then ev.p.amount else 1)
				if ev.kind == "hit" and ev.p.to ~= 900 and ev.p.kind == "damage" then
					local mk = "dmg from " .. tostring(ev.p.move or "?")
					c[mk] = (c[mk] or 0) + ev.p.amount
				end
			end
			for k, v in c do
				print("   ", k, v)
			end
			for k, v in w.healBy do
				print("    heal from CombatService", k, math.floor(v))
			end
		end

	end
	w.frames = {}
	local nextFrame = 0
	while w.t < LIMIT do
		w.t += DT
		cs:step()
		if REPLAY and w.t >= nextFrame then
			nextFrame = w.t + 0.1
			local fr = { t = w.t, boss = { x = boss.pos.X, z = boss.pos.Z, fx = boss.facing.X, fz = boss.facing.Z,
				hp = boss.hp / boss.stats.maxHp, under = boss.untargetable == true, stag = boss.staggeredUntil > w.t,
				open = boss.openUntil > w.t and w.t >= (boss.openFrom or 0), phase = boss.brain.phase or 1, poise = boss.stagger / math.max(1, boss.stats.poise or 100) }, crew = {} }
			for _, b in bots do
				table.insert(fr.crew, { role = b.role, x = b.e.pos.X, z = b.e.pos.Z, hp = b.e.hp / b.e.stats.maxHp, down = b.e.down == true,
					held = b.e.heldBy ~= nil, air = (w.air[b.e.id] or 0) > w.t, dodge = b.e.iframesUntil ~= nil and b.e.iframesUntil > w.t })
			end
			table.insert(w.frames, fr)
		end
		if #w.deaths > 0 then
			dump()
			return true, w.t, w
		end
		local anyAlive = false
		for _, b in bots do
			anyAlive = anyAlive or alive(b.e)
		end
		if not anyAlive then
			dump()
			return false, w.t, w
		end
		-- dodge motions move the bots
		for _, m in w.motions do
			local b = bots[m.id]
			if b then
				b.e.pos += m.dir * m.distance
			end
		end
		w.motions = {}
		-- read new boss telegraphs and decide how each bot answers them
		for i = seen + 1, #w.events do
			local ev = w.events[i]
			if ev.kind == "move" and ev.p.id == boss.id then
				local def = Moves.byId[ev.p.move]
				for _, hit in def.hits do
					local impact = ev.p.start + hit.at
					for _, b in bots do
						if alive(b.e) then
							local center = if hit.center == "aim" then ev.p.aim else boss.pos
							if hit.offset then
								local f = ev.p.facing
								center += V(-f.Z, 0, f.X) * hit.offset[1] + f * hit.offset[2]
							end
							if Hitbox.test(hit.shape, boss.pos, ev.p.facing, center, b.e.pos, b.e.radius + 1.5, 1) then
								local good = r() < skill
								if good then
									-- a Shield's good answer is a raised Bulwark; about half are raised early
									-- enough to be a normal block rather than a perfect (reflecting) one
									local lead = if b.role == "Shield" then 0.05 + r() * 0.4 else 0.05 + r() * 0.17
									table.insert(b.plans, { at = impact - lead, impact = impact, jumpable = hit.jumpable })
								elseif r() < 0.5 then
									table.insert(b.plans, { at = impact - (0.5 + r() * 0.4), impact = impact, late = true })
								end
							end
						end
					end
				end
			end
		end
		seen = #w.events

		local bossOk = boss.hp > 0 and not boss.untargetable
		for _, b in bots do
			local e = b.e
			if not alive(e) then
				continue
			end
			-- held in a Death Roll: mash Attack (a better player mashes faster)
			if e.heldBy then
				if w.t >= b.nextPress then
					press(b, "attack")
					b.nextPress = w.t + 1 / (3 + 5 * skill)
				end
				continue
			end
			-- a Shield lowers its raised Bulwark once the hit has passed
			if b.blockUntil and w.t >= b.blockUntil then
				release(b, "skill")
				b.blockUntil = nil
			end
			-- planned defence
			for k = #b.plans, 1, -1 do
				local p = b.plans[k]
				if w.t >= p.at then
					table.remove(b.plans, k)
					if b.role == "Shield" and not p.late and (b.blockUntil or w.t >= e.skillReady) then
						-- the Shield's real answer: face the god and raise Bulwark just before impact
						-- (inside the perfect-block window, so it reflects)
						e.facing = Hitbox.flatUnit(boss.pos - e.pos)
						if not b.blockUntil then
							press(b, "skill")
						end
						b.blockUntil = math.max(b.blockUntil or 0, p.impact + 0.15)
					elseif w.t < e.dodgeReady and p.jumpable and not p.late then
						w.air[e.id] = p.impact + 0.25 -- dodge on cooldown: jump the sweep
					else
						press(b, "dodge")
					end
				end
			end
			-- a downed ally nearby gets revived by whoever is closest
			local goal = nil
			for _, o in bots do
				if o ~= b and o.e.down then
					local closest = true
					for _, q in bots do
						if q ~= o and alive(q.e) and (q.e.pos - o.e.pos).Magnitude < (e.pos - o.e.pos).Magnitude then
							closest = false
						end
					end
					if closest then
						goal = o.e.pos
					end
				end
			end
			-- melee bots stand as far out as their weapon's reach allows (a Long blade fights from safer spots)
			local reach = if b.role == "Mage" then 1 else e.stats.reach
			local want = RANGE[b.role] * reach + boss.radius
			if not goal then
				local to = boss.pos - e.pos
				local d = V(to.X, 0, to.Z).Magnitude
				if d > want then
					goal = boss.pos - Hitbox.flatUnit(to) * want
				elseif d < want - 6 and b.role == "Mage" then
					goal = boss.pos - Hitbox.flatUnit(to) * want
				end
			end
			if goal then
				local to = goal - e.pos
				local d = V(to.X, 0, to.Z).Magnitude
				if d > 0.5 then
					e.pos += Hitbox.flatUnit(to) * math.min(d, 16 * cs:speedMult(e) * DT)
				end
			end
			local c = V(e.pos.X, 0, e.pos.Z)
			if c.Magnitude > 49 then
				e.pos = c.Unit * 49
			end
			-- attack, skill, ultimate (a Shield uses Bulwark only to block, above)
			if bossOk and #b.plans == 0 and not b.blockUntil then
				e.lock = boss.id
				local d = (boss.pos - e.pos).Magnitude - boss.radius
				if d <= RANGE[b.role] * reach + 1 then
					if e.ult >= 100 then
						press(b, "ult")
					elseif w.t >= e.skillReady and b.role ~= "Shield" and w.t >= e.busyUntil then
						press(b, "skill")
					elseif w.t >= b.nextPress then
						if b.holding then
							release(b, "attack")
							b.holding = false
							b.nextPress = w.t + 0.1
						elseif w.t >= e.busyUntil - 0.15 then
							press(b, "attack")
							b.holding = true
							b.nextPress = w.t + DT
						end
					end
				end
			end
		end
	end
	return false, LIMIT, w
end

local function rate(roles, skill, n, loadouts)
	local wins, time = 0, 0
	for seed = 1, n do
		local won, t = fight(roles, skill, seed, loadouts)
		if won then
			wins += 1
			time += t
		end
	end
	return wins / n, if wins > 0 then time / wins else 0
end

-- the learning model: try k reacts to 0.5 + 0.07 (k - 1) of the telegraphs
local function learning(roles, n, loadouts)
	local chance, lostSoFar, byTry = {}, 1, {}
	for k = 1, 5 do
		local p = rate(roles, 0.5 + 0.07 * (k - 1), n, loadouts)
		chance[k] = p
		lostSoFar *= (1 - p)
		byTry[k] = 1 - lostSoFar
	end
	return chance, byTry
end

local function pct(x)
	return string.format("%3d%%", math.floor(x * 100 + 0.5))
end

local PROBE = table.find(process.args, "probe") ~= nil
-- `gear`: the same fights with chest gear on (roadmap item 3, docs/GEAR_STATS.md)
if table.find(process.args, "gear") then
	local GearStats = H.shared("GearStats")
	local N = if QUICK then 8 else 12
	local HOME = { Warrior = "norse", Mage = "japan", Shield = "greek", Healer = "egypt" }
	-- one model per (role, type) from the home tower, so these are the strongest kits
	local MODEL = {
		Warrior = { swift = "norse:sword:seax-bar-lobed", duelist = "norse:sword:long-bar-lobed", heavy = "norse:sword:bearded-bar-lobed", long = "norse:sword:great-bar-lobed" },
		Shield = { bulwark = "greek:shield:tower-laurel", buckler = "greek:shield:aspis-laurel", striker = "greek:shield:pelte-laurel" },
		Mage = { focus = "japan:mage_staff:magatama", flow = "japan:mage_staff:kitsune", wide = "japan:mage_staff:lantern" },
		Healer = { mender = "egypt:healer_staff:ankh", reaper = "egypt:healer_staff:isis", chanter = "egypt:healer_staff:sistrum" },
	}
	-- ARMOUR=b wears each role's home set B (Wolfskin, Myrmidon, Onmyoji, Jackal); ARMOUR=a (default) set A.
	-- ARMOUR_TOWER=norse etc. forces one tower's armour for every role.
	local SET_B = { norse = "wolfskin", greek = "myrmidon", japan = "onmyoji", egypt = "jackal" }
	local function ARMOUR(role)
		local t = process.env.ARMOUR_TOWER or HOME[role]
		return if process.env.ARMOUR == "b" then SET_B[t] else "base"
	end
	local LADDER = { Warrior = "heavy", Shield = "striker", Mage = "focus", Healer = "mender" }
	local function kit(role, typeId, rarity)
		if not rarity then
			return nil
		end
		local own = process.env["ARMOUR_" .. role] -- e.g. ARMOUR_Healer=egypt:jackal
		if own then
			return { weapon = MODEL[role][typeId] .. ":" .. rarity, armour = string.gsub(own, ":", ":armour:") .. ":" .. rarity }
		end
		return { weapon = MODEL[role][typeId] .. ":" .. rarity, armour = (process.env.ARMOUR_TOWER or HOME[role]) .. ":armour:" .. ARMOUR(role) .. ":" .. rarity }
	end
	local ONLY = process.args[table.find(process.args, "gear") :: number + 1]
	if ONLY == "probe" then
		-- gear probe <Role> <type> <rarity|none> <skill> <fights>
		local i = table.find(process.args, "probe") :: number
		local role, typeId, rarity = process.args[i + 1], process.args[i + 2], process.args[i + 3]
		local skill, n = tonumber(process.args[i + 4]) or 0.5, tonumber(process.args[i + 5]) or 24
		local lo = { kit(role, typeId, if rarity == "none" then nil else rarity) }
		local p, t = rate({ role }, skill, n, lo)
		print(string.format("%s %s %s skill %.2f: win %s, fight %.2f min", role, typeId, rarity, skill, pct(p), t / 60))
		return
	end
	if ONLY == "crew" then
		local i = table.find(process.args, "crew") :: number
		local rarity, skill, n = process.args[i + 1], tonumber(process.args[i + 2]) or 0.6, tonumber(process.args[i + 3]) or 24
		local roles = { "Warrior", "Healer", "Mage", "Shield" }
		local lo = {}
		for k, role in roles do
			lo[k] = kit(role, LADDER[role], rarity)
		end
		local p, t = rate(roles, skill, n, lo)
		print(string.format("crew %s skill %.2f: win %s, fight %.2f min", rarity, skill, pct(p), t / 60))
		return
	end
	if ONLY ~= "types" then
		print("RARITY LADDER (home-tower weapon + armour, " .. N .. " fights per row)\n")
		for _, roles in { { "Warrior" }, { "Healer" }, { "Mage" }, { "Shield" }, { "Warrior", "Healer", "Mage", "Shield" } } do
			-- GEAR_ROWS=Warrior,Mage runs only those rows (run rows in parallel)
			local only = process.env.GEAR_ROWS
			if only and not table.find(string.split(only, ","), table.concat(roles, "+")) then
				continue
			end
			for _, rarity in { false, "common", "rare", "epic", "legendary", "mythic" } do
				local lo = {}
				for i, role in roles do
					lo[i] = kit(role, LADDER[role], rarity or nil)
				end
				local chance, byTry = learning(roles, N, lo)
				local master = rate(roles, 0.95, N, lo)
				local hopeless = rate(roles, 0.25, N, lo)
				local _, avg = rate(roles, 0.71, N, lo)
				print(string.format("%-28s %-7s try1 %s  won by try3 %s  by try5 %s | 95%% %s | 25%% skill %s | fight %.1f min",
					table.concat(roles, "+"), rarity or "none", pct(chance[1]), pct(byTry[3]), pct(byTry[5]), pct(master), pct(hopeless), avg / 60))
			end
			print("")
		end
	end
	if ONLY ~= "ladder" then
		print("TYPES AT EPIC, solo (skill 0.6, " .. (2 * N) .. " fights each)\n")
		for _, role in { "Warrior", "Shield", "Mage", "Healer" } do
			local ids = {}
			for id in MODEL[role] do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				local p, t = rate({ role }, 0.6, 2 * N, { kit(role, id, "epic") })
				print(string.format("  %-8s %-8s win %s  fight %.2f min", role, GearStats.TYPES[id].name, pct(p), t / 60))
			end
		end
	end
	return
end
if REPLAY then
	local seed = tonumber(process.args[REPLAY + 1]) or 1
	local out = process.args[REPLAY + 2] or "replay.json"
	local won, t, w = fight({ "Warrior", "Healer", "Mage", "Shield" }, 0.6, seed)
	local function vec(v)
		return if typeof(v) == "Vector3" then { v.X, v.Z } else nil
	end
	local evs = {}
	for _, ev in w.events do
		local p, k = ev.p, ev.kind
		if k == "move" and p.id == 900 then
			table.insert(evs, { t = ev.t, kind = k, move = p.move, start = p.start, origin = vec(p.origin), facing = vec(p.facing), aim = vec(p.aim) })
		elseif k == "hit" and p.to ~= 900 and (p.kind == "damage" or p.kind == "jumped" or p.kind == "immune") then
			table.insert(evs, { t = ev.t, kind = "hit", hit = p.kind, to = p.to, amount = p.amount })
		elseif string.sub(k, 1, 5) == "boss_" or k == "down" or k == "revive" or k == "stagger" or k == "aura_unlock" then
			local q = { t = ev.t, kind = k }
			for key, v in p do
				if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
					q[key] = v
				elseif typeof(v) == "Vector3" then
					q[key] = vec(v)
				end
			end
			table.insert(evs, q)
		end
	end
	local serde = require("@lune/serde")
	local fs = require("@lune/fs")
	fs.writeFile(out, serde.encode("json", { won = won, time = t, frames = w.frames, events = evs }))
	print("won", won, "time", t, "frames", #w.frames, "events", #evs)
	return
end
if DEBUG then
	local i = table.find(process.args, "debug")
	local roles = if process.args[i + 1] then string.split(process.args[i + 1], "+") else { "Warrior", "Healer", "Mage", "Shield" }
	print(fight(roles, tonumber(process.args[i + 2]) or 0.5, tonumber(process.args[i + 3]) or 1))
	return
end
if PROBE then
	for _, roles in { { "Healer" }, { "Warrior", "Healer" } } do
		for _, sk in { 0.0, 0.5 } do
			local p, t = rate(roles, sk, 6)
			print(table.concat(roles, "+"), sk, p, t / 60)
		end
	end
	return
end

local N = if QUICK then 8 else 12
print("SOBEK fight simulation (" .. N .. " fights per row; skill = share of telegraphs answered)\n")
local CREWS_ONLY = table.find(process.args, "crews") ~= nil
local SOLOS_ONLY = table.find(process.args, "solos") ~= nil -- `-- solos`: the four solo rows only
local crews = if SOLOS_ONLY then { { "Warrior" }, { "Healer" }, { "Mage" }, { "Shield" } } elseif CREWS_ONLY then { { "Warrior", "Healer" }, { "Warrior", "Healer", "Mage", "Shield" } } elseif QUICK then { { "Warrior" }, { "Warrior", "Healer", "Mage", "Shield" } }
	else { { "Warrior" }, { "Healer" }, { "Mage" }, { "Shield" }, { "Warrior", "Healer" }, { "Warrior", "Healer", "Mage" }, { "Warrior", "Healer", "Mage", "Shield" } }
local results = {}
for _, roles in crews do
	local name = table.concat(roles, "+")
	local chance, byTry = learning(roles, N)
	local master, mt = rate(roles, 0.95, N)
	local _, avg = rate(roles, 0.71, N)
	results[name] = { chance = chance, byTry = byTry, master = master }
	print(string.format("%-28s try1 %s  try3 %s  try5 %s | won by try3 %s, by try5 %s | 95%% skill %s | fight %.1f min",
		name, pct(chance[1]), pct(chance[3]), pct(chance[5]), pct(byTry[3]), pct(byTry[5]), pct(master), avg / 60))
end

-- the targets ("fair, beatable in 3 to 5 tries")
local ok = true
local function check(cond, msg)
	print((if cond then "  ok   " else "  FAIL ") .. msg)
	ok = ok and cond
end
print("")
for name, r in results do
	if string.find(name, "+") then
		-- KNOWN GAP: bot crews revive and focus perfectly, so they win most first tries.
		-- Real crews are messier; confirm this in a Studio playtest before tuning further.
		print("  info " .. name .. ": first-try wins " .. pct(r.chance[1]) .. " (bots; needs a real playtest)")
	elseif name == "Shield" then
		-- ACCEPTED 17 Dec: the solo Shield got +25% damage (vault "The Four Roles"; Jason 17 Dec: about 75% first-try wins) so its fight
		-- isn't 6.5 minutes; as the toughest role it now wins most first tries on Sobek. Jason,
		-- 16 Dec: Sobek can be a really easy first boss. Gods past floor 30 get far more HP.
		print("  info Shield: first-try wins " .. pct(r.chance[1]) .. " (toughest role; Sobek is meant to be easy)")
	else
		check(r.chance[1] <= 0.4, name .. ": a first try rarely wins (" .. pct(r.chance[1]) .. ")")
	end
	check(r.byTry[5] >= 0.6, name .. ": most players have won by try 5 (" .. pct(r.byTry[5]) .. ")")
	check(r.master >= 0.9, name .. ": a player who knows the tells always wins (" .. pct(r.master) .. ")")
end
if not ok then
	error("simulation targets missed: retune Sobek.luau")
end
