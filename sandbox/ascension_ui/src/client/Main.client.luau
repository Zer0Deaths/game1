--!strict
-- Main: starts the Ascension UI sandbox on the client.
-- ASCENSION UI SANDBOX ONLY. Wires the HUD, shop and settings to the
-- sandbox server (ShopServer + CombatDemo). In the real game, swap `send`
-- and `invoke` for the real remotes; the UI modules don't change.
--
-- Keys: F hold = heavy, E skill, R ult, Q dodge, Tab switch target,
--       B bag, M shop (hub only), H hub/combat. Gamepad: R2, X, Y, B, R3.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local UI = script.Parent:WaitForChild("UI")
local Hud = require(UI:WaitForChild("Hud"))
local Shop = require(UI:WaitForChild("Shop"))
local Settings = require(UI:WaitForChild("Settings"))
local W = require(UI:WaitForChild("Widgets"))
local Theme = require(ReplicatedStorage:WaitForChild("AscensionUI"):WaitForChild("Theme"))

local remotes = ReplicatedStorage:WaitForChild("AscensionUIRemotes")
local combat = remotes:WaitForChild("Combat") :: RemoteEvent
local shopFn = remotes:WaitForChild("Shop") :: RemoteFunction
local shopChanged = remotes:WaitForChild("ShopChanged") :: RemoteEvent

local playerGui = player:WaitForChild("PlayerGui")

local function screen(name: string, order: number): ScreenGui
	return W.new("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, -- keep clear of notches and the home bar
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
end

local hudGui = screen("AscensionHud", 1)
local shopGui = screen("AscensionShop", 5)
local settingsGui = screen("AscensionSettings", 6)
local toastGui = screen("AscensionToast", 10)

-- Toast: one line of feedback ("Need 120 more Marks"), bottom centre.
local toast = W.text({ Parent = toastGui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -60), Size = UDim2.fromOffset(520, 36), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, TextStrokeTransparency = 0.3 })
toast.BackgroundTransparency = 0.2
toast.BackgroundColor3 = Theme.colour.ink
W.corner(10).Parent = toast
local toastToken = 0
local function showToast(text: string)
	toastToken += 1
	local mine = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(2.6, function()
		if toastToken == mine then
			toast.Visible = false
		end
	end)
end

local function invoke(action: string, ...: any): any
	local ok, res = pcall(shopFn.InvokeServer, shopFn, action, ...)
	if not ok then
		return { ok = false, reason = "The shop didn't answer. Try again." }
	end
	return res
end

local shop: any
local settings: any

local hud = Hud.new(hudGui, {
	send = function(action: string, arg: any?)
		combat:FireServer(action, arg)
	end,
	openShop = function(tab: string?)
		shop.open(tab)
	end,
	openSettings = function()
		settings.open()
	end,
	earn = function(what: string)
		invoke("earn", what)
	end,
	toast = showToast,
})

shop = Shop.new(shopGui, {
	invoke = invoke,
	toast = showToast,
	onClose = function() end,
})

settings = Settings.new(settingsGui, function()
	hud.fit()
end)

shopChanged.OnClientEvent:Connect(function()
	shop.refresh()
end)
player:GetAttributeChangedSignal("Role"):Connect(function()
	shop.refresh()
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local hub = player:GetAttribute("Mode") == "Hub"
	if input.KeyCode == Enum.KeyCode.H then
		combat:FireServer("mode", if hub then "Combat" else "Hub")
	elseif input.KeyCode == Enum.KeyCode.B then
		if shop.isOpen() then
			shop.close()
		else
			shop.open("bag")
		end
	elseif input.KeyCode == Enum.KeyCode.M and hub then
		if shop.isOpen() then
			shop.close()
		else
			shop.open("chests")
		end
	end
end)

-- Leaving the hub closes the shop: chests are opened in the hub, in public.
player:GetAttributeChangedSignal("Mode"):Connect(function()
	if player:GetAttribute("Mode") ~= "Hub" and shop.isOpen() then
		shop.close()
	end
end)

print("[AscensionUI] HUD ready. H = hub/combat, B = bag, M = shop (hub)")
