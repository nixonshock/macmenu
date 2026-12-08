#!/usr/bin/env python3
"""Draw Support/dmg-background.png — the install window's backdrop.

660x420 to match window_rect in dmg-settings.py: dark gradient, an arrow pointing
from the app to the Applications folder, and one line of instruction.
Run:  python3 Support/make_dmg_background.py
"""

import os

from PIL import Image, ImageDraw, ImageFont

W, H = 660, 420
BG_TOP = (36, 36, 40)
BG_BOTTOM = (16, 16, 18)
ORANGE = (255, 159, 10)
WHITE = (240, 240, 245)
GREY = (150, 150, 158)

HERE = os.path.dirname(os.path.abspath(__file__))


def font(size, bold=False):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold
        else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/System/Library/Fonts/SFNS.ttf",
        "/Library/Fonts/Arial.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def gradient():
    img = Image.new("RGB", (W, H))
    draw = ImageDraw.Draw(img)
    for y in range(H):
        t = y / (H - 1)
        colour = tuple(int(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM))
        draw.line([(0, y), (W, y)], fill=colour)
    return img


def arrow(draw, x0, x1, y):
    """A thick rounded arrow pointing right, centred on y."""
    shaft_end = x1 - 26
    draw.line([(x0, y), (shaft_end, y)], fill=ORANGE, width=7)
    radius = 3.5
    for x in (x0, shaft_end):
        draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=ORANGE)
    head = [(x1 - 24, y - 17), (x1, y), (x1 - 24, y + 17)]
    draw.polygon(head, fill=ORANGE)


def main():
    img = gradient()
    draw = ImageDraw.Draw(img)

    title = "MacMenu"
    title_font = font(26, bold=True)
    tw = draw.textlength(title, font=title_font)
    draw.text(((W - tw) / 2, 42), title, font=title_font, fill=WHITE)

    subtitle = "A vault for the menu bar"
    sub_font = font(13)
    sw = draw.textlength(subtitle, font=sub_font)
    draw.text(((W - sw) / 2, 78), subtitle, font=sub_font, fill=GREY)

    # The icons in dmg-settings.py sit at y=240 (top-left origin): the arrow must
    # line up with them or the picture points at nothing.
    arrow(draw, 258, 404, 240)

    hint = "Drag MacMenu into Applications"
    hint_font = font(12)
    hw = draw.textlength(hint, font=hint_font)
    draw.text(((W - hw) / 2, 300), hint, font=hint_font, fill=GREY)

    out = os.path.join(HERE, "dmg-background.png")
    img.save(out)
    print("wrote", out, img.size)


if __name__ == "__main__":
    main()
