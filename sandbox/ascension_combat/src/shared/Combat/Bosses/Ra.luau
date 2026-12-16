--!strict
-- Ra: how he moves round the deck of the sun barque. ASCENSION.
--
-- MOVEMENT ONLY for now (Jason, 16 Dec). His full fight (solar beams, falling fire, the Apep
-- eclipse, light and shade) comes later and plugs these rows into its own director. Which
-- floor he is on is open. Same rules as every boss row: 0.85 to 1.0 s tells, no hit over 150.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moves = require(ReplicatedStorage:WaitForChild("Combat"):WaitForChild("Moves")) :: any

local Ra = {}

-- The sun barque (sandbox/ascension_sobek/blender/arena_ra.py LAYOUT), Roblox studs (X, Z)
-- relative to the deck centre. Prow (entry) at +Z, the stern and his throne at -Z.
Ra.ARENA = {
	halfWidth = 36,
	halfLength = 72,
	margin = 6,
	canopies = { { -25, 4, 8, 16 }, { 25, 4, 8, 16 } }, -- x, z, half width, half length (shade)
	stern = -58, -- the raised stern platform is z < this
	entry = { 0, 62 },
	throne = { 0, -64 },
}

local ROWS = {
	-- SOLAR GLIDE: he spreads his wings and glides the length of the deck down a wide lane.
	{ id = "RA_SolarGlide", name = "Solar Glide", label = "SOLAR GLIDE  /  out of his path", role = "Enemy", button = "enemy",
		boss = "Ra", duration = 2.6, cancelFrom = 2.6, telegraph = true, fx = "ra.glide",
		hits = { { at = 1.0, shape = { kind = "line", length = 70, width = 10 }, damage = 110, stagger = 0, knockback = 10, heavy = true } } },
	-- SUN DIVE: he soars up into the sun; a burning mark follows his target, then he crashes down.
	{ id = "RA_SunDive", name = "Sun Dive", label = "SUN DIVE  /  run from the burning mark", role = "Enemy", button = "enemy",
		boss = "Ra", duration = 0.6, cancelFrom = 0.6, telegraph = true, fx = "ra.sun_dive", hits = {} },
	{ id = "RA_SunCrash", name = "Sun Crash", label = "SUN CRASH", role = "Enemy", button = "enemy", boss = "Ra",
		duration = 2.4, cancelFrom = 2.4, telegraph = true, fx = "ra.sun_crash",
		hits = { { at = 1.0, shape = { kind = "circle", radius = 14 }, center = "self", damage = 130, stagger = 0, launch = 16, heavy = true } } },
	-- FLARE STEP: a blinding flash and he is across the deck, on the far side from the crew.
	{ id = "RA_FlareStep", name = "Flare Step", label = "FLARE STEP  /  look away", role = "Enemy", button = "enemy",
		boss = "Ra", duration = 0.4, cancelFrom = 0.4, telegraph = true, fx = "ra.flare_step", hits = {} },
	{ id = "RA_Flare", name = "Flare", label = "FLARE", role = "Enemy", button = "enemy", boss = "Ra",
		duration = 1.9, cancelFrom = 1.9, telegraph = true, fx = "ra.flare",
		hits = { { at = 0.9, shape = { kind = "circle", radius = 9 }, center = "self", damage = 80, stagger = 0, knockback = 8 } } },
}
Moves.register(ROWS :: any)
Ra.ROWS = ROWS

Ra.MOVEMENT = {
	RA_SolarGlide = { distance = 64, open = 2.2, trailEvery = 8 },
	RA_SunDive = { arrive = "RA_SunCrash", vanishAt = 0.35, travel = 1.6, trailEvery = 0.2, open = 1.6 },
	RA_FlareStep = { arrive = "RA_Flare", vanishAt = 0.15, travel = 0.35, minAcross = 40, open = 1.0 },
}
Ra.RESTLESS = { radius = 16, time = 14, soloTime = 20 }

return Ra
