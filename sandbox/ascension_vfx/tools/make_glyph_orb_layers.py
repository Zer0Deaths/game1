"""Glyph Orb (DEMO) white-layer textures: the editable source.

ASCENSION DEMO ONLY. The Glyph Orb is the Mage skill named in the design
doc ("lobbed area blast, element follows the tower, sun fire in Egypt").
No fighter code exists yet, so the sun-disc motif here is a demo, not canon.

Run:  python sandbox/ascension_vfx/tools/make_glyph_orb_layers.py
Needs numpy and Pillow. Writes PNGs to assets/png and vector copies of the
hard-edged layers to assets/svg (open those in Inkscape/Figma/Illustrator
if you'd rather edit by hand, then export at 512x512).

Every layer is WHITE on transparent: colour lives in Studio (ImageColor3,
ParticleEmitter.Color, Beam.Color). Only alpha carries the shape.

ALIGNMENT CONTRACT (the ground layers, all 512x512):
  * centre is pixel (256, 256)
  * PADDING = 16 px on every side, so the usable radius is 240 px
  * radius 240 px == the ability's hitbox radius. The rim's OUTER edge and
    the warning ring's OUTER edge sit exactly on 240 px. In Studio the
    ground part is sized so 240 px lands on Config.RADIUS studs
    (GlyphOrbVfx.luau does: diameter = 2 * RADIUS * 256 / 240).
  * nothing is drawn past 240 px, so what you see never overstates the hitbox.

Every geometry number below is in "u", where u = 1.0 is the hitbox edge.
Change them here, re-run, re-copy the PNGs. Canvas/padding must stay put or
the Luau scale factor (CANVAS_TO_HITBOX) has to change with them.
"""
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_PNG = os.path.join(HERE, "..", "assets", "png")
OUT_SVG = os.path.join(HERE, "..", "assets", "svg")

CANVAS = 512
PADDING = 16
USABLE = CANVAS / 2 - PADDING  # 240 px == hitbox radius
SS = 2  # supersampling for clean edges

# --- Layer geometry (u units, 1.0 = hitbox edge) --------------------------
SHAPE = dict(
    disc=0.34,  # solid sun disc
    band=(0.40, 0.46),  # ring around the disc
    rays=16,  # alternating long/short straight rays...
    ray_base=0.49,
    ray_long=0.88,  # ...each ending in a round "palm" (an abstract nod to
    ray_short=0.70,  # Aten rays ending in hands; DEMO motif, not canon)
    ray_width=0.034,
    palm_long=0.05,  # palm radius; long palms end at 0.88+2*0.05 = 0.98 < rim
    palm_short=0.04,
)
CORE = dict(full=0.14, zero=0.38)  # bright centre, soft falloff
RIM = dict(width=0.022)  # thin ring, outer edge exactly at 1.0
GLOW = dict(power=1.7)  # alpha = (1 - u)^power, 0 at the edge
WARN = dict(
    band=(0.915, 1.0),  # the warning ring: outer edge = hitbox edge
    gaps=8,  # cartouche-style breaks so it reads as "glyph band"
    gap_deg=7.0,
    ticks=24,  # inward ticks, read as a dial
    tick=(0.85, 0.9),
    tick_half_deg=0.9,
)
FILL = dict(inside=0.45, lead=(0.955, 1.0))  # translucent disc + bright leading edge


def grid(n):
    c = (n - 1) / 2
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = x - c, y - c
    u = np.hypot(dx, dy) / (USABLE * n / CANVAS)
    ang = np.degrees(np.arctan2(dy, dx)) % 360.0
    return u, ang


def save(name, alpha, size=CANVAS):
    a = np.clip(alpha, 0, 1)
    if a.shape[0] != size:
        img = Image.fromarray((a * 255).astype(np.uint8), "L").resize((size, size), Image.LANCZOS)
        a8 = np.asarray(img)
    else:
        a8 = (a * 255).astype(np.uint8)
    rgba = np.zeros((size, size, 4), np.uint8)
    rgba[..., :3] = 255
    rgba[..., 3] = a8
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT_PNG, name))
    print("wrote", name)


def ang_dist(a, b):
    d = np.abs(a - b) % 360.0
    return np.minimum(d, 360.0 - d)


def ray_geometry(i, k, c):
    """One ray: a straight bar from ray_base to its tip, then a round palm."""
    a = math.radians(i * 360.0 / SHAPE["rays"])
    long = i % 2 == 0
    tip = (SHAPE["ray_long"] if long else SHAPE["ray_short"]) * k
    pr = (SHAPE["palm_long"] if long else SHAPE["palm_short"]) * k
    b = SHAPE["ray_base"] * k
    hw = SHAPE["ray_width"] / 2 * k
    ca, sa = math.cos(a), math.sin(a)
    nx, ny = -sa, ca
    poly = [
        (c + b * ca + hw * nx, c + b * sa + hw * ny),
        (c + tip * ca + hw * nx, c + tip * sa + hw * ny),
        (c + tip * ca - hw * nx, c + tip * sa - hw * ny),
        (c + b * ca - hw * nx, c + b * sa - hw * ny),
    ]
    palm = (c + (tip + pr) * ca, c + (tip + pr) * sa, pr)
    return [(poly, palm)]


def layer_shape():
    """Drawn as the same polygons as the SVG so the two never disagree."""
    from PIL import ImageDraw

    n = CANVAS * SS
    k = USABLE * SS  # px per u
    c = n / 2
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    r = SHAPE["disc"] * k
    d.ellipse([c - r, c - r, c + r, c + r], fill=255)
    lo, hi = SHAPE["band"]
    d.ellipse([c - hi * k, c - hi * k, c + hi * k, c + hi * k], fill=255)
    d.ellipse([c - lo * k, c - lo * k, c + lo * k, c + lo * k], fill=0)
    d.ellipse([c - r, c - r, c + r, c + r], fill=255)
    for i in range(SHAPE["rays"]):
        for poly, (px, py, pr) in ray_geometry(i, k, c):
            d.polygon(poly, fill=255)
            d.ellipse([px - pr, py - pr, px + pr, py + pr], fill=255)
    return np.asarray(img, np.float32) / 255.0


def layer_core():
    u, _ = grid(CANVAS)
    t = np.clip((u - CORE["full"]) / (CORE["zero"] - CORE["full"]), 0, 1)
    return 1 - (t * t * (3 - 2 * t))


def layer_rim():
    n = CANVAS * SS
    u, _ = grid(n)
    return ((u <= 1.0) & (u >= 1.0 - RIM["width"])).astype(np.float32)


def layer_glow():
    u, _ = grid(CANVAS)
    return np.clip(1 - u, 0, 1) ** GLOW["power"]


def layer_warn_ring():
    n = CANVAS * SS
    u, ang = grid(n)
    lo, hi = WARN["band"]
    band = (u >= lo) & (u <= hi)
    for i in range(WARN["gaps"]):
        centre = (i + 0.5) * 360.0 / WARN["gaps"]
        band &= ang_dist(ang, centre) > WARN["gap_deg"] / 2
    a = band.astype(np.float32)
    tlo, thi = WARN["tick"]
    for i in range(WARN["ticks"]):
        centre = i * 360.0 / WARN["ticks"]
        tick = (u >= tlo) & (u <= thi) & (ang_dist(ang, centre) <= WARN["tick_half_deg"])
        a = np.maximum(a, tick.astype(np.float32))
    return a


def layer_warn_fill():
    n = CANVAS * SS
    u, _ = grid(n)
    a = np.where(u <= 1.0, FILL["inside"], 0.0).astype(np.float32)
    lo, hi = FILL["lead"]
    a[(u >= lo) & (u <= 1.0)] = 1.0
    return a


def layer_spark():
    n = 128
    c = (n - 1) / 2
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = np.abs(x - c) / c, np.abs(y - c) / c
    arms = np.maximum(np.clip(1 - dx, 0, 1) * np.exp(-((dy / 0.06) ** 2)), np.clip(1 - dy, 0, 1) * np.exp(-((dx / 0.06) ** 2)))
    centre = np.exp(-((dx**2 + dy**2) / 0.02))
    return np.clip(arms + centre, 0, 1)


def layer_trail():
    w, h = 256, 64
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    along = (x / (w - 1)) ** 1.4  # Roblox trails map u=0 at the tail
    across = np.exp(-(((y - (h - 1) / 2) / (h * 0.22)) ** 2))
    return along * across


def layer_shaft():
    # Beam texture: U runs along the beam (x), V across it (y).
    w, h = 512, 128
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    along = np.clip(1 - x / (w - 1), 0, 1) ** 1.2
    across = np.exp(-(((y - (h - 1) / 2) / (h * 0.24)) ** 2))
    return along * across


def write_svgs():
    """Vector copies of the hard-edged layers, same 512 canvas and centre."""
    s = USABLE
    cx = CANVAS / 2

    def head():
        return f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">\n'

    # shape
    parts = [head(), f'<circle cx="{cx}" cy="{cx}" r="{SHAPE["disc"] * s:.2f}" fill="#fff"/>\n']
    lo, hi = SHAPE["band"]
    parts.append(f'<circle cx="{cx}" cy="{cx}" r="{(lo + hi) / 2 * s:.2f}" fill="none" stroke="#fff" stroke-width="{(hi - lo) * s:.2f}"/>\n')
    for i in range(SHAPE["rays"]):
        for poly, (px, py, pr) in ray_geometry(i, s, cx):
            parts.append('<polygon fill="#fff" points="' + " ".join(f"{x:.2f},{y:.2f}" for x, y in poly) + '"/>\n')
            parts.append(f'<circle cx="{px:.2f}" cy="{py:.2f}" r="{pr:.2f}" fill="#fff"/>\n')
    parts.append("</svg>\n")
    open(os.path.join(OUT_SVG, "glyphorb_shape.svg"), "w").write("".join(parts))

    # rim
    w = RIM["width"] * s
    open(os.path.join(OUT_SVG, "glyphorb_rim.svg"), "w").write(
        head() + f'<circle cx="{cx}" cy="{cx}" r="{s - w / 2:.2f}" fill="none" stroke="#fff" stroke-width="{w:.2f}"/>\n</svg>\n'
    )

    # warning ring: arcs between gaps + ticks
    lo, hi = WARN["band"]
    r, sw = (lo + hi) / 2 * s, (hi - lo) * s
    parts = [head()]
    step = 360.0 / WARN["gaps"]
    for i in range(WARN["gaps"]):
        a0 = math.radians(i * step - step / 2 + WARN["gap_deg"] / 2)
        a1 = math.radians(i * step + step / 2 - WARN["gap_deg"] / 2)
        x0, y0 = cx + r * math.cos(a0), cx + r * math.sin(a0)
        x1, y1 = cx + r * math.cos(a1), cx + r * math.sin(a1)
        parts.append(f'<path d="M{x0:.2f},{y0:.2f} A{r:.2f},{r:.2f} 0 0 1 {x1:.2f},{y1:.2f}" fill="none" stroke="#fff" stroke-width="{sw:.2f}"/>\n')
    tlo, thi = WARN["tick"]
    for i in range(WARN["ticks"]):
        a = math.radians(i * 360.0 / WARN["ticks"])
        tw = 2 * math.radians(WARN["tick_half_deg"]) * (tlo + thi) / 2 * s
        parts.append(
            f'<line x1="{cx + tlo * s * math.cos(a):.2f}" y1="{cx + tlo * s * math.sin(a):.2f}" '
            f'x2="{cx + thi * s * math.cos(a):.2f}" y2="{cx + thi * s * math.sin(a):.2f}" stroke="#fff" stroke-width="{tw:.2f}"/>\n'
        )
    parts.append("</svg>\n")
    open(os.path.join(OUT_SVG, "glyphorb_warn_ring.svg"), "w").write("".join(parts))
    print("wrote svgs")


def main():
    os.makedirs(OUT_PNG, exist_ok=True)
    os.makedirs(OUT_SVG, exist_ok=True)
    save("glyphorb_shape.png", layer_shape())
    save("glyphorb_core.png", layer_core())
    save("glyphorb_rim.png", layer_rim())
    save("glyphorb_glow.png", layer_glow())
    save("glyphorb_warn_ring.png", layer_warn_ring())
    save("glyphorb_warn_fill.png", layer_warn_fill())
    save("glyphorb_spark.png", layer_spark(), 128)
    t = layer_trail()
    Image.fromarray(np.dstack([np.full(t.shape, 255, np.uint8)] * 3 + [(t * 255).astype(np.uint8)]), "RGBA").save(os.path.join(OUT_PNG, "glyphorb_trail.png"))
    t = layer_shaft()
    Image.fromarray(np.dstack([np.full(t.shape, 255, np.uint8)] * 3 + [(t * 255).astype(np.uint8)]), "RGBA").save(os.path.join(OUT_PNG, "glyphorb_shaft.png"))
    print("wrote glyphorb_trail.png, glyphorb_shaft.png")
    write_svgs()


if __name__ == "__main__":
    main()
