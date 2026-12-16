-- Opens every shop page with sandbox data and prints the GUI trees as JSON.
local Shop = require({ __module = "Shop" })
local gui = Instance.new("ScreenGui")
for k, v in { Marks = 5200, Shards = 340, Keys = 1, MythicKeys = 0, Pity = 12, DivineChests = 1, Role = "Healer" } do
	PLAYER:SetAttribute(k, v)
end
local gear = {}
for _, id in STARTING_GEAR do
	gear[id] = true
end
local state = { gear = gear, equipped = { weapon = "egypt:healer_staff:ankh:epic", armour = "egypt:armour:base:rare" }, cosmetics = { title_unbowed = true } }
local api = {
	invoke = function(action)
		if action == "state" then
			return state
		elseif action == "open" then
			return { ok = true, item = "egypt:healer_staff:ankh:legendary", duplicate = false }
		end
		return { ok = false, reason = "sandbox" }
	end,
	toast = function() end,
	onClose = function() end,
}
local shop = Shop.new(gui, api)
local out = {}
for _, p in { "featured", "pass", "vip", "chests", "shards", "bag" } do
	shop.open(p)
	if p == "bag" then
		-- tap the second item so the detail card shows something
		local n = 0
		for _, d in gui:GetDescendants() do
			if d.ClassName == "TextButton" and d.Parent and d.Parent.ClassName == "ScrollingFrame" then
				n += 1
				if n == 2 then
					fire(d, "Activated")
					break
				end
			end
		end
	end
	table.insert(out, '"' .. p .. '":' .. dump(gui))
end
shop.open("chests")
shop.openChest("gilded")
table.insert(out, '"reveal":' .. dump(gui))
print("{" .. table.concat(out, ",") .. "}")
