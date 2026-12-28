#!/usr/bin/env python3
"""Text contrast (WCAG) of the keyboard in the pictures of states.sh, from their pixels: what lies behind
the words is the most common colour in a box around them, the words the colour furthest from it. Exits 1 below 4.5:1.

  contrast.py RUN...      the folders of the runs
"""
import collections
import pathlib
import sys

from PIL import Image

# Boxes in screenshot pixels (1179 x 2556).
KEYS = {"?": (240, 2215, 315, 2320), "space": (655, 2215, 830, 2320), "delete": (870, 2215, 980, 2320),
        "return": (1020, 2215, 1130, 2320)}
TOP = {"Auto-detect": (190, 1920, 420, 1985), "Raw": (750, 1925, 850, 1985), "Polished": (955, 1925, 1115, 1985)}
REST = {**TOP, "Dictate": (920, 2060, 1100, 2150), **KEYS}
BOXES = {
    "dark-rest": REST, "light-rest": REST, "dark-in-light-rest": REST,
    "dark-listening": {"Done": (970, 2060, 1110, 2150), "X": (85, 2070, 150, 2135), **KEYS},
    "light-listening": {"Done": (970, 2060, 1110, 2150), "X": (85, 2070, 150, 2135), **KEYS},
    "dark-8": {"message": (90, 2050, 700, 2160)}, "dark-after-5": {"Undo": (90, 2060, 230, 2150), "message": (290, 2050, 700, 2160), **REST},
    "light-after-5": {"Undo": (90, 2060, 230, 2150), "message": (290, 2050, 700, 2160), **REST},
    "error-1": {"message": (90, 2050, 700, 2160), **REST},
    "full-access": {"message": (90, 2050, 700, 2160), "Open Settings": (770, 2060, 1110, 2150), **KEYS},
}


def light(c):
    r, g, b = ((v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4) for v in (x / 255 for x in c))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    a, b = sorted((light(a), light(b)), reverse=True)
    return (a + 0.05) / (b + 0.05)


bad = False
for run in map(pathlib.Path, sys.argv[1:]):
    for name, boxes in BOXES.items():
        if not (run / f"{name}.png").exists():
            continue
        im = Image.open(run / f"{name}.png").convert("RGB")
        for what, box in boxes.items():
            colours = collections.Counter(im.crop(box).getdata())
            behind = colours.most_common(1)[0][0]
            words = max(colours, key=lambda c: contrast(c, behind))
            ratio = contrast(words, behind)
            bad |= ratio < 4.5
            print(f"{name:20} {what:14} {ratio:5.1f}:1  {words} on {behind}")
        # No green, nor any other colour, on the keyboard below the top row.
        area = im.crop((40, 2025, 1140, 2340))
        print(f"{name:20} furthest from grey: {max(max(p) - min(p) for p in area.getdata())} of 255")
sys.exit(bad)
