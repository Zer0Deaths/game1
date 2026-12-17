--!strict
-- Petitions: the real side quests. Each god has one 3-step questline, unlocked the first
-- time you beat that god. Nothing happens in a menu: every step is done inside a normal
-- climb from floor 1.
--   1 find      an Omen site appears on a normal combat floor (rare, with pity); touch it
--   2 carry     you start each run bearing the god's relic; clear floors without falling
--   3 challenge the relic CALLS its god: your next god floor is that god, empowered
-- Finishing pays a title and a weapon engraving that can never be bought, the god's Relic,
-- 2 Gilded keys and big Marks and XP. One time each. Every new tower adds three.
--
-- Pure rules on the saved state (d.Quests.petitions[id] = { step, n, pity }). QuestService
-- calls these and pays out; the combat server only reports events and spawns what it's told.

local Petitions = {}

export type Step = {
	kind: string, -- "find" | "carry" | "challenge"
	text: string,
	goal: number,
	site: string?, -- find: what the Omen site is called (Astra builds one model per site)
	item: string?, -- carry: the relic the bearer holds
	test: ((ev: any) -> boolean)?, -- carry/challenge: extra conditions on the event
	mods: { [string]: number }?, -- challenge: how the called god is empowered
}

export type Petition = {
	id: string,
	god: string, -- boss name the combat server reports in god events
	key: string, -- save field that says the god was beaten (Tide/Shadow/Sun, live build)
	tower: string,
	name: string,
	giver: string,
	steps: { Step },
	reward: { [string]: any },
}

Petitions.LIST = {
	{
		id = "sobek", god = "Sobek", key = "Tide", tower = "egypt",
		name = "The Drowned Oath", giver = "The Ferryman",
		steps = {
			{ kind = "find", site = "Drowned Shrine", goal = 1,
				text = "Find the Drowned Shrine on a combat floor" },
			{ kind = "carry", item = "Oath-stone", goal = 3,
				text = "Carry the Oath-stone through 3 floors without its bearer falling" },
			{ kind = "challenge", goal = 1, mods = { bossHealth = 1.3, enrageAt = 0.5 },
				text = "Face Sobek Oathbound: 30% more health, enraged from half health" },
		},
		reward = { title = "Oathkeeper of the Nile", cosmetic = "engrave:drowned-oath" },
	},
	{
		id = "anubis", god = "Anubis", key = "Shadow", tower = "egypt",
		name = "The Unweighed Heart", giver = "The Scribe",
		steps = {
			{ kind = "find", site = "Heart Scarab", goal = 3,
				text = "Recover 3 Heart Scarabs from combat floors (one per run)" },
			{ kind = "carry", item = "Feather of Truth", goal = 2,
				test = function(ev) return ev.elite == true end,
				text = "Carry the Feather of Truth through 2 Elite floors without its bearer falling" },
			{ kind = "challenge", goal = 1, mods = { bossHealth = 1.2 },
				test = function(ev) return (ev.falls or 0) == 0 end,
				text = "Face Anubis with the Feather: nobody in the crew may fall" },
		},
		reward = { title = "Weigher of Hearts", cosmetic = "engrave:unweighed-heart" },
	},
	{
		id = "ra", god = "Ra", key = "Sun", tower = "egypt",
		name = "The Last Dawn", giver = "The Sun Priestess",
		steps = {
			{ kind = "find", site = "Sun Brazier", goal = 3,
				text = "Light 3 Sun Braziers on combat floors (one per run)" },
			{ kind = "carry", item = "Sun-Disc", goal = 4,
				text = "Carry the Sun-Disc through 4 floors without its bearer falling" },
			{ kind = "challenge", goal = 1, mods = { bossHealth = 1.25, bossDamage = 1.15 },
				test = function(ev) return ev.mode == "hard" or (ev.curse or 0) >= 1 end,
				text = "Face Ra at dawn: on Hard or at Curse 1 or higher" },
		},
		reward = { title = "Bringer of the Last Dawn", cosmetic = "engrave:last-dawn" },
	},
} :: { Petition }

function Petitions.get(id: string): Petition?
	for _, p in Petitions.LIST do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- Petitions open the first time their god is beaten.
function Petitions.unlocked(p: Petition, d: any): boolean
	return (tonumber(d[p.key]) or 0) > 0
end

-- The step a state is on, or nil when finished.
function Petitions.step(p: Petition, s: any): Step?
	return p.steps[s and s.step or 1]
end

-- Which relic, if any, this player starts a run bearing.
function Petitions.bearing(states: { [string]: any }): { string }
	local out = {}
	for _, p in Petitions.LIST do
		local st = Petitions.step(p, states[p.id])
		if st and st.kind == "carry" and states[p.id] then
			table.insert(out, p.id)
		end
	end
	return out
end

-- The god a crew's next god floor must be, and how it's empowered, when someone in the
-- crew is on a challenge step. The oldest Petition in the list wins if several are active.
-- `crewStates` is a list of each member's petitions table.
function Petitions.call(crewStates: { { [string]: any } }): (string?, { [string]: number }?, string?)
	for _, p in Petitions.LIST do
		for _, states in crewStates do
			local st = Petitions.step(p, states[p.id])
			if st and st.kind == "challenge" and states[p.id] then
				return p.god, st.mods, p.id
			end
		end
	end
	return nil
end

-- Should this combat floor hold an Omen site? Only normal combat floors count (not Elite,
-- Shrine or god floors), at most SITES_PER_RUN a run. Every crew member on a find step
-- raises the pity counter; the 5th eligible floor without a site always gets one.
-- Returns the petition id whose site spawns, or nil.
function Petitions.siteRoll(crewStates: { { [string]: any } }, sitesThisRun: number, cfg: any, rng: () -> number): string?
	if sitesThisRun >= cfg.SITES_PER_RUN then
		return nil
	end
	local best: string?, pity = nil, -1
	for _, p in Petitions.LIST do
		for _, states in crewStates do
			local s = states[p.id]
			local st = Petitions.step(p, s)
			if s and st and st.kind == "find" and (s.pity or 0) > pity then
				best, pity = p.id, s.pity or 0
			end
		end
	end
	if not best then
		return nil
	end
	if pity + 1 >= cfg.SITE_PITY or rng() < cfg.SITE_CHANCE then
		return best
	end
	return nil
end

return Petitions
