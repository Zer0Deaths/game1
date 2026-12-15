--!strict
-- History: a short ring of (time, position) samples per entity. ASCENSION COMBAT CORE.
-- Lag compensation asks "where was this body at time t?" and gets a linear blend of
-- the two samples around t. Older than the window: the oldest sample. Newer: the latest.

local History = {}
History.__index = History

export type History = typeof(setmetatable({} :: { times: { number }, positions: { Vector3 }, span: number }, History))

function History.new(span: number): History
	return setmetatable({ times = {}, positions = {}, span = span }, History)
end

function History.push(self: History, t: number, pos: Vector3)
	local times, positions = self.times, self.positions
	table.insert(times, t)
	table.insert(positions, pos)
	-- drop samples older than the span (keep at least two)
	local cut = 0
	while #times - cut > 2 and times[cut + 1] < t - self.span do
		cut += 1
	end
	if cut > 0 then
		table.move(times, cut + 1, #times, 1)
		table.move(positions, cut + 1, #positions, 1)
		for _ = 1, cut do
			table.remove(times)
			table.remove(positions)
		end
	end
end

function History.sample(self: History, t: number): Vector3?
	local times, positions = self.times, self.positions
	local n = #times
	if n == 0 then
		return nil
	end
	if t >= times[n] then
		return positions[n]
	end
	if t <= times[1] then
		return positions[1]
	end
	-- binary search for times[i] <= t < times[i + 1]
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if times[mid] <= t then
			lo = mid
		else
			hi = mid
		end
	end
	local t0, t1 = times[lo], times[hi]
	local a = if t1 > t0 then (t - t0) / (t1 - t0) else 0
	return positions[lo]:Lerp(positions[hi], a)
end

return History
