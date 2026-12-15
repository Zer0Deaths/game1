--!strict
-- GlyphOrbPreview: the sandbox's repeatable preview trigger and HUD.
-- ASCENSION DEMO ONLY.
--
-- Keys (Play in Studio, F5):
--   G   cast at your mouse (you are the attacker)
--   T   cast at the test pad (same spot every time: use it for recordings)
--   H   the demo Mage lobs one at YOU (you are the opponent: move to dodge)
--   R   auto-replay T every 2.5 s, toggle
--   1/2/3  quality: full / low / silhouette (the "before" look)
--   0   quality: follow your graphics slider again
--   B   show the TRUE hitbox (thin red circle drawn from GlyphOrbConfig),
--       to check the visible ring matches it
-- Cues come from the server; this script only asks for casts and draws.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GlyphOrbConfig = require(Shared:WaitForChild("GlyphOrbConfig"))
local GlyphOrbVfx = require(Shared:WaitForChild("GlyphOrbVfx"))
local GlyphOrbLayers = require(Shared:WaitForChild("GlyphOrbLayers"))
local ContentProvider = game:GetService("ContentProvider")
local remotes = ReplicatedStorage:WaitForChild("GlyphOrbRemotes")
local castRemote = remotes:WaitForChild("Cast") :: RemoteEvent
local cueRemote = remotes:WaitForChild("Cue") :: RemoteEvent

local player = Players.LocalPlayer
local mouse = player:GetMouse()

-- Cues ---------------------------------------------------------------------
local showHitbox = false
local hitboxParts: { BasePart } = {}

local function drawHitbox(at: Vector3)
	-- A ring of short thin segments exactly on RADIUS (not a texture).
	local n, r = 64, GlyphOrbConfig.RADIUS
	for i = 1, n do
		local a0, a1 = (i - 1) / n * math.pi * 2, i / n * math.pi * 2
		local p0 = at + Vector3.new(math.cos(a0) * r, 0.25, math.sin(a0) * r)
		local p1 = at + Vector3.new(math.cos(a1) * r, 0.25, math.sin(a1) * r)
		local seg = Instance.new("Part")
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CastShadow = false
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 40, 40)
		seg.Size = Vector3.new(0.08, 0.08, (p1 - p0).Magnitude)
		seg.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
		seg.Parent = workspace
		table.insert(hitboxParts, seg)
	end
	task.delay(GlyphOrbConfig.WINDUP + 0.8, function()
		for _, s in hitboxParts do
			s:Destroy()
		end
		table.clear(hitboxParts)
	end)
end

cueRemote.OnClientEvent:Connect(function(kind: string, a: any, b: any)
	if kind == "windup" then
		GlyphOrbVfx.play(a)
		if showHitbox then
			drawHitbox(a.target)
		end
	elseif kind == "impact" then
		local handle = GlyphOrbVfx.get(a)
		if handle then
			handle.impact(b)
		end
	end
end)

-- HUD ----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "GlyphOrbPreviewHud"
gui.ResetOnSpawn = false
local label = Instance.new("TextLabel")
label.BackgroundTransparency = 0.4
label.BackgroundColor3 = Color3.new(0, 0, 0)
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.GothamMedium
label.TextSize = 14
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
label.Position = UDim2.fromOffset(12, 12)
label.Size = UDim2.fromOffset(430, 170)
label.Parent = gui
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingTop = UDim.new(0, 6)
pad.Parent = label
gui.Parent = player:WaitForChild("PlayerGui")

local refresh: () -> ()

-- Preload every texture at join, and say loudly if any is missing: a
-- wrong rbxasset path draws NOTHING and raises no error.
local missing: { string } = {}
task.spawn(function()
	local ids = {}
	for _, id in (GlyphOrbLayers.TEXTURES :: { [string]: string }) do
		table.insert(ids, id)
	end
	ContentProvider:PreloadAsync(ids, function(id, status)
		if status ~= Enum.AssetFetchStatus.Success then
			table.insert(missing, id)
			warn("[GlyphOrb] texture failed to load:", id, status, "(see docs/SETUP.md)")
		end
	end)
	print(("[GlyphOrb] textures: %d of %d loaded"):format(#ids - #missing, #ids))
	refresh()
end)

local auto = false
refresh = function()
	label.Text = table.concat({
		"ASCENSION VFX DEMO: Glyph Orb (Mage skill)",
		"Demo-only Egyptian motif, placeholder numbers",
		("Radius %d studs, wind-up %.2f s"):format(GlyphOrbConfig.RADIUS, GlyphOrbConfig.WINDUP),
		"",
		"G cast at mouse    T cast at test pad    H Mage casts at you",
		("R auto-replay: %s    B true hitbox: %s"):format(auto and "ON" or "off", showHitbox and "ON" or "off"),
		("1 full  2 low  3 silhouette  0 auto    quality: %s"):format(GlyphOrbVfx.getQuality()),
		if #missing > 0 then ("TEXTURES MISSING: %d, see docs/SETUP.md"):format(#missing) else "",
	}, "\n")
end
refresh()

-- Input --------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.G then
		castRemote:FireServer("player", mouse.Hit.Position)
	elseif k == Enum.KeyCode.T then
		castRemote:FireServer("pad")
	elseif k == Enum.KeyCode.H then
		castRemote:FireServer("npc")
	elseif k == Enum.KeyCode.R then
		auto = not auto
		if auto then
			task.spawn(function()
				while auto do
					castRemote:FireServer("pad")
					task.wait(2.5)
				end
			end)
		end
	elseif k == Enum.KeyCode.B then
		showHitbox = not showHitbox
	elseif k == Enum.KeyCode.One then
		GlyphOrbVfx.setQuality("full")
	elseif k == Enum.KeyCode.Two then
		GlyphOrbVfx.setQuality("low")
	elseif k == Enum.KeyCode.Three then
		GlyphOrbVfx.setQuality("silhouette")
	elseif k == Enum.KeyCode.Zero then
		GlyphOrbVfx.setQuality(nil)
	end
	refresh()
end)
