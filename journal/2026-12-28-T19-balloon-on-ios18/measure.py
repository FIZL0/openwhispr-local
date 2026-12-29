#!/usr/bin/env python3
"""The grey of the balloon over the held "?" and of the keyboard's background, from look-change.sh: measure.py FOLDER..."""
import sys
from pathlib import Path

from PIL import Image

for folder in sys.argv[1:]:
    for name in ("dark", "dark-then-light", "light", "light-then-dark"):
        image = Image.open(Path(folder) / f"ours-started-{name}.png").convert("RGB")
        balloon, background = image.getpixel((275, 2250)), image.getpixel((590, 2400))
        print(f"{Path(folder).name:8} started {name:16} balloon {balloon} background {background}")
