"""Draws the rocker (cradle) sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_rocker.py

Writes rocker.png next to this script: one row of three 16x16 frames of a
wooden rocker seen from the side, tipped left, level and tipped right.
Played back and forth, it rocks on its curved runners. It has a sieve
hopper of paydirt at the top, a handle to rock it by, and muddy water
running out of the low end. The game draws it at 2x, so it fills one map
square. Pass a path as the first argument to also write an 8x preview.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

SIZE = 16
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
TILTS = (-0.16, 0.0, 0.16)  # radians, one per frame

OUTLINE = (40, 28, 20, 255)
WOOD = (150, 108, 62, 255)
WOOD_LIT = (180, 136, 84, 255)
WOOD_DARK = (100, 68, 38, 255)
RUNNER = (84, 56, 32, 255)
MESH = (70, 70, 76, 255)
DIRT = (110, 82, 52, 255)
DIRT_LIT = (138, 106, 70, 255)
WATER = (90, 140, 196, 255)
WATER_LIT = (170, 205, 235, 255)

# Pivot: the middle of the runners where they touch the ground.
PIVOT = (7.5, 14.5)


def shape(x, y):
    """Colour at a point in the rocker's own (untilted) frame, or None.
    x runs -8..8 from the pivot, y is negative going up."""
    # curved runners underneath
    curve = -1.0 + (x * x) / 14.0
    if -6.5 <= x <= 6.5 and curve - 1.3 <= y <= curve:
        return RUNNER
    # the trough: a box on the runners
    if -5.0 <= x <= 5.0 and -6.5 <= y <= -2.0:
        if y < -5.5:
            return WOOD_LIT  # top edge of the side board
        if abs(y + 4) < 0.5:
            return WOOD_DARK  # a board seam
        return WOOD
    # sieve hopper sitting on the left end, heaped with paydirt
    if -5.0 <= x <= 0.0 and -10.5 <= y <= -6.5:
        if y < -9.5:
            return DIRT_LIT if int(x) % 2 == 0 else DIRT
        if y < -8.5:
            return DIRT
        return MESH if int(x + y) % 2 == 0 else WOOD_DARK
    # rocking handle at the right end
    if 3.0 <= x <= 4.0 and -12.5 <= y <= -6.5:
        return WOOD_DARK
    if 2.0 <= x <= 5.0 and -13.5 <= y <= -12.5:
        return WOOD
    return None


def frame(tilt):
    g = [[None] * SIZE for _ in range(SIZE)]
    c, s = math.cos(-tilt), math.sin(-tilt)
    for py in range(SIZE):
        for px in range(SIZE):
            dx, dy = px + 0.5 - PIVOT[0], py + 0.5 - PIVOT[1]
            # rotate the pixel back into the rocker's own frame
            lx, ly = dx * c - dy * s, dx * s + dy * c
            g[py][px] = shape(lx, ly)
    # muddy water running out of whichever end is low
    low_right = tilt >= 0
    x0 = 14 if low_right else 1
    step = 1 if low_right else -1
    for i, y in enumerate((9, 10, 11, 12, 13)):
        for x in (x0, x0 + step * (1 if i > 2 else 0)):
            if 0 <= x < SIZE and g[y][x] is None:
                g[y][x] = WATER_LIT if i in (0, 3) else WATER
    for x in range(x0 - step * 1, x0 + step * 2, step):  # puddle
        if 0 <= x < SIZE and g[15][x] is None:
            g[15][x] = WATER
    _outline(g)
    return g


def _outline(g):
    marks = []
    for y in range(SIZE):
        for x in range(SIZE):
            if g[y][x] is not None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and g[ny][nx] not in (None, OUTLINE):
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE


def sheet(scale=1):
    frames = [frame(t) for t in TILTS]
    rows = []
    for y in range(SIZE):
        line = []
        for f in frames:
            for x in range(SIZE):
                line.extend([f[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "rocker.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
