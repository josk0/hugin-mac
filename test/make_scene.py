#!/usr/bin/env python3
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
"""Write a textured RGB PNG (seeded, so always the same) for the stitch test.

Usage: make_scene.py OUT.png [WIDTH HEIGHT]
Random rectangles of many sizes give cpfind corners at several scales.
"""
import random
import struct
import sys
import zlib


def main():
    out = sys.argv[1]
    w, h = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 2 else (3000, 1500)
    rng = random.Random(2026)
    rows = [bytearray([128]) * (3 * w) for _ in range(h)]
    for size in (400, 150, 60, 25):
        for _ in range(w * h * 3 // (size * size)):
            rw, rh = rng.randint(size // 3, size), rng.randint(size // 3, size)
            x, y = rng.randint(-rw, w), rng.randint(-rh, h)
            x0, x1 = max(x, 0), min(x + rw, w)
            if x0 >= x1:
                continue
            fill = bytes(rng.randint(20, 235) for _ in range(3)) * (x1 - x0)
            for row in rows[max(y, 0):min(y + rh, h)]:
                row[3 * x0:3 * x1] = fill

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    raw = b"".join(b"\0" + bytes(row) for row in rows)
    with open(out, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 6)))
        f.write(chunk(b"IEND", b""))


if __name__ == "__main__":
    main()
