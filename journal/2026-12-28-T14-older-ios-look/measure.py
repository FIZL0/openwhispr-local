#!/usr/bin/env python3
"""Measure the bottom row of our keyboard and of Apple's in looks.sh's pictures: measure.py FOLDER"""
import sys

from PIL import Image

run = sys.argv[1]
Y = 2205  # inside the bottom row, above its words


def runs(im, y, tol=4):
    """The key edges on a line: [(from, to, colour)] of the parts of one colour, in pixels."""
    out, start = [], 0
    row = [im.getpixel((x, y)) for x in range(im.width)]
    for x in range(1, im.width + 1):
        if x == im.width or max(abs(a - b) for a, b in zip(row[x], row[x - 1])) > tol:
            if x - start > 20:
                out.append((start, x - 1, row[(start + x) // 2]))
            start = x
    return out


def column(im, x, y0=2170, y1=2345):
    last = None
    out = []
    for y in range(y0, y1):
        p = im.getpixel((x, y))
        if last is None or max(abs(a - b) for a, b in zip(p, last)) > 3:
            out.append((y, p))
        last = p
    return out


def corner(im, x, y):
    """How far in the key's top edge starts: the size of its corner, in pixels."""
    inside = im.getpixel((x + 40, y + 12))
    n = 0
    while max(abs(a - b) for a, b in zip(im.getpixel((x + n, y + 1)), inside)) > 12 and n < 60:
        n += 1
    return n


def ink(im, box):
    """The box around what is written on a key."""
    c = im.crop(box)
    bg = c.getpixel((2, 2))
    xs, ys = [], []
    for y in range(c.height):
        for x in range(c.width):
            if max(abs(a - b) for a, b in zip(c.getpixel((x, y)), bg)) > 90:
                xs.append(x)
                ys.append(y)
    return (box[0] + min(xs), box[1] + min(ys), max(xs) - min(xs) + 1, max(ys) - min(ys) + 1) if xs else None


for look in ("light", "dark"):
    for who in ("ours", "apple"):
        im = Image.open(f"{run}/{who}-{look}.png").convert("RGB")
        print(f"== {who} {look}")
        r = runs(im, Y)
        print(" keys", [(a, b, c) for a, b, c in r])
        key = next((a, b) for a, b, c in r if b - a > 60)
        print(" down through a key", column(im, (key[0] + key[1]) // 2 - 35 if key[1] - key[0] > 90 else key[0] + 15))
        print(" corner", corner(im, key[0], 2193))
        words = {"ours": (670, 2200, 875, 2315), "apple": (420, 2200, 800, 2315)}[who]
        print(" 'space'", ink(im, words))
        q = {"ours": (232, 2200, 312, 2315), "apple": (545, 2040, 635, 2150)}[who]
        print(" '?'", ink(im, q))
        d = {"ours": (910, 2200, 1016, 2315), "apple": (1047, 2040, 1160, 2150)}[who]
        print(" delete", ink(im, d))
        for state in ("space", "delete", "question", "return"):
            try:
                p = Image.open(f"{run}/{who}-{look}-{state}.png").convert("RGB")
            except FileNotFoundError:
                continue
            at = {"ours": {"space": (690, 2205), "delete": (915, 2205), "question": (272, 2290)},
                  "apple": {"space": (420, 2205), "delete": (1047, 2045), "question": (590, 2130), "return": (920, 2205)}}[who].get(state)
            if at:
                print(f" {state} pressed", p.getpixel(at))
