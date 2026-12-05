"""Draws the coyote hole sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_coyote_hole.py

Writes coyote_hole.png next to this script: one row of three 16x16 frames
of a small mining shaft seen from above at a slant: a dark square hole
framed with timbers, a hand windlass (two posts, a drum with rope and a
crank) over it, and a heap of spoil beside it. The crank turns through
the three frames while someone is working the hole. The game draws it at
2x, so it fills one map square.
Pass a path as the first argument to also write an 8x preview there.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

SIZE = 16
FRAMES = 3
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

OUTLINE = (40, 28, 20, 255)
HOLE = (16, 12, 10, 255)
HOLE_EDGE = (44, 32, 24, 255)
TIMBER = (150, 108, 62, 255)
TIMBER_DARK = (104, 72, 40, 255)
POST = (110, 76, 42, 255)
DRUM = (170, 126, 76, 255)
ROPE = (214, 194, 146, 255)
IRON = (120, 122, 130, 255)
SPOIL = (138, 112, 82, 255)
SPOIL_DARK = (106, 84, 60, 255)
SPOIL_LIT = (166, 140, 106, 255)


def frame(f):
    g = [[None] * SIZE for _ in range(SIZE)]
    # spoil heap to the right
    for y in range(9, 15):
        for x in range(10, 16):
            if (x - 12.5) ** 2 / 9 + (y - 12.5) ** 2 / 6 <= 1.0:
                g[y][x] = SPOIL
    for x, y in ((11, 11), (13, 10), (12, 13), (14, 12)):
        g[y][x] = SPOIL_DARK
    for x, y in ((12, 10), (11, 12)):
        g[y][x] = SPOIL_LIT
    # timber collar round the shaft
    for y in range(7, 15):
        for x in range(1, 10):
            g[y][x] = TIMBER if (y in (7, 14) or x in (1, 9)) else None
    for x in range(1, 10):
        g[7][x] = TIMBER
        g[14][x] = TIMBER_DARK
    for y in range(7, 15):
        g[y][1] = TIMBER_DARK
        g[y][9] = TIMBER
    # the dark shaft inside
    for y in range(8, 14):
        for x in range(2, 9):
            g[y][x] = HOLE if y > 8 else HOLE_EDGE
    # windlass posts either side, drum across the top
    for y in range(3, 9):
        g[y][1] = POST
        g[y][9] = POST
    for x in range(2, 9):
        g[4][x] = DRUM
    g[5][5] = ROPE  # rope down into the hole
    for y in range(5, 12):
        g[y][5] = ROPE
    g[12][5] = IRON  # bucket hook
    # crank handle at the right post, turning
    crank = [((10, 4), (11, 4), (11, 3)), ((10, 4), (10, 5), (11, 5)), ((10, 4), (10, 3), (11, 2))][f]
    for x, y in crank:
        g[y][x] = IRON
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
    frames = [frame(f) for f in range(FRAMES)]
    rows = []
    for y in range(SIZE):
        line = []
        for fr in frames:
            for x in range(SIZE):
                line.extend([fr[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "coyote_hole.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
