#!/usr/bin/env python3
"""TZ8 RAW firmware patcher.

Builds the TZ8 RAW firmware for the Panasonic Lumix DMC-TZ8 from the official
Panasonic firmware update 1.1 (TZ8__V11.bin). The official file is never
included in this project: you download it from Panasonic yourself.

    python3 tz8raw_patch.py                         # finds the Panasonic file by itself
    python3 tz8raw_patch.py TZ8__V11.bin            # or name it (the ZIP works too)
    python3 tz8raw_patch.py --verify-only TZ8__V11.bin

What it does, step by step:
  1. checks the SHA-256 of the official file (refuses anything else);
  2. decodes it (same method as the camera, using the publicly documented
     Panasonic seeds) and checks the MD5 stored in its header;
  3. checks the SHA-256 of the decoded image;
  4. applies the changes listed in patch-v1.0.json, checking that each
     changed area is exactly where it is expected;
  5. encodes it again and checks the SHA-256 of the result against the
     published one, so you get exactly the file that was tested.

Requires only Python 3.8 or newer, no extra packages. Works offline.
"""
import argparse
import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path

import random
from array import array
if array("I").itemsize != 4:
    sys.exit("Unsupported Python build (array item size).")

# Seed words of the Panasonic UPD obfuscation, published by Siegfried82 for the
# TZ10 firmware 1.22; the TZ8 uses the same ones.
SEED = [0xEFF89E0C, 0x4F11CDE6, 0x3E1E441F, 0x85C23567]
HERE = Path(__file__).resolve().parent


def popcount_parity(x):
    return bin(x).count("1") & 1


def check_layout(data):
    start, size = struct.unpack_from("<II", data, 0x38)
    if data[:4] != b"UPD\0" or start != 512 or len(data) != size + start or size % 4:
        raise ValueError("this is not a Panasonic UPD firmware file")
    return start


def keystream(n_words):
    # Mersenne Twister seeded with the four words (init_by_array), 32-bit outputs.
    # Python's random module uses exactly this generator, so no extra package is needed.
    r = random.Random(sum(w << (32 * i) for i, w in enumerate(SEED)))
    return [r.getrandbits(32) for _ in range(2 * n_words)]


def to_words(b):
    a = array("I", b)
    if sys.byteorder != "little":
        a.byteswap()
    return a.tolist()


def from_words(w):
    a = array("I", w)
    if sys.byteorder != "little":
        a.byteswap()
    return a.tobytes()


def decode(data):
    start = check_layout(data)
    words = to_words(data[start:])
    stream = keystream(len(words))
    out, index = [], 0
    for w in words:
        p = w ^ stream[index]
        out.append(p)
        index += 1 + popcount_parity(p)
    body = from_words(out)
    if hashlib.md5(body).digest() != data[0x40:0x50]:
        raise ValueError("decoded body does not match the MD5 in the header")
    return data[:start] + body


def encode(image):
    start = check_layout(image)
    header = bytearray(image[:start])
    body = image[start:]
    header[0x40:0x50] = hashlib.md5(body).digest()
    words = to_words(body)
    stream = keystream(len(words))
    out, index = [], 0
    for w in words:
        out.append(w ^ stream[index])
        index += 1 + popcount_parity(w)
    return bytes(header) + from_words(out)


def sha(b):
    return hashlib.sha256(b).hexdigest()


HELP_FIND = (
    "Put the file downloaded from Panasonic (TZ8_V11.zip, or TZ8__V11.bin) in the same folder as\n"
    "this script and run it again. Or type the command again followed by a space, drag the file\n"
    "into this window, and press Enter.")


def read_input(path):
    if not path.is_file():
        sys.exit(f"File not found: {path}\n\n{HELP_FIND}")
    data = path.read_bytes()
    if data[:2] == b"PK":
        with zipfile.ZipFile(path) as z:
            names = [n for n in z.namelist() if n.upper().endswith("TZ8__V11.BIN")]
            if len(names) != 1:
                raise ValueError("the ZIP does not contain exactly one TZ8__V11.bin")
            data = z.read(names[0])
    return data


def find_official(official_sha):
    """Look for the official file in this script's folder and in the current folder."""
    folders = []
    for f in (Path.cwd(), HERE):
        if f.resolve() not in folders:
            folders.append(f.resolve())
    found = []
    for folder in folders:
        for f in sorted(folder.iterdir()):
            if not f.is_file() or f.suffix.lower() not in (".bin", ".zip"):
                continue
            if f.stat().st_size > 64_000_000:
                continue
            try:
                data = read_input(f)
            except (ValueError, OSError, zipfile.BadZipFile):
                continue
            if sha(data) == official_sha:
                found.append(f)
    if not found:
        sys.exit("The official Panasonic firmware was not found.\n\n" + HELP_FIND)
    print(f"Found the official firmware: {found[0].name}")
    return found[0]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("official", type=Path, nargs="?",
                    help="official TZ8__V11.bin or the Panasonic ZIP (if omitted, it is searched for)")
    ap.add_argument("-o", "--output", type=Path, default=Path("out") / "TZ8__V11.bin")
    ap.add_argument("--patch", type=Path, default=HERE / "patch-v1.0.json")
    ap.add_argument("--verify-only", action="store_true", help="only check the input file")
    ap.add_argument("--keep-decoded", action="store_true", help="also save the decoded images (.dec), for study")
    a = ap.parse_args()

    p = json.loads(a.patch.read_text())
    if a.official is None:
        a.official = find_official(p["official_sha256"])
    try:
        data = read_input(a.official)
    except (ValueError, zipfile.BadZipFile) as e:
        sys.exit(f"Cannot read {a.official}: {e}\n\n{HELP_FIND}")
    print(f"Input: {a.official} ({len(data):,} bytes)")
    if sha(data) == p["result_sha256"]:
        sys.exit("This file is already the patched TZ8 RAW firmware. Start from the official Panasonic file.")
    if sha(data) != p["official_sha256"]:
        sys.exit("Wrong input file: the SHA-256 does not match the official TZ8 firmware 1.1.\n"
                 f"  expected {p['official_sha256']}\n  got      {sha(data)}")
    print("  official Panasonic TZ8 firmware 1.1: OK")
    if a.verify_only:
        return

    print("Decoding (a few seconds)...")
    dec = bytearray(decode(data))
    if sha(dec) != p["official_decoded_sha256"]:
        sys.exit("Decoded image differs from the expected one. Nothing written.")
    original_dec = bytes(dec)

    for r in p["regions"]:
        off, new = r["offset"], bytes.fromhex(r["new"])
        old = dec[off:off + len(new)]
        if hashlib.sha256(old).hexdigest()[:16] != r["old_sha256_16"]:
            sys.exit(f"Unexpected original bytes at {off:#x} ({r['what']}). Nothing written.")
        dec[off:off + len(new)] = new
    if sha(dec) != p["patched_decoded_sha256"]:
        sys.exit("Patched image differs from the expected one. Nothing written.")
    print(f"  {len(p['regions'])} regions patched, {sum(x != y for x, y in zip(dec, original_dec)):,} bytes changed")

    print("Encoding...")
    out = encode(bytes(dec))
    if sha(out) != p["result_sha256"]:
        sys.exit("The result does not match the published SHA-256. Nothing written.")
    back = decode(out)  # header MD5 (0x40-0x4F) is recomputed by encode()
    if back[0x50:] != bytes(dec[0x50:]) or back[:0x40] != bytes(dec[:0x40]):
        sys.exit("Round-trip check failed. Nothing written.")

    a.output.parent.mkdir(parents=True, exist_ok=True)
    if a.output.exists():
        sys.exit(f"{a.output} already exists (from an earlier run): delete it or move it, then run again.")
    a.output.write_bytes(out)
    if a.keep_decoded:
        a.output.with_name("TZ8-official.dec").write_bytes(original_dec)
        a.output.with_name("TZ8-raw.dec").write_bytes(bytes(dec))
    print(f"\nDone: {a.output}")
    print(f"  SHA-256 {sha(out)}")
    print(f"  TZ8 RAW firmware {p['version']}. Copy it to the root of a card formatted in the camera,")
    print("  then update as described in INSTALL.md.")


if __name__ == "__main__":
    main()
