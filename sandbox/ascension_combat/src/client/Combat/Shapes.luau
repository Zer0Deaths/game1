--!strict
-- Shapes: draws a Hitbox.Shape on the floor with flat parts. ASCENSION COMBAT SANDBOX.
-- Used by the placeholder VFX and enemy telegraphs, so what you see is exactly the
-- shape the server tests (same numbers, same rank scaling). Astra's real VFX should
-- keep using Hitbox data for sizes so the rule holds.

local Shapes = {}

local FLOOR_Y = 0.08

local function newPart(class: string, parent: Instance, colour: Color3, transparency: number): BasePart
	local p = Instance.new(class) :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Transparency = transparency
	p.Parent = parent
	return p
end

-- One triangle from two wedges (thin, on the floor).
local function triangle(a: Vector3, b: Vector3, c: Vector3, parent: Instance, colour: Color3, transparency: number)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	if ac:Cross(ab).Magnitude < 1e-6 then
		return
	end
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local w1 = newPart("WedgePart", parent, colour, transparency)
	w1.Size = Vector3.new(0.05, height, math.abs(ab:Dot(back)))
	w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
	local w2 = newPart("WedgePart", parent, colour, transparency)
	w2.Size = Vector3.new(0.05, height, math.abs(ac:Dot(back)))
	w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
end

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.new(0, 0, -1)
end

-- Draw `shape` into a new Model. `scale` (0..1) shrinks it for "closing" timers.
function Shapes.draw(shape: any, origin: Vector3, facing: Vector3, center: Vector3, colour: Color3, transparency: number, scale: number?, reach: number?): Model
	local m = Instance.new("Model")
	m.Name = "Shape"
	local s = scale or 1
	local r = reach or 1
	local f = flatUnit(facing)
	local o = Vector3.new(origin.X, FLOOR_Y, origin.Z)
	if shape.forward then
		o += f * shape.forward
	end
	if shape.kind == "circle" then
		local p = newPart("Part", m, colour, transparency)
		;(p :: Part).Shape = Enum.PartType.Cylinder
		local d = shape.radius * 2 * s
		p.Size = Vector3.new(0.06, d, d)
		p.CFrame = CFrame.new(center.X, FLOOR_Y, center.Z) * CFrame.Angles(0, 0, math.pi / 2)
	elseif shape.kind == "line" then
		local len = shape.length * r * s
		local p = newPart("Part", m, colour, transparency)
		p.Size = Vector3.new(shape.width, 0.06, len)
		p.CFrame = CFrame.lookAt(o + f * (len / 2), o + f * len)
	elseif shape.kind == "arc" then
		local radius = shape.radius * r * s
		local half = math.rad(shape.angle) / 2
		local segments = math.max(2, math.ceil(shape.angle / 15))
		local yaw = math.atan2(-f.X, -f.Z)
		local function at(angle: number): Vector3
			local a = yaw + angle
			return o + Vector3.new(-math.sin(a), 0, -math.cos(a)) * radius
		end
		for i = 0, segments - 1 do
			local a0 = -half + (2 * half) * i / segments
			local a1 = -half + (2 * half) * (i + 1) / segments
			triangle(o, at(a0), at(a1), m, colour, transparency)
		end
	end
	m.Parent = workspace
	return m
end

return Shapes
