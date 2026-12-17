# The `.TZR` file (format 2)

Written by the TZ8 RAW firmware next to each RAW+ JPEG, with the same name: `DCIM/nnn_PANA/Pnnnmmmm.TZR`
(or `Pnnnmmmm.TZR` in the card root if the folder cannot be opened). All numbers are 32-bit little-endian.
Size: 14,007,616 bytes = 4,096-byte header + 3 fields of 4,667,840 bytes.

Reference implementations: `tools/tzr_tool.py` (Python, written for clarity) and `converter/core/tz8core.c` (C).

## Header

| Offset | Content |
|---|---|
| `0x000` | `"TZ8R"` |
| `0x004` | format: 2 |
| `0x008` | header length: `0x1000` |
| `0x00C` | firmware build: 23 for TZ8 RAW 1.0 (older test builds: 19-22) |
| `0x010` | folder number (e.g. 100 for `100_PANA`) |
| `0x014` | file number (e.g. 123 for `P1000123`) |
| `0x018` | quality: 4 = RAW+Fine, 5 = RAW+Standard |
| `0x01C` | flags: bit 0 = three fields, bit 1 = file written to the card root |
| `0x024` | number of data pieces: 3 |
| `0x028` | bytes per row: 4640 |
| `0x02C` | rows per field: 1006 |
| `0x030` | frame width: 4016 |
| `0x034` | frame height: 3018 |
| `0x038` | spacing of the fields in the camera's capture memory: `0x500000` |
| `0x03C` | layout: `0x800C` (12-bit compressed) |
| `0x040` | 3 pieces of 16 bytes: memory address of the copy, length, position in the file, 0 |
| `0x088` | expected file length |
| `0x08C` | copy area (bank 1 offset) and `0x090` its field spacing; `0x098` and `0x0D0` cell number |
| `0x0F8`, `0x0FC` | position and length of extra data at the end (0 in version 1.0) |
| `0x200` | 512 bytes: the sensor unit settings at the time of the shot (`0x74069D00`) |
| `0x400` | 1 KiB: image pipeline parameters (`0x740C3000`); `+0xA8` = `0x310C`, 12-bit compressed |
| `0xE00` | 512 bytes: status of the copy in the camera (below) |
| `0x1000` | data |

### Copy status (`0xE00`)

| Offset | Content |
|---|---|
| `+0` | `"TZ7C"` |
| `+4` | state: 4 = raw copied (the only state that produces a file) |
| `+36` | DMA transfers done: 855 when complete |
| `+72` | retries because the DMA resources were busy |
| `+88` | blocks skipped because their memory page had disappeared (should be 0) |
| `+104` | blocks copied while their physical page had changed (should be 0) |
| `+0x300` | bitmap of skipped blocks (855 bits), `+0x380` bitmap of changed blocks |

Block *t* = 3*k* + *z* is the 16 KiB block *k* of field *z*; it covers bytes `k*16384` to `(k+1)*16384` of that field.
The converter marks the rows touched by skipped blocks as invalid.

## Data

Three fields of **1006 rows × 4640 bytes**, one after the other. Field *z* (0, 1, 2) holds the frame rows
*y* = 3*r* + *z*: the CCD is read out in three interlaced passes. Rebuild the frame by interleaving them.

Each row is **290 blocks of 16 bytes**, **14 pixels per block** (4060 values, the first 4016 are the row).
This is Panasonic's 12-bit raw compression, the same as in RW2 files:

- a block is a 128-bit little-endian integer, read from its most significant bit down;
- the two colours of a row (even and odd x) have separate predictors;
- for pixel *i* (0-13): if *i* mod 3 = 2, read 2 bits *s* and set `shift = 4 >> (3 - s)`;
- if the last non-zero value of this colour was not zero: read 8 bits *j*; if *j* ≠ 0, the value is
  `((pred - (0x80 << shift)) masked to shift bits if negative or if shift = 4) + (j << shift)`, else it repeats `pred`;
- otherwise: read 8 bits *a*; if *a* ≠ 0 or *i* > 11, read 4 more bits *b* and the value is `(a << 4) | b`;
  *a* becomes the new "last non-zero" for this colour.

Values are 0-4095. Black level **143**, white level **4095**. Bayer pattern **GBRG** (row 0: G B G B…,
row 1: R G R G…). Visible area: **4000 × 3000** from x = 8, y = 10.

Isolated zeros are defective pixels flagged by the camera.

## White balance

Not in the `.TZR`. The JPEG's Panasonic maker notes have it: tags `0x8004`, `0x8005`, `0x8006` (red, green, blue
levels). AsShotNeutral = green/red, 1, green/blue. Measured on neutral areas of 15 photos, it matches the raw within
5 %.

## Older formats

Test builds 8-18 wrote format 1 (with a diagnostic log at the end) and, in burst mode, a 10-bit layout `0x800A`
(18 pixels per 16 bytes, 3616-byte rows, black 47). The converter still reads them. Version 1.0 writes only
format 2, 12 bit.
