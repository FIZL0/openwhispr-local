"""Let iOS 17.5's dyld_sim take a shared cache made by x86sim-dsc-builder-1323. Usage: cache-perms.py RUNTIMEROOT

The builder (dyld-1323) gives the cache a read-only data mapping. dyld-1162 only takes a cache whose mappings between
the first and the last may be made writable (maxProt 3), and otherwise loads every library from disk. This raises
maxProt of those mappings in both tables of the header. How they are mapped at first (initProt) stays.
"""
import struct
import sys

base = sys.argv[1] + "/System/Library/Caches/com.apple.dyld/dyld_sim_shared_cache_arm64"
for name in (base, base + ".01"):
    with open(name, "r+b") as f:
        head = f.read(0x4000)
        for table, entry, field in ((0x10, 32, 24), (0x138, 56, 48)):  # mappings; mappings with slide info
            at, count = struct.unpack_from("<II", head, table)
            for i in range(1, count - 1):
                where = at + entry * i + field
                old = struct.unpack_from("<I", head, where)[0]
                if old != 3:
                    f.seek(where)
                    f.write(struct.pack("<I", 3))
                    print(name[-20:], "mapping", i, "maxProt", old, "-> 3")
