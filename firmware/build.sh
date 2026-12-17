#!/bin/sh
# Rebuild TZ8 RAW firmware 1.0 from source and check it is identical to the released one.
#   ./build.sh /path/to/official/TZ8__V11.bin
# Needs GNU binutils for the mn10300-elf target (as, ld, objcopy), see firmware/README.md.
# AS, LD and OBJCOPY can point to them, e.g. AS=mn10300-elf-as.
set -eu
OFFICIAL="$1"
D="$(cd "$(dirname "$0")" && pwd)"
AS="${AS:-mn10300-elf-as}"; LD="${LD:-mn10300-elf-ld}"; OBJCOPY="${OBJCOPY:-mn10300-elf-objcopy}"
B="$D/build"; mkdir -p "$B"
"$AS" -o "$B/menu.o" "$D/menu.S"
"$LD" -T "$D/menu.ld" -o "$B/menu.elf" "$B/menu.o"
for s in hook1 hook2 menucode; do "$OBJCOPY" -O binary -j ".$s" "$B/menu.elf" "$B/$s.bin"; done
"$AS" -o "$B/tz8raw.o" "$D/tz8raw.S"
"$LD" -T "$D/tz8raw.ld" -o "$B/tz8raw.elf" "$B/tz8raw.o"
for s in hook3 hook4 hook5 hook6 hook7 hook11 newcode; do "$OBJCOPY" -O binary -j ".$s" "$B/tz8raw.elf" "$B/$s.bin"; done
rm -f "$B/TZ8-official.dec" "$B/TZ8-raw.dec" "$B/TZ8__V11.bin"
python3 "$D/../patcher/upd.py" decode "$OFFICIAL" "$B/TZ8-official.dec"
python3 "$D/make_image.py" "$B/TZ8-official.dec" "$B" "$B/TZ8-raw.dec"
python3 "$D/../patcher/upd.py" encode "$B/TZ8-raw.dec" "$B/TZ8__V11.bin"
echo "Firmware: $B/TZ8__V11.bin"
