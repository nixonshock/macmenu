#!/usr/bin/env python3
"""Write Support/AppIcon.icns for MacMenu — no iconutil, so it runs on Linux.

A dark rounded square with two stacked downward chevrons: the vault lid.
Run:  python3 Support/make_icon.py
      python3 Support/make_icon.py --preview /tmp/macmenu.png
"""

import io
import struct
import sys

from PIL import Image, ImageDraw

SIZE = 1024
BG_TOP = (44, 44, 48)
BG_BOTTOM = (13, 13, 15)
WHITE = (240, 240, 245)
ORANGE = (255, 159, 10)

# Every size macOS can ask for; a missing 16/32/64pt rep shows as a blank white
# square in notification banners.
ENTRIES = {
    "icp4": 16,
    "icp5": 32,
    "icp6": 64,
    "ic07": 128,
    "ic08": 256,
    "ic09": 512,
    "ic10": 1024,
    "ic11": 32,
    "ic12": 64,
    "ic13": 256,
    "ic14": 512,
}


def gradient(size=SIZE):
    img = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        colour = tuple(int(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM))
        draw.line([(0, y), (size, y)], fill=colour)
    return img


def chevron(draw, cx, top, half, drop, thickness, colour):
    """A downward chevron with rounded ends, drawn as two thick strokes."""
    left = (cx - half, top)
    mid = (cx, top + drop)
    right = (cx + half, top)
    draw.line([left, mid], fill=colour, width=thickness, joint="curve")
    draw.line([mid, right], fill=colour, width=thickness, joint="curve")
    radius = thickness / 2
    for point in (left, mid, right):
        draw.ellipse([point[0] - radius, point[1] - radius,
                      point[0] + radius, point[1] + radius], fill=colour)


def vault_face(size=SIZE):
    scale = 2
    s = size * scale
    canvas = gradient(size).resize((s, s), Image.LANCZOS).convert("RGBA")
    draw = ImageDraw.Draw(canvas)

    thickness = int(s * 0.072)
    half = s * 0.205
    drop = s * 0.108
    chevron(draw, s / 2, s * 0.315, half, drop, thickness, WHITE)
    chevron(draw, s / 2, s * 0.505, half, drop, thickness, ORANGE)

    canvas = canvas.resize((size, size), Image.LANCZOS)

    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 0.2255 * 4), fill=255
    )
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(canvas, (0, 0), mask.resize((size, size), Image.LANCZOS))
    return out


def write_icns(image, path):
    chunks = []
    for code, px in ENTRIES.items():
        buf = io.BytesIO()
        image.resize((px, px), Image.LANCZOS).save(buf, format="PNG")
        data = buf.getvalue()
        chunks.append(code.encode("ascii") + struct.pack(">I", len(data) + 8) + data)
    body = b"".join(chunks)
    with open(path, "wb") as fh:
        fh.write(b"icns" + struct.pack(">I", len(body) + 8) + body)


def ink_margins(image, colour=ORANGE, tolerance=40):
    import numpy as np

    arr = np.array(image.convert("RGB"))
    hit = (
        (abs(arr[:, :, 0].astype(int) - colour[0]) < tolerance)
        & (abs(arr[:, :, 1].astype(int) - colour[1]) < tolerance)
        & (abs(arr[:, :, 2].astype(int) - colour[2]) < tolerance)
    )
    ys, xs = np.where(hit)
    if len(xs) == 0:
        return None
    size = arr.shape[0]
    return {
        "left": int(xs.min()),
        "right": int(size - 1 - xs.max()),
        "top": int(ys.min()),
        "bottom": int(size - 1 - ys.max()),
    }


if __name__ == "__main__":
    args = sys.argv[1:]
    image = vault_face()
    if args and args[0] == "--preview":
        target = args[1] if len(args) > 1 else "/tmp/macmenu-1024.png"
        image.save(target)
        print("wrote", target, "orange-ink margins:", ink_margins(image))
    else:
        target = args[0] if args else "Support/AppIcon.icns"
        write_icns(image, target)
        print("wrote", target, "orange-ink margins:", ink_margins(image))
