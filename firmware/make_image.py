#!/usr/bin/env python3
"""Build the decoded TZ8 RAW firmware image from the decoded official image.

    python3 make_image.py official.dec build_dir output.dec

build_dir must contain the parts assembled by build.sh (hook*.bin, menucode.bin,
newcode.bin). Every change first checks the original bytes it replaces; if anything
differs, nothing is written. The result is checked against the SHA-256 of the
released firmware 1.0."""
import hashlib
import os
import sys

OFFICIAL_DEC = "8633fb28d15c1b3e05aebb6c65a8890a2f7e14ded5705fd5a33731291d5838e8"
RESULT_DEC = "d639614a9add35d93da0a0bb8423e18bac68f96c64c70baefc1432a8b78ac523"
ROM_FREE, NEWCODE_AT, NEWCODE_MAX = 0x315800, 0x315840, 0x2000


def main():
    src, build, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    img = bytearray(open(src, "rb").read())
    if hashlib.sha256(img).hexdigest() != OFFICIAL_DEC:
        sys.exit("unexpected input: this must be the decoded official TZ8 firmware 1.1")
    part = lambda n: open(os.path.join(build, n + ".bin"), "rb").read()
    h1, h2, menu = part("hook1"), part("hook2"), part("menucode")
    h3, h4, h5, h6, h7, h11, new = (part(n) for n in ("hook3", "hook4", "hook5", "hook6", "hook7", "hook11", "newcode"))
    assert (len(h1), len(h2), len(menu)) == (13, 9, 0x3C)
    assert [len(x) for x in (h3, h4, h5, h6, h7, h11)] == [7, 7, 7, 7, 6, 8] and len(new) <= NEWCODE_MAX
    assert h11[0] == 0xDC and h11[5:] == b"\xcb\xcb\xcb", "hook at 0x39385: 5-byte jmp + 3 nop"
    assert img[0x305D0C:0x305D0F] == bytes([3, 0, 0]), "unexpected RAW menu entry"
    assert img[0x4E00:0x4E02] == bytes.fromhex("1001"), "unexpected displayed version"
    assert img[NEWCODE_AT + len(new):NEWCODE_AT + NEWCODE_MAX] == b"\xff" * (NEWCODE_MAX - len(new))
    ts_old, ts_new = "43192705", "10131512"      # timestamp 0x05271943 -> 0x12151310
    changes = [
        # (offset, original bytes, new bytes, what)
        # 1. menu (originally test build 1)
        (0x305D16, "00", "03", "Quality menu: RAW+Fine (value 4) selectable"),
        (0x305D1E, "00", "03", "Quality menu: RAW+Standard (value 5) selectable"),
        (0x0AB3B9, "fca8e20b0974f8523e00f8523f", h1.hex(), "shot message: converted quality (calls 0x77C11200)"),
        (0x0AA7B2, "fca8e20b0974f8521c", h2.hex(), "settings snapshot: converted quality (calls 0x77C11220)"),
        (0x2286CD, "01", "00", "capture-side isRaw (0x2286BE) always returns 0"),
        (0x2286EB, "06", "00", "capture-side conversion (0x2286D3): 3 -> 0 instead of 6"),
        (ROM_FREE, "ff" * len(menu), menu.hex(), "menu code in free ROM (0x77C11200)"),
        # 2. RAW capture (tz8raw.S)
        (0x20F405, "ddb99201000000", h3.hex(), "receiver: RAW+JPEG signal instead of isRaw"),
        (0x20F7A0, "5c24f8406fa000", h4.hex(), "receiver: RAW block and data for the file"),
        (0x101C0F, "dd6bd5f3fff020", h5.hex(), "file worker: .TZR before the JPEG"),
        (0x210DC6, "ddedf2e1ff0004", h6.hex(), "phase C: layout check before the release"),
        (0x0F7141, "fcad20320c74", h7.hex(), "phase A: after the shot buffer is allocated"),
        (0x039385, "f060fcae689d0674", h11.hex(), "sensor unit setup (0x77934D85): jump to the hook"),
        (0x2111FC, "c90f", "cbcb", "action 0x101F: the counter also rises with bit 0x20"),
        (0x21099E, "c80a", "ca0a", "JPEG preparation: buffer from the normal pool, not pool 4"),
        (NEWCODE_AT, "ff" * len(new), new.hex(), "new code in free ROM (0x77C11240, up to 8 KiB)"),
        # 3. version fields, so that the camera offers the file (displayed version stays 1.1)
        (0x001C, "1001", "2701", "outer header: comparison version 0x0110 -> 0x0127"),
        (0x0024, ts_old, ts_new, "outer header: timestamp"),
        (0x0210, "1001", "2701", "inner header: comparison version"),
        (0x0218, ts_old, ts_new, "inner header: timestamp"),
        (0x4E02, "1001", "2701", "program+0x802 (0x77900802): comparison version"),
        (0x4E04, "27054319", "15121013", "program+0x804: timestamp, halfwords swapped"),
        (0x4E0C, ts_old, ts_new, "program+0x80C (0x7790080C): timestamp"),
    ]
    for off, old, new_bytes, what in changes:
        o, n = bytes.fromhex(old), bytes.fromhex(new_bytes)
        if len(o) != len(n):
            sys.exit(f"{off:#x}: length differs ({what})")
        if img[off:off + len(o)] != o:
            sys.exit(f"{off:#x}: original bytes differ from the expected ones ({what})")
        img[off:off + len(o)] = n
        print(f"{off:#08x} {len(n):5d} B  {what}")
    digest = hashlib.sha256(img).hexdigest()
    if digest != RESULT_DEC:
        print(f"WARNING: result {digest} differs from the released 1.0 image (fine only if you changed the source)")
    with open(dst, "xb") as f:
        f.write(img)
    print(f"{dst}: SHA-256 {digest}")


if __name__ == "__main__":
    main()
