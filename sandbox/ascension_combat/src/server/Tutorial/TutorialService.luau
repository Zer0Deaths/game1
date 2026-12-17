--!strict
-- TutorialService: the First Ascent tutorial's progress, on the player's saved data table
-- `d` (d.Tutorial, see Save/SaveSchema.luau). No Instances, so it runs the same in Studio
-- and in the Lune tests. The room itself is ThresholdDirector.luau.
--
-- The server owns every step: a client can ask to pick a role, skip, equip or keep, and
-- START CLIMB. Everything else (moved, kills, dodges, the chest) comes from server systems.
-- Every call that changes the save says so with `changed = true`; the caller then commits
-- the profile (SaveService) the same way it does after a chest open.
--
-- Vault: Ascension/Design/First Ascent Tutorial.md (approved by Jason 17 Dec 2026).

local Rep = game:GetService("ReplicatedStorage")
local TutorialConfig = require(Rep:WaitForChild("Tutorial"):WaitForChild("TutorialConfig"))
local ChestService = require(script.Parent.Parent:WaitForChild("Chests"):WaitForChild("ChestService"))

local TutorialService = {}

export type Result = { ok: boolean, reason: string?, changed: boolean?, [string]: any }

local ROLES = { Warrior = true, Mage = true, Shield = true, Healer = true }

local function reject(reason: string): Result
	return { ok = false, reason = reason }
end

-- Saved tables are replaced, never edited in place (same rule as ChestService).
local function edit(d: any): { [string]: any }
	local t = table.clone(d.Tutorial or {})
	t.hints = table.clone(t.hints or {})
	t.guided = table.clone(t.guided or {})
	d.Tutorial = t
	return t
end

function TutorialService.state(d: any): { [string]: any }
	return d.Tutorial or { step = 0, done = false, hints = {}, guided = {} }
end

-- Should this player go to The Threshold on join? A crew invite always wins: friends drop
-- straight into the crew's run, and get the first-run hints instead (rule 7).
function TutorialService.shouldRun(d: any, joinedByInvite: boolean?): boolean
	local t = TutorialService.state(d)
	return not t.done and not joinedByInvite
end

-- Called when a new player joins through an invite: the prologue is skipped for good (they
-- can replay it from Settings), the hints are on, and no free chest is given.
function TutorialService.joinedByInvite(d: any): Result
	local t = TutorialService.state(d)
	if t.done then
		return { ok = true, changed = false }
	end
	local w = edit(d)
	w.done, w.skipped, w.firstRun = true, true, true
	return { ok = true, changed = true, funnel = TutorialConfig.FUNNEL_SKIP, funnelName = "Skipped (crew invite)" }
end

-- What the client shows now: prompt, sub line, HUD button to pulse, progress pips, skip.
function TutorialService.prompt(d: any, role: string?): { [string]: any }?
	local t = TutorialService.state(d)
	if t.done then
		return nil
	end
	local step = TutorialConfig.STEPS[t.step]
	local text, sub, button = step.prompt, step.sub, step.button
	if step.id == "trick" then
		local trick = TutorialConfig.TRICKS[role or ""] or TutorialConfig.TRICKS.Warrior
		text, sub, button = trick.prompt, trick.sub, trick.button
	end
	return {
		step = t.step,
		id = step.id,
		prompt = text,
		sub = sub,
		button = button,
		pips = t.step,
		of = TutorialConfig.LAST,
		canSkip = t.step >= TutorialConfig.SKIP_FROM,
	}
end

-- Moves the saved step on by one. Returns the funnel step the caller logs.
local function advance(d: any, from: number): Result
	local t = TutorialService.state(d)
	if t.done or t.step ~= from then
		return { ok = false, reason = "Not on that step.", changed = false }
	end
	local step = TutorialConfig.STEPS[from]
	local w = edit(d)
	if from >= TutorialConfig.LAST then
		w.done, w.firstRun = true, true
	else
		w.step = from + 1
	end
	return {
		ok = true,
		changed = true,
		step = w.step,
		done = w.done,
		funnel = from + 2, -- 1 is the join; step 0 done = 2
		funnelName = step.funnel,
	}
end

-- The director (or a server system) reports that step `stepId` is done.
function TutorialService.complete(d: any, stepId: string): Result
	local t = TutorialService.state(d)
	if t.done then
		return { ok = false, reason = "Tutorial already done.", changed = false }
	end
	local step = TutorialConfig.STEPS[t.step]
	if step.id ~= stepId then
		return { ok = false, reason = "Not on that step.", changed = false }
	end
	return advance(d, t.step)
end

------------------------------------------------------------------- client requests

function TutorialService.pickRole(d: any, role: any): Result
	if type(role) ~= "string" or not ROLES[role] then
		return reject("Pick one of the four roles.")
	end
	local out = TutorialService.complete(d, "role")
	if out.ok then
		out.role = role
	end
	return out
end

function TutorialService.skip(d: any): Result
	local t = TutorialService.state(d)
	if t.done then
		return reject("Tutorial already done.")
	end
	if t.step < TutorialConfig.SKIP_FROM then
		return reject("Skip opens after the first fight.")
	end
	if d.ChestReveal then
		return reject("Finish opening your chest first.")
	end
	local w = edit(d)
	w.done, w.skipped, w.firstRun = true, true, true
	return { ok = true, changed = true, done = true, funnel = TutorialConfig.FUNNEL_SKIP, funnelName = "Skipped" }
end

-- The prologue chest: free, once ever. It's the player's first chest, so ChestService's
-- first-chest rule decides it (Rare or Epic, any weapon or armour; Jason 17 Dec).
-- The reveal then runs through the normal ChestService.hit / skip calls.
function TutorialService.grantChest(d: any, role: string?, rng: () -> number): Result
	local t = TutorialService.state(d)
	if t.done or t.step ~= 8 then
		return reject("Not on the chest step.")
	end
	if t.chest then
		-- already granted (a rejoin): resume the reveal, or move on if it was finished
		local resume = ChestService.resume(d)
		if resume then
			return { ok = true, changed = false, resume = resume }
		end
		return TutorialService.chestFinished(d)
	end
	local out = ChestService.grant(d, role, TutorialConfig.CHEST, rng)
	if not out.ok then
		return out
	end
	local w = edit(d)
	w.chest = true
	w.item = d.ChestReveal and d.ChestReveal.item or ""
	out.changed = true
	return out
end

-- After the last seal (ChestService.hit returned the item) or skip.
function TutorialService.chestFinished(d: any): Result
	if d.ChestReveal then
		return reject("The chest isn't open yet.")
	end
	if not TutorialService.state(d).chest then
		return reject("No tutorial chest.")
	end
	return TutorialService.complete(d, "chest")
end

-- EQUIP or KEEP on the reveal card. Equipping is the game's normal equip call (it checks
-- the role); the tutorial only needs to know the card was answered. `equipped` true means
-- the game's equip call succeeded for the tutorial item.
function TutorialService.answerCard(d: any, choice: any, equippedItem: string?): Result
	if choice ~= "equip" and choice ~= "keep" then
		return reject("Equip or keep.")
	end
	local t = TutorialService.state(d)
	if choice == "equip" and equippedItem ~= t.item then
		return reject("That isn't the item from your chest.")
	end
	local out = TutorialService.complete(d, "equip")
	if out.ok then
		out.choice = choice
	end
	return out
end

-- START CLIMB from the prologue's difficulty picker: the tutorial is done and the caller
-- starts a normal floor 1 run (the server already forces floor 1 for everyone).
function TutorialService.startClimb(d: any): Result
	return TutorialService.complete(d, "climb")
end

------------------------------------------------------------------- first run and lobby

-- May this in-run hint show? Only on the first run, at most HINT_MAX times each.
-- Call `shown` when it actually showed.
function TutorialService.canHint(d: any, id: string): boolean
	local t = TutorialService.state(d)
	if not t.firstRun or not TutorialConfig.HINTS[id] then
		return false
	end
	return (t.hints[id] or 0) < TutorialConfig.HINT_MAX
end

function TutorialService.shown(d: any, id: string): Result
	if not TutorialService.canHint(d, id) then
		return { ok = false, changed = false }
	end
	local w = edit(d)
	w.hints[id] = (w.hints[id] or 0) + 1
	return { ok = true, changed = true }
end

-- The first run ended (win, wipe or leave). Hints switch off.
function TutorialService.runEnded(d: any): Result
	if not TutorialService.state(d).firstRun then
		return { ok = true, changed = false }
	end
	local w = edit(d)
	w.firstRun = false
	return { ok = true, changed = true }
end

-- The lobby guide to show now, or nil. webPoints = unspent Ability web points; betterGear =
-- the Bag holds something better than what's worn. Each guide shows once, in order; one
-- that doesn't apply yet is passed over without being used up.
function TutorialService.lobbyGuide(d: any, webPoints: number, betterGear: boolean): string?
	local t = TutorialService.state(d)
	if not t.done then
		return nil
	end
	for _, id in TutorialConfig.GUIDES do
		if not t.guided[id] then
			if id == "web" and webPoints <= 0 then
				continue
			elseif id == "loadout" and not betterGear then
				continue
			end
			return id
		end
	end
	return nil
end

function TutorialService.guided(d: any, id: string): Result
	if not table.find(TutorialConfig.GUIDES, id) or TutorialService.state(d).guided[id] then
		return { ok = false, changed = false }
	end
	local w = edit(d)
	w.guided[id] = true
	return { ok = true, changed = true }
end

------------------------------------------------------------------- in-run hint triggers

-- One per player per run. Feed it combat events; it returns a hint id when one should show
-- (the caller checks canHint, shows it, then calls shown).
local Watch = {}
Watch.__index = Watch

function TutorialService.watch(playerId: number, now: number)
	return setmetatable({ id = playerId, amber = 0, skillReadyAt = now, skillPulsed = false }, Watch)
end

-- kind/payload are CombatService emits.
function Watch:event(kind: string, p: { [string]: any }): string?
	if kind == "hit" and p.to == self.id then
		if p.kind == "damage" and p.amount > 0 and p.move then
			self.amber += 1
			if self.amber >= TutorialConfig.AMBER_HITS then
				self.amber = 0
				return "amber"
			end
		elseif p.kind == "perfect" or p.kind == "immune" or p.kind == "parry" or p.kind == "reflect" then
			self.amber = 0
		end
	elseif kind == "down" and p.id == self.id then
		return "revive"
	end
	return nil
end

-- skillReady = the player's skill is off cooldown now.
function Watch:tick(now: number, skillReady: boolean, usedSkill: boolean): string?
	if usedSkill or not skillReady then
		self.skillReadyAt = now
		return nil
	end
	if not self.skillPulsed and now - self.skillReadyAt >= TutorialConfig.SKILL_IDLE then
		self.skillPulsed = true
		return "skill"
	end
	return nil
end

-- Hints that come from the run, not combat: first Blessing, level up, first god, wipe.
function TutorialService.runHint(event: string, floor: number?): string?
	if event == "blessing" or event == "levelUp" or event == "god" then
		return event
	elseif event == "wipe" then
		return "wipe"
	elseif event == "wipeEarly" and (floor or 99) <= TutorialConfig.WIPE_HINT_MAX_FLOOR then
		return "easy"
	end
	return nil
end

return TutorialService
