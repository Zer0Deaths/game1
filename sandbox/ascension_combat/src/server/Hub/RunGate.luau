-- RunGate (run servers): the bouncer and stopwatch of a private run server.
-- A run server is a reserved server of the SAME place as the hub, so there's one Rojo
-- project. On boot it looks up its ticket by game.PrivateServerId. No ticket = hub.
--
--   boot()           -> "hub" | "run" | "orphan" (reserved but no valid ticket: send all home)
--   admit(userId)    -> true, member | false, reason   (strangers are sent back to the hub)
--   arrived / left   -> seat bookkeeping; a dropped player keeps their seat SEAT_HOLD s
--   tick()           -> "start" once (whole roster in, or ARRIVAL_WAIT after first arrival),
--                       "close" when the run is dead (nobody came, or everyone gone too long)
--   heartbeat()      -> refresh ticket state + Rejoin marks in MemoryStore
--   finish(players)  -> write the crew for the hub to rebuild, clear marks, teleport home

local Hub = script.Parent :: Instance
local C = require(Hub:WaitForChild("HubConfig")) :: any
local RunTicket = require(Hub:WaitForChild("RunTicket")) :: any

local G = {}
G.__index = G

-- opts: { store, teleport, clock, wait?, privateServerId, log? }
function G.new(opts)
	local self = setmetatable({}, G)
	self.store = opts.store
	self.teleport = opts.teleport
	self.clock = opts.clock
	self.wait = opts.wait or function() end
	self.serverId = opts.privateServerId or ""
	self.log = opts.log or function() end
	self.mode = nil
	self.ticket = nil
	self.present = {} -- userId -> true
	self.leftAt = {} -- userId -> time they dropped
	self.started = false
	self.closed = false
	self.bootedAt = nil
	self.firstArrival = nil
	self.emptySince = nil
	self.lastBeat = -math.huge
	return self
end

function G:boot()
	self.bootedAt = self.clock()
	if self.serverId == "" then
		self.mode = "hub"
		return self.mode
	end
	local t
	for i = 1, 3 do
		t = self.store:get(C.MAP_RUNS, self.serverId)
		if t ~= nil then break end
		self.wait(i)
	end
	local bad = RunTicket.check(t)
	if bad or t.id ~= self.serverId or t.state == "ended" then
		self.log("run server without a valid ticket: " .. tostring(bad or "id mismatch or ended"))
		self.mode = "orphan"
		return self.mode
	end
	self.ticket = t
	self.mode = "run"
	return self.mode
end

function G:admit(userId)
	if self.mode ~= "run" then return false, "This run isn't available." end
	if self.closed then return false, "This run has ended." end
	local m = RunTicket.member(self.ticket, userId)
	if not m then return false, "That run is private." end
	return true, m
end

function G:arrived(userId)
	if not RunTicket.member(self.ticket, userId) then return end
	self.present[userId] = true
	self.leftAt[userId] = nil
	self.emptySince = nil
	self.firstArrival = self.firstArrival or self.clock()
end

function G:left(userId)
	if not self.present[userId] then return end
	self.present[userId] = nil
	self.leftAt[userId] = self.clock()
	if next(self.present) == nil then self.emptySince = self.clock() end
end

function G:count()
	local n = 0
	for _ in self.present do n += 1 end
	return n
end

-- Players who dropped and can still come back (for the HUD: "Mia reconnecting 2:41").
function G:heldSeats()
	local out, now = {}, self.clock()
	for uid, at in self.leftAt do
		local remain = C.SEAT_HOLD - (now - at)
		if remain > 0 then out[uid] = remain end
	end
	return out
end

function G:tick()
	if self.mode ~= "run" or self.closed then return nil end
	local now = self.clock()
	if not self.started then
		if not self.firstArrival then
			if now - self.bootedAt >= C.BOOT_GIVEUP then
				self.closed = true
				return "close"
			end
			return nil
		end
		if self:count() >= #self.ticket.members or now - self.firstArrival >= C.ARRIVAL_WAIT then
			if self:count() == 0 then return nil end
			self.started = true
			self.ticket.state = "live"
			self:heartbeat(true)
			return "start"
		end
		return nil
	end
	if self.emptySince and now - self.emptySince >= C.EMPTY_CLOSE then
		self.closed = true
		self:markEnded()
		return "close"
	end
	if now - self.lastBeat >= C.HEARTBEAT then self:heartbeat() end
	return nil
end

function G:heartbeat(force)
	local now = self.clock()
	if not force and now - self.lastBeat < C.HEARTBEAT then return end
	self.lastBeat = now
	self.store:set(C.MAP_RUNS, self.ticket.id, self.ticket, C.RUN_TTL)
	for _, m in self.ticket.members do
		local holding = self.present[m.userId] or (self.leftAt[m.userId] and now - self.leftAt[m.userId] < C.SEAT_HOLD)
		if holding then
			self.store:set(C.MAP_ACTIVE, tostring(m.userId), { run = self.ticket.id, at = now }, C.ACTIVE_TTL)
		end
	end
end

function G:markEnded()
	self.ticket.state = "ended"
	self.store:set(C.MAP_RUNS, self.ticket.id, self.ticket, C.CREW_TTL)
	for _, m in self.ticket.members do
		local mark = self.store:get(C.MAP_ACTIVE, tostring(m.userId))
		if type(mark) == "table" and mark.run == self.ticket.id then
			self.store:remove(C.MAP_ACTIVE, tostring(m.userId))
		end
	end
end

-- Run over (win, wipe or everyone chose "Return to lobby"). players: { {player, userId} }
-- currently in this server. The crew comes back together to one public hub server and
-- is rebuilt there by CrewReturn. Quick Play crews come back as a crew too (they can leave).
function G:finish(players)
	if self.mode ~= "run" then return false end
	self.closed = true
	local t = self.ticket
	local back, handles = {}, {}
	for _, e in players do
		local m = RunTicket.member(t, e.userId)
		if m then
			table.insert(back, { userId = m.userId, role = m.role })
			table.insert(handles, e.player)
		end
	end
	local leader = t.leader
	if not self.present[leader] and back[1] then leader = back[1].userId end
	self.store:set(C.MAP_CREW, t.crewId, {
		leader = leader, members = back, tower = t.tower, mode = t.mode, curse = t.curse,
		from = t.id, at = self.clock(),
	}, C.CREW_TTL)
	self:markEnded()
	return self:sendHome(handles, { crew = t.crewId })
end

-- Strangers, orphans and finished crews all go to a public hub server.
function G:sendHome(handles, data)
	if #handles == 0 then return true end
	for i = 1, C.TELEPORT_TRIES do
		local ok = self.teleport:send(handles, nil, data or {})
		if ok then return true end
		local back = C.TELEPORT_BACKOFF[i]
		if back and i < C.TELEPORT_TRIES then self.wait(back) end
	end
	return false
end

return G
