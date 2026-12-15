--!strict
-- Controls: touch buttons, keyboard and gamepad mapped to the 4 combat buttons plus
-- lock-on. ASCENSION COMBAT SANDBOX.
--
-- Layout follows the GDD: move stick on the left (Roblox's own thumbstick), Attack,
-- Dodge, Skill, Ultimate on the right, plus a small Lock button. Hold works on every
-- input (press and release are separate events), which Attack needs for heavies.
-- The UI sandbox (PR 67) has the polished action cluster; it can call the same
-- onPress/onRelease callbacks and drop this file.
--
--   Keyboard: Left mouse or F = Attack (hold = heavy) · Q or Shift = Dodge · E = Skill
--             R = Ultimate · Tab = switch target · T = lock on/off
--   Gamepad:  X = Attack · B = Dodge · Y = Skill · R1 = Ultimate · R3 = switch · L3 = lock off

local UserInputService = game:GetService("UserInputService")

local Controls = {}

export type Callbacks = {
	onPress: (button: string) -> (),
	onRelease: (button: string) -> (),
	onSwitch: () -> (),
	onUnlock: () -> (),
	onRole: (role: string) -> (),
}

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.F] = "attack",
	[Enum.KeyCode.Q] = "dodge",
	[Enum.KeyCode.LeftShift] = "dodge",
	[Enum.KeyCode.E] = "skill",
	[Enum.KeyCode.R] = "ult",
	[Enum.KeyCode.ButtonX] = "attack",
	[Enum.KeyCode.ButtonB] = "dodge",
	[Enum.KeyCode.ButtonY] = "skill",
	[Enum.KeyCode.ButtonR1] = "ult",
}

local ROLE_COLOURS = {
	Warrior = Color3.fromHex("FF9F1C"),
	Mage = Color3.fromHex("6C5CFF"),
	Shield = Color3.fromHex("1FD1C1"),
	Healer = Color3.fromHex("2EE27A"),
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(radius, 0)
	c.Parent = parent
end

function Controls.new(gui: ScreenGui, cb: Callbacks)
	local self = { buttons = {} :: { [string]: any } }

	-- touch cluster (only on touch devices; keyboard players don't need it)
	local cluster = Instance.new("Frame")
	cluster.Name = "ActionCluster"
	cluster.BackgroundTransparency = 1
	cluster.AnchorPoint = Vector2.new(1, 1)
	cluster.Position = UDim2.new(1, -24, 1, -24)
	cluster.Size = UDim2.fromOffset(260, 240)
	cluster.Visible = UserInputService.TouchEnabled
	cluster.Parent = gui

	local function button(name: string, text: string, pos: UDim2, size: number, colour: Color3)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = pos
		b.Size = UDim2.fromOffset(size, size)
		b.BackgroundColor3 = colour
		b.BackgroundTransparency = 0.15
		b.AutoButtonColor = false
		b.Font = Enum.Font.GothamBlack
		b.TextScaled = true
		b.Text = text
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = cluster
		corner(b, 0.5)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.28, 0)
		pad.PaddingBottom = UDim.new(0.28, 0)
		pad.PaddingLeft = UDim.new(0.12, 0)
		pad.PaddingRight = UDim.new(0.12, 0)
		pad.Parent = b
		-- cooldown shade fills from the top and drains
		local shade = Instance.new("Frame")
		shade.Name = "Cooldown"
		shade.BackgroundColor3 = Color3.new(0, 0, 0)
		shade.BackgroundTransparency = 0.45
		shade.Size = UDim2.fromScale(1, 0)
		shade.Position = UDim2.fromScale(0, 0)
		shade.BorderSizePixel = 0
		shade.ZIndex = 2
		shade.Parent = b
		-- shade must ignore the padding: parent it to a sibling holder instead
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(size, size)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = pos
		holder.ZIndex = 3
		holder.Active = false
		holder.Parent = cluster
		corner(holder, 0.5)
		shade.Parent = holder
		holder.ClipsDescendants = true
		return b, shade
	end

	local defs = {
		{ "attack", "ATK", UDim2.fromOffset(185, 165), 110, Color3.fromRGB(60, 52, 70) },
		{ "dodge", "DODGE", UDim2.fromOffset(70, 190), 76, Color3.fromRGB(60, 60, 60) },
		{ "skill", "SKILL", UDim2.fromOffset(105, 95), 76, Color3.fromRGB(70, 70, 90) },
		{ "ult", "ULT", UDim2.fromOffset(200, 50), 76, Color3.fromRGB(110, 90, 40) },
	}
	for _, d in defs do
		local name = d[1] :: string
		local b, shade = button(name, d[2] :: string, d[3] :: UDim2, d[4] :: number, d[5] :: Color3)
		self.buttons[name] = { button = b, shade = shade }
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				b.BackgroundTransparency = 0
				cb.onPress(name)
			end
		end)
		b.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				b.BackgroundTransparency = 0.15
				cb.onRelease(name)
			end
		end)
	end
	-- Lock: tap = lock nearest / switch; hold 0.5 s = unlock
	local lock, _ = button("lock", "LOCK", UDim2.fromOffset(30, 95), 52, Color3.fromRGB(40, 40, 40))
	self.lockButton = lock
	local lockDown = 0
	lock.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			lockDown = os.clock()
		end
	end)
	lock.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if os.clock() - lockDown > 0.5 then
				cb.onUnlock()
			else
				cb.onSwitch()
			end
		end
	end)

	-- role picker (sandbox only)
	local roles = Instance.new("Frame")
	roles.Name = "RolePicker"
	roles.BackgroundTransparency = 1
	roles.AnchorPoint = Vector2.new(1, 0)
	roles.Position = UDim2.new(1, -12, 0, 12)
	roles.Size = UDim2.fromOffset(4 * 92, 36)
	roles.Parent = gui
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 6)
	list.Parent = roles
	for _, role in { "Warrior", "Mage", "Shield", "Healer" } do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(86, 36)
		b.BackgroundColor3 = ROLE_COLOURS[role]
		b.Font = Enum.Font.GothamBold
		b.TextSize = 16
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = role
		b.Parent = roles
		corner(b, 0.25)
		b.Activated:Connect(function()
			cb.onRole(role)
		end)
	end

	-- keyboard, mouse, gamepad
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			cb.onPress("attack")
		elseif input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.ButtonR3 then
			cb.onSwitch()
		elseif input.KeyCode == Enum.KeyCode.T or input.KeyCode == Enum.KeyCode.ButtonL3 then
			cb.onUnlock()
		else
			local b = KEYS[input.KeyCode]
			if b then
				cb.onPress(b)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			cb.onRelease("attack")
		else
			local b = KEYS[input.KeyCode]
			if b then
				cb.onRelease(b)
			end
		end
	end)

	function self.setCooldown(name: string, remaining: number, total: number)
		local entry = self.buttons[name]
		if entry then
			entry.shade.Size = UDim2.fromScale(1, math.clamp(remaining / math.max(total, 0.01), 0, 1))
		end
	end
	function self.setUlt(pct: number)
		local entry = self.buttons.ult
		if entry then
			entry.shade.Size = UDim2.fromScale(1, 1 - math.clamp(pct / 100, 0, 1))
			entry.button.BackgroundColor3 = if pct >= 100 then Color3.fromRGB(255, 200, 60) else Color3.fromRGB(110, 90, 40)
		end
	end
	function self.setLocked(on: boolean)
		self.lockButton.BackgroundColor3 = if on then Color3.fromRGB(200, 200, 200) else Color3.fromRGB(40, 40, 40)
		self.lockButton.TextColor3 = if on then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
	end
	return self
end

return Controls
