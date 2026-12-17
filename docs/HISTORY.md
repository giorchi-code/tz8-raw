# Project history

From the first look at the firmware (late November 2026) to version 1.0 (16 December 2026). Every build was tested in
a simulator before being installed on the only camera available, with one new idea at a time.

| Build | What it tried | On the camera |
|---|---|---|
| 1, 1b | RAW+Fine and RAW+Standard in the menu; the shooting path still gets Fine/Standard | accepted, RAW+JPEG icon, normal JPEG |
| 2 | RAW+ shots raise bit `0x20` and get a RAW block, like the FZ45 | stable in every mode, burst and 16:9 included |
| 3 | write the capture buffer or the whole memory to the card | no raw: it sits in a bank the CPU cannot read |
| 4 | sensor writes into bank 1, saved as `TZ8RAW.BIN` | **first raw data** (10-bit), JPEG broken |
| 5, 6 | raw moved away from the JPEG areas | clean raw; found that it is **12-bit** in single shots, 10-bit in burst |
| 7 | diagnostic log | extra sensor outputs explained |
| 8 | one `.TZR` per shot next to the JPEG | seven 12-bit raw files, JPEG still broken |
| 9 | read the raw at the end of the shot | real JPEG, raw all zeros: already consumed |
| 10 | move the development source to bank 1 | **froze** at the first RAW+ shot (battery out) |
| 11 | DMA copy from the hidden bank | DMA works, but the bank is already empty |
| 12 | map of the memory controller | it is a paging MMU; the hidden tables are managed by hardware |
| 13, 14 | allocate pages for the development source | froze again; the problem is moving the source, not the pages |
| 15, 16 | log every page operation and sensor configuration | **found the window**: the whole raw is there, development not started |
| 17 | full DMA copy in the window | restarted the camera: misaligned table reads (NMI reset, error `30000004`) |
| 18 | one row, aligned | the row is real raw data, no freeze |
| 19 | full copy in the window, `.TZR` + real JPEG | **first complete RAW+JPEG**; 5 bad rows at the start of the third field |
| 20, 21 | diagnose the bad rows | 21 stopped RAW+ from completing: the setting it changed is needed |
| 22 | copy the third field last | **6 of 6 clean** |
| 1.0 | build 22 without diagnostics, three extra checks | 33 of 33 complete in the field test |

AI assistants did most of the analysis and code: Claude Opus 5.5 (Anthropic) for most builds, ChatGPT (OpenAI) for the first firmware
tools, build 9 and the memory analysis, and ChatGPT Astra 6.3 (OpenAI, via Codex) for some of the hardest points: the diagnosis of build 17 and the race behind builds 19-20.
