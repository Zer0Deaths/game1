--!strict
-- TutorialConfig: the First Ascent tutorial's data (vault: Ascension/Design/First Ascent
-- Tutorial.md, approved by Jason 17 Dec 2026). No Instances: it's shared so the client can
-- show the same prompt text the server decides on.
--
-- The Threshold is a solo prologue under the Egypt gate. Each step ends when the player
-- DOES the thing (the server sees it in the combat events), never on an "OK" tap.
-- Prompts point at a real HUD button by its key: stick, attack, lock, dodge, skill, ult.
-- Nothing here moves the camera.

local Moves = require(game:GetService("ReplicatedStorage"):WaitForChild("Combat"):WaitForChild("Moves"))

local TutorialConfig = {}

TutorialConfig.VERSION = 1

export type Step = {
	id: string,
	prompt: string,
	sub: string,
	button: string?, -- HUD button to pulse
	funnel: string, -- LogOnboardingFunnelStepEvent name when the step is DONE
}

-- Index 0..10 in the save (Tutorial.step). Text is the mockup's (vault, 27_Tutorial).
TutorialConfig.STEPS = {
	[0] = { id = "role", prompt = "Choose your role", sub = "You can swap any time in the lobby", funnel = "Role picked" },
	[1] = { id = "move", prompt = "Move", sub = "Follow the gold footprints", button = "stick", funnel = "Moved" },
	[2] = { id = "attack", prompt = "Attack", sub = "Tap. Hold for a heavy hit", button = "attack", funnel = "First kills" },
	[3] = { id = "lock", prompt = "Tap NEXT to switch target", sub = "Your hero turns. Your view never does", button = "lock", funnel = "Lock-on" },
	[4] = { id = "dodge", prompt = "Amber means move. DODGE!", sub = "The guard waits for you this once", button = "dodge", funnel = "Dodge" },
	[5] = { id = "trick", prompt = "", sub = "", button = "dodge", funnel = "Role trick" }, -- text per role: TRICKS
	[6] = { id = "skill", prompt = "SKILL hits the whole pack", sub = "The ring shows when it's back", button = "skill", funnel = "Skill" },
	[7] = { id = "ult", prompt = "ULT is ready. Finish him", sub = "Ultimates charge as you fight", button = "ult", funnel = "Ultimate" },
	[8] = { id = "chest", prompt = "Tap to break the seals", sub = "Any seal can raise the rarity", funnel = "First chest" },
	[9] = { id = "equip", prompt = "Equip it", sub = "Or keep it for later", funnel = "Equip" },
	[10] = { id = "climb", prompt = "Your climb starts at floor 1", sub = "Medium is ready. START CLIMB", funnel = "Climb started" },
} :: { [number]: Step }
TutorialConfig.LAST = 10

-- Step 5 is each role's signature trick (Combat Core: parry, reflect, blink + lance, heal).
TutorialConfig.TRICKS = {
	Warrior = { prompt = "DODGE as it lands to PARRY", sub = "Perfect timing staggers him", button = "dodge" },
	Shield = { prompt = "Raise BULWARK as it lands", sub = "A block in time reflects the hit", button = "skill" },
	Mage = { prompt = "BLINK out, then hold ATTACK", sub = "The Lance pierces from range", button = "dodge" },
	Healer = { prompt = "Hit the guard to heal Sefet", sub = "Every hit heals your weakest ally", button = "attack" },
} :: { [string]: { prompt: string, sub: string, button: string } }

-- SKIP TRAINING shows from this step on (after the first kills).
TutorialConfig.SKIP_FROM = 3
TutorialConfig.MOVE_STUDS = 12
TutorialConfig.IDLE_REPEAT = 8 -- seconds idle on a step before the prompt repeats (once)
TutorialConfig.ULT_START = 70 -- the ult meter when the Gate Sentinel appears
TutorialConfig.SKILL_PACK_HITS = 3 -- one skill cast must hit this many of the pack
TutorialConfig.SKILL_FALLBACK_CASTS = 3 -- ...or the skill was used this many times
TutorialConfig.HEALTH_REFILL_AT = 0.25 -- can't die: below this fraction the player refills
TutorialConfig.CHEST = "wayfarer" -- the prologue chest (free; first-chest rule applies)
TutorialConfig.HINT_MAX = 2 -- each in-run hint shows at most this many times ever

-- Funnel numbers for AnalyticsService:LogOnboardingFunnelStepEvent. 1 is the join, then one
-- per step done, then a skip has its own number so it never looks like progress.
TutorialConfig.FUNNEL_JOIN = 1
TutorialConfig.FUNNEL_SKIP = 20
TutorialConfig.FUNNEL_FIRST_RUN_FLOOR_10 = 21

-- First-run hints (shown in real runs, not the prologue). Max HINT_MAX each.
TutorialConfig.HINTS = {
	amber = { text = "Amber means move. DODGE through it.", button = "dodge" },
	skill = { text = "", button = "skill" }, -- pulse only, no text
	blessing = { text = "Blessings last this run only. Pick one." },
	levelUp = { text = "Level up! +1 web point. Spend it in the lobby." },
	god = { text = "Red is a god attack. Watch it, then punish." },
	wipe = { text = "You keep everything you earned." },
	easy = { text = "Easy has fewer, weaker foes. Try it, then climb higher." },
	revive = { text = "A crewmate can revive you." },
	roleTrick = { text = "" }, -- the role's TRICKS line, first run with each role
} :: { [string]: { text: string, button: string? } }
TutorialConfig.AMBER_HITS = 3 -- hit by this many telegraphed attacks in a row
TutorialConfig.SKILL_IDLE = 20 -- skill ready and unused this long
TutorialConfig.WIPE_HINT_MAX_FLOOR = 5

-- Lobby guide on the first return (shown in this order, each once).
TutorialConfig.GUIDES = { "web", "loadout", "climb" }

----------------------------------------------------------------------- the room's foes
-- Tutorial copies of floor 1-5 enemies: same looks (Astra's models), scripted behaviour,
-- soft numbers. `model` names the Codex build's bestiary entry Astra should dress them in.

local ROWS = {
	{ id = "T_ScarabNip", name = "Nip", role = "Enemy", button = "enemy", duration = 1.6, cancelFrom = 1.6, telegraph = true, fx = "enemy.swing",
		hits = { { at = 0.8, shape = { kind = "arc", radius = 4, angle = 90 }, damage = 8, stagger = 0 } } },
	{ id = "T_JackalPounce", name = "Pounce", role = "Enemy", button = "enemy", duration = 1.8, cancelFrom = 1.8, telegraph = true, fx = "enemy.swing",
		hits = { { at = 0.9, shape = { kind = "arc", radius = 5, angle = 90 }, damage = 14, stagger = 0 } } },
	-- the Tomb Guard's slam: amber ring for 1.3 s, like the sandbox Tomb Brute
	{ id = "T_GuardSlam", name = "Slam", role = "Enemy", button = "enemy", duration = 2.6, cancelFrom = 2.6, telegraph = true, fx = "enemy.slam",
		hits = { { at = 1.3, shape = { kind = "circle", radius = 8 }, center = "self", damage = 30, stagger = 0, knockback = 6, heavy = true } } },
	-- the held slam: the ring was already up while the guard waited, so after DODGE it lands
	-- inside the dodge's invulnerable time (every role's dodge is at least 0.25 s)
	{ id = "T_GuardSlamHeld", name = "Slam", role = "Enemy", button = "enemy", duration = 1.4, cancelFrom = 1.4, telegraph = true, fx = "enemy.slam",
		hits = { { at = 0.1, shape = { kind = "circle", radius = 8 }, center = "self", damage = 30, stagger = 0, knockback = 6, heavy = true } } },
	{ id = "T_SentinelSlam", name = "Gate Slam", role = "Enemy", button = "enemy", duration = 2.8, cancelFrom = 2.8, telegraph = true, fx = "enemy.slam",
		hits = { { at = 1.3, shape = { kind = "circle", radius = 10 }, center = "self", damage = 40, stagger = 0, knockback = 8, heavy = true } } },
	{ id = "T_SentinelSweep", name = "Gate Sweep", role = "Enemy", button = "enemy", duration = 2.2, cancelFrom = 2.2, telegraph = true, fx = "enemy.swing",
		hits = { { at = 1.0, shape = { kind = "arc", radius = 11, angle = 160 }, damage = 30, stagger = 0, knockback = 5 } } },
}
Moves.register(ROWS :: any)

TutorialConfig.FOES = {
	Scarab = { name = "Scarab", model = "Scarab", maxHp = 45, radius = 1.2, speed = 11, range = 3, moves = { "T_ScarabNip" }, rest = 1.4, firstDelay = 2.5 },
	Jackal = { name = "Jackal", model = "Jackal Sentinel", maxHp = 110, radius = 1.6, speed = 12, range = 3.5, moves = { "T_JackalPounce" }, rest = 1.6, firstDelay = 3 },
	Guard = { name = "Tomb Guard", model = "Tomb Guard", maxHp = 420, armor = 0.05, radius = 2.8, speed = 8, range = 4.5, moves = { "T_GuardSlam" }, rest = 1.6, firstDelay = 0.5 },
	Sentinel = { name = "Gate Sentinel", model = "Gate Sentinel", maxHp = 900, armor = 0.1, radius = 3.4, speed = 8, range = 6, moves = { "T_SentinelSlam", "T_SentinelSweep" }, rest = 1.4, firstDelay = 2 },
	-- Healer's wounded ally (step 5): on the crew team, can't be targeted by foes
	Sefet = { name = "Sefet, temple guard", model = "Temple guard", maxHp = 300, startFraction = 0.3 },
}

-- Where things stand, relative to the room's origin (Astra builds the room; pass a
-- different table to ThresholdDirector to move them). Three sections along -Z.
TutorialConfig.POINTS = {
	start = Vector3.new(0, 0, 0), -- role statues; the player spawns here
	door1 = Vector3.new(0, 0, -14), -- end of the gold footprints
	hall = Vector3.new(0, 0, -30), -- scarabs and the jackal
	jackal = Vector3.new(6, 0, -44),
	court = Vector3.new(0, 0, -70), -- Tomb Guard
	sefet = Vector3.new(-8, 0, -64),
	pack = Vector3.new(0, 0, -96),
	gate = Vector3.new(0, 0, -122), -- Gate Sentinel, then the chest plinth and the Egypt gate
}

return TutorialConfig
