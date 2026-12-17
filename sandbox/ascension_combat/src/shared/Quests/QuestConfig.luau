--!strict
-- QuestConfig: every side quest in ASCENSION, and what each one pays. Roadmap item 9.
--
-- Four layers, each answering "why come back?" on a different clock:
--   Daily Omens      3 a day, done inside normal climbs, missed days wait for you
--   First Blood      the first god you kill each day (Medium or Hard) drops a Gilded key
--   Weekly Trial     one god with a twisted rule; opt in at the gate, climb from floor 1,
--                    beat that god with the rule on: Divine chest, once a week
--   Petitions        a 3-step questline per god, found inside runs; one time each,
--                    pays a title and an engraving nobody can buy
--
-- THE RULE (Jason, 15-16 Dec): chests, keys, Marks and Shards are EARNED ONLY. A quest is
-- play, so it may pay them, but nothing here may be skipped, rerolled, sped up or
-- multiplied with Robux or Gems. Bought boosts never touch quest payouts.
-- QuestConfig.validate() refuses any reward kind outside REWARD_KINDS.

local QuestConfig = {}

QuestConfig.VERSION = 1

-- 00:00 UTC (midnight in the UK in winter, 01:00 in summer). Weeks start Monday.
QuestConfig.RESET_OFFSET = 0
QuestConfig.OMENS_PER_DAY = 3
QuestConfig.BOARD_MAX = 6 -- two days' worth: miss a day and yesterday's Omens still wait
QuestConfig.BANK_DAYS = 2 -- on login, Omens for today and yesterday are added (never older)
QuestConfig.FREE_REROLLS = 1 -- per day, only on an Omen with no progress. Never sold.

-- Reward kinds a quest may pay. Everything else (gems, robux, boosts, products) is refused.
QuestConfig.REWARD_KINDS = {
	marks = true,
	xp = true,
	keys = true, -- Gilded keys
	mythicKeys = true,
	divine = true, -- Divine chests
	shards = true,
	relic = true, -- a Relic of the quest's god, for the role that finished it
	title = true,
	cosmetic = true, -- earned-only look (never also sold)
}

-- Highest tower the player has unlocked scales what an Omen pays, so dailies stay worth
-- doing at level 45 in Rome. Same multipliers as Floor Rewards (XP) and ChestRewards (Marks).
QuestConfig.TOWER_XP = { egypt = 1, japan = 1.3, norse = 1.6, rome = 2 }
QuestConfig.TOWER_MARKS = { egypt = 1, japan = 1.4, norse = 1.8, rome = 2.2 }

-- What each Omen slot pays (before the tower multiplier).
-- Egypt total: 550 Marks + 500 XP a day, about 25 minutes of Medium play.
QuestConfig.SLOT_PAY = {
	{ name = "Hunt", marks = 100, xp = 100 }, -- about 10 minutes
	{ name = "Craft", marks = 175, xp = 150 }, -- about 20 minutes, asks for skill
	{ name = "Trial", marks = 275, xp = 250 }, -- about 40 minutes, a god or a deep run
}

-- How an Omen is counted. `event` is what the server records (QuestService.record).
-- `amount`: progress per matching event (default: the event's own `count`, else 1).
-- `test`: extra conditions on the event. `needs`: the player must have this to be offered
-- it (so a new player never gets "beat a god on Hard").
export type Omen = {
	id: string,
	slot: number,
	text: string, -- {n} is replaced by the goal
	goal: number,
	event: string,
	test: ((ev: any) -> boolean)?,
	amount: ((ev: any) -> number)?,
	needs: ((d: any) -> boolean)?,
}

local function beatenGods(d: any): number
	return (if (d.Tide or 0) > 0 then 1 else 0) + (if (d.Shadow or 0) > 0 then 1 else 0) + (if (d.Sun or 0) > 0 then 1 else 0)
end
QuestConfig.beatenGods = beatenGods

local function anyCurse(d: any): boolean
	for _, v in (type(d.CurseUnlock) == "table" and d.CurseUnlock or {}) do
		if type(v) == "number" and v > 0 then
			return true
		end
	end
	return false
end

QuestConfig.OMENS = {
	-- Every Omen can be done solo by any role, except "crew" (Quick Play makes it easy, and it
-- nudges solos into crews; reroll it if you'd rather not). Goals assume about 9 foes and
-- 3 minutes per Medium floor (Climb.roster, Floor Rewards).
-- Slot 1: Hunt. Plain volume, any role, any difficulty.
	{ id = "slay", slot = 1, text = "Slay {n} foes", goal = 40, event = "kill" },
	{ id = "floors", slot = 1, text = "Clear {n} floors", goal = 4, event = "floor" },
	{ id = "elites", slot = 1, text = "Clear an Elite floor", goal = 1, event = "floor",
		test = function(ev) return ev.elite == true end },
	{ id = "skills", slot = 1, text = "Land {n} skills", goal = 20, event = "skill" },
	{ id = "shrines", slot = 1, text = "Take a Blessing at a Shrine", goal = 1, event = "blessing" },

	-- Slot 2: Craft. Asks the player to play well, or play differently.
	{ id = "dodge", slot = 2, text = "Dodge {n} attacks at the last moment", goal = 15, event = "perfectDodge" },
	{ id = "untouched", slot = 2, text = "Clear {n} floors without taking a hit", goal = 2, event = "floor",
		test = function(ev) return ev.hitsTaken == 0 end },
	{ id = "ults", slot = 2, text = "Unleash {n} ultimates", goal = 3, event = "ult" },
	{ id = "stagger", slot = 2, text = "Stagger {n} enemies", goal = 6, event = "stagger" },
	{ id = "second", slot = 2, text = "Clear {n} floors with a role 10+ levels below your best", goal = 4, event = "floor",
		test = function(ev) return ev.veteran == true end,
		needs = function(d) return QuestConfig.bestLevel(d) >= 12 end },
	{ id = "crew", slot = 2, text = "Clear {n} floors in a crew of 2 or more", goal = 5, event = "floor",
		test = function(ev) return (ev.crew or 1) >= 2 end },

	-- Slot 3: Trial. A god, or a long run.
	{ id = "god", slot = 3, text = "Defeat a god", goal = 1, event = "god" },
	{ id = "deep", slot = 3, text = "Reach floor {n} in one run", goal = 15, event = "floor",
		amount = function(ev) return ev.floor or 0 end, -- progress = best floor this run (see QuestService)
		needs = function(d) return beatenGods(d) >= 1 end },
	{ id = "clean", slot = 3, text = "Defeat a god with nobody in the crew falling", goal = 1, event = "god",
		test = function(ev) return ev.falls == 0 end },
	{ id = "hard", slot = 3, text = "Defeat a god on Hard", goal = 1, event = "god",
		test = function(ev) return ev.mode == "hard" end,
		needs = function(d) return beatenGods(d) >= 1 end },
	{ id = "cursed", slot = 3, text = "Defeat a Cursed god", goal = 1, event = "god",
		test = function(ev) return (ev.curse or 0) >= 1 end,
		needs = anyCurse },
} :: { Omen }

-- "deep" counts the best floor reached, not a running total.
QuestConfig.MAX_PROGRESS = { deep = true }

-- First Blood of the Day: the first god a player kills each day on Medium or Hard pays a
-- Gilded key (Floor Rewards left this budget for roadmap item 9). Easy doesn't count, so
-- the Easy Sobek farm stays closed.
QuestConfig.FIRST_BLOOD = { keys = 1, modes = { medium = true, hard = true } }

-- Weekly Trial: pays one Divine chest (curse 0 in DivineCurses) per week.
QuestConfig.TRIAL_PAY = { divine = 1 }

-- Petition payouts (Petitions.luau has the steps).
QuestConfig.PETITION_STEP_MARKS = 300 -- steps 1 and 2, x tower Marks
QuestConfig.PETITION_FINAL = { marks = 1500, xp = 1500, keys = 2, shards = 300 } -- shards only if the god's Relics are complete
QuestConfig.WITNESS_MARKS = 100 -- a crew mate without that Petition who helps at an Omen site

-- Omen sites (Petition "find" steps) on normal combat floors.
QuestConfig.SITE_CHANCE = 0.18 -- per eligible floor
QuestConfig.SITE_PITY = 5 -- the 5th eligible floor without a site always has one
QuestConfig.SITES_PER_RUN = 1

-- Anti-exploit caps on one recorded event.
QuestConfig.EVENT_CAP = { kill = 40, skill = 10, ult = 2, perfectDodge = 5, stagger = 5, blessing = 1 }

-- The approved level curve (Floor Rewards): XP from L to L+1 = 100 + 25L + 0.04 L^3.3, cap 50.
local TOTAL = { [1] = 0 }
for lv = 1, 49 do
	TOTAL[lv + 1] = TOTAL[lv] + math.round(100 + 25 * lv + 0.04 * lv ^ 3.3)
end
function QuestConfig.level(xp: number): number
	local lv = 1
	while lv < 50 and xp >= TOTAL[lv + 1] do
		lv += 1
	end
	return lv
end
function QuestConfig.bestLevel(d: any): number
	local best = 1
	for _, role in { "Warrior", "Mage", "Healer", "Shield" } do
		best = math.max(best, QuestConfig.level(tonumber(d[role]) or 0))
	end
	return best
end

function QuestConfig.omen(id: string): Omen?
	for _, o in QuestConfig.OMENS do
		if o.id == id then
			return o
		end
	end
	return nil
end

function QuestConfig.text(o: Omen): string
	return (string.gsub(o.text, "{n}", tostring(o.goal)))
end

local function checkReward(where: string, r: { [string]: any }, problems: { string })
	for kind, v in r do
		if not QuestConfig.REWARD_KINDS[kind] then
			table.insert(problems, `{where} pays "{kind}": quests pay earned rewards only`)
		elseif (kind ~= "title" and kind ~= "cosmetic") and (type(v) ~= "number" or v < 0) then
			table.insert(problems, `{where} {kind} must be a positive number`)
		end
	end
end
QuestConfig.checkReward = checkReward

-- Returns a list of problems; empty means the config is safe to ship.
function QuestConfig.validate(petitions: any?): { string }
	local problems = {}
	local seen = {}
	local perSlot = { 0, 0, 0 }
	for _, o in QuestConfig.OMENS do
		if seen[o.id] then
			table.insert(problems, "duplicate omen " .. o.id)
		end
		seen[o.id] = true
		if not QuestConfig.SLOT_PAY[o.slot] then
			table.insert(problems, o.id .. " has no slot pay")
		else
			perSlot[o.slot] += 1
		end
		if o.goal <= 0 then
			table.insert(problems, o.id .. " goal must be positive")
		end
	end
	for s, n in perSlot do
		if n < 3 then
			table.insert(problems, `slot {s} needs at least 3 omens to reroll into`)
		end
	end
	for i, p in QuestConfig.SLOT_PAY do
		checkReward("slot " .. i, { marks = p.marks, xp = p.xp }, problems)
	end
	checkReward("first blood", { keys = QuestConfig.FIRST_BLOOD.keys }, problems)
	checkReward("trial", QuestConfig.TRIAL_PAY, problems)
	checkReward("petition", QuestConfig.PETITION_FINAL, problems)
	if petitions then
		for _, p in petitions.LIST do
			if p.reward then
				checkReward("petition " .. p.id, p.reward, problems)
			end
		end
	end
	return problems
end

return QuestConfig
