"""Draws the HarvestHub app icon and writes every platform size.

    python tool/generate_app_icon.py

The mark is a green leaf and a golden ear of wheat growing from one stem,
on a deep forest ground. Everything is drawn as vector shapes on a large
canvas and downsampled, so edges stay clean at every size.

Requires Pillow (pip install pillow).
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 4096  # master canvas (supersampled)

FOREST_TOP = (30, 84, 50)
FOREST_BOTTOM = (12, 40, 24)
FOREST_GLOW = (58, 132, 80)
LEAF_LIGHT = (128, 218, 124)
LEAF_DARK = (36, 148, 82)
LEAF_RIB = (18, 74, 42)
WHEAT_LIGHT = (255, 222, 112)
WHEAT_DARK = (236, 166, 32)
STEM = (240, 184, 52)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def gradient(size, c1, c2, angle_deg=90):
    """Linear gradient. 90 = top to bottom, 0 = left to right."""
    w, h = size
    # rotate an oversized ramp and crop its centre so no corner is left empty
    big = Image.linear_gradient("L").resize((512, 512), Image.BICUBIC)
    pad = Image.new("L", (1024, 1024), 0)
    pad.paste(255, (0, 768, 1024, 1024))
    pad.paste(big, (0, 256))
    pad.paste(big.crop((0, 0, 512, 512)), (512, 256))
    ramp = pad.rotate(90 - angle_deg, resample=Image.BICUBIC).crop((256, 256, 768, 768))
    ramp = ramp.resize((w, h), Image.BICUBIC)
    luts = [[lerp(c1, c2, i / 255)[ch] for i in range(256)] for ch in range(3)]
    return Image.merge("RGB", tuple(ramp.point(lut) for lut in luts))


def lens(base, tip, width, belly=0.5, n=48):
    """Pointed leaf / grain outline from base to tip. `belly` is where the
    widest point sits along the length (0..1)."""
    bx, by = base
    dx, dy = tip[0] - bx, tip[1] - by
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        if t < belly:
            p = math.sin((t / belly) * math.pi / 2)
        else:
            p = math.cos(((t - belly) / (1 - belly)) * math.pi / 2)
        half = width / 2 * (p ** 0.85)
        cx, cy = bx + dx * t, by + dy * t
        left.append((cx + nx * half, cy + ny * half))
        right.append((cx - nx * half, cy - ny * half))
    return left + right[::-1]


def bezier(p0, p1, p2, n=60):
    out = []
    for i in range(n + 1):
        t = i / n
        out.append((
            (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0],
            (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1],
        ))
    return out


def tapered_stroke(points, w0, w1):
    """Polygon for a stroke along `points`, tapering from w0 to w1."""
    left, right = [], []
    n = len(points)
    for i, (x, y) in enumerate(points):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, n - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dx, dy) or 1
        nx, ny = -dy / d, dx / d
        w = (w0 + (w1 - w0) * i / (n - 1)) / 2
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def paint(canvas, polygon, fill_img):
    mask = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(mask).polygon(polygon, fill=255)
    canvas.paste(fill_img, (0, 0), mask)


def draw_mark(scale=1.0, mono=False):
    """The mark on a transparent S x S canvas. Designed on a 1000-unit grid
    and scaled about the centre."""
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    u = S / 1000.0
    # optical centre of the artwork on the design grid
    ox, oy = 478, 512

    def P(x, y):
        return ((500 + (x - ox) * scale) * u, (500 + (y - oy) * scale) * u)

    def L(v):
        return v * scale * u

    white = Image.new("RGB", (S, S), (255, 255, 255))
    leaf_fill = white if mono else gradient((S, S), LEAF_LIGHT, LEAF_DARK, 55)
    wheat_fill = white if mono else gradient((S, S), WHEAT_LIGHT, WHEAT_DARK, 65)
    stem_fill = white if mono else Image.new("RGB", (S, S), STEM)
    stalk_fill = white if mono else Image.new("RGB", (S, S), LEAF_DARK)

    root = (492, 800)

    # wheat stem: sweeps up and to the right
    stem_pts = bezier(P(*root), P(520, 560), P(668, 236), 80)

    # leaf: one broad blade up and to the left, on a short green stalk
    leaf_base = (486, 690)
    leaf_tip = (270, 286)
    stalk = bezier(P(*root), P(500, 742), P(*leaf_base), 20)
    paint(layer, tapered_stroke(stalk, L(28), L(22)), stalk_fill)
    paint(layer, lens(P(*leaf_base), P(*leaf_tip), L(262), belly=0.46), leaf_fill)

    rib_pts = bezier(P(*leaf_base), P(404, 505), P(322, 372), 40)
    rib = Image.new("L", (S, S), 0)
    ImageDraw.Draw(rib).polygon(tapered_stroke(rib_pts, L(17), L(4)), fill=255)
    if mono:
        layer.putalpha(ImageChops.subtract(layer.getchannel("A"), rib))
    else:
        layer.paste(Image.new("RGB", (S, S), LEAF_RIB), (0, 0), rib)

    # stem is drawn after the leaf so it crosses in front
    paint(layer, tapered_stroke(stem_pts[:38], L(28), L(20)), stem_fill)
    # rounded foot where the two stalks meet
    rx, ry = P(*root)
    rr = L(15)
    foot = Image.new("L", (S, S), 0)
    ImageDraw.Draw(foot).ellipse((rx - rr, ry - rr, rx + rr, ry + rr), fill=255)
    layer.paste(stem_fill, (0, 0), foot)

    def stem_at(t):
        i = int(t * (len(stem_pts) - 1))
        a = stem_pts[max(i - 1, 0)]
        b = stem_pts[min(i + 1, len(stem_pts) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
        return stem_pts[i], ((b[0] - a[0]) / d, (b[1] - a[1]) / d)

    def grain(origin, direction, angle_deg, length, width):
        a = math.radians(angle_deg)
        dx = direction[0] * math.cos(a) - direction[1] * math.sin(a)
        dy = direction[0] * math.sin(a) + direction[1] * math.cos(a)
        tip = (origin[0] + dx * length, origin[1] + dy * length)
        paint(layer, lens(origin, tip, width, belly=0.42), wheat_fill)

    # pairs of grains fanning off the upper stem, then one at the tip
    rows = [(0.44, 142, 60), (0.565, 138, 58), (0.69, 130, 55), (0.81, 118, 50)]
    for t, length, width in rows:
        origin, direction = stem_at(t)
        nx, ny = -direction[1], direction[0]
        gap = L(13)
        for side in (-1, 1):
            o = (origin[0] + nx * gap * side, origin[1] + ny * gap * side)
            grain(o, direction, 40 * side, L(length), L(width))
    origin, direction = stem_at(0.90)
    grain(origin, direction, 0, L(140), L(56))

    return layer


def background(size=S):
    bg = gradient((size, size), FOREST_TOP, FOREST_BOTTOM, 78)
    # soft light pooled behind the mark
    small = size // 8
    glow = Image.new("L", (small, small), 0)
    r = int(small * 0.34)
    cx, cy = int(small * 0.47), int(small * 0.44)
    ImageDraw.Draw(glow).ellipse((cx - r, cy - r, cx + r, cy + r), fill=120)
    glow = glow.filter(ImageFilter.GaussianBlur(small * 0.12))
    glow = glow.resize((size, size), Image.BICUBIC)
    bg.paste(Image.new("RGB", (size, size), FOREST_GLOW), (0, 0), glow)
    return bg


def with_shadow(mark, strength=95):
    if strength <= 0:
        return mark
    small = S // 8
    a = mark.getchannel("A").resize((small, small), Image.BILINEAR)
    a = a.filter(ImageFilter.GaussianBlur(small * 0.014))
    a = a.resize((S, S), Image.BICUBIC).point(lambda v: v * strength // 255)
    shadow = Image.new("RGBA", (S, S), (4, 22, 12, 0))
    shadow.putalpha(a)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.alpha_composite(shadow, (0, int(S * 0.014)))
    out.alpha_composite(mark)
    return out


def rounded_mask(radius_frac, inset_frac=0.0):
    m = Image.new("L", (S, S), 0)
    inset = int(S * inset_frac)
    ImageDraw.Draw(m).rounded_rectangle(
        (inset, inset, S - inset - 1, S - inset - 1),
        radius=int((S - 2 * inset) * radius_frac),
        fill=255,
    )
    return m


def circle_mask(inset_frac=0.0):
    m = Image.new("L", (S, S), 0)
    inset = int(S * inset_frac)
    ImageDraw.Draw(m).ellipse((inset, inset, S - inset - 1, S - inset - 1), fill=255)
    return m


def save(img, rel, size, rgb=False):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out = img.resize((size, size), Image.LANCZOS)
    if rgb:
        out = out.convert("RGB")
    out.save(path)


def main():
    bg = background()

    # full-bleed square (in-app logo, iOS, store listing)
    square = bg.convert("RGBA")
    square.alpha_composite(with_shadow(draw_mark(1.10)))

    # mark held inside the centre safe zone (Android adaptive, web maskable)
    safe = bg.convert("RGBA")
    safe.alpha_composite(with_shadow(draw_mark(0.74)))
    adaptive_fg = with_shadow(draw_mark(0.74))
    adaptive_mono = draw_mark(0.74, mono=True)

    def shaped(mask):
        out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        out.paste(square, (0, 0), mask)
        return out

    legacy_square = shaped(rounded_mask(0.22, 0.04))
    legacy_round = shaped(circle_mask(0.02))
    mac = shaped(rounded_mask(0.225, 0.09))

    # in-app assets
    save(square, "assets/images/app_logo.png", 1024, rgb=True)
    save(square, "assets/icons/app_logo.png", 256, rgb=True)
    save(draw_mark(1.25), "assets/images/logo.png", 512)

    # Android
    res = "android/app/src/main/res"
    densities = (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192))
    for name, px in densities:
        save(legacy_square, f"{res}/mipmap-{name}/ic_launcher.png", px)
        save(legacy_round, f"{res}/mipmap-{name}/ic_launcher_round.png", px)
        fg = px * 108 // 48
        save(adaptive_fg, f"{res}/mipmap-{name}/ic_launcher_foreground.png", fg)
        save(adaptive_mono, f"{res}/mipmap-{name}/ic_launcher_monochrome.png", fg)
    save(bg, f"{res}/drawable-nodpi/ic_launcher_background.png", 432, rgb=True)
    # 132dp at xxhdpi; Android scales it for other densities
    save(draw_mark(1.0), f"{res}/drawable-xxhdpi/launch_logo.png", 396)

    # iOS (alpha is not allowed in app icons)
    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for base, scales in ((20, (1, 2, 3)), (29, (1, 2, 3)), (40, (1, 2, 3)), (60, (2, 3)), (76, (1, 2)), (83.5, (2,))):
        for sc in scales:
            save(square, f"{ios}/Icon-App-{base:g}x{base:g}@{sc}x.png", int(round(base * sc)), rgb=True)
    save(square, f"{ios}/Icon-App-1024x1024@1x.png", 1024, rgb=True)

    # macOS
    for px in (16, 32, 64, 128, 256, 512, 1024):
        save(mac, f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{px}.png", px)

    # Web
    save(legacy_square, "web/favicon.png", 64)
    save(legacy_square, "web/icons/Icon-192.png", 192)
    save(legacy_square, "web/icons/Icon-512.png", 512)
    save(safe, "web/icons/Icon-maskable-192.png", 192, rgb=True)
    save(safe, "web/icons/Icon-maskable-512.png", 512, rgb=True)

    # Windows
    ico = legacy_square.resize((256, 256), Image.LANCZOS)
    ico.save(
        os.path.join(ROOT, "windows/runner/resources/app_icon.ico"),
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    print("icons written")


if __name__ == "__main__":
    main()
