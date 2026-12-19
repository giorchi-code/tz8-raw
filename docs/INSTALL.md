# Installing TZ8 RAW

About 15 minutes. You need the camera, a full battery, an SD card you can erase, and a computer with
Python 3. Linux usually has it. On a Mac, the first time you type `python3` macOS offers to install it (the
"Command Line Tools"), or get it from python.org. On Windows install it from python.org, ticking "Add to PATH".

> Unofficial firmware, tested on one camera. If something goes wrong you may not be able to repair the camera.
> Do not switch the camera off and do not open the card door during an update.

## 1. Check the camera

- The model must be **DMC-TZ8** (written under the camera). The ZS5 is not supported yet.
- Firmware version: switch to playback, MENU/SET, SETUP menu, **VERSION DISP.** If it shows 1.0, install the
  official 1.1 first (same procedure as step 4, with the unmodified file): the patch was only tested on top of 1.1.

## 2. Get the official firmware

From [Panasonic's DMC-TZ8/ZS5 firmware page](https://av.jpn.support.panasonic.com/support/global/cs/dsc/download/TZ8_ZS5/index.html),
accept the license and download the **DMC-TZ8** file (not ZS5):

- Mac: `TZ8_V11.zip`, 16,060,028 bytes. You can give the ZIP itself to the patcher.
- Windows: `TZ8_V11.exe`, 16,139,792 bytes. Run it once: it extracts `TZ8__V11.bin`.

`TZ8__V11.bin` is 16,057,856 bytes, SHA-256
`ff2b9617c40f4b11ba41a02a59dd6ca632c772c23f6fb3a71d298956865c372e`. The patcher checks this for you.

## 3. Patch it

1. Put the Panasonic file (`TZ8_V11.zip` or `TZ8__V11.bin`) in the patcher folder, next to `tz8raw_patch.py`.
2. Open a terminal in that folder (Mac: right-click the folder, Services, "New Terminal at Folder";
   Windows: right-click the folder, "Open in Terminal").
3. Run:

       python3 tz8raw_patch.py        # Mac and Linux
       py tz8raw_patch.py             # Windows

The patcher finds the official file by itself. If the file is somewhere else, type the command, a space, then
drag the file into the terminal window and press Enter.

It takes a few seconds and ends with:

    Done: out/TZ8__V11.bin
      SHA-256 d803edec70829ec61754d8649fe3f7ab0b21df009a597a05821865fa6630120c

If it prints anything else, stop: nothing has been written.

## 4. Install it

1. Format the card **in the camera** (SETUP menu, FORMAT).
2. Copy `out/TZ8__V11.bin` to the **root** of the card, nothing else. On a Mac, copy it and then, in Terminal,
   run `dot_clean -m "/Volumes/NO NAME"` (use your card's name): it removes the hidden `._` files macOS adds.
3. Put the card in the camera, battery fully charged.
4. Switch the camera on in **playback**. It offers the update: confirm with MENU/SET.
5. Wait without touching anything until the camera restarts by itself.
6. Delete the file from the card (or format it again in the camera).

The version shown in VERSION DISP. stays **1.1**: that is normal, the patch does not change the visible number.

## 5. First RAW photo

1. Recording mode, aspect ratio **4:3**.
2. REC menu, **QUALITY**: choose **RAW+Fine** or **RAW+Standard** (the two new entries). The JPEG is Fine or
   Standard accordingly; the raw file is the same.
3. Take a photo. The screen freezes for 3-4 seconds while the raw data is copied: wait until the access lamp is off.
4. On the card, next to `P1000123.JPG` you will find `P1000123.TZR` (14,007,616 bytes).

Check the files on the computer with `python3 tools/tzr_tool.py DCIM/` and convert them with TZ8 Converter.

## Going back to the official firmware

1. Set QUALITY back to **Fine** or **Standard** first (the official firmware keeps the setting but cannot use it).
2. Install the official `TZ8__V11.bin` exactly as in step 4. The camera accepts it because it differs from the
   installed one.
3. SETUP menu, RESET, and check QUALITY again.

## If something goes wrong

- **The camera does not offer the update:** the file must be in the root of the card, named exactly
  `TZ8__V11.bin` (two underscores), and alone. On a Mac remove the `._` files. Turn the camera on in playback.
- **The camera freezes after a photo:** take the battery out, put it back, switch on. Then please open an issue
  with the photo number, the settings and what you did just before.
- **No `.TZR` for a photo:** see [USER-GUIDE.md](USER-GUIDE.md#when-there-is-no-raw-file): several modes save only
  the JPEG by design.
