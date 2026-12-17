-- HubConfig: every number the hub, Quick Play and run servers use. Tune here only.
-- Roadmap item 6 (hub and matchmaking). See docs/HUB.md.

local C = {}

C.MAX_CREW = 4
C.CURSE_MAX = 5
C.ROLES = { Warrior = true, Mage = true, Shield = true, Healer = true }
C.MODES = { Easy = true, Medium = true, Hard = true }
-- Every tower that exists. Only `open` ones can be launched (Astra flips these as towers ship).
C.TOWERS = { egypt = true, japan = true, norse = true, rome = true }
C.OPEN = { egypt = true }

-- MemoryStore maps (one experience-wide namespace each)
C.MAP_RUNS = "AscRuns" -- hash map: run id -> RunTicket (written by the hub, read by the run server)
C.MAP_ACTIVE = "AscActive" -- hash map: userId -> { run, at } (for "Rejoin your run")
C.MAP_CREW = "AscCrew" -- hash map: crew id -> crew to rebuild in the hub after a run
C.QUEUE_PREFIX = "AscQ_" -- sorted map per Quick Play bucket, e.g. AscQ_egypt_Medium

-- Lifetimes (seconds)
C.TICKET_TTL = 15 * 60 -- a ticket nobody boots expires on its own
C.RUN_TTL = 3 * 60 * 60 -- a live run's ticket, refreshed by the run server
C.ACTIVE_TTL = 30 * 60 -- a player's "in a run" mark, refreshed by the run server
C.CREW_TTL = 10 * 60 -- time to rebuild a crew in the hub after it comes back
C.HEARTBEAT = 60 -- run server refreshes its ticket and marks this often

-- Run server
C.ARRIVAL_WAIT = 25 -- start when the whole roster is in, or this long after the first arrival
C.BOOT_GIVEUP = 90 -- nobody arrived this long after boot: close the run
C.SEAT_HOLD = 180 -- a disconnected player can rejoin for this long
C.EMPTY_CLOSE = 180 -- everyone gone this long: close the run

-- Teleports
C.TELEPORT_TRIES = 4 -- first try + 3 retries
C.TELEPORT_BACKOFF = { 2, 4, 8 }

-- Quick Play (cross-server). Strict buckets: tower + mode, Curse 0 only.
C.QP_POLL = 3 -- s between polls while a party is queued
C.QP_ENTRY_TTL = 60 -- a queue entry dies this long after its server stops refreshing it
C.QP_REFRESH = 9 -- s between refreshes of our own entries
C.QP_STALE = 20 -- an entry not refreshed this long is ignored (its server crashed)
C.QP_SCAN = 40 -- entries read per poll
-- Launch rules: { seats filled, after this many seconds of the oldest party waiting }
C.QP_LAUNCH = {
	{ seats = 4, after = 0 },
	{ seats = 3, after = 20 },
	{ seats = 2, after = 40 },
	{ seats = 1, after = 60 },
}

return C
