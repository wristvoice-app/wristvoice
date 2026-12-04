"""WristVoice launcher icons, in the store art's navy / teal palette.
Usage: python3 store/draw_launcher.py   (from the repo root)
Writes watch/resources*/drawables/launcher_icon.png at each device's own size.

The icon is a navy disc that fills the whole canvas, with a thin teal rim and
the white mic and teal sound waves centred inside a safe margin. Filling the
canvas edge to edge means it reads the same whether a watch shows the icon in
a square or a round slot, and nothing is near the edge to be clipped. Each
size is drawn at 8x and scaled down once, so small sizes stay sharp. The glass
panel and rings of the store icon are left out: they turn to mush below 65 px."""
import os
from PIL import Image, ImageDraw

NAVY = (20, 32, 70)          # #142046, as in draw_glass.py
NAVY_DEEP = (13, 22, 52)
TEAL = (113, 197, 186)       # #71c5ba
WHITE = (255, 255, 255)
SS = 8                       # supersampling

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "watch")
SIZES = {"resources": 65, "resources-icon60": 60, "resources-icon54": 54, "resources-icon40": 40}


def mic(d, cx, cy, h, lw):
    """Capsule, cradle, stem and base, as in draw_glass.py's mic()."""
    w = h * 0.40
    r = w / 2
    top, bot = cy - h / 2, cy + h / 2
    d.rounded_rectangle([cx - r, top, cx + r, bot], radius=r, fill=WHITE)
    gap = h * 0.24   # wider than the store art: at 40-65 px a narrow gap fills in
    d.arc([cx - r - gap, cy - h * 0.25, cx + r + gap, bot + gap], start=0, end=180, fill=WHITE, width=lw)
    stem_top = bot + gap
    stem_bot = stem_top + h * 0.22
    d.line([cx, stem_top, cx, stem_bot], fill=WHITE, width=lw)
    d.line([cx - w * 0.6, stem_bot, cx + w * 0.6, stem_bot], fill=WHITE, width=lw)


def draw(size):
    n = size * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    # Navy disc, a slight top-to-bottom tone shift as in the store art.
    disc = Image.new("RGBA", (n, n))
    dd = ImageDraw.Draw(disc)
    for y in range(n):
        t = y / n
        dd.line([0, y, n, y], fill=tuple(int(NAVY[i] * (1 - t) + NAVY_DEEP[i] * t) for i in range(3)) + (255,))
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, n - 1, n - 1], fill=255)
    img.paste(disc, (0, 0), mask)

    d = ImageDraw.Draw(img)
    rim = max(SS, int(n * 0.03))
    d.ellipse([rim / 2, rim / 2, n - 1 - rim / 2, n - 1 - rim / 2], outline=TEAL + (200,), width=rim)

    # Everything else sits within the middle ~70%, the same proportions as
    # the store icon's mic and waves.
    cx, cy = n / 2, n * 0.45
    lw = max(SS, int(n * 0.055))
    mic(d, cx, cy, n * 0.36, lw)
    # Two waves per side from 65 px down to 54; one at 40, where two blur together.
    radii = (n * 0.25, n * 0.33) if size >= 54 else (n * 0.29,)
    for rad in radii:
        for start, end in ((-38, 38), (142, 218)):
            d.arc([cx - rad, cy - rad, cx + rad, cy + rad], start=start, end=end,
                  fill=TEAL, width=max(SS, int(n * 0.045)))
    return img.resize((size, size), Image.LANCZOS)


for folder, size in SIZES.items():
    path = os.path.join(ROOT, folder, "drawables", "launcher_icon.png")
    draw(size).save(path)
    print(f"{size:>3} px  {os.path.relpath(path, os.path.join(ROOT, '..'))}")
