"""Hard links of every file in the packages under argv[1] into argv[2], named a.mlpackage~dir~file."""
import os
import sys

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
for package in sorted(os.listdir(src)):
    if not package.endswith(".mlpackage"):
        continue
    for root, _, names in os.walk(os.path.join(src, package)):
        for name in names:
            path = os.path.join(root, name)
            flat = os.path.relpath(path, src).replace(os.sep, "~")
            target = os.path.join(out, flat)
            if not os.path.exists(target):
                os.link(path, target)
            print(target)
