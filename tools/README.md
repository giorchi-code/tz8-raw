# Tools

`tzr_tool.py`: checks `.TZR` files and decodes them.

    python3 tzr_tool.py DCIM/                       # report for every .TZR (standard library only)
    python3 tzr_tool.py P1000123.TZR --pgm raw.pgm  # also export the sensor frame (needs NumPy)

The PGM is the undeveloped 4016 × 3018 Bayer frame (GBRG), 16-bit, with the camera's 12-bit values (black 143,
white 4095). The decoder is written for readability; its output is identical to the converter's (`--no-repair`).
