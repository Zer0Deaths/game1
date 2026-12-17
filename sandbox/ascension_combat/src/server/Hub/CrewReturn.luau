-- CrewReturn (hub servers): rebuilds a crew when it comes back from a run, so friends
-- don't have to re-invite each other after every climb. The run server wrote
-- AscCrew[crewId]; the hint `crewId` arrives in TeleportData (client-visible, so it's only
-- a lookup key: the record itself decides who belongs).
--
-- arrive(userId, crewId) returns what the hub should do with Astra's Crews.luau:
--   { op = "create", plan = {tower, mode, curse}, role, public = false }  first one back
--   { op = "join", leader = userId, role }                                  the rest
--   nil                                                                     no crew to rebuild

local Hub = script.Parent :: Instance
local C = require(Hub:WaitForChild("HubConfig")) :: any

local R = {}
R.__index = R

function R.new(opts)
	local self = setmetatable({}, R)
	self.store = opts.store
	self.clock = opts.clock
	self.here = {} -- crewId -> { leader = userId (first back on THIS server), record }
	return self
end

function R:arrive(userId, crewId)
	if type(crewId) ~= "string" or #crewId > 64 then return nil end
	local local_ = self.here[crewId]
	local rec = local_ and local_.record or self.store:get(C.MAP_CREW, crewId)
	if type(rec) ~= "table" or type(rec.members) ~= "table" then return nil end
	local role
	for _, m in rec.members do
		if m.userId == userId then role = m.role end
	end
	if not role or not C.ROLES[role] then return nil end
	if not local_ or not local_.leader then
		self.here[crewId] = { leader = userId, record = rec }
		return { op = "create", plan = { tower = rec.tower, mode = rec.mode, curse = rec.curse }, role = role, public = false }
	end
	return { op = "join", leader = local_.leader, role = role }
end

-- The rebuilt crew's leader left before the others arrived: next one back leads.
function R:leaderGone(userId)
	for id, e in self.here do
		if e.leader == userId then e.leader = nil end
	end
end

-- Forget crews whose record has expired (call every minute or so).
function R:sweep()
	local now = self.clock()
	for id, e in self.here do
		if now - (e.record.at or 0) > C.CREW_TTL then self.here[id] = nil end
	end
end

return R
