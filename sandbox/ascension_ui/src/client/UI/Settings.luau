--!strict
-- Settings: the vault's minimum comfort settings plus two phone controls.
-- ASCENSION UI SANDBOX. Session only (the real game saves these per player).
--
-- Button size and left-handed layout are for thumbs; flashing, VFX density and
-- Reduce Motion come from the vault's Readability and Comfort Rules. Reduce
-- Motion starts from Roblox's own setting. There is no screen-shake slider
-- because Ascension never shakes your own camera.

local GuiService = game:GetService("GuiService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AscensionUI")
local Theme = require(Shared:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local C = Theme.colour

local Settings = {}

function Settings.new(gui: ScreenGui, onChanged: () -> ())
	local self = {}
	W.prefs.reducedMotion = GuiService.ReducedMotionEnabled

	local root = W.frame({ Parent = gui, Name = "Settings", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.4, Visible = false })
	W.new("TextButton", { Parent = root, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false })
	local panel = W.frame({ Parent = root, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(420, 330), BackgroundTransparency = W.alpha(0.04) }, { W.corner(16), W.stroke(C.line) })
	local uiScale = W.new("UIScale", { Parent = panel })
	W.text({ Parent = panel, Position = UDim2.fromOffset(20, 14), Size = UDim2.fromOffset(300, 30), Text = "Settings", TextSize = 24, Font = Theme.font.title })
	W.corner(8).Parent = W.button({ Parent = panel, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(36, 36), Text = "✕", TextSize = 18 }, function()
		root.Visible = false
	end)

	local rows: { { key: string, label: string, options: { string }, hint: string } } = {
		{ key = "buttonSize", label = "Button size", options = { "S", "M", "L" }, hint = "Size of the combat buttons" },
		{ key = "leftHanded", label = "Combat buttons", options = { "Right", "Left" }, hint = "Which thumb attacks" },
		{ key = "flashing", label = "Flashing effects", options = { "On", "Reduced", "Off" }, hint = "Big-hit and chest flashes" },
		{ key = "vfx", label = "Effects detail", options = { "High", "Low" }, hint = "Low keeps every telegraph" },
		{ key = "reducedMotion", label = "Reduce motion", options = { "Off", "On" }, hint = "Starts from your Roblox setting" },
	}

	local function current(key: string): string
		local v = (W.prefs :: any)[key]
		if key == "leftHanded" then
			return if v then "Left" else "Right"
		elseif key == "reducedMotion" then
			return if v then "On" else "Off"
		end
		return v
	end

	local function set(key: string, option: string)
		if key == "leftHanded" then
			W.prefs.leftHanded = option == "Left"
		elseif key == "reducedMotion" then
			W.prefs.reducedMotion = option == "On"
		else
			(W.prefs :: any)[key] = option
		end
	end

	local render: () -> ()
	render = function()
		for _, c in panel:GetChildren() do
			if c.Name == "Row" then
				c:Destroy()
			end
		end
		for i, row in rows do
			local r = W.frame({ Parent = panel, Name = "Row", Position = UDim2.fromOffset(20, 50 + (i - 1) * 54), Size = UDim2.new(1, -40, 0, 48), BackgroundTransparency = 1 })
			W.text({ Parent = r, Size = UDim2.fromOffset(170, 20), Text = row.label, TextSize = 14 })
			W.text({ Parent = r, Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(170, 14), Text = row.hint, TextSize = 10, Font = Theme.font.body, TextColor3 = C.mute })
			local opts = W.frame({ Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(200, 34), BackgroundTransparency = 1 })
			W.new("UIListLayout", { Parent = opts, FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 6) })
			for j, option in row.options do
				local on = current(row.key) == option
				W.corner(8).Parent = W.button({ Parent = opts, Size = UDim2.fromOffset(62, 34), Text = option, TextSize = 12, LayoutOrder = j, BackgroundColor3 = if on then C.lapis else C.night, TextColor3 = if on then C.white else C.mute }, function()
					set(row.key, option)
					render()
					onChanged()
				end)
			end
		end
	end

	function self.open()
		local size = gui.AbsoluteSize
		uiScale.Scale = math.min(size.X / 460, size.Y / 360, 2)
		render()
		root.Visible = true
	end

	return self
end

return Settings
