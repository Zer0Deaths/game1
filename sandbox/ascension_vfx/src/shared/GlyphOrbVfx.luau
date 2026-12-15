--!strict
-- GlyphOrbVfx: client-side playback of the Glyph Orb. ASCENSION DEMO ONLY.
--
-- Purely visual. It never decides a hit, moves a camera or touches input.
-- The server sends one "windup" cue (origin, target, castAt, impactAt in
-- server time) and later one "impact" cue with who was hit. Everything
-- here is a function of serverTime - castAt, so every client sees the same
-- frame at the same moment and the impact lands on the server's impact.
--
-- Sequence (t = 0 cast, T = GlyphOrbConfig.WINDUP):
--   0      warning appears at the target AT FULL HITBOX SIZE: lapis+gold
--          glyph ring. A gold timer disc grows from the centre and touches
--          the ring at T. The orb leaves the caster on an arc.
--   T-0.15 last call: ring flips near-white.
--   T      impact: sun-disc stamp at exactly the hitbox, rim on the edge,
--          hot core, (full only) glow, sun shaft, sparks, sand dust.
--   T+0.4  stamp gone; T+0.6 every instance destroyed.
--
-- Quality tiers (cut decorative layers first, never the warning):
--   full        everything
--   low         drops glow, orb glow, trail, shaft, sparks, dust
--   silhouette  preview only: warning + impact SHAPE, no glow/rim/core/fx
--               (the "before" in the before/after comparison)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local GlyphOrbConfig = require(script.Parent:WaitForChild("GlyphOrbConfig"))
local L = require(script.Parent:WaitForChild("GlyphOrbLayers"))

export type Quality = "full" | "low" | "silhouette"
export type Cue = {
	id: number,
	origin: Vector3,
	target: Vector3,
	castAt: number,
	impactAt: number,
}

local GlyphOrbVfx = {}

local override: Quality? = nil
local active: { [number]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

function GlyphOrbVfx.setQuality(q: Quality?)
	override = q
end

-- Low when the player's graphics slider is 1-3 (of 10). Automatic gives no
-- readable level, so it counts as full; the preview's keys 1/2/3 override.
function GlyphOrbVfx.getQuality(): Quality
	if override then
		return override
	end
	local level = UserGameSettings.SavedQualityLevel
	if level ~= Enum.SavedQualitySetting.Automatic and level.Value <= 3 then
		return "low"
	end
	return "full"
end

local function keeps(quality: Quality, tier: string): boolean
	if quality == "full" then
		return true
	elseif quality == "low" then
		return tier ~= "decor"
	end
	return tier == "warning"
end

local function folder(): Folder
	local f = workspace:FindFirstChild("GlyphOrbVfx")
	if not f then
		f = Instance.new("Folder")
		f.Name = "GlyphOrbVfx"
		f.Parent = workspace
	end
	return f :: Folder
end

-- A flat, invisible part lying on the ground, sized so the textures' 240 px
-- radius lands on RADIUS studs, with an unlit SurfaceGui on top.
local function groundPart(name: string, at: Vector3, brightness: number, zOffset: number): (BasePart, SurfaceGui)
	local diameter = 2 * GlyphOrbConfig.RADIUS * L.CANVAS_TO_HITBOX
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(diameter, 0.05, diameter)
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.06 + zOffset * 0.01, 0))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0 -- unlit: reads the same in a dark temple
	gui.Brightness = brightness
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 512)
	gui.ZOffset = zOffset
	gui.ClipsDescendants = false
	gui.Adornee = p
	gui.Parent = p
	p.Parent = folder()
	return p, gui
end

local function image(gui: SurfaceGui, name: string, texture: string, layer: L.Layer): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.Image = texture
	img.ImageColor3 = layer.tint
	img.ImageTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(1, 1)
	img.ZIndex = layer.zIndex or 1
	img.Parent = gui
	return img
end

local function sound(parent: Instance, id: string, volume: number)
	if id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = 120
	s.Parent = parent
	s:Play()
end

local function emitter(parent: Attachment, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Enabled = false
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Parent = parent
	return e
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Where the orb is at fraction a (0..1) of its flight.
local function arc(origin: Vector3, target: Vector3, a: number): Vector3
	return origin:Lerp(target, a) + Vector3.new(0, 4 * GlyphOrbConfig.ARC_HEIGHT * a * (1 - a), 0)
end

function GlyphOrbVfx.play(cue: Cue)
	local quality = GlyphOrbVfx.getQuality()
	local T = cue.impactAt - cue.castAt
	local W = L.WIND_UP

	-- Wind-up ground layers.
	local warnPart, warnGui = groundPart("GlyphOrbWarn", cue.target, 1, 1)
	local under = image(warnGui, "UnderRing", L.TEXTURES.warnRing, W.underRing)
	local fill = image(warnGui, "Fill", L.TEXTURES.warnFill, W.fill)
	local ring = image(warnGui, "Ring", L.TEXTURES.warnRing, W.ring)
	ring.Size = UDim2.fromScale(W.ringScale, W.ringScale)
	fill.Size = UDim2.fromScale(0, 0)
	sound(warnPart, L.SOUNDS.windup, L.SOUNDS.windupVolume)

	-- The orb.
	local orb = Instance.new("Part")
	orb.Name = "GlyphOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = L.ORB.color
	orb.Size = Vector3.one * L.ORB.size
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.CFrame = CFrame.new(cue.origin)
	if keeps(quality, "decor") then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, L.ORB.trailWidth / 2, 0)
		a0.Parent = orb
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -L.ORB.trailWidth / 2, 0)
		a1.Parent = orb
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Texture = L.TEXTURES.trail
		trail.Color = ColorSequence.new(L.ORB.trailTint)
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.Lifetime = L.ORB.trailLifetime
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.Parent = orb
		local g = emitter(a0, L.TEXTURES.glow)
		g.Color = ColorSequence.new(L.ORB.glowTint)
		g.Size = NumberSequence.new(L.ORB.glowSize, L.ORB.glowSize * 0.6)
		g.Transparency = NumberSequence.new(0.35, 1)
		g.Lifetime = NumberRange.new(0.12)
		g.Rate = 40
		g.Speed = NumberRange.new(0)
		g.LockedToPart = true
		g.Enabled = true
	end
	orb.Parent = folder()

	-- Decor: a brief glow at the hand, so the orb comes out of something.
	if keeps(quality, "decor") then
		local holder = Instance.new("Part")
		holder.Name = "GlyphOrbCast"
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.one * 0.2
		holder.CFrame = CFrame.new(cue.origin)
		local at = Instance.new("Attachment")
		at.Parent = holder
		local puff = emitter(at, L.TEXTURES.glow)
		puff.Color = ColorSequence.new(L.ORB.glowTint)
		puff.Size = NumberSequence.new(L.ORB.castPuff * 0.2, L.ORB.castPuff)
		puff.Transparency = NumberSequence.new(0.2, 1)
		puff.Lifetime = NumberRange.new(0.2)
		puff.Speed = NumberRange.new(0)
		holder.Parent = folder()
		puff:Emit(1)
		task.delay(0.4, function()
			holder:Destroy()
		end)
	end

	local state = { impacted = false, done = false }
	local impactParts: { Instance } = {}
	local impactImgs: { [string]: ImageLabel } = {}
	local impactT = 0

	local function impact()
		if state.impacted then
			return
		end
		state.impacted = true
		impactT = now() - cue.castAt
		orb:Destroy()
		warnPart:Destroy()

		local I = L.IMPACT
		local part, gui = groundPart("GlyphOrbImpact", cue.target, 1.6, 2)
		table.insert(impactParts, part)
		for _, name in { "glow", "shape", "rim", "core" } do
			local layer: L.Layer = (I :: any)[name]
			if keeps(quality, layer.tier) then
				local img = image(gui, name, (L.TEXTURES :: any)[name], layer)
				img.ImageTransparency = 1 - layer.alpha
				impactImgs[name] = img
			end
		end
		if impactImgs.shape then
			impactImgs.shape.Size = UDim2.fromScale(L.TIMING.stampFrom, L.TIMING.stampFrom)
		end
		sound(part, L.SOUNDS.impact, L.SOUNDS.impactVolume)

		if keeps(quality, "decor") then
			local P = L.PARTICLES
			local at = Instance.new("Attachment")
			at.Parent = part
			at.Position = Vector3.new(0, 0.1, 0)

			local sparks = emitter(at, L.TEXTURES.spark)
			sparks.Color = ColorSequence.new(P.sparks.tint)
			sparks.Size = NumberSequence.new(P.sparks.size, 0)
			sparks.Speed = P.sparks.speed
			sparks.Lifetime = P.sparks.lifetime
			sparks.SpreadAngle = Vector2.new(55, 55)
			sparks.EmissionDirection = Enum.NormalId.Top
			sparks.Drag = 7
			sparks.Acceleration = Vector3.new(0, -30, 0)
			sparks:Emit(P.sparks.count)

			-- Dust puffs placed around the inside of the edge, one at a time,
			-- so the ring of sand never spills past the hitbox.
			local dust = emitter(at, L.TEXTURES.glow)
			dust.Color = ColorSequence.new(P.dust.tint)
			dust.LightEmission = 0
			dust.LightInfluence = 1
			dust.Size = NumberSequence.new(P.dust.size * 0.6, P.dust.size)
			dust.Transparency = NumberSequence.new(1 - P.dust.alpha, 1)
			dust.Lifetime = P.dust.lifetime
			dust.Speed = NumberRange.new(2, 4)
			dust.SpreadAngle = Vector2.new(20, 20)
			dust.EmissionDirection = Enum.NormalId.Top
			local r = GlyphOrbConfig.RADIUS * 0.82
			for i = 1, P.dust.count do
				local a = (i / P.dust.count) * math.pi * 2
				at.WorldPosition = cue.target + Vector3.new(math.cos(a) * r, 0.3, math.sin(a) * r)
				dust:Emit(1)
			end
			at.WorldPosition = cue.target + Vector3.new(0, 0.1, 0)

			local top = Instance.new("Attachment")
			top.Parent = part
			top.Position = Vector3.new(0, P.shaft.height, 0)
			local shaft = Instance.new("Beam")
			shaft.Attachment0 = at
			shaft.Attachment1 = top
			shaft.Texture = L.TEXTURES.shaft
			shaft.Color = ColorSequence.new(P.shaft.tint)
			shaft.LightEmission = 1
			shaft.LightInfluence = 0
			shaft.FaceCamera = true
			shaft.Width0 = P.shaft.width
			shaft.Width1 = P.shaft.width * 0.5
			shaft.Transparency = NumberSequence.new(1 - P.shaft.alpha)
			shaft.TextureSpeed = P.shaft.scroll
			shaft.TextureLength = P.shaft.height
			shaft.Name = "Shaft"
			shaft.Parent = part
		end
	end

	local conn: RBXScriptConnection
	local function finish()
		if state.done then
			return
		end
		state.done = true
		conn:Disconnect()
		if orb.Parent then
			orb:Destroy()
		end
		if warnPart.Parent then
			warnPart:Destroy()
		end
		for _, p in impactParts do
			p:Destroy()
		end
		active[cue.id] = nil
	end

	local TM = L.TIMING
	conn = RunService.RenderStepped:Connect(function()
		local t = now() - cue.castAt
		if not state.impacted then
			-- Warning: full size from frame one, fades in fast, spins slowly.
			local inA = smooth(t / TM.ringIn)
			under.ImageTransparency = 1 - W.underRing.alpha * inA
			ring.ImageTransparency = 1 - W.ring.alpha * inA
			fill.ImageTransparency = 1 - W.fill.alpha * inA
			local spin = t * TM.ringSpin
			ring.Rotation = spin
			under.Rotation = spin
			-- Timer disc grows linearly so the time left is readable.
			local k = math.clamp(t / T, 0, 1)
			fill.Size = UDim2.fromScale(k, k)
			ring.ImageColor3 = if t >= T - TM.lastCall then W.lastCallTint else W.ring.tint
			-- Orb flight.
			if orb.Parent then
				orb.CFrame = CFrame.new(arc(cue.origin, cue.target, k))
			end
			if t >= T then
				impact()
			end
			return
		end
		-- Impact and fade. Time since the stamp landed:
		local s = t - impactT
		local shape = impactImgs.shape
		if shape then
			local e = math.clamp(s / TM.stampIn, 0, 1)
			local grow = TM.stampFrom + (1 - TM.stampFrom) * (1 - (1 - e) ^ 3) -- ease out
			shape.Size = UDim2.fromScale(grow, grow) -- never past 1.0 = hitbox
			local f = smooth((s - TM.shapeHold) / TM.fade)
			shape.ImageTransparency = 1 - L.IMPACT.shape.alpha * (1 - f)
			shape.Rotation = TM.fadeSpin * f
		end
		for _, name in { "rim", "core" } do
			local img = impactImgs[name]
			if img then
				local f = smooth((s - TM.shapeHold) / TM.fade)
				img.ImageTransparency = 1 - (L.IMPACT :: any)[name].alpha * (1 - f)
			end
		end
		local glow = impactImgs.glow
		if glow then
			glow.ImageTransparency = 1 - L.IMPACT.glow.alpha * (1 - smooth(s / TM.glowFade))
		end
		for _, p in impactParts do
			local shaft = p:FindFirstChild("Shaft") :: Beam?
			if shaft then
				local f = smooth(s / TM.shaftLife)
				shaft.Transparency = NumberSequence.new(math.min(1, 1 - L.PARTICLES.shaft.alpha * (1 - f)))
			end
		end
		if s >= TM.cleanup then
			finish()
		end
	end)

	local handle = {}
	-- The server's attack event. Lands the impact now if the clock hasn't
	-- yet (late join, clock drift), then flashes whoever was hit.
	function handle.impact(hits: { Model })
		if state.done then
			return
		end
		impact()
		for _, model in hits do
			if model.Parent then
				local h = Instance.new("Highlight")
				h.FillColor = W.lastCallTint
				h.OutlineColor = W.lastCallTint
				h.FillTransparency = 0.4
				h.DepthMode = Enum.HighlightDepthMode.Occluded
				h.Parent = model
				task.delay(0.15, function()
					h:Destroy()
				end)
			end
		end
	end
	handle.cancel = finish
	active[cue.id] = handle
	return handle
end

function GlyphOrbVfx.get(id: number)
	return active[id]
end

-- Who you are, for the preview's HUD.
function GlyphOrbVfx.localPlayer(): Player?
	return Players.LocalPlayer
end

return GlyphOrbVfx
