"""Colours of both keyboards when a light app asks for a dark one: measure-dark-in-light.py FOLDER (of looks.sh)"""
import sys

from PIL import Image

POINTS = {
    "": {"background": ((108, 2250), (292, 2250)), "key": ((690, 2205), (420, 2205)), "Delete / Return": ((915, 2205), (920, 2205))},
    "-question": {"balloon": ((272, 2290), (590, 2130))},
    "-space": {"pressed space": ((690, 2205), (420, 2205))},
    "-delete": {"pressed Delete": ((915, 2205), (1047, 2045))},
}
print("== dark-in-light")
for state, points in POINTS.items():
    ours, apple = (Image.open(f"{sys.argv[1]}/{who}-dark-in-light{state}.png").convert("RGB") for who in ("ours", "apple"))
    for name, (a, b) in points.items():
        print(f" {name}: ours {ours.getpixel(a)} apple {apple.getpixel(b)}")
