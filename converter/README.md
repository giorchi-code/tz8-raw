# TZ8 Converter

Converts to DNG the `.TZR` raw files that the Panasonic Lumix DMC-TZ8 writes next to its JPEG files when it runs the
experimental firmware of the TZ8 RAW project (see `../README.md`). Not affiliated with Panasonic. Contains no part of the camera firmware.

This product includes DNG technology under license by Adobe.

## What it does

- **Pixels:** 4016 × 3018 at 12 bits, nothing lost. Black 143, white 4095. Default crop 4000 × 3000.
- **Compression:** **lossless** (default: DNG lossless JPEG, about half the size; the pixels are the same, bit for bit)
  or none (larger files, for programs that cannot read lossless DNG).
- **Thumbnail:** a 256 × 192 RGB preview made from the raw itself, for the Finder, Explorer, file managers and
  importers. It shows the raw as it is: no distortion correction, like the DNG.
- **Metadata from the JPEG with the same name:** date, orientation, exposure time, aperture, ISO, focal length, program,
  flash, the complete Panasonic maker notes, GPS if present. White balance is the one chosen by the camera. Only the
  entries that describe the JPEG file itself are left out (size, compression, color space).
- **Missing, unreadable or foreign JPEG:** reported as an error, but the DNG is still created, without metadata.
- **Defective sensor pixels** (set to zero by the camera): rebuilt from their neighbours.
- **Shifted columns:** in rare shots one pass of the sensor arrives with its columns out of place (purple cast and a
  fine pattern, in the JPEG too). The values are put back in place, without interpolation, with a warning.

## Use

Window: drop the `.TZR` files or the `DCIM` folder, choose the compression, then "Convert". Keep the JPEG files next to
the `.TZR` files.

    tz8dng DCIM/                         # every .TZR, DNG next to each one
    tz8dng -o DNG/ DCIM/                 # DNG files in another folder
    tz8dng --uncompressed DCIM/          # no compression
    tz8dng --jpeg other.JPG P1000123.TZR

`tz8dng` exits with 0 if everything went fine, 1 if there was at least one error (a missing JPEG included), 2 if the
command was wrong.

## Building

| System | How |
|---|---|
| Mac (11 or later, Apple Silicon and Intel) | double-click `mac/build.command`; needs Apple's command line developer tools |
| Windows, Linux | `cmake -S . -B build && cmake --build build --config Release` (downloads FLTK 1.4.5) |
| GitHub | `../.github/workflows/build.yml` builds and tests everything; a `v…` tag prepares a draft release |

On Linux the X11 headers are needed (the list is in the workflow). Tests: `ctest --test-dir build`. They use made-up
files, no real photos; the lossless tiles are checked with a separate decoder written from the JPEG standard.

The apps are not signed with a certificate: macOS and Windows show a warning the first time.

## Files

- `core/`: the conversion, C99 with no dependencies. Every front end uses it.
- `cli/`: command line. `mac/`: native window (AppKit). `gui/`: window for Windows and Linux (FLTK).
- `test/`: tests.

## Licenses

- This program: MIT, see `../LICENSE`.
- DNG: Adobe grants a royalty-free patent license to read and write DNG files; the notice above is the attribution it asks for.
- FLTK (Windows and Linux window only): LGPL with an exception for static linking.
