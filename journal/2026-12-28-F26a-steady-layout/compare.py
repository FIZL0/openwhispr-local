#!/usr/bin/env python3
"""The keyboard before and after the change, side by side, for each tap of series.sh.

  compare.py BEFORE AFTER OUT    two device-test folders (frames/ and taps.txt); writes OUT/<tap>.png

Each side has its own clock: ms since the first picture that differs in the keyboard after the tap.
"""
import pathlib
import sys

from PIL import Image, ImageChops, ImageDraw

TOP, BOTTOM = 0.715, 0.845  # the pickers and the strip
SECONDS = {"dictate": 1.5, "stop": 1.2, "undo": 0.8, "discard": 0.8, "fast1": 2.2}


def strips(folder, tap, secs):
    folder = pathlib.Path(folder)
    at = {n: int(t) for n, t in (line.split() for line in (folder / "taps.txt").read_text().splitlines())}[tap]
    found, start, last = [], None, None
    for p in sorted((folder / "frames").glob("*.jpg")):
        t = int(p.stem)
        if t < at - 200:
            continue
        im = Image.open(p).convert("RGB")
        im = im.crop((0, round(im.height * TOP), im.width, round(im.height * BOTTOM)))
        if last is not None and start is None and ImageChops.difference(im, last).point(lambda v: 255 * (v > 24)).getbbox():
            start = t
            found = [(0, last)]
        last = im
        if start is not None:
            if t - start > secs * 1000:
                break
            found.append((t - start, im))
    return found


def main(before, after, out):
    for tap, secs in SECONDS.items():
        sides = [strips(before, tap, secs)[:18], strips(after, tap, secs)[:18]]
        w, h = sides[0][0][1].size
        sheet = Image.new("RGB", (2 * (w + 80), 30 + max(map(len, sides)) * (h + 4)), "white")
        draw = ImageDraw.Draw(sheet)
        for side, (name, pictures) in enumerate(zip(("before", "after"), sides)):
            x = side * (w + 80)
            draw.text((x + 80, 4), f"{tap}: {name}", fill="black", font_size=20)
            for i, (t, im) in enumerate(pictures):
                y = 30 + i * (h + 4)
                draw.text((x + 6, y + h // 2), f"{t} ms" if i else "rest", fill="black", font_size=16)
                sheet.paste(im, (x + 80, y))
        path = pathlib.Path(out) / f"{tap}.png"
        sheet.quantize(128).save(path, optimize=True)
        print(path, [len(s) for s in sides], sheet.size)


main(*sys.argv[1:])
