--!strict
-- Theme: every colour, font and size the Ascension UI uses, in one place.
-- ASCENSION UI SANDBOX. Tune here, never in the widget code.
--
-- Rules baked in (from the move-sets doc and the vault):
-- * Red belongs to the boss. The only red on the HUD is the boss health bar
--   and boss telegraph cues. Player and crew health use the role colour and
--   turn sand-white, never red, when low.
-- * Colour is never the only signal: every rarity has a symbol and a name,
--   every role has a shape.
-- * The Robux store is green (Roblox's own Robux colour). The Temple Treasury
--   (Ankhs, chests, keys, shards) is gold. The two never share a screen.

local rgb = Color3.fromRGB
local hex = Color3.fromHex

local Theme = {}

Theme.colour = {
	ink = hex("0A0E1A"), -- panel backgrounds
	night = hex("121A2E"), -- raised panels and idle buttons
	lapis = hex("1E3A78"), -- Egypt's lapis, selected states
	line = hex("3A4A6E"), -- hairlines
	sand = hex("F3E6C8"), -- main text
	mute = hex("9AA3B8"), -- secondary text
	gold = hex("FFC83D"), -- Ankhs, treasury, ultimate charge
	goldDeep = hex("8A5A12"),
	robux = hex("00B06F"), -- Robux store only
	robuxDeep = hex("0B3B2A"),
	boss = hex("E0313B"), -- boss health and boss telegraphs only
	stagger = hex("FFC83D"),
	low = hex("FFF4D6"), -- player health when low: bright, not red
	down = hex("6B7389"),
	white = rgb(255, 255, 255),
}

-- Role core colours and shapes (move-sets doc). The shape is drawn by Widgets.roleCrest.
Theme.roles = {
	Warrior = { colour = hex("FF9F1C"), shape = "crescent", short = "WAR" },
	Mage = { colour = hex("6C5CFF"), shape = "ring", short = "MAG" },
	Shield = { colour = hex("1FD1C1"), shape = "hex", short = "SHD" },
	Healer = { colour = hex("2EE27A"), shape = "petal", short = "HEA" },
} :: { [string]: { colour: Color3, shape: string, short: string } }
Theme.roleOrder = { "Warrior", "Mage", "Shield", "Healer" }

-- Rarity colours come from the gear kit's gem colours (GearManifest paint table),
-- so a Legendary sword's gem and its card border match.
Theme.rarities = {
	common = { name = "Common", colour = hex("B9B4AA"), symbol = "●", order = 1 },
	rare = { name = "Rare", colour = rgb(60, 140, 255), symbol = "◆", order = 2 },
	epic = { name = "Epic", colour = rgb(170, 80, 255), symbol = "▲", order = 3 },
	legendary = { name = "Legendary", colour = rgb(255, 170, 40), symbol = "★", order = 4 },
	mythic = { name = "Mythic", colour = rgb(255, 45, 85), symbol = "✦", order = 5 },
} :: { [string]: { name: string, colour: Color3, symbol: string, order: number } }
Theme.rarityOrder = { "common", "rare", "epic", "legendary", "mythic" }

Theme.towers = {
	egypt = { name = "Egypt", accent = hex("FFC83D"), home = "Healer" },
	norse = { name = "Norse", accent = hex("BFE6FF"), home = "Warrior" },
	greek = { name = "Greek", accent = hex("C98B3A"), home = "Shield" },
	japan = { name = "Japan", accent = hex("FF9EC8"), home = "Mage" },
} :: { [string]: { name: string, accent: Color3, home: string } }
Theme.towerOrder = { "egypt", "norse", "greek", "japan" }

Theme.font = {
	title = Enum.Font.Bodoni, -- headings, boss names
	bold = Enum.Font.GothamBold,
	black = Enum.Font.GothamBlack,
	body = Enum.Font.GothamMedium,
}

-- Roblox draws U+E002 as the Robux icon in every font.
Theme.ROBUX = utf8.char(0xE002)

-- Sizes are in design pixels. The HUD is laid out for a 900 x 420 landscape phone
-- and UIScale stretches it (see Hud.fit).
Theme.size = {
	designHeight = 420,
	attack = 92, -- the big button under your right thumb
	action = 64, -- Dodge, Skill, Ultimate
	small = 46, -- Jump, lock-on switch
	gap = 10,
	corner = 10,
	edge = 16, -- distance from the safe-area edge
}

-- Button size setting (Settings panel) multiplies the action cluster.
Theme.buttonScale = { S = 0.85, M = 1, L = 1.18 } :: { [string]: number }

return Theme
