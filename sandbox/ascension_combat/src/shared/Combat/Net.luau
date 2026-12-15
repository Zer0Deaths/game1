--!strict
-- Net: names and shapes of everything that crosses the network. ASCENSION COMBAT CORE.
--
-- Client -> server carries INTENT only (a button went down or up, a lock target, a
-- stick direction). It never carries a hit, a damage number or a position to trust.
--
--   Intent:FireServer(op, button, seq, clientTime, dir)
--     op         "press" | "release" | "lock"
--     button     "attack" | "dodge" | "skill" | "ult"      (op "lock": the target id, 0 = none)
--     seq        increasing number per press, echoed back so the client can match
--                its predicted effect to the server's answer
--     clientTime workspace:GetServerTimeNow() on the client when pressed
--     dir        flat unit Vector3: move stick for Dodge, else where the camera faces
--
-- Server -> clients (reliable) Event:FireAllClients(kind, payload). Kinds and payloads:
--   "move"     { id, move, start, seq, origin, facing, aim, target, rank, owner, timeScale }
--              a move started (players AND enemies; enemy moves with telegraph = true
--              carry the warning shape: clients draw it from Hitbox data)
--   "reject"   { id, seq, reason }                     only to the presser
--   "hit"      { from, to, amount, kind, pos, move, heavy, rank }
--              kind: "damage" | "heal" | "block" | "parry" | "perfect" | "reflect" | "immune"
--   "stagger"  { id, untilTime }   "flinch" { id }   "down" { id }   "revive" { id }
--   "death"    { id }
--   "zone"     { kind, owner, pos, radius, untilTime }   Aegis dome, Sanctuary
--   "beam"     { kind, owner, pos, radius, untilTime }   Pillar position updates
--   "buff"     { id, name, untilTime }
--   "channel"  { id, kind, target, active }               Siphon tether on/off
--
-- Server -> clients (unreliable, Config.STATE_HZ) State:FireAllClients(rows)
--   rows[i] = { id, hp, maxHp, ult, stagger, staggeredUntil, skillReady, dodgeReady, down, lock }
-- The UI sandbox HUD (PR 67) reads Instance attributes instead; the sandbox server
-- writes those too (see server/CombatMain.server.luau).

local Net = {}

Net.FOLDER = "AscensionCombat"
Net.INTENT = "Intent"
Net.EVENT = "Event"
Net.STATE = "State"

Net.BUTTONS = { attack = true, dodge = true, skill = true, ult = true }
Net.OPS = { press = true, release = true, lock = true }

-- Instances that take part in combat carry this attribute (Model or character).
Net.ID_ATTRIBUTE = "CombatId"

return Net
