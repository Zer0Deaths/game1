--!nonstrict
-- GodMoves: starts Anubis's and Ra's movement attacks (data in Anubis.luau / Ra.luau) using
-- BossMovement. Their full fight directors will call GodMoves.start the way SobekBrain calls
-- its own attacks, and keep a GodMoves.restless tracker so they never camp one spot.
-- ASCENSION. Instance-free; every hit still goes through CombatService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Combat")
local Moves = require(Shared:WaitForChild("Moves")) :: any
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any
local Bosses = Shared:WaitForChild("Bosses")
local Anubis = require(Bosses:WaitForChild("Anubis")) :: any
local Ra = require(Bosses:WaitForChild("Ra")) :: any
local BossMovement = require(script.Parent:WaitForChild("BossMovement")) :: any

local flat = Hitbox.flat
local flatUnit = Hitbox.flatUnit

local GodMoves = {}

-- Arena centres in the world (the place sets these before the fight, like SobekArena.CENTRE).
GodMoves.CENTRE = { Anubis = Vector3.zero, Ra = Vector3.zero }

local function boxClamp(god: string, A)
	return function(p: Vector3): Vector3
		local c = GodMoves.CENTRE[god]
		local x = math.clamp(p.X - c.X, -A.halfWidth + A.margin, A.halfWidth - A.margin)
		local z = math.clamp(p.Z - c.Z, -A.halfLength + A.margin, A.halfLength - A.margin)
		return Vector3.new(c.X + x, p.Y, c.Z + z)
	end
end
GodMoves.clamp = { Anubis = boxClamp("Anubis", Anubis.ARENA), Ra = boxClamp("Ra", Ra.ARENA) }

function GodMoves.restless(god: string)
	local R = (if god == "Anubis" then Anubis else Ra).RESTLESS
	return BossMovement.restless(R.radius, R.time, R.soloTime)
end

-- crew: the living players (for Flare Step's "far side from the crew")
function GodMoves.start(service, e, moveId: string, target, now: number, crew: { any }?)
	local def = Moves.byId[moveId]
	local god = def.boss
	local data = if god == "Anubis" then Anubis else Ra
	local M = data.MOVEMENT[moveId]
	local clamp = GodMoves.clamp[god]
	local c = GodMoves.CENTRE[god]
	e.facing = flatUnit(target.pos - e.pos, e.facing)
	e.lock = target.id
	service.adapter.setEnemyPosition(e, e.pos, e.facing)
	service:startMove(e, def, now, 0, nil, nil)
	local opts = { style = moveId, arrive = M.arrive and Moves.byId[M.arrive], vanishAt = M.vanishAt, travel = M.travel,
		trailEvery = M.trailEvery, open = M.open, targetId = target.id, clamp = clamp }

	if moveId == "ANU_ShadowStep" then
		-- rise behind the target, on the far side from where he was
		local away = flatUnit(target.pos - e.pos, e.facing)
		opts.dest = target.pos + away * M.behind
		return BossMovement.relocate(service, e, now, opts)
	elseif moveId == "ANU_JackalLeap" then
		-- onto the pan nearest the target (never the one he is already on)
		local best, bestD = nil, math.huge
		for _, pan in data.ARENA.pans do
			local p = c + Vector3.new(pan[1], 0, pan[2])
			local d = flat(p - target.pos).Magnitude
			if flat(p - e.pos).Magnitude > pan[3] and d < bestD then
				best, bestD = p, d
			end
		end
		opts.dest = best or (c + Vector3.new(data.ARENA.pans[1][1], 0, data.ARENA.pans[1][2]))
		return BossMovement.relocate(service, e, now, opts)
	elseif moveId == "RA_SunDive" then
		opts.dest = target.pos
		opts.follow = true -- the burning mark tracks the target while he is up in the sun
		return BossMovement.relocate(service, e, now, opts)
	elseif moveId == "RA_FlareStep" then
		-- across the deck from the crew's middle (mirrored through the deck centre)
		local mid, n = Vector3.zero, 0
		for _, p in crew or { target } do
			mid += flat(p.pos - c)
			n += 1
		end
		mid /= math.max(n, 1)
		local dest = c - mid
		if flat(dest - e.pos).Magnitude < M.minAcross then
			dest = c - flatUnit(mid, Vector3.new(0, 0, 1)) * data.ARENA.halfLength
		end
		opts.dest = dest
		return BossMovement.relocate(service, e, now, opts)
	else -- lanes: Jackal Dash, Solar Glide
		local dir = e.facing
		local distance = M.distance
		local hit = def.hits[#def.hits]
		e.openFrom = now + hit.at
		e.openUntil = now + def.duration + M.open
		e.busyUntil = now + def.duration
		e.nextAttack = e.openUntil + 1.0
		BossMovement.lane(service, e, now, def, dir, distance, clamp, function(pos, t)
			if M.afterimageEvery or M.trailEvery then
				service:emit("boss_trail", { id = e.id, pos = pos, style = moveId })
			end
		end)
		return nil
	end
end

return GodMoves
