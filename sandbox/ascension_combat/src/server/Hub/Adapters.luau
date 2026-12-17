-- Adapters: the only file in Hub/ that touches Roblox services. Everything else gets
-- these objects passed in, which is what lets the Lune tests swap in fakes.
--
-- store:get(map, key)                         -> value?, err?
-- store:set(map, key, value, ttl, sortKey?)   -> ok, err?
-- store:update(map, key, fn, ttl, sortKey?)   -> newValue? (fn(old) returns new, or nil to cancel)
-- store:remove(map, key)                      -> ok, err?
-- store:range(map, count)                     -> { {key, value, sort} }? oldest sortKey first
-- teleport:send(players, runId?, data)        -> ok, err?  (runId nil = public hub server)
--
-- Maps whose name starts with HubConfig.QUEUE_PREFIX are sorted maps (Quick Play
-- buckets); every other map is a hash map.

local MemoryStoreService = game:GetService("MemoryStoreService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local C = require((script.Parent :: Instance):WaitForChild("HubConfig")) :: any

local A = {}

local function isQueue(name)
	return string.sub(name, 1, #C.QUEUE_PREFIX) == C.QUEUE_PREFIX
end

local handles = {}
local function open(name)
	local h = handles[name]
	if not h then
		h = if isQueue(name) then MemoryStoreService:GetSortedMap(name) else MemoryStoreService:GetHashMap(name)
		handles[name] = h
	end
	return h
end

local function try(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if not ok then
		warn("[Hub] MemoryStore: " .. tostring(a))
		return nil, a
	end
	return a, b
end

A.store = {}

function A.store:get(map, key)
	local h = open(map)
	return try(function() return h:GetAsync(key) end)
end

function A.store:set(map, key, value, ttl, sortKey)
	local h = open(map)
	local ok, err = try(function()
		if isQueue(map) then
			return h:SetAsync(key, value, ttl, sortKey)
		end
		return h:SetAsync(key, value, ttl)
	end)
	return ok ~= nil and ok ~= false, err
end

function A.store:update(map, key, fn, ttl, sortKey)
	local h = open(map)
	return try(function()
		if isQueue(map) then
			return h:UpdateAsync(key, function(old, oldSort)
				local new = fn(old)
				if new == nil then return nil end
				return new, sortKey or oldSort
			end, ttl)
		end
		return h:UpdateAsync(key, fn, ttl)
	end)
end

function A.store:remove(map, key)
	local h = open(map)
	local _, err = try(function() return h:RemoveAsync(key) end)
	return err == nil, err
end

function A.store:range(map, count)
	local h = open(map)
	local items, err = try(function() return h:GetRangeAsync(Enum.SortDirection.Ascending, count) end)
	if not items then return nil, err end
	local out = {}
	for _, it in items do
		table.insert(out, { key = it.key, value = it.value, sort = it.sortKey })
	end
	return out
end

-- placeId: the hub place (runs are reserved servers of the same place unless
-- HubService is given a separate runPlaceId later).
function A.teleport(hubPlaceId, runPlaceId)
	local t = {}
	function t:send(players, runId, data)
		local opts = Instance.new("TeleportOptions")
		if runId then opts.ReservedServerId = runId end
		opts:SetTeleportData(data or {})
		local ok, err = pcall(function()
			return TeleportService:TeleportAsync(if runId then runPlaceId else hubPlaceId, players, opts)
		end)
		if not ok then warn("[Hub] TeleportAsync: " .. tostring(err)) end
		return ok, err
	end
	return t
end

function A.guid()
	return HttpService:GenerateGUID(false)
end

-- Results worth a retry (TeleportInitFailed). The rest mean "you can't go there".
A.TRANSIENT = {
	[Enum.TeleportResult.Flooded] = true,
	[Enum.TeleportResult.Failure] = true,
	[Enum.TeleportResult.GameFull] = true,
}

return A
