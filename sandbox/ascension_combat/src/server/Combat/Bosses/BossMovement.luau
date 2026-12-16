--!nonstrict
-- BossMovement: shared ways for a god boss to get round his arena, so no boss camps one
-- spot (Jason, 16 Dec: "he doesn't just stay in one area"). ASCENSION.
--
-- Three building blocks, all Instance-free like CombatService:
--   * relocate: he vanishes (untargetable), a marker shows where he will reappear, then an
--     arrival attack plays there. Used for Anubis's Shadow Step and Jackal Leap, and Ra's
--     Sun Dive and Flare Step. (Sobek's Pool Dive predates this and lives in SobekBrain.)
--   * lane: after a lane attack resolves he ends up at the far end of it (dashes, glides).
--   * Restless: tracks how long he has stayed near one spot; when it's too long, his next
--     attack should be a movement one.
--
-- Events: boss_vanish { id, style, from, to, arriveAt }   boss_trail { id, pos, style }
--         boss_appear { id, style, pos }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Combat")
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any

local flat = Hitbox.flat
local flatUnit = Hitbox.flatUnit

local BossMovement = {}

-- opts: style (string for the client), dest (Vector3), arrive (Moves row), vanishAt (s after
-- now), travel (s hidden before the arrival attack starts), trailEvery (s, optional: trail
-- events along the straight path), open (extra punish window after the arrival), rest (s
-- before his next attack), facing (Vector3?, else toward targetId), targetId, clamp (fn?),
-- follow (bool: the mark tracks targetId while he is hidden and he lands where it is then)
function BossMovement.relocate(service, e, now: number, opts)
	local from = e.pos
	local dest = if opts.clamp then opts.clamp(opts.dest) else opts.dest
	dest = Vector3.new(dest.X, from.Y, dest.Z)
	local moveDef = e.run and e.run.def
	local vanishAt = now + (opts.vanishAt or 0.3)
	local appearAt = vanishAt + (opts.travel or 1.0)
	service:schedule(vanishAt, function()
		if e.hp <= 0 or (moveDef and not (e.run and e.run.def == moveDef)) then
			return
		end
		e.untargetable = true
		e.relocating = true
		service:emit("boss_vanish", { id = e.id, style = opts.style, from = from, to = dest, arriveAt = appearAt })
	end)
	if opts.trailEvery then
		local steps = math.max(1, math.floor((opts.travel or 1.0) / opts.trailEvery))
		for i = 1, steps do
			service:schedule(vanishAt + i * opts.trailEvery, function()
				if not e.relocating then
					return
				end
				local goal = dest
				if opts.follow then
					local t = service:get(opts.targetId)
					if t and t.hp > 0 and not t.down then
						goal = if opts.clamp then opts.clamp(t.pos) else t.pos
					end
				end
				local p = from:Lerp(goal, i / steps)
				e.pos = Vector3.new(p.X, from.Y, p.Z)
				service.adapter.setEnemyPosition(e, e.pos, e.facing)
				service:emit("boss_trail", { id = e.id, pos = e.pos, style = opts.style })
			end)
		end
	end
	e.busyUntil = appearAt
	e.nextAttack = math.huge
	service:schedule(appearAt, function()
		if not e.relocating then
			return
		end
		e.relocating = false
		if opts.follow then
			local t = service:get(opts.targetId)
			if t and t.hp > 0 and not t.down then
				dest = if opts.clamp then opts.clamp(t.pos) else t.pos
				dest = Vector3.new(dest.X, from.Y, dest.Z)
			end
		end
		e.pos = dest
		local t = opts.targetId and service:get(opts.targetId)
		e.facing = opts.facing or (if t then flatUnit(t.pos - dest, e.facing) else e.facing)
		service.adapter.setEnemyPosition(e, e.pos, e.facing)
		local arrive = opts.arrive
		service:startMove(e, arrive, appearAt, 0, nil, nil)
		local hitAt = appearAt + (if arrive.hits[1] then arrive.hits[1].at else 0)
		service:schedule(hitAt, function()
			e.untargetable = false
			service:emit("boss_appear", { id = e.id, style = opts.style, pos = e.pos })
		end)
		e.openFrom = hitAt
		e.openUntil = appearAt + arrive.duration + (opts.open or 0.5)
		e.nextAttack = e.openUntil + (opts.rest or 1.0)
		if opts.onArrive then
			opts.onArrive(dest, appearAt)
		end
	end)
	return dest
end

-- After the lane move `def` resolves, he travels `distance` along `dir` (clamped).
function BossMovement.lane(service, e, now: number, def, dir: Vector3, distance: number, clamp, onDone)
	local hit = def.hits[#def.hits]
	service:schedule(now + hit.at + 0.1, function()
		if e.run and e.run.def == def and not e.run.cancelled then
			local p = e.pos + flatUnit(dir, e.facing) * distance
			e.pos = if clamp then clamp(p) else p
			service.adapter.setEnemyPosition(e, e.pos, dir)
			if onDone then
				onDone(e.pos, service.adapter.now())
			end
		end
	end)
end

-- Restless tracker: call update every think; due() says a movement attack is owed.
local Restless = {}
Restless.__index = Restless

function BossMovement.restless(radius: number, time: number, soloTime: number?)
	return setmetatable({ radius = radius, time = time, soloTime = soloTime or time, anchor = nil, since = 0 }, Restless)
end

function Restless:update(pos: Vector3, now: number)
	if not self.anchor or flat(pos - self.anchor).Magnitude > self.radius then
		self.anchor, self.since = pos, now
	end
end

function Restless:due(now: number, solo: boolean?): boolean
	return self.anchor ~= nil and now - self.since >= (if solo then self.soloTime else self.time)
end

function Restless:reset(pos: Vector3, now: number)
	self.anchor, self.since = pos, now
end

return BossMovement
