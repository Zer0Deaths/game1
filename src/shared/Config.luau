-- Game tuning numbers in one place. All first guesses: change them
-- after playtests. Shared so the HUD can read them too.
return {
	-- SUBLEVELS. Each crew gets its own level. Meet the crew quota, get
	-- everyone alive into the lift, then go deeper (bigger quota, better
	-- loot, more danger) or return to the safehouse. Run out of time, or
	-- all die, and the crew is wiped.
	SUBLEVEL_SECONDS = 480, -- time to meet the quota and get everyone in the lift
	QUOTA_SOLO = 250, -- sublevel 1 quota for a crew of one
	QUOTA_PER_EXTRA = 100, -- + this per extra crew member (crew of 4: 550)
	QUOTA_GROWTH = 1.35, -- each sublevel deeper multiplies the quota by this
	LOOT_VALUE_PER_DEPTH = 0.2, -- loot is worth +20% per sublevel deeper (x1.0, x1.2, x1.4 ...)
	ARTEFACTS_PER_100_CELLS = 8, -- how much loot a level holds (a 30x30 level: 72)
	SHELF_LOOT_SHARE = 0.3, -- this fraction of a level's loot is left on storage-rack shelves (where there are gaps)
	DOOR_WIDTH = 9, -- room doorways, studs (was 6: too tight hauling loot)
	DOOR_HEIGHT = 8.5,
	LEVEL_SIZE_BY_CREW = { 30, 30, 32, 32 }, -- level width/depth in cells for crews of 1-4 (Jason: at least 30x30)
	LEVEL_SPACING = 4000, -- studs between crews' levels (keeps them out of each other's streaming range)
	DESCENT_COUNTDOWN = 5, -- seconds after a crew is all Ready (or chooses Deeper) before the lift drops
	WIPE_LOSES_KIT = true, -- a wiped crew loses everything bought in the shop (Cash is kept)
	-- Danger by depth (sublevel number).
	DEPTH = {
		lampjawFrom = 2, -- Lampjaw starts haunting the lights from this sublevel
		tenantAtStartFrom = 3, -- from here the Tenant is in the level from the start, not after the first Shift
		secondTenantFrom = 4, -- a second Tenant from here
		tenantSpeedPerDepth = 0.4, -- chase speed + this per sublevel after the first...
		tenantSpeedCap = 23, -- ...but never as fast as a sprint (25.6)
		shiftFasterPerDepth = 0.07, -- Shifts come this much more often per sublevel...
		shiftMinScale = 0.55, -- ...down to this fraction of the normal gap
	},
	MAX_CARRY = 4, -- artefacts one player can hold at once (the shop's bigger pack adds to this)
	PICKUP_HOLD = 0, -- seconds to hold E to pick loot up (0 = one tap, Jason's call)
	WALK_SPEED = 16, -- Roblox default
	MIN_WALK_SPEED = 6, -- slowest you can get from carrying heavy loot
	SPEED_PER_WEIGHT = 1.1, -- studs/s lost per point of carried weight
	JUMP_HEIGHT = 7.2, -- Roblox default
	MIN_JUMP_HEIGHT = 2.5, -- fully loaded you can barely hop
	JUMP_PER_WEIGHT = 0.35,

	-- Sprint (Left Shift). Stamina runs 0..100.
	SPRINT_MULTIPLIER = 1.6,
	STAMINA_DRAIN = 18, -- per second while sprinting, empty-handed
	STAMINA_DRAIN_PER_WEIGHT = 3, -- extra drain per point of weight
	STAMINA_REGEN = 22, -- per second while not sprinting, empty-handed
	STAMINA_REGEN_PER_WEIGHT = 0.08, -- regen is divided by (1 + weight * this)
	STAMINA_REGEN_DELAY = 0.8, -- pause after sprinting before regen starts
	EXHAUSTED_UNTIL = 30, -- run dry and you can't sprint again until this
	LIFT_RADIUS = 8, -- how close to the lift centre counts as "inside" (the cage is 16 x 16 studs, was 10 x 10 with 6)
	LIFT_SIZE = 16, -- the exit lift cage, studs square (room for the armoury on its west side)
	-- The first sublevels keep the lift easy to find. Per sublevel:
	--   band       where the lift starts, as a fraction of the furthest walk from spawn (deeper: 0.45-0.6)
	--   min        ...but never fewer cells than this
	--   shiftMin/shiftMax  after a Shift it moves only this many cells (by walking) from the nearest player
	--   beacon     the LIFT sign shows through walls (in the lift's colour, fading with distance)
	--   steady     the compass needle doesn't wander
	LIFT_EASY = {
		[1] = { band = { 0.15, 0.25 }, min = 5, shiftMin = 4, shiftMax = 9, beacon = true, steady = true },
		[2] = { band = { 0.25, 0.35 }, min = 6, shiftMin = 5, shiftMax = 12, beacon = true, steady = true },
		[3] = { band = { 0.35, 0.45 }, min = 7, shiftMin = 5, shiftMax = 16, beacon = false, steady = true },
	} :: { [number]: { band: { number }, min: number, shiftMin: number, shiftMax: number, beacon: boolean, steady: boolean } },

	-- Lighting. Roblox takes ~15 s after joining before the ceiling lights
	-- actually light the walls, so each player starts with a brighter warm
	-- ambient that fades down to AMBIENT once the lights have caught up.
	AMBIENT = Color3.fromRGB(46, 41, 24), -- base light where no lamp reaches (was 28,25,14: too dark)
	START_AMBIENT = Color3.fromRGB(125, 112, 70), -- on join, until the lamps kick in
	START_AMBIENT_HOLD = 12, -- seconds at full START_AMBIENT
	START_AMBIENT_FADE = 8, -- seconds to fade down to AMBIENT

	-- First-person arms (Arms.client). Your real avatar arms are shown in
	-- first person and lifted forward at the shoulder so you can see them.
	-- The walk/run animation swings them; these angles are in degrees.
	SHOW_FIRST_PERSON_ARMS = false, -- off until a proper arms model exists (the avatar arms looked too big)
	ARMS = {
		idleRaise = 55, -- standing still: arms lowered, mostly out of view
		walkRaise = 88, -- walking: how far forward the arms lift
		sprintRaise = 100, -- sprinting: a bit higher, leaning into the run
		inward = 14, -- angle the arms in towards the centre
		lookFollow = 0.5, -- how much the arms follow looking up/down (0 = not at all)
		ease = 7, -- how quickly arms settle (higher = snappier)
	},

	-- THE TENANT: hunts by sound. Arrives right after the first Shift (from
	-- the start deeper down, see DEPTH) and re-appears near the loudest
	-- player after every Shift. Counter: stay
	-- quiet, split up, hide in the exit lift.
	TENANT = {
		enabled = true,
		height = 9.5, -- studs (ceiling is 11)
		-- Speeds (studs/s). You walk at 16 and sprint at 25.6 until stamina
		-- runs out (about 5.5 s from full). It chases faster than you walk
		-- (about 18 on sublevel 1, more deeper down, see DEPTH) but well
		-- under a sprint: run when it screeches, break its line of sight,
		-- then go quiet. It's at full speed after chaseRampSeconds.
		-- (29 Nov: Jason found the 27 Nov version too dumb; this is between.)
		wanderSpeed = 6,
		investigateSpeed = 12, -- heading to a noise
		huntSpeed = 15.5, -- right after losing you: running to where you were (just under your walk)
		chaseSpeed = 19,
		chaseRampSeconds = 0.6, -- from investigateSpeed up to full chase speed
		firstRunChaseScale = 0.95, -- sublevel 1 only: chase speed x this (19 -> ~18)
		-- The warning: when it spots you it stops, lifts its pale face at you
		-- and screeches this long before it moves. Get out of its sight in
		-- that time and it doesn't run you down in the open: it hunts for you
		-- where it saw you.
		noticeSeconds = 1.8,
		renoticeSeconds = 0.6, -- ...shorter if it catches sight of someone it lost a few seconds ago
		killRange = 4, -- studs: caught
		-- Sight: it sees what's in front of it, not behind.
		sightRange = 42, -- studs
		sightCone = 0.3, -- how wide it looks (0.3 = about 145 degrees across; 0 = 180)
		senseRange = 9, -- this close it notices you from any side
		-- Hearing: how far away each sound reaches it, in studs (a cell is
		-- 20, a level is ~600 across). Nothing carries across the map.
		hearWalk = 14, -- walking: only right next to it
		hearSprint = 48, -- sprinting: a couple of cells
		hearPerWeight = 0.6, -- extra studs per point of carried weight (rattling loot)
		hearDrop = 75, -- dropping loot: the loudest thing you can do
		rethinkSeconds = 0.8, -- it re-aims at a sound only this often (a little behind someone moving)
		listenSeconds = 1.2, -- where it lost you, it stands still and listens this long
		forgetAfter = 8, -- seconds without hearing or seeing you before it gives up
		arriveMinCells = 4, -- after a Shift it appears at least this many cells (by path) from everyone
		arriveMaxCells = 7, -- ...and at most this far from the loudest player
		killCooldown = 6, -- seconds it lingers after taking someone
		dazedSeconds = 2, -- after a melee stun wears off it can't see anyone for this long, and wanders
		arriveGraceSeconds = 6, -- after it arrives it can't take anyone for this long
		faceGlow = 0.35, -- its pale face catches a faint light, so it shows in the dark (0 = off)
		faceGlowNotice = 1.6, -- ...brighter while it screeches at you
	},

	-- LAMPJAW: lives in the flickering light fittings. It takes over one
	-- flickering light near a player (that light strobes red and buzzes);
	-- linger under it and it takes you. Counter: watch the lights, move fast.
	LAMPJAW = {
		enabled = true,
		reach = 6, -- studs from the centre of the light, measured flat
		grabAfter = 0.9, -- seconds under its light before it takes you (walking past is just safe; carrying loot isn't)
		grabAfterNearShift = 0.6, -- ...while the Shift warning is on
		holdMin = 12, -- seconds it stays in one light
		holdMax = 20,
		restMin = 8, -- seconds between lights
		restMax = 14,
		restNearShift = 3, -- much shorter rest while the Shift warning is on
		nearCells = 4, -- picks a flickering light within this many cells of someone
	},

	-- THE QUIET: lives in the hum. The hum dies in a ring of cells around a
	-- player; make a sound inside it before the hum comes back and you're
	-- taken. Counter: freeze. Never during a Shift. (Quiet.luau)
	QUIET = {
		enabled = true,
		fromDepth = 3, -- strikes from this sublevel down (ForceQuiet in Studio works on any)
		firstDelay = 40, -- seconds into a sublevel before it can first strike
		restMin = 60, -- seconds after the hum comes back before it can strike again...
		meanWait = 75, -- ...then on average this much longer (a steady random chance; about 3 or 4 a sublevel)
		afterShiftWindow = 60, -- seconds after a Shift's lights come back: twice as likely...
		afterShiftGrace = 6, -- ...but never in the first few seconds of light
		radiusCells = 1, -- the ring: every cell within this many of the player's (1 = 3x3 cells, 60 studs across)
		warnSeconds = 2, -- the hum drains away and the tubes dim; moving is still safe
		silentMin = 4, -- seconds of dead silence: a sound now and you're taken
		silentMax = 6,
		tolerance = 0.3, -- seconds of movement it lets go in all (a twitch, coming to a stop)
		tenantClearance = 50, -- studs: never rings a player a Tenant is this close to
	},

	-- THE FOREMAN: closing time. With startAt seconds left on the sublevel
	-- timer it switches the level off from the far end in toward the lift,
	-- reaching the lift liftAt seconds before the end. Anyone in a cell it
	-- has switched off is taken. Counter: be heading back early. (Foreman.luau)
	FOREMAN = {
		enabled = true,
		fromDepth = 4, -- every sublevel from here down (ForceForeman in Studio works on any)
		startAt = 90, -- seconds left on the timer when it starts
		liftAt = 12, -- seconds left when everything but the lift's own cell is off
		headStart = 5, -- seconds after it clocks on before the first lights go (time to drop loot and run)
		grace = 0.5, -- seconds in a switched-off cell before you're taken (lag, a stumble)
		margin = 1.5, -- cells: after a Shift the dark edge restarts at least this far behind the furthest player
		height = 8.6, -- studs (the Blender model is built at 8.6)
		walkSpeed = 9, -- studs/s along the dark edge (faster if the edge is moving faster)
		teleportStuds = 30, -- further than this from where it should be: it's just there (in the dark)
	},

	-- Shared map (M key): fills in wherever anyone on the server has looked.
	MAP_SIGHT_CELLS = 2, -- how far down an open corridor you "see" for the map
	MAP_UPDATE_SECONDS = 0.5,

	-- Crews: a 16-player server is split into up to 4 crews of 4. Each crew
	-- has its own quota and bank; everyone shares the same level.
	CREW_COUNT = 4,
	CREW_SIZE = 4,
	CREW_NAMES = { "Night Shift", "Graveyard", "Skeleton Crew", "Overtime" },
	CREW_COLOURS = {
		Color3.fromRGB(255, 196, 110), -- amber
		Color3.fromRGB(140, 200, 255), -- pale blue
		Color3.fromRGB(170, 230, 140), -- green
		Color3.fromRGB(240, 140, 200), -- pink
	},

	-- Safehouse hub: where crews wait, shop and pick crews between runs.
	HUB_ORIGIN = Vector3.new(-160, 0, 140), -- far from the level (which starts at 0,0)
	HUB_AMBIENT = Color3.fromRGB(30, 27, 19), -- dimmer than the levels: the safehouse's tubes do the lighting
	HUB_LIGHT_BRIGHTNESS = 2.3, -- each fluorescent fitting (a downward SurfaceLight with shadows)
	HUB_LIGHT_RANGE = 17, -- low enough that the light pools and it goes dark between fittings
	HUB_LIGHT_ANGLE = 100,

	-- Light shafts and dust under the ceiling lights (on your device only).
	SHAFTS_MAX = 10, -- how many lights near you get a shaft and dust at once
	SHAFT_RADIUS = 48, -- studs: lights further away than this don't get one
	SHAFT_OPACITY = 0.055, -- 0 = invisible; keep it faint

	-- Flashlight (shop item)
	FLASHLIGHT_SECONDS = 150, -- battery life per run
	FLASHLIGHT_RANGE = 40,
	FLASHLIGHT_BRIGHTNESS = 2.2,
	SOFTBOOTS_NOISE = 0.6, -- soft-sole boots multiply your noise radius by this

	-- Monetisation hooks. Every ID is 0 = switched off: nothing is sold and
	-- no buy prompts appear. Jason creates the real passes/products on the
	-- Creator Hub and pastes the IDs here (see TODO.md). Cosmetic and
	-- crew-helping only: nothing that lets a paying player out-earn others.
	MONETISATION = {
		SUIT_COLOURS_PASS = 0, -- game pass: choose your crew suit colour at the safehouse wardrobe
		SUPPORTER_PASS = 0, -- game pass: amber "SUPPORTER" stripe on your suit's patch
		CREW_SUPPLY_PRODUCT = 0, -- developer product: energy drink + soft boots for your whole crew next run
	},
	SUIT_COLOURS = {
		Color3.fromRGB(58, 92, 88), -- oxidised teal (everyone's default)
		Color3.fromRGB(150, 70, 40), -- rust orange
		Color3.fromRGB(70, 74, 82), -- gunmetal
		Color3.fromRGB(120, 112, 70), -- faded olive
		Color3.fromRGB(150, 140, 120), -- dust white
	},

	-- The Shift
	SHIFT_MIN_SECONDS = 80, -- time between Shifts is random in this range
	SHIFT_MAX_SECONDS = 120,
	SHIFT_WARNING_SECONDS = 5, -- hum rises, lights stutter
	SHIFT_BLACKOUT_SECONDS = 3, -- total darkness while the maze rewires
	SHIFT_SAFE_RADIUS = 0, -- 0 = only the cell you stand in keeps its walls; 1 = 3x3 (too safe: changes happened out of sight)
	SHIFT_NOT_BEFORE_END = 25, -- no Shift this close to the end of a run

	-- Texture and sound IDs live in AssetIds.luau (written by tools/upload_assets.py).

	-- Entity animations made in Studio's Animation Editor (docs/ENTITY_GUIDE.md).
	-- Paste the number from each published animation. Empty = the built-in
	-- procedural animation is used instead, so nothing breaks.
	ANIMATIONS = {
		Tenant = { idle = "", walk = "", run = "", attack = "" },
		Lampjaw = { idle = "", attack = "" },
		Foreman = { idle = "", walk = "", attack = "" },
	},
}
