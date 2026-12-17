--!strict
-- QuestService: side quests on the server (roadmap item 9). The combat server reports what
-- happened with QuestService:record(player, event); this module moves Omens, First Blood,
-- the Weekly Trial and Petitions forward and pays the moment something finishes (nothing
-- waits to be claimed, so a dropped player never loses a reward).
--
-- Everything it needs from the game comes in through `deps`, so the same code runs in
-- Studio and in the Lune tests:
--   now()                    -> os.time()
--   rng()                    -> [0, 1)
--   data(player)             -> the live save table (profiles[p].data), or nil if not loaded
--   userId(player)           -> number
--   giveXp(player, role, n)  -> pays role XP through the normal level-up path (optional)
--   relic(player, god, role) -> grants a missing Relic of that god, true if one was given (optional)
--   commit(player, reason)   -> SaveService commit after a payout (optional)
--   notify(player, kind, t)  -> tell the client (optional)
--
-- Events (all sent by the server, never by a client):
--   kill   { count }                      skill / ult / perfectDodge / blessing { count? }
--   support{ amount }                     site { petition }
--   floor  { floor, elite, shrine, god, hitsTaken, fell, crew, veteran, mode, curse }
--   god    { god, mode, curse, falls, fell, trialWeek?, oath? }
-- `role` on any event says which role was played (XP goes to it).

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Quests")
local Config = require(Shared:WaitForChild("QuestConfig"))
local Clock = require(Shared:WaitForChild("QuestClock"))
local Trials = require(Shared:WaitForChild("Trials"))
local Petitions = require(Shared:WaitForChild("Petitions"))
local QuestBoard = require(ServerScriptService:WaitForChild("Quests"):WaitForChild("QuestBoard"))

local QuestService = {}
QuestService.__index = QuestService

local MODES = { easy = true, medium = true, hard = true }

function QuestService.new(deps: { [string]: any })
	assert(deps and deps.now and deps.data and deps.userId and deps.rng, "QuestService needs now, rng, data, userId")
	return setmetatable({ deps = deps }, QuestService)
end

-- The player's highest unlocked tower, for scaling Omen pay.
local function topTower(d: any): string
	local best = "egypt"
	for _, t in { "japan", "norse", "rome" } do
		if type(d.TowerUnlock) == "table" and d.TowerUnlock[t] then
			best = t
		end
	end
	return best
end

function QuestService:state(p: any): ({ [string]: any }?, any)
	local d = self.deps.data(p)
	if type(d) ~= "table" then
		return nil, nil
	end
	if type(d.Quests) ~= "table" or d.Quests.v ~= Config.VERSION then
		d.Quests = QuestBoard.sanitize(d.Quests)
	end
	local q = d.Quests
	local now = self.deps.now()
	local changed = QuestBoard.rollover(q, d, self.deps.userId(p), Clock.day(now))
	-- Petitions open as their gods fall
	for _, pet in Petitions.LIST do
		if not q.petitions[pet.id] and Petitions.unlocked(pet, d) then
			q.petitions[pet.id] = { step = 1, n = 0, pity = 0 }
			changed = true
			self:_notify(p, "petitionOpen", { id = pet.id, name = pet.name, giver = pet.giver })
		end
	end
	if changed then
		self:_notify(p, "board", self:view(p, true))
	end
	return q, d
end

function QuestService:_notify(p, kind: string, payload: any)
	if self.deps.notify then
		self.deps.notify(p, kind, payload)
	end
end

-- Pays a reward table. Refuses anything outside QuestConfig.REWARD_KINDS (belt and braces:
-- validate() already checks the config). Never multiplied by bought boosts.
function QuestService:_pay(p, d: any, reward: { [string]: any }, role: string?, why: string, god: string?)
	local problems = {}
	Config.checkReward(why, reward, problems)
	assert(#problems == 0, problems[1])
	local q = d.Quests
	local paid = {}
	if reward.marks then
		d.Marks = (d.Marks or 0) + reward.marks
		paid.marks = reward.marks
	end
	if reward.keys then
		d.Keys = (d.Keys or 0) + reward.keys
		paid.keys = reward.keys
	end
	if reward.mythicKeys then
		d.MythicKeys = (d.MythicKeys or 0) + reward.mythicKeys
		paid.mythicKeys = reward.mythicKeys
	end
	if reward.divine then
		d.DivineChests = (d.DivineChests or 0) + reward.divine
		local curses = type(d.DivineCurses) == "table" and d.DivineCurses or {}
		for _ = 1, reward.divine do
			table.insert(curses, 0)
		end
		d.DivineCurses = curses
		paid.divine = reward.divine
	end
	if reward.xp and role then
		if self.deps.giveXp then
			self.deps.giveXp(p, role, reward.xp)
		else
			d[role] = (d[role] or 0) + reward.xp
		end
		paid.xp = reward.xp
	end
	if reward.relic and god then
		local given = self.deps.relic and self.deps.relic(p, god, role) or false
		if given then
			paid.relic = god
		elseif reward.shards then
			d.Shards = (d.Shards or 0) + reward.shards -- Relics complete: Shards instead
			paid.shards = reward.shards
		end
	elseif reward.shards then
		d.Shards = (d.Shards or 0) + reward.shards
		paid.shards = reward.shards
	end
	if reward.title or reward.cosmetic then
		d.Cosmetics = type(d.Cosmetics) == "table" and d.Cosmetics or { owned = {}, equipped = {} }
		d.Cosmetics.owned = d.Cosmetics.owned or {}
		if reward.title then
			d.Cosmetics.owned["title:" .. reward.title] = 1
			paid.title = reward.title
		end
		if reward.cosmetic then
			d.Cosmetics.owned[reward.cosmetic] = 1
			paid.cosmetic = reward.cosmetic
		end
	end
	for k, v in paid do
		if type(v) == "number" then
			q.earned[k] = (q.earned[k] or 0) + v
		end
	end
	if self.deps.commit then
		self.deps.commit(p, "quest:" .. why)
	end
	self:_notify(p, "reward", { why = why, paid = paid })
	return paid
end

local function omenPay(d: any, slot: number)
	local base = Config.SLOT_PAY[slot]
	local tower = topTower(d)
	return {
		marks = math.round(base.marks * Config.TOWER_MARKS[tower]),
		xp = math.round(base.xp * Config.TOWER_XP[tower]),
	}
end
QuestService.omenPay = omenPay

-- What one event adds to an omen, after its test and the anti-exploit cap.
local function amountFor(o: any, ev: any): number
	if o.test and not o.test(ev) then
		return 0
	end
	local n = if o.amount then o.amount(ev) else (tonumber(ev.count) or 1)
	local cap = Config.EVENT_CAP[ev.type]
	if cap then
		n = math.min(n, cap)
	end
	return math.max(0, math.floor(n))
end

function QuestService:_omens(p, d, q, ev): { string }
	local finished = {}
	for _, e in q.board do
		local o = not e.done and Config.omen(e.id)
		if o and o.event == ev.type then
			local add = amountFor(o, ev)
			if add > 0 then
				e.n = if Config.MAX_PROGRESS[o.id] then math.max(e.n, add) else e.n + add
				e.n = math.min(e.n, o.goal)
				if e.n >= o.goal then
					e.done = true
					table.insert(finished, e.id)
					self:_pay(p, d, omenPay(d, e.slot), ev.role, "omen:" .. e.id)
				end
			end
		end
	end
	return finished
end

function QuestService:_petitions(p, d, q, ev)
	-- a crew mate who helps at a site that isn't on their own find step gets a small thanks
	-- (decided before anything advances, so finishing a find step isn't also "witnessing")
	if ev.type == "site" then
		local pet = Petitions.get(ev.petition)
		local s = pet and q.petitions[ev.petition]
		local st = pet and s and Petitions.step(pet, s)
		if pet and not (st and st.kind == "find") then
			self:_pay(p, d, { marks = Config.WITNESS_MARKS }, ev.role, "witness:" .. ev.petition)
		end
	end
	for _, pet in Petitions.LIST do
		local s = q.petitions[pet.id]
		local st = s and Petitions.step(pet, s)
		if s and st then
			local advance = false
			if st.kind == "find" and ev.type == "site" and ev.petition == pet.id then
				s.n += 1
				s.pity = 0
				advance = s.n >= st.goal
			elseif st.kind == "carry" and ev.type == "floor" and not ev.god then
				if ev.fell then
					if s.n > 0 then
						self:_notify(p, "petitionLost", { id = pet.id, item = st.item })
					end
					s.n = 0 -- the bearer fell: the relic slips away, start again
				elseif st.test == nil or st.test(ev) then
					s.n += 1
					advance = s.n >= st.goal
				end
			elseif st.kind == "challenge" and ev.type == "god" and ev.god == pet.god and ev.oath == pet.id
				and Config.FIRST_BLOOD.modes[ev.mode] and (st.test == nil or st.test(ev)) then
				s.n += 1
				advance = true
			end
			if advance then
				local last = s.step == #pet.steps
				s.step += 1
				s.n = 0
				if last then
					local r = table.clone(pet.reward)
					local tower = pet.tower
					r.marks = math.round(Config.PETITION_FINAL.marks * Config.TOWER_MARKS[tower])
					r.xp = math.round(Config.PETITION_FINAL.xp * Config.TOWER_XP[tower])
					r.keys = Config.PETITION_FINAL.keys
					r.relic = 1
					r.shards = Config.PETITION_FINAL.shards
					self:_pay(p, d, r, ev.role, "petition:" .. pet.id, pet.god)
				else
					self:_pay(p, d, { marks = math.round(Config.PETITION_STEP_MARKS * Config.TOWER_MARKS[pet.tower]) },
						ev.role, `petition:{pet.id}:{s.step - 1}`)
				end
				self:_notify(p, "petitionStep", { id = pet.id, step = s.step })
			elseif st.kind == "find" and ev.type == "site" and ev.petition == pet.id then
				self:_notify(p, "petitionStep", { id = pet.id, step = s.step, n = s.n })
			end
		end
	end
end

-- The main entry point. Returns the ids of Omens finished by this event.
function QuestService:record(p: any, ev: { [string]: any }): { string }
	if type(ev) ~= "table" or type(ev.type) ~= "string" then
		return {}
	end
	local q, d = self:state(p)
	if not q then
		return {}
	end
	if ev.mode and not MODES[ev.mode] then
		return {} -- unknown difficulty: ignore rather than guess
	end
	-- Omens count on any difficulty (they're the casual layer). First Blood, the Trial and
	-- Petition challenges need Medium or Hard, so Easy never farms keys or Divine chests.
	local finished = self:_omens(p, d, q, ev)

	if ev.type == "god" then
		local today = Clock.day(self.deps.now())
		if Config.FIRST_BLOOD.modes[ev.mode] and q.firstBlood ~= today then
			q.firstBlood = today
			self:_pay(p, d, { keys = Config.FIRST_BLOOD.keys }, ev.role, "firstBlood")
		end
		local week = Clock.week(self.deps.now())
		local tw = tonumber(ev.trialWeek)
		-- a Trial run that started before Monday's reset still counts for the week it began
		if tw and (tw == week or tw == week - 1) and tw > q.trialWeek and (ev.mode == "medium" or ev.mode == "hard") then
			q.trialWeek = tw
			self:_pay(p, d, Config.TRIAL_PAY, ev.role, "trial:" .. Trials.rule(tw).id)
		end
	end

	self:_petitions(p, d, q, ev)
	return finished
end

-- Free reroll (one a day). Called from a RemoteFunction; key comes from the client, so it
-- is only ever looked up, never trusted.
function QuestService:reroll(p: any, key: any): (boolean, string?)
	if type(key) ~= "string" or #key > 24 then
		return false, "Bad request"
	end
	local q, d = self:state(p)
	if not q then
		return false, "Still loading"
	end
	local ok, err = QuestBoard.reroll(q, d, self.deps.userId(p), key, Clock.day(self.deps.now()))
	if ok then
		if self.deps.commit then
			self.deps.commit(p, "quest:reroll")
		end
		self:_notify(p, "board", self:view(p, true))
	end
	return ok, err
end

-- Can this player tick "Take the Trial" at the gate? (any beaten god; replays allowed,
-- the chest pays once a week)
function QuestService:trial(p: any): ({ [string]: any }?, boolean)
	local q, d = self:state(p)
	if not q or Config.beatenGods(d) == 0 then
		return nil, false
	end
	local week = Clock.week(self.deps.now())
	return Trials.rule(week), q.trialWeek >= week
end

-- At run start: which relics each player bears, and which god the crew's next god floor
-- must be (and its mods). `crew` is a list of players.
function QuestService:runPlan(crew: { any }): { [string]: any }
	local states, bearers = {}, {}
	for _, p in crew do
		local q = self:state(p)
		if q then
			table.insert(states, q.petitions)
			bearers[p] = Petitions.bearing(q.petitions)
		end
	end
	local god, mods, petition = Petitions.call(states)
	return { bearers = bearers, god = god, godMods = mods, oath = petition, sites = 0 }
end

-- On each normal combat floor: does an Omen site spawn here? Updates pity for everyone on
-- a find step. `plan` is the table runPlan returned (it counts sites this run).
function QuestService:floorSite(crew: { any }, plan: { [string]: any }): string?
	local states, qs = {}, {}
	for _, p in crew do
		local q = self:state(p)
		if q then
			table.insert(states, q.petitions)
			table.insert(qs, q)
		end
	end
	local id = Petitions.siteRoll(states, plan.sites or 0, Config, self.deps.rng)
	if id then
		plan.sites = (plan.sites or 0) + 1
	else
		for _, q in qs do
			for _, pet in Petitions.LIST do
				local s = q.petitions[pet.id]
				local st = s and Petitions.step(pet, s)
				if st and st.kind == "find" then
					s.pity += 1
				end
			end
		end
	end
	return id
end

-- What the client is allowed to see.
function QuestService:view(p: any, skipState: boolean?): { [string]: any }?
	local d = self.deps.data(p)
	local q = if skipState then (d and d.Quests) else self:state(p)
	if not q then
		return nil
	end
	local now = self.deps.now()
	local today = Clock.day(now)
	local omens = {}
	for _, e in q.board do
		local o = Config.omen(e.id)
		if o then
			local pay = omenPay(d, e.slot)
			table.insert(omens, {
				key = e.key, id = e.id, slot = e.slot, text = Config.text(o), n = e.n, goal = o.goal,
				done = e.done, yesterday = e.day < today, marks = pay.marks, xp = pay.xp,
			})
		end
	end
	local week = Clock.week(now)
	local rule = Trials.rule(week)
	local petitions = {}
	for _, pet in Petitions.LIST do
		local s = q.petitions[pet.id]
		if s then
			local st = Petitions.step(pet, s)
			table.insert(petitions, {
				id = pet.id, name = pet.name, giver = pet.giver, step = s.step, steps = #pet.steps,
				text = st and st.text or "Complete", n = s.n, goal = st and st.goal or 0,
				title = pet.reward.title, done = st == nil,
			})
		end
	end
	return {
		omens = omens,
		rerollsLeft = if q.rerollDay == today then math.max(0, Config.FREE_REROLLS - q.rerolls) else Config.FREE_REROLLS,
		resetIn = Clock.untilDay(now),
		firstBlood = q.firstBlood == today,
		trial = { id = rule.id, name = rule.name, blurb = rule.blurb, done = q.trialWeek >= week, resetIn = Clock.untilWeek(now) },
		petitions = petitions,
	}
end

return QuestService
