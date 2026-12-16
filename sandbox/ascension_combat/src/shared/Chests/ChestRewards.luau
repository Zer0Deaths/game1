--!strict
-- ChestRewards: what the climb pays toward chests, by tower. ASCENSION, roadmap item 4.
--
-- Jason (16 Dec): common chests can flow (about 5 an hour), better chests should take a
-- grind (1 to 2 an hour), Mythic keys are very rare, and the harder towers (Japan, then
-- Norse, then Rome, in unlock order after Egypt) pay more Marks and drop more keys.
-- Everything here is earned in play. Nothing is ever sold for Robux (Jason chose
-- "Robux buys looks only" on 16 Dec).
--
-- The live build's reward() pays 10-20 Marks x tier per floor and 150/300/500 per god
-- (tier = which god of the tower: floor 10, 20, 30). This module keeps that formula and
-- multiplies it by the tower, and replaces "a key on every god kill" with chances.

local ChestRewards = {}

export type Tower = {
	name: string,
	marks: number, -- multiplies every Mark the floor or god pays
	gildedKey: number, -- chance a normal god kill drops a Gilded key
	mythicKey: number, -- chance any god kill drops a Mythic key
}

-- Unlock order. Gear for the fourth tower still uses the "greek" set until Rome is drawn.
ChestRewards.ORDER = { "egypt", "japan", "norse", "rome" }
ChestRewards.TOWERS = {
	egypt = { name = "Egypt", marks = 1.0, gildedKey = 0.45, mythicKey = 0.015 },
	japan = { name = "Japan", marks = 1.4, gildedKey = 0.60, mythicKey = 0.025 },
	norse = { name = "Norse", marks = 1.8, gildedKey = 0.75, mythicKey = 0.035 },
	rome = { name = "Rome", marks = 2.2, gildedKey = 0.90, mythicKey = 0.05 },
} :: { [string]: Tower }

-- A Cursed god drops a Divine chest instead of rolling for a Gilded key, and each Curse
-- level adds this to the Mythic key chance.
ChestRewards.CURSE_MYTHIC_KEY = 0.005
ChestRewards.GOD_MARKS = { 150, 300, 500 }

export type Drop = { marks: number, keys: number, mythicKeys: number, divine: number, curse: number? }

-- One cleared floor (or god, when `boss`). `tier` is 1..3, `curse` 0..5.
-- `rng` returns [0, 1); `int(a, b)` returns a whole number in [a, b].
function ChestRewards.clear(tower: string, tier: number, boss: boolean, curse: number, rng: () -> number, int: (number, number) -> number): Drop
	local t = ChestRewards.TOWERS[tower]
	assert(t, "unknown tower " .. tostring(tower))
	local drop: Drop = { marks = 0, keys = 0, mythicKeys = 0, divine = 0 }
	if not boss then
		drop.marks = math.floor(int(10, 20) * tier * t.marks + 0.5)
		return drop
	end
	drop.marks = math.floor(ChestRewards.GOD_MARKS[math.clamp(tier, 1, 3)] * t.marks + 0.5)
	if curse > 0 then
		drop.divine = 1
		drop.curse = curse
	elseif rng() < t.gildedKey then
		drop.keys = 1
	end
	if rng() < t.mythicKey + ChestRewards.CURSE_MYTHIC_KEY * curse then
		drop.mythicKeys = 1
	end
	return drop
end

-- Adds a drop to a saved profile table (same fields ChestService reads).
function ChestRewards.grant(d: any, drop: Drop)
	d.Marks = (d.Marks or 0) + drop.marks
	d.Keys = (d.Keys or 0) + drop.keys
	d.MythicKeys = (d.MythicKeys or 0) + drop.mythicKeys
	if drop.divine > 0 then
		d.DivineChests = (d.DivineChests or 0) + drop.divine
		local curses = table.clone(type(d.DivineCurses) == "table" and d.DivineCurses or {})
		table.insert(curses, drop.curse or 1)
		d.DivineCurses = curses
	end
end

return ChestRewards
