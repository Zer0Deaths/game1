--!strict
-- Moves: data for every player and enemy move. ASCENSION COMBAT CORE.
--
-- Source: "Role move sets and VFX tiers" (https://claude.ai/artifact/PByF7bM6zMMUqo72mheXLj),
-- launch scope: Attack, Dodge, Skill 1 and Ultimate 1 per role (16 moves), plus the
-- enemies the sandbox needs. Skills 2-3 and Ultimate 2 slot in as more rows here.
--
-- Timeline of a move, all relative to its start (server time):
--   0 ........ windup ........ hits[i].at ........ duration
--   you're committed until `cancelFrom`; Dodge can cancel after it (not before).
--   i-frames, if any, run from iframes[1] to iframes[2].
-- Damage numbers are BASE points, multiplied by the attacker's Power (Stats.luau).
-- Every damage number here is a starting value (tune) until roadmap item 4 (gear stats)
-- balances them against real fights.
--
-- `fx` names the VFX hook the client plays (CombatFx.register). Astra replaces the
-- placeholder hooks with the real effects without touching any of this.

local Moves = {}

export type Hit = {
	at: number,
	shape: any, -- Hitbox.Shape
	damage: number,
	stagger: number,
	knockback: number?,
	launch: number?,
	center: ("self" | "target" | "aim")?,
	projectile: number?, -- speed in studs/s: the hit lands on arrival (homing on lock)
	maxTargets: number?,
	heavy: boolean?, -- heavier hit-stop on the client
	offset: { number }?, -- enemies: { right, forward } studs from the centre, in the facing frame
	jumpable: boolean?, -- enemies: a player in the air takes no damage (Tail Sweep)
	onLand: string?, -- enemies: the boss brain's onLand runs when this hit lands ("mud", "grab")
}

export type Move = {
	id: string,
	name: string,
	role: string,
	button: "attack" | "heavy" | "dodge" | "skill" | "ult" | "enemy",
	duration: number,
	cancelFrom: number,
	cooldown: number?,
	ult: boolean?,
	hits: { Hit },
	iframes: { number }?,
	motion: { kind: string, distance: number, at: number, time: number }?,
	special: string?,
	snap: boolean?, -- turn to the lock target at start
	slow: number?, -- WalkSpeed multiplier while the move runs
	rankable: boolean?,
	fx: string,
	telegraph: boolean?, -- enemies: clients draw the warning shape
	boss: string?, -- boss rows: which boss owns the row (Bosses/*.luau registers them)
	label: string?, -- boss rows: the one-line callout the HUD shows with the telegraph
}

local DEFS: { Move } = {
	---------------------------------------------------------------- WARRIOR: the executioner
	{ id = "W_Light1", name = "Cut", role = "Warrior", button = "attack", duration = 0.36, cancelFrom = 0.2, snap = true, rankable = true, fx = "warrior.crescent",
		hits = { { at = 0.14, shape = { kind = "arc", radius = 6.5, angle = 110 }, damage = 30, stagger = 6 } } },
	{ id = "W_Light2", name = "Return cut", role = "Warrior", button = "attack", duration = 0.36, cancelFrom = 0.2, snap = true, rankable = true, fx = "warrior.crescent",
		hits = { { at = 0.14, shape = { kind = "arc", radius = 6.5, angle = 110 }, damage = 32, stagger = 6 } } },
	{ id = "W_Light3", name = "Wide cleave", role = "Warrior", button = "attack", duration = 0.58, cancelFrom = 0.3, snap = true, rankable = true, fx = "warrior.crescent_wide",
		hits = { { at = 0.22, shape = { kind = "arc", radius = 7, angle = 200 }, damage = 48, stagger = 12, knockback = 4 } } },
	{ id = "W_Heavy", name = "Overhead", role = "Warrior", button = "heavy", duration = 0.98, cancelFrom = 0.6, snap = true, rankable = true, fx = "warrior.overhead",
		hits = { { at = 0.52, shape = { kind = "arc", radius = 8, angle = 80 }, damage = 95, stagger = 25, heavy = true } } },
	{ id = "W_Dodge", name = "Dash Step", role = "Warrior", button = "dodge", duration = 0.3, cancelFrom = 0.3, iframes = { 0, 0.32 }, rankable = true, fx = "warrior.dash",
		motion = { kind = "dash", distance = 9, at = 0, time = 0.2 }, special = "parry", hits = {} },
	{ id = "W_Lunge", name = "Lunge Cleave", role = "Warrior", button = "skill", duration = 0.62, cancelFrom = 0.45, cooldown = 7, snap = true, rankable = true, fx = "warrior.lunge",
		motion = { kind = "lunge", distance = 20, at = 0, time = 0.22 },
		hits = { { at = 0.3, shape = { kind = "arc", radius = 8, angle = 180 }, damage = 70, stagger = 15, heavy = true } } },
	{ id = "W_Warpath", name = "Warpath", role = "Warrior", button = "ult", ult = true, duration = 0.4, cancelFrom = 0.4, iframes = { 0, 0.4 }, rankable = true, fx = "warrior.warpath",
		special = "warpath", hits = {} },

	---------------------------------------------------------------- MAGE: the artillery
	{ id = "M_Bolt", name = "Arcane Bolt", role = "Mage", button = "attack", duration = 0.34, cancelFrom = 0.16, snap = true, rankable = true, fx = "mage.bolt",
		hits = { { at = 0.1, shape = { kind = "line", length = 60, width = 3 }, damage = 23, stagger = 3, projectile = 120, maxTargets = 1 } } },
	{ id = "M_Lance", name = "Lance", role = "Mage", button = "heavy", duration = 0.55, cancelFrom = 0.35, snap = true, rankable = true, fx = "mage.lance",
		hits = { { at = 0.12, shape = { kind = "line", length = 45, width = 3 }, damage = 90, stagger = 18, heavy = true } } },
	{ id = "M_Blink", name = "Blink", role = "Mage", button = "dodge", duration = 0.25, cancelFrom = 0.25, iframes = { 0, 0.3 }, rankable = true, fx = "mage.blink",
		motion = { kind = "blink", distance = 10, at = 0.05, time = 0 }, hits = {} },
	{ id = "M_GlyphOrb", name = "Glyph Orb", role = "Mage", button = "skill", duration = 0.45, cancelFrom = 0.3, cooldown = 8, snap = true, rankable = true, fx = "mage.glyph_orb",
		-- cast at 0.25, 0.75 s flight: lands at 1.0 where the target WAS at cast (dodgeable)
		hits = { { at = 1.0, shape = { kind = "circle", radius = 8 }, center = "aim", damage = 120, stagger = 20, launch = 2, heavy = true } } },
	{ id = "M_Pillar", name = "Pillar of the Gods", role = "Mage", button = "ult", ult = true, duration = 0.6, cancelFrom = 0.6, snap = true, rankable = true, fx = "mage.pillar",
		special = "pillar", hits = {} }, -- 0.5 s sky glyph, then a 3 s beam that follows the lock

	---------------------------------------------------------------- SHIELD: the wall
	{ id = "S_Bash", name = "Shield Bash", role = "Shield", button = "attack", duration = 0.46, cancelFrom = 0.28, snap = true, rankable = true, fx = "shield.bash",
		hits = { { at = 0.17, shape = { kind = "arc", radius = 6, angle = 90 }, damage = 26, stagger = 10, knockback = 8 } } },
	{ id = "S_Charge", name = "Shoulder Charge", role = "Shield", button = "heavy", duration = 0.7, cancelFrom = 0.5, snap = true, rankable = true, fx = "shield.charge",
		motion = { kind = "charge", distance = 12, at = 0, time = 0.4 },
		hits = { { at = 0.35, shape = { kind = "arc", radius = 5, angle = 120 }, damage = 40, stagger = 20, knockback = 10, heavy = true } } },
	{ id = "S_Brace", name = "Brace Step", role = "Shield", button = "dodge", duration = 0.25, cancelFrom = 0.25, iframes = { 0, 0.25 }, rankable = true, fx = "shield.brace",
		motion = { kind = "dash", distance = 6, at = 0, time = 0.15 }, special = "brace", hits = {} },
	{ id = "S_Bulwark", name = "Bulwark", role = "Shield", button = "skill", duration = 0.25, cancelFrom = 0.25, cooldown = 3, rankable = true, fx = "shield.bulwark",
		special = "bulwark", slow = 0.45, hits = {} }, -- hold to keep it raised (max 6 s); cooldown starts on release
	{ id = "S_Aegis", name = "Aegis", role = "Shield", button = "ult", ult = true, duration = 0.5, cancelFrom = 0.5, iframes = { 0, 0.5 }, rankable = true, fx = "shield.aegis",
		special = "aegis", hits = {} },

	---------------------------------------------------------------- HEALER: the reaper who gives life
	{ id = "H_Staff1", name = "Staff Strike", role = "Healer", button = "attack", duration = 0.36, cancelFrom = 0.2, snap = true, rankable = true, fx = "healer.strike",
		hits = { { at = 0.13, shape = { kind = "arc", radius = 6, angle = 100 }, damage = 22, stagger = 5 } } },
	{ id = "H_Staff2", name = "Staff Strike", role = "Healer", button = "attack", duration = 0.36, cancelFrom = 0.2, snap = true, rankable = true, fx = "healer.strike",
		hits = { { at = 0.13, shape = { kind = "arc", radius = 6, angle = 100 }, damage = 22, stagger = 5 } } },
	{ id = "H_Staff3", name = "Rising Strike", role = "Healer", button = "attack", duration = 0.5, cancelFrom = 0.3, snap = true, rankable = true, fx = "healer.strike_rise",
		hits = { { at = 0.2, shape = { kind = "arc", radius = 6.5, angle = 140 }, damage = 32, stagger = 9 } } },
	{ id = "H_Siphon", name = "Siphon", role = "Healer", button = "heavy", duration = 0.2, cancelFrom = 0.2, snap = true, rankable = true, fx = "healer.siphon",
		special = "siphon", slow = 0.5, hits = {} }, -- a channel while held, up to 3 s
	{ id = "H_Step", name = "Spirit Step", role = "Healer", button = "dodge", duration = 0.28, cancelFrom = 0.28, iframes = { 0, 0.32 }, rankable = true, fx = "healer.step",
		motion = { kind = "dash", distance = 9, at = 0, time = 0.2 }, hits = {} },
	{ id = "H_Ankh", name = "Ankh Throw", role = "Healer", button = "skill", duration = 0.4, cancelFrom = 0.3, cooldown = 9, snap = true, rankable = true, fx = "healer.ankh",
		special = "ankh",
		hits = { { at = 0.35, shape = { kind = "line", length = 22, width = 4 }, damage = 55, stagger = 8, maxTargets = 4 } } },
	{ id = "H_Sanctuary", name = "Sanctuary", role = "Healer", button = "ult", ult = true, duration = 0.5, cancelFrom = 0.5, iframes = { 0, 0.5 }, rankable = true, fx = "healer.sanctuary",
		special = "sanctuary", hits = {} },

	---------------------------------------------------------------- ENEMIES (sandbox)
	{ id = "E_HuskSwing", name = "Claw", role = "Enemy", button = "enemy", duration = 1.7, cancelFrom = 1.7, telegraph = true, fx = "enemy.swing",
		hits = { { at = 0.8, shape = { kind = "arc", radius = 5.5, angle = 100 }, damage = 70, stagger = 0 } } },
	{ id = "E_BruteSlam", name = "Slam", role = "Enemy", button = "enemy", duration = 2.9, cancelFrom = 2.9, telegraph = true, fx = "enemy.slam",
		hits = { { at = 1.3, shape = { kind = "circle", radius = 9 }, center = "self", damage = 140, stagger = 0, knockback = 10, heavy = true } } },
	{ id = "E_BruteSweep", name = "Sweep", role = "Enemy", button = "enemy", duration = 2.2, cancelFrom = 2.2, telegraph = true, fx = "enemy.swing",
		hits = { { at = 1.0, shape = { kind = "arc", radius = 10, angle = 160 }, damage = 95, stagger = 0, knockback = 6 } } },
}

Moves.byId = {} :: { [string]: Move }
for _, m in DEFS do
	assert(Moves.byId[m.id] == nil, "duplicate move " .. m.id)
	Moves.byId[m.id] = m
end

-- Boss modules (shared/Combat/Bosses/*.luau) add their attack rows here, so CombatService
-- runs a boss attack exactly like any other move: same telegraph, grace, dodge, block.
function Moves.register(defs: { Move })
	for _, m in defs do
		local old = Moves.byId[m.id]
		assert(old == nil or old == m, "duplicate move " .. m.id)
		Moves.byId[m.id] = m
	end
end

export type Kit = {
	combo: { string },
	comboWindow: number, -- next press within this long after a combo hit's end continues it
	heavy: string,
	holdTime: number, -- hold Attack this long for the heavy
	heavyIsChannel: boolean, -- Healer Siphon: runs while held
	dodge: string,
	skill: string,
	skillIsHold: boolean, -- Shield Bulwark: raised while held
	ult: string,
	mainStat: string, -- what the affinity bonus raises (Stats.luau)
}

Moves.kits = {
	Warrior = { combo = { "W_Light1", "W_Light2", "W_Light3" }, comboWindow = 0.6, heavy = "W_Heavy", holdTime = 0.42, heavyIsChannel = false,
		dodge = "W_Dodge", skill = "W_Lunge", skillIsHold = false, ult = "W_Warpath", mainStat = "power" },
	Mage = { combo = { "M_Bolt" }, comboWindow = 0.6, heavy = "M_Lance", holdTime = 0.8, heavyIsChannel = false,
		dodge = "M_Blink", skill = "M_GlyphOrb", skillIsHold = false, ult = "M_Pillar", mainStat = "power" },
	Shield = { combo = { "S_Bash" }, comboWindow = 0.6, heavy = "S_Charge", holdTime = 0.42, heavyIsChannel = false,
		dodge = "S_Brace", skill = "S_Bulwark", skillIsHold = true, ult = "S_Aegis", mainStat = "armor" },
	Healer = { combo = { "H_Staff1", "H_Staff2", "H_Staff3" }, comboWindow = 0.6, heavy = "H_Siphon", holdTime = 0.42, heavyIsChannel = true,
		dodge = "H_Step", skill = "H_Ankh", skillIsHold = false, ult = "H_Sanctuary", mainStat = "healPower" },
} :: { [string]: Kit }

Moves.ROLES = { "Warrior", "Mage", "Shield", "Healer" }

-- Specials' own numbers (used by server/Combat/Kits.luau).
Moves.special = {
	warpath = { time = 8, damage = 1.3, speed = 1 / 0.75, reach = 2 },
	pillar = { delay = 0.5, time = 3, tick = 0.25, radius = 3, follow = 10, damage = 40, stagger = 4 },
	bulwark = { maxHold = 6 },
	aegis = { time = 6, radius = 14, taunt = 40, reduce = 0.5, shatter = 150, shatterStagger = 30 },
	siphon = { range = 30, tick = 0.25, damage = 16, stagger = 2, maxTime = 3 },
	ankh = { returnAt = 0.8, healFraction = 0.3, healRadius = 12, reviveLane = 4 },
	sanctuary = { time = 8, radius = 14, tick = 0.5, damage = 20, crewHeal = 0.08 },
}

return Moves
