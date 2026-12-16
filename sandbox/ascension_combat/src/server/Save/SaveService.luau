-- SaveService: the Roblox side of SaveStore. Loads a save when a player joins, autosaves,
-- releases on leave and on shutdown, kicks a player whose save opened on another server,
-- and grants Robux receipts once. Everything with rules in it lives in SaveStore and
-- SaveSchema (tested headless in Lune); this file only wires Roblox events to them.
--
-- Use (server only):
--   local Save = require(ServerScriptService.Server.Save.SaveService)
--   Save.start({ onLoaded = function(player, data) ... end })
--   local d = Save.data(player)          -- the live save table, edit it in place
--   Save.commit(player)                  -- write now and wait (after a chest open)
--   MarketplaceService.ProcessReceipt = function(info)
--       return Save.receipt(info, function(d) d.Cosmetics.owned["dye_gold"] = 1 end)
--   end
--
-- Studio: saves go to memory (lost on Stop) unless the place has "Enable Studio Access to
-- API Services" on AND workspace:SetAttribute("LiveSavesInStudio", true). Even then they
-- go to a separate "_Studio" store, so Studio tests never touch real players' saves.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local DataStoreService = game:GetService("DataStoreService")

local SaveStore = require(script.Parent.SaveStore)

local SaveService = {}

SaveService.STORE = "AscensionPlayers" -- new store, one key per player ("p" .. UserId)
SaveService.LEGACY = "Ascension_Egypt_v1" -- the live build's old store, read once per player
SaveService.AUTOSAVE = 60 -- seconds between saves of each player
SaveService.SHUTDOWN_LIMIT = 25 -- BindToClose gives 30 s in total

local store: any = nil
local started = false
local loading: { [Player]: boolean } = {}
local profiles: { [Player]: any } = {}
local config: any = {}

-- In-memory stand-in for a DataStore (Studio without API access).
local function memoryStore()
	local rows = {}
	local m = {}
	function m:UpdateAsync(key, fn)
		local new = fn(rows[key] and HttpService:JSONDecode(rows[key]) or nil)
		if new ~= nil then
			rows[key] = HttpService:JSONEncode(new)
		end
		return new
	end
	function m:GetAsync(key)
		return rows[key] and HttpService:JSONDecode(rows[key]) or nil
	end
	function m:RemoveAsync(key)
		rows[key] = nil
	end
	return m
end

local function kick(player: Player, why: string)
	if player.Parent == Players then
		player:Kick(why)
	end
end

local REASONS = {
	error = "Saves are down for a moment. Your progress is safe: please rejoin in a minute.",
	newer = "Ascension just updated. Please rejoin to get the new version.",
	corrupt = "Your save couldn't be read. It has NOT been changed. Please contact us.",
	busy = "Your save is already open. Please rejoin.",
}

local function onAdded(player: Player)
	if profiles[player] or loading[player] then
		return
	end
	loading[player] = true
	local profile, why = store:load(player.UserId)
	loading[player] = nil
	if not profile then
		kick(player, REASONS[why or "error"] or REASONS.error)
		return
	end
	if player.Parent ~= Players then
		-- left while loading
		store:release(profile)
		return
	end
	profile.onLost = function()
		profiles[player] = nil
		kick(player, "You joined Ascension on another server, so this one stopped saving.")
	end
	profiles[player] = profile
	player:SetAttribute("SaveLoaded", true)
	if config.onLoaded then
		config.onLoaded(player, profile.data, profile)
	end
end

local function onRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	if config.onReleasing then
		pcall(config.onReleasing, player, profile.data)
	end
	profiles[player] = nil
	store:release(profile)
end

function SaveService.start(options: any?)
	assert(not started, "SaveService.start called twice")
	started = true
	config = options or {}
	local studio = RunService:IsStudio()
	local live = not studio or workspace:GetAttribute("LiveSavesInStudio") == true
	local main, legacy
	local usingLive = live and game.GameId ~= 0
	if usingLive then
		local suffix = if studio then "_Studio" else ""
		main = DataStoreService:GetDataStore((config.store or SaveService.STORE) .. suffix)
		legacy = if config.legacy == false then nil
			else DataStoreService:GetDataStore((config.legacy or SaveService.LEGACY) .. suffix)
	else
		main = memoryStore()
		warn("[Save] Studio: saves are kept in memory only")
	end
	store = SaveStore.new({
		store = main,
		legacy = legacy,
		jobId = game.JobId,
		placeId = game.PlaceId,
		now = os.time,
		wait = task.wait,
		session = function()
			return HttpService:GenerateGUID(false)
		end,
		budget = if usingLive then function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
		end else nil,
		encode = function(v)
			return HttpService:JSONEncode(v)
		end,
		log = warn,
	})
	SaveService.store = store

	Players.PlayerAdded:Connect(onAdded)
	Players.PlayerRemoving:Connect(onRemoving)
	for _, p in Players:GetPlayers() do
		task.spawn(onAdded, p)
	end

	-- autosave: each player once per AUTOSAVE, spread across the minute
	task.spawn(function()
		while true do
			local list = {}
			for _, profile in profiles do
				table.insert(list, profile)
			end
			local gap = SaveService.AUTOSAVE / math.max(1, #list)
			if #list == 0 then
				task.wait(SaveService.AUTOSAVE)
			end
			for _, profile in list do
				if profile.active then
					task.spawn(store.save, store, profile)
				end
				task.wait(gap)
			end
		end
	end)

	game:BindToClose(function()
		local deadline = os.clock() + SaveService.SHUTDOWN_LIMIT
		local pending = 0
		for p in profiles do
			pending += 1
			task.spawn(function()
				onRemoving(p)
				pending -= 1
			end)
		end
		while (pending > 0 or next(loading) ~= nil) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

-- The live save table for a player, or nil while it's loading / after they left.
function SaveService.data(player: Player): { [string]: any }?
	local profile = profiles[player]
	return profile and profile.active and profile.data or nil
end

-- Waits (up to `timeout` s) for a player's save to load. Returns the data or nil.
function SaveService.waitFor(player: Player, timeout: number?): { [string]: any }?
	local limit = os.clock() + (timeout or 30)
	while not SaveService.data(player) and player.Parent == Players and os.clock() < limit do
		task.wait(0.1)
	end
	return SaveService.data(player)
end

-- Writes now and waits. True once the write has landed.
function SaveService.commit(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and store:commit(profile)
end

-- ProcessReceipt helper. `apply(data)` grants the look. Grants each purchase id once.
function SaveService.receipt(info: any, apply: ({ [string]: any }) -> ()): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local profile = player and profiles[player]
	if not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox retries on next join
	end
	if store:grant(profile, tostring(info.PurchaseId), apply) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

return SaveService
