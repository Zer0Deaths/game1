--!strict
-- GlyphOrbLayers: every EDITABLE look setting for the Glyph Orb VFX.
-- ASCENSION DEMO ONLY (Egyptian sun-disc motif is demo, not canon).
--
-- Textures are white on transparent; all colour is set here. Tweak a tint,
-- alpha or timing, press Play again. Nothing here changes gameplay: the
-- hitbox radius and windup come from GlyphOrbConfig.
--
-- TEXTURE IDS. Out of the box these point at Studio's local content folder
-- (rbxasset://textures/ascension/...) so the sandbox works with NOTHING
-- uploaded. See docs/SETUP.md for where to copy the PNGs. When you do
-- import them for real (Asset Manager > Import), paste each id over the
-- matching line as "rbxassetid://123..." and nothing else changes.

local DIR = "rbxasset://textures/ascension/"

local GlyphOrbLayers = {}

GlyphOrbLayers.TEXTURES = {
	shape = DIR .. "glyphorb_shape.png", -- impact silhouette: sun disc + ray "palms"
	core = DIR .. "glyphorb_core.png", -- bright centre
	rim = DIR .. "glyphorb_rim.png", -- thin ring, outer edge = hitbox edge
	glow = DIR .. "glyphorb_glow.png", -- soft radial glow (also orb + dust puff)
	warnRing = DIR .. "glyphorb_warn_ring.png", -- wind-up glyph band, outer edge = hitbox edge
	warnFill = DIR .. "glyphorb_warn_fill.png", -- wind-up timer disc, grows 0 -> hitbox
	spark = DIR .. "glyphorb_spark.png",
	trail = DIR .. "glyphorb_trail.png",
	shaft = DIR .. "glyphorb_shaft.png",
}

-- Optional sounds. Readability never depends on them. These two ship with
-- Studio (no upload); swap for licensed CC0 uploads later.
GlyphOrbLayers.SOUNDS = {
	windup = "rbxasset://sounds/electronicpingshort.wav",
	impact = "rbxasset://sounds/collide.wav",
	windupVolume = 0.35,
	impactVolume = 0.6,
}

-- Canvas contract with tools/make_glyph_orb_layers.py: 512 px canvas,
-- 16 px padding, so radius 240 px is the hitbox edge. The ground part is
-- scaled by this so 240 px lands exactly on RADIUS studs.
GlyphOrbLayers.CANVAS_TO_HITBOX = 256 / 240

-- Egypt tower identity: sandstone, lapis blue, gold.
local GOLD = Color3.fromRGB(255, 196, 64)
local HOT = Color3.fromRGB(255, 244, 214)
local LAPIS = Color3.fromRGB(46, 92, 220)
local SAND = Color3.fromRGB(214, 178, 120)
local EMBER = Color3.fromRGB(255, 170, 40) -- saturated core: a pale core blooms to white

-- One entry per layer. alpha = 1 - ImageTransparency at full strength.
-- tier: which quality keeps it. "core" layers survive Low; "decor" is cut
-- first. "silhouette" is the before/after preview: shape + warning only.
export type Layer = {
	tint: Color3,
	alpha: number,
	tier: "warning" | "core" | "decor",
	zIndex: number?,
}

GlyphOrbLayers.WIND_UP = {
	-- Lapis under-ring at full size, gold ring at 97% on top: the lapis
	-- shows as a dark outer edge that keeps gold readable on bright sand,
	-- and that outer edge is exactly the hitbox (nothing drawn past it).
	underRing = { tint = LAPIS, alpha = 0.9, tier = "warning", zIndex = 1 } :: Layer,
	fill = { tint = GOLD, alpha = 0.32, tier = "warning", zIndex = 2 } :: Layer,
	ring = { tint = GOLD, alpha = 1.0, tier = "warning", zIndex = 3 } :: Layer,
	ringScale = 0.97,
	lastCallTint = HOT, -- ring flips to near-white for the final beat
}

GlyphOrbLayers.IMPACT = {
	glow = { tint = GOLD, alpha = 0.55, tier = "decor", zIndex = 1 } :: Layer,
	shape = { tint = GOLD, alpha = 1.0, tier = "warning", zIndex = 2 } :: Layer,
	rim = { tint = HOT, alpha = 1.0, tier = "core", zIndex = 3 } :: Layer,
	core = { tint = EMBER, alpha = 1.0, tier = "core", zIndex = 4 } :: Layer,
}

GlyphOrbLayers.ORB = {
	color = GOLD, -- the neon ball itself (kept on Low)
	size = 1.6, -- studs
	glowTint = GOLD, -- decor
	glowSize = 2.2, -- ParticleEmitter Size draws about 2x wide in Studio
	castPuff = 2.4, -- decor: a glow at the hand on release, so the orb comes out of something
	trailTint = GOLD, -- decor
	trailWidth = 0.9,
	trailLifetime = 0.18,
}

GlyphOrbLayers.PARTICLES = {
	sparks = { tint = GOLD, count = 22, speed = NumberRange.new(14, 26), lifetime = NumberRange.new(0.18, 0.32), size = 0.35 },
	dust = { tint = SAND, count = 14, lifetime = NumberRange.new(0.3, 0.45), size = 1.6, alpha = 0.55 },
	shaft = { tint = GOLD, height = 22, width = 5, alpha = 0.7, scroll = 2 },
}

-- Cue timings, seconds. t = 0 is the cast; IMPACT = GlyphOrbConfig.WINDUP.
GlyphOrbLayers.TIMING = {
	ringIn = 0.08, -- warning ring fades in (it appears on the cast frame)
	ringSpin = 30, -- degrees per second: motion catches the eye at range
	lastCall = 0.15, -- seconds before impact: ring flips to HOT
	stampIn = 0.06, -- impact shape grows from a point (0.2) to exactly the hitbox (1.0)
	stampFrom = 0.2,
	fadeSpin = 25, -- degrees the stamp turns while it fades (nothing holds still)
	shapeHold = 0.08, -- shape holds full before fading
	fade = 0.3, -- shape/rim/core fade out
	glowFade = 0.18, -- glow goes first
	shaftLife = 0.22,
	cleanup = 0.6, -- everything destroyed this long after impact
}

return GlyphOrbLayers
