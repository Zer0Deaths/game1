-- Minimal Roblox GUI stand-ins so the real shop code can run in the plain `luau` CLI.
-- Instances record their properties and children; dump() writes the tree as JSON for
-- tools/preview/render.js to draw. Only what the UI modules use is here.

local function readonly(t) return t end

-- Datatypes -------------------------------------------------------------------------
UDim = {}
function UDim.new(s, o) return { __t = "UDim", Scale = s or 0, Offset = o or 0 } end
UDim2 = {}
function UDim2.new(xs, xo, ys, yo) return { __t = "UDim2", X = UDim.new(xs, xo), Y = UDim.new(ys, yo) } end
function UDim2.fromScale(x, y) return UDim2.new(x, 0, y, 0) end
function UDim2.fromOffset(x, y) return UDim2.new(0, x, 0, y) end
Vector2 = {}
function Vector2.new(x, y) return { __t = "Vector2", X = x or 0, Y = y or 0 } end
Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
CFrame = { new = function(...) return { ... } end }
Color3 = {}
function Color3.new(r, g, b) return { __t = "Color3", R = r, G = g, B = b } end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function Color3.fromHex(h)
	h = h:gsub("#", "")
	return Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16))
end
ColorSequenceKeypoint = { new = function(t, c) return { Time = t, Value = c } end }
ColorSequence = {}
function ColorSequence.new(a, b)
	if a.__t == "Color3" then
		b = b or a
		return { __t = "ColorSequence", Keypoints = { ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, b) } }
	end
	return { __t = "ColorSequence", Keypoints = a }
end
NumberSequenceKeypoint = { new = function(t, v) return { Time = t, Value = v } end }
NumberSequence = {}
function NumberSequence.new(a, b)
	if type(a) == "number" then
		return { __t = "NumberSequence", Keypoints = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b or a) } }
	end
	return { __t = "NumberSequence", Keypoints = a }
end
Font = { new = function(family, weight, style) return { __t = "Font", Family = family, Weight = weight and weight.Name, Style = style and style.Name } end }
TweenInfo = { new = function(...) return {} end }
Random = { new = function(seed)
	local s = seed or 1
	local function nxt()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
	return {
		NextNumber = function(_, a, b) local r = nxt() if a then return a + (b - a) * r end return r end,
		NextInteger = function(_, a, b) return a + math.floor(nxt() * (b - a + 1)) end,
	}
end }

local enumCache = {}
Enum = setmetatable({}, { __index = function(_, typ)
	enumCache[typ] = enumCache[typ] or setmetatable({}, { __index = function(t, name)
		local v = { __t = "Enum", EnumType = typ, Name = name }
		rawset(t, name, v)
		return v
	end })
	return enumCache[typ]
end })

-- Signals ---------------------------------------------------------------------------
local function signal()
	local s = { handlers = {} }
	function s:Connect(fn) table.insert(self.handlers, fn) return { Disconnect = function() end } end
	function s:Fire(...) for _, fn in self.handlers do fn(...) end end
	return s
end

-- Instances -------------------------------------------------------------------------
local DEFAULTS = {
	GuiObject = { Visible = true, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(163, 162, 165), Size = UDim2.new(0, 0, 0, 0), Position = UDim2.new(0, 0, 0, 0), AnchorPoint = Vector2.new(0, 0), Rotation = 0, ZIndex = 1, LayoutOrder = 0, ClipsDescendants = false },
	Text = { Text = "Label", TextSize = 14, TextColor3 = Color3.fromRGB(27, 42, 53), TextTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false, TextScaled = false, Font = Enum.Font.Legacy },
	UIStroke = { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual },
	UICorner = { CornerRadius = UDim.new(0, 8) },
	UIGradient = { Rotation = 0, Color = ColorSequence.new(Color3.new(1, 1, 1)), Transparency = NumberSequence.new(0) },
	UIListLayout = { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Top },
	UIGridLayout = { CellSize = UDim2.fromOffset(100, 100), CellPadding = UDim2.fromOffset(5, 5) },
	UIScale = { Scale = 1 },
}
local GUI = { Frame = true, TextLabel = true, TextButton = true, ImageLabel = true, ScrollingFrame = true, CanvasGroup = true, ScreenGui = true }
local TEXT = { TextLabel = true, TextButton = true }

local Inst = {}
local order = 0

local methods = {}
function methods:GetChildren() return table.clone(rawget(self, "__children")) end
function methods:GetDescendants()
	local out = {}
	local function walk(i) for _, c in rawget(i, "__children") do table.insert(out, c) walk(c) end end
	walk(self)
	return out
end
function methods:ClearAllChildren()
	for _, c in table.clone(rawget(self, "__children")) do c.Parent = nil end
end
function methods:Destroy() self.Parent = nil end
function methods:IsA(cls)
	local c = rawget(self, "ClassName")
	if c == cls then return true end
	if cls == "GuiObject" or cls == "GuiBase2d" then return GUI[c] == true and c ~= "ScreenGui" end
	return false
end
function methods:FindFirstChildOfClass(cls)
	for _, c in rawget(self, "__children") do if rawget(c, "ClassName") == cls then return c end end
	return nil
end
function methods:FindFirstChild(name)
	for _, c in rawget(self, "__children") do if c.Name == name then return c end end
	return nil
end
function methods:WaitForChild(name) return self:FindFirstChild(name) end
function methods:GetPropertyChangedSignal() return signal() end
function methods:GetAttribute(k) return rawget(self, "__attrs")[k] end
function methods:SetAttribute(k, v) rawget(self, "__attrs")[k] = v end

local mt = {}
mt.__index = function(self, k)
	if methods[k] then return methods[k] end
	local props = rawget(self, "__props")
	local v = props[k]
	if v ~= nil then return v end
	if k == "TextBounds" then
		local text = props.Text or ""
		return Vector2.new(utf8.len(text) * (props.TextSize or 14) * 0.62, props.TextSize or 14)
	end
	if k == "AbsoluteSize" then return Vector2.new(900, 420) end
	if k == "InputBegan" or k == "InputEnded" or k == "Activated" or k == "MouseButton1Click" then
		local s = signal()
		props[k] = s
		return s
	end
	return nil
end
mt.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "__parent")
		if old then
			local kids = rawget(old, "__children")
			for i, c in kids do if c == self then table.remove(kids, i) break end end
		end
		rawset(self, "__parent", v)
		if v then table.insert(rawget(v, "__children"), self) end
		return
	end
	rawget(self, "__props")[k] = v
end

Instance = {}
function Instance.new(cls)
	order += 1
	local props = { Name = cls }
	local function apply(d) for k, v in d do props[k] = v end end
	if GUI[cls] then apply(DEFAULTS.GuiObject) end
	if TEXT[cls] then apply(DEFAULTS.Text) end
	if cls == "TextButton" then props.Text = "Button" end
	if DEFAULTS[cls] then apply(DEFAULTS[cls]) end
	return setmetatable({ ClassName = cls, __props = props, __children = {}, __attrs = {}, __order = order }, mt)
end
-- Parent is read through __parent.
local baseIndex = mt.__index
mt.__index = function(self, k)
	if k == "Parent" then return rawget(self, "__parent") end
	return baseIndex(self, k)
end

-- Services and modules ----------------------------------------------------------------
__mods = {}
__loaders = {}
local function moduleRef(name) return { __module = name } end
local folder = setmetatable({}, { __index = function(_, k)
	if k == "WaitForChild" or k == "FindFirstChild" then return function(_, name) return moduleRef(name) end end
	return moduleRef(k)
end })
function require(ref)
	local name = ref.__module
	if __mods[name] == nil then
		__mods[name] = __loaders[name]({ Parent = folder })
	end
	return __mods[name]
end

local player = Instance.new("Player")
local services = {
	Players = { LocalPlayer = player },
	ReplicatedStorage = { WaitForChild = function() return folder end },
	GuiService = { ReducedMotionEnabled = true, PreferredTransparency = 1 }, -- snap tweens to their end state
	TweenService = { Create = function(_, inst, _, goal) return { Play = function() for k, v in goal do inst[k] = v end end } end },
}
game = { GetService = function(_, name) return services[name] end }
task = { delay = function() end, spawn = function(fn, ...) fn(...) end, wait = function() end }

-- JSON dump ---------------------------------------------------------------------------
local function esc(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
		return string.format("\\u%04x", string.byte(c))
	end) .. '"'
end
local function enc(v)
	local t = type(v)
	if t == "string" then return esc(v) end
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "0" end
		return string.format("%.6g", v)
	end
	if t == "boolean" then return tostring(v) end
	if t == "table" then
		if rawget(v, "__props") then return "null" end -- instance reference
		if v.__t == "Enum" then return esc(v.Name) end
		if v.handlers then return "null" end
		if #v > 0 then
			local parts = {}
			for _, x in v do table.insert(parts, enc(x)) end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local parts = {}
		for k, x in v do
			if type(k) == "string" and type(x) ~= "function" then table.insert(parts, esc(k) .. ":" .. enc(x)) end
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end
function dump(inst)
	local props = {}
	for k, v in rawget(inst, "__props") do
		if type(v) ~= "function" and not (type(v) == "table" and v.handlers) then props[k] = v end
	end
	local kids = {}
	for _, c in rawget(inst, "__children") do table.insert(kids, dump(c)) end
	return '{"class":' .. esc(rawget(inst, "ClassName")) .. ',"props":' .. enc(props) .. ',"children":[' .. table.concat(kids, ",") .. "]}"
end
function fire(inst, name) local s = rawget(inst, "__props")[name] if s then s:Fire() end end
PLAYER = player
