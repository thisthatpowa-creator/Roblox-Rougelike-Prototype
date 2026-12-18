"""Builds a contact sheet PNG from the raw window captures.
Usage: python montage.py <shots dir> <out.png> <x0> <y0> <x1> <y1> <columns> <scale divisor> [name filter...]
The crop box is given as fractions of the window.
"""
import struct
import sys
import zlib
from pathlib import Path

shots, out = Path(sys.argv[1]), Path(sys.argv[2])
x0, y0, x1, y1 = (float(v) for v in sys.argv[3:7])
columns, divisor = int(sys.argv[7]), int(sys.argv[8])
filters = sys.argv[9:]

files = sorted(shots.glob("*.rgb"))
if filters:
    files = [f for f in files if any(key in f.name for key in filters)]

cells = []
for path in files:
    width, height = (int(v) for v in path.stem.rsplit("_", 1)[1].split("x"))
    data = path.read_bytes()
    left, right = int(width * x0), int(width * x1)
    top, bottom = int(height * y0), int(height * y1)
    rows = []
    for y in range(top, bottom, divisor):
        row = data[(y * width + left) * 3:(y * width + right) * 3]
        small = bytearray(len(row[0::3 * divisor]) * 3)
        small[0::3], small[1::3], small[2::3] = row[0::3 * divisor], row[1::3 * divisor], row[2::3 * divisor]
        rows.append(bytes(small))
    cells.append((path.stem.rsplit("_", 1)[0], rows))

cell_w = len(cells[0][1][0]) // 3
cell_h = len(cells[0][1])
gap = 6
rows_count = (len(cells) + columns - 1) // columns
W, H = columns * (cell_w + gap) + gap, rows_count * (cell_h + gap) + gap
canvas = [bytearray([255, 0, 255] * W) for _ in range(H)]
for index, (name, rows) in enumerate(cells):
    cx = gap + (index % columns) * (cell_w + gap)
    cy = gap + (index // columns) * (cell_h + gap)
    for dy, row in enumerate(rows):
        canvas[cy + dy][cx * 3:cx * 3 + len(row)] = row
    print(f"{index + 1:2} row {index // columns + 1} col {index % columns + 1}: {name}")


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


raw = b"".join(b"\0" + bytes(row) for row in canvas)
out.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
print(f"Wrote {out} {W}x{H}")
