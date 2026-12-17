#!/usr/bin/env python3
"""Decode or encode a Panasonic UPD firmware file (the format of TZ8__V11.bin).

    python3 upd.py decode TZ8__V11.bin TZ8.dec      # .bin (or the Panasonic ZIP) -> readable image
    python3 upd.py encode TZ8.dec TZ8__V11.bin      # image -> file the camera accepts

The first 512 bytes (header) are plain; the rest is XOR-ed with a Mersenne Twister
stream whose position advances by 1 or 2 words depending on the parity of each
plain word. The MD5 of the plain body is stored at 0x40. In the decoded image,
address in the camera = offset + 0x778FBA00 (TZ8 1.1).
Encoding an unmodified decoded image gives back the official file byte for byte."""
import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from tz8raw_patch import decode, encode, read_input  # noqa: E402


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("decode", "encode"):
        sys.exit(__doc__)
    mode, src, dst = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    data = read_input(src) if mode == "decode" else src.read_bytes()
    out = decode(data) if mode == "decode" else encode(data)
    with dst.open("xb") as f:
        f.write(out)
    print(f"{dst}: {len(out):,} bytes, SHA-256 {hashlib.sha256(out).hexdigest()}")


if __name__ == "__main__":
    main()
