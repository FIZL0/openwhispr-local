"""Let iOS 17.5's dyld_sim (dyld-1162) run in x86sim. Usage: python3 -I patch-dyld-sim.py RUNTIMEROOT/usr/lib/dyld_sim

After it loads images, this dyld_sim calls dyld_all_image_infos.notification, which a Mac's own dyld fills in with a
function that does nothing (a place for a debugger to stop). x86sim leaves it 0, so the call jumps to address 0.
These three calls become no-ops. __TEXT is at file offset 0, so an address is its file offset.
"""
import sys

BR_X3, BLR_X8 = bytes.fromhex("60001fd6"), bytes.fromhex("00013fd6")
RET, NOP = bytes.fromhex("c0035fd6"), bytes.fromhex("1f2003d5")
CALLS = {0x29FEC: (BR_X3, RET), 0x2A244: (BR_X3, RET), 0x2A688: (BLR_X8, NOP)}

with open(sys.argv[1], "r+b") as f:
    data = f.read()
    assert b"PROJECT:dyld-1162" in data, "not iOS 17.5's dyld_sim"
    for at, (old, new) in CALLS.items():
        assert data[at : at + 4] in (old, new), hex(at)
        f.seek(at)
        f.write(new)
print("3 calls patched")
