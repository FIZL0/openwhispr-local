#!/usr/bin/env python3
"""Keep only the arm64 half of every universal binary under a folder: thin.py FOLDER

The iOS 18 simulator runtime holds Intel and ARM code. x86sim runs the ARM one, and its builder of the dyld shared
cache needs more than 16 GB of memory for both.
"""
import os
import struct
import sys

ARM64 = 0x0100000C
files = saved = 0
for folder, _, names in os.walk(sys.argv[1]):
    for name in names:
        path = os.path.join(folder, name)
        if os.path.islink(path) or not os.path.isfile(path):
            continue
        with open(path, "rb") as f:
            head = f.read(8)
            if len(head) < 8 or head[:4] != b"\xca\xfe\xba\xbe":
                continue
            count = struct.unpack(">I", head[4:])[0]
            if count > 8:  # a Java class has the same magic
                continue
            slices = [struct.unpack(">5I", f.read(20)) for _ in range(count)]
            arm = [s for s in slices if s[0] == ARM64 and s[1] & 0xFFFFFF == 0]
            if not arm:
                continue
            f.seek(arm[0][2])
            data = f.read(arm[0][3])
        mode, size = os.stat(path).st_mode, os.path.getsize(path)
        new = path + ".thin"
        with open(new, "wb") as f:
            f.write(data)
        os.chmod(new, mode)
        os.replace(new, path)
        files += 1
        saved += size - len(data)
print(files, "files,", saved >> 20, "MB less")
