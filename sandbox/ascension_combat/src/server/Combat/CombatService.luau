--!nonstrict
-- CombatService: the server's combat simulation. ASCENSION COMBAT CORE.
--
-- One instance per encounter. It owns health, timing, hitboxes, i-frames, parry,
-- blocking, stagger, ultimate charge, heal-by-damage, downs and revives. It never
-- touches an Instance: the place talks to it through an `adapter` (positions in,
-- events out), which is why tests/ can run every rule headless in Lune.
--
-- Netcode in one paragraph. Clients send intents stamped with their server-clock
-- time. A player's move starts at that time (clamped by their ping), so the server's
-- timeline matches what the player saw. A player's hit is tested against enemy
-- positions REWOUND to what that player was looking at (half ping + interpolation,
-- capped by Config.MAX_REWIND). An enemy's hit on a player is held for a short grace
-- (the victim's half ping, capped) so a dodge, block or parry pressed in time on the
-- victim's screen still counts. Ties go to the defender, because on a phone a hit
-- you dodged "on your screen" and still took is what makes people quit.
--
-- Read docs/COMBAT.md for the state machine and the full rules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Combat")
local Config = require(Shared:WaitForChild("Config")) :: any
local Moves = require(Shared:WaitForChild("Moves")) :: any
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any
local Stats = require(Shared:WaitForChild("Stats")) :: any
local LockOn = require(Shared:WaitForChild("LockOn")) :: any
local History = require(script.Parent:WaitForChild("History")) :: any

local flat = Hitbox.flat
local flatUnit = Hitbox.flatUnit

export type Adapter = {
	now: () -> number,
	emit: (kind: string, payload: { [string]: any }, onlyTo: number?) -> (),
	position: (e: any) -> Vector3?, -- players: read the character; enemies: return e.pos
	facing: (e: any) -> Vector3?,
	halfPing: (e: any) -> number, -- seconds, one way
	grantMotion: (e: any, kind: string, distance: number, dir: Vector3, time: number) -> (),
	setEnemyPosition: (e: any, pos: Vector3, facing: Vector3) -> (),
	knockback: (e: any, push: Vector3, launch: number) -> (),
	onDeath: (e: any) -> (),
	airborne: ((e: any) -> boolean)?, -- optional: is a player in the air (jumpable hits)
}

local CombatService = {}
CombatService.__index = CombatService

----------------------------------------------------------------------------------- setup

function CombatService.new(adapter: Adapter)
	local self = setmetatable({}, CombatService)
	self.adapter = adapter
	self.entities = {} :: { [number]: any }
	self.queue = {} :: { { t: number, fn: () -> () } }
	self.zones = {} :: { any }
	self.channels = {} :: { [number]: any }
	self.lastStep = adapter.now()
	return self
end

local function baseEntity(id: number, kind: string, team: string, stats: any, pos: Vector3)
	return {
		id = id,
		kind = kind,
		team = team,
		stats = stats,
		hp = stats.maxHp,
		ult = 0,
		radius = Config.PLAYER_RADIUS,
		pos = pos,
		facing = Vector3.new(0, 0, -1),
		history = History.new(Config.HISTORY_SECONDS),
		run = nil :: any, -- the move running now
		busyUntil = 0,
		cancelAt = 0,
		iframesFrom = -1,
		iframesUntil = -1,
		dodgeAt = -math.huge,
		dodgeReady = 0,
		skillReady = 0,
		combo = 0,
		comboExpires = 0,
		hold = nil :: any,
		buffer = nil :: any,
		blocking = false,
		blockRaisedAt = -math.huge,
		braceAt = -math.huge,
		buffs = {} :: { [string]: number },
		stagger = 0,
		staggeredUntil = 0,
		openUntil = 0,
		flinchUntil = 0,
		down = false,
		revive = 0,
		lock = nil :: number?,
		ranks = {} :: { [string]: number },
		tokens = Config.MAX_INTENTS_PER_SECOND,
		tokenTime = 0,
		lastHitAt = 0,
	}
end

-- opts: { level, loadout, ranks, userId, pos }
function CombatService:addPlayer(id: number, role: string, opts: any?)
	assert(Moves.kits[role], "unknown role " .. tostring(role))
	local o = opts or {}
	local stats, ignored = Stats.compute(role, o.level or 1, o.loadout)
	local e = baseEntity(id, "player", "crew", stats, o.pos or Vector3.zero)
	e.role = role
	e.kit = Moves.kits[role]
	e.userId = o.userId
	e.ranks = o.ranks or {}
	e.ignoredGear = ignored
	self.entities[id] = e
	return e
end

-- spec: { name, maxHp, armor, power, radius, speed, range, moves = { ids }, rest, boss, dummy }
function CombatService:addEnemy(id: number, spec: any, pos: Vector3)
	local e = baseEntity(id, "enemy", "foe", Stats.enemy(spec.maxHp, spec.power, spec.armor), pos)
	e.spec = spec
	e.name = spec.name
	e.radius = spec.radius or 2
	e.boss = spec.boss == true
	e.nextAttack = self.adapter.now() + (spec.firstDelay or 1.2)
	e.home = pos
	self.entities[id] = e
	-- a boss director (spec.brain, e.g. Bosses/SobekBrain) takes over thinking and
	-- gets the hooks below: onLand, onDamaged, onFloor, onStruggle
	if spec.brain then
		e.brain = spec.brain.new(self, e, spec)
	end
	return e
end

function CombatService:remove(id: number)
	self.entities[id] = nil
	self.channels[id] = nil
end

function CombatService:get(id: number)
	return self.entities[id]
end

--------------------------------------------------------------------------------- helpers

local function alive(e: any): boolean
	return e ~= nil and e.hp > 0 and not e.down
end

function CombatService:schedule(t: number, fn: () -> ())
	local q = self.queue
	local i = #q
	while i >= 1 and q[i].t > t do
		i -= 1
	end
	table.insert(q, i + 1, { t = t, fn = fn })
end

function CombatService:emit(kind: string, payload: { [string]: any }, onlyTo: number?)
	self.adapter.emit(kind, payload, onlyTo)
end

function CombatService:crew(): { any }
	local list = {}
	for _, e in self.entities do
		if e.team == "crew" then
			table.insert(list, e)
		end
	end
	return list
end

function CombatService:foesOf(e: any): { any }
	local list = {}
	for _, o in self.entities do
		-- untargetable: a submerged boss can't be hit, locked or chosen
		if o.team ~= e.team and alive(o) and not o.untargetable then
			table.insert(list, o)
		end
	end
	return list
end

-- Where `e` was at server time t (rewound), falling back to now.
local function posAt(e: any, t: number): Vector3
	return e.history:sample(t) or e.pos
end

-- Effective (client-side) time of a player's press: their stamp, but never earlier
-- than their ping explains (stops a cheater claiming a dodge "back in time").
function CombatService:effectiveTime(e: any, clientTime: number?): number
	local now = self.adapter.now()
	local half = math.min(self.adapter.halfPing(e), Config.CLIENT_CLOCK_SLACK)
	local earliest = now - half - 0.03
	local t = if type(clientTime) == "number" and clientTime == clientTime then clientTime else now - half
	return math.clamp(t, earliest, now)
end

function CombatService:lockTarget(e: any): any?
	local t = e.lock and self.entities[e.lock]
	if t and alive(t) and not t.untargetable and t.team ~= e.team and flat(t.pos - e.pos).Magnitude <= Config.LOCK_BREAK_RANGE then
		return t
	end
	return nil
end

local function rankOf(e: any, moveId: string): number
	return math.clamp(e.ranks[moveId] or 1, 1, 5)
end

----------------------------------------------------------------------------------- intents

-- Every client message ends up here. Returns false (and tells the client) when refused.
function CombatService:intent(id: number, op: string, button: any, seq: number?, clientTime: number?, dir: Vector3?): boolean
	local e = self.entities[id]
	if not e or e.kind ~= "player" then
		return false
	end
	local now = self.adapter.now()
	-- token bucket: MAX_INTENTS_PER_SECOND, refilled continuously
	e.tokens = math.min(Config.MAX_INTENTS_PER_SECOND, e.tokens + (now - e.tokenTime) * Config.MAX_INTENTS_PER_SECOND)
	e.tokenTime = now
	if e.tokens < 1 then
		return false
	end
	e.tokens -= 1

	-- held by a boss (Sobek's Death Roll): presses become struggles, nothing else runs
	if e.heldBy then
		local boss = self.entities[e.heldBy]
		if op == "press" and boss and boss.brain and boss.brain.onStruggle then
			boss.brain:onStruggle(self, boss, e, button)
		end
		return false
	end

	if dir ~= nil and (typeof(dir) ~= "Vector3" or dir.Magnitude ~= dir.Magnitude) then
		dir = nil
	end
	if op == "lock" then
		if button == 0 or button == nil then
			e.lock = nil
			return true
		end
		local t = type(button) == "number" and self.entities[button]
		if t and t.team ~= e.team and alive(t) and flat(t.pos - e.pos).Magnitude <= Config.LOCK_RANGE then
			e.lock = button
			return true
		end
		return false
	end
	if type(button) ~= "string" then
		return false
	end
	local eff = self:effectiveTime(e, clientTime)
	local s = seq or 0
	if op == "press" then
		return self:press(e, button, eff, s, dir)
	elseif op == "release" then
		return self:release(e, button, eff)
	end
	return false
end

function CombatService:reject(e: any, seq: number, reason: string): boolean
	self:emit("reject", { id = e.id, seq = seq, reason = reason }, e.id)
	return false
end

function CombatService:press(e: any, button: string, eff: number, seq: number, dir: Vector3?): boolean
	if not alive(e) then
		return self:reject(e, seq, "down")
	end
	local kit = e.kit
	if button == "attack" then
		-- light on release, heavy when the hold passes kit.holdTime
		e.hold = { button = "attack", at = eff, seq = seq, dir = dir, fired = false }
		local hold = e.hold
		self:schedule(eff + kit.holdTime, function()
			if e.hold == hold and not hold.fired then
				hold.fired = true
				self:tryStart(e, kit.heavy, eff + kit.holdTime, seq, dir, "heavy")
			end
		end)
		return true
	elseif button == "dodge" then
		return self:tryStart(e, kit.dodge, eff, seq, dir, "dodge")
	elseif button == "skill" then
		if kit.skillIsHold then
			e.hold = { button = "skill", at = eff, seq = seq, dir = dir, fired = true }
		end
		return self:tryStart(e, kit.skill, eff, seq, dir, "skill")
	elseif button == "ult" then
		if e.ult < 100 then
			return self:reject(e, seq, "ult not ready")
		end
		return self:tryStart(e, kit.ult, eff, seq, dir, "ult")
	end
	return false
end

function CombatService:release(e: any, button: string, eff: number): boolean
	local hold = e.hold
	if button == "attack" and hold and hold.button == "attack" then
		e.hold = nil
		if not hold.fired then
			hold.fired = true
			-- a tap: next combo step
			local kit = e.kit
			local step = if eff <= e.comboExpires then (e.combo % #kit.combo) + 1 else 1
			return self:tryStart(e, kit.combo[step], eff, hold.seq, hold.dir, "attack", step)
		end
		self:endChannel(e, eff)
		return true
	elseif button == "skill" and hold and hold.button == "skill" then
		e.hold = nil
		self:lowerBlock(e, eff)
		return true
	end
	return true
end

-- Start a move now if possible, else buffer it briefly, else refuse.
function CombatService:tryStart(e: any, moveId: string, eff: number, seq: number, dir: Vector3?, button: string, comboStep: number?): boolean
	local def = Moves.byId[moveId]
	local now = self.adapter.now()
	if not alive(e) then
		return self:reject(e, seq, "down")
	end
	if now < e.staggeredUntil or now < e.flinchUntil then
		return self:reject(e, seq, "staggered")
	end
	if button == "dodge" and now < e.dodgeReady then
		return self:reject(e, seq, "dodge cooldown")
	end
	if button == "skill" and now < e.skillReady then
		return self:reject(e, seq, "skill cooldown")
	end
	if now < e.busyUntil then
		local run = e.run
		local canCancel = button == "dodge" and run and not run.def.ult and now >= e.cancelAt
		if not canCancel then
			if e.busyUntil - now <= Config.INPUT_BUFFER and button ~= "ult" then
				e.buffer = { moveId = moveId, eff = eff, seq = seq, dir = dir, button = button, comboStep = comboStep, until_ = e.busyUntil + Config.INPUT_BUFFER }
				return true
			end
			return self:reject(e, seq, "busy")
		end
		self:cancel(e, now)
	end
	-- a buffered press starts when the last move ends, not at its old timestamp
	local start = math.max(eff, e.busyUntil)
	self:startMove(e, def, start, seq, dir, comboStep)
	return true
end

-------------------------------------------------------------------------------- moves

function CombatService:cancel(e: any, now: number)
	local run = e.run
	if run then
		run.cancelled = true
		run.cancelledAt = now
	end
	e.run = nil
	e.busyUntil = now
	self:endChannel(e, now)
end

function CombatService:startMove(e: any, def: any, start: number, seq: number, dir: Vector3?, comboStep: number?)
	local now = self.adapter.now()
	local target = self:lockTarget(e)
	local half = if e.kind == "player" then math.min(self.adapter.halfPing(e), Config.MAX_REWIND) else 0
	-- where the attacker saw its target when it pressed
	local seenAt = start - half - (if e.kind == "player" then Config.INTERP_DELAY else 0)
	local targetPos = target and posAt(target, math.max(seenAt, now - Config.MAX_REWIND)) or nil

	local facing: Vector3
	if def.snap and targetPos then
		facing = flatUnit(targetPos - e.pos, e.facing)
	elseif dir and flat(dir).Magnitude > 0.1 and def.button ~= "dodge" then
		facing = flatUnit(dir, e.facing)
	else
		facing = flatUnit(self.adapter.facing(e) or e.facing, e.facing)
	end
	e.facing = facing

	local timeScale = 1
	if e.buffs.warpath and e.buffs.warpath > start then
		timeScale = 1 / Moves.special.warpath.speed
	end
	-- gear attack speed (GearStats): attacks and heavies only, never dodges, skills or ults
	if e.kind == "player" and (def.button == "attack" or def.button == "heavy") then
		timeScale /= e.stats.speed
	end
	local rank = rankOf(e, def.id)
	local aim = targetPos or (e.pos + facing * 18)
	local run = {
		def = def,
		start = start,
		seq = seq,
		facing = facing,
		aim = aim,
		target = target and target.id or nil,
		rank = rank,
		timeScale = timeScale,
		reach = if e.kind == "player" then e.stats.reach else 1,
		hitsDone = 0,
	}
	e.run = run
	e.busyUntil = start + def.duration * timeScale
	e.cancelAt = start + def.cancelFrom * timeScale
	e.buffer = nil
	if comboStep then
		e.combo = comboStep
		e.comboExpires = e.busyUntil + e.kit.comboWindow
	elseif def.button ~= "dodge" and e.kit then
		e.combo = 0
	end
	if def.iframes then
		e.iframesFrom = start + def.iframes[1]
		e.iframesUntil = start + def.iframes[2]
	end
	if def.cooldown then
		e.skillReady = start + def.cooldown * e.stats.haste
	end
	if def.button == "dodge" then
		e.dodgeAt = start
		-- gear never touches the dodge: it's the skill check every fight is tuned around
		e.dodgeReady = start + Config.DODGE_COOLDOWN
		e.blocking = false
	end
	if def.ult then
		e.ult = 0
	end

	-- movement the client is allowed to make (it moves its own character)
	if def.motion then
		local m = def.motion
		local mdir: Vector3
		local distance = m.distance
		if m.kind == "lunge" or m.kind == "charge" then
			mdir = facing
			if m.kind == "lunge" and targetPos then
				distance = math.clamp(flat(targetPos - e.pos).Magnitude - (target.radius + e.radius), 0, m.distance)
			end
		else
			-- dodge / blink: stick direction, else away from the lock target, else back
			if dir and flat(dir).Magnitude > 0.1 then
				mdir = flatUnit(dir)
			elseif targetPos then
				mdir = flatUnit(e.pos - targetPos)
			else
				mdir = -facing
			end
		end
		self.adapter.grantMotion(e, m.kind, distance, mdir, m.time)
	end

	self:emit("move", {
		id = e.id,
		move = def.id,
		start = start,
		seq = seq,
		origin = e.pos,
		facing = facing,
		aim = aim,
		target = run.target,
		rank = rank,
		owner = e.userId,
		timeScale = timeScale,
		reach = run.reach, -- gear reach: clients scale the effect with the hitbox
		telegraph = def.telegraph,
	})

	for index, hit in def.hits do
		local at = start + hit.at * timeScale
		-- A projectile, or a hit that lands after the move ends (Glyph Orb), is "in
		-- flight" once released: finishing or dodge-cancelling the move after the
		-- release doesn't stop it. Cancelling BEFORE the release does.
		local detached = hit.projectile ~= nil or hit.at > def.duration
		local releaseAt = start + (if hit.projectile then hit.at else def.cancelFrom) * timeScale
		if hit.projectile and target then
			-- homing projectile: lands when it reaches the target
			local travel = flat(targetPos - e.pos).Magnitude / hit.projectile
			at += travel
		end
		self:schedule(math.max(at, now), function()
			if not alive(e) then
				return
			end
			if detached then
				if run.cancelled and (run.cancelledAt or 0) < releaseAt then
					return
				end
			elseif e.run ~= run or run.cancelled then
				return
			end
			self:resolveHit(e, run, hit, index, at)
		end)
	end
	if def.special then
		self:startSpecial(e, run, def.special, start)
	end
end

------------------------------------------------------------------------------ hit resolution

-- Facing at the moment of the hit: snap moves keep tracking a locked target within 45
-- degrees of where they started (forgiving on a phone, but you can still whiff).
local function hitFacing(e: any, run: any, targetPos: Vector3?): Vector3
	if run.def.snap and targetPos then
		local f = flatUnit(targetPos - e.pos, run.facing)
		if f:Dot(run.facing) >= math.cos(math.rad(45)) then
			return f
		end
	end
	return run.facing
end

function CombatService:resolveHit(e: any, run: any, hit: any, index: number, at: number)
	local now = self.adapter.now()
	local shape = Hitbox.scaled(hit.shape, Config.RANK_SIZE[run.rank] * (run.reach or 1))
	local reach = 1
	if e.buffs.warpath and e.buffs.warpath > at and shape.kind == "arc" then
		reach = Moves.special.warpath.reach
	end

	if e.kind == "player" then
		local half = math.min(self.adapter.halfPing(e), Config.MAX_REWIND)
		local rewind = math.max(at - half - Config.INTERP_DELAY, now - Config.MAX_REWIND)
		local origin = posAt(e, math.min(now, at + half))
		local target = run.target and self.entities[run.target]
		local targetPos = target and posAt(target, rewind) or nil
		local facing = hitFacing({ pos = origin }, run, targetPos)
		local center = if hit.center == "aim" then run.aim elseif hit.center == "target" and targetPos then targetPos else origin
		local victims = {}
		if hit.projectile and target and alive(target) then
			-- a homing projectile only ever hits what it was sent at
			table.insert(victims, target)
		else
			for _, foe in self:foesOf(e) do
				local p = posAt(foe, rewind)
				if Hitbox.test(shape, origin, facing, center, p, foe.radius, reach) then
					table.insert(victims, { foe = foe, d = flat(p - origin).Magnitude })
				end
			end
			table.sort(victims, function(a, b)
				return a.d < b.d
			end)
			for i, v in victims do
				victims[i] = v.foe
			end
		end
		local limit = hit.maxTargets or math.huge
		local dealt = 0
		for i, foe in victims do
			if i > limit then
				break
			end
			dealt += self:damageFoe(e, foe, hit, run, origin)
		end
		run.dealt = (run.dealt or 0) + dealt
	else
		-- enemy attack: resolved per player after that player's grace
		local center = if hit.center == "aim" then run.aim else e.pos
		if hit.offset then
			-- offset = { right, forward } in the attack's facing frame (Mud Spit's spread)
			local right = Vector3.new(-run.facing.Z, 0, run.facing.X)
			center += right * hit.offset[1] + run.facing * hit.offset[2]
		end
		for _, victim in self:foesOf(e) do
			local grace = if victim.kind == "player" then math.min(self.adapter.halfPing(victim), Config.MAX_DEFENDER_GRACE) else 0
			self:schedule(at + grace, function()
				if run.cancelled or not alive(victim) then
					return
				end
				-- the victim's position as their own screen had it at impact
				local p = victim.pos
				if not Hitbox.test(shape, e.pos, run.facing, center, p, victim.radius, 1) then
					return
				end
				-- a jumpable hit (Tail Sweep) passes under a player who is in the air
				if hit.jumpable and self.adapter.airborne and self.adapter.airborne(victim) then
					self:emit("hit", { from = e.id, to = victim.id, amount = 0, kind = "jumped", pos = victim.pos })
					return
				end
				self:damagePlayer(e, victim, hit, run, at)
			end)
		end
	end
end

-- Player -> enemy. Returns damage dealt.
function CombatService:damageFoe(e: any, foe: any, hit: any, run: any, origin: Vector3): number
	local now = self.adapter.now()
	local amount = hit.damage * e.stats.power
	if e.buffs.warpath and e.buffs.warpath > now then
		amount *= Moves.special.warpath.damage
	end
	if foe.staggeredUntil > now then
		amount *= Config.STAGGERED_DAMAGE_MULT
	end
	if e.role == "Shield" and #self:crew() == 1 then
		amount *= Config.SOLO_SHIELD_DAMAGE
	end
	amount = math.floor(amount * (1 - foe.stats.armor) + 0.5)
	if amount <= 0 then
		return 0
	end
	self:applyDamage(e, foe, amount, hit, run)
	if foe.brain and foe.brain.onDamaged then
		foe.brain:onDamaged(self, foe, e, amount)
	end

	-- stagger and flinch
	local gain = hit.stagger * e.stats.stagger
	-- open = the recovery after an attack's last hit (openFrom..openUntil), or a parry
	if foe.boss and (now > foe.openUntil or now < (foe.openFrom or 0)) then
		gain *= Config.STAGGER_CLOSED_MULT
	end
	if foe.staggeredUntil <= now and gain > 0 then
		foe.stagger += gain
		-- minions can have a smaller bar (spec.poise) so they flinch after a few hits
		if foe.stagger >= (foe.spec and foe.spec.poise or Config.STAGGER_MAX) then
			foe.stagger = 0
			if foe.boss then
				foe.staggeredUntil = now + Config.STAGGER_DURATION
				self:interrupt(foe, now)
				self:emit("stagger", { id = foe.id, untilTime = foe.staggeredUntil })
			elseif not foe.spec.dummy then
				foe.flinchUntil = now + Config.FLINCH_TIME
				self:interrupt(foe, now)
				self:emit("flinch", { id = foe.id })
			end
		end
	end
	if hit.knockback or hit.launch then
		local push = flatUnit(foe.pos - origin, run.facing) * (hit.knockback or 0)
		if not foe.boss then
			self.adapter.knockback(foe, push, hit.launch or 0)
		end
	end
	e.ult = math.min(100, e.ult + amount * Config.ULT_PER_DAMAGE * e.stats.ultCharge)

	-- HEALER: every point of damage is a heal (the role's one rule)
	if e.role == "Healer" then
		self:healByDamage(e, foe, amount)
	end
	-- SANCTUARY: crew damage on an enemy standing in it heals the crew in it. The heal is
	-- SHARED by everyone inside (the Sobek fight simulation showed a full crew each
	-- getting the whole amount could never go down).
	for _, z in self.zones do
		if z.kind == "sanctuary" and z.untilTime > now and flat(foe.pos - z.pos).Magnitude <= z.radius then
			local inside = {}
			for _, ally in self:crew() do
				if alive(ally) and flat(ally.pos - z.pos).Magnitude <= z.radius then
					table.insert(inside, ally)
				end
			end
			for _, ally in inside do
				self:heal(z.owner, ally, amount * Moves.special.sanctuary.crewHeal / #inside, foe.pos)
			end
		end
	end
	return amount
end

function CombatService:applyDamage(from: any, to: any, amount: number, hit: any, run: any)
	-- hpFloor: a boss can't drop below it (Sobek's finale starts at 5%)
	local floorHp = to.hpFloor
	if floorHp and to.hp - amount <= floorHp then
		amount = math.max(0, to.hp - floorHp)
	end
	to.hp = math.max(0, to.hp - amount)
	to.lastHitAt = self.adapter.now()
	self:emit("hit", { from = from.id, to = to.id, amount = amount, kind = "damage", pos = to.pos, move = run and run.def.id, heavy = hit and hit.heavy, rank = run and run.rank or 1 })
	if to.hp <= 0 then
		if to.kind == "player" then
			to.hp = 0
			to.down = true
			to.downs = (to.downs or 0) + 1
			to.revive = 0
			self:cancel(to, self.adapter.now())
			to.blocking = false
			self:emit("down", { id = to.id })
		else
			self:interrupt(to, self.adapter.now())
			self:emit("death", { id = to.id })
			self.adapter.onDeath(to)
			self.entities[to.id] = nil
		end
	elseif floorHp and to.hp <= floorHp and to.brain and to.brain.onFloor then
		to.brain:onFloor(self, to, from)
	end
end

function CombatService:heal(from: any, to: any, amount: number, sourcePos: Vector3?)
	if not alive(to) or amount <= 0 then
		return 0
	end
	local healed = math.min(to.stats.maxHp - to.hp, math.floor(amount + 0.5))
	if healed <= 0 then
		return 0
	end
	to.hp += healed
	if from and from.kind == "player" then
		from.ult = math.min(100, from.ult + healed * Config.ULT_PER_HEAL * from.stats.ultCharge)
	end
	-- `pos` is where the life wisp starts (the enemy that was hit), for the VFX
	self:emit("hit", { from = from and from.id, to = to.id, amount = healed, kind = "heal", pos = sourcePos or to.pos })
	return healed
end

function CombatService:healByDamage(healer: any, foe: any, amount: number)
	local others = 0
	local lowest, lowestFrac = healer, healer.hp / healer.stats.maxHp
	for _, ally in self:crew() do
		if ally ~= healer and alive(ally) then
			others += 1
			local frac = ally.hp / ally.stats.maxHp
			if frac < lowestFrac then
				lowest, lowestFrac = ally, frac
			end
		end
	end
	-- Solo, the Healer heals only itself, and gear Healing doesn't raise that: the total
	-- self-heal is tied to the god's health, so it can't grow into endless sustain
	-- (gear sim: Healing gear let a solo Healer who ignored the tells beat Sobek).
	if others == 0 then
		self:heal(healer, healer, amount * Config.SOLO_HEAL_FRACTION, foe.pos)
		return
	end
	self:heal(healer, lowest, amount * Config.ALLY_HEAL_FRACTION * healer.stats.healPower, foe.pos)
end

-- Enemy -> player, with every defence checked at the impact time `at`.
function CombatService:damagePlayer(attacker: any, victim: any, hit: any, run: any, at: number)
	local now = self.adapter.now()
	local raw = hit.damage * attacker.stats.power

	-- 1. i-frames (dodge). A dodge that started just before impact is PERFECT.
	if at >= victim.iframesFrom and at <= victim.iframesUntil then
		local sinceDodge = at - victim.dodgeAt
		if sinceDodge >= 0 and sinceDodge <= Config.PARRY_WINDOW then
			-- the Warrior's Dash Step turns a perfect dodge into a Parry
			if victim.kit and Moves.byId[victim.kit.dodge].special == "parry" and victim.dodgeAt == victim.iframesFrom then
				return self:parry(victim, attacker, raw)
			end
			victim.ult = math.min(100, victim.ult + Config.PERFECT_DODGE_ULT * victim.stats.ultCharge)
			self:emit("hit", { from = attacker.id, to = victim.id, amount = 0, kind = "perfect", pos = victim.pos })
			return nil
		end
		self:emit("hit", { from = attacker.id, to = victim.id, amount = 0, kind = "immune", pos = victim.pos })
		return nil
	end

	-- 2. a raised shield: the victim's own, or a Shield they're standing behind
	for _, s in self:crew() do
		if alive(s) and s.blocking and s.blockRaisedAt <= at then
			local covers = false
			if Hitbox.inFront(s.pos, s.facing, attacker.pos, Config.BLOCK_ARC_DEG) then
				if s == victim then
					covers = true
				else
					local near = flat(victim.pos - s.pos).Magnitude <= Config.BLOCK_COVER_RADIUS * s.stats.cover
					local lane = Hitbox.segmentDistance(attacker.pos, victim.pos, s.pos) <= Config.BLOCK_COVER_LANE * s.stats.cover
					local behind = flat(victim.pos - attacker.pos).Magnitude > flat(s.pos - attacker.pos).Magnitude
					covers = near and lane and behind
				end
			end
			if covers then
				local perfect = (at - s.blockRaisedAt) <= Config.PERFECT_BLOCK_WINDOW or (at - s.braceAt) <= Config.PERFECT_BLOCK_WINDOW
				self:blocked(s, attacker, raw, perfect, victim)
				return nil
			end
		end
	end

	-- 3. damage, after armour and any Aegis dome
	local amount = raw * (1 - victim.stats.armor)
	for _, z in self.zones do
		if z.kind == "aegis" and z.untilTime > now and flat(victim.pos - z.pos).Magnitude <= z.radius then
			amount *= Moves.special.aegis.reduce
			break
		end
	end
	amount = math.floor(amount + 0.5)
	if hit.knockback then
		self.adapter.knockback(victim, flatUnit(victim.pos - attacker.pos) * hit.knockback, 0)
	end
	self:applyDamage(attacker, victim, amount, hit, run)
	-- the hit landed (not dodged, blocked or parried): mud slows, Death Roll grabs
	if hit.onLand and attacker.brain and attacker.brain.onLand then
		attacker.brain:onLand(self, attacker, victim, hit, run)
	end
	return nil
end

function CombatService:parry(warrior: any, attacker: any, raw: number)
	local now = self.adapter.now()
	warrior.ult = math.min(100, warrior.ult + Config.PARRY_ULT * warrior.stats.ultCharge)
	attacker.openFrom = now
	attacker.openUntil = now + Config.PARRY_OPEN
	self:emit("hit", { from = attacker.id, to = warrior.id, amount = 0, kind = "parry", pos = warrior.pos })
	if alive(attacker) then
		-- counter = the parried hit x PARRY_COUNTER (damageFoe re-applies Power and armour)
		local counter = raw * Config.PARRY_COUNTER * warrior.stats.parry
		self:damageFoe(warrior, attacker, { damage = counter / warrior.stats.power, stagger = Config.PARRY_STAGGER, heavy = true }, { def = Moves.byId.W_Dodge, rank = rankOf(warrior, "W_Dodge"), facing = warrior.facing }, warrior.pos)
	end
end

function CombatService:blocked(shield: any, attacker: any, raw: number, perfect: boolean, victim: any)
	shield.ult = math.min(100, shield.ult + raw * Config.ULT_PER_BLOCKED * shield.stats.ultCharge)
	self:heal(shield, shield, shield.stats.maxHp * Config.BLOCK_HEAL_FRACTION * shield.stats.healPower, shield.pos)
	self:emit("hit", { from = attacker.id, to = victim.id, amount = 0, kind = if perfect then "reflect" else "block", pos = shield.pos, by = shield.id })
	if perfect and alive(attacker) then
		local reflect = math.floor(raw * Config.PERFECT_BLOCK_REFLECT * shield.stats.reflect + 0.5)
		self:damageFoe(shield, attacker, { damage = reflect / shield.stats.power, stagger = 20, heavy = true }, { def = Moves.byId.S_Bulwark, rank = rankOf(shield, "S_Bulwark"), facing = shield.facing }, shield.pos)
	end
end

function CombatService:interrupt(e: any, now: number)
	if e.run then
		e.run.cancelled = true
		e.run.cancelledAt = now
		e.run = nil
	end
	e.busyUntil = now
	self:endChannel(e, now)
end

------------------------------------------------------------------------------- specials

function CombatService:startSpecial(e: any, run: any, special: string, start: number)
	local now = self.adapter.now()
	local S = Moves.special
	if special == "warpath" then
		e.buffs.warpath = start + S.warpath.time
		self:emit("buff", { id = e.id, name = "warpath", untilTime = e.buffs.warpath })
	elseif special == "bulwark" then
		e.blocking = true
		e.blockRaisedAt = start
		local raisedAt = start
		self:schedule(start + S.bulwark.maxHold, function()
			if e.blocking and e.blockRaisedAt == raisedAt then
				self:lowerBlock(e, self.adapter.now())
			end
		end)
	elseif special == "brace" then
		e.braceAt = start
	elseif special == "aegis" then
		local z = { kind = "aegis", owner = e, pos = e.pos, radius = S.aegis.radius * Config.RANK_SIZE[run.rank], untilTime = start + S.aegis.time }
		table.insert(self.zones, z)
		for _, foe in self:foesOf(e) do
			if flat(foe.pos - e.pos).Magnitude <= S.aegis.taunt then
				foe.taunt = e.id
				foe.tauntUntil = z.untilTime
			end
		end
		self:emit("zone", { kind = "aegis", owner = e.id, pos = z.pos, radius = z.radius, untilTime = z.untilTime })
		self:schedule(z.untilTime, function()
			-- the dome shatters outward and does damage
			local shatter = { damage = S.aegis.shatter, stagger = S.aegis.shatterStagger, heavy = true, shape = { kind = "circle", radius = z.radius } }
			for _, foe in self:foesOf(e) do
				if flat(foe.pos - z.pos).Magnitude <= z.radius + foe.radius then
					self:damageFoe(e, foe, shatter, run, z.pos)
				end
			end
		end)
	elseif special == "sanctuary" then
		local z = { kind = "sanctuary", owner = e, pos = e.pos, radius = S.sanctuary.radius * Config.RANK_SIZE[run.rank], untilTime = start + S.sanctuary.time }
		table.insert(self.zones, z)
		self:emit("zone", { kind = "sanctuary", owner = e.id, pos = z.pos, radius = z.radius, untilTime = z.untilTime })
		local tick = { damage = S.sanctuary.damage, stagger = 1 }
		local t = start + S.sanctuary.tick
		while t <= z.untilTime + 1e-6 do
			self:schedule(math.max(t, now), function()
				if not alive(e) then
					return
				end
				for _, foe in self:foesOf(e) do
					if flat(foe.pos - z.pos).Magnitude <= z.radius + foe.radius then
						self:damageFoe(e, foe, tick, run, z.pos)
					end
				end
			end)
			t += S.sanctuary.tick
		end
	elseif special == "pillar" then
		local P = S.pillar
		local radius = P.radius * Config.RANK_SIZE[run.rank]
		local beam = { pos = run.aim }
		local beamHit = { damage = P.damage, stagger = P.stagger, shape = { kind = "circle", radius = radius } }
		local t = start + P.delay
		local last = start + P.delay
		while t <= start + P.delay + P.time + 1e-6 do
			self:schedule(math.max(t, now), function()
				if not alive(e) then
					return
				end
				local tnow = self.adapter.now()
				-- the beam slides toward the locked target at P.follow studs/s
				local target = self:lockTarget(e)
				if target then
					local d = flat(target.pos - beam.pos)
					local stepLen = math.min(d.Magnitude, P.follow * math.max(0, tnow - last))
					if d.Magnitude > 1e-3 then
						beam.pos += d.Unit * stepLen
					end
				end
				last = tnow
				self:emit("beam", { kind = "pillar", owner = e.id, pos = beam.pos, radius = radius, untilTime = start + P.delay + P.time })
				for _, foe in self:foesOf(e) do
					if flat(foe.pos - beam.pos).Magnitude <= radius + foe.radius then
						self:damageFoe(e, foe, beamHit, run, beam.pos)
					end
				end
			end)
			t += P.tick
		end
	elseif special == "siphon" then
		self:startChannel(e, run, start)
	elseif special == "ankh" then
		local A = S.ankh
		self:schedule(start + A.returnAt, function()
			if not alive(e) then
				return
			end
			-- returns: heals allies near the Healer for part of what it dealt,
			-- and revives a downed ally lying across its path
			local dealt = run.dealt or 0
			for _, ally in self:crew() do
				if ally.down and Hitbox.segmentDistance(e.pos, e.pos + run.facing * 22, ally.pos) <= A.reviveLane then
					self:reviveNow(ally)
				elseif alive(ally) and flat(ally.pos - e.pos).Magnitude <= A.healRadius then
					self:heal(e, ally, dealt * A.healFraction * e.stats.healPower, e.pos + run.facing * 22)
				end
			end
		end)
	end
end

function CombatService:lowerBlock(e: any, now: number)
	if e.blocking then
		e.blocking = false
		e.skillReady = now + Moves.byId.S_Bulwark.cooldown * e.stats.haste
	end
end

function CombatService:startChannel(e: any, run: any, start: number)
	local S = Moves.special.siphon
	local ch = { run = run, start = start, nextTick = start + S.tick, target = run.target }
	self.channels[e.id] = ch
	e.busyUntil = start + S.maxTime
	self:emit("channel", { id = e.id, kind = "siphon", target = run.target, active = true })
end

function CombatService:endChannel(e: any, now: number)
	local ch = self.channels[e.id]
	if ch then
		self.channels[e.id] = nil
		if e.run == ch.run then
			e.run = nil
			e.busyUntil = math.min(e.busyUntil, now)
		end
		self:emit("channel", { id = e.id, kind = "siphon", target = ch.target, active = false })
	end
end

function CombatService:tickChannels(now: number)
	local S = Moves.special.siphon
	for id, ch in self.channels do
		local e = self.entities[id]
		if not e or not alive(e) or now >= ch.start + S.maxTime or e.run ~= ch.run then
			if e then
				self:endChannel(e, now)
			else
				self.channels[id] = nil
			end
			continue
		end
		while ch.nextTick <= now do
			ch.nextTick += S.tick
			local target = self:lockTarget(e)
			if target and flat(target.pos - e.pos).Magnitude <= S.range + target.radius then
				e.facing = flatUnit(target.pos - e.pos, e.facing)
				self:damageFoe(e, target, { damage = S.damage, stagger = S.stagger }, ch.run, e.pos)
			end
		end
	end
end

------------------------------------------------------------------------------ downs, AI, step

function CombatService:reviveNow(e: any)
	e.down = false
	e.hp = math.floor(e.stats.maxHp * Config.REVIVE_HEALTH)
	e.revive = 0
	e.iframesFrom = self.adapter.now()
	e.iframesUntil = e.iframesFrom + 1.5
	self:emit("revive", { id = e.id })
end

function CombatService:tickDowns(dt: number)
	for _, e in self.entities do
		if e.kind == "player" and e.down then
			local helped = false
			for _, ally in self:crew() do
				if ally ~= e and alive(ally) and flat(ally.pos - e.pos).Magnitude <= Config.DOWNED_REVIVE_RADIUS then
					helped = true
					break
				end
			end
			e.revive = if helped then e.revive + dt else 0
			-- each fall in the same fight makes the next revive slower (5 s, 8.5 s, 12 s...)
			if e.revive >= Config.DOWNED_REVIVE_TIME * (1 + Config.REVIVE_SLOWER_PER_DOWN * ((e.downs or 1) - 1)) then
				self:reviveNow(e)
			end
		end
	end
end

function CombatService:enemyThink(e: any, now: number, dt: number)
	local spec = e.spec
	if e.brain then
		e.brain:think(self, e, now, dt)
		return
	end
	if spec.dummy then
		-- training dummy: back to full 4 s after the last hit
		if now - e.lastHitAt > 4 and e.hp < e.stats.maxHp then
			e.hp = e.stats.maxHp
		end
		return
	end
	if now < e.busyUntil or now < e.staggeredUntil or now < e.flinchUntil then
		return
	end
	-- target: a taunting Shield, else the nearest living player
	local target = nil
	if e.taunt and (e.tauntUntil or 0) > now then
		local t = self.entities[e.taunt]
		if alive(t) then
			target = t
		end
	end
	if not target then
		local best = math.huge
		for _, p in self:foesOf(e) do
			local d = flat(p.pos - e.pos).Magnitude
			if d < best then
				target, best = p, d
			end
		end
	end
	if not target then
		return
	end
	local toTarget = flat(target.pos - e.pos)
	local dist = toTarget.Magnitude - target.radius - e.radius
	local facing = flatUnit(toTarget, e.facing)
	if dist > spec.range then
		e.pos += facing * math.min(spec.speed * dt, dist - spec.range * 0.8)
		e.facing = facing
		self.adapter.setEnemyPosition(e, e.pos, facing)
	elseif now >= e.nextAttack then
		e.facing = facing
		self.adapter.setEnemyPosition(e, e.pos, facing)
		local moveId = spec.moves[(e.attackIndex or 0) % #spec.moves + 1]
		e.attackIndex = (e.attackIndex or 0) + 1
		e.lock = target.id
		local def = Moves.byId[moveId]
		self:startMove(e, def, now, 0, nil, nil)
		-- the recovery after the last hit is the punish window (GDD: "Open")
		local lastHit = def.hits[#def.hits]
		if lastHit then
			e.openUntil = now + def.duration
			e.openFrom = now + lastHit.at
		end
		e.nextAttack = now + def.duration + (spec.rest or 0.6)
	end
end

function CombatService:step()
	local now = self.adapter.now()
	local dt = math.clamp(now - self.lastStep, 0, 0.1)
	self.lastStep = now

	-- 1. sample positions into history (lag compensation needs the past)
	for _, e in self.entities do
		local p = self.adapter.position(e)
		if p then
			e.pos = p
		end
		local f = e.kind == "player" and self.adapter.facing(e)
		if f and not e.run then
			e.facing = flatUnit(f, e.facing)
		end
		e.history:push(now, e.pos)
		-- players: drop a lock that went out of range or died
		if e.kind == "player" and e.lock and not self:lockTarget(e) then
			e.lock = nil
		end
		if e.run and now >= e.busyUntil and not self.channels[e.id] then
			e.run = nil
		end
		if e.buffs.warpath and e.buffs.warpath <= now then
			e.buffs.warpath = nil
		end
	end

	-- 2. due scheduled events (hits, ticks, holds)
	while self.queue[1] and self.queue[1].t <= now do
		local item = table.remove(self.queue, 1) :: any
		item.fn()
	end

	-- 3. buffered presses that can start now
	for _, e in self.entities do
		local b = e.buffer
		if b and now >= e.busyUntil then
			e.buffer = nil
			if now <= b.until_ then
				self:tryStart(e, b.moveId, now, b.seq, b.dir, b.button, b.comboStep)
			end
		end
	end

	self:tickChannels(now)
	self:tickDowns(dt)
	for _, e in self.entities do
		if e.kind == "enemy" then
			self:enemyThink(e, now, dt)
		end
	end
	for i = #self.zones, 1, -1 do
		if self.zones[i].untilTime < now - 1 then
			table.remove(self.zones, i)
		end
	end
end

-- Speed multiplier the place should apply to a player's WalkSpeed right now.
function CombatService:speedMult(e: any): number
	local now = self.adapter.now()
	if e.down or now < e.staggeredUntil or e.heldBy then
		return 0
	end
	local m = 1
	-- timed slows (Sobek's mud, wading in the flood): { untilTime, mult }, strongest wins
	for _, slow in e.slows or {} do
		if slow.untilTime > now then
			m = math.min(m, slow.mult)
		end
	end
	if e.run and e.run.def.slow then
		m = e.run.def.slow
	end
	if e.blocking then
		m = math.min(m, Moves.byId.S_Bulwark.slow)
	end
	return m
end

function CombatService:snapshot(): { any }
	local rows = {}
	for _, e in self.entities do
		table.insert(rows, {
			id = e.id,
			hp = e.hp,
			maxHp = e.stats.maxHp,
			ult = math.floor(e.ult),
			stagger = math.floor(e.stagger / (e.spec and e.spec.poise or Config.STAGGER_MAX) * 100), -- 0-100 for the HUD
			staggeredUntil = e.staggeredUntil,
			skillReady = e.skillReady,
			dodgeReady = e.dodgeReady,
			down = e.down,
			lock = e.lock,
		})
	end
	return rows
end

-- Exposed for tests and the client predictor.
CombatService.LockOn = LockOn

return CombatService
