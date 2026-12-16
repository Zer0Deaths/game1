--!nonstrict
-- CombatFx: the VFX/SFX hook layer. ASCENSION COMBAT SANDBOX.
--
-- Purely visual: it never decides a hit and never moves the camera. Every effect is
-- timed from server time (workspace:GetServerTimeNow()), so all clients see the same
-- frame and an impact lands exactly on the server's hit.
--
-- THE HOOK: Fx.register(fxName, handler). fxName is Moves[*].fx ("mage.glyph_orb",
-- "warrior.crescent", "enemy.slam", ...). A handler gets a context:
--   ctx.payload  the server "move" payload (start, origin, facing, aim, rank, ...)
--   ctx.def      the Moves entry (hits with .at and .shape, iframes, motion)
--   ctx.model    the caster's model (character or enemy)
--   ctx.isLocal  true for your own moves (full strength); allies play quieter
--   ctx.at(t)    server time of a move-relative time (respects Warpath timeScale)
-- and returns a cleanup function (called on cancel or when the move is replaced).
-- Everything registered replaces the grey-box placeholder below for that fxName.
-- The Glyph Orb module from PR 65 plugs in as Fx.register("mage.glyph_orb", ...).

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Combat")
local Config = require(Shared:WaitForChild("Config")) :: any
local Moves = require(Shared:WaitForChild("Moves")) :: any
local Hitbox = require(Shared:WaitForChild("Hitbox")) :: any
local Shapes = require(script.Parent:WaitForChild("Shapes")) :: any

local Fx = {}

-- Role core colours from the move sets doc. Red is reserved for enemies/bosses.
Fx.COLOURS = {
	Warrior = Color3.fromHex("FF9F1C"),
	Mage = Color3.fromHex("6C5CFF"),
	Shield = Color3.fromHex("1FD1C1"),
	Healer = Color3.fromHex("2EE27A"),
	Enemy = Color3.fromRGB(230, 40, 40),
	White = Color3.new(1, 1, 1),
}

local function now(): number
	return workspace:GetServerTimeNow()
end

local hooks: { [string]: (ctx: any) -> (() -> ())? } = {}

function Fx.register(fxName: string, handler: (ctx: any) -> (() -> ())?)
	hooks[fxName] = handler
end

-- "Reduce Motion" / low effects: placeholders skip decoration; telegraphs stay.
Fx.lowDetail = false

----------------------------------------------------------------------------- utilities

local function at(when: number, fn: () -> ())
	local delay = when - now()
	if delay <= 0 then
		task.spawn(fn)
	else
		task.delay(delay, fn)
	end
end
Fx.at = at

local function fade(model: Instance, seconds: number)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(seconds), { Transparency = 1 }):Play()
		end
	end
	task.delay(seconds, function()
		model:Destroy()
	end)
end
Fx.fade = fade

local function rootPos(model: Model?): Vector3?
	if not model then
		return nil
	end
	local r = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if r then
		return r.Position
	end
	return model:GetPivot().Position
end
Fx.rootPos = rootPos

------------------------------------------------------------------------------ hit-stop
-- Freeze animation tracks for a moment (vault Game Feel: hit-stop). Local only, and
-- only for hits involving YOU. The camera is never touched.
function Fx.hitStop(seconds: number, models: { Model? })
	if seconds <= 0 then
		return
	end
	local frozen = {}
	for _, m in models do
		if not m then
			continue
		end
		for _, animator in m:GetDescendants() do
			if animator:IsA("Animator") then
				for _, track in (animator :: Animator):GetPlayingAnimationTracks() do
					table.insert(frozen, { track = track, speed = track.Speed })
					track:AdjustSpeed(0)
				end
			end
		end
	end
	task.delay(seconds, function()
		for _, f in frozen do
			if f.track.IsPlaying then
				f.track:AdjustSpeed(f.speed)
			end
		end
	end)
end

------------------------------------------------------------------------------ numbers
local LABELS = { parry = "PARRY", block = "BLOCK", reflect = "REFLECT", perfect = "PERFECT", immune = "DODGE" }

function Fx.number(pos: Vector3, text: string, colour: Color3, big: boolean?)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = pos + Vector3.new(math.random() * 2 - 1, 5, math.random() * 2 - 1)
	anchor.Parent = workspace
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(if big then 160 else 100, if big then 44 else 32)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = colour
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	TweenService:Create(anchor, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Position = anchor.Position + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.75, function()
		anchor:Destroy()
	end)
end

-- Life wisp: a green mote flying from the enemy that was hit to the ally being healed
-- (the Healer's signature, move sets doc).
function Fx.wisp(from: Vector3, toModel: Model?, colour: Color3)
	if not toModel then
		return
	end
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.8, 0.8, 0.8)
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Position = from + Vector3.new(0, 3, 0)
	p.Parent = workspace
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = math.min(1, (os.clock() - t0) / 0.4)
		local target = rootPos(toModel) or p.Position
		local mid = (from + target) / 2 + Vector3.new(0, 6, 0)
		-- quadratic arc
		local q = (from:Lerp(mid, a)):Lerp(mid:Lerp(target, a), a)
		p.Position = q
		if a >= 1 then
			conn:Disconnect()
			p:Destroy()
		end
	end)
end

--------------------------------------------------------------- placeholder move effects
-- Grey-box: flash the exact hitbox shape in the role colour at each hit time, plus a
-- telegraph (red fill, white timer growing to the edge) for enemy moves.

local function placeholder(ctx: any): () -> ()
	local def, payload = ctx.def, ctx.payload
	local colour = Fx.COLOURS[def.role] or Fx.COLOURS.White
	local scale = Config.RANK_SIZE[payload.rank or 1] * (payload.reach or 1) -- gear reach (visual size equals hitbox)
	local parts: { Instance } = {}
	local alive = true

	if def.telegraph then
		for _, hit in def.hits do
			local shape = Hitbox.scaled(hit.shape, scale)
			-- hit.offset {right, forward} shifts the shape like the server does (Mud Spit side globs)
			local off = Vector3.zero
			if hit.offset then
				local f = payload.facing
				off = Vector3.new(-f.Z, 0, f.X) * hit.offset[1] + f * hit.offset[2]
			end
			local origin = payload.origin + off
			local center = (if hit.center == "aim" then payload.aim else payload.origin) + off
			local impact = ctx.at(hit.at)
			local fill = Shapes.draw(shape, origin, payload.facing, center, Fx.COLOURS.Enemy, 0.55)
			table.insert(parts, fill)
			-- a white timer that grows from the middle and touches the edge on impact
			task.spawn(function()
				local windup = impact - ctx.payload.start
				local timer: Model? = nil
				while alive and now() < impact do
					local k = math.clamp(1 - (impact - now()) / math.max(windup, 0.01), 0.05, 1)
					if timer then
						timer:Destroy()
					end
					timer = Shapes.draw(shape, origin, payload.facing, center, Fx.COLOURS.White, 0.6, k)
					task.wait(0.08)
				end
				if timer then
					timer:Destroy()
				end
				if alive then
					fill:Destroy()
					local flash = Shapes.draw(shape, origin, payload.facing, center, Fx.COLOURS.White, 0.1)
					fade(flash, 0.25)
				end
			end)
		end
		return function()
			alive = false
			for _, p in parts do
				p:Destroy()
			end
		end
	end

	-- player move: at each hit time, flash the hitbox where the caster is then
	for _, hit in def.hits do
		local shape = Hitbox.scaled(hit.shape, scale)
		at(ctx.at(hit.at), function()
			if not alive then
				return
			end
			local origin = rootPos(ctx.model) or payload.origin
			local facing = payload.facing
			local center = if hit.center == "aim" then payload.aim else origin
			local reach = if ctx.warpath and shape.kind == "arc" then Moves.special.warpath.reach else 1
			local m = Shapes.draw(shape, origin, facing, center, colour, if ctx.isLocal then 0.25 else 0.6, 1, reach)
			fade(m, if hit.heavy then 0.35 else 0.2)
		end)
	end
	-- dodge: a quick afterimage ring where you were
	if def.button == "dodge" and not Fx.lowDetail then
		local m = Shapes.draw({ kind = "circle", radius = 1.6 }, payload.origin, payload.facing, payload.origin, colour, 0.4)
		fade(m, 0.3)
	end
	if def.ult then
		local origin = payload.origin
		local column = Instance.new("Part")
		column.Shape = Enum.PartType.Cylinder
		column.Anchored = true
		column.CanCollide = false
		column.CanQuery = false
		column.Material = Enum.Material.Neon
		column.Color = colour
		column.Transparency = 0.4
		column.Size = Vector3.new(30, 5, 5)
		column.CFrame = CFrame.new(origin + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		column.Parent = workspace
		fade(column, 0.6)
	end
	return function()
		alive = false
	end
end

-- Play a move. Returns a cancel function.
function Fx.playMove(payload: any, model: Model?, isLocal: boolean): () -> ()
	local def = Moves.byId[payload.move]
	if not def then
		return function() end
	end
	local timeScale = payload.timeScale or 1
	local ctx = {
		payload = payload,
		def = def,
		model = model,
		isLocal = isLocal,
		warpath = timeScale < 1,
		at = function(t: number): number
			return payload.start + t * timeScale
		end,
	}
	local hook = hooks[def.fx] or placeholder
	local ok, cleanup = pcall(hook, ctx)
	if not ok then
		warn("[CombatFx] " .. def.fx .. " failed: " .. tostring(cleanup))
		return function() end
	end
	return cleanup or function() end
end

---------------------------------------------------------------------- server reactions

function Fx.onHit(p: any, modelOf: (id: number?) -> Model?, myId: number?)
	local victim = modelOf(p.to)
	local pos = rootPos(victim) or p.pos
	if p.kind == "damage" then
		local fromMe = p.from == myId
		local toMe = p.to == myId
		Fx.number(pos, tostring(p.amount), if toMe then Color3.fromRGB(255, 90, 90) elseif fromMe then Color3.new(1, 1, 1) else Color3.fromRGB(200, 200, 200), p.heavy)
		if fromMe or toMe then
			local stop = Config.HITSTOP_BY_RANK[p.rank or 1] or 0
			if p.heavy then
				stop = math.max(stop, Config.HITSTOP_HEAVY)
			end
			Fx.hitStop(stop, { modelOf(p.from), victim })
		end
	elseif p.kind == "heal" then
		Fx.number(pos, "+" .. tostring(p.amount), Fx.COLOURS.Healer)
		if not Fx.lowDetail then
			Fx.wisp(p.pos, victim, Fx.COLOURS.Healer)
		end
	else
		local label = LABELS[p.kind] or string.upper(p.kind)
		local colour = if p.kind == "parry" then Fx.COLOURS.Warrior elseif p.kind == "block" or p.kind == "reflect" then Fx.COLOURS.Shield else Fx.COLOURS.White
		Fx.number(pos, label, colour, true)
		if (p.kind == "parry" or p.kind == "reflect") and (p.to == myId or p.by == myId) then
			Fx.hitStop(Config.HITSTOP_PARRY, { victim, modelOf(p.from) })
		end
	end
end

local zoneParts: { [string]: Instance } = {}

function Fx.onZone(p: any)
	local colour = if p.kind == "aegis" then Fx.COLOURS.Shield else Fx.COLOURS.Healer
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.ForceField
	part.Color = colour
	if p.kind == "aegis" then
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * p.radius * 2
		part.Position = Vector3.new(p.pos.X, 0, p.pos.Z)
	else
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(8, p.radius * 2, p.radius * 2)
		part.CFrame = CFrame.new(p.pos.X, 4, p.pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
	end
	part.Parent = workspace
	at(p.untilTime, function()
		fade(part, 0.3)
	end)
end

function Fx.onBeam(p: any)
	local key = "beam" .. tostring(p.owner)
	local part = zoneParts[key] :: Part?
	if not part or not part.Parent then
		local np = Instance.new("Part")
		np.Shape = Enum.PartType.Cylinder
		np.Anchored = true
		np.CanCollide = false
		np.CanQuery = false
		np.Material = Enum.Material.Neon
		np.Color = Fx.COLOURS.Mage
		np.Transparency = 0.35
		np.Size = Vector3.new(60, p.radius * 2, p.radius * 2)
		np.Parent = workspace
		zoneParts[key] = np
		part = np
		at(p.untilTime, function()
			zoneParts[key] = nil
			fade(np, 0.3)
		end)
	end
	(part :: Part).CFrame = CFrame.new(p.pos.X, 30, p.pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
end

local tethers: { [number]: RBXScriptConnection } = {}

function Fx.onChannel(p: any, modelOf: (id: number?) -> Model?)
	local old = tethers[p.id]
	if old then
		old:Disconnect()
		tethers[p.id] = nil
	end
	local existing = zoneParts["tether" .. p.id]
	if existing then
		existing:Destroy()
		zoneParts["tether" .. p.id] = nil
	end
	if not p.active then
		return
	end
	local line = Instance.new("Part")
	line.Anchored = true
	line.CanCollide = false
	line.CanQuery = false
	line.Material = Enum.Material.Neon
	line.Color = Fx.COLOURS.Healer
	line.Transparency = 0.3
	line.Parent = workspace
	zoneParts["tether" .. p.id] = line
	tethers[p.id] = RunService.RenderStepped:Connect(function()
		local a = rootPos(modelOf(p.id))
		local b = rootPos(modelOf(p.target))
		if not (a and b) then
			return
		end
		local d = (b - a).Magnitude
		line.Size = Vector3.new(0.4, 0.4, d)
		line.CFrame = CFrame.lookAt((a + b) / 2, b)
	end)
end

return Fx
