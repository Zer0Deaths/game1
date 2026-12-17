"""How every gear part is painted, by (tower, rarity, role).

The meshes never change with rarity: this table does. Rarity has to read at
a glance on a phone screen, from across an arena:

    common     dull iron and leather, no glow
    rare       clean steel, blue gems
    epic       gilded trim, purple gems that glow faintly
    legendary  gold, orange Neon inlays + the legendary flair ring
    mythic     the tower's divine material, red Neon + the mythic flair orbit

Each entry is (Roblox Material, (r, g, b), roughness, metallic, glow) where
glow is the emission strength used for the Blender preview (0 = none). In
Roblox, glow > 1 means Material Neon.
"""

RARITIES = ("common", "rare", "epic", "legendary", "mythic")
TOWERS = ("egypt", "norse", "greek", "japan")

# Every role gets gear from every tower. Each tower is best at one role: it has
# the most variants for it, and its gear gives that role a small bonus. Kept
# small on purpose so players still mix towers for the look they want.
AFFINITY = {"norse": "warrior", "greek": "shield", "japan": "mage", "egypt": "healer"}
AFFINITY_BONUS = 0.05  # +8% to the role's main stat when the gear's tower matches the player's role

RARITY_COLOUR = {
    "common": (158, 152, 140),
    "rare": (60, 140, 255),
    "epic": (170, 80, 255),
    "legendary": (255, 170, 40),
    "mythic": (255, 45, 85),
}

IRON = ("Metal", (104, 102, 98), 0.6, 1.0, 0)
STEEL = ("Metal", (172, 177, 184), 0.32, 1.0, 0)
BRIGHT = ("Metal", (205, 210, 216), 0.22, 1.0, 0)
GOLD = ("Foil", (236, 184, 72), 0.25, 1.0, 0)
BRONZE = ("Metal", (150, 104, 58), 0.45, 1.0, 0)
DARK_BRONZE = ("Metal", (104, 76, 46), 0.6, 1.0, 0)
LEATHER = ("Leather", (82, 56, 38), 0.75, 0.0, 0)
WOOD = ("Wood", (112, 80, 50), 0.8, 0.0, 0)

# Tower identity: what each tower's gear is made of at rare and above, and
# its mythic "divine material".
TOWER = {
    "egypt": {
        "linen": (238, 232, 214),
        "mythic_linen": (250, 246, 232),
        "body_rare": ("Plastic", (34, 70, 150), 0.4, 0.0, 0),      # lapis
        "cloth": ("Fabric", (226, 214, 180), 0.9, 0.0, 0),          # linen
        "grip_rare": ("Fabric", (30, 130, 130), 0.8, 0.0, 0),       # turquoise wrap
        "trim_rare": ("Metal", (196, 148, 64), 0.35, 1.0, 0),
        "mythic_blade": ("Basalt", (28, 24, 34), 0.15, 0.3, 0),     # obsidian
        "mythic_body": ("Basalt", (24, 20, 30), 0.2, 0.2, 0),
        "mythic_trim": GOLD,
    },
    "norse": {
        "linen": (196, 184, 160),
        "mythic_linen": (226, 234, 242),
        "body_rare": ("Wood", (128, 36, 28), 0.7, 0.0, 0),          # painted planks
        "cloth": ("Fabric", (70, 62, 54), 0.95, 0.0, 0),            # wool
        "grip_rare": ("Leather", (54, 38, 28), 0.7, 0.0, 0),
        "trim_rare": ("Metal", (176, 140, 72), 0.4, 1.0, 0),        # brass
        "mythic_blade": ("Ice", (170, 216, 242), 0.15, 0.5, 0),     # frost steel
        "mythic_body": ("Ice", (150, 196, 228), 0.2, 0.3, 0),
        "mythic_trim": ("Metal", (232, 238, 246), 0.2, 1.0, 0),
    },
    "greek": {
        "linen": (232, 224, 202),
        "mythic_linen": (244, 240, 230),
        "body_rare": ("Metal", (182, 118, 62), 0.35, 1.0, 0),       # polished bronze
        "cloth": ("Fabric", (150, 36, 32), 0.9, 0.0, 0),            # crimson
        "grip_rare": ("Leather", (120, 40, 34), 0.7, 0.0, 0),
        "trim_rare": ("Metal", (190, 130, 70), 0.35, 1.0, 0),
        "mythic_blade": ("Marble", (238, 232, 218), 0.3, 0.2, 0),   # celestial marble
        "mythic_body": ("Marble", (240, 236, 226), 0.35, 0.1, 0),
        "mythic_trim": GOLD,
    },
    "japan": {
        "linen": (240, 238, 232),
        "mythic_linen": (250, 248, 244),
        "body_rare": ("Plastic", (142, 26, 30), 0.25, 0.0, 0),      # red lacquer
        "cloth": ("Fabric", (34, 40, 84), 0.9, 0.0, 0),             # indigo
        "grip_rare": ("Fabric", (30, 34, 70), 0.85, 0.0, 0),
        "trim_rare": ("Metal", (70, 48, 40), 0.4, 1.0, 0),          # shakudo
        "mythic_blade": ("Metal", (150, 20, 34), 0.18, 1.0, 0),     # blood-moon steel
        "mythic_body": ("Plastic", (20, 16, 18), 0.15, 0.0, 0),     # black lacquer
        "mythic_trim": GOLD,
    },
}


def _glow(rarity, strength):
    return ("Neon" if strength >= 2 else "Glass", RARITY_COLOUR[rarity], 0.2, 0.0, strength)


def paint(tower, rarity, role):
    t = TOWER[tower]
    r = rarity
    if role == "blade":
        return {"common": IRON, "rare": STEEL, "epic": BRIGHT, "legendary": BRIGHT,
                "mythic": t["mythic_blade"]}[r]
    if role == "trim":
        return {"common": DARK_BRONZE, "rare": t["trim_rare"], "epic": GOLD, "legendary": GOLD,
                "mythic": t["mythic_trim"]}[r]
    if role == "grip":
        return {"common": LEATHER, "rare": t["grip_rare"], "epic": t["grip_rare"],
                "legendary": ("Leather", (40, 30, 26), 0.6, 0.0, 0), "mythic": ("Leather", (26, 20, 22), 0.5, 0.0, 0)}[r]
    if role == "body":
        return {"common": WOOD, "rare": t["body_rare"], "epic": t["body_rare"],
                "legendary": ("Metal", (236, 226, 200), 0.3, 1.0, 0), "mythic": t["mythic_body"]}[r]
    if role == "gem":
        return {"common": ("Slate", (96, 90, 84), 0.8, 0.0, 0), "rare": _glow("rare", 0.6),
                "epic": _glow("epic", 0.9), "legendary": _glow("legendary", 2.5), "mythic": _glow("mythic", 3)}[r]
    if role == "glow":
        return {"common": ("Metal", (70, 62, 52), 0.6, 1.0, 0), "rare": ("Metal", RARITY_COLOUR["rare"], 0.3, 0.6, 0),
                "epic": _glow("epic", 0.9), "legendary": _glow("legendary", 2.2), "mythic": _glow("mythic", 2.6)}[r]
    if role == "fur":
        return {"common": ("Fabric", (110, 92, 72), 1.0, 0.0, 0), "rare": ("Fabric", (88, 78, 70), 1.0, 0.0, 0),
                "epic": ("Fabric", (60, 56, 54), 1.0, 0.0, 0), "legendary": ("Fabric", (232, 228, 220), 1.0, 0.0, 0),
                "mythic": ("Fabric", (30, 28, 32), 1.0, 0.0, 0)}[r]
    if role == "cloth":
        if r == "common":
            return ("Fabric", (120, 108, 88), 0.95, 0.0, 0)
        if r == "mythic":
            return ("Fabric", (36, 30, 36), 0.9, 0.0, 0)
        return t["cloth"]
    if role == "ebony":  # black lacquer and dark wood: Anubis masks, eboshi caps (armour set B)
        return {"common": ("Wood", (58, 46, 38), 0.8, 0.0, 0), "rare": ("Plastic", (30, 28, 34), 0.3, 0.0, 0),
                "epic": ("Plastic", (22, 20, 26), 0.2, 0.0, 0), "legendary": ("Plastic", (16, 14, 18), 0.15, 0.0, 0),
                "mythic": t["mythic_body"]}[r]
    if role == "hide":  # spotted or tawny pelts: the sem priest's leopard skin (armour set B)
        return {"common": ("Leather", (132, 104, 70), 0.85, 0.0, 0), "rare": ("Fabric", (184, 140, 76), 0.9, 0.0, 0),
                "epic": ("Fabric", (200, 152, 74), 0.85, 0.0, 0), "legendary": ("Fabric", (226, 196, 128), 0.8, 0.0, 0),
                "mythic": ("Fabric", (238, 226, 196), 0.75, 0.0, 0)}[r]
    if role == "linen":  # pale undyed cloth: robes, linothorax, masks, paper charms (armour set B)
        if r == "common":
            return ("Fabric", (176, 164, 140), 0.95, 0.0, 0)
        if r == "mythic":
            return ("Fabric", t["mythic_linen"], 0.8, 0.0, 0)
        return ("Fabric", t["linen"], 0.9, 0.0, 0)
    raise ValueError(role)
