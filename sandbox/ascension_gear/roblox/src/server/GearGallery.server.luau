--!nonstrict
-- Test place only: a gallery of the v2 gear in the world, plus a sword in your hand.
-- Rows = towers, columns = 4 kits x 5 rarities, each on a small plinth.

local Rep = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Model = require(Rep:WaitForChild("AscensionGear"):WaitForChild("GearModel"))
local manifest = Model.manifest
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new

local TOWERS = { "egypt", "norse", "greek", "japan" }
local KITS = { "sword", "shield", "mage_staff", "healer_staff" }
local gallery = Instance.new("Folder")
gallery.Name = "GearGallery"
gallery.Parent = workspace

for row, towerKey in TOWERS do
	local z = -20 - (row - 1) * 14
	local sign = Instance.new("Part")
	sign.Anchored = true
	sign.Size = V(6, 1.2, 0.4)
	sign.CFrame = C(-36, 6, z)
	sign.Color = Color3.fromRGB(40, 30, 70)
	sign.Parent = gallery
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = string.upper(towerKey)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local col = 0
	for _, kit in KITS do
		local variant = Model.variants(towerKey, kit)[1]
		for _, rarity in manifest.rarities do
			local x = -30 + col * 3.4
			local plinth = Instance.new("Part")
			plinth.Anchored = true
			plinth.Size = V(2.6, 1, 2.6)
			plinth.CFrame = C(x, 0.5, z)
			plinth.Material = Enum.Material.SmoothPlastic
			plinth.Color = Color3.fromRGB(70, 56, 110)
			plinth.Parent = gallery
			local tall = kit:find("staff") and 6.4 or 4.6
			Model.mount(gallery, { tower = towerKey, kit = kit, variant = variant, rarity = rarity },
				{ pose = C(x, 1 + tall / 2 + 0.2, z) * A(0, math.pi, 0), width = tall })
			col += 1
		end
		col += 0.6
	end
end

-- A legendary Norse longsword in every player's right hand.
local function arm(player)
	player.CharacterAdded:Connect(function(char)
		local hand = char:WaitForChild("RightHand", 10)
		if not hand then
			return
		end
		local grip = hand:FindFirstChild("RightGripAttachment")
		local origin = grip and C(grip.Position) or C(0, -hand.Size.Y * 0.38, 0)
		local variant = Model.variants("norse", "sword")[1]
		Model.mount(char, { tower = "norse", kit = "sword", variant = variant, rarity = "legendary" },
			{ hand = hand, pose = origin * C(0.04, 0, -0.18) * A(-0.43, -0.16, -0.15) })
	end)
end
Players.PlayerAdded:Connect(arm)
for _, p in Players:GetPlayers() do
	arm(p)
end
