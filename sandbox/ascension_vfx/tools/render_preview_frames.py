"""Offline preview frames for the Glyph Orb (DEMO). NOT a Studio capture.

Rebuilds the effect from the SAME PNGs, tints, alphas and cue timings as
GlyphOrbLayers.luau / GlyphOrbVfx.luau and projects it through a simple
pinhole camera, so we can judge the silhouette, the timing and whether the
drawn ring matches the hitbox before anyone opens Studio. Lighting, bloom
and particles are approximations; Studio is the truth.

Run:  python sandbox/ascension_vfx/tools/render_preview_frames.py
Writes docs/frames/*.png and docs/frames/contact_sheet.png.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PNG = os.path.join(HERE, "..", "assets", "png")
OUT = os.path.join(HERE, "..", "docs", "frames")

# --- Mirrors of the Luau numbers (keep in sync) ----------------------------
RADIUS, WINDUP, ARC_HEIGHT = 8.0, 0.75, 7.0
CANVAS_TO_HITBOX = 256 / 240
GOLD, HOT, LAPIS, SAND, EMBER = (255, 196, 64), (255, 244, 214), (46, 92, 220), (214, 178, 120), (255, 170, 40)
WIND = dict(underRing=(LAPIS, 0.9), fill=(GOLD, 0.32), ring=(GOLD, 1.0))
RING_SCALE = 0.97
IMPACT = dict(glow=(GOLD, 0.55, "decor"), shape=(GOLD, 1.0, "warning"), rim=(HOT, 1.0, "core"), core=(EMBER, 1.0, "core"))
TM = dict(ringIn=0.08, ringSpin=30, lastCall=0.15, stampIn=0.06, stampFrom=0.2, fadeSpin=25, shapeHold=0.08, fade=0.3, glowFade=0.18, shaftLife=0.22, cleanup=0.6)
WARN_BRIGHT, IMPACT_BRIGHT = 1.0, 1.6

PAD = np.array([0.0, 0.0, -30.0])
CASTER = np.array([3.0, 0.0, -12.0])  # 18 studs from the pad: mid-range cast
NPC = np.array([30.0, 0.0, -30.0])
W, H = 1280, 720
PPS = 16  # top-down canvas px per stud
X0, X1, Z0, Z1 = -48, 48, -80, 16

TEX = {n: Image.open(os.path.join(PNG, f"glyphorb_{n}.png")).convert("RGBA") for n in ["shape", "core", "rim", "glow", "warn_ring", "warn_fill", "spark"]}


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def tinted(name, tint, alpha, size, rot=0.0):
    t = TEX[name].resize((size, size), Image.BILINEAR)
    if rot:
        t = t.rotate(-rot, Image.BILINEAR)
    a = np.asarray(t, np.float32)
    rgba = np.zeros_like(a)
    rgba[..., :3] = np.array(tint, np.float32)
    rgba[..., 3] = a[..., 3] * alpha
    return rgba


def blend(dst, src, cx, cy, bright=1.0):
    """Alpha-blend src (float RGBA) centred at (cx, cy) into dst (float RGB)."""
    h, w = src.shape[:2]
    x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
    sx0, sy0 = max(0, -x0), max(0, -y0)
    x0c, y0c = max(0, x0), max(0, y0)
    x1c, y1c = min(dst.shape[1], x0 + w), min(dst.shape[0], y0 + h)
    if x1c <= x0c or y1c <= y0c:
        return
    s = src[sy0 : sy0 + (y1c - y0c), sx0 : sx0 + (x1c - x0c)]
    a = s[..., 3:4] / 255.0
    col = np.clip(s[..., :3] * bright, 0, 255)
    d = dst[y0c:y1c, x0c:x1c]
    dst[y0c:y1c, x0c:x1c] = d * (1 - a) + col * a


def floor_canvas():
    rng = np.random.default_rng(7)
    w, h = (X1 - X0) * PPS, (Z1 - Z0) * PPS
    base = np.array([150, 118, 82], np.float32) * 0.5  # lit dimly
    small = rng.normal(0, 1, (h // 16, w // 16)).astype(np.float32)
    n = np.asarray(Image.fromarray(((small + 3) * 40).clip(0, 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255 - 0.5
    img = base[None, None, :] * (1 + 0.25 * n[..., None])
    # tile seams every 8 studs
    img[:: 8 * PPS, :] *= 0.75
    img[:, :: 8 * PPS] *= 0.75
    return img


FLOOR = floor_canvas()


def world_to_canvas(p):
    return (p[0] - X0) * PPS, (p[2] - Z0) * PPS


def ground_layers(t, quality):
    """Top-down canvas with the ground layers at time t (s since cast)."""
    img = FLOOR.copy()
    cx, cy = world_to_canvas(PAD)
    D = int(round(2 * RADIUS * CANVAS_TO_HITBOX * PPS))
    if t < WINDUP:
        inA = smooth(t / TM["ringIn"])
        spin = t * TM["ringSpin"]
        k = min(max(t / WINDUP, 0), 1)
        ring_tint = HOT if t >= WINDUP - TM["lastCall"] else GOLD
        blend(img, tinted("warn_ring", LAPIS, WIND["underRing"][1] * inA, D, spin), cx, cy, WARN_BRIGHT)
        if k > 0.01:
            blend(img, tinted("warn_fill", GOLD, WIND["fill"][1] * inA, max(2, int(D * k))), cx, cy, WARN_BRIGHT)
        blend(img, tinted("warn_ring", ring_tint, WIND["ring"][1] * inA, int(D * RING_SCALE), spin), cx, cy, WARN_BRIGHT)
    else:
        s = t - WINDUP
        if s >= TM["cleanup"]:
            return img
        keep = lambda tier: quality == "full" or (quality == "low" and tier != "decor") or (quality == "silhouette" and tier == "warning")
        for name in ["glow", "shape", "rim", "core"]:
            tint, alpha, tier = IMPACT[name]
            if not keep(tier):
                continue
            if name == "glow":
                a = alpha * (1 - smooth(s / TM["glowFade"]))
            else:
                a = alpha * (1 - smooth((s - TM["shapeHold"]) / TM["fade"]))
            size, rot = D, 0.0
            if name == "shape":
                e = min(max(s / TM["stampIn"], 0), 1)
                size = max(2, int(D * (TM["stampFrom"] + (1 - TM["stampFrom"]) * (1 - (1 - e) ** 3))))
                rot = TM["fadeSpin"] * smooth((s - TM["shapeHold"]) / TM["fade"])
            if a > 0.003:
                blend(img, tinted(name, tint, a, size, rot), cx, cy, IMPACT_BRIGHT)
    return img


class Cam:
    def __init__(self, pos, look, fov=70):
        self.pos = np.array(pos, float)
        f = np.array(look, float) - self.pos
        self.f = f / np.linalg.norm(f)
        r = np.cross(self.f, [0, 1, 0])
        self.r = r / np.linalg.norm(r)
        self.u = np.cross(self.r, self.f)
        self.focal = (H / 2) / math.tan(math.radians(fov / 2))

    def project(self, p):
        d = np.array(p, float) - self.pos
        z = d @ self.f
        if z <= 0.1:
            return None
        return W / 2 + self.focal * (d @ self.r) / z, H / 2 - self.focal * (d @ self.u) / z, z

    def render_floor(self, canvas):
        ys, xs = np.mgrid[0:H, 0:W].astype(np.float32)
        dx = (xs - W / 2) / self.focal
        dy = -(ys - H / 2) / self.focal
        dirs = self.f[None, None, :] + dx[..., None] * self.r[None, None, :] + dy[..., None] * self.u[None, None, :]
        sky = dirs[..., 1] >= -1e-4
        t = -self.pos[1] / np.where(sky, -1, dirs[..., 1])
        px = self.pos[0] + t * dirs[..., 0]
        pz = self.pos[2] + t * dirs[..., 2]
        u = ((px - X0) * PPS).astype(np.int32)
        v = ((pz - Z0) * PPS).astype(np.int32)
        inside = (~sky) & (u >= 0) & (v >= 0) & (u < canvas.shape[1]) & (v < canvas.shape[0])
        out = np.zeros((H, W, 3), np.float32)
        out[..., :] = np.array([22, 18, 16], np.float32)
        far = np.array([60, 48, 36], np.float32)
        out[~sky & ~inside] = far
        out[inside] = canvas[v[inside], u[inside]]
        # distance haze
        dist = np.where(inside, t, 200)
        haze = np.clip((dist - 40) / 120, 0, 1)[..., None]
        out = out * (1 - haze * 0.6) + np.array([40, 32, 26], np.float32) * haze * 0.6
        return out


def draw_body(img, cam, at, color=(52, 50, 56), height=5.2, width=2.0, flash=False):
    b = cam.project(at)
    t = cam.project(at + np.array([0, height, 0]))
    if not b or not t:
        return
    w = cam.focal * width / b[2]
    d = ImageDraw.Draw(img)
    c = (255, 244, 214) if flash else color
    y0, y1 = sorted((t[1], b[1]))
    if y1 - y0 < w:  # looking straight down: draw the shoulders instead
        y0, y1 = b[1] - w / 2, b[1] + w / 2
    d.rounded_rectangle([b[0] - w / 2, y0, b[0] + w / 2, y1], radius=w / 2.5, fill=c)


def sprite(img_f, cam, p, name, tint, size_studs, alpha, bright=1.3):
    q = cam.project(p)
    if not q:
        return
    px = max(2, int(cam.focal * size_studs / q[2]))
    blend(img_f, tinted(name, tint, alpha, px), q[0], q[1], bright)


def render(t, quality, cam, hitbox=False, label=None, caster=None):
    caster = CASTER if caster is None else caster
    canvas = ground_layers(t, quality)
    img_f = cam.render_floor(canvas)
    s = t - WINDUP
    # bodies: draw as PIL, so convert, draw, convert back
    img = Image.fromarray(img_f.clip(0, 255).astype(np.uint8))
    hits = []
    ins, outs = RADIUS - 0.5, RADIUS + 1.5
    bodies = [(PAD, True)]
    for d in [(1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)]:
        d = np.array(d, float)
        bodies.append((PAD + d * ins, True))
        side = np.array([d[2], 0, d[0]])
        bodies.append((PAD + d * outs + side * 3, False))
    bodies.append((caster, False))
    bodies.sort(key=lambda b: -(cam.project(b[0]) or (0, 0, 0))[2])
    flash = 0 <= s < 0.15
    for at, inside in bodies:
        draw_body(img, cam, at, flash=flash and inside)
    img_f = np.asarray(img, np.float32).copy()

    # orb + trail
    if t < WINDUP:
        k = t / WINDUP
        hand = caster + np.array([0.6, 4.5, 0])
        for j, back in enumerate([0.0, 0.04, 0.08, 0.12] if quality == "full" else [0.0]):
            kk = max(0.0, k - back)
            p = hand + (PAD - hand) * kk + np.array([0, 4 * ARC_HEIGHT * kk * (1 - kk), 0])
            if j == 0:
                if quality == "full":
                    sprite(img_f, cam, p, "glow", GOLD, 4.4, 0.65)
                    if t < 0.2:  # cast puff at the hand
                        sprite(img_f, cam, hand, "glow", GOLD, 4.8 * (0.2 + t / 0.2 * 0.8), 0.8 * (1 - t / 0.2))
                sprite(img_f, cam, p, "core", GOLD, 1.6 * 2.6, 1.0, 1.6)
            else:
                sprite(img_f, cam, p, "glow", GOLD, 1.8 - 0.3 * j, 0.5 - 0.1 * j)
    elif quality == "full" and s < TM["cleanup"]:
        # shaft
        a = 0.7 * (1 - smooth(s / TM["shaftLife"]))
        if a > 0.01:
            for h_ in np.linspace(0, 22, 40):
                w_ = 5 - 2.5 * h_ / 22
                sprite(img_f, cam, PAD + np.array([0, h_, 0]), "glow", GOLD, w_, a * (1 - h_ / 22) * 0.35)
        # sparks (deterministic)
        rng = np.random.default_rng(3)
        for _ in range(22):
            life = rng.uniform(0.18, 0.32)
            if s > life:
                continue
            sp = rng.uniform(14, 26)
            az, el = rng.uniform(0, 2 * math.pi), math.radians(90 - rng.uniform(0, 55))
            dirv = np.array([math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)])
            dist = sp / 7 * (1 - math.exp(-7 * s))
            p = PAD + dirv * dist + np.array([0, -15 * s * s, 0])
            sprite(img_f, cam, p, "spark", GOLD, 0.7 * (1 - s / life) * 2, 1.0, 1.6)
        # dust
        for i in range(14):
            if s > 0.45:
                break
            a_ = (i + 1) / 14 * 2 * math.pi
            p = PAD + np.array([math.cos(a_) * RADIUS * 0.82, 0.3 + 3 * s, math.sin(a_) * RADIUS * 0.82])
            sprite(img_f, cam, p, "glow", SAND, 3.2 * (0.6 + s / 0.45 * 0.4), 0.55 * (1 - s / 0.45), 0.8)

    img = Image.fromarray(img_f.clip(0, 255).astype(np.uint8))
    if quality == "full":
        # cheap bloom stand-in (Studio sandbox has BloomEffect threshold 0.95)
        small = img.resize((W // 4, H // 4))
        a = np.asarray(small, np.float32)
        bright = np.clip(a - 200, 0, 255) * 2.5
        bl = Image.fromarray(bright.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6)).resize((W, H), Image.BILINEAR)
        img = Image.fromarray(np.clip(np.asarray(img, np.float32) + np.asarray(bl, np.float32) * 0.6, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    if hitbox:
        pts = [cam.project(PAD + np.array([math.cos(a) * RADIUS, 0.02, math.sin(a) * RADIUS])) for a in np.linspace(0, 2 * math.pi, 181)]
        pts = [(p[0], p[1]) for p in pts if p]
        d.line(pts, fill=(255, 40, 40), width=2)
    if label:
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 24)
            small_f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 16)
        except OSError:
            font = small_f = ImageFont.load_default()
        d.rectangle([0, 0, W, 64], fill=(0, 0, 0))
        d.text((16, 8), label, font=font, fill=(255, 255, 255))
        d.text((16, 38), "Offline mockup from the real PNGs, tints and timings. Not a Studio capture. ASCENSION DEMO.", font=small_f, fill=(190, 190, 190))
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    attacker = Cam(CASTER + np.array([4, 11, 11]), PAD + np.array([0, 0, 2]))
    opponent = Cam(PAD + np.array([-6, 7, 6]), PAD + (NPC - PAD) * 0.45, fov=75)
    top = Cam(PAD + np.array([0, 34, 0.01]), PAD)
    frames = [
        ("01_windup_start", 0.06, "full", attacker, False, "Wind-up 0.06 s: full-size warning ring at the target, orb leaves the hand"),
        ("02_windup_mid", 0.40, "full", attacker, False, "Wind-up 0.40 s: timer disc half grown, orb at the top of its arc"),
        ("03_last_call", 0.66, "full", attacker, False, "Last call 0.66 s: ring flips near-white, disc almost touching it"),
        ("04_peak", 0.79, "full", attacker, False, "Peak 0.79 s (impact +0.04): sun-disc stamp on exactly the hitbox"),
        ("05_fade", 1.00, "full", attacker, False, "Fade 1.00 s: glow and shaft gone, stamp fading"),
        ("06_cleared", 1.30, "full", attacker, False, "Cleared 1.30 s: arena is clean"),
        ("07_before_silhouette_peak", 0.80, "silhouette", attacker, False, "BEFORE: silhouette only (warning + shape, no glow/rim/core/fx)"),
        ("08_after_polished_peak", 0.80, "full", attacker, False, "AFTER: polished, all layers"),
        ("09_low_graphics_windup", 0.40, "low", attacker, False, "LOW graphics wind-up: warning intact, orb glow/trail cut"),
        ("10_low_graphics_peak", 0.80, "low", attacker, False, "LOW graphics peak: glow, shaft, sparks, dust cut"),
        ("11_opponent_windup", 0.40, "full", opponent, False, "Opponent view, wind-up: you're inside the ring, orb incoming"),
        ("12_hitbox_check_windup", 0.40, "full", top, True, "Hitbox check (top-down): red = server hit circle, R = 8 studs"),
        ("13_hitbox_check_peak", 0.80, "full", top, True, "Hitbox check at impact: stamp never passes the red circle"),
    ]
    imgs = []
    for name, t, q, cam, hb, label in frames:
        img = render(t, q, cam, hitbox=hb, label=label, caster=NPC if cam is opponent else None)
        img.save(os.path.join(OUT, name + ".png"))
        imgs.append(img)
        print("wrote", name)
    # contact sheet: 4 across
    tw, th = W // 3, H // 3
    rows = math.ceil(len(imgs) / 4)
    sheet = Image.new("RGB", (tw * 4, th * rows), (0, 0, 0))
    for i, im in enumerate(imgs):
        sheet.paste(im.resize((tw, th), Image.LANCZOS), ((i % 4) * tw, (i // 4) * th))
    sheet.save(os.path.join(OUT, "contact_sheet.png"))
    print("wrote contact_sheet")


if __name__ == "__main__":
    main()
