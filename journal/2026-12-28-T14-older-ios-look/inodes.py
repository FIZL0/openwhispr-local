#!/usr/bin/env python3
"""Make a dyld shared cache that was built on another machine fit the files here: inodes.py RUNTIME_ROOT

The cache keeps the time and the inode of every library, and dyld refuses it when they differ. Copied files have other
inodes. This writes the ones on this disk into the cache.
"""
import os
import struct
import sys

root = sys.argv[1]
done = missing = 0
with open(root + "/System/Library/Caches/com.apple.dyld/dyld_sim_shared_cache_arm64", "r+b") as f:
    f.seek(0x1C0)
    at, count = struct.unpack("<II", f.read(8))  # imagesOffset, imagesCount
    for i in range(count):
        f.seek(at + 32 * i)
        path_at = struct.unpack("<QQQII", f.read(32))[3]
        f.seek(path_at)
        path = f.read(400).split(b"\0")[0].decode()
        try:
            s = os.stat(root + path)
        except OSError:
            missing += 1
            continue
        f.seek(at + 32 * i + 8)
        f.write(struct.pack("<QQ", int(s.st_mtime), s.st_ino))
        done += 1
print(done, "libraries set,", missing, "not on disk")
