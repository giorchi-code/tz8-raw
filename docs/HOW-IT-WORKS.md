# How it works

The Lumix DMC-TZ8 (2010) and the Lumix FZ45 use the same processor, a Panasonic Venus Engine with an MN103
(AM33-2) CPU, and very similar firmware. The FZ45 shoots RAW. This document explains how the TZ8 was made to do
the same, what was learned on the way, and what the patch changes.

Addresses: in the decoded firmware image, **camera address = file offset + `0x778FBA00`**. The program runs from
SDRAM between `0x77900000` and `0x77D80000`.

## 1. The firmware file

`TZ8__V11.bin` is a Panasonic "UPD" file: a 512-byte plain header, then the program XOR-ed with a Mersenne Twister
stream seeded with four published words (the same as the TZ10 1.22 firmware). After each 32-bit word the stream
advances by 1 or 2 positions, depending on the parity of the plain word. The MD5 of the plain body is stored at
`0x40`. `patcher/upd.py` decodes and re-encodes it; re-encoding the unmodified image gives back the official file
byte for byte.

The camera offers an update when the file's **comparison version** (header `+0x1C`, compared with `0x77900802`) or
its **timestamp** (`+0x24`, compared with `0x7790080C`) differ from the installed ones: there is no "newer" check.
TZ8 RAW sets comparison version `0x0127` and its own timestamp, so it is accepted on top of 1.1, and the official
file is accepted again afterwards. The version shown to the user stays "1.1".

Tools used: Ghidra with an MN103 processor module, GNU binutils 2.42 for `mn10300-elf` (assembler, linker,
disassembler: `objdump -D -b binary -m am33-2 --adjust-vma=0x778FBA00`), and the MN103 simulator of GDB 15, patched
to fault on misaligned accesses like the real CPU.

## 2. RAW is hidden, not missing

Comparing the two firmwares:

- the quality setting lives at `0x74090BE2`; its values include 3 = RAW, **4 = RAW+Fine**, **5 = RAW+Standard**;
- the Quality menu still contains the three RAW entries, disabled by status bytes; the RAW+JPEG icon is still drawn;
- `isRaw`, the quality conversion on the capture side, and bit `0x20` of the shot context (+48) are present;
- missing: the FZ45 actions that prepare and write the RW2 file, the RW2 writer itself, and the "RAW only" program.

Enabling the menu alone is not safe: the shot allocation then reads a "RAW block" at context+256 that nobody
creates. So the patch (first part, `firmware/menu.S`):

- enables RAW+Fine and RAW+Standard in the menu (two status bytes);
- converts the quality back to Fine or Standard where the user interface composes the shot message and the settings
  snapshot, so the original shooting path still sees a JPEG quality;
- makes the capture-side `isRaw` return 0.

Second part (`firmware/tz8raw.S`, hooks 3 and 4): in the "receiver" of the shot message, a RAW+ shot raises bit
`0x20` and gets a RAW block from a ring of four, filled the way the FZ45 does it. This base was stable in every mode,
burst and 16:9 included, before any raw data was touched.

## 3. Where the raw data is

The memory controller at `0x9C00F000` is a page-based MMU: **128 physical pages of 512 KiB = 64 MiB**, mapped into 16
tables ("banks") of 128 logical pages. An entry is bit `0x100` (present) + the physical page number. A missing page
reads as zero, without any error. Table 1 is the CPU's own memory (views `0x74000000` cached and `0xB4000000`
uncached).

The sensor writes the frame into a **capture bank** (tables 4, 5, 6 or 9 in rotation) that the CPU cannot see
directly. These tables are not filled by software: the controller or the image engine adds pages on first write and
removes them by itself while the image is developed.

The CCD is read in **three interlaced passes**; the first, second and third pass ("field") land at 0, 5 and 10 MiB
of the capture bank:
1006 rows of 4,640 bytes, 12-bit Panasonic compression (the same as RW2).

## 4. What did not work

| Builds | Idea | Result |
|---|---|---|
| 3 | dump the capture buffer or all memory to the card | the raw is in a bank the CPU cannot read |
| 4-8 | make the sensor write into bank 1 (CPU memory) and save it | **raw OK, clean 12-bit**, but the JPEG was garbage: development still read the hidden bank |
| 9, 11 | read the raw at the end of the shot (CPU window, then DMA) | zeros: by then development has already consumed it |
| 10, 13, 14 | move the development source to bank 1 too | the camera froze a second after the shot (battery out to recover) |

Rule learned: **never move the source of the development.** It is designed for a table managed by the hardware,
which gives pages back as they are consumed.

## 5. The window

Diagnostic builds 15 and 16 logged every page operation and every configuration of the sensor unit (a hook at
`0x77934D85`, the function that programs it). They found a moment when the whole raw frame exists and nothing has
used it yet: **the first live-view configuration after the two configurations of the third field**. At that point the capture
table has exactly **27 pages** (three fields of 9), the development work tables are empty, and there are plenty of
free pages. In the next 5-6 live-view frames, development consumes the raw.

## 6. The copy

The TZ8 has the same memory-to-memory DMA engine as the FZ45 (regions 1-8, channels 0-5). The patch uses channel 2,
regions 3 → 2, through the firmware's own driver functions.

- **Phase A** (after the shot buffer is allocated, hook at `0x779F2B41`): 27 pages (13.5 MiB) are allocated in bank 1
  at 17 MiB with the firmware's page functions, if nothing else is using that area.
- **At the window** (from the sensor-unit hook): checks the live-view bank and step, the phase, the cell, the 27
  pages present and the work tables empty. Then it copies the three fields in **855 blocks of 16 KiB**. Before each
  block it reads the page entry again: a missing page is skipped and recorded, a changed one is copied and recorded.
  The first and second fields are copied interleaved, the third one last (see below). Takes about 3-4 seconds; the live view waits.
- **Phase C** (hook at `0x77B0C7C6`, before the release): checks that the layout is the known 12-bit 4:3 one.
- **File** (hook in the file worker, `0x779FD60F`): if the copy belongs to this shot, writes the `.TZR` (header +
  three fields) with the firmware's own file functions, before the JPEG, then frees the 27 pages.

Two problems found on the way:

- **Build 17** restarted the camera at the first RAW+ shot. The firmware's error memory (readable in Panasonic's
  service mode) said `30000004`: NMI reset, system error (invalid access). Cause: two address tables placed at odd
  addresses and read as 32-bit words. Reproduced in the simulator once it faulted on misaligned accesses; build 18
  (one row) and 19 (the whole frame) worked.
- **Builds 19-20:** five rows at the start of the third field were stale data. The copy read them while the sensor's last
  pass could still be writing them (a race). **Build 22** copies the third field last, about 2 seconds later: the rows were
  clean from then on.

**Version 1.0** is build 22 without diagnostics (6 hooks instead of 11, 4.3 KB of code instead of 6.5 KB) and with
three extra checks: the zone of a shot still being saved is never reused; the `.TZR` is written only if the copy
belongs to this shot; only the known 12-bit layout is saved.

## 7. The patch

| Offset | Address | What |
|---|---|---|
| `0x0AB3B9`, `0x0AA7B2` | `0x779A6DB9`, `0x779A61B2` | quality converted for the shot message and the settings snapshot |
| `0x2286CD`, `0x2286EB` | | capture-side `isRaw` and quality conversion |
| `0x305D16`, `0x305D1E` | | Quality menu entries enabled |
| `0x20F405` | `0x77B0AE05` | receiver: RAW+JPEG signal instead of `isRaw` |
| `0x20F7A0` | `0x77B0B1A0` | receiver: RAW block, data for the file |
| `0x0F7141` | `0x779F2B41` | phase A: reserve the copy area |
| `0x039385` | `0x77934D85` | sensor unit setup: watch for the window, run the copy |
| `0x210DC6` | `0x77B0C7C6` | phase C: layout check |
| `0x101C0F` | `0x779FD60F` | file worker: write the `.TZR` before the JPEG |
| `0x2111FC`, `0x21099E` | | two small changes in shot bookkeeping and JPEG buffer pool |
| `0x315800` | `0x77C11200` | new code in free ROM (about 796 KB free from there) |
| headers | | comparison version and timestamp |

## 8. How it was tested

There is one TZ8, so every build was tested before it went near the camera:

- **Simulator:** the real firmware code runs in the MN103 simulator with models of the page controller, DMA, file
  functions and sensor unit; for version 1.0, 11,473 checks (pages disappearing or changing during the copy, failed
  writes, a folder that cannot be opened, wrong layouts, zones still in use, and so on).
- **Mutation testing:** 198 deliberately wrong variants of the code; the tests must catch every one (198 of 198).
- **Update file:** 110 checks that the encoded file decodes back, that the camera would accept it, and that the
  official firmware and every earlier build can be installed over it and back.
- **Camera:** each build had a written test procedure. One new idea per build.

The test harness lives in the author's project files; ask if you want it.

## 9. Open questions

- **Long exposures** (from about 1.3 s): the long-exposure noise reduction adds a dark frame; the raw is not saved.
  The exact reason is not known yet.
- **Burst:** the sensor can switch to a 10-bit layout (18 pixels per 16 bytes), seen in early builds.
- **3:2 and 16:9** use other layouts, not mapped yet.
- **A "RAW only" mode** (no JPEG) would need the missing FZ45 program.
- **Shifted columns:** in one raw file out of about 50, one pass arrived with its columns shifted by one third of a row,
  in the JPEG too. Origin unknown (sensor readout?); the converter undoes it.
