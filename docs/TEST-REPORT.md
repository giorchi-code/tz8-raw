# Test report: TZ8 RAW 1.0

One camera (DMC-TZ8, firmware 1.1), December 2026.

## Summary

- **33 RAW+ photos, 33 complete `.TZR` files**: 855 of 855 DMA transfers, no skipped blocks, no changed pages, no
  invalid rows.
- **No freezes, no restarts.** The "time since power-on" in the Panasonic maker notes grows without a break through
  the whole second session (29 s → 611 s) and resets only after a deliberate power-off.
- **JPEG only, as designed:** exposures of 5-6 s, burst, 3:2 and 16:9.
- One raw file (P1000139) had **shifted columns**, visible in the JPEG too; the converter puts them back.

## Session 1: everyday photos outdoors

17 RAW+ photos (12 RAW+Fine, 5 RAW+Standard), ISO 80-400, 1/40 to 1/500 s, the whole zoom range (4.1-49.2 mm).
All 17 complete.

Highlights: share of the frame with at least one channel at the maximum.

| Photo | JPEG | Raw | | Photo | JPEG | Raw |
|---|---|---|---|---|---|---|
| P1000111 | 25.7 % | 6.2 % | | P1000131 | 10.3 % | 1.6 % |
| P1000113 | 12.5 % | 1.6 % | | P1000133 | 2.8 % | 0.0 % |
| P1000115 | 3.2 % | 2.3 % | | P1000136 | 4.7 % | 2.6 % |
| P1000118 | 0.0 % | 0.0 % | | P1000138 | 10.3 % | 0.9 % |
| P1000120 | 9.0 % | 0.2 % | | P1000139 | 0.2 % | 0.0 % |
| P1000121 | 11.7 % | 10.2 % | | P1000140 | 0.1 % | 0.0 % |
| P1000126 | 10.1 % | 1.2 % | | P1000141 | 1.2 % | 0.1 % |
| P1000128 | 3.7 % | 0.1 % | | P1000142 | 0.3 % | 0.0 % |
| P1000130 | 18.6 % | 3.4 % | | | | |

White balance: the R, G, B levels in the maker notes (tags `0x8004`-`0x8006`) match neutral areas of the raw within
5 % in 15 photos (the other two have too few neutral pixels to judge).

## Session 2: test procedure

| Photo | Test | Settings | `.TZR` |
|---|---|---|---|
| 144 | Fine only | ISO 400, 0.5 s | (none expected) |
| 145, 146 | RAW+Fine | ISO 400, 0.5 and 1/4 s | yes |
| 147, 148 | RAW+Standard | ISO 400, 0.4 and 0.5 s | yes |
| 149, 150 | RAW+Fine, 6 s apart | ISO 400, 0.5 s | yes, both |
| 151, 152 | ISO 1600 | RAW+Fine, RAW+Standard | yes |
| 153 | deleted in the camera | | the `.TZR` was deleted too |
| 154 | lens covered | ISO 80, 1/80 | yes: black measured 142.3 (declared 143), noise 3.8 |
| 155, 156, 157 | long exposure | ISO 80, 6 s | no |
| 158-160 | burst, 3 frames | ISO 400 | no |
| 161 | right after the burst | ISO 400, 0.3 s | yes |
| 162, 163 | 3:2 and 16:9 | | no |
| 164 | self-timer 2 s | | yes |
| 165, 166 | flash | ISO 200, 1/30 | yes |
| 167 | macro | 4.1 mm | yes |
| 168, 170 | videos | | |
| 169 | between the two videos | ISO 80, 5 s | no (long exposure) |
| 171 | after the second video, camera switched off at once | ISO 400, 0.3 s | yes, complete |
| 172 | after switching on again | RAW+Standard, 1/4 s | yes |
| 173, 174 | long exposure | ISO 80, 5 s | no |

Long exposures, checked afterwards on the camera: the long-exposure noise reduction starts at about **1.3 s**, and
from there no raw file is written. The camera's manual has no setting to turn it off.

## Converter

- Pixels identical between uncompressed and lossless DNG, and identical to the previous converter version, in all 16
  files of session 2, read with LibRaw (rawpy) and with rawspeed (darktable).
- The Python reference decoder (`tools/tzr_tool.py`) and the C converter give identical pixels.
- `exiftool -validate`: no errors.
- Automated tests: 24 of 24 (made-up files, a separate lossless-JPEG decoder checks the tiles) and 18 of 18 (shifted
  columns).
- Lossless DNG opened correctly in Apple Preview and in Adobe Photoshop (Camera Raw); lossless is now the default.
- Builds: Linux app and command line run and tested; Mac app and command line built on macOS; Windows app run
  with CrossOver on a Mac, not yet on a Windows PC.

## Not tested yet

Bracketing, iA and scene modes, a card that is almost full, exposures between 0.5 and 1.3 s with the files checked on
the computer, Lightroom and Apple Photos (they use the same raw engines as Camera Raw and Preview).
