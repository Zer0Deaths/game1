--!strict
-- ShopServer: wallet, chests, Shard shop, equipment and the Robux receipt hook.
-- ASCENSION UI SANDBOX. Session only: nothing is saved, nothing is uploaded.
--
-- The server owns every number. The client asks ("open", "temple") and draws
-- what comes back; it never says what it won or what it costs.
--
-- Guardrail, enforced here and in Catalog.validate():
-- * Marks, Shards and keys only ever go UP from earning (floors, gods, quests)
--   and duplicates. No Robux code path touches them.
-- * ProcessReceipt can only grant cosmetics (Catalog.ROBUX_MAY_GRANT).
-- The currency is Ascension Marks (renamed from Ankhs, Jason 15 Dec).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")

local Shared = ReplicatedStorage:WaitForChild("AscensionUI")
local Catalog = require(Shared:WaitForChild("Catalog"))
local GearCatalog = require(Shared:WaitForChild("GearCatalog"))

local problems = Catalog.validate()
if #problems > 0 then
	error("[Shop] Catalog breaks the no-Robux-for-chests rule:\n" .. table.concat(problems, "\n"))
end

local remotes = ReplicatedStorage:FindFirstChild("AscensionUIRemotes") or Instance.new("Folder")
remotes.Name = "AscensionUIRemotes"
remotes.Parent = ReplicatedStorage
local shopFn = Instance.new("RemoteFunction")
shopFn.Name = "Shop"
shopFn.Parent = remotes
local changed = Instance.new("RemoteEvent")
changed.Name = "ShopChanged"
changed.Parent = remotes

type Profile = {
	marks: number,
	shards: number,
	keys: number, -- Gilded keys
	mythicKeys: number,
	pity: number, -- chests opened since the last Legendary or better
	gear: { [string]: number }, -- item id -> copies (always 1 once owned; extras become shards)
	equipped: { weapon: string?, armour: string? },
	cosmetics: { [string]: boolean },
	divine: number, -- Divine chests waiting to be opened
}

local profiles: { [Player]: Profile } = {}
local rng = Random.new()

local function newProfile(): Profile
	-- Sandbox starting wallet so every screen has something to show.
	return {
		marks = 5200,
		shards = 180,
		keys = 1,
		mythicKeys = 0,
		pity = 0,
		gear = {
			["egypt:sword:khopesh-wings-lotus:rare"] = 1,
			["egypt:healer_staff:ankh:epic"] = 1,
			["norse:sword:long-bar-lobed:common"] = 1,
			["greek:shield:aspis-laurel:rare"] = 1,
			["japan:mage_staff:magatama:legendary"] = 1,
			["egypt:armour:base:rare"] = 1,
		},
		equipped = { weapon = "egypt:sword:khopesh-wings-lotus:rare", armour = "egypt:armour:base:rare" },
		cosmetics = {},
		divine = 1,
	}
end

local function publish(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	player:SetAttribute("Marks", p.marks)
	player:SetAttribute("Shards", p.shards)
	player:SetAttribute("Keys", p.keys)
	player:SetAttribute("MythicKeys", p.mythicKeys)
	player:SetAttribute("Pity", p.pity)
	player:SetAttribute("DivineChests", p.divine)
	changed:FireClient(player)
end

local function grantGear(p: Profile, id: string): (boolean, number)
	if p.gear[id] then
		local item = GearCatalog.parse(id)
		local shards = item and Catalog.shardsForDuplicate[item.rarity] or 0
		p.shards += shards
		return true, shards
	end
	p.gear[id] = 1
	return false, 0
end

local function openChest(player: Player, p: Profile, chestId: string, payWith: string?): any
	local chest = Catalog.chest(chestId)
	if not chest then
		return { ok = false, reason = "No such chest" }
	end
	-- Pay: Marks, a key, or a Divine chest you earned. Never Robux.
	if chest.mythicKeys then
		if p.mythicKeys < chest.mythicKeys then
			return { ok = false, reason = "Mythic chests open with a Mythic key. Keys drop from god kills" }
		end
		p.mythicKeys -= chest.mythicKeys
	elseif chest.id == "divine" then
		if p.divine < 1 then
			return { ok = false, reason = "Earn Divine chests from Cursed gods and Weekly Trials" }
		end
		p.divine -= 1
	elseif payWith == "key" and chest.keys then
		if p.keys < chest.keys then
			return { ok = false, reason = "No Gilded keys. God kills can drop one" }
		end
		p.keys -= chest.keys
	else
		local price = chest.marks :: number
		if p.marks < price then
			return { ok = false, reason = `Need {price - p.marks} more Marks. Climb to earn them` }
		end
		p.marks -= price
	end

	local role = player:GetAttribute("Role") :: string?
	local id = GearCatalog.roll(rng, chest.odds, role)
	p.pity += 1
	local item = GearCatalog.parse(id) :: GearCatalog.Item
	if p.pity >= Catalog.PITY and item.rarity ~= "legendary" and item.rarity ~= "mythic" then
		-- Pity: upgrade this pull to Legendary.
		id = `{item.tower}:{item.kit}:{item.variant}:legendary`
		item = GearCatalog.parse(id) :: GearCatalog.Item
	end
	if item.rarity == "legendary" or item.rarity == "mythic" then
		p.pity = 0
	end
	local duplicate, shards = grantGear(p, id)
	publish(player)
	print(`[Shop] {player.Name} opened {chest.id}: {id}{duplicate and ` (duplicate, +{shards} shards)` or ""}`)
	return { ok = true, item = id, duplicate = duplicate, shards = shards }
end

local handlers: { [string]: (Player, Profile, ...any) -> any } = {}

function handlers.state(_player, p)
	return {
		gear = p.gear,
		equipped = p.equipped,
		cosmetics = p.cosmetics,
	}
end

function handlers.open(player, p, chestId: any, payWith: any)
	if typeof(chestId) ~= "string" then
		return { ok = false, reason = "Bad request" }
	end
	return openChest(player, p, chestId, if payWith == "key" then "key" else nil)
end

function handlers.shardBuy(player, p, id: any)
	if typeof(id) ~= "string" then
		return { ok = false, reason = "Bad request" }
	end
	local item = GearCatalog.parse(id)
	if not item then
		return { ok = false, reason = "No such item" }
	end
	if p.gear[id] then
		return { ok = false, reason = "You already own it" }
	end
	local price = Catalog.shardPrice[item.rarity]
	if p.shards < price then
		return { ok = false, reason = `Need {price - p.shards} more Shards` }
	end
	p.shards -= price
	p.gear[id] = 1
	publish(player)
	return { ok = true, item = id }
end

function handlers.equip(player, p, id: any)
	if typeof(id) ~= "string" or not p.gear[id] then
		return { ok = false, reason = "You don't own that" }
	end
	local item = GearCatalog.parse(id) :: GearCatalog.Item
	if item.slot == "weapon" then
		local role = player:GetAttribute("Role")
		if item.role ~= role then
			return { ok = false, reason = `That's {item.role} gear. Switch role in the hub to use it` }
		end
		p.equipped.weapon = id
	else
		p.equipped.armour = id
	end
	publish(player)
	return { ok = true }
end

-- Robux: direct cosmetics and the pass. The prompt is the only thing the
-- client starts; the grant happens in ProcessReceipt below.
function handlers.robux(player, _p, id: any)
	local item = typeof(id) == "string" and Catalog.robuxItem(id) or nil
	if not item then
		return { ok = false, reason = "No such item" }
	end
	if not item.productId then
		return { ok = false, reason = "Sandbox: no Developer Product set up yet. Nothing was charged" }
	end
	MarketplaceService:PromptProductPurchase(player, item.productId)
	return { ok = true, prompted = true }
end

-- Sandbox only: stand-in for clearing a floor or beating a god.
function handlers.earn(player, p, what: any)
	if not RunService:IsStudio() then
		return { ok = false, reason = "Studio only" }
	end
	if what == "floor" then
		p.marks += 20
	elseif what == "god" then
		p.marks += 150
		p.keys += 1
		p.mythicKeys += 1 -- sandbox: real drops are rare (Reward Chests note)
	elseif what == "cursed" then
		p.divine += 1
	end
	publish(player)
	return { ok = true }
end

shopFn.OnServerInvoke = function(player: Player, action: any, ...: any)
	local p = profiles[player]
	local handler = typeof(action) == "string" and handlers[action] or nil
	if not p or not handler then
		return { ok = false, reason = "Bad request" }
	end
	return handler(player, p, ...)
end

-- Receipts: cosmetics only. Never Marks, keys, Shards, chests or gear.
MarketplaceService.ProcessReceipt = function(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local p = player and profiles[player]
	if not p then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local all = table.clone(Catalog.robuxFeatured)
	table.insert(all, Catalog.ascentPass :: any)
	for _, item in all do
		if item.productId == receipt.ProductId then
			assert(Catalog.ROBUX_MAY_GRANT[item.kind], "Robux may not grant " .. item.kind)
			p.cosmetics[item.id] = true
			publish(player :: Player)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	for _, bundle in Catalog.bundles do
		if bundle.productId == receipt.ProductId then
			for _, item in bundle.contents do
				assert(Catalog.ROBUX_MAY_GRANT[item.kind], "Robux may not grant " .. item.kind)
			end
			p.cosmetics[bundle.id] = true
			publish(player :: Player)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

Players.PlayerAdded:Connect(function(player)
	profiles[player] = newProfile()
	publish(player)
end)
Players.PlayerRemoving:Connect(function(player)
	profiles[player] = nil
end)
for _, player in Players:GetPlayers() do
	profiles[player] = newProfile()
	publish(player)
end
