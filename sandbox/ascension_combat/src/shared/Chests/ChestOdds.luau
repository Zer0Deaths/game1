--!strict
-- ChestOdds: the maths behind the five hits. Pure functions, no Instances.
--
--   ChestOdds.final(chest, promise?, curse?)   exact odds of each final rarity
--   ChestOdds.sequence(chest, rng, promise?, curse?)   draws the five hits
--   ChestOdds.display(chest, curse?, pity?)   what the shop shows before you open
--
-- A "promise" is the lowest rarity this chest must end at (the chest's own floor, or
-- a pity guarantee). The hits are drawn FROM the promised distribution, hit by hit, so a
-- promised chest looks exactly like a lucky one: the upgrades can land on any hit, with
-- the right odds for each, and nothing is tacked on to the last hit.

local ChestConfig = require(script.Parent.ChestConfig)

local ChestOdds = {}

local RARITIES = ChestConfig.RARITIES
local RANK = ChestConfig.RANK
local TOP = #RARITIES

type Chest = ChestConfig.Chest

-- Upgrade chance by rank (1..5) for this chest at this Curse level.
local function chances(chest: Chest, curse: number?): { number }
	local p = table.create(TOP, 0)
	for rarity, chance in chest.upgrade do
		p[RANK[rarity]] = chance
	end
	if curse and curse > 1 and chest.curseMythicStep then
		p[4] = math.min(0.95, p[4] + chest.curseMythicStep * (curse - 1))
	end
	p[TOP] = 0
	return p
end
ChestOdds.chances = chances

local function promiseRank(chest: Chest, promise: string?): number
	local m = RANK[chest.start]
	if chest.floor then
		m = math.max(m, RANK[chest.floor])
	end
	if promise then
		m = math.max(m, RANK[promise])
	end
	return m
end

-- Unconditional distribution over final rank after HITS hits.
local function raw(chest: Chest, curse: number?): { number }
	local p = chances(chest, curse)
	local v = table.create(TOP, 0)
	v[RANK[chest.start]] = 1
	for _ = 1, ChestConfig.HITS do
		local n = table.create(TOP, 0)
		for r = 1, TOP do
			n[r] += v[r] * (1 - p[r])
			if r < TOP then
				n[r + 1] += v[r] * p[r]
			end
		end
		v = n
	end
	return v
end

-- Exact chance of each final rarity, { common = .., ..., mythic = .. }, summing to 1.
-- `cap` (optional) is the highest rarity this chest may end at (the first-chest rule).
function ChestOdds.final(chest: Chest, promise: string?, curse: number?, cap: string?): { [string]: number }
	local v = raw(chest, curse)
	local m = promiseRank(chest, promise)
	local top = if cap then math.max(m, math.min(TOP, RANK[cap])) else TOP
	local total = 0
	for r = m, top do
		total += v[r]
	end
	assert(total > 0, `{chest.id} can't reach {RARITIES[m]}`)
	local out = {}
	for r = 1, TOP do
		out[RARITIES[r]] = if r >= m and r <= top then v[r] / total else 0
	end
	return out
end

-- reach[t][r]: chance that a chest at rank r with t hits left ends at rank >= m.
local function reachTable(p: { number }, m: number): { { number } }
	local reach = {}
	reach[0] = table.create(TOP, 0)
	for r = 1, TOP do
		reach[0][r] = if r >= m then 1 else 0
	end
	for t = 1, ChestConfig.HITS do
		local row = table.create(TOP, 0)
		for r = 1, TOP do
			local up = if r < TOP then reach[t - 1][r + 1] else 0
			row[r] = p[r] * up + (1 - p[r]) * reach[t - 1][r]
		end
		reach[t] = row
	end
	return reach :: any
end

export type Hit = { rarity: string, up: boolean } -- the chest's rarity after this hit

-- Draws all five hits. `rng` returns a number in [0, 1).
-- Returns the hits in order and the final rarity.
-- `cap` (optional): redraw until the chest ends at or below it. Redrawing keeps the hits
-- exactly as likely as any other run that ends in range, so a capped chest has no tell.
function ChestOdds.sequence(chest: Chest, rng: () -> number, promise: string?, curse: number?, cap: string?): ({ Hit }, string)
	if cap and RANK[cap] >= promiseRank(chest, promise) and RANK[cap] < TOP then
		local hits, rarity
		for _ = 1, 500 do
			hits, rarity = ChestOdds.sequence(chest, rng, promise, curse)
			if RANK[rarity] <= RANK[cap] then
				return hits, rarity
			end
		end
		-- practically unreachable: walk the last draw back down to the cap
		for _, h in hits do
			if RANK[h.rarity] > RANK[cap] then
				h.rarity = cap
				h.up = false
			end
		end
		return hits, cap
	end
	local p = chances(chest, curse)
	local m = promiseRank(chest, promise)
	local reach = reachTable(p, m)
	local r = RANK[chest.start]
	assert(reach[ChestConfig.HITS][r] > 0, `{chest.id} can't reach {RARITIES[m]}`)
	local hits: { Hit } = {}
	for t = ChestConfig.HITS, 1, -1 do
		-- chance to go up, given that the promise is still kept from here
		local here = reach[t][r]
		local upChance = if r < TOP then p[r] * reach[t - 1][r + 1] / here else 0
		local up = rng() < upChance
		if up then
			r += 1
		end
		table.insert(hits, { rarity = RARITIES[r], up = up })
	end
	return hits, RARITIES[r]
end

export type Display = {
	id: string,
	name: string,
	start: string,
	odds: { { rarity: string, chance: number, text: string } }, -- final odds, rarities it can end at
	perHit: { { rarity: string, chance: number, text: string } }, -- chance one hit lifts it from this rarity
	promise: string?, -- set when this player's next chest is guaranteed by pity
}

-- Percent text that never rounds a real chance to "0%" or a sure thing to "100%".
function ChestOdds.percent(x: number): string
	if x <= 0 then
		return "0%"
	elseif x >= 1 then
		return "100%"
	end
	local pct = x * 100
	local text
	if pct >= 10 then
		text = string.format("%.1f%%", pct)
	elseif pct >= 1 then
		text = string.format("%.2f%%", pct)
	else
		text = string.format("%.3f%%", pct)
	end
	text = string.gsub(text, "%.?0+%%$", "%%")
	if text == "0%" then
		return "<0.001%"
	elseif text == "100%" then
		return ">99.9%"
	end
	return text
end

-- What the shop shows on the chest card: final odds for THIS player (pity included) and
-- the per-hit chances. `pity` is the player's counters, { legendary = n, mythic = n }.
function ChestOdds.display(chest: Chest, curse: number?, pity: { [string]: number }?, extra: string?, cap: string?): Display
	local promise = ChestOdds.higher(if pity then ChestOdds.pityPromise(pity) else nil, extra)
	local final = ChestOdds.final(chest, promise, curse, cap)
	local odds = {}
	for r = RANK[chest.start], TOP do
		local rarity = RARITIES[r]
		if final[rarity] > 0 then
			table.insert(odds, { rarity = rarity, chance = final[rarity], text = ChestOdds.percent(final[rarity]) })
		end
	end
	local p = chances(chest, curse)
	local perHit = {}
	for r = RANK[chest.start], TOP - 1 do
		table.insert(perHit, { rarity = RARITIES[r], chance = p[r], text = ChestOdds.percent(p[r]) })
	end
	local m = promiseRank(chest, promise)
	return {
		id = chest.id,
		name = chest.name,
		start = chest.start,
		odds = odds,
		perHit = perHit,
		promise = if m > RANK[chest.start] then RARITIES[m] else nil,
	}
end

-- The higher of two promises (either may be nil).
function ChestOdds.higher(a: string?, b: string?): string?
	if a and b then
		return if RANK[a] >= RANK[b] then a else b
	end
	return a or b
end

-- The rarity the NEXT chest is promised by pity, or nil.
-- Counters count chests opened since the last time you got that rarity (or better).
function ChestOdds.pityPromise(pity: { [string]: number }): string?
	if (pity.mythic or 0) + 1 >= ChestConfig.PITY.mythic then
		return "mythic"
	elseif (pity.legendary or 0) + 1 >= ChestConfig.PITY.legendary then
		return "legendary"
	end
	return nil
end

-- Counters after a chest ends at `rarity`.
function ChestOdds.advancePity(pity: { [string]: number }, rarity: string): { [string]: number }
	local r = RANK[rarity]
	return {
		legendary = if r >= RANK.legendary then 0 else (pity.legendary or 0) + 1,
		mythic = if r >= RANK.mythic then 0 else (pity.mythic or 0) + 1,
	}
end

return ChestOdds
