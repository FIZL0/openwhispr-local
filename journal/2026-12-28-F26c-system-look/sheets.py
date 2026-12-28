#!/usr/bin/env python3
"""The pictures of a looks.sh run side by side: ours on the left, Apple's on the right.

  sheets.py RUN OUT     RUN is the folder of the run; writes OUT/light.png, dark.png and dark-in-light.png
"""
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

run, out = map(pathlib.Path, sys.argv[1:])
TOP = 1560
font = ImageFont.load_default(36)


def sheet(name, rows):
    whole = Image.new("RGB", (1179 * 2 + 30, len(rows) * (2556 - TOP + 60)), (120, 140, 200))
    draw = ImageDraw.Draw(whole)
    for r, row in enumerate(rows):
        for c, n in enumerate(row):
            at = (c * 1209, r * (2556 - TOP + 60))
            draw.text((at[0] + 20, at[1] + 8), n, "white", font)
            whole.paste(Image.open(run / f"{n}.png").convert("RGB").resize((1179, 2556)).crop((0, TOP, 1179, 2556)),
                        (at[0], at[1] + 60))
    whole.resize((whole.width // 2, whole.height // 2), Image.LANCZOS).save(out / f"{name}.png", optimize=True)


for look in ("light", "dark"):
    sheet(look, [(f"ours-{look}{s}", f"apple-{look}{s}") for s in ("", "-question", "-space", "-delete")])
    sheet(look + "-states", [(f"ours-{look}-languages", f"ours-{look}-listening"), (f"ours-{look}-stopped-1", f"ours-{look}-stopped-5")])
sheet("dark-in-light", [("ours-dark-in-light", "apple-dark-in-light")])
