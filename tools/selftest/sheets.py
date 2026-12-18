"""Builds the contact sheets of screenshots from the raw window captures.

    python sheets.py <shots dir> <output dir> [name]

The sheets are called gallery_<kind>.png, or gallery_<name>_<kind>.png when a name is given.

The captures are of the whole Studio window, and where the game view sits in it depends
on which Studio panels are open. This finds the game view by comparing captures: Studio's
own panels look the same from one capture to the next, and the game view does not.
"""
import subprocess
import sys
from collections import Counter
from pathlib import Path

here = Path(__file__).resolve().parent

# Used when the game view cannot be found: Studio's default panels at about 1600x1080.
FALLBACK_VIEW = (0.194, 0.21, 0.774, 0.92)

# name: (file name filter, crop as fractions of the game view, columns, shrink factor)
SHEETS = {
    "animations": ("anim", (0.166, 0.183, 0.821, 0.887), 6, 1),
    "menus": ("menu", (0, 0, 1, 1), 3, 1),
    "town": ("town", (0, 0, 1, 1), 3, 2),
    "saves": ("save", (0, 0, 1, 1), 3, 1),
    "arts": ("arts", (0, 0, 1, 1), 3, 1),
    "boss": ("boss", (0, 0, 1, 1), 3, 1),
}


def size_of(path):
    width, height = (int(v) for v in path.stem.rsplit("_", 1)[1].split("x"))
    return width, height


def game_view(files):
    """Where the game view is, as (x0, y0, x1, y1) fractions of the window, or None."""
    if len(files) < 2:
        return None
    width, height = size_of(files[0])
    files = [f for f in files if size_of(f) == (width, height)]
    step = max(1, len(files) // 7)
    sample = files[::step][:8]

    stride = width * 3
    bits = stride * 8
    spans = []  # (row, first changed pixel, last changed pixel) for each pair of captures
    previous = sample[0].read_bytes()
    for path in sample[1:]:
        current = path.read_bytes()
        for y in range(height):
            a = previous[y * stride:(y + 1) * stride]
            b = current[y * stride:(y + 1) * stride]
            if a == b:
                continue
            changed = int.from_bytes(a, "big") ^ int.from_bytes(b, "big")
            first = (bits - changed.bit_length()) // 24
            last = (bits - (changed & -changed).bit_length()) // 24
            if last - first > width * 0.3:
                spans.append((y, first, last))
        previous = current
    if not spans:
        return None

    # Most rows of the game view change right from its left edge to its right edge.
    left = Counter(first for _, first, _ in spans).most_common(1)[0][0]
    right = Counter(last for _, _, last in spans).most_common(1)[0][0]
    rows = [y for y, first, last in spans if abs(first - left) <= 2 and abs(last - right) <= 2]
    if not rows or right - left < width * 0.3:
        return None
    top, bottom = min(rows), max(rows)
    if bottom - top < height * 0.3:
        return None
    return left / width, top / height, (right + 1) / width, (bottom + 1) / height


def main():
    shots, out = Path(sys.argv[1]), Path(sys.argv[2])
    name_part = sys.argv[3] + "_" if len(sys.argv) > 3 and sys.argv[3] else ""
    files = sorted(shots.glob("*.rgb"))
    view = game_view(files)
    if view:
        width, height = size_of(files[0])
        print(f"Game view found: {round((view[2] - view[0]) * width)}x{round((view[3] - view[1]) * height)} "
              f"at {round(view[0] * width)},{round(view[1] * height)} in a {width}x{height} window")
    else:
        view = FALLBACK_VIEW
        print("Game view not found; using the default Studio layout")

    x0, y0, x1, y1 = view
    for name, (prefix, crop, columns, shrink) in SHEETS.items():
        if not any(shots.glob(f"{prefix}*.rgb")):
            continue
        box = (
            x0 + crop[0] * (x1 - x0), y0 + crop[1] * (y1 - y0),
            x0 + crop[2] * (x1 - x0), y0 + crop[3] * (y1 - y0),
        )
        sheet = out / f"gallery_{name_part}{name}.png"
        subprocess.run(
            [sys.executable, str(here / "montage.py"), str(shots), str(sheet),
             *(f"{v:.4f}" for v in box), str(columns), str(shrink), prefix],
            check=False,
        )
        print(f"Screenshots: {sheet}")
    # For anyone building a sheet of their own with montage.py.
    print("Crop for montage.py: " + " ".join(f"{v:.4f}" for v in view))


if __name__ == "__main__":
    main()
