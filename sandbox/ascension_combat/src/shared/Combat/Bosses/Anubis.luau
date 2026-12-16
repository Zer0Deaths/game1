--!strict
-- Anubis: how he moves round the Hall of Judgement. ASCENSION.
--
-- MOVEMENT ONLY for now (Jason, 16 Dec: "do movement mechanics for the other two bosses").
-- His full fight (khopesh combos, clones, Weighing of the Heart, the blackout) comes later
-- and plugs these rows into its own director, like Sobek's. Which floor he is on is open.
--
-- Rules every row follows (same as Sobek): telegraph 0.85 to 1.0 s from the warning to the
-- hit, no hit over 150 (20% of the frailest role's 750 HP solo), red for the tell.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moves = require(ReplicatedStorage:WaitForChild("Combat"):WaitForChild("Moves")) :: any

local Anubis = {}

-- The Hall of Judgement (sandbox/ascension_sobek/blender/arena_anubis.py LAYOUT), Roblox studs
-- (X, Z) relative to the hall's centre. The entry is at +Z, his throne dais at -Z.
Anubis.ARENA = {
	halfWidth = 40,
	halfLength = 56,
	margin = 6, -- he never lands closer than this to a wall
	pans = { { -19, -4, 12 }, { 19, -4, 12 } }, -- the scale's floor pans: x, z, radius
	shadows = { { -28.5, 26 }, { 28.5, 26 }, { -28.5, -28 }, { 28.5, -28 } }, -- jackal statues' shadows
	throne = { 0, -30 },
	entry = { 0, 46 },
}

local ROWS = {
	-- SHADOW STEP: he sinks into his shadow; a purple glyph marks where he rises, behind his
	-- target. Then REAP, a ring round where he rises.
	{ id = "ANU_ShadowStep", name = "Shadow Step", label = "SHADOW STEP  /  watch the purple glyph", role = "Enemy", button = "enemy",
		boss = "Anubis", duration = 0.5, cancelFrom = 0.5, telegraph = true, fx = "anubis.shadow_step", hits = {} },
	{ id = "ANU_Reap", name = "Reap", label = "REAP  /  he rises behind you", role = "Enemy", button = "enemy", boss = "Anubis",
		duration = 2.0, cancelFrom = 2.0, telegraph = true, fx = "anubis.reap",
		hits = { { at = 0.9, shape = { kind = "circle", radius = 8 }, center = "self", damage = 100, stagger = 0, knockback = 7, heavy = true } } },
	-- JACKAL LEAP: he bounds high onto one of the scale's pans and slams it.
	{ id = "ANU_JackalLeap", name = "Jackal Leap", label = "JACKAL LEAP  /  off the glowing pan", role = "Enemy", button = "enemy",
		boss = "Anubis", duration = 0.5, cancelFrom = 0.5, telegraph = true, fx = "anubis.leap", hits = {} },
	{ id = "ANU_ScaleSlam", name = "Scale Slam", label = "SCALE SLAM", role = "Enemy", button = "enemy", boss = "Anubis",
		duration = 2.2, cancelFrom = 2.2, telegraph = true, fx = "anubis.scale_slam",
		hits = { { at = 1.0, shape = { kind = "circle", radius = 13 }, center = "self", damage = 110, stagger = 0, launch = 14, heavy = true } } },
	-- JACKAL DASH: a low sprint down a lane; he ends at the far end, leaving afterimages.
	{ id = "ANU_JackalDash", name = "Jackal Dash", label = "JACKAL DASH  /  step out of the lane", role = "Enemy", button = "enemy",
		boss = "Anubis", duration = 2.3, cancelFrom = 2.3, telegraph = true, fx = "anubis.dash",
		hits = { { at = 0.9, shape = { kind = "line", length = 40, width = 6 }, damage = 95, stagger = 0, knockback = 8, heavy = true } } },
}
Moves.register(ROWS :: any)
Anubis.ROWS = ROWS

Anubis.MOVEMENT = {
	ANU_ShadowStep = { arrive = "ANU_Reap", vanishAt = 0.25, travel = 1.1, behind = 7, open = 1.2 },
	ANU_JackalLeap = { arrive = "ANU_ScaleSlam", vanishAt = 0.3, travel = 0.9, open = 1.5 },
	ANU_JackalDash = { distance = 36, open = 1.8, afterimageEvery = 6 },
}
Anubis.RESTLESS = { radius = 14, time = 15, soloTime = 22 }

return Anubis
