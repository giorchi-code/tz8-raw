# Patcher

    python3 tz8raw_patch.py                     # finds TZ8__V11.bin or the Panasonic ZIP in this folder
    python3 tz8raw_patch.py TZ8__V11.bin        # or name the file
    python3 tz8raw_patch.py --verify-only TZ8__V11.bin

Python 3.8 or newer, standard library only. Writes `out/TZ8__V11.bin` and stops, writing nothing, if any check fails:

| Check | Value |
|---|---|
| official file | SHA-256 `ff2b9617c40f4b11ba41a02a59dd6ca632c772c23f6fb3a71d298956865c372e` |
| decoded official image | SHA-256 `8633fb28d15c1b3e05aebb6c65a8890a2f7e14ded5705fd5a33731291d5838e8` |
| each of the 17 changed regions | original bytes match (short hash) |
| decoded TZ8 RAW image | SHA-256 `d639614a9add35d93da0a0bb8423e18bac68f96c64c70baefc1432a8b78ac523` |
| result | SHA-256 `d803edec70829ec61754d8649fe3f7ab0b21df009a597a05821865fa6630120c`, decodes back to the same image |

Files:

- `tz8raw_patch.py`: the patcher.
- `patch-v1.0.json`: the 17 changed regions (4,442 bytes), with what each one is. No Panasonic code.
- `upd.py`: decode a Panasonic UPD file to a readable image, or encode it back (for study and development).
- `make_patch.py`: regenerates `patch-v1.0.json` from the official file and an image built by `../firmware/build.sh`.
