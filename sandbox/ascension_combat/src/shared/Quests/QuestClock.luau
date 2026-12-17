--!strict
-- QuestClock: which quest day and week a server time falls in. Pure maths on os.time()
-- (UTC seconds), so every server agrees and the client only ever displays it.

local Config = require(script.Parent.QuestConfig)

local QuestClock = {}

local DAY = 86400

-- Day number since 1 Jan 1970, counted from the reset time.
function QuestClock.day(t: number): number
	return math.floor((t - Config.RESET_OFFSET) / DAY)
end

-- Week number; weeks start on Monday (1 Jan 1970 was a Thursday, so shift by 3 days).
function QuestClock.week(t: number): number
	return math.floor((QuestClock.day(t) + 3) / 7)
end

-- Seconds until the next daily reset.
function QuestClock.untilDay(t: number): number
	return (QuestClock.day(t) + 1) * DAY + Config.RESET_OFFSET - t
end

-- Seconds until Monday's reset.
function QuestClock.untilWeek(t: number): number
	local nextMonday = (QuestClock.week(t) + 1) * 7 - 3
	return nextMonday * DAY + Config.RESET_OFFSET - t
end

return QuestClock
