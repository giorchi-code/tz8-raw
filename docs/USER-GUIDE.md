# User guide

## Shooting

Choose **RAW+Fine** or **RAW+Standard** in the QUALITY menu. Everything else works as usual; the JPEG is the
same as with Fine or Standard.

After each RAW+ photo:

- the screen stops for **3-4 seconds** while the raw data is copied, then the camera saves two files:
  `Pnnnmmmm.TZR` (raw, 14,007,616 bytes, written first) and `Pnnnmmmm.JPG`;
- if you take the next photo before the previous one has been saved, the new one may come out as **JPEG only**.
  This is on purpose: the raw area of the previous shot is never overwritten while it is still needed.

The remaining-shots counter does not know about the raw files: each RAW+ photo takes about 14 MB more than it shows.

### When there is no raw file

The camera always saves the JPEG. It skips the `.TZR`, by design, when:

| Situation | Why |
|---|---|
| Exposure of about **1.3 s or longer** | the camera's long-exposure noise reduction takes a second, dark frame; the raw copy does not run in that sequence. There is no menu setting to turn the noise reduction off |
| **Burst** mode | the shots follow each other too fast, and the sensor may use a different (10-bit) readout that the patch does not handle |
| **3:2** and **16:9** aspect ratios | different sensor layout; only 4:3 (4016 × 3018) is supported |
| A second RAW+ shot taken too quickly | the previous one is still being saved |

None of these freezes the camera. Not tested yet: bracketing, iA, scene modes, a card that is almost full
(the `.TZR` is written before the JPEG, so on a full card the JPEG might be the one missing).

### Deleting

Deleting a photo in the camera also deleted its `.TZR` in our test (same file number, as the DCF standard does
for RAW files). It has been seen once; do not rely on it for privacy.

### Videos

Video works normally. RAW+ photos before and after a video were complete.

## Converting

**TZ8 Converter** (Mac app, Windows and Linux app, `tz8dng` command line) turns `.TZR` into DNG. Keep the JPEG
with the same name next to the `.TZR`.

What ends up in the DNG:

- the full sensor frame, **4016 × 3018** at 12 bits, nothing lost; default crop 4000 × 3000 (the JPEG size);
  black level 143, white level 4095;
- from the JPEG: date and time, orientation, exposure, aperture, ISO, focal length, flash, mode, GPS, the complete
  Panasonic maker notes, and the white balance the camera chose;
- a 256 × 192 preview made from the raw itself;
- **compression**: **Lossless** (default, about half the size, same pixels bit for bit) or None (for programs that
  cannot read lossless DNG).

If the JPEG is missing, the DNG is still made, without metadata and with a fixed white balance, and the converter
reports an error so you notice.

Repairs, always reported:

- **defective pixels** that the camera sets to zero are rebuilt from their neighbours;
- **shifted columns**: seen once in about 50 raw files, one of the three sensor passes arrived with its columns out of
  place (a purple cast and a fine pattern, in the JPEG too). The converter puts the values back where they belong,
  without interpolating.

`--no-repair` turns both off.

## Editing

- **Highlights:** the raw keeps much more than the JPEG. In our test photos, the share of the frame with at least one
  channel at maximum was, for example, 25.7 % in the JPEG and 6.2 % in the raw (P1000111), 18.6 % and 3.4 %
  (P1000130).
- **Lens:** the DNG has no lens correction. At the wide end there is visible barrel distortion and some vignetting,
  which the camera removes from the JPEG. Use your editor's manual distortion and vignetting sliders.
- **Colour:** the colour matrix is provisional (average error ΔE 3.3 in the first calibration). The camera's white
  balance is used. Colours are close but not perfect yet.
- **Noise:** it is a small 2010 CCD sensor: expect noise above ISO 400. The raw file has no noise reduction at all,
  so a modern raw denoiser has more to work with than the JPEG.

## Checking the files

    python3 tools/tzr_tool.py DCIM/

lists every `.TZR` with its settings and checks that the copy in the camera was complete (855 of 855 transfers, no
skipped blocks) and that no row is empty. `--pgm out.pgm` exports the undeveloped sensor frame.
