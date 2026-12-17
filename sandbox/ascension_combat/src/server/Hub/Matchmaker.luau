-- Matchmaker (hub servers): Quick Play across every hub server.
-- One MemoryStore sorted map per bucket (tower + difficulty, Curse 0 only), sorted by the
-- time a party started searching. Any number of hub servers share it with no central
-- server, by one rule:
--
--   The server that owns the OLDEST live entry in a bucket is the one that builds the
--   next match from that bucket. Everyone else just waits to see their entries claimed.
--
-- Building a match: take entries oldest-first, prefer ones that add a role the group
-- lacks, fill up to 4 seats, check the launch rules (HubConfig.QP_LAUNCH: 4 seats now,
-- 3 after 20 s, 2 after 40 s, alone after 60 s), write the RunTicket, then claim every
-- chosen entry with an atomic update. If any claim fails (cancelled, claimed by a racing
-- server), every claim is rolled back and the next poll tries again. So a party is never
-- in two runs, and a run never has a party that didn't agree to go.
--
-- Servers that crash stop refreshing their entries: after QP_STALE they're ignored and
-- after QP_ENTRY_TTL MemoryStore deletes them.
--
-- poll() returns actions for the hub: { op = "go", partyId, runId } means teleport that
-- party to runId (RunLauncher:join). The ticket is already written.

local Hub = script.Parent :: Instance
local C = require(Hub:WaitForChild("HubConfig")) :: any
local RunTicket = require(Hub:WaitForChild("RunTicket")) :: any

local M = {}
M.__index = M

function M.bucket(tower, mode)
	return C.QUEUE_PREFIX .. tostring(tower) .. "_" .. tostring(mode)
end

-- opts: { store, clock, guid, jobId, log? }
function M.new(opts)
	local self = setmetatable({}, M)
	self.store = opts.store
	self.clock = opts.clock
	self.guid = opts.guid
	self.jobId = opts.jobId
	self.log = opts.log or function() end
	self.mine = {} -- partyId -> { map, entry, refreshed }
	return self
end

-- party: { id, tower, mode, members = { {userId, name, role, curseCap} } }  (1 to 3 players)
function M:enqueue(party)
	if self.mine[party.id] then return false, "Already searching." end
	if not C.OPEN[party.tower] then return false, "That tower isn't open yet." end
	if not C.MODES[party.mode] then return false, "Pick a difficulty." end
	local n = #party.members
	if n < 1 then return false, "Nobody to queue." end
	if n >= C.MAX_CREW then return false, "Your crew is full. Start the climb directly." end
	for _, m in party.members do
		if not C.ROLES[m.role] then return false, "Everyone needs a role." end
	end
	local now = self.clock()
	local entry = { job = self.jobId, joined = now, seen = now, members = party.members, size = n, mode = party.mode, tower = party.tower }
	local map = M.bucket(party.tower, party.mode)
	local ok = self.store:set(map, party.id, entry, C.QP_ENTRY_TTL, now)
	if not ok then return false, "Quick Play is busy. Try again." end
	self.mine[party.id] = { map = map, entry = entry, refreshed = now }
	return true
end

-- Returns "cancelled", or a runId when it's too late (a match already claimed the party:
-- send them anyway, or the run starts a seat short).
function M:cancel(partyId)
	local mine = self.mine[partyId]
	if not mine then return "cancelled" end
	local claimed
	self.store:update(mine.map, partyId, function(old)
		if type(old) ~= "table" then return nil end
		if old.claim then claimed = old.claim return nil end
		old.cancelled = true
		return old
	end, C.QP_ENTRY_TTL, mine.entry.joined)
	self.mine[partyId] = nil
	if claimed then return claimed end
	self.store:remove(mine.map, partyId)
	return "cancelled"
end

function M:searching(partyId)
	local mine = self.mine[partyId]
	if not mine then return nil end
	return self.clock() - mine.entry.joined
end

local function roleSet(members, into)
	for _, m in members do into[m.role] = true end
end

local function addsRole(members, have)
	for _, m in members do
		if not have[m.role] then return true end
	end
	return false
end

-- Pick entries for one match from `live` (oldest first; live[1] is ours).
function M.pick(live)
	local chosen, seats, have, used = {}, 0, {}, {}
	local function take(i)
		local e = live[i]
		table.insert(chosen, e)
		seats += e.value.size
		roleSet(e.value.members, have)
		used[i] = true
	end
	take(1)
	for i = 2, #live do -- pass 1: fits and brings a missing role
		local e = live[i]
		if seats + e.value.size <= C.MAX_CREW and addsRole(e.value.members, have) then take(i) end
	end
	for i = 2, #live do -- pass 2: anything that still fits, oldest first
		local e = live[i]
		if not used[i] and seats + e.value.size <= C.MAX_CREW then take(i) end
	end
	return chosen, seats
end

function M.ready(seats, waited)
	for _, rule in C.QP_LAUNCH do
		if seats >= rule.seats and waited >= rule.after then return true end
	end
	return false
end

function M:formMatch(map, live, now)
	local chosen, seats = M.pick(live)
	local waited = now - live[1].value.joined
	if not M.ready(seats, waited) then return nil end
	local runId = self.guid()
	local members = {}
	for _, e in chosen do
		for _, m in e.value.members do table.insert(members, m) end
	end
	local ticket, err = RunTicket.new({
		id = runId, tower = live[1].value.tower, mode = live[1].value.mode, curse = 0,
		leader = members[1].userId, kind = "quick", members = members, now = now,
	})
	if not ticket then
		self.log("quick play ticket refused: " .. tostring(err))
		return nil
	end
	if not self.store:set(C.MAP_RUNS, runId, ticket, C.TICKET_TTL) then return nil end
	local claimed = {}
	for _, e in chosen do
		local got = self.store:update(map, e.key, function(old)
			if type(old) ~= "table" or old.claim or old.cancelled then return nil end
			old.claim = runId
			return old
		end, C.QP_ENTRY_TTL, e.value.joined)
		if not got then
			for _, c in claimed do
				self.store:update(map, c.key, function(old)
					if type(old) ~= "table" or old.claim ~= runId then return nil end
					old.claim = nil
					return old
				end, C.QP_ENTRY_TTL, c.value.joined)
			end
			self.log("quick play claim lost, retrying next poll")
			return nil
		end
		table.insert(claimed, e)
	end
	return runId
end

function M:poll()
	local actions = {}
	local now = self.clock()
	local maps = {}
	for _, mine in self.mine do maps[mine.map] = true end
	for map in maps do
		local list = self.store:range(map, C.QP_SCAN)
		if list then
			local byKey, live = {}, {}
			for _, e in list do
				byKey[e.key] = e.value
				local v = e.value
				local ours = type(v) == "table" and v.job == self.jobId and self.mine[e.key] ~= nil
				if type(v) == "table" and not v.claim and not v.cancelled and (ours or now - (v.seen or 0) <= C.QP_STALE) then
					table.insert(live, e)
				end
			end
			-- our entries that someone claimed: go
			for id, mine in self.mine do
				if mine.map == map then
					local v = byKey[id] or self.store:get(map, id)
					if type(v) == "table" and v.claim then
						table.insert(actions, { op = "go", partyId = id, runId = v.claim })
						self.mine[id] = nil
						self.store:remove(map, id)
					elseif v == nil then -- expired (outage): put it back with its old place in line
						self.store:set(map, id, mine.entry, C.QP_ENTRY_TTL, mine.entry.joined)
					end
				end
			end
			-- oldest live entry is ours: build a match
			if live[1] and live[1].value.job == self.jobId and self.mine[live[1].key] then
				local runId = self:formMatch(map, live, now)
				if runId then
					for id, mine in self.mine do
						if mine.map == map then
							local v = self.store:get(map, id)
							if type(v) == "table" and v.claim == runId then
								table.insert(actions, { op = "go", partyId = id, runId = runId })
								self.mine[id] = nil
								self.store:remove(map, id)
							end
						end
					end
				end
			end
		end
	end
	-- keep our live entries fresh
	for id, mine in self.mine do
		if now - mine.refreshed >= C.QP_REFRESH then
			mine.refreshed = now
			self.store:update(mine.map, id, function(old)
				if type(old) ~= "table" or old.claim or old.cancelled then return nil end
				old.seen = now
				return old
			end, C.QP_ENTRY_TTL, mine.entry.joined)
		end
	end
	return actions
end

return M
