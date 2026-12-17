---
title: Hub and Matchmaking
updated: 2026-12-17
tags: [ascension, astra, hub, matchmaking, roadmap-6]
---

# Hub and Matchmaking (roadmap item 6)

17 December 2026 · Claude · [[Ascension Hub]] · [[Buddy Up]] · [[The Convergence]] · [[Save System]] · [[Every Run Starts at Floor 1]] · [[Social Play]]

![[Hub_and_Matchmaking.png]]

## The problem this fixes
The current build runs **one fight per server**. `deploy()` refuses with "Another crew is climbing" while `state ~= "Lobby"`, and there's no `TeleportService` anywhere. At launch, one crew climbing locks every other player in that server out of the tower. [[Buddy Up]] also only matches players in the same server.

## The design
**Every run gets its own private server. The lobby never runs a fight.**

1. **Lobby (The Convergence, unchanged).** At the Egypt gate the player picks difficulty and Curse, then one of three:
   - **START CLIMB:** solo, or the whole [[Buddy Up]] crew once everyone is ready (that flow stays as built).
   - **CREW:** Buddy Up as built (invites, open crews, up to 4).
   - **QUICK PLAY (new):** finds strangers from **every** lobby server. Same tower and difficulty, Curse 0 only (Curse runs are for crews you chose). A duo or trio can queue and be topped up.
2. **Quick Play rules.** 4 players go instantly, 3 after 20 s, 2 after 40 s, alone after 60 s. It prefers parties that bring a missing role. Cancel any time. Simulation: 8 lobby servers and 300 parties gave an average wait of 10 s, with 77% of runs full.
3. **The run server.** It's a reserved server of the **same place**, so there's one Rojo project and nothing new to publish. It looks up its ticket by `game.PrivateServerId`. It starts when the whole crew is in, or 25 s after the first arrival. Anyone not on the ticket is sent back to the lobby. A player who drops keeps their seat for **3 minutes**, and the lobby shows **REJOIN YOUR RUN**.
4. **Coming home.** After a win, a wipe or Return to lobby, the crew is teleported together into one lobby server and **rebuilt automatically**, so nobody re-invites.
5. **Safety.** The server decides everything. The ticket lives in MemoryStore, never in TeleportData (clients can read and edit that). If MemoryStore or teleports fail, nobody moves, and teleports retry at 2, 4 and 8 s. If a lobby server crashes mid-search, its queue entries are ignored after 20 s, so nobody waits on a ghost.
6. **Studio.** TeleportService doesn't work in Studio, so `launchCrew` calls `onLocalLaunch`, which is today's same-server `deploy()`. Studio testing keeps working exactly as now.

## Files (Desktop `27_Hub_and_Matchmaking`, repo `sandbox/ascension_combat/src/server/Hub/`)
| File | Job |
|---|---|
| `HubConfig.luau` | Every number above (timers, launch rules, open towers) |
| `RunTicket.luau` | Who may play in a run and with what settings. Checks tower, difficulty, Curse unlocks, roles, 1 to 4 players |
| `RunLauncher.luau` | Lobby side: writes the ticket, marks players for Rejoin, teleports with retries |
| `RunGate.luau` | Run side: bouncer, arrival wait, held seats, heartbeat, send home |
| `Matchmaker.luau` | Quick Play across lobby servers (rule: the server holding the oldest entry builds the match; claims are atomic and roll back on a race) |
| `CrewReturn.luau` | Rebuilds the crew in the lobby after a run |
| `Adapters.luau` | The only file that touches MemoryStore and TeleportService |
| `HubService.luau` | Wires it all to real players through hooks |
| `tests/hub.test.luau` | 36 tests: fake MemoryStore with outages and TTLs, failing teleports, several racing lobby servers, a 300-party soak (nobody in two runs, no run over 4, nobody left waiting) |

## For Astra (the Codex build, `src/server/init.server.luau`)
1. Copy `Hub/` into `src/server/Hub`. Call `HubService.start(hooks)` at the **top** of the server script, before the lobby is set up. Keep the returned `hub`.
2. **Run server.** If `hub.mode == "run"`, then in `onRunServer(ticket)` skip lobby spawns and the Court and park spawns at the tower. In `onRunStart(ticket, players)`, wait until every listed player's profile has loaded (the save lock hands over from the lobby, normally a few seconds, at most 20 s). Then build `crew` from `ticket.members` (roles from the ticket) and run the existing floor-1 start with `ticket.mode` mapped to the `Climb.modes` index and `ticket.curse`. Drop the `state ~= "Lobby"` refusal on run servers: each one only ever has one crew.
3. **Run end.** Where `finish()` and "Return to lobby" happen, call `hub.finishRun()` on run servers. Keep "continue into the next chapter" inside the same run server.
4. **Lobby: START CLIMB.** In `deploy()`, after `groups:launch()` passes on a non-Studio server, call `hub.launchCrew(members, {tower="egypt", mode=<name>, curse=plan.curse}, roles, crewId)` instead of starting floors here. `onLocalLaunch` is the old body of `deploy()` (Studio only). On an error, call `groups:finish(g)` so the crew can try again.
5. **Lobby: QUICK PLAY.** Add a button at the gate and in CrewPanel (leader only for a crew of 2 or 3). Remote op `quick` → `hub.quickPlay(players, plan, roles)`. Op `cancelQuick` → `hub.cancelQuick(partyId)`. Show the `queue` notify as "Finding crew 0:14 · Cancel" and `found` as "Crew found". No camera moves.
6. **Rejoin.** On the `rejoin` notify, show a **REJOIN YOUR RUN** button in the lobby HUD. Remote op `rejoin` → `hub.rejoin(player)`.
7. **Crew return.** `onCrewReturn(player, action)`: `create` → `groups:create(player, action.plan, action.role, false)`, `join` → add the player to the leader's crew directly (the server already checked they belong). Refresh CrewPanel.
8. **Hooks.** `curseCap(p)` returns `profiles[p].data.CurseUnlock.egypt`. Map `notify` to `Signal:FireClient(p, "hub", kind, data)`.
9. Studio checks: solo and crew starts still work locally (onLocalLaunch), and `lune run sandbox/ascension_combat/tests/hub.test.luau` gives 36/36.
10. **Live checks (needs Jason's OK to publish to a private test place):** two accounts crew up and teleport, one quits mid-run and rejoins within 3 min, the crew comes home rebuilt, two Quick Play accounts on different lobby servers get matched.

## Defaults Jason can change
- Quick Play is Curse 0 only. Allowing Curse would split the queue thin at launch.
- Alone after 60 s, the player launches solo. The alternative is to keep searching until they cancel.
- Runs use the same place. Split into a separate Tower place later (roadmap 12, performance) to stop run servers loading the lobby. One config line: `runPlaceId`.

## Metric and guardrail
**Metric:** the share of Quick Play searches that reach floor 1 within 60 s, plus run starts per lobby-minute. **Guardrail:** the share of teleports that fail, and players who leave during a search. Log `QueueJoined`, `QueueMatched` (size, wait), `QueueCancelled`, `RunRejoined` and `TeleportFailed` as custom events, server-side only ([[Analytics Instrumentation]]). Not wired yet.
