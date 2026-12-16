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
AFFINITY_BONUS = 0.08  # +8% to the role's main stat when the gear's tower matches the player's role

RARITY_COLOUR = {
    "common": (158, 152, 140),
    "rare": (60, 140, 255),
    "epic": (170, 80, 255),
    "legendary": (255, 170, 40),
    "mythic": (255, 45, 85),
}

# Toon palette (v2, 16 Dec): bright, saturated, mostly SmoothPlastic so it reads
# the same in a ViewportFrame (one flat light, no reflections) as in the world.
# Shading comes from the vertex colours baked by roblox_look.py, which only
# darken, so base colours sit at the highlight end.
SP = "SmoothPlastic"
IRON = (SP, (150, 158, 170), 0.6, 0.0, 0)
STEEL = (SP, (190, 205, 222), 0.35, 0.0, 0)
BRIGHT = (SP, (212, 222, 238), 0.25, 0.0, 0)
GOLD = ("Foil", (255, 200, 60), 0.25, 1.0, 0)
BRONZE = (SP, (200, 130, 70), 0.45, 0.0, 0)
DARK_BRONZE = (SP, (170, 115, 65), 0.6, 0.0, 0)
LEATHER = (SP, (125, 80, 50), 0.75, 0.0, 0)
WOOD = (SP, (170, 115, 65), 0.8, 0.0, 0)

# Tower identity: what each tower's gear is made of at rare and above, and
# its mythic "divine material".
TOWER = {
    "egypt": {
        "body_rare": (SP, (40, 95, 215), 0.4, 0.0, 0),        # lapis
        "cloth": (SP, (248, 238, 208), 0.9, 0.0, 0),          # linen
        "grip_rare": (SP, (40, 195, 190), 0.8, 0.0, 0),       # turquoise wrap
        "trim_rare": (SP, (240, 180, 70), 0.35, 0.0, 0),
        "mythic_blade": (SP, (70, 45, 110), 0.15, 0.0, 0),    # obsidian, violet sheen
        "mythic_body": (SP, (55, 38, 90), 0.2, 0.0, 0),
        "mythic_trim": GOLD,
    },
    "norse": {
        "body_rare": (SP, (205, 55, 40), 0.7, 0.0, 0),        # painted planks
        "cloth": (SP, (130, 112, 95), 0.95, 0.0, 0),          # wool
        "grip_rare": (SP, (110, 72, 48), 0.7, 0.0, 0),
        "trim_rare": (SP, (220, 172, 85), 0.4, 0.0, 0),       # brass
        "mythic_blade": (SP, (165, 228, 255), 0.15, 0.0, 0),  # frost steel
        "mythic_body": (SP, (130, 205, 250), 0.2, 0.0, 0),
        "mythic_trim": (SP, (245, 250, 255), 0.2, 0.0, 0),
    },
    "greek": {
        "body_rare": (SP, (225, 145, 65), 0.35, 0.0, 0),      # polished bronze
        "cloth": (SP, (215, 48, 42), 0.9, 0.0, 0),            # crimson
        "grip_rare": (SP, (175, 55, 45), 0.7, 0.0, 0),
        "trim_rare": (SP, (230, 160, 80), 0.35, 0.0, 0),
        "mythic_blade": (SP, (252, 248, 238), 0.3, 0.0, 0),   # celestial marble
        "mythic_body": (SP, (250, 246, 236), 0.35, 0.0, 0),
        "mythic_trim": GOLD,
    },
    "japan": {
        "body_rare": (SP, (220, 40, 48), 0.25, 0.0, 0),       # red lacquer
        "cloth": (SP, (55, 68, 160), 0.9, 0.0, 0),            # indigo
        "grip_rare": (SP, (50, 62, 140), 0.85, 0.0, 0),
        "trim_rare": (SP, (125, 85, 65), 0.4, 0.0, 0),        # shakudo
        "mythic_blade": (SP, (230, 45, 70), 0.18, 0.0, 0),    # blood-moon steel
        "mythic_body": (SP, (45, 32, 48), 0.15, 0.0, 0),      # black lacquer
        "mythic_trim": GOLD,
    },
}


def _glow(rarity, strength):
    return ("Neon" if strength >= 2 else SP, RARITY_COLOUR[rarity], 0.2, 0.0, strength)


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
                "legendary": (SP, (70, 50, 40), 0.6, 0.0, 0), "mythic": (SP, (45, 35, 40), 0.5, 0.0, 0)}[r]
    if role == "body":
        return {"common": WOOD, "rare": t["body_rare"], "epic": t["body_rare"],
                "legendary": (SP, (255, 242, 210), 0.3, 0.0, 0), "mythic": t["mythic_body"]}[r]
    if role == "gem":
        return {"common": (SP, (130, 140, 152), 0.8, 0.0, 0), "rare": _glow("rare", 0.6),
                "epic": _glow("epic", 2.0), "legendary": _glow("legendary", 2.5), "mythic": _glow("mythic", 3)}[r]
    if role == "glow":
        return {"common": (SP, (110, 118, 130), 0.6, 0.0, 0), "rare": (SP, RARITY_COLOUR["rare"], 0.3, 0.0, 0),
                "epic": _glow("epic", 2.0), "legendary": _glow("legendary", 2.2), "mythic": _glow("mythic", 2.6)}[r]
    if role == "fur":
        return {"common": (SP, (175, 145, 108), 1.0, 0.0, 0), "rare": (SP, (150, 130, 112), 1.0, 0.0, 0),
                "epic": (SP, (110, 100, 96), 1.0, 0.0, 0), "legendary": (SP, (250, 246, 238), 1.0, 0.0, 0),
                "mythic": (SP, (60, 52, 66), 1.0, 0.0, 0)}[r]
    if role == "cloth":
        if r == "common":
            return (SP, (195, 175, 140), 0.95, 0.0, 0)
        if r == "mythic":
            return (SP, (70, 55, 75), 0.9, 0.0, 0)
        return t["cloth"]
    raise ValueError(role)
