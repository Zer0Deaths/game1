-- RunLauncher (hub servers): sends a crew into its own private run server and gets
-- them back in if they drop. No Instances: MemoryStore, TeleportService, the clock and
-- GUIDs are passed in (see Adapters.luau), so the Lune tests drive it with fakes.
--
-- Flow of launch(crew):
--   1. Build a RunTicket (validates tower, mode, Curse, roles, crew size, Curse unlocks).
--   2. Write it to AscRuns[runId]. If MemoryStore is down we stop here: nobody moves.
--   3. Mark each member AscActive[userId] = runId (for Rejoin; best effort).
--   4. Teleport everyone with ReservedServerId = runId. Retry with backoff.
-- A teleport that fails later (TeleportInitFailed) comes back through teleportFailed().
-- In Studio TeleportService doesn't work, so launch() returns "local" and the caller
-- runs the old same-server tower (Astra's deploy()).

local Hub = script.Parent :: Instance
local C = require(Hub:WaitForChild("HubConfig")) :: any
local RunTicket = require(Hub:WaitForChild("RunTicket")) :: any

local L = {}
L.__index = L

-- opts: { store, teleport, clock, wait, guid, isStudio?, log? }
function L.new(opts)
	local self = setmetatable({}, L)
	self.store = opts.store
	self.teleport = opts.teleport
	self.clock = opts.clock
	self.wait = opts.wait or function() end
	self.guid = opts.guid
	self.isStudio = opts.isStudio == true
	self.log = opts.log or function() end
	self.inFlight = {} -- userId -> { runId, tries, player }
	return self
end

local function retry(self, fn)
	local last
	for i = 1, C.TELEPORT_TRIES do
		local ok, err = fn()
		if ok then return true end
		last = err
		local back = C.TELEPORT_BACKOFF[i]
		if back and i < C.TELEPORT_TRIES then self.wait(back) end
	end
	return false, last
end

-- Teleport players (list of { player, userId }) into runId. Returns true or false, err.
function L:sendTo(entries, runId, fresh)
	local players = {}
	for _, e in entries do
		table.insert(players, e.player)
		self.inFlight[e.userId] = { runId = runId, tries = 1, player = e.player }
	end
	local ok, err = retry(self, function()
		return self.teleport:send(players, runId, { run = runId })
	end)
	if not ok then
		for _, e in entries do
			self.inFlight[e.userId] = nil
			if fresh then self:clearActive(e.userId, runId) end
		end
		self.log("teleport failed for run " .. runId .. ": " .. tostring(err))
		return false, "Couldn't start the run. Try again."
	end
	return true
end

-- crew: { tower, mode, curse, leader, kind?, crewId?,
--         members = { { player, userId, name, role, curseCap } } }
-- Returns runId | "local" on success, or nil, reason for the player.
function L:launch(crew)
	if self.isStudio then
		return "local"
	end
	local runId = self.guid()
	local ticket, err = RunTicket.new({
		id = runId, tower = crew.tower, mode = crew.mode, curse = crew.curse or 0,
		leader = crew.leader, kind = crew.kind or "crew", crewId = crew.crewId,
		members = crew.members, now = self.clock(),
	})
	if not ticket then return nil, err end
	for _, m in crew.members do
		local f = self.inFlight[m.userId]
		if f then return nil, (m.name or "A player") .. " is already heading into a run." end
	end
	local ok, werr = self.store:set(C.MAP_RUNS, runId, ticket, C.TICKET_TTL)
	if not ok then
		self.log("ticket write failed: " .. tostring(werr))
		return nil, "The towers are busy. Try again in a moment."
	end
	for _, m in crew.members do
		self.store:set(C.MAP_ACTIVE, tostring(m.userId), { run = runId, at = self.clock() }, C.ACTIVE_TTL)
	end
	local sent, serr = self:sendTo(crew.members, runId, true)
	if not sent then return nil, serr end
	return runId
end

-- Quick Play: the ticket already exists (Matchmaker wrote it). Mark and send this party.
function L:join(entries, runId)
	if self.isStudio then return "local" end
	for _, e in entries do
		self.store:set(C.MAP_ACTIVE, tostring(e.userId), { run = runId, at = self.clock() }, C.ACTIVE_TTL)
	end
	local ok, err = self:sendTo(entries, runId, true)
	if not ok then return nil, err end
	return runId
end

-- TeleportInitFailed for one player after the group call returned. Returns
-- "retry" (we tried again), "gave_up" (player stays in the hub) or "unknown".
function L:teleportFailed(userId, transient)
	local f = self.inFlight[userId]
	if not f then return "unknown" end
	if transient and f.tries < C.TELEPORT_TRIES then
		f.tries += 1
		self.wait(C.TELEPORT_BACKOFF[f.tries - 1] or 8)
		local ok = self.teleport:send({ f.player }, f.runId, { run = f.runId })
		if ok then return "retry" end
	end
	self.inFlight[userId] = nil
	self:clearActive(userId, f.runId)
	return "gave_up"
end

-- The player left this server (teleport worked, or they quit).
function L:departed(userId)
	self.inFlight[userId] = nil
end

function L:clearActive(userId, runId)
	local mark = self.store:get(C.MAP_ACTIVE, tostring(userId))
	if type(mark) == "table" and mark.run == runId then
		self.store:remove(C.MAP_ACTIVE, tostring(userId))
	end
end

-- On hub join: is this player still seated in a live run? Returns runId or nil.
function L:activeRun(userId)
	local mark = self.store:get(C.MAP_ACTIVE, tostring(userId))
	if type(mark) ~= "table" or type(mark.run) ~= "string" then return nil end
	local t = self.store:get(C.MAP_RUNS, mark.run)
	if RunTicket.check(t) ~= nil or t.state == "ended" then return nil end
	if not RunTicket.member(t, userId) then return nil end
	return mark.run, t
end

-- "Rejoin your run" button. Re-checks everything server side.
function L:rejoin(player, userId)
	if self.isStudio then return nil, "Rejoin needs a live server." end
	local runId = self:activeRun(userId)
	if not runId then return nil, "That run has ended." end
	local ok, err = self:sendTo({ { player = player, userId = userId } }, runId)
	if not ok then return nil, err end
	return runId
end

return L
