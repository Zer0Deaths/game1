--!strict
-- Sobek, the crocodile god: floor 10 of the Egyptian tower. ASCENSION, roadmap item 2.
--
-- Every number for the fight lives here: his attack rows (registered into Moves, so
-- CombatService runs them like any move: telegraph, defender grace, dodge, parry,
-- block), the phase decks, the crew scaling and the finale. The director that plays
-- them is server/Combat/Bosses/SobekBrain.luau. The design and the reasoning are in
-- docs/SOBEK.md; tests are tests/sobek.test.luau, and tests/sobek.sim.luau plays
-- whole fights with bot crews to check the "beatable in 3 to 5 tries" target.
--
-- Rules every attack follows (GDD "Rules for every boss" and the move sets doc):
--   * the telegraph (time from the red warning to the first hit) is 0.85 to 1.0 s;
--   * nothing one-shots: the biggest hit is 17% of a Warrior's health;
--   * every attack ends in a recovery window ("open"), where stagger fills 4x faster;
--   * red is for these warnings only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Combat")
local Moves = require(Shared:WaitForChild("Moves")) :: any

local Sobek = {}

Sobek.NAME = "Sobek"
Sobek.TITLE = "Sobek, Lord of the Flood"

-------------------------------------------------------------------------------- attacks
-- `reach`: how close he walks before starting it. `near`/`far`: which range bands
-- may draw it (far = target more than Sobek.FAR studs away). `open`: extra punish
-- time after the move's own recovery.

local ROWS = {
	{ id = "SOB_TailSweep", name = "Tail Sweep", label = "TAIL SWEEP  /  jump or dodge", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.3, cancelFrom = 2.3, telegraph = true, fx = "sobek.tail_sweep",
		hits = { { at = 0.9, shape = { kind = "circle", radius = 14 }, center = "self", damage = 95, stagger = 0, knockback = 9, jumpable = true, heavy = true } } },
	{ id = "SOB_TailSweep2", name = "Twin Sweep", label = "TWIN SWEEP  /  two rings", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 3.0, cancelFrom = 3.0, telegraph = true, fx = "sobek.tail_sweep2",
		hits = {
			{ at = 0.9, shape = { kind = "circle", radius = 13 }, center = "self", damage = 80, stagger = 0, knockback = 6, jumpable = true },
			{ at = 1.75, shape = { kind = "circle", radius = 17 }, center = "self", damage = 80, stagger = 0, knockback = 9, jumpable = true, heavy = true },
		} },
	{ id = "SOB_JawLunge", name = "Jaw Lunge", label = "JAW LUNGE  /  step aside", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.5, cancelFrom = 2.5, telegraph = true, fx = "sobek.jaw_lunge",
		hits = { { at = 0.85, shape = { kind = "line", length = 26, width = 7 }, damage = 135, stagger = 0, knockback = 6, heavy = true } } },
	{ id = "SOB_MudSpit", name = "Mud Spit", label = "MUD SPIT  /  it slows", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.1, cancelFrom = 2.1, telegraph = true, fx = "sobek.mud_spit",
		hits = {
			{ at = 1.0, shape = { kind = "circle", radius = 6 }, center = "aim", damage = 55, stagger = 0, onLand = "mud" },
			{ at = 1.0, shape = { kind = "circle", radius = 6 }, center = "aim", offset = { -8, -2 }, damage = 55, stagger = 0, onLand = "mud" },
			{ at = 1.0, shape = { kind = "circle", radius = 6 }, center = "aim", offset = { 8, -2 }, damage = 55, stagger = 0, onLand = "mud" },
		} },
	-- in a crew, Mud Spit also lobs one glob at every other player (in flight: lands on its own)
	{ id = "SOB_MudGlob", name = "Mud Glob", label = "MUD", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 0.05, cancelFrom = 0.05, telegraph = true, fx = "sobek.mud_glob",
		hits = { { at = 1.0, shape = { kind = "circle", radius = 5 }, center = "aim", damage = 55, stagger = 0, onLand = "mud" } } },
	-- Submerge has no hits: the brain makes him untargetable and swims him toward the
	-- target, dropping ripples, then starts Ambush where he stops.
	{ id = "SOB_Submerge", name = "Submerge", label = "HE DIVES  /  watch the ripples", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 0.5, cancelFrom = 0.5, telegraph = true, fx = "sobek.submerge", hits = {} },
	{ id = "SOB_Ambush", name = "Ambush", label = "AMBUSH  /  get out of the ring", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 3.3, cancelFrom = 3.3, telegraph = true, fx = "sobek.ambush",
		hits = { { at = 0.9, shape = { kind = "circle", radius = 9 }, center = "self", damage = 150, stagger = 0, launch = 18, heavy = true } } },
	{ id = "SOB_DeathRoll", name = "Death Roll", label = "DEATH ROLL  /  dodge or Shield", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.4, cancelFrom = 2.4, telegraph = true, fx = "sobek.death_roll",
		hits = { { at = 1.0, shape = { kind = "line", length = 20, width = 6 }, damage = 60, stagger = 0, onLand = "grab", heavy = true } } },
	-- MOVING HIM ROUND THE COURT (Jason, 16 Dec: "he doesn't just stay in one area").
	-- River Charge: a long lane across the court, then he is at the far end of it.
	{ id = "SOB_Charge", name = "River Charge", label = "RIVER CHARGE  /  get out of the lane", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.6, cancelFrom = 2.6, telegraph = true, fx = "sobek.charge",
		hits = { { at = 1.0, shape = { kind = "line", length = 44, width = 8 }, damage = 110, stagger = 0, knockback = 10, heavy = true } } },
	-- Pool Dive: he leaps into the nearest pool and erupts from a DIFFERENT one (no hits here;
	-- the brain moves him and starts SOB_Erupt at the exit pool).
	{ id = "SOB_PoolDive", name = "Pool Dive", label = "POOL DIVE  /  watch the other pools", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 0.6, cancelFrom = 0.6, telegraph = true, fx = "sobek.pool_dive", hits = {} },
	{ id = "SOB_Erupt", name = "Eruption", label = "ERUPTION  /  clear the pool", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.4, cancelFrom = 2.4, telegraph = true, fx = "sobek.erupt",
		hits = { { at = 1.0, shape = { kind = "circle", radius = 10 }, center = "self", damage = 85, stagger = 0, launch = 12, heavy = true } } },
	-- phase change: he rears up and roars while the water rises (no damage)
	{ id = "SOB_Roar", name = "Roar of the Flood", label = "THE FLOOD RISES", role = "Enemy", button = "enemy", boss = "Sobek",
		duration = 2.2, cancelFrom = 2.2, telegraph = false, fx = "sobek.roar", hits = {} },
}
Moves.register(ROWS :: any)
Sobek.ROWS = ROWS

Sobek.ATTACKS = {
	SOB_TailSweep = { reach = 11, near = true, far = false, open = 0.5 },
	SOB_TailSweep2 = { reach = 12, near = true, far = false, open = 0.4 },
	SOB_JawLunge = { reach = 24, near = true, far = true, open = 0.6, lunge = 22 },
	SOB_MudSpit = { reach = 45, near = false, far = true, open = 0.4 },
	SOB_Submerge = { reach = 999, near = true, far = true, open = 0 },
	SOB_DeathRoll = { reach = 16, near = true, far = false, open = 0.6 },
	SOB_Charge = { reach = 40, near = true, far = true, open = 2.5, distance = 38 }, -- skids to a halt: melee catches up
	SOB_PoolDive = { reach = 999, near = true, far = true, open = 0 },
}
Sobek.FAR = 17 -- studs: beyond this the target is "far"

-------------------------------------------------------------------------------- phases
-- Each phase is a deck: shuffled, drawn one card per attack, refilled when empty.
-- A card that doesn't fit the range band is skipped for the next one that does, and
-- the same attack never comes three times running.

Sobek.PHASES = {
	{ name = "The Lurker", from = 1.0, pace = 1.0, flood = false,
		deck = { "SOB_TailSweep", "SOB_TailSweep", "SOB_JawLunge", "SOB_JawLunge", "SOB_MudSpit", "SOB_MudSpit", "SOB_Charge", "SOB_PoolDive" } },
	{ name = "The Flood", from = 0.6, pace = 0.9, flood = true,
		deck = { "SOB_TailSweep", "SOB_TailSweep", "SOB_JawLunge", "SOB_JawLunge", "SOB_MudSpit", "SOB_Submerge", "SOB_Charge", "SOB_PoolDive" } },
	{ name = "The Death Roll", from = 0.25, pace = 0.8, flood = true,
		deck = { "SOB_TailSweep2", "SOB_TailSweep2", "SOB_JawLunge", "SOB_MudSpit", "SOB_Submerge", "SOB_DeathRoll", "SOB_DeathRoll", "SOB_Charge", "SOB_PoolDive" } },
}

-------------------------------------------------------------------------------- scaling
-- The GDD's starting curve was health 40% solo, 65% for 2, 85% for 3, 100% for 4 with
-- nothing else scaled. The fight simulation (tests/sobek.sim.luau) showed crews then won
-- every first try even when nobody dodged: they revive each other, the Healer heals
-- them, and four players fill a stagger bar four times as fast. So a crew also gets a
-- harder-hitting, faster Sobek (power, rest), a bigger stagger bar (poise), a Death
-- Roll that takes more crew damage to break, mud globs at every player, and a Sobek
-- who goes for whoever is reviving. Solo health is 32% of the 4-player health.

Sobek.BASE_HP = 60000
Sobek.CREW = {
	{ hp = 0.32, power = 1.0, poise = 100, rest = 1.0, breakDamage = 260 },
	{ hp = 0.95, power = 1.3, poise = 190, rest = 0.7, breakDamage = 320 },
	{ hp = 1.30, power = 1.55, poise = 290, rest = 0.55, breakDamage = 380 },
	{ hp = 1.65, power = 1.75, poise = 380, rest = 0.45, breakDamage = 440 },
}

function Sobek.scaleFor(crewSize: number)
	return Sobek.CREW[math.clamp(math.floor(crewSize), 1, 4)]
end

-------------------------------------------------------------------------------- tuning

Sobek.REST = 1.05 -- seconds between his attacks (x crew rest x phase pace)
Sobek.WALK_SPEED = 11
Sobek.RADIUS = 4.5 -- body radius for hitboxes
Sobek.FIRST_ATTACK = 2.5 -- grace before his first attack
Sobek.TARGET_FARTHEST_EVERY = 3 -- in a crew, every 3rd attack goes for the farthest player
Sobek.HUNT_REVIVERS = true -- in a crew, a player kneeling over a downed ally is his next target
Sobek.LEASH = 48 -- he never leaves this radius around the arena centre

Sobek.SUBMERGE = {
	untargetableAt = 0.3, -- after the Submerge start
	swim = 22, -- studs per second while hunting under the water
	time = 1.7, -- how long the ripples hunt before they stop and the Ambush ring appears
	rippleEvery = 0.2,
}

-- Pool Dive timing: he hops into the nearest pool, ripples travel under the floor to the exit
-- pool, then the Eruption ring (pool radius + 4) shows round the exit pool.
Sobek.POOL_DIVE = {
	hopAt = 0.3, -- he is in the entry pool (and untargetable) this long after the start
	travel = 1.4, -- seconds under before the Eruption telegraph starts at the exit pool
	rippleEvery = 0.2,
}
-- Restless: if he has stayed within RESTLESS.radius of one spot for RESTLESS.time seconds,
-- his next attack is a River Charge or a Pool Dive (alternating), so he never camps a corner.
Sobek.RESTLESS = { radius = 14, time = 16, soloTime = 24 } -- solo: less chasing for a lone melee player

Sobek.GRAB = {
	maxTime = 3.0, -- held at most this long
	tickEvery = 0.75,
	tickDamage = 40, -- per roll tick (4 ticks if nobody helps)
	struggle = 13, -- break bar per Attack press from the held player (8 presses)
	openAfterBreak = 2.8, -- a broken roll leaves him open this long
	staggerOnBreak = 45,
	releaseIframes = 1.0,
}

Sobek.MUD = { slow = 0.6, time = 2.5 }
Sobek.WADE = { slow = 0.85 } -- in the flood, off the islands and the terrace

Sobek.FINALE = {
	at = 0.05, -- last 5% of health (GDD)
	prompt = 0.4, -- the "STRIKE" prompt shows this long before a hit counts as the blow
	window = 6.0, -- the crew has this long to land the killing blow, then it lands itself
	cinematic = 3.4, -- the locked camera swing (Jason, 15 Dec: short locked cutscene)
	slowmo = 0.3, -- world time scale during the swing (client only)
}

Sobek.AURA = {
	layer = "sobek", -- the GDD's first god layer: a tidal ring at your feet
	name = "Tidal Ring",
	tiers = { [0] = "Base", [1] = "Bronze", [3] = "Gold", [5] = "Divine" }, -- by Curse level beaten
}

-- Every attack's telegraph (time from warning to the first hit), for tests and the HUD.
function Sobek.telegraphOf(moveId: string): number?
	local def = Moves.byId[moveId]
	if not def or #def.hits == 0 then
		return nil
	end
	local first = math.huge
	for _, h in def.hits do
		first = math.min(first, h.at)
	end
	return first
end

return Sobek
