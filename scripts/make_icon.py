#!/usr/bin/env python3
"""Generate the placeholder app icon (stdlib only, no PIL).

Draws a 1024x1024 PNG: dark navy background, white ring, white play
triangle. This is a placeholder icon for the prototype; it is generated
in CI so the repository snapshot stays text-only.
"""
import math
import os
import struct
import zlib

SIZE = 1024
BG = (18, 32, 54)
FG = (255, 255, 255)
CENTER = SIZE // 2
R_OUT = 300
R_IN = 264
TRI = [(432, 362), (432, 662), (692, 512)]


def in_triangle(x, y):
    (x1, y1), (x2, y2), (x3, y3) = TRI
    d = (y2 - y3) * (x1 - x3) + (x3 - x2) * (y1 - y3)
    a = ((y2 - y3) * (x - x3) + (x3 - x2) * (y - y3)) / d
    b = ((y3 - y1) * (x - x3) + (x1 - x3) * (y - y3)) / d
    c = 1 - a - b
    return a >= 0 and b >= 0 and c >= 0


def png_bytes():
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)  # filter: none
        for x in range(SIZE):
            dx, dy = x - CENTER, y - CENTER
            dist = math.hypot(dx, dy)
            if R_IN <= dist <= R_OUT or in_triangle(x, y):
                raw += bytes(FG)
            else:
                raw += bytes(BG)

    def chunk(tag, data):
        out = struct.pack(">I", len(data)) + tag + data
        out += struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        return out

    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
            + chunk(b"IEND", b""))


def main():
    dest = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                        "Resources", "Assets.xcassets", "AppIcon.appiconset",
                        "AppIcon-1024.png")
    dest = os.path.normpath(dest)
    with open(dest, "wb") as fh:
        fh.write(png_bytes())
    print("wrote", dest)


if __name__ == "__main__":
    main()
