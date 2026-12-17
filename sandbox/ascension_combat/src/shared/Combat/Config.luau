--!strict
-- Config: every global combat tuning number in one place. ASCENSION COMBAT CORE.
--
-- Times are seconds of server time (workspace:GetServerTimeNow()). Distances are studs.
-- Numbers marked (tune) are starting values from the vault's Game Feel note and the
-- move sets doc. Playtest them on a phone before treating them as final.

local Config = {}

-- Input -----------------------------------------------------------------------
Config.HEAVY_HOLD = 0.42 -- hold Attack this long and the heavy starts by itself (tune)
Config.INPUT_BUFFER = 0.18 -- a press during recovery is queued this long (tune)
Config.MAX_INTENTS_PER_SECOND = 24 -- token bucket per player; more is dropped
Config.CLIENT_CLOCK_SLACK = 0.35 -- a client time stamp older than this is clamped

-- Netcode -----------------------------------------------------------------------
-- Player attacks on enemies are checked against where the attacker SAW the enemy:
-- the server rewinds enemy positions by the attacker's half ping plus the client's
-- interpolation delay, capped so a laggy player can't hit through walls of time.
Config.INTERP_DELAY = 0.1
Config.MAX_REWIND = 0.25
Config.HISTORY_SECONDS = 1.0
-- Enemy hits on players favour the defender: the hit is held this long (capped at
-- the victim's half ping) so a dodge, block or parry pressed before impact on the
-- victim's screen still counts when it reaches the server a moment later.
Config.MAX_DEFENDER_GRACE = 0.12
-- Snapshot rate for health, meters and cooldowns (UnreliableRemoteEvent).
Config.STATE_HZ = 12

-- Defence -------------------------------------------------------------------------
Config.DODGE_IFRAMES = 0.32 -- invulnerable from the dodge's start (tune)
Config.DODGE_COOLDOWN = 1.1
Config.PARRY_WINDOW = 0.18 -- dodge this close BEFORE an impact = perfect (tune)
Config.PERFECT_DODGE_ULT = 8 -- ult charge for a perfect dodge (non-Warrior)
Config.PARRY_ULT = 12
Config.PARRY_STAGGER = 35
Config.PARRY_OPEN = 2.2 -- the attacker stays open this long after a parry
Config.PARRY_COUNTER = 1.4 -- counter damage = parried hit x this (Warrior)
Config.BLOCK_ARC_DEG = 120 -- frontal arc a raised shield covers
Config.BLOCK_COVER_RADIUS = 14 -- allies this close behind a blocking Shield are covered
Config.BLOCK_COVER_LANE = 4.5 -- ...if the hit's line passes within this of the Shield
Config.PERFECT_BLOCK_WINDOW = 0.22 -- block raised (or Brace Step) this recently = perfect
Config.PERFECT_BLOCK_REFLECT = 1.5 -- reflected damage = blocked hit x this
Config.BLOCK_HEAL_FRACTION = 0.03 -- "blocking restores health": % of max HP per block
Config.DOWNED_REVIVE_TIME = 5
Config.DOWNED_REVIVE_RADIUS = 9
Config.REVIVE_HEALTH = 0.4
Config.REVIVE_SLOWER_PER_DOWN = 0.7 -- each extra fall in one fight adds 70% to the revive time (Sobek sim: crews revived forever)

-- Damage, stagger, charge ------------------------------------------------------------
Config.STAGGERED_DAMAGE_MULT = 1.5
Config.STAGGER_MAX = 100
Config.STAGGER_CLOSED_MULT = 0.25 -- bosses fill stagger slowly outside punish windows
Config.STAGGER_DURATION = 4.0 -- GDD: a full bar knocks the god down for 4 s
Config.FLINCH_TIME = 0.35 -- small enemies flinch when their poise breaks
Config.ULT_PER_DAMAGE = 0.05 -- ult % per point dealt (about one ult per 45 s of fighting)
Config.ULT_PER_HEAL = 0.06
Config.ULT_PER_BLOCKED = 0.08
Config.ALLY_HEAL_FRACTION = 0.12 -- Healer: hits heal the lowest ally (GDD said 30%; the Sobek sim showed crews with a Healer could not lose)
Config.SOLO_SHIELD_DAMAGE = 1.25 -- Shield alone: all its damage (bash, charge, reflects) x this, so a solo Shield isn't a 6.5-minute fight (vault: The Four Roles)
Config.SOLO_HEAL_FRACTION = 0.05 -- Healer alone heals self (GDD said 100%: a solo Healer who never dodged still beat Sobek every time; 0.1 still won 83% of first tries in the gear sim)

-- Lock-on --------------------------------------------------------------------------
Config.LOCK_RANGE = 70
Config.LOCK_BREAK_RANGE = 90
Config.LOCK_FRONT_BIAS = 0.35 -- 0..1: how much "in front of the camera" beats "nearest"

-- Feel (client only, never moves the camera) ----------------------------------------------
-- Hit-stop by move rank (move sets doc phone budget table), in seconds.
Config.HITSTOP_BY_RANK = { 0, 0.03, 0.04, 0.06, 0.08 }
Config.HITSTOP_HEAVY = 0.06
Config.HITSTOP_PARRY = 0.08
-- Visual size equals hitbox: a move's rank scales both (move sets doc tier table).
Config.RANK_SIZE = { 1.0, 1.1, 1.2, 1.3, 1.4 }

-- Bodies -------------------------------------------------------------------------------
Config.PLAYER_RADIUS = 1.5
Config.VERTICAL_REACH = 8 -- hitboxes are flat discs this tall (jumping a sweep is a design call)

-- Movement sanity (server corrects client-owned characters) -----------------------------------
Config.MOVE_TOLERANCE = 1.6 -- x WalkSpeed
Config.MOVE_SLACK = 3 -- studs per check, for physics jitter
Config.MOVE_BUDGET_TIME = 0.6 -- a granted dodge or lunge distance stays valid this long

return Config
