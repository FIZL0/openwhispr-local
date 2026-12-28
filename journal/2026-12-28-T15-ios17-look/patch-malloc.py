"""Give x86sim 0.22.2's built-in malloc the function iOS 17 calls. Usage: patch-malloc.py .../libarm64jit.so (a copy)

iOS 17's libobjc allocates with malloc_type_zone_malloc_with_options_np(zone, align, size, options, type). x86sim does
not know that name and returns 0. It has ..._with_options_internal(zone, align, size, type, options), which iOS 17
does not have: that entry gets the other name, its length, and options from argument 3 in place of 4.
"""
import sys

EDITS = {
    0x40218: (b"_malloc_type_zone_malloc_with_options_internal\0", b"_malloc_type_zone_malloc_with_options_np\0nternal"[:46] + b"\0"),
    0x2678BC: (bytes.fromhex("48c78424700400002e000000"), bytes.fromhex("48c784247004000028000000")),
    0x2698E1: (bytes.fromhex("f6412001"), bytes.fromhex("f6411801")),
}
with open(sys.argv[1], "r+b") as f:
    data = f.read()
    for at, (old, new) in EDITS.items():
        assert len(old) == len(new) and data[at : at + len(old)] in (old, new), hex(at)
    for at, (old, new) in EDITS.items():
        f.seek(at)
        f.write(new)
print("malloc entry patched")
