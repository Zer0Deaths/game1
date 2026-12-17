--!strict
-- QuestBoard: the saved quest state (d.Quests) and the Daily Omen board. Pure functions on
-- plain tables, no Instances, so the Lune tests run them as they are.
--
-- Omens are rolled from a hash of (UserId, day, slot), not from a stored random seed, so
-- leaving and rejoining can never reroll a board, and two servers always agree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Quests = ReplicatedStorage:WaitForChild("Quests")
local Config = require(Quests:WaitForChild("QuestConfig"))
local Petitions = require(Quests:WaitForChild("Petitions"))

local QuestBoard = {}

export type Entry = {
	key: string, -- "<day>-<slot>", what the client names when it rerolls
	id: string, -- omen id in QuestConfig.OMENS
	slot: number,
	day: number,
	n: number, -- progress
	done: boolean, -- finished and paid
}

-- 32-bit FNV-1a. h * 16777619 is split into (h * 403) + (h << 24) so it never leaves the
-- range a double holds exactly.
function QuestBoard.hash(s: string): number
	local h = 2166136261
	for i = 1, #s do
		h = bit32.bxor(h, string.byte(s, i))
		h = bit32.band(h * 403 + bit32.lshift(h, 24), 0xFFFFFFFF)
	end
	return h
end

function QuestBoard.fresh(): { [string]: any }
	return {
		v = Config.VERSION,
		day = 0, -- last day the board was rolled over
		board = {} :: { Entry },
		rerollDay = 0,
		rerolls = 0, -- used on rerollDay
		rerollSalt = 0, -- total ever used, so each reroll draws something new
		firstBlood = 0, -- day the First Blood key was last paid
		trialWeek = -1, -- week the Trial chest was last paid
		petitions = {}, -- id -> { step, n, pity }
		earned = {}, -- totals, for analytics and the Hall
	}
end

-- Makes a loaded d.Quests safe: right types, known omens only, numbers clamped.
function QuestBoard.sanitize(q: any): { [string]: any }
	local out = QuestBoard.fresh()
	if type(q) ~= "table" then
		return out
	end
	for _, k in { "day", "rerollDay", "rerolls", "rerollSalt", "firstBlood", "trialWeek" } do
		if type(q[k]) == "number" and q[k] == q[k] then
			out[k] = math.floor(q[k])
		end
	end
	if type(q.board) == "table" then
		for _, e in q.board do
			local o = type(e) == "table" and type(e.id) == "string" and Config.omen(e.id)
			if o and type(e.day) == "number" and type(e.key) == "string" and #out.board < Config.BOARD_MAX then
				table.insert(out.board, {
					key = e.key, id = e.id, slot = o.slot, day = math.floor(e.day),
					n = math.clamp(math.floor(tonumber(e.n) or 0), 0, o.goal), done = e.done == true,
				})
			end
		end
	end
	if type(q.petitions) == "table" then
		for _, p in Petitions.LIST do
			local s = q.petitions[p.id]
			if type(s) == "table" then
				out.petitions[p.id] = {
					step = math.clamp(math.floor(tonumber(s.step) or 1), 1, #p.steps + 1),
					n = math.max(0, math.floor(tonumber(s.n) or 0)),
					pity = math.max(0, math.floor(tonumber(s.pity) or 0)),
				}
			end
		end
	end
	if type(q.earned) == "table" then
		for k, v in q.earned do
			if type(k) == "string" and type(v) == "number" then
				out.earned[k] = v
			end
		end
	end
	return out
end

local function onBoard(q, id: string): boolean
	for _, e in q.board do
		if e.id == id and not e.done then
			return true
		end
	end
	return false
end

-- The omens this player may be offered in a slot, in config order.
local function candidates(d: any, slot: number): { any }
	local out = {}
	for _, o in Config.OMENS do
		if o.slot == slot and (o.needs == nil or o.needs(d)) then
			table.insert(out, o)
		end
	end
	return out
end

-- Picks one omen for a slot: hash index, then step forward past anything already on the
-- board so a board never shows the same omen twice. A new player has few omens in some
-- slots, so when everything is taken a rollover (allowRepeat) still fills the slot.
local function pick(q, d: any, userId: number, day: number, slot: number, salt: number, avoid: string?, allowRepeat: boolean?): any?
	local list = candidates(d, slot)
	if #list == 0 then
		return nil
	end
	local start = QuestBoard.hash(`{userId}:{day}:{slot}:{salt}`) % #list
	for i = 0, #list - 1 do
		local o = list[(start + i) % #list + 1]
		if o.id ~= avoid and not onBoard(q, o.id) then
			return o
		end
	end
	return if allowRepeat then list[start + 1] else nil
end

-- Brings the board up to `today`. Call on join and before every event.
-- Returns true when the board changed (so the client view should be resent).
function QuestBoard.rollover(q, d: any, userId: number, today: number): boolean
	if today <= q.day then
		return false -- same day, or the server clock went backwards: keep what we have
	end
	-- finished omens leave; unfinished ones stay (missing a day never costs progress)
	local kept = {}
	for _, e in q.board do
		if not e.done then
			table.insert(kept, e)
		end
	end
	q.board = kept
	local first = if q.day == 0 then today else math.max(q.day + 1, today - Config.BANK_DAYS + 1)
	for day = first, today do
		for slot = 1, Config.OMENS_PER_DAY do
			local o = pick(q, d, userId, day, slot, 0, nil, true)
			if o then
				table.insert(q.board, { key = `{day}-{slot}`, id = o.id, slot = slot, day = day, n = 0, done = false })
			end
		end
	end
	-- over the cap: drop the oldest untouched omen first, then the oldest
	while #q.board > Config.BOARD_MAX do
		local drop = 1
		for i, e in q.board do
			if e.n == 0 then
				drop = i
				break
			end
		end
		table.remove(q.board, drop)
	end
	q.day = today
	return true
end

-- Swaps an untouched omen for another from the same slot. One free a day; never for sale.
function QuestBoard.reroll(q, d: any, userId: number, key: string, today: number): (boolean, string?)
	if q.rerollDay ~= today then
		q.rerollDay, q.rerolls = today, 0
	end
	if q.rerolls >= Config.FREE_REROLLS then
		return false, "No rerolls left today"
	end
	for _, e in q.board do
		if e.key == key then
			if e.done or e.n > 0 then
				return false, "Only an untouched Omen can be rerolled"
			end
			local o = pick(q, d, userId, e.day, e.slot, q.rerollSalt + 1, e.id)
			if not o then
				return false, "Nothing else to offer"
			end
			q.rerolls += 1
			q.rerollSalt += 1
			e.id = o.id
			return true, nil
		end
	end
	return false, "No such Omen"
end

return QuestBoard
