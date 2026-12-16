--!nonstrict
-- Test place only: the store/bag/chest-reveal view of the v2 gear.
-- A grid of ViewportFrames like Astra's Exhibit.preview: rows = kits, columns = rarities.
--   1-4  switch tower (Egypt, Norse, Greek, Japan)
--   L    toggle lighting: v2 values vs Astra's current values (to see the difference)
--   G    show / hide the grid (then walk the world gallery)

local Rep = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local Players = game:GetService("Players")
local Model = require(Rep:WaitForChild("AscensionGear"):WaitForChild("GearModel"))
local manifest = Model.manifest
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles

local TOWERS = { "egypt", "norse", "greek", "japan" }
local KITS = { "sword", "shield", "mage_staff", "healer_staff" }
-- v2: the old values (Ambient 164,167,189 + LightColor 255,242,220) add up to
-- 1.6x, so every light colour clipped to white and the shading was lost.
local LIGHTING = {
	v2 = { ambient = Color3.fromRGB(115, 112, 135), light = Color3.fromRGB(165, 158, 145) },
	astra = { ambient = Color3.fromRGB(164, 167, 189), light = Color3.fromRGB(255, 242, 220) },
}
local mode, towerIndex = "v2", 2

local gui = Instance.new("ScreenGui")
gui.Name = "GearViewer"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = Color3.fromRGB(110, 60, 220)
back.Parent = gui
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 50)
title.BackgroundTransparency = 1
title.Font = Enum.Font.FredokaOne
title.TextSize = 30
title.TextColor3 = Color3.new(1, 1, 1)
title.Parent = back
local grid = Instance.new("Frame")
grid.Size = UDim2.new(1, -40, 1, -70)
grid.Position = UDim2.fromOffset(20, 60)
grid.BackgroundTransparency = 1
grid.Parent = back
local layout = Instance.new("UIGridLayout")
layout.CellSize = UDim2.new(0.2, -8, 0.25, -8)
layout.CellPadding = UDim2.fromOffset(8, 8)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = grid

local frames = {}
local function rebuild()
	for _, f in frames do
		f:Destroy()
	end
	table.clear(frames)
	local towerKey = TOWERS[towerIndex]
	title.Text = ("%s  |  lighting: %s  |  1-4 tower, L lighting, G hide"):format(string.upper(towerKey), mode)
	local order = 0
	for _, kit in KITS do
		local variant = Model.variants(towerKey, kit)[1]
		for _, rarity in manifest.rarities do
			order += 1
			local card = Instance.new("Frame")
			card.LayoutOrder = order
			card.BackgroundColor3 = Color3.fromRGB(150, 100, 255)
			card.Parent = grid
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
			local vp = Instance.new("ViewportFrame")
			vp.Size = UDim2.fromScale(1, 1)
			vp.BackgroundTransparency = 1
			vp.Ambient = LIGHTING[mode].ambient
			vp.LightColor = LIGHTING[mode].light
			vp.LightDirection = V(0.5, -0.65, 0.8)
			vp.Parent = card
			local cam = Instance.new("Camera")
			cam.FieldOfView = 28
			cam.CFrame = CFrame.lookAt(V(2.9, 1.1, -15), Vector3.zero)
			cam.Parent = vp
			vp.CurrentCamera = cam
			local wide = kit == "shield"
			Model.mount(vp, { tower = towerKey, kit = kit, variant = variant, rarity = rarity },
				{ pose = A(0, 0, wide and 0 or 0.41), width = wide and 6.55 or 7.2, noShadow = true })
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, 0, 0, 22)
			label.Position = UDim2.new(0, 0, 1, -24)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.FredokaOne
			label.TextSize = 18
			label.TextColor3 = Color3.new(1, 1, 1)
			label.Text = string.upper(rarity)
			label.Parent = card
			local t = math.random() * 3
			local spin = Run.RenderStepped:Connect(function(dt)
				t += dt
				local a = 0.23 + 0.46 * math.sin(t * 0.82)
				cam.CFrame = CFrame.lookAt(V(15 * math.sin(a), 1.15, -15 * math.cos(a)), Vector3.zero)
			end)
			card.Destroying:Connect(function()
				spin:Disconnect()
			end)
			table.insert(frames, card)
		end
	end
end

UIS.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local k = input.KeyCode
	local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4 })[k]
	if n then
		towerIndex = n
		rebuild()
	elseif k == Enum.KeyCode.L then
		mode = mode == "v2" and "astra" or "v2"
		rebuild()
	elseif k == Enum.KeyCode.G then
		back.Visible = not back.Visible
	end
end)
rebuild()
