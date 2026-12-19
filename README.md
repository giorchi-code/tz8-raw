# TZ8 RAW

**RAW for the Panasonic Lumix DMC-TZ8 (2010), a camera that only ever shot JPEG.**

A small patch to the camera's own firmware unlocks two hidden quality settings, **RAW+Fine** and
**RAW+Standard**. With either one, every photo is saved twice: the normal JPEG, and next to it a `.TZR` file
with the untouched 12-bit sensor data. A converter for Mac, Windows and Linux turns each `.TZR` into a
standard **DNG** (1.4) with all the metadata of the JPEG, for any raw editor. Tested so far with darktable,
LibRaw, Adobe Camera Raw (Photoshop) and macOS Preview.

![Camera JPEG and the same shot from the raw file](docs/images/jpeg-vs-raw.jpg)

*Same shot. Left: the camera's JPEG, sky burnt out. Right: the raw file of that shot, converted to DNG and
opened in darktable with default settings. The raw frame is also slightly wider: the camera crops and corrects
the lens distortion in the JPEG; the DNG keeps the whole sensor.*

| ![Quality menu of the patched TZ8 with the two new RAW+JPEG options](docs/images/menu-raw.jpg) | ![TZ8 shooting screen with the RAW+JPEG icon at the top right](docs/images/shooting-screen.jpg) |
|:--:|:--:|
| *The Quality menu after the patch: below Fine and Standard, RAW+Fine and RAW+Standard.* | *Ready to shoot, with RAW+JPEG shown at the top right.* |

> **Unofficial and experimental.** Not made, tested or supported by Panasonic. Changing a camera's firmware
> can make it stop working. It has been tested on one camera. You use it at your own risk.
> Read [Safety](#safety) first.

## Status: version 1.0

- **Camera:** Panasonic Lumix **DMC-TZ8** with firmware **1.1** only. The DMC-ZS5 (the American version) has its
  own firmware file and has not been tested. Other models: no.
- **Field test:** 33 RAW+ photos with version 1.0, all with a complete raw file; no freezes, no reboots.
  Before that, more than 20 test builds over three weeks.
- **RAW works in:** 4:3 aspect ratio, single shots, with or without flash, self-timer, macro, the whole zoom range,
  ISO 80 to 1600, exposures shorter than about 1.3 seconds. Before and after video recording.
- **JPEG only (no raw, no problem):** exposures of about 1.3 s and longer (the camera's long-exposure noise
  reduction starts there), burst mode, 3:2 and 16:9.
- **Not tested yet:** bracketing, iA and scene modes, a nearly full card.

All the details: [docs/USER-GUIDE.md](docs/USER-GUIDE.md). Test results: [docs/TEST-REPORT.md](docs/TEST-REPORT.md).

## How to get it

The modified firmware is **not** distributed here. You download the official firmware from Panasonic and the
patcher changes it on your computer. Your file comes out byte-identical to the tested one (it is checked).

1. Download **TZ8_V11.zip** (Mac) or **TZ8_V11.exe** (Windows) from
   [Panasonic's TZ8/ZS5 firmware page](https://av.jpn.support.panasonic.com/support/global/cs/dsc/download/TZ8_ZS5/index.html)
   and extract `TZ8__V11.bin`.
2. Put it in the patcher folder and run the patcher there (Python 3, nothing else to install). It finds the
   file by itself:

       python3 tz8raw_patch.py

3. Install `out/TZ8__V11.bin` like any Panasonic update.

Step by step, with the way back to the official firmware: **[docs/INSTALL.md](docs/INSTALL.md)**.

## Converting the raw files

Download the converter from the [Releases](../../releases) page, or build it from [converter/](converter/).
Drop the `.TZR` files (or the whole `DCIM` folder) on the window and press Convert. Keep each JPEG next to its
`.TZR`: the date, exposure, white balance, GPS and maker notes are taken from it.

Sample shots to try it without the camera (JPEG + `.TZR` + DNG, one ZIP per shot, CC0) are attached to the
[Releases](../../releases) page.

    tz8dng DCIM/                       # command line: every .TZR, a lossless DNG next to each one
    tz8dng --uncompressed DCIM/        # no compression (about twice the size, same pixels)

## What is in this repository

| Folder | What |
|---|---|
| [`patcher/`](patcher/) | `tz8raw_patch.py`: official firmware → TZ8 RAW firmware, with checks at every step. `upd.py`: decode/encode Panasonic UPD files |
| [`converter/`](converter/) | TZ8 Converter: `.TZR` → DNG. C core, Mac app, Windows/Linux app, command line, tests |
| [`firmware/`](firmware/) | Complete source of the patch (MN103/AM33 assembly), linker scripts, `build.sh` that rebuilds the firmware byte for byte |
| [`tools/`](tools/) | `tzr_tool.py`: checks `.TZR` files and decodes them (reference decoder in Python) |
| [`docs/`](docs/) | Install guide, user guide, how it works, `.TZR` format, test report, project history, FAQ |

## Safety

- It installs through the camera's normal update procedure, like an official update.
- On the author's camera more than 20 test builds were installed and removed; the official firmware always
  went back on. Some early test builds froze or restarted the camera (it came back after taking the battery
  out); none caused damage. Version 1.0 has never frozen.
- The patcher refuses any file that is not exactly the official TZ8 firmware 1.1, and refuses to write a result
  that differs from the tested one.
- Use a full battery, and do not switch off or open the card door during the update.
- To go back: set Quality to Fine or Standard, then install the official `TZ8__V11.bin` the same way.
- A modified firmware may void what is left of a 2010 warranty.

## How it works, in short

The TZ8 shares its processor (Venus Engine, MN103 CPU) and most of its firmware with the Lumix FZ45, which
shoots RAW. In the TZ8 the RAW settings are still in the menu, only switched off, but the code that writes raw
files is missing. The sensor data exists for a moment in memory managed by the image hardware, and it is
consumed while the JPEG is developed. The patch copies it with the camera's own DMA engine during that window,
without disturbing the JPEG, and saves it as a `.TZR`. About 4.3 KB of new code in free space of the firmware,
plus six small hooks. Full story: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Help wanted

- **DMC-ZS5 owners:** the US firmware file probably needs only small changes. Not tested at all.
- **Colour:** the colour matrix is provisional. A colour chart shot (RAW+Fine) would help.
- **Lens:** a distortion and vignetting profile for the DNG (opcodes or a Lensfun entry).
- **Long exposures and burst:** finding why the raw is skipped there.
- **Raw software developers:** reading `.TZR` directly; the format is in [docs/TZR-FORMAT.md](docs/TZR-FORMAT.md).

See [CONTRIBUTING.md](CONTRIBUTING.md).

Questions and reports: please use [GitHub Issues](../../issues) or [Discussions](../../discussions), not email.

## Credits

- Developed by Giorgio Chinnici on his own TZ8. Most of the reverse engineering, code and tests were done with
  AI assistants: Anthropic's Claude Opus 5.5 and, on some of the hardest points, OpenAI's ChatGPT Astra 6.3,
  directed by the author, who did all the tests on
  the camera.
- The seed words of the Panasonic firmware obfuscation were published by Siegfried82.
- The full-program decompilation and firmware map published by iampaulc
  ([lumix-tz8-firmware-tools](https://github.com/iampaulc/lumix-tz8-firmware-tools)) were a valuable reference for
  navigating the TZ8 code.
- The 12-bit Panasonic raw compression is decoded with the same rules as dcraw and LibRaw.

## License

Code: [MIT](LICENSE). See [NOTICE.md](NOTICE.md) for trademarks and third-party notices.
This product includes DNG technology under license by Adobe.

Panasonic and LUMIX are trademarks of Panasonic Holdings Corporation. This project is not affiliated with or
endorsed by Panasonic.
