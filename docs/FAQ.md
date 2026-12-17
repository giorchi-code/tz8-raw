# FAQ

**Will it brick my camera?**
It might; no firmware modification is risk-free. On the author's camera more than 20 builds were installed and removed
through the normal update procedure and the official firmware always went back on. The patcher only accepts the exact
official file and only writes the exact tested result.

**Does it work on the ZS5 / TZ10 / TZ7 / another Lumix?**
Only the DMC-TZ8 with firmware 1.1 has been tested. The ZS5 (US) has its own file, probably very close: if you have one
and want to help, open an issue. Other models need their own analysis; the method in [HOW-IT-WORKS.md](HOW-IT-WORKS.md)
should carry over to Lumix models of the same generation.

**Why not just download a ready firmware file?**
It would contain Panasonic's code. The patcher builds it on your computer from Panasonic's own download, and only our
changes (about 4.4 KB) are in this repository.

**Why a `.TZR` and not a DNG or RW2 straight from the camera?**
Writing the raw data as it is in memory keeps the code in the camera small and fast (no conversion, no metadata
handling). The converter does the rest on the computer, where it is easy to fix and improve without touching the
firmware again.

**Why does the screen freeze for a few seconds after each RAW+ photo?**
That is the copy: 14 MB moved by DMA in 855 blocks while the camera develops the JPEG.

**Can I shoot RAW only, without the JPEG?**
Not yet. The JPEG also carries the metadata and white balance the converter uses.

**Can I open a `.TZR` directly in Lightroom / darktable?**
No, convert it first. Developers who want to read it directly: [TZR-FORMAT.md](TZR-FORMAT.md).

**The colours look a bit off.**
The colour matrix is provisional. A RAW+Fine shot of a colour chart in daylight would help a lot.

**Why is the raw wider than the JPEG and the corners darker?**
The camera crops and corrects lens distortion and vignetting in the JPEG; the DNG keeps the sensor image as it is.

**Is this legal?**
Modifying a device you own and sharing your own code is generally fine in many countries, but laws differ; this is not
legal advice. No Panasonic code is distributed here.

**How do I uninstall it?**
Set Quality to Fine or Standard, then install the official `TZ8__V11.bin` the normal way ([INSTALL.md](INSTALL.md)).
