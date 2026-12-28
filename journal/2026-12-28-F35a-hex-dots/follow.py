#!/usr/bin/env python3
"""follow.py RUN NAME WAV TOP BOTTOM LEFT RIGHT OUT.png: do the dots follow the voice?

Lays the loudness of the WAV beside how far the lit dots spread, in the pictures of the dictation NAME of a run of
dots.sh. TOP..RIGHT are the dots' place in the picture, as parts of it. Prints the correlation at the best delay."""
import array
import math
import pathlib
import re
import sys
import wave

from PIL import Image, ImageDraw

run, name, wav, *place, out = sys.argv[1:]
run = pathlib.Path(run)
top, bottom, left, right = map(float, place)
taps = dict(line.split() for line in (run / "taps.txt").read_text().splitlines())
start, end = int(taps[name]), int(taps[name + "-stop"])


def spread(path):
    """How far from the middle row the light is, weighed by brightness: 0 is all in the middle."""
    im = Image.open(path).convert("L")
    w, h = im.size
    im = im.crop((round(w * left), round(h * top), round(w * right), round(h * bottom)))
    w, h = im.size
    px = im.load()
    ground = sorted(px[x, y] for x in range(0, w, 3) for y in range(h))[w // 3 * h // 4]
    total = far = 0.0
    for y in range(h):
        row = sum(abs(px[x, y] - ground) ** 2 for x in range(w))
        total += row
        far += row * abs(y - (h - 1) / 2) / (h / 2)
    return far / max(total, 1)


seen = [(int(p.stem) - start, spread(p)) for p in sorted((run / f"frames-{name}").glob("*.jpg")) if start <= int(p.stem) <= end]
with wave.open(wav) as f:
    rate = f.getframerate()
    samples = array.array("h", f.readframes(f.getnframes()))
step = rate // 20
loud = [10 * math.log10(max(1e-6, sum((s / 32768) ** 2 for s in samples[i:i + step]) / step)) for i in range(0, len(samples) - step, step)]


def at(ms):
    # The dots hold on to what they heard for a moment: the mean of the last 0.3 s.
    i = int(ms / 50)
    part = [max(-60, v) for v in loud[max(0, i - 5):i + 1]] if 0 <= i < len(loud) else []
    return sum(part) / len(part) if part else -60


def correlation(delay):
    a, b = [at(t - delay) for t, _ in seen], [v for _, v in seen]
    ma, mb = sum(a) / len(a), sum(b) / len(b)
    sa, sb = (math.sqrt(sum((v - m) ** 2 for v in part)) for part, m in ((a, ma), (b, mb)))
    return sum((p - ma) * (q - mb) for p, q in zip(a, b)) / max(sa * sb, 1e-9)


best = max(range(0, 2500, 25), key=correlation)
print(f"{name}: {len(seen)} pictures, correlation {correlation(best):.2f} when the dots are {best} ms after the tap and the wav")
W, H = 1400, 460
im = Image.new("RGB", (W, H), "white")
d = ImageDraw.Draw(im)
span = end - start
low, high = min(v for _, v in seen), max(v for _, v in seen)
d.text((10, 8), f"loudness of the speech, dB (moved by {best} ms)", fill="gray", font_size=18)
d.text((10, 238), "how far the lit dots spread from the middle row", fill="black", font_size=18)
for i, v in enumerate(loud):
    x = (i * 50 + best) / span * W
    d.rectangle((x, 220 - (max(-60, v) + 60) * 3.6, x + 50 / span * W - 1, 220), fill="gray")
d.line([(t / span * W, 445 - (v - low) / max(high - low, 1e-6) * 180) for t, v in seen], fill="black", width=3)
im.save(out)
