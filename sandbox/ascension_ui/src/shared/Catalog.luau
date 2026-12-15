--!strict
-- Catalog: everything the shop sells, split into two stores that never mix.
-- ASCENSION UI SANDBOX. Prices are the GDD's starting numbers, to be tested.
--
-- THE RULE (Jason, 15 Dec): chests hold real power gear, so chests, chest keys,
-- Ankhs and Shards must never be bought with Robux or with anything Robux buys.
-- Otherwise chests become paid random items under Roblox's policy.
-- Catalog.validate() enforces it and the server refuses to start if it fails.
-- tests/catalog_rules.luau runs the same check offline.

local Catalog = {}

-- What a Robux product may grant. Anything else is refused by validate().
Catalog.ROBUX_MAY_GRANT = {
	outfit = true,
	weaponSkin = true, -- a re-tint of gear you already own, never the gear itself
	emote = true,
	auraColourway = true, -- a colourway of an aura layer you already earned
	title = true,
	trail = true,
	pass = true, -- the Ascent Pass premium track (cosmetics and titles only)
}

-- What a Robux product must never grant, whatever it is called.
Catalog.ROBUX_NEVER_GRANTS = {
	ankhs = true,
	shards = true,
	keys = true,
	chest = true,
	gear = true,
	relic = true,
	auraTier = true,
	checkpoint = true,
	xp = true,
}

export type RobuxItem = {
	id: string,
	name: string,
	kind: string, -- one of ROBUX_MAY_GRANT
	price: number, -- Robux
	productId: number?, -- set when Jason creates the Developer Product; nil = not set up
	blurb: string,
	role: string?,
	tower: string?,
}

-- Direct cosmetics: rotating daily/weekly in the real game. No randomness.
Catalog.robuxFeatured = {
	{ id = "outfit_sunpriest", name = "Sun Priest Robes", kind = "outfit", price = 399, blurb = "Linen and gold, hub and climb.", tower = "egypt" },
	{ id = "skin_obsidian_khopesh", name = "Obsidian Edge", kind = "weaponSkin", price = 249, blurb = "Re-tints any sword you own.", tower = "egypt" },
	{ id = "emote_weighing", name = "Weighing of Hearts", kind = "emote", price = 149, blurb = "Hub emote." },
	{ id = "aura_tide_violet", name = "Violet Tide", kind = "auraColourway", price = 299, blurb = "Colourway for Sobek's tidal ring. Needs the ring.", tower = "egypt" },
	{ id = "title_unbowed", name = "Title: The Unbowed", kind = "title", price = 99, blurb = "Shown over your name." },
	{ id = "trail_frost_runes", name = "Frost Rune Trail", kind = "trail", price = 199, blurb = "Hub trail.", tower = "norse" },
} :: { RobuxItem }

Catalog.ascentPass = {
	id = "ascent_pass_s1",
	name = "Ascent Pass: Season 1",
	kind = "pass",
	price = 449,
	productId = nil :: number?,
	tiers = 50,
	blurb = "50 tiers. The premium track holds cosmetics and titles only: no Ankhs, no keys, no gear.",
	preview = {
		{ tier = 1, free = "Title: Climber", premium = "Lapis Robes" },
		{ tier = 5, free = "Emote: Salute", premium = "Gilded Khopesh skin" },
		{ tier = 10, free = "Hub trail: Sand", premium = "Aura colourway: Dusk" },
		{ tier = 25, free = "Banner: Eye", premium = "Outfit: Bennu Plumes" },
		{ tier = 50, free = "Title: Ascended", premium = "Aura colourway: Eclipse Gold" },
	},
}

Catalog.vip = {
	name = "VIP server",
	price = 199,
	period = "month",
	blurb = "A private hub and runs for your crew. Buy it from the Servers tab on the game page.",
}

-- Earned-only store ---------------------------------------------------------

export type Chest = {
	id: string,
	name: string,
	ankhs: number?, -- price in Ankhs, nil = can't be bought
	keys: number?, -- or this many keys
	source: string, -- how you earn it, shown on the card
	odds: { [string]: number }, -- rarity -> chance, sums to 1
}

Catalog.chests = {
	{
		id = "temple",
		name = "Temple Chest",
		ankhs = 500,
		source = "500 Ankhs",
		odds = { common = 0.60, rare = 0.28, epic = 0.10, legendary = 0.019, mythic = 0.001 },
	},
	{
		id = "gilded",
		name = "Gilded Chest",
		ankhs = 1500,
		keys = 1,
		source = "1,500 Ankhs or 1 god key",
		odds = { common = 0.15, rare = 0.45, epic = 0.30, legendary = 0.09, mythic = 0.01 },
	},
	{
		id = "divine",
		name = "Divine Chest",
		source = "Cursed god kills and Weekly Trials only",
		odds = { common = 0, rare = 0, epic = 0, legendary = 0.90, mythic = 0.10 },
	},
} :: { Chest }

Catalog.PITY = 40 -- a Legendary or better within this many chests
-- Duplicate gear turns into Shards; the Shard shop sells the exact item you pick.
Catalog.shardsForDuplicate = { common = 5, rare = 15, epic = 40, legendary = 120, mythic = 300 } :: { [string]: number }
Catalog.shardPrice = { common = 30, rare = 90, epic = 240, legendary = 720, mythic = 1800 } :: { [string]: number }

function Catalog.chest(id: string): Chest?
	for _, c in Catalog.chests do
		if c.id == id then
			return c
		end
	end
	return nil
end

function Catalog.robuxItem(id: string): RobuxItem?
	for _, item in Catalog.robuxFeatured do
		if item.id == id then
			return item
		end
	end
	if id == Catalog.ascentPass.id then
		return Catalog.ascentPass :: any
	end
	return nil
end

-- Returns a list of problems; empty means the catalog obeys the rule.
function Catalog.validate(): { string }
	local problems = {}
	local robux = table.clone(Catalog.robuxFeatured)
	table.insert(robux, Catalog.ascentPass :: any)
	for _, item in robux do
		if not Catalog.ROBUX_MAY_GRANT[item.kind] then
			table.insert(problems, `Robux item {item.id} grants '{item.kind}', which Robux may not sell`)
		end
		if Catalog.ROBUX_NEVER_GRANTS[item.kind] then
			table.insert(problems, `Robux item {item.id} grants '{item.kind}': forbidden`)
		end
	end
	for _, row in Catalog.ascentPass.preview do
		for _, reward in { row.free, row.premium } do
			local lower = string.lower(reward)
			for _, word in { "ankh", "key", "chest", "shard", "relic" } do
				if string.find(lower, word, 1, true) then
					table.insert(problems, `Ascent Pass tier {row.tier} reward '{reward}' looks like '{word}'`)
				end
			end
		end
	end
	for _, chest in Catalog.chests do
		local sum = 0
		for _, p in chest.odds do
			sum += p
		end
		if math.abs(sum - 1) > 1e-6 then
			table.insert(problems, `{chest.id} odds add up to {sum}, not 1`)
		end
		-- (chest :: any).robux would mean someone added a Robux price to a chest.
		if (chest :: any).robux or (chest :: any).productId then
			table.insert(problems, `{chest.id} has a Robux price: chests are earned only`)
		end
	end
	return problems
end

return Catalog
