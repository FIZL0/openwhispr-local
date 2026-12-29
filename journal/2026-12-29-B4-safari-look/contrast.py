"""Do the dictation keyboard's colours match the background iOS shows? For each picture of safari.sh in DIR (the Test
iPhone, 1179x2556): the contrast of three of our texts with what is right behind them, and whether they are light or dark
like the globe, which iOS draws itself. Exit 1 when a text is under 4.5:1 or goes the other way than the globe.
  python3 contrast.py DIR [SHEET.jpg]     SHEET: the keyboards of all pictures, in order, in one picture"""
import glob
import sys
from PIL import Image

PLACES = {"globe": (80, 2390, 172, 2482), "Auto-detect": (572, 1940, 806, 1992), "Dictate": (925, 2070, 1095, 2125),
          "?": (262, 2215, 308, 2285)}


def luminance(rgb):
    c = [v / 255 / 12.92 if v / 255 <= 0.03928 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in rgb]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def look(im, box):
    """The contrast of the text in the box, and whether it is lighter than its background."""
    lum = sorted(luminance(p) for p in im.crop(box).get_flattened_data())
    back = lum[len(lum) // 2]
    text = max(lum[len(lum) // 100], lum[-len(lum) // 100], key=lambda v: abs(v - back))
    return (max(text, back) + 0.05) / (min(text, back) + 0.05), text > back


files = sorted(glob.glob(sys.argv[1] + "/safari-*.png")) + sorted(glob.glob(sys.argv[1] + "/field-*.png"))
bad = not files
sheet = Image.new("RGB", (4 * 600, -(-len(files) // 4) * 440), "white")
for i, name in enumerate(files):
    im = Image.open(name).convert("RGB")
    seen = {k: look(im, box) for k, box in PLACES.items()}
    ok = all(ratio >= 4.5 and light == seen["globe"][1] for ratio, light in seen.values())
    bad |= not ok
    print("ok  " if ok else "FAIL", name.rsplit("/", 1)[1][:-4].ljust(36),
          "  ".join(f"{k} {r:.1f} {'light' if l else 'dark'}" for k, (r, l) in seen.items()))
    sheet.paste(im.crop((0, 1700, 1179, 2556)).resize((590, 428)), (i % 4 * 600, i // 4 * 440))
if len(sys.argv) > 2:
    sheet.save(sys.argv[2], quality=80)
sys.exit(bad)
