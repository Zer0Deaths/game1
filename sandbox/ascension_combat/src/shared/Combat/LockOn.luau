--!strict
-- LockOn: who to lock and who to switch to. ASCENSION COMBAT CORE.
--
-- Pure scoring so the client (choosing) and the server (validating) agree, and so it
-- can be tested headless. GDD: lock the nearest threat, tap an enemy to switch.
-- Locking NEVER turns your camera (Jason's rule: nothing moves his aim). It turns your
-- character and makes every move snap to the target; the camera stays yours.

local Config = require(script.Parent.Config)

local LockOn = {}

export type Candidate = { id: number, pos: Vector3, alive: boolean }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Lower is better. Mostly distance, nudged toward what's in front of the camera.
function LockOn.score(myPos: Vector3, lookDir: Vector3, pos: Vector3): number
	local d = flat(pos - myPos)
	local dist = d.Magnitude
	local front = 0
	if dist > 1e-3 and flat(lookDir).Magnitude > 1e-3 then
		front = (1 - d.Unit:Dot(flat(lookDir).Unit)) / 2 -- 0 ahead, 1 behind
	end
	return (dist / Config.LOCK_RANGE) * (1 - Config.LOCK_FRONT_BIAS) + front * Config.LOCK_FRONT_BIAS
end

function LockOn.pick(myPos: Vector3, lookDir: Vector3, candidates: { Candidate }, exclude: number?): number?
	local best, bestScore = nil, math.huge
	for _, c in candidates do
		if not c.alive or c.id == exclude then
			continue
		end
		if flat(c.pos - myPos).Magnitude > Config.LOCK_RANGE then
			continue
		end
		local s = LockOn.score(myPos, lookDir, c.pos)
		if s < bestScore then
			best, bestScore = c.id, s
		end
	end
	return best
end

-- Switch: the next target clockwise around you from the current one (one-button cycle
-- for touch; tapping an enemy directly is handled by the client).
function LockOn.cycle(myPos: Vector3, candidates: { Candidate }, current: number?): number?
	local list: { { id: number, a: number } } = {}
	local currentAngle: number? = nil
	for _, c in candidates do
		if not c.alive or flat(c.pos - myPos).Magnitude > Config.LOCK_RANGE then
			continue
		end
		local d = flat(c.pos - myPos)
		local a = math.atan2(d.X, d.Z)
		table.insert(list, { id = c.id, a = a })
		if c.id == current then
			currentAngle = a
		end
	end
	if #list == 0 then
		return nil
	end
	table.sort(list, function(x: { id: number, a: number }, y: { id: number, a: number })
		return x.a < y.a
	end)
	if currentAngle == nil then
		return list[1].id
	end
	for _, e in list do
		if e.a > (currentAngle :: number) + 1e-6 then
			return e.id
		end
	end
	return list[1].id
end

-- Is an existing lock still valid?
function LockOn.keep(myPos: Vector3, target: Candidate?): boolean
	return target ~= nil and target.alive and flat(target.pos - myPos).Magnitude <= Config.LOCK_BREAK_RANGE
end

return LockOn
