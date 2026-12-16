--!nonstrict
-- SobekBrain: the director for Sobek's fight. ASCENSION, roadmap item 2.
--
-- CombatService calls brain:think every step instead of its generic enemy AI, and the
-- hooks onLand (a hit landed), onDamaged, onFloor (hit the finale floor) and
-- onStruggle (a held player pressed a button). Everything an attack DOES to a player
-- still goes through CombatService (startMove -> telegraph, defender grace, dodge,
-- parry, block, armour, Aegis), so his attacks obey the same rules as every enemy.
--
-- Like CombatService it never touches an Instance. The place reads e.flooded,
-- e.untargetable, e.phase and the events it emits:
--   boss_phase { id, phase, name, flood }       boss_ripple { id, pos }
--   boss_submerge { id, on }                    boss_grab { id, victim, untilTime }
--   boss_grab_end { id, victim, broken }        boss_finale_ready { id, untilTime, pos }
--   boss_finale { id, killer, pos, start, cinematic, slowmo }
--   aura_unlock { layer, name, crew = { ids } }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Combat")
local Moves = require(Shared:WaitForChild("Moves")) :: any
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any
local Bosses = Shared:WaitForChild("Bosses")
local Sobek = require(Bosses:WaitForChild("Sobek")) :: any
local Arena = require(Bosses:WaitForChild("SobekArena")) :: any

local flat = Hitbox.flat
local flatUnit = Hitbox.flatUnit

local Brain = {}
Brain.__index = Brain

-- A small deterministic RNG (tests and the fight simulation replay exactly).
local function rng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

-- spec extras: crewSize, seed, curse
function Brain.new(service, e, spec)
	local self = setmetatable({}, Brain)
	self.random = rng(spec.seed or 7)
	self.crewSize = spec.crewSize or 1
	self.curse = spec.curse or 0
	self.phase = 1
	self.deck = {}
	self.history = {}
	self.attacks = 0
	self.next = nil -- the attack he's walking into range for
	self.walkSince = 0
	self.grab = nil
	self.finale = nil
	e.phase = 1
	e.phases = #Sobek.PHASES
	e.flooded = false
	e.radius = Sobek.RADIUS
	e.nextAttack = service.adapter.now() + Sobek.FIRST_ATTACK
	self:applyScale(service, e, self.crewSize, true)
	return self
end

-------------------------------------------------------------------------------- scaling

-- Crew size changed (join, leave): keep the same health FRACTION at the new maximum.
function Brain:applyScale(service, e, crewSize: number, fresh: boolean?)
	local scale = Sobek.scaleFor(crewSize)
	local frac = if fresh then 1 else e.hp / e.stats.maxHp
	self.crewSize = math.clamp(crewSize, 1, 4)
	self.scale = scale
	e.stats.maxHp = math.floor(Sobek.BASE_HP * scale.hp + 0.5)
	e.hp = math.max(1, math.floor(e.stats.maxHp * frac + 0.5))
	e.spec.poise = scale.poise
	e.stats.power = scale.power
	if not self.finale then
		e.hpFloor = math.floor(e.stats.maxHp * Sobek.FINALE.at + 0.5)
	end
end

function Brain:onCrewChanged(service, e)
	local n = 0
	for _, p in service:crew() do
		n += 1
	end
	if n > 0 and n ~= self.crewSize then
		self:applyScale(service, e, n)
	end
end

-------------------------------------------------------------------------------- choosing

function Brain:livingCrew(service)
	local list = {}
	for _, p in service:crew() do
		if p.hp > 0 and not p.down then
			table.insert(list, p)
		end
	end
	return list
end

function Brain:pickTarget(service, e, now)
	if e.taunt and (e.tauntUntil or 0) > now then
		local t = service:get(e.taunt)
		if t and t.hp > 0 and not t.down then
			return t
		end
	end
	local crew = self:livingCrew(service)
	if #crew == 0 then
		return nil
	end
	if Sobek.HUNT_REVIVERS then
		for _, p in crew do
			for _, d in service:crew() do
				if d.down and d ~= p and flat(d.pos - p.pos).Magnitude <= 9 then
					return p -- kneeling over a downed ally: he smells it
				end
			end
		end
	end
	local farthest = #crew > 1 and self.attacks % Sobek.TARGET_FARTHEST_EVERY == Sobek.TARGET_FARTHEST_EVERY - 1
	local best, bestD = nil, if farthest then -1 else math.huge
	for _, p in crew do
		local d = flat(p.pos - e.pos).Magnitude
		if (farthest and d > bestD) or (not farthest and d < bestD) then
			best, bestD = p, d
		end
	end
	return best
end

function Brain:draw(dist: number): string
	local phase = Sobek.PHASES[self.phase]
	local band = if dist > Sobek.FAR then "far" else "near"
	local last, prev = self.history[#self.history], self.history[#self.history - 1]
	for _pass = 1, 2 do
		if #self.deck == 0 then
			local d = table.clone(phase.deck)
			for i = #d, 2, -1 do -- Fisher-Yates with the brain's RNG
				local j = math.floor(self.random() * i) + 1
				d[i], d[j] = d[j], d[i]
			end
			self.deck = d
		end
		for i, id in self.deck do
			local a = Sobek.ATTACKS[id]
			local thrice = last == id and prev == id
			if a[band] and not thrice then
				table.remove(self.deck, i)
				return id
			end
		end
		self.deck = {} -- nothing in this deck fits: reshuffle once
	end
	return if band == "far" then "SOB_JawLunge" else "SOB_TailSweep"
end

-------------------------------------------------------------------------------- the loop

function Brain:think(service, e, now: number, dt: number)
	if self.finale then
		self:tickFinale(service, e, now)
		return
	end
	if self.grab then
		self:tickGrab(service, e, now)
		return
	end
	-- phase changes wait for the current move to end, then he roars
	local frac = e.hp / e.stats.maxHp
	local want = self.phase
	for i, p in Sobek.PHASES do
		if frac <= p.from then
			want = i
		end
	end
	self:wade(service, e, now)
	if now < e.busyUntil or now < e.staggeredUntil then
		return
	end
	if want > self.phase then
		self:enterPhase(service, e, want, now)
		return
	end
	if now < e.nextAttack then
		return
	end
	local target = self:pickTarget(service, e, now)
	if not target then
		return
	end
	local toT = flat(target.pos - e.pos)
	local dist = toT.Magnitude - target.radius - e.radius
	-- restless: camped in one spot too long, he relocates (charge or pool dive, alternating)
	if not self.anchor or flat(e.pos - self.anchor).Magnitude > Sobek.RESTLESS.radius then
		self.anchor, self.anchorSince = e.pos, now
	end
	local restless = if #self:livingCrew(service) <= 1 then Sobek.RESTLESS.soloTime else Sobek.RESTLESS.time
	if not self.next and now - self.anchorSince >= restless then
		self.relocations = (self.relocations or 0) + 1
		self.next = if self.relocations % 2 == 1 then "SOB_Charge" else "SOB_PoolDive"
		self.walkSince = now
		self.anchorSince = now
	end
	if not self.next then
		self.next = self:draw(dist)
		self.walkSince = now
	end
	local a = Sobek.ATTACKS[self.next]
	if dist > a.reach then
		-- walk in; if it takes too long, re-pick for the range he's at
		if now - self.walkSince > 3 then
			self.next = self:draw(dist)
			self.walkSince = now
			return
		end
		local facing = flatUnit(toT, e.facing)
		local step = math.min(Sobek.WALK_SPEED * dt, dist - a.reach * 0.8)
		e.facing = facing
		e.pos = self:leash(e.pos + facing * math.max(step, 0))
		service.adapter.setEnemyPosition(e, e.pos, facing)
		return
	end
	self:attack(service, e, self.next, target, now)
	self.next = nil
end

function Brain:leash(p: Vector3): Vector3
	local f = flat(p - Arena.CENTRE)
	if f.Magnitude > Sobek.LEASH then
		local c = Arena.CENTRE + f.Unit * Sobek.LEASH
		return Vector3.new(c.X, p.Y, c.Z)
	end
	return p
end

function Brain:attack(service, e, moveId: string, target, now: number)
	local def = Moves.byId[moveId]
	local a = Sobek.ATTACKS[moveId] or { open = 0 }
	e.facing = flatUnit(target.pos - e.pos, e.facing)
	e.lock = target.id
	service.adapter.setEnemyPosition(e, e.pos, e.facing)
	service:startMove(e, def, now, 0, nil, nil)
	self.attacks += 1
	table.insert(self.history, moveId)
	if #self.history > 8 then
		table.remove(self.history, 1)
	end
	-- open: from the last hit to the end of the recovery, plus the attack's extra
	local lastHit = def.hits[#def.hits]
	if lastHit then
		e.openFrom = now + lastHit.at
		e.openUntil = now + def.duration + a.open
	end
	local rest = Sobek.REST * self.scale.rest * Sobek.PHASES[self.phase].pace
	e.nextAttack = now + def.duration + a.open + rest
	if moveId == "SOB_JawLunge" then
		-- he lunges along the line just after the bite resolves (grace included)
		local dir = e.facing
		local distance = math.clamp(flat(target.pos - e.pos).Magnitude - e.radius, 0, a.lunge)
		service:schedule(now + lastHit.at + 0.15, function()
			if e.run and e.run.def == def and not e.run.cancelled then
				e.pos = self:leash(e.pos + dir * distance)
				service.adapter.setEnemyPosition(e, e.pos, dir)
			end
		end)
	elseif moveId == "SOB_Charge" then
		-- he charges down the lane just after it resolves, ending at its far end (leashed)
		local dir = e.facing
		service:schedule(now + lastHit.at + 0.1, function()
			if e.run and e.run.def == def and not e.run.cancelled then
				e.pos = self:leash(e.pos + dir * a.distance)
				service.adapter.setEnemyPosition(e, e.pos, dir)
				self.anchor, self.anchorSince = e.pos, service.adapter.now()
			end
		end)
	elseif moveId == "SOB_PoolDive" then
		self:poolDive(service, e, target, now)
	elseif moveId == "SOB_Submerge" then
		self:submerge(service, e, target, now)
	elseif moveId == "SOB_MudSpit" then
		-- a glob at every other player, released first so the spit stays his current move
		local glob = Moves.byId.SOB_MudGlob
		local spit = e.run
		for _, p in self:livingCrew(service) do
			if p ~= target then
				e.lock = p.id
				service:startMove(e, glob, now, 0, nil, nil)
			end
		end
		e.lock = target.id
		e.run = spit
		e.busyUntil = now + def.duration
		e.cancelAt = now + def.cancelFrom
	end
end

-------------------------------------------------------------------------------- phase 2: the flood

function Brain:enterPhase(service, e, phase: number, now: number)
	self.phase = phase
	self.deck = {}
	self.next = nil
	e.phase = phase
	local p = Sobek.PHASES[phase]
	e.flooded = p.flood
	service:emit("boss_phase", { id = e.id, phase = phase, name = p.name, flood = p.flood })
	local roar = Moves.byId.SOB_Roar
	service:startMove(e, roar, now, 0, nil, nil)
	e.openFrom, e.openUntil = 0, 0 -- a roar is not a punish window
	e.nextAttack = now + roar.duration + 0.4
end

-- Standing in one of the court's sunken pools slows you (wading). In the flood (phases 2-3)
-- the pools spill over and the slow zone grows (Arena.FLOOD_GROW).
function Brain:wade(service, e, now: number)
	if (self.wadeAt or 0) > now then
		return
	end
	self.wadeAt = now + 0.2
	for _, p in self:livingCrew(service) do
		if Arena.inPool(p.pos, e.flooded) then
			p.slows = p.slows or {}
			p.slows.wade = { untilTime = now + 0.35, mult = Sobek.WADE.slow }
		end
	end
end

function Brain:submerge(service, e, target, now: number)
	local S = Sobek.SUBMERGE
	local hunted = target.id
	local start = now + S.untargetableAt
	service:schedule(start, function()
		if self.finale or not (e.run and e.run.def.id == "SOB_Submerge") then
			return
		end
		e.untargetable = true
		service:emit("boss_submerge", { id = e.id, on = true })
	end)
	-- he swims toward the hunted player for S.time, a ripple every S.rippleEvery
	local steps = math.floor(S.time / S.rippleEvery)
	for i = 1, steps do
		service:schedule(start + i * S.rippleEvery, function()
			if not e.untargetable or self.finale then
				return
			end
			local t = service:get(hunted)
			if t and t.hp > 0 and not t.down then
				local to = flat(t.pos - e.pos)
				local move = math.min(to.Magnitude, S.swim * S.rippleEvery)
				if move > 0.01 then
					e.pos = self:leash(e.pos + to.Unit * move)
					e.facing = to.Unit
				end
			end
			service.adapter.setEnemyPosition(e, e.pos, e.facing)
			service:emit("boss_ripple", { id = e.id, pos = e.pos })
		end)
	end
	-- then the Ambush ring appears where he stopped; he surfaces at its impact
	local surfaceAt = start + steps * S.rippleEvery + 0.05
	e.busyUntil = surfaceAt
	e.nextAttack = math.huge
	service:schedule(surfaceAt, function()
		if self.finale or not e.untargetable then
			return
		end
		local amb = Moves.byId.SOB_Ambush
		local t = service:get(hunted)
		e.facing = if t then flatUnit(t.pos - e.pos, e.facing) else e.facing
		service:startMove(e, amb, surfaceAt, 0, nil, nil)
		local hitAt = surfaceAt + amb.hits[1].at
		service:schedule(hitAt, function()
			e.untargetable = false
			service:emit("boss_submerge", { id = e.id, on = false })
		end)
		e.openFrom = hitAt
		e.openUntil = surfaceAt + amb.duration + 0.3
		e.nextAttack = surfaceAt + amb.duration + 0.3 + Sobek.REST * self.scale.rest * Sobek.PHASES[self.phase].pace
	end)
end

-- Pool Dive: into the nearest pool, ripples under the floor, out of a DIFFERENT pool (the one
-- nearest his target) with an Eruption ring round it. He is untargetable while under.
function Brain:poolDive(service, e, target, now: number)
	local D = Sobek.POOL_DIVE
	local function poolPos(pool)
		return Arena.CENTRE + Vector3.new(pool[1], 0, pool[2])
	end
	local entry, best = nil, math.huge
	for i, pool in Arena.POOLS do
		local d = flat(poolPos(pool) - e.pos).Magnitude
		if d < best then
			entry, best = i, d
		end
	end
	local exit, bestExit = nil, math.huge
	for i, pool in Arena.POOLS do
		local d = flat(poolPos(pool) - target.pos).Magnitude
		if i ~= entry and d < bestExit then
			exit, bestExit = i, d
		end
	end
	local from, to = poolPos(Arena.POOLS[entry]), poolPos(Arena.POOLS[exit])
	local hunted = target.id
	service:schedule(now + D.hopAt, function()
		if self.finale or not (e.run and e.run.def.id == "SOB_PoolDive") then
			return
		end
		e.pos = Vector3.new(from.X, e.pos.Y, from.Z)
		e.untargetable = true
		service.adapter.setEnemyPosition(e, e.pos, e.facing)
		service:emit("boss_submerge", { id = e.id, on = true, pool = entry })
	end)
	local steps = math.floor(D.travel / D.rippleEvery)
	for i = 1, steps do
		service:schedule(now + D.hopAt + i * D.rippleEvery, function()
			if not e.untargetable or self.finale then
				return
			end
			local p = from:Lerp(to, i / steps)
			e.pos = Vector3.new(p.X, e.pos.Y, p.Z)
			service.adapter.setEnemyPosition(e, e.pos, e.facing)
			service:emit("boss_ripple", { id = e.id, pos = e.pos })
		end)
	end
	local surfaceAt = now + D.hopAt + D.travel + 0.05
	e.busyUntil = surfaceAt
	e.nextAttack = math.huge
	service:schedule(surfaceAt, function()
		if self.finale or not e.untargetable then
			return
		end
		e.pos = Vector3.new(to.X, e.pos.Y, to.Z)
		local t = service:get(hunted)
		e.facing = if t then flatUnit(t.pos - e.pos, e.facing) else e.facing
		service.adapter.setEnemyPosition(e, e.pos, e.facing)
		local er = Moves.byId.SOB_Erupt
		service:startMove(e, er, surfaceAt, 0, nil, nil)
		local hitAt = surfaceAt + er.hits[1].at
		service:schedule(hitAt, function()
			e.untargetable = false
			service:emit("boss_submerge", { id = e.id, on = false, pool = exit })
		end)
		self.anchor, self.anchorSince = e.pos, surfaceAt
		e.openFrom = hitAt
		e.openUntil = surfaceAt + er.duration + 2.0 -- he hauls himself out: a long punish window
		e.nextAttack = surfaceAt + er.duration + 2.0 + Sobek.REST * self.scale.rest * Sobek.PHASES[self.phase].pace
	end)
end

-------------------------------------------------------------------------------- phase 3: Death Roll

function Brain:onLand(service, e, victim, hit, run)
	if hit.onLand == "mud" then
		victim.slows = victim.slows or {}
		victim.slows.mud = { untilTime = service.adapter.now() + Sobek.MUD.time, mult = Sobek.MUD.slow }
	elseif hit.onLand == "grab" and not self.grab and victim.hp > 0 and not victim.down then
		local now = service.adapter.now()
		local G = Sobek.GRAB
		self.grab = { victim = victim.id, start = now, untilTime = now + G.maxTime, bar = 0, ticks = 0 }
		victim.heldBy = e.id
		service:cancel(victim, now)
		victim.blocking = false
		e.openFrom, e.openUntil = now, now + G.maxTime -- his roll is a full-rate stagger window
		if service.adapter.hold then
			service.adapter.hold(victim, e)
		end
		service:emit("boss_grab", { id = e.id, victim = victim.id, untilTime = now + G.maxTime })
	end
end

function Brain:tickGrab(service, e, now: number)
	local g = self.grab
	local G = Sobek.GRAB
	local victim = service:get(g.victim)
	if not victim or victim.hp <= 0 or victim.down then
		self:release(service, e, now, false)
		return
	end
	local due = math.floor((now - g.start) / G.tickEvery)
	while g.ticks < due and g.ticks < math.floor(G.maxTime / G.tickEvery) do
		g.ticks += 1
		service:applyDamage(e, victim, G.tickDamage, { damage = G.tickDamage }, { def = Moves.byId.SOB_DeathRoll, rank = 1 })
		if victim.hp <= 0 or victim.down then
			self:release(service, e, now, false)
			return
		end
	end
	if now >= g.untilTime then
		self:release(service, e, now, false)
	end
end

function Brain:onStruggle(service, e, victim, button)
	local g = self.grab
	if g and g.victim == victim.id and button == "attack" then
		self:addBreak(service, e, Sobek.GRAB.struggle)
	end
end

function Brain:onDamaged(service, e, from, amount: number)
	local g = self.grab
	if g and from.id ~= g.victim then
		self:addBreak(service, e, amount / self.scale.breakDamage * 100)
	end
	-- the killing blow: a player's hit after the prompt is up (not the hit that got him there)
	local f = self.finale
	if f and f.ready and not f.killer and from.kind == "player" and service.adapter.now() >= f.readyAt + Sobek.FINALE.prompt then
		self:killingBlow(service, e, from)
	end
end

function Brain:addBreak(service, e, amount: number)
	local g = self.grab
	g.bar += amount
	service:emit("boss_grab_bar", { id = e.id, bar = math.min(100, g.bar) })
	if g.bar >= 100 then
		self:release(service, e, service.adapter.now(), true)
	end
end

function Brain:release(service, e, now: number, broken: boolean)
	local g = self.grab
	if not g then
		return
	end
	self.grab = nil
	local G = Sobek.GRAB
	local victim = service:get(g.victim)
	if victim then
		victim.heldBy = nil
		if victim.hp > 0 and not victim.down then
			victim.iframesFrom = now
			victim.iframesUntil = now + G.releaseIframes
		end
		if service.adapter.hold then
			service.adapter.hold(victim, nil)
		end
	end
	service:interrupt(e, now)
	if broken then
		-- the crew (or the held player) broke the roll: he's thrown open
		e.openFrom, e.openUntil = now, now + G.openAfterBreak
		e.stagger = math.min((e.spec.poise or 100) - 1, e.stagger + G.staggerOnBreak)
		e.nextAttack = now + G.openAfterBreak + 0.4
	else
		e.openFrom, e.openUntil = now, now + 0.8
		e.nextAttack = now + 1.2
	end
	service:emit("boss_grab_end", { id = e.id, victim = g.victim, broken = broken })
end

-------------------------------------------------------------------------------- finale

-- CombatService calls this when his health reaches the floor (5%).
function Brain:onFloor(service, e, from)
	if self.finale then
		return
	end
	local now = service.adapter.now()
	if self.grab then
		self:release(service, e, now, true)
	end
	service:interrupt(e, now)
	e.untargetable = false
	e.busyUntil = math.huge
	e.nextAttack = math.huge
	e.staggeredUntil = 0
	self.finale = { ready = true, readyAt = now, untilTime = now + Sobek.FINALE.window }
	service:emit("boss_finale_ready", { id = e.id, untilTime = self.finale.untilTime, pos = e.pos })
end

function Brain:tickFinale(service, e, now: number)
	local f = self.finale
	if f.ready and not f.killer and now >= f.untilTime then
		-- nobody struck: the nearest player lands it, so the fight never stalls
		local best, bestD = nil, math.huge
		for _, p in self:livingCrew(service) do
			local d = flat(p.pos - e.pos).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
		self:killingBlow(service, e, best)
	end
end

function Brain:killingBlow(service, e, killer)
	local f = self.finale
	f.killer = if killer then killer.id else 0
	local now = service.adapter.now()
	local F = Sobek.FINALE
	local crew = {}
	for _, p in service:crew() do
		table.insert(crew, p.id)
	end
	service:emit("boss_finale", { id = e.id, killer = f.killer, pos = e.pos, start = now, cinematic = F.cinematic, slowmo = F.slowmo })
	service:emit("aura_unlock", { layer = Sobek.AURA.layer, name = Sobek.AURA.name, curse = self.curse, crew = crew })
	e.hpFloor = nil
	service:applyDamage(killer or e, e, e.hp, { damage = e.hp, heavy = true }, nil)
end

return Brain
