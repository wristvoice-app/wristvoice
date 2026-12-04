"""WristVoice store art, frosted glass in a navy / slate / teal palette.
Usage: python3 draw_glass.py <out_dir>
Writes icon-500-glass.png and hero-1440x720-glass.png. Drawn at 2x, downscaled.
Frosted glass = the area behind a panel blurred hard, tinted slate, with a thin
teal edge and a soft highlight at the top."""
import sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

OUT = sys.argv[1]
S = 2
NAVY = (20, 32, 70)          # #142046 background
NAVY_DEEP = (13, 22, 52)
SLATE = (47, 71, 103)        # #2f4767 glass tint
TEAL = (113, 197, 186)       # #71c5ba accent
TEAL_MUTED = (72, 112, 132)  # #487084 lines
WHITE = (255, 255, 255)
LABEL_FONT = "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"


def backdrop(w, h, cx, cy, radii):
    """Flat navy (a small tone shift within the one hue) and teal rings that
    start at the mic and fade as they spread: the only light in the picture."""
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / h
        d.line([0, y, w, y], fill=tuple(int(NAVY[i] * (1 - t) + NAVY_DEEP[i] * t) for i in range(3)))
    m = min(w, h)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for k, r in enumerate(radii):
        a = int(150 * (1 - k / len(radii)) + 25)
        ld.ellipse([cx - r * m, cy - r * m, cx + r * m, cy + r * m],
                   outline=TEAL + (a,), width=max(2, int(m * 0.004)))
    img.paste(layer, (0, 0), layer)
    return img


def glass(img, box, radius, blur, tint=0.42):
    x0, y0, x1, y1 = [int(v) for v in box]
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([x0, y0, x1, y1], radius=radius, fill=255)
    frosted = img.filter(ImageFilter.GaussianBlur(blur))
    frosted = Image.blend(frosted, Image.new("RGB", img.size, SLATE), tint)
    frosted = Image.blend(frosted, Image.new("RGB", img.size, WHITE), 0.05)
    img.paste(frosted, (0, 0), mask)
    hl = Image.new("L", img.size, 0)
    hd = ImageDraw.Draw(hl)
    hh = y1 - y0
    for i in range(int(hh * 0.45)):
        hd.line([x0, y0 + i, x1, y0 + i], fill=int(30 * (1 - i / (hh * 0.45))))
    hl = ImageChops.multiply(hl, mask)
    img.paste(Image.new("RGB", img.size, WHITE), (0, 0), hl)
    edge = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle([x0, y0, x1, y1], radius=radius,
                                           outline=TEAL + (150,), width=max(2, S * 2))
    img.paste(edge, (0, 0), edge)
    return img


def mic(d, cx, cy, h, color):
    w = h * 0.42
    r = w / 2
    top, bot = cy - h / 2, cy + h / 2
    d.rounded_rectangle([cx - r, top, cx + r, bot], radius=r, fill=color)
    lw = max(2, int(h * 0.075))
    gap = h * 0.16
    d.arc([cx - r - gap, cy - h * 0.15, cx + r + gap, bot + gap], start=0, end=180, fill=color, width=lw)
    stem_top = bot + gap
    stem_bot = stem_top + h * 0.22
    d.line([cx, stem_top, cx, stem_bot], fill=color, width=lw)
    d.line([cx - w * 0.6, stem_bot, cx + w * 0.6, stem_bot], fill=color, width=lw)


# ---- Icon ----------------------------------------------------------------
n = 500 * S
icon = backdrop(n, n, n / 2, n * 0.45, [0.30, 0.40, 0.50, 0.60, 0.70])
pad = n * 0.17
glass(icon, [pad, pad, n - pad, n - pad], radius=int(n * 0.12), blur=n * 0.05)
d = ImageDraw.Draw(icon)
cx, cy = n / 2, n * 0.45
mic(d, cx, cy, n * 0.27, WHITE)
for rad in (n * 0.17, n * 0.23):
    for start, end in ((-38, 38), (142, 218)):
        d.arc([cx - rad, cy - rad, cx + rad, cy + rad], start=start, end=end, fill=TEAL, width=int(n * 0.018))
icon.resize((500, 500), Image.LANCZOS).save(os.path.join(OUT, "icon-500-glass.png"))

# ---- Hero ----------------------------------------------------------------
W, H = 1440 * S, 720 * S
hero = backdrop(W, H, W * 0.2, H * 0.5, [0.36, 0.56, 0.76, 0.96, 1.16, 1.36, 1.56])
d = ImageDraw.Draw(hero)

wx, wy, wr = W * 0.2, H * 0.5, H * 0.23
d.rounded_rectangle([wx - wr * 0.55, wy - wr * 1.75, wx + wr * 0.55, wy + wr * 1.75], radius=wr * 0.2, fill=(16, 26, 58))
d.ellipse([wx - wr * 1.08, wy - wr * 1.08, wx + wr * 1.08, wy + wr * 1.08], fill=(28, 44, 78), outline=TEAL_MUTED, width=int(H * 0.004))
d.ellipse([wx - wr, wy - wr, wx + wr, wy + wr], fill=(10, 14, 26))
mic(d, wx, wy - wr * 0.12, wr * 0.62, WHITE)
d.ellipse([wx - wr * 0.07, wy + wr * 0.62, wx + wr * 0.07, wy + wr * 0.76], fill=TEAL)

px, sx = W * 0.52, W * 0.78
cw, ch = H * 0.36, H * 0.5
for x in (px, sx):
    glass(hero, [x - cw / 2, wy - ch / 2, x + cw / 2, wy + ch / 2], radius=int(H * 0.05), blur=H * 0.04)
d = ImageDraw.Draw(hero)

dot, step = H * 0.011, H * 0.045
for x0, x1 in [(wx + wr * 1.3, px - cw / 2 - H * 0.03), (px + cw / 2 + H * 0.03, sx - cw / 2 - H * 0.03)]:
    k = max(2, int((x1 - x0) / step) + 1)
    for i in range(k):
        x = x0 + (x1 - x0) * i / (k - 1)
        d.ellipse([x - dot, wy - dot, x + dot, wy + dot], fill=TEAL)

lw = int(H * 0.011)
iy = wy - H * 0.05
pw, ph = H * 0.11, H * 0.2
d.rounded_rectangle([px - pw / 2, iy - ph / 2, px + pw / 2, iy + ph / 2], radius=pw * 0.18, outline=WHITE, width=lw)
uw, uh = H * 0.2, H * 0.055
for i in range(3):
    top = iy - uh * 1.65 + i * uh * 1.15
    d.rounded_rectangle([sx - uw / 2, top, sx + uw / 2, top + uh], radius=uh * 0.2, outline=WHITE, width=lw)
    d.ellipse([sx + uw * 0.3 - dot, top + uh / 2 - dot, sx + uw * 0.3 + dot, top + uh / 2 + dot], fill=TEAL)

f = ImageFont.truetype(LABEL_FONT, int(H * 0.042))
for x, label in [(px, "Phone"), (sx, "Server")]:
    tw = d.textlength(label, font=f)
    d.text((x - tw / 2, wy + ch / 2 - H * 0.095), label, font=f, fill=(225, 235, 245))

hero.resize((1440, 720), Image.LANCZOS).save(os.path.join(OUT, "hero-1440x720-glass.png"))
print("ok")
