#!/usr/bin/env python3
"""Inspect and decode .TZR raw files written by the TZ8 RAW firmware.

    python3 tzr_tool.py DCIM/100_PANA                 # check every .TZR in a folder
    python3 tzr_tool.py P1000145.TZR --pgm out.pgm    # also export the raw Bayer frame

The check needs only Python 3. Decoding (--pgm, --rows) needs NumPy.
The exported PGM is the full 4016 x 3018 sensor frame, 16-bit, unscaled 12-bit
values (black 143, white 4095), Bayer GBRG; the visible image is the 4000 x 3000
area starting at x=8, y=10. This is a reference implementation of the decoder,
written for clarity; the converter in ../converter does the same in C.
"""
import argparse
import os
import struct
import sys

WIDTH, HEIGHT, FIELD_ROWS, STRIDE = 4016, 3018, 1006, 4640
FIELD = STRIDE * FIELD_ROWS
HEADER = 0x1000
COPY_STATUS = 0xE00


def u32(d, o):
    return struct.unpack_from("<I", d, o)[0]


def info(path):
    """Print a short report; return True if the file looks complete."""
    d = open(path, "rb").read()
    name = os.path.basename(path)
    if len(d) < HEADER or d[:4] != b"TZ8R":
        print(f"{name}: not a .TZR file")
        return False
    fmt, build = u32(d, 4), u32(d, 12)
    folder, number, quality = u32(d, 0x10), u32(d, 0x14), u32(d, 0x18)
    stride, rows, w, h, layout = u32(d, 0x28), u32(d, 0x2C), u32(d, 0x30), u32(d, 0x34), u32(d, 0x3C)
    expected = u32(d, 0x88)
    q = {4: "RAW+Fine", 5: "RAW+Standard"}.get(quality, f"quality {quality}")
    print(f"{name}: P{folder:03d}{number:04d}, {q}, format {fmt}, firmware build {build}, "
          f"{w} x {h}, {rows} rows x {stride} bytes per field, layout {layout:#06x}, {len(d):,} bytes")
    ok = True
    if len(d) < expected:
        print(f"  PROBLEM: file is shorter than expected ({expected:,} bytes): card full or interrupted")
        ok = False
    if (stride, rows, w, h) != (STRIDE, FIELD_ROWS, WIDTH, HEIGHT):
        print("  PROBLEM: unexpected geometry (only the 12-bit 4:3 layout is known)")
        ok = False
    if d[COPY_STATUS:COPY_STATUS + 4] == b"TZ7C":
        transfers, skipped, changed = u32(d, COPY_STATUS + 36), u32(d, COPY_STATUS + 88), u32(d, COPY_STATUS + 104)
        print(f"  copy in camera: {transfers}/855 transfers, {skipped} skipped blocks, {changed} pages changed")
        if transfers != 855 or skipped:
            print("  PROBLEM: incomplete copy, some rows are not valid")
            ok = False
    zero = 0
    for z in range(3):
        for r in range(FIELD_ROWS):
            o = HEADER + z * FIELD + r * STRIDE
            row = d[o:o + STRIDE]
            if len(row) == STRIDE and row.count(0) == STRIDE:
                zero += 1
    if zero:
        print(f"  PROBLEM: {zero} rows are all zero")
        ok = False
    print("  OK" if ok else "  file has problems (the converter repairs or reports them)")
    return ok


def decode_field(raw, n_rows):
    """Decode n_rows of one field (12-bit Panasonic compression, 14 pixels per 16-byte block)."""
    import numpy as np
    blocks = np.frombuffer(raw, np.uint8)[: n_rows * STRIDE].reshape(-1, 16)
    # A block is a 128-bit little-endian integer read from its top bit down.
    bits = np.unpackbits(blocks[:, ::-1], axis=1).astype(np.int64)
    n = len(blocks)
    idx = np.arange(n)
    pos = np.zeros(n, np.int64)          # bits already consumed

    def get(k):
        k = np.broadcast_to(np.asarray(k, np.int64), (n,))
        v = np.zeros(n, np.int64)
        for j in range(int(k.max()) if n else 0):
            take = j < k
            v = np.where(take, (v << 1) | bits[idx, np.minimum(pos + j, 127)], v)
        np.add(pos, k, out=pos)
        return v

    out = np.zeros((n, 14), np.int64)
    pred = np.zeros((2, n), np.int64)
    nonz = np.zeros((2, n), np.int64)
    sh = np.zeros(n, np.int64)
    for i in range(14):
        k = i & 1
        if i % 3 == 2:
            sh = 4 >> (3 - get(2))
        has = nonz[k] != 0
        # branch 1 (previous value of this colour was non-zero): 8-bit difference
        j = get(np.where(has, 8, 0))
        q = pred[k] - (0x80 << sh)
        q = np.where((q < 0) | (sh == 4), q & ((1 << sh) - 1), q) + (j << sh)
        val = np.where(has & (j != 0), q, pred[k])
        # branch 2: 8 bits, then 4 more if non-zero (or near the end of the block)
        va = get(np.where(has, 0, 8))
        more = ~has & ((va != 0) | (i > 11))
        vb = get(np.where(more, 4, 0))
        val = np.where(more, (va << 4) | vb, val)
        nonz[k] = np.where(has, nonz[k], va)
        pred[k] = val
        out[:, i] = val
    pix = np.clip(out, 0, 4095).reshape(n_rows, -1)[:, :WIDTH]
    return pix.astype(np.uint16)


def decode(path):
    import numpy as np
    d = open(path, "rb").read()
    frame = np.zeros((HEIGHT, WIDTH), np.uint16)
    for z in range(3):
        raw = d[HEADER + z * FIELD: HEADER + (z + 1) * FIELD]
        rows = len(raw) // STRIDE
        if rows:
            frame[z::3][:rows] = decode_field(raw, rows)[: (HEIGHT - z + 2) // 3]
    return frame


def write_pgm(frame, path):
    with open(path, "wb") as f:
        f.write(f"P5\n{frame.shape[1]} {frame.shape[0]}\n65535\n".encode())
        f.write(frame.astype(">u2").tobytes())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="+", help=".TZR files or folders")
    ap.add_argument("--pgm", help="export the decoded Bayer frame of one file as 16-bit PGM")
    a = ap.parse_args()
    files = []
    for p in a.paths:
        if os.path.isdir(p):
            for root, _, names in os.walk(p):
                files += [os.path.join(root, n) for n in sorted(names)
                          if n.upper().endswith(".TZR") and not n.startswith("._")]
        else:
            files.append(p)
    if not files:
        sys.exit("no .TZR files found")
    good = sum(info(f) for f in files)
    print(f"\n{good} of {len(files)} files OK")
    if a.pgm:
        if len(files) != 1:
            sys.exit("--pgm works on one file at a time")
        frame = decode(files[0])
        write_pgm(frame, a.pgm)
        v = frame[10:3010, 8:4008]
        print(f"{a.pgm}: {WIDTH} x {HEIGHT}, visible area mean {v.mean():.1f}, min {v.min()}, max {v.max()}")


if __name__ == "__main__":
    main()
