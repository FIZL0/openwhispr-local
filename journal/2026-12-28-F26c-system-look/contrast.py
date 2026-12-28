#!/usr/bin/env python3
"""Text contrast (WCAG) in the pictures of a looks.sh run, from their pixels: what lies behind the words is the most
common colour in a box around them, the words the colour furthest from it. It also compares the system's own row with
our background just above it, which shows a seam as a jump. It exits 1 below 4.5:1 or over 2 steps of a jump.

  contrast.py RUN
"""
import collections
import pathlib
import sys

from PIL import Image

# Boxes in screenshot pixels (1179 x 2556).
BOXES = {
    "": {"Auto-detect": (170, 1920, 420, 2000), "Raw / Polished, left": (740, 1920, 860, 2000),
         "Raw / Polished, right": (940, 1920, 1140, 2000), "Dictate": (870, 2070, 1090, 2140),
         "?": (240, 2215, 310, 2320), "space": (680, 2215, 860, 2320), "delete": (900, 2215, 1000, 2320)},
    "-languages": {"language": (130, 2070, 470, 2150)},
    "-listening": {"Stop": (870, 2070, 1090, 2140), "Discard": (640, 2070, 740, 2140)},
    "-stopped-5": {"message": (30, 2030, 580, 2180), "Undo": (620, 2070, 760, 2140)},
}


def light(c):
    r, g, b = ((v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4) for v in (x / 255 for x in c))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    a, b = sorted((light(a), light(b)), reverse=True)
    return (a + 0.05) / (b + 0.05)


bad = False
for look in ("light", "dark"):
    for state, boxes in BOXES.items():
        im = Image.open(pathlib.Path(sys.argv[1]) / f"ours-{look}{state}.png").convert("RGB")
        for name, box in boxes.items():
            colours = collections.Counter(im.crop(box).get_flattened_data())
            behind = colours.most_common(1)[0][0]
            words = max(colours, key=lambda c: contrast(c, behind))
            ratio = contrast(words, behind)
            bad |= ratio < 4.5
            print(f"{look}{state:12} {name:22} {ratio:5.1f}:1  {words} on {behind}")
        jump = max(abs(a - b) for y in range(2300, 2350) for a, b in
                   zip(im.getpixel((1172, y)), im.getpixel((1172, y + 1))))
        bad |= jump > 2
        print(f"{look}{state:12} biggest step from one row of pixels to the next, 2300 to 2350: {jump}")
sys.exit(bad)
