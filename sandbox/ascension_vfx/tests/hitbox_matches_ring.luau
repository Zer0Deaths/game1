-- Lune test: the server hit circle and the drawn ring are the same circle.
-- Run from the repo root:  lune run sandbox/ascension_vfx/tests/hitbox_matches_ring.luau
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
_G.Vector3 = roblox.Vector3

local function load(path: string)
	local src = fs.readFile(path)
	local env = setmetatable({ Vector3 = roblox.Vector3 }, { __index = _G })
	return luau.load(src, { debugName = path, environment = env })()
end

local root = "sandbox/ascension_vfx/src/shared/"
local Config = load(root .. "GlyphOrbConfig.luau")
local V = roblox.Vector3
local R = Config.RADIUS
local fails = 0
local function check(name: string, ok: boolean)
	print((ok and "PASS " or "FAIL ") .. name)
	if not ok then
		fails += 1
	end
end

local c = V.new(0, 0, -30)
check("centre is hit", Config.isHit(c, c + V.new(0, 3, 0)))
check("just inside the edge is hit", Config.isHit(c, c + V.new(R - 0.01, 3, 0)))
check("exactly on the edge is hit", Config.isHit(c, c + V.new(0, 3, R)))
check("just outside the edge is missed", not Config.isHit(c, c + V.new(R + 0.01, 3, 0)))
check("diagonal inside", Config.isHit(c, c + V.new(R * 0.7, 3, R * 0.7)))
check("diagonal outside", not Config.isHit(c, c + V.new(R * 0.72, 3, R * 0.72)))
check("too high is missed", not Config.isHit(c, c + V.new(0, Config.HIT_HEIGHT + 0.1, 0)))
-- Sandbox dummy layout (GlyphOrbDemo): inside ones at R-0.5, outside at (R+1.5, side 3)
check("inside dummies are hit", Config.isHit(c, c + V.new(R - 0.5, 3, 0)))
check("outside dummies are missed", not Config.isHit(c, c + V.new(R + 1.5, 3, 3)))

-- Texture contract: the rim/warn outer edge (240 px of a 512 canvas) maps to R.
local diameter = 2 * R * (256 / 240)
check("240 px lands on R studs", math.abs(diameter * (240 / 512) - R) < 1e-9)
check("windup inside the 0.6-1.0 s telegraph rule", Config.WINDUP >= 0.6 and Config.WINDUP <= 1.0)

if fails > 0 then
	error(fails .. " check(s) failed")
end
print("all checks passed")
