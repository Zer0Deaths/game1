--!strict
-- GlyphOrbConfig: the Glyph Orb's GAMEPLAY numbers. ASCENSION DEMO ONLY.
--
-- The design doc names the Mage's Skill as "Glyph Orb: lobbed area blast,
-- element follows the tower (sun fire in Egypt)". No fighter code exists
-- yet, so every number below is a PLACEHOLDER for this sandbox, picked to
-- sit inside the doc's rule that telegraphs last 0.6 to 1.0 seconds.
--
-- The VFX never owns these. GlyphOrbVfx reads RADIUS and WINDUP from here
-- so the ring you see is always the hitbox the server checks. When the real
-- ability exists, point GlyphOrbVfx at its config instead and delete this.

local GlyphOrbConfig = {
	RADIUS = 8, -- studs: hitbox radius on the ground (flat cylinder)
	HIT_HEIGHT = 6, -- studs above/below the impact point that still count
	WINDUP = 0.75, -- seconds from cast to impact (orb flight = warning time)
	RANGE = 40, -- studs: furthest you can lob it
	COOLDOWN = 0.4, -- seconds (sandbox only; short so you can spam replays)
	DAMAGE = 20, -- sandbox dummies only
	ARC_HEIGHT = 7, -- studs: apex of the lob above the straight line
}

-- The hit test the demo server runs. A target is hit when its
-- HumanoidRootPart's flat (XZ) distance to the impact point is <= RADIUS.
-- That is deliberately the SAME circle the rim's outer edge is drawn on.
function GlyphOrbConfig.isHit(impact: Vector3, root: Vector3): boolean
	local flat = Vector3.new(root.X - impact.X, 0, root.Z - impact.Z).Magnitude
	return flat <= GlyphOrbConfig.RADIUS and math.abs(root.Y - impact.Y) <= GlyphOrbConfig.HIT_HEIGHT
end

return GlyphOrbConfig
