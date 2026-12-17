--!strict
-- SaveSchema: what a saved Ascension player looks like, and how old saves are upgraded.
-- No Instances and no DataStore calls, so it runs the same in Studio and in the Lune tests.
--
-- The data table keeps the live build's flat field names (Marks, Keys, Warrior XP,
-- Inventory, Found3, Dye2, WarriorRelic1 ...), so `profiles[p].data` code keeps working.
-- Keys this file doesn't know are KEPT as they are (numbers, strings, booleans and plain
-- tables), so a new field added in the game is saved without touching this file. Add it
-- to DEFAULTS when it needs a starting value, and add a migration when an old value has
-- to change shape.
--
-- Version history
--   0  the live build's first store "Ascension_Egypt_v1" (SetAsync, no lock, Ankhs/Marks,
--      one Pity counter). Imported once, read-only; that store is never written again.
--   1  this file: Marks only, ChestPity {legendary, mythic}, MythicKeys, DivineCurses,
--      ChestsOpened, CurseUnlock per tower, Cosmetics, Sets.

local SaveSchema = {}

SaveSchema.VERSION = 1

SaveSchema.ROLES = { "Warrior", "Mage", "Healer", "Shield" }
SaveSchema.TOWERS = { "egypt", "japan", "norse", "rome" }
SaveSchema.MAX_CURSE = 5
SaveSchema.MAX_XP = 1e7 -- far above level 50; only a guard against a corrupt number

-- Whole numbers that can never go below zero.
SaveSchema.COUNTERS = {
	"Marks", "Shards", "Keys", "MythicKeys", "DivineChests", "ChestsOpened", "Pity",
	"Best", "Gate", "Wins", "Tide", "Shadow", "Sun", "Tint",
	"Warrior", "Mage", "Healer", "Shield",
}

-- step 0..10 of the prologue; chest = the free prologue chest was granted (never twice);
-- firstRun = the in-run hints are on (cleared after the first run ends); hints = id -> times
-- shown; guided = lobby guides already shown (web, loadout, climb).
function SaveSchema.freshTutorial(): { [string]: any }
	return { v = 1, step = 0, done = false, skipped = false, chest = false, item = "", firstRun = false, hints = {}, guided = {} }
end

-- Played before the tutorial shipped: any XP, a chest, a floor or a god.
function SaveSchema.isVeteran(d: { [string]: any }): boolean
	for _, role in SaveSchema.ROLES do
		if type(d[role]) == "number" and d[role] > 0 then
			return true
		end
	end
	for _, k in { "ChestsOpened", "Best", "Gate", "Wins" } do
		if type(d[k]) == "number" and d[k] > 0 then
			return true
		end
	end
	local inv = d.Inventory
	return type(inv) == "table" and type(inv.gear) == "table" and next(inv.gear) ~= nil
end

local function defaults(): { [string]: any }
	local d: { [string]: any } = {
		-- wallet (earned only: Robux never buys any of these)
		Marks = 0,
		Shards = 0,
		Keys = 0, -- Gilded keys
		MythicKeys = 0,
		DivineChests = 0,
		DivineCurses = {}, -- curse level of each unopened Divine chest, oldest first
		-- chests
		ChestsOpened = 0,
		ChestPity = { legendary = 0, mythic = 0 },
		Pity = 0, -- the live build's Legendary counter; ChestPity.legendary always copies it
		-- ChestReveal = nil  (an unfinished five-hit reveal; the item is already in the Bag)
		-- gear: id "tower:kit:variant:rarity" -> 1, and what is equipped per role + armour
		Inventory = { gear = {}, slots = {} },
		Sets = {}, -- "tower:kit:rarity" -> os.time() it was completed (see Collection.luau)
		-- climb progress
		Best = 0, -- highest floor cleared
		Gate = 0, -- gods beaten tier
		Wins = 0,
		Tide = 0, -- per-god aura layer: highest curse beaten + 1 (live build)
		Shadow = 0,
		Sun = 0,
		CurseUnlock = { egypt = 0, japan = 0, norse = 0, rome = 0 }, -- highest Curse a player may pick
		-- looks (Robux buys looks only)
		Tint = 0,
		Cosmetics = { owned = {}, equipped = {} },
		-- First Ascent tutorial (vault: First Ascent Tutorial). A save made before the
		-- tutorial existed gets it marked done in sanitize(), so veterans never see it.
		Tutorial = SaveSchema.freshTutorial(),
		-- meta
		Created = 0,
		LastSeen = 0,
	}
	for _, role in SaveSchema.ROLES do
		d[role] = 0 -- role XP; level = Path.level(xp)
		d[role .. "skill"] = 1
		d[role .. "ult"] = 1
	end
	return d
end
SaveSchema.defaults = defaults

local function count(v: any): number?
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return nil
	end
	return math.max(0, math.floor(v))
end

-- Only values a DataStore can hold. Drops functions, userdata (Instances, Vector3) and
-- NaN/inf; keys must be strings (or array indices).
local function plain(v: any, depth: number): any
	local t = type(v)
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return nil
		end
		return v
	elseif t == "string" or t == "boolean" then
		return v
	elseif t == "table" and depth < 12 then
		local out = {}
		for k, x in v do
			if type(k) == "string" or type(k) == "number" then
				out[k] = plain(x, depth + 1)
			end
		end
		return out
	end
	return nil
end
SaveSchema.plain = function(v: any): any
	return plain(v, 0)
end

local function strings(t: any, value: (any) -> boolean): { [string]: any }
	local out = {}
	if type(t) == "table" then
		for k, v in t do
			if type(k) == "string" and #k <= 128 and value(v) then
				out[k] = v
			end
		end
	end
	return out
end

-- Makes any loaded table safe for the game: right types, no negatives, defaults filled.
-- Never removes a field it doesn't know.
function SaveSchema.sanitize(raw: any): { [string]: any }
	local d: { [string]: any } = if type(raw) == "table" then plain(raw, 0) else {}
	local hadTutorial = type(d.Tutorial) == "table"
	local veteran = not hadTutorial and SaveSchema.isVeteran(d)
	local base = defaults()
	for k, v in base do
		if d[k] == nil or type(d[k]) ~= type(v) then
			d[k] = v
		end
	end
	for _, k in SaveSchema.COUNTERS do
		d[k] = count(d[k]) or 0
	end
	for _, role in SaveSchema.ROLES do
		d[role] = math.min(d[role], SaveSchema.MAX_XP)
		d[role .. "skill"] = math.max(1, count(d[role .. "skill"]) or 1)
		d[role .. "ult"] = math.max(1, count(d[role .. "ult"]) or 1)
	end

	local inv = d.Inventory
	local gear = strings(inv.gear, function(v)
		return v == 1
	end)
	local slots = strings(inv.slots, function(v)
		return type(v) == "string" and gear[v] == 1
	end)
	d.Inventory = { gear = gear, slots = slots }

	-- Pity is the live build's counter and ChestService keeps both equal, so when they
	-- differ (the old Treasury only moves Pity) Pity is the truth.
	d.ChestPity = {
		legendary = d.Pity,
		mythic = count(d.ChestPity.mythic) or 0,
	}

	local curses = {}
	for _, c in d.DivineCurses do
		local n = count(c)
		if n then
			table.insert(curses, math.min(n, SaveSchema.MAX_CURSE))
		end
	end
	d.DivineCurses = curses

	local unlock = {}
	for _, tower in SaveSchema.TOWERS do
		unlock[tower] = math.min(SaveSchema.MAX_CURSE, count(d.CurseUnlock[tower]) or 0)
	end
	d.CurseUnlock = unlock

	d.Cosmetics = {
		owned = strings(d.Cosmetics.owned, function(v)
			return v == 1
		end),
		equipped = strings(d.Cosmetics.equipped, function(v)
			return type(v) == "string"
		end),
	}
	d.Sets = strings(d.Sets, function(v)
		return type(v) == "number"
	end)

	d.Tutorial = SaveSchema.sanitizeTutorial(d.Tutorial, veteran)

	local r = d.ChestReveal
	if r ~= nil then
		-- a reveal that can't be finished is dropped: its item is already in the Bag
		local ok = type(r) == "table" and type(r.hits) == "table" and #r.hits > 0
			and type(r.shown) == "number" and r.shown < #r.hits and type(r.item) == "string"
			and gear[r.item] == 1
		if not ok then
			d.ChestReveal = nil
		end
	end
	return d
end

function SaveSchema.sanitizeTutorial(t: any, veteran: boolean): { [string]: any }
	local out = SaveSchema.freshTutorial()
	if veteran then
		out.step, out.done, out.chest = 10, true, true
		out.guided = { web = true, loadout = true, climb = true }
		return out
	end
	if type(t) ~= "table" then
		return out
	end
	out.step = math.clamp(count(t.step) or 0, 0, 10)
	for _, k in { "done", "skipped", "chest", "firstRun" } do
		out[k] = t[k] == true
	end
	out.item = if type(t.item) == "string" and #t.item <= 128 then t.item else ""
	out.hints = strings(t.hints, function(v)
		return type(v) == "number" and v >= 0 and v <= 99
	end)
	out.guided = strings(t.guided, function(v)
		return v == true
	end)
	return out
end

-- MIGRATIONS[n] turns a version n-1 table into version n. Each runs once per player, in
-- order, then sanitize() runs. Never edit a migration that has shipped: add a new one.
SaveSchema.MIGRATIONS = {
	-- 0 -> 1: import from the live build's first store
	[1] = function(old: { [string]: any }): { [string]: any }
		local d = table.clone(old)
		-- the wallet was renamed Ankhs -> Marks; the new name wins when both exist
		local marks = if type(d.Marks) == "number" then d.Marks else d.Ankhs
		d.Marks = if type(marks) == "number" then marks else 0
		d.Ankhs = nil
		-- one Pity counter -> Legendary and Mythic counters
		if type(d.ChestPity) ~= "table" then
			d.ChestPity = { legendary = if type(d.Pity) == "number" then d.Pity else 0, mythic = 0 }
		end
		-- Curse unlock: each god's aura layer is (highest curse beaten + 1), and beating
		-- curse c unlocks c + 1, so the Egypt cap is the highest layer, up to 5.
		if type(d.CurseUnlock) ~= "table" then
			local best = 0
			for _, god in { "Tide", "Shadow", "Sun" } do
				if type(d[god]) == "number" then
					best = math.max(best, d[god])
				end
			end
			d.CurseUnlock = { egypt = math.min(SaveSchema.MAX_CURSE, best) }
		end
		-- old saves have Divine chests with no curse levels recorded: treat them as curse 1
		if type(d.DivineChests) == "number" and type(d.DivineCurses) ~= "table" then
			local curses = {}
			for _ = 1, math.min(d.DivineChests, 200) do
				table.insert(curses, 1)
			end
			d.DivineCurses = curses
		end
		-- old saves don't count opened chests; a player with gear has opened at least one
		if type(d.ChestsOpened) ~= "number" then
			local owned = 0
			if type(d.Inventory) == "table" and type(d.Inventory.gear) == "table" then
				for _ in d.Inventory.gear do
					owned += 1
				end
			end
			d.ChestsOpened = owned
		end
		return d
	end,
}

-- Upgrades a stored table from `version` to VERSION. Returns nil + reason when the save
-- comes from a NEWER build than this server (never load it: saving would downgrade it).
function SaveSchema.upgrade(raw: any, version: number?): ({ [string]: any }?, string?)
	local v = if type(version) == "number" then math.floor(version) else 0
	if v > SaveSchema.VERSION then
		return nil, "newer"
	end
	local d: { [string]: any } = if type(raw) == "table" then plain(raw, 0) else {}
	for n = v + 1, SaveSchema.VERSION do
		local step = SaveSchema.MIGRATIONS[n]
		assert(step, "SaveSchema: missing migration to version " .. n)
		d = step(d)
	end
	return SaveSchema.sanitize(d), nil
end

-- Checks that MIGRATIONS has one step per version. Returns a list of problems.
function SaveSchema.validate(): { string }
	local problems = {}
	for n = 1, SaveSchema.VERSION do
		if type(SaveSchema.MIGRATIONS[n]) ~= "function" then
			table.insert(problems, "missing migration " .. n)
		end
	end
	local fresh = SaveSchema.sanitize(nil)
	for k, v in defaults() do
		if type(fresh[k]) ~= type(v) then
			table.insert(problems, "default " .. k .. " doesn't survive sanitize")
		end
	end
	return problems
end

return SaveSchema
