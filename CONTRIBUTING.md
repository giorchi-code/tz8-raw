# Contributing

Thanks for your interest. Useful things, roughly in order of impact:

1. **Test reports.** Open an issue with: camera model and firmware version, what you shot (mode, aspect ratio, ISO,
   exposure, flash, burst...), whether a `.TZR` appeared, and the output of `python3 tools/tzr_tool.py` on it.
   Reports of modes nobody has tested yet (bracketing, iA, scene modes, nearly full card) are especially welcome.
2. **Sample files.** A `.TZR` with its JPEG helps developers; a RAW+Fine shot of a colour chart (X-Rite/Calibrite
   ColorChecker) in daylight would let us replace the provisional colour matrix. Only share pictures you are happy to
   publish (CC0 is ideal).
3. **DMC-ZS5.** The US model has its own update file. Comparing it with the TZ8 file is the first step; please do not
   install anything on a ZS5 before that has been done.
4. **Firmware.** Long exposures (dark frame), burst (10-bit layout), 3:2 and 16:9 layouts, a RAW-only mode. Read
   [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) first. Any change must keep `firmware/build.sh` reproducible and
   needs a new patch file and a new result hash.
5. **Converter.** Lens profile (DNG opcodes or Lensfun), better colour, a native `.TZR` reader in LibRaw or rawspeed.

Pull requests: small and focused, with a description of how you tested. Converter changes must pass `ctest`.

Please never post or attach Panasonic firmware files (official or modified) in issues or pull requests.
