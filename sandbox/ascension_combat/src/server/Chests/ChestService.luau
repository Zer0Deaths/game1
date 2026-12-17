--!strict
-- ChestService: opening a chest on the server. No Instances: it works on the player's
-- saved data table `d` so it runs the same in Studio and in the Lune tests.
--
-- Flow (client asks, server decides, client only shows):
--   1. open(d, role, chestId, pay)  takes the payment, draws all five hits and the item,
--      puts the item in the Bag and saves the reveal as d.ChestReveal. The answer says
--      only the chest and its starting rarity. The result is already the player's, so
--      leaving mid-reveal loses nothing and can't re-roll anything.
--   2. hit(d)  x5  each call tells the client what ONE hit did (the rarity after it). The
--      client never holds hits it hasn't shown, so nobody can peek ahead.
--   3. the fifth hit also returns the item, whether it was a repeat, and any Shards.
--   skip(d) shows the rest at once (accessibility / "open fast" setting).
-- While a reveal is unfinished, open() refuses a new chest and the client resumes it.
--
-- Profile fields used (the live build's names where they exist):
--   ChestsOpened (count, for the first-chest promise), Marks, Keys (Gilded), MythicKeys, DivineChests (count), DivineCurses (optional list of curse levels, oldest
--   first), Shards, Inventory.gear (id -> 1), ChestPity { legendary, mythic }, ChestReveal.
--   An old numeric d.Pity is read once as the Legendary counter.

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Chests")
local ChestConfig = require(shared:WaitForChild("ChestConfig"))
local ChestOdds = require(shared:WaitForChild("ChestOdds"))
local ChestLoot = require(shared:WaitForChild("ChestLoot"))

local problems = ChestConfig.validate()
assert(#problems == 0, "chest config breaks the rules:\n" .. table.concat(problems, "\n"))

local ChestService = {}

export type Result = { ok: boolean, reason: string?, [string]: any }

local function reject(reason: string): Result
	return { ok = false, reason = reason }
end

function ChestService.pity(d: any): { [string]: number }
	if type(d.ChestPity) == "table" then
		return { legendary = d.ChestPity.legendary or 0, mythic = d.ChestPity.mythic or 0 }
	end
	return { legendary = if type(d.Pity) == "number" then d.Pity else 0, mythic = 0 }
end

-- The highest rarity this player's next open of `chest` may give: FIRST_CHEST_MAX on their
-- very first chest when the chest starts below it, otherwise nil (no cap).
function ChestService.firstCap(d: any, chest: any): string?
	local cap = ChestConfig.FIRST_CHEST_MAX
	if (d.ChestsOpened or 0) ~= 0 or not cap or ChestConfig.RANK[chest.start] >= ChestConfig.RANK[cap] then
		return nil
	end
	return cap
end

-- What the shop card shows for this player right now.
function ChestService.cards(d: any): { any }
	local pity = ChestService.pity(d)
	local first = (d.ChestsOpened or 0) == 0 and ChestConfig.FIRST_CHEST or nil
	local out = {}
	for _, chest in ChestConfig.chests do
		local curse = if chest.id == "divine" and type(d.DivineCurses) == "table" then d.DivineCurses[1] else nil
		local card = ChestOdds.display(chest, curse, pity, first, ChestService.firstCap(d, chest)) :: any
		card.sources = chest.sources
		card.pity = {
			legendary = ChestConfig.PITY.legendary - pity.legendary,
			mythic = ChestConfig.PITY.mythic - pity.mythic,
		}
		table.insert(out, card)
	end
	return out
end

-- How the chest is paid for. `pay` picks the source kind when a chest has more than one.
local function payment(d: any, chest: ChestConfig.Chest, pay: string?): (any?, string?)
	for _, s in chest.sources do
		if pay == nil or pay == s.kind then
			if s.kind == "marks" then
				if (d.Marks or 0) < (s.cost or 0) then
					return nil, `Earn {(s.cost or 0) - (d.Marks or 0)} more Marks on the climb.`
				end
				return { field = "Marks", amount = s.cost }, nil
			elseif s.kind == "godKey" then
				if (d.Keys or 0) < (s.cost or 1) then
					if pay == nil then
						continue
					end
					return nil, "Gilded keys drop from gods. Harder towers drop more."
				end
				return { field = "Keys", amount = s.cost or 1 }, nil
			elseif s.kind == "mythicKey" then
				if (d.MythicKeys or 0) < (s.cost or 1) then
					return nil, "Mythic keys drop from gods. Harder towers drop more."
				end
				return { field = "MythicKeys", amount = s.cost or 1 }, nil
			elseif s.kind == "cursedGod" then
				if (d.DivineChests or 0) < 1 then
					return nil, "Defeat a Cursed god to earn a Divine Chest."
				end
				return { field = "DivineChests", amount = 1 }, nil
			end
		end
	end
	return nil, "Choose a valid payment."
end

local draw: (d: any, role: string?, chest: ChestConfig.Chest, cost: any?, rng: () -> number) -> Result

-- `rng` returns [0, 1); on Roblox pass `function() return random:NextNumber() end`.
function ChestService.open(d: any, role: string?, chestId: string, pay: string?, rng: () -> number): Result
	if d.ChestReveal then
		return reject("Finish opening your last chest first.")
	end
	local chest = ChestConfig.chest(chestId)
	if not chest then
		return reject("Unknown chest.")
	end
	if pay ~= nil then
		local known = false
		for _, s in chest.sources do
			known = known or s.kind == pay
		end
		if not known then
			return reject("Choose a valid payment.")
		end
	end
	local cost, why = payment(d, chest, pay)
	if not cost then
		return reject(why or "Choose a valid payment.")
	end
	return draw(d, role, chest, cost, rng)
end

-- A free chest the server gives (the First Ascent tutorial's prologue chest). Never call it
-- from a client request: the caller guards that it happens once (Tutorial.chest).
function ChestService.grant(d: any, role: string?, chestId: string, rng: () -> number): Result
	if d.ChestReveal then
		return reject("Finish opening your last chest first.")
	end
	local chest = ChestConfig.chest(chestId)
	if not chest then
		return reject("Unknown chest.")
	end
	return draw(d, role, chest, nil, rng)
end

-- Draws all hits and the item, banks the item and starts the reveal. `cost` nil = free.
draw = function(d: any, role: string?, chest: ChestConfig.Chest, cost: any?, rng: () -> number): Result
	local curse = nil
	if chest.id == "divine" and type(d.DivineCurses) == "table" and #d.DivineCurses > 0 then
		curse = d.DivineCurses[1]
	end
	local pity = ChestService.pity(d)
	local promise = ChestOdds.pityPromise(pity)
	local isFirst = (d.ChestsOpened or 0) == 0
	if isFirst and ChestConfig.FIRST_CHEST then
		promise = ChestOdds.higher(promise, ChestConfig.FIRST_CHEST)
	end
	local hits, rarity = ChestOdds.sequence(chest, rng, promise, curse, ChestService.firstCap(d, chest))

	local gear = if type(d.Inventory) == "table" and type(d.Inventory.gear) == "table" then d.Inventory.gear else {}
	-- the first chest can be any weapon (any role) or any armour; the reveal card offers a role
	-- switch when the weapon is for another role (First Ascent Tutorial)
	local firstAny = isFirst and ChestConfig.FIRST_CHEST ~= nil
	local item, duplicate = ChestLoot.pick(rarity, if firstAny then nil else role, gear, rng)
	local shards = if duplicate then ChestConfig.SHARDS_FOR_DUPLICATE[rarity] else 0

	-- commit everything at once; saved tables are replaced, never edited in place
	local inventory = table.clone(d.Inventory or { gear = {}, slots = {} })
	inventory.gear = table.clone(gear)
	inventory.gear[item] = 1
	d.Inventory = inventory
	if cost then
		d[cost.field] -= cost.amount
	end
	if cost and cost.field == "DivineChests" and type(d.DivineCurses) == "table" and #d.DivineCurses > 0 then
		local curses = table.clone(d.DivineCurses)
		table.remove(curses, 1)
		d.DivineCurses = curses
	end
	d.Shards = (d.Shards or 0) + shards
	d.ChestPity = ChestOdds.advancePity(pity, rarity)
	d.ChestsOpened = (d.ChestsOpened or 0) + 1
	d.Pity = d.ChestPity.legendary -- keep the live build's single counter in step
	d.ChestReveal = {
		chest = chest.id,
		start = chest.start,
		hits = hits,
		shown = 0,
		item = item,
		rarity = rarity,
		duplicate = duplicate,
		shards = shards,
		pity = promise,
	}
	return { ok = true, chest = chest.id, start = chest.start, hits = ChestConfig.HITS }
end

local function finish(d: any, r: any): Result
	d.ChestReveal = nil
	return {
		ok = true,
		item = r.item,
		rarity = r.rarity,
		duplicate = r.duplicate,
		shards = r.shards,
		pity = r.pity, -- "legendary" / "mythic" when a guarantee delivered it (show it after the reveal)
		card = ChestLoot.describe(r.item),
	}
end

-- Shows the next hit. On the last hit the answer also carries the item.
function ChestService.hit(d: any): Result
	local r = d.ChestReveal
	if not r then
		return reject("No chest to open.")
	end
	local n = r.shown + 1
	local h = r.hits[n]
	local reveal = table.clone(r)
	reveal.shown = n
	d.ChestReveal = reveal
	local out: Result = { ok = true, hit = n, rarity = h.rarity, up = h.up }
	if n >= #r.hits then
		local last = finish(d, reveal)
		for k, v in last do
			if k ~= "rarity" then
				out[k] = v
			end
		end
	end
	return out
end

-- Shows every remaining hit at once.
function ChestService.skip(d: any): Result
	local r = d.ChestReveal
	if not r then
		return reject("No chest to open.")
	end
	local rest = {}
	for i = r.shown + 1, #r.hits do
		table.insert(rest, r.hits[i])
	end
	local out = finish(d, r)
	out.hits = rest
	return out
end

-- For a client that rejoined mid-reveal: where the chest is up to (no hidden hits).
function ChestService.resume(d: any): Result?
	local r = d.ChestReveal
	if not r then
		return nil
	end
	local rarity = if r.shown > 0 then r.hits[r.shown].rarity else r.start
	return { ok = true, chest = r.chest, start = r.start, shown = r.shown, rarity = rarity, hits = #r.hits }
end

return ChestService
