#!/usr/bin/env python3
"""Picture series of the strip from series.sh's folder, from one tap to a time after another.

  film.py OUT FROM TO SECS EVERY FOLDER...   from the tap FROM to SECS after the tap TO, one picture at least EVERY ms
                                             apart, a column for each folder (before, after)
"""
import pathlib
import sys

from PIL import Image, ImageDraw

TOP, BOTTOM = 0.765, 0.845  # the strip
LABEL = 90


def column(folder, first, last, secs, every):
    folder = pathlib.Path(folder)
    at = {n: int(t) for n, t in (line.split() for line in (folder / "taps.txt").read_text().splitlines())}
    found, previous = [], -every
    for p in sorted((folder / "frames").glob("*.jpg")):
        t = int(p.stem) - at[first]
        if t < -100 or int(p.stem) > at[last] + secs * 1000 or t - previous < every:
            continue
        previous = t
        im = Image.open(p).convert("RGB")
        found.append((t, im.crop((0, round(im.height * TOP), im.width, round(im.height * BOTTOM)))))
    return found


def main(out, first, last, secs, every, *folders):
    columns = [column(f, first, last, float(secs), int(every)) for f in folders]
    w, h = columns[0][0][1].size
    sheet = Image.new("RGB", (len(columns) * (w + LABEL), max(map(len, columns)) * (h + 3)), "white")
    draw = ImageDraw.Draw(sheet)
    for c, pictures in enumerate(columns):
        for i, (t, im) in enumerate(pictures):
            draw.text((c * (w + LABEL) + 4, i * (h + 3) + h // 2 - 8), f"{t} ms", fill="black", font_size=16)
            sheet.paste(im, (c * (w + LABEL) + LABEL, i * (h + 3)))
    sheet.quantize(128).save(out, optimize=True)
    print(out, [len(c) for c in columns], sheet.size)


main(*sys.argv[1:])
