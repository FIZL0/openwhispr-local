#!/usr/bin/env python3
"""The strip on the test iPhone beside the same in Hex.

  beside.py OUT RUN REFERENCES    RUN is a folder of dots.sh; REFERENCES has IMG_3768 (listening) and IMG_3769 (resting)
"""
import pathlib
import sys

from PIL import Image, ImageDraw

out, run, references = sys.argv[1], pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
at = {n: int(t) for n, t in (line.split() for line in (run / "taps.txt").read_text().splitlines())}
frames = sorted((run / "frames").glob("*.jpg"), key=lambda p: int(p.stem))
W = 900


def strip(path, top, bottom):
    im = Image.open(path).convert("RGB")
    im = im.crop((0, round(im.height * top), im.width, round(im.height * bottom)))
    return im.resize((W, round(im.height * W / im.width)))


def frame(tap, ms):
    return strip(min(frames, key=lambda p: abs(int(p.stem) - at[tap] - ms)), 0.765, 0.845)


hex_ = {n: next(references.glob(f"*{n}*")) for n in ("IMG_3768", "IMG_3769")}
rows = [("Hex, resting", strip(hex_["IMG_3769"], 0.18, 0.41)), ("resting", frame("dictate", -100)),
        ("Hex, listening", strip(hex_["IMG_3768"], 0.31, 0.5))]
rows += [(f"listening, {ms} ms", frame("dictate", ms)) for ms in (600, 1000, 2000, 3500, 5000, 6500, 8000)]
rows += [(f"Stop + {ms} ms", frame("stop", ms)) for ms in (100, 250, 400, 600, 900, 1200)]
rows += [(f"Reduce Motion, {ms} ms", frame("still", ms)) for ms in (2000, 3000, 4500)]
sheet = Image.new("RGB", (W + 190, sum(im.height + 6 for _, im in rows)), "white")
draw, y = ImageDraw.Draw(sheet), 0
for name, im in rows:
    draw.text((6, y + im.height // 2 - 8), name, fill="black", font_size=16)
    sheet.paste(im, (190, y))
    y += im.height + 6
sheet.save(out)
