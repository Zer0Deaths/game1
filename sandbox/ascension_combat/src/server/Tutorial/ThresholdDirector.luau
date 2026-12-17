--!strict
-- ThresholdDirector: runs The Threshold, the First Ascent prologue room, on a CombatService.
-- One director per player (the prologue is solo). No Instances: the place gives it the
-- CombatService, the player's entity id and their saved data, and forwards every combat emit
-- to director:event(). It spawns each step's foes, watches what the player does, and moves
-- the saved step on through TutorialService.
--
-- Scripted parts (vault: First Ascent Tutorial):
--   * can't die: the player's health floors at 1 and refills below 25%
--   * the Tomb Guard's FIRST slam holds at the amber telegraph until DODGE is pressed, then
--     lands inside the dodge's invulnerable time; the slams after that don't wait
--   * the Tomb Guard can't drop below 1 HP until the role trick is done
--   * the Gate Sentinel appears with the ult meter at 70%
--   * the prologue chest is granted by the server at step 8 (once ever)
--
-- Usage (server):
--   local dir = ThresholdDirector.new(cs, {
--       player = id, role = "Warrior", data = function() return profile.data end,
--       nextId = function() ... end, rng = function() return random:NextNumber() end,
--       origin = Vector3 (room origin), points = TutorialConfig.POINTS (optional),
--       onResult = function(result) commit the save; log result.funnel; end })
--   dir:begin()           -- sets up the saved step (also after a rejoin)
--   adapter.emit -> dir:event(kind, payload)
--   Heartbeat -> dir:tick()
--   dir:stop()            -- removes its foes (leaving, skip, done)

local Rep = game:GetService("ReplicatedStorage")
local TutorialConfig = require(Rep:WaitForChild("Tutorial"):WaitForChild("TutorialConfig"))
local Moves = require(Rep:WaitForChild("Combat"):WaitForChild("Moves"))
local TutorialService = require(script.Parent:WaitForChild("TutorialService"))

local FOES = TutorialConfig.FOES

-- Sefet stands still: a brain that never thinks keeps the generic AI (and the training
-- dummy's refill) off him.
local Idle = {}
function Idle.new()
	return { think = function() end }
end

local Director = {}
Director.__index = Director

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Director.new(cs: any, opts: any)
	local self: any = setmetatable({}, Director)
	self.cs = cs
	self.player = opts.player
	self.role = opts.role or "Warrior"
	self.data = opts.data
	self.nextId = opts.nextId
	self.rng = opts.rng
	self.onResult = opts.onResult or function(_) end
	self.origin = opts.origin or Vector3.zero
	self.points = opts.points or TutorialConfig.POINTS
	self.foes = {} :: { [number]: string } -- id -> tag
	self.stepState = {} :: { [string]: any }
	self.stepNo = -1
	self.lastActive = cs.adapter.now()
	self.repeated = false
	return self
end

function Director.at(self: any, name: string): Vector3
	return self.origin + self.points[name]
end

function Director.me(self: any): any
	return self.cs:get(self.player)
end

function Director.spawn(self: any, tag: string, spec: any, pos: Vector3): any
	local id = self.nextId()
	local e = self.cs:addEnemy(id, spec, pos)
	e.tutorial = tag
	self.foes[id] = tag
	return e
end

function Director.count(self: any, tag: string): number
	local n = 0
	for id, t in self.foes do
		if t == tag and self.cs:get(id) then
			n += 1
		end
	end
	return n
end

function Director.clear(self: any)
	for id in self.foes do
		if self.cs:get(id) then
			self.cs:remove(id)
		end
	end
	self.foes = {}
end

function Director.say(self: any)
	local prompt = TutorialService.prompt(self.data(), self.role)
	self.cs:emit("tutorial", { kind = "prompt", prompt = prompt }, self.player)
end

-- A step finished: save it, tell the place, set up the next one.
function Director.report(self: any, result: any)
	if result.changed or result.funnel then
		self.onResult(result)
	end
end

function Director.complete(self: any, stepId: string)
	local out = TutorialService.complete(self.data(), stepId)
	if out.ok then
		self:report(out)
		self:begin()
	end
	return out
end

----------------------------------------------------------------------------- steps

-- Sets up whatever step the save is on. Safe to call again (a rejoin resumes the step).
function Director.begin(self: any)
	local t = TutorialService.state(self.data())
	local me: any = self:me()
	if me then
		me.hpFloor = if t.done then nil else 1
	end
	if t.done then
		self:clear()
		self.cs:emit("tutorial", { kind = "done" }, self.player)
		return
	end
	if t.step == self.stepNo then
		return
	end
	self.stepNo = t.step
	self.stepState = {}
	self.repeated = false
	self.lastActive = self.cs.adapter.now()
	local id = TutorialConfig.STEPS[t.step].id
	local s = self.stepState

	if id == "move" then
		s.from = if me then me.pos else self:at("start")
	elseif id == "attack" then
		self:clear()
		for i = 1, 3 do
			self:spawn("scarab", FOES.Scarab, self:at("hall") + Vector3.new((i - 2) * 4, 0, 0))
		end
	elseif id == "lock" then
		self:clear()
		for i = 1, 2 do
			self:spawn("scarab", FOES.Scarab, self:at("hall") + Vector3.new((i - 1.5) * 5, 0, -4))
		end
		s.jackal = self:spawn("jackal", FOES.Jackal, self:at("jackal")).id
	elseif id == "dodge" or id == "trick" then
		self:clear()
		local guard = self:spawn("guard", FOES.Guard, self:at("court"))
		guard.hpFloor = 1
		s.guard = guard.id
		if id == "dodge" then
			-- held until the first DODGE: no attacks until the hold is placed and answered
			guard.nextAttack = math.huge
			s.holding = false
			s.heldDone = false
		else
			self:setupTrick()
		end
	elseif id == "skill" then
		self:clear()
		self:spawnPack()
		s.casts = 0
	elseif id == "ult" then
		self:clear()
		s.sentinel = self:spawn("sentinel", FOES.Sentinel, self:at("gate")).id
		if me then
			me.ult = math.max(me.ult, TutorialConfig.ULT_START)
		end
	elseif id == "chest" then
		self:clear()
		local out = TutorialService.grantChest(self.data(), self.role, self.rng)
		if out.ok then
			self:report(out)
			self.cs:emit("tutorial", { kind = "chest", chest = out.chest, start = out.start, resume = out.resume }, self.player)
			if out.step then
				-- the reveal had already finished before a rejoin: chestFinished moved on
				self.stepNo = -1
				self:begin()
				return
			end
		end
	end
	self:say()
end

function Director.setupTrick(self: any)
	local s = self.stepState
	if self.role == "Healer" then
		local id = self.nextId()
		local spec = FOES.Sefet
		-- an ally on the crew team that foes can't target, hurt so the heals show
		local e = self.cs:addEnemy(id, { name = spec.name, maxHp = spec.maxHp, moves = {}, brain = Idle }, self:at("sefet"))
		e.team = "crew"
		e.kind = "npc"
		e.untargetable = true
		e.hp = math.floor(spec.maxHp * spec.startFraction)
		e.tutorial = "sefet"
		self.foes[id] = "sefet"
		s.sefet = id
	end
end

function Director.spawnPack(self: any)
	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2
		self:spawn("pack", FOES.Scarab, self:at("pack") + Vector3.new(math.cos(a) * 3.5, 0, math.sin(a) * 3.5))
	end
end

function Director.trickDone(self: any)
	local s = self.stepState
	if s.trick then
		return
	end
	s.trick = true
	local guard: any = s.guard and self.cs:get(s.guard)
	if guard then
		guard.hpFloor = nil
	end
	self.cs:emit("tutorial", { kind = "nice", what = "trick" }, self.player)
end

----------------------------------------------------------------------------- events

-- Every CombatService emit goes through here.
function Director.event(self: any, kind: string, p: { [string]: any })
	local t = TutorialService.state(self.data())
	if t.done then
		return
	end
	local id = TutorialConfig.STEPS[t.step].id
	local s = self.stepState
	local me: any = self:me()
	if kind == "move" and p.id == self.player then
		self.lastActive = self.cs.adapter.now()
	end

	if kind == "death" then
		local tag = self.foes[p.id]
		if not tag then
			return
		end
		self.foes[p.id] = nil -- the death is emitted before the entity is removed
		if id == "attack" and tag == "scarab" and self:count("scarab") == 0 then
			self:complete("attack")
		elseif id == "lock" and tag == "jackal" then
			if s.switched then
				self:complete("lock")
			else
				-- killed without switching (a wide swing): the lesson isn't learned yet
				s.jackal = self:spawn("jackal", FOES.Jackal, self:at("jackal")).id
			end
		elseif id == "trick" and tag == "guard" then
			self:complete("trick")
		elseif id == "skill" and tag == "pack" and self:count("pack") == 0 then
			if s.skillOk then
				self:complete("skill")
			else
				self:spawnPack()
			end
		elseif id == "ult" and tag == "sentinel" then
			self:complete("ult")
		end
		return
	end

	if not me then
		return
	end
	local kit = me.kit

	if id == "dodge" then
		local guard: any = s.guard and self.cs:get(s.guard)
		if kind == "move" and p.id == self.player and p.move == kit.dodge then
			if s.holding and not s.heldDone and guard then
				-- answer the hold: the slam lands inside this dodge's invulnerable time
				s.heldDone = true
				s.holding = false
				guard.busyUntil = 0
				local def = Moves.byId.T_GuardSlamHeld
				self.cs:startMove(guard, def, self.cs.adapter.now(), 0, nil, nil)
				guard.nextAttack = self.cs.adapter.now() + def.duration + (FOES.Guard.rest or 1)
				self.cs:emit("tutorial", { kind = "release", id = guard.id }, self.player)
			elseif s.slam then
				s.slam.dodged = true
			end
		elseif kind == "move" and guard and p.id == guard.id and p.move == "T_GuardSlam" then
			-- a real slam: did the player get through it without damage?
			local slam = { dodged = false, hurt = false, safe = false }
			s.slam = slam
			local def = Moves.byId.T_GuardSlam
			self.cs:schedule(self.cs.adapter.now() + def.hits[1].at + 0.05, function()
				if s ~= self.stepState then
					return
				end
				if s.slam == slam then
					s.slam = nil
				end
				if (slam.dodged and not slam.hurt) or slam.safe then
					self:complete("dodge")
				end
			end)
		elseif kind == "hit" and p.to == self.player and guard and p.from == guard.id and s.slam then
			if p.kind == "damage" and p.amount > 0 then
				s.slam.hurt = true
			elseif p.kind == "perfect" or p.kind == "immune" or p.kind == "parry" then
				s.slam.safe = true
			end
		end
	elseif id == "trick" then
		if kind == "hit" then
			if self.role == "Warrior" and p.kind == "parry" and p.to == self.player then
				self:trickDone()
			elseif self.role == "Shield" and p.by == self.player then
				if p.kind == "reflect" then
					self:trickDone()
				elseif p.kind == "block" then
					-- forgiving: after three blocks that weren't in time, a block counts
					s.blocks = (s.blocks or 0) + 1
					if s.blocks >= 3 then
						self:trickDone()
					end
				end
			elseif self.role == "Mage" and p.from == self.player and p.kind == "damage" and p.move == "M_Lance" and s.blinked then
				self:trickDone()
			elseif self.role == "Healer" and p.kind == "heal" and p.to == s.sefet then
				self:trickDone()
			end
		elseif kind == "move" and p.id == self.player and self.role == "Mage" and p.move == kit.dodge then
			s.blinked = true
		end
	elseif id == "skill" then
		local now = self.cs.adapter.now()
		if kind == "move" and p.id == self.player and p.move == kit.skill then
			s.casts += 1
			s.castAt = now
			s.castHits = {}
			if s.casts >= TutorialConfig.SKILL_FALLBACK_CASTS then
				s.skillOk = true
			end
		elseif kind == "hit" and p.from == self.player and p.move == kit.skill and p.kind == "damage" and s.castAt and now - s.castAt <= 1.5 then
			s.castHits[p.to] = true
			local n = 0
			for _ in s.castHits do
				n += 1
			end
			if n >= TutorialConfig.SKILL_PACK_HITS then
				s.skillOk = true
			end
		elseif kind == "hit" and p.by == self.player and (p.kind == "block" or p.kind == "reflect") then
			s.skillOk = true -- Shield: Bulwark is a wall, so a block with it raised is the skill
		end
		if s.skillOk and not s.nice then
			s.nice = true
			self.cs:emit("tutorial", { kind = "nice", what = "skill" }, self.player)
		end
	end
end

----------------------------------------------------------------------------- tick

function Director.tick(self: any)
	local t = TutorialService.state(self.data())
	if t.done then
		return
	end
	local now = self.cs.adapter.now()
	local me: any = self:me()
	if not me then
		return
	end
	-- can't die in the prologue
	me.hpFloor = 1
	if me.hp <= me.stats.maxHp * TutorialConfig.HEALTH_REFILL_AT then
		me.hp = me.stats.maxHp
		self.cs:emit("tutorial", { kind = "refill" }, self.player)
	end

	local id = TutorialConfig.STEPS[t.step].id
	local s = self.stepState
	if id == "move" and s.from and flat(me.pos - s.from).Magnitude >= TutorialConfig.MOVE_STUDS then
		s.from = nil
		self:complete("move")
		return
	elseif id == "lock" and s.jackal and me.lock == s.jackal then
		if not s.switched then
			s.switched = true
			self.cs:emit("tutorial", { kind = "nice", what = "lock" }, self.player)
		end
	elseif id == "dodge" and not s.holding and not s.heldDone then
		local guard: any = s.guard and self.cs:get(s.guard)
		if guard and not guard.run then
			local gap = flat(me.pos - guard.pos).Magnitude - me.radius - guard.radius
			if gap <= FOES.Guard.range then
				-- place the hold: amber ring up, guard frozen until DODGE
				s.holding = true
				guard.busyUntil = math.huge
				self.cs:emit("tutorial", { kind = "hold", id = guard.id, move = "T_GuardSlam", pos = guard.pos, radius = 8 }, self.player)
			end
		end
	end

	-- idle: repeat the prompt once, bigger
	if now - self.lastActive >= TutorialConfig.IDLE_REPEAT and not self.repeated then
		self.repeated = true
		self.cs:emit("tutorial", { kind = "repeat", prompt = TutorialService.prompt(self.data(), self.role) }, self.player)
	end
end

function Director.stop(self: any)
	self:clear()
	local me: any = self:me()
	if me then
		me.hpFloor = nil
	end
end

return Director
