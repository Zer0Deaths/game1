-- RunTicket: the one record that says who may play in a run and with what settings.
-- Written by a hub server into MemoryStore (AscRuns, key = run id = ReservedServerId),
-- read by the run server from game.PrivateServerId. Never taken from TeleportData:
-- clients can see and edit that.

local C = require((script.Parent :: Instance):WaitForChild("HubConfig")) :: any

local T = {}
T.VERSION = 1

local function isId(s)
	return type(s) == "string" and #s >= 8 and #s <= 64
end

local function badMember(m, curse)
	if type(m) ~= "table" then return "bad member" end
	if type(m.userId) ~= "number" or m.userId <= 0 or m.userId % 1 ~= 0 then return "bad userId" end
	if not C.ROLES[m.role] then return "bad role" end
	if (m.curseCap or 0) < curse then return "a member hasn't unlocked that Curse" end
	return nil
end

-- args: { id, tower, mode, curse, leader, members = { {userId, name, role, curseCap} },
--         kind = "crew" | "quick", crewId?, now }
function T.new(args)
	local t = {
		v = T.VERSION,
		id = args.id,
		tower = args.tower,
		mode = args.mode,
		curse = args.curse or 0,
		leader = args.leader,
		kind = args.kind or "crew",
		crewId = args.crewId or args.id,
		created = args.now,
		state = "waiting", -- waiting -> live -> ended
		members = {},
	}
	for _, m in args.members or {} do
		table.insert(t.members, { userId = m.userId, name = m.name, role = m.role, curseCap = m.curseCap or 0 })
	end
	local err = T.check(t)
	if err then return nil, err end
	return t
end

-- Returns nil when the ticket is usable, otherwise a reason. Used on write AND on read.
function T.check(t)
	if type(t) ~= "table" or t.v ~= T.VERSION then return "unknown ticket version" end
	if not isId(t.id) then return "bad run id" end
	if not C.TOWERS[t.tower] then return "unknown tower" end
	if not C.OPEN[t.tower] then return "that tower isn't open yet" end
	if not C.MODES[t.mode] then return "unknown difficulty" end
	if type(t.curse) ~= "number" or t.curse % 1 ~= 0 or t.curse < 0 or t.curse > C.CURSE_MAX then return "bad Curse" end
	if t.kind ~= "crew" and t.kind ~= "quick" then return "bad kind" end
	if t.kind == "quick" and t.curse ~= 0 then return "Quick Play is Curse 0 only" end
	if type(t.members) ~= "table" or #t.members < 1 or #t.members > C.MAX_CREW then return "crew must be 1 to 4" end
	local seen, leaderIn = {}, false
	for _, m in t.members do
		local err = badMember(m, t.curse)
		if err then return err end
		if seen[m.userId] then return "player listed twice" end
		seen[m.userId] = true
		if m.userId == t.leader then leaderIn = true end
	end
	if not leaderIn then return "leader isn't in the crew" end
	return nil
end

function T.member(t, userId)
	for _, m in t.members do
		if m.userId == userId then return m end
	end
	return nil
end

function T.userIds(t)
	local ids = {}
	for _, m in t.members do table.insert(ids, m.userId) end
	return ids
end

return T
