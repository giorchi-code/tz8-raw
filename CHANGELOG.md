# Changelog

## Patcher update (19 December 2026)

- The patcher finds the official Panasonic file in its folder by itself: just run `python3 tz8raw_patch.py`.
- Clear messages instead of a Python error when the file is missing or unreadable.
- The firmware it writes is unchanged (same SHA-256).

## 1.0 (16 December 2026)

First public version.

- Firmware: RAW+Fine and RAW+Standard on the DMC-TZ8 1.1; `.TZR` with the full 12-bit frame next to each JPEG.
  Raw in 4:3 single shots up to about 1.3 s exposure.
- Patcher: builds the firmware from Panasonic's official file, checks every step. No dependencies.
- Converter 2.1: DNG with JPEG metadata, lossless compression (default), raw-based thumbnail, defective pixel and
  shifted-column repair. Mac, Windows, Linux.
- Tools: `tzr_tool.py` checker and reference decoder.
