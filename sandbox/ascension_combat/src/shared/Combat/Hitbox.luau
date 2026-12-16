--!strict
-- Hitbox: pure geometry for every combat shape. ASCENSION COMBAT CORE.
--
-- No Instances, no physics queries: the server tests a handful of bodies by maths,
-- which is cheaper than GetPartBoundsInRadius on a phone-sized server and works the
-- same on rewound (lag-compensated) positions that no longer exist in the world.
-- The client uses the SAME functions to draw a telegraph, so the ring you see is the
-- hitbox the server checks (the PR 65 rule).
--
-- Shapes are flat (X/Z) with a vertical reach, because the arenas are flat floors.
-- Every test takes the target's body radius, so a big boss is easier to hit.

local Config = require(script.Parent.Config)

local Hitbox = {}

export type Shape = {
	kind: "arc" | "circle" | "line",
	radius: number?, -- arc, circle
	angle: number?, -- arc: full opening in degrees
	length: number?, -- line
	width: number?, -- line
	at: ("self" | "target" | "aim")?, -- circle centre (resolved by the caller)
	forward: number?, -- push the origin forward along facing (studs)
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
Hitbox.flat = flat

function Hitbox.flatUnit(v: Vector3, fallback: Vector3?): Vector3
	local f = flat(v)
	if f.Magnitude < 1e-4 then
		return fallback or Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function verticalOk(origin: Vector3, p: Vector3): boolean
	return math.abs(p.Y - origin.Y) <= Config.VERTICAL_REACH
end

-- Arc (cone sector) in front of origin. `facing` must be a flat unit vector.
function Hitbox.inArc(origin: Vector3, facing: Vector3, radius: number, angleDeg: number, p: Vector3, bodyRadius: number): boolean
	if not verticalOk(origin, p) then
		return false
	end
	local d = flat(p - origin)
	local dist = d.Magnitude
	if dist > radius + bodyRadius then
		return false
	end
	if dist <= bodyRadius then
		return true -- the body overlaps the swing's pivot
	end
	local half = math.rad(angleDeg) / 2
	if half >= math.pi then
		return true
	end
	local cosAngle = math.clamp(d.Unit:Dot(facing), -1, 1)
	local angle = math.acos(cosAngle)
	-- widen by the body's angular size so an edge-on hit on a big body counts
	local widen = math.asin(math.clamp(bodyRadius / dist, 0, 1))
	return angle <= half + widen
end

function Hitbox.inCircle(center: Vector3, radius: number, p: Vector3, bodyRadius: number): boolean
	if not verticalOk(center, p) then
		return false
	end
	return flat(p - center).Magnitude <= radius + bodyRadius
end

-- Rectangle from origin along dir (flat unit), with rounded ends of the body radius.
function Hitbox.inLine(origin: Vector3, dir: Vector3, length: number, width: number, p: Vector3, bodyRadius: number): boolean
	if not verticalOk(origin, p) then
		return false
	end
	local d = flat(p - origin)
	local t = d:Dot(dir)
	if t < -bodyRadius or t > length + bodyRadius then
		return false
	end
	local lateral = (d - dir * t).Magnitude
	return lateral <= width / 2 + bodyRadius
end

-- Distance from point p to segment a-b, flat.
function Hitbox.segmentDistance(a: Vector3, b: Vector3, p: Vector3): number
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return ap.Magnitude
	end
	local t = math.clamp(ap:Dot(ab) / len2, 0, 1)
	return (ap - ab * t).Magnitude
end

-- Scale a shape by a move's rank (visual size equals hitbox).
function Hitbox.scaled(shape: Shape, scale: number): Shape
	if scale == 1 then
		return shape
	end
	local s = table.clone(shape)
	if s.radius then
		s.radius = s.radius * scale
	end
	if s.length then
		s.length = s.length * scale
	end
	if s.width then
		s.width = s.width * scale
	end
	return s
end

-- One entry point: does `shape`, cast from origin/facing (circle centred on `center`),
-- touch a body at p? `reach` multiplies arc radius and line length (Warpath).
function Hitbox.test(shape: Shape, origin: Vector3, facing: Vector3, center: Vector3, p: Vector3, bodyRadius: number, reach: number?): boolean
	local r = reach or 1
	local o = origin
	if shape.forward then
		o = origin + facing * shape.forward
	end
	if shape.kind == "arc" then
		return Hitbox.inArc(o, facing, (shape.radius :: number) * r, shape.angle :: number, p, bodyRadius)
	elseif shape.kind == "circle" then
		return Hitbox.inCircle(center, shape.radius :: number, p, bodyRadius)
	elseif shape.kind == "line" then
		return Hitbox.inLine(o, facing, (shape.length :: number) * r, shape.width :: number, p, bodyRadius)
	end
	return false
end

-- Is `attackerPos` inside the frontal arc of a defender facing `facing`? (blocking)
function Hitbox.inFront(defenderPos: Vector3, facing: Vector3, attackerPos: Vector3, arcDeg: number): boolean
	local d = flat(attackerPos - defenderPos)
	if d.Magnitude < 1e-3 then
		return true
	end
	return d.Unit:Dot(facing) >= math.cos(math.rad(arcDeg) / 2)
end

return Hitbox
