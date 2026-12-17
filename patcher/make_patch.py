#!/usr/bin/env python3
"""Developer tool: create patch-v1.0.json from the official firmware and the decoded TZ8 RAW image.

    python3 make_patch.py official/TZ8__V11.bin build/TZ8-raw.dec [patch-v1.0.json]

The image comes from firmware/build.sh. Only the changed byte ranges are stored,
plus a short hash of the original bytes they replace (no Panasonic code)."""
import hashlib, json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from tz8raw_patch import decode, encode, read_input, sha

# Known changes, by offset in the decoded image (offset + 0x778FBA00 = address in the camera).
WHAT = {
    0x001C: "update header: comparison version and timestamp (so the camera offers the file)",
    0x0210: "inner header: comparison version and timestamp",
    0x4E02: "program header: comparison version and timestamp (displayed version stays 1.1)",
    0x039385: "hook: sensor-unit setup (start of the raw copy window)",
    0x0AA7B3: "hook: settings snapshot uses the converted quality",
    0x0AB3BA: "hook: shot message uses the converted quality",
    0x0F7142: "hook: phase A, after the shot buffer is allocated",
    0x101C0F: "hook: file worker writes the .TZR before the JPEG",
    0x20F405: "hook: receiver, RAW+JPEG signal instead of isRaw",
    0x20F7A0: "hook: receiver, RAW block and data for the download",
    0x21099E: "JPEG preparation: normal buffer pool instead of pool 4",
    0x210DC6: "hook: phase C, layout check before release",
    0x2111FC: "action 0x101F: counter also rises with bit 0x20",
    0x2286CD: "capture-side isRaw always returns 0",
    0x2286EB: "capture-side quality conversion: 3 -> 0 instead of 6",
    0x305D16: "Quality menu: RAW+Fine and RAW+Standard selectable",
    0x315800: "new code in free ROM (0x77C11200)",
}

def describe(off):
    return WHAT.get(off, f"change at {off + 0x778FBA00:#010x}")


def main():
    off_bin, mod_dec = Path(sys.argv[1]), Path(sys.argv[2])
    dst = Path(sys.argv[3]) if len(sys.argv) > 3 else Path("patch-v1.0.json")
    data = read_input(off_bin)
    a = decode(data)
    b = mod_dec.read_bytes()
    assert len(a) == len(b)
    regions, i, GAP = [], 0, 8
    while i < len(a):
        if a[i] == b[i]:
            i += 1; continue
        j = i
        while j < len(a):
            k = j
            while k < len(a) and a[k] != b[k]:
                k += 1
            if k - j and all(a[m] == b[m] for m in range(k, min(k + GAP, len(a)))):
                j = k; break
            j = k + 1 if k < len(a) else k
            if k >= len(a): break
        regions.append({"offset": i, "what": describe(i), "new": b[i:j].hex(),
                        "old_sha256_16": hashlib.sha256(a[i:j]).hexdigest()[:16]})
        i = j
    res = encode(b)
    p = {"format": 1, "version": "1.0", "camera": "Panasonic Lumix DMC-TZ8, firmware 1.1",
         "official_sha256": sha(data), "official_decoded_sha256": sha(a),
         "patched_decoded_sha256": sha(b), "result_sha256": sha(res), "regions": regions}
    dst.write_text(json.dumps(p, indent=1) + "\n")
    print(f"{dst}: {len(regions)} regions, {sum(len(r['new']) // 2 for r in regions)} bytes; result {sha(res)}")

if __name__ == "__main__":
    main()
