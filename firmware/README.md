# Firmware source

| File | What |
|---|---|
| `menu.S`, `menu.ld` | first part: RAW+ entries in the Quality menu, quality conversion for the JPEG path |
| `tz8raw.S`, `tz8raw.ld` | second part: RAW block, copy area, the DMA copy in the window, `.TZR` writing, safety checks |
| `make_image.py` | applies both parts to the decoded official image, checking every original byte |
| `build.sh` | assembles, builds the image, encodes it; the result must be identical to the released firmware |

Code: MN103 / AM33-2 assembly for GNU as. Comments are in English; some labels keep their original names (the
project was written in Italian), for example `zone_prepare`, `copy_raw` and `write_files` are the main routines.
The linker scripts give the address of every hook and of the firmware functions that the new code calls.

## Rebuilding

You need GNU binutils for the `mn10300-elf` target. Binutils 2.42 builds in a few minutes on Linux or macOS:

    tar xf binutils-2.42.tar.xz && mkdir build && cd build
    ../binutils-2.42/configure --target=mn10300-elf --prefix=$HOME/mn10300 --disable-nls --disable-werror \
        --disable-gdb --disable-sim --disable-gprofng
    make -j4 all-gas all-ld all-binutils && make install-gas install-ld install-binutils

Then:

    PATH=$HOME/mn10300/bin:$PATH ./build.sh /path/to/official/TZ8__V11.bin

It ends with the SHA-256 of `build/TZ8__V11.bin`; for the unchanged source it is
`d803edec70829ec61754d8649fe3f7ab0b21df009a597a05821865fa6630120c`, the same file the patcher makes.

If you change the source, `make_image.py` warns that the result differs from 1.0: that is expected. Never install a
changed build without testing it in a simulator first; the method is in `../docs/HOW-IT-WORKS.md`.
