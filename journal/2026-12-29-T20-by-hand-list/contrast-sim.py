"""B4's contrast.py for pictures of an iPhone 18 Pro (1206x2622) with Full Access off:  contrast-sim.py DIR SHEET.jpg
Exit 1 when a text is under 4.5:1 or goes the other way (light or dark) than the globe, which iOS draws itself."""
import glob
import sys
from PIL import Image

PLACES = {"globe": (80, 2455, 175, 2545), "message": (155, 2005, 1135, 2060), "Open Settings": (825, 2135, 1130, 2190),
          "?": (265, 2285, 305, 2345)}


def luminance(rgb):
    c = [v / 255 / 12.92 if v / 255 <= 0.03928 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in rgb]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def look(im, box):
    lum = sorted(luminance(p) for p in im.crop(box).get_flattened_data())
    back = lum[len(lum) // 2]
    text = max(lum[len(lum) // 100], lum[-len(lum) // 100], key=lambda v: abs(v - back))
    return (max(text, back) + 0.05) / (min(text, back) + 0.05), text > back


files = sorted(glob.glob(sys.argv[1] + "/*.png"))
bad = not files
sheet = Image.new("RGB", (4 * 600, -(-len(files) // 4) * 440), "white")
for i, name in enumerate(files):
    im = Image.open(name).convert("RGB")
    seen = {k: look(im, box) for k, box in PLACES.items()}
    ok = all(ratio >= 4.5 and light == seen["globe"][1] for ratio, light in seen.values())
    bad |= not ok
    print("ok  " if ok else "FAIL", name.rsplit("/", 1)[1][:-4].ljust(32),
          "  ".join(f"{k} {r:.1f} {'light' if l else 'dark'}" for k, (r, l) in seen.items()))
    sheet.paste(im.crop((0, 1720, 1206, 2622)).resize((590, 441)), (i % 4 * 600, i // 4 * 440))
sheet.save(sys.argv[2], quality=80)
sys.exit(bad)
