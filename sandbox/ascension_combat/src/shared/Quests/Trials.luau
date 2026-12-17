--!strict
-- Trials: the Weekly Trial rule. One rule for every player each week (so crews and
-- Discord talk about the same thing). It follows Jason's "every run starts at floor 1"
-- rule: there is no boss-only mode. A crew ticks "Take the Trial" at the gate, the rule
-- applies to the WHOLE run, and the first god they beat on Medium or Hard with it on pays
-- one Divine chest, once per week.
--
-- `mods` are numbers the combat server reads. Astra wires each one (see docs/QUESTS.md).
-- Readability rule from the vault: no rule may shorten a telegraph below 0.6 s or hide one.

local Trials = {}

export type Rule = {
	id: string,
	name: string,
	blurb: string,
	mods: { [string]: number },
}

Trials.RULES = {
	{ id = "glass", name = "Glass Gods", blurb = "Gods hit 50% harder but take 30% more damage.",
		mods = { bossDamage = 1.5, bossTaken = 1.3 } },
	{ id = "swift", name = "Swift Judgement", blurb = "Everything attacks 25% faster. Telegraphs never drop under 0.6 s.",
		mods = { enemySpeed = 1.25, minTelegraph = 0.6 } },
	{ id = "iron", name = "Iron Pact", blurb = "No revives. Your crew deals 25% more damage.",
		mods = { revives = 0, crewDamage = 1.25 } },
	{ id = "sun", name = "Sun Tax", blurb = "Skills cool down 30% slower, ultimates charge 50% faster.",
		mods = { cooldown = 1.3, ultCharge = 1.5 } },
	{ id = "horde", name = "The Horde", blurb = "Every floor brings a second wave. Gods summon guards at each phase.",
		mods = { extraWave = 1, phaseAdds = 2 } },
	{ id = "blood", name = "Blood Price", blurb = "Healing is halved. Every kill heals the killer 2% of max HP.",
		mods = { healing = 0.5, killHeal = 0.02 } },
} :: { Rule }

-- The same rule for everyone in a given week, and never the same rule two weeks running.
function Trials.rule(week: number): Rule
	local n = #Trials.RULES
	-- a fixed shuffle: step through the list by a stride that is coprime with its length
	local stride = 5
	local i = (week * stride) % n + 1
	return Trials.RULES[i]
end

function Trials.byId(id: string): Rule?
	for _, r in Trials.RULES do
		if r.id == id then
			return r
		end
	end
	return nil
end

return Trials
