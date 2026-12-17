-- HubService: wires RunGate, RunLauncher, Matchmaker and CrewReturn to real players.
-- Call HubService.start(hooks) once from the main server script, FIRST THING, before the
-- lobby is set up: on a run server it decides that this server is not a lobby.
--
-- Astra keeps owning Crews.luau, CrewPanel and the tower code. The hooks are where the
-- hub hands over to them (see docs/HUB.md "For Astra" for the exact edits).
--
-- hooks = {
--   hubPlaceId, runPlaceId?            -- runPlaceId defaults to hubPlaceId (same place)
--   curseCap(player) -> number         -- highest Curse this player has unlocked (save data)
--   onRunServer(ticket)                -- run server booted: hide lobby, park spawns at the tower
--   onRunStart(ticket, players)        -- everyone's in (or the wait ran out): deploy floor 1
--   onLocalLaunch(crew)                -- Studio only: the old same-server deploy()
--   onCrewReturn(player, action)       -- hub: action from CrewReturn (create/join via Crews)
--   notify(player, kind, data)         -- UI: "rejoin", "queue", "found", "error", "seat"
-- }

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Hub = script.Parent :: Instance
local C = require(Hub:WaitForChild("HubConfig")) :: any
local A = require(Hub:WaitForChild("Adapters")) :: any
local RunGate = require(Hub:WaitForChild("RunGate")) :: any
local RunLauncher = require(Hub:WaitForChild("RunLauncher")) :: any
local Matchmaker = require(Hub:WaitForChild("Matchmaker")) :: any
local CrewReturn = require(Hub:WaitForChild("CrewReturn")) :: any

local HubService = {}

local function entry(p, role, curseCap)
	return { player = p, userId = p.UserId, name = p.DisplayName, role = role, curseCap = curseCap }
end

function HubService.start(hooks)
	local runPlace = hooks.runPlaceId or hooks.hubPlaceId
	local teleport = A.teleport(hooks.hubPlaceId, runPlace)
	local clock = os.time
	local studio = RunService:IsStudio()
	local notify = hooks.notify or function() end

	local gate = RunGate.new({ store = A.store, teleport = teleport, clock = clock, wait = task.wait, privateServerId = game.PrivateServerId })
	local mode = gate:boot()
	local api = { mode = mode, gate = gate }

	-- RUN SERVER ------------------------------------------------------------------------
	if mode == "run" or mode == "orphan" then
		if mode == "run" and hooks.onRunServer then hooks.onRunServer(gate.ticket) end
		local function joined(p)
			local ok, why = gate:admit(p.UserId)
			if not ok then
				notify(p, "error", why)
				gate:sendHome({ p }, {})
				return
			end
			gate:arrived(p.UserId)
		end
		Players.PlayerAdded:Connect(joined)
		for _, p in Players:GetPlayers() do joined(p) end
		Players.PlayerRemoving:Connect(function(p) gate:left(p.UserId) end)
		task.spawn(function()
			while true do
				local ev = gate:tick()
				if ev == "start" then
					local here = {}
					for _, p in Players:GetPlayers() do
						if gate.present[p.UserId] then table.insert(here, p) end
					end
					hooks.onRunStart(gate.ticket, here)
				elseif ev == "close" then
					gate:sendHome(Players:GetPlayers(), {})
					break
				end
				task.wait(1)
			end
		end)
		-- Win, wipe or "Return to lobby": send whoever is here home as a crew.
		function api.finishRun()
			local list = {}
			for _, p in Players:GetPlayers() do table.insert(list, { player = p, userId = p.UserId }) end
			return gate:finish(list)
		end
		function api.heldSeats() return gate:heldSeats() end
		return api
	end

	-- HUB SERVER ------------------------------------------------------------------------
	local launcher = RunLauncher.new({ store = A.store, teleport = teleport, clock = clock, wait = task.wait, guid = A.guid, isStudio = studio })
	local mm = Matchmaker.new({ store = A.store, clock = clock, guid = A.guid, jobId = game.JobId ~= "" and game.JobId or "studio" })
	local crews = CrewReturn.new({ store = A.store, clock = clock })
	local parties = {} -- partyId -> { players, plan }

	Players.PlayerAdded:Connect(function(p)
		local data = p:GetJoinData()
		local td = data and data.TeleportData
		if type(td) == "table" and td.crew and hooks.onCrewReturn then
			local action = crews:arrive(p.UserId, td.crew)
			if action then hooks.onCrewReturn(p, action) end
		end
		local runId = launcher:activeRun(p.UserId)
		if runId then notify(p, "rejoin", { runId = runId }) end
	end)
	Players.PlayerRemoving:Connect(function(p)
		launcher:departed(p.UserId)
		crews:leaderGone(p.UserId)
		for id, party in parties do
			if table.find(party.players, p) then api.cancelQuick(id) end
		end
	end)
	TeleportService.TeleportInitFailed:Connect(function(p, result)
		local r = launcher:teleportFailed(p.UserId, A.TRANSIENT[result] == true)
		if r == "gave_up" then notify(p, "error", "Couldn't reach the tower. You're still in the lobby.") end
	end)

	-- Crew (or solo) start. plan = {tower, mode, curse}; roles[player] = role.
	-- Astra's Crews:launch() has already checked leader, ready and ticket revision.
	function api.launchCrew(players, plan, roles, crewId)
		local members = {}
		for _, p in players do table.insert(members, entry(p, roles[p], hooks.curseCap(p))) end
		local crew = { tower = plan.tower, mode = plan.mode, curse = plan.curse or 0, leader = players[1].UserId, members = members, crewId = crewId }
		local runId, err = launcher:launch(crew)
		if runId == "local" then
			hooks.onLocalLaunch(crew)
		elseif not runId then
			for _, p in players do notify(p, "error", err) end
		end
		return runId, err
	end

	-- Quick Play for a solo player or a crew of 2-3 (leader presses it).
	function api.quickPlay(players, plan, roles)
		local id = A.guid()
		local members = {}
		for _, p in players do table.insert(members, entry(p, roles[p], 0)) end
		local ok, err = mm:enqueue({ id = id, tower = plan.tower, mode = plan.mode, members = members })
		if not ok then
			for _, p in players do notify(p, "error", err) end
			return nil, err
		end
		parties[id] = { players = players, members = members, plan = plan }
		for _, p in players do notify(p, "queue", { partyId = id, since = 0 }) end
		return id
	end

	local function go(id, runId)
		local party = parties[id]
		parties[id] = nil
		if not party then return end
		for _, p in party.players do notify(p, "found", { runId = runId }) end
		local r = launcher:join(party.members, runId)
		if r == "local" then hooks.onLocalLaunch({ tower = party.plan.tower, mode = party.plan.mode, curse = 0, leader = party.members[1].userId, members = party.members, kind = "quick" }) end
	end

	function api.cancelQuick(id)
		if not parties[id] then return end
		local r = mm:cancel(id)
		if r == "cancelled" then
			for _, p in parties[id].players do notify(p, "queue", nil) end
			parties[id] = nil
		else
			go(id, r)
		end
	end

	function api.rejoin(p)
		local runId, err = launcher:rejoin(p, p.UserId)
		if not runId then notify(p, "error", err) end
	end

	task.spawn(function()
		while true do
			task.wait(C.QP_POLL)
			if next(parties) then
				for _, a in mm:poll() do go(a.partyId, a.runId) end
				for id, party in parties do
					local s = mm:searching(id)
					if s then for _, p in party.players do notify(p, "queue", { partyId = id, since = s }) end end
				end
			end
			crews:sweep()
		end
	end)

	return api
end

return HubService
