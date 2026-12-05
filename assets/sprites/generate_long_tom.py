"""Draws the long tom sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_long_tom.py

Writes long_tom.png next to this script: one row of four 16x16 frames of a
long tom seen from above at a slant: a long wooden trough on two trestles,
the ditch water pouring in at its high (left) end and running down to the
perforated iron riddle at the low (right) end, with the riffle box under
it. Frames 0-2 loop the running water; frame 3 is the trough run dry.
The game draws it at 2x, so it fills one map square.
Pass a path as the first argument to also write an 8x preview there.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

SIZE = 16
FLOW_FRAMES = 3
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

OUTLINE = (40, 28, 20, 255)
SIDE = (126, 88, 50, 255)
SIDE_LIT = (166, 120, 72, 255)
FLOOR = (176, 136, 84, 255)
LEG = (84, 58, 34, 255)
IRON = (96, 100, 110, 255)
IRON_HOLE = (46, 48, 56, 255)
RIFFLE_BOX = (112, 76, 42, 255)
RIFFLE = (80, 54, 30, 255)
WATER = (64, 120, 186, 255)
STREAK = (160, 202, 236, 255)
GRAVEL = (120, 104, 84, 255)


def frame(f):
    g = [[None] * SIZE for _ in range(SIZE)]
    wet = f < FLOW_FRAMES
    # trestle legs
    for x, y in ((2, 9), (2, 10), (9, 10), (9, 11)):
        g[y][x] = LEG
    # the trough runs from the top left down to the right, two rows high
    for x in range(0, 12):
        top = 4 + x // 4
        g[top][x] = SIDE_LIT
        for y in (top + 1, top + 2):
            if wet:
                streak = (x + f * 2) % FLOW_FRAMES == 0 and y == top + 1
                g[y][x] = STREAK if streak else WATER
            else:
                g[y][x] = FLOOR
        g[top + 3][x] = SIDE
    # riddle (iron sheet full of holes) at the low end
    for y in range(6, 10):
        for x in range(11, 15):
            g[y][x] = IRON_HOLE if (x + y) % 2 == 0 else IRON
    # riffle box underneath the riddle, catching the gold
    for y in range(10, 15):
        for x in range(10, 16):
            g[y][x] = RIFFLE_BOX
    for x in range(11, 15):
        g[12][x] = RIFFLE
        g[14][x] = RIFFLE
        g[11][x] = WATER if wet else GRAVEL
        g[13][x] = WATER if wet else GRAVEL
    if wet:
        g[11][11 + f] = STREAK
    # water pouring in at the head from the ditch
    if wet:
        g[3][0] = WATER
        g[2][0] = STREAK if f == 1 else WATER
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
    frames = [frame(f) for f in range(FLOW_FRAMES + 1)]
    rows = []
    for y in range(SIZE):
        line = []
        for fr in frames:
            for x in range(SIZE):
                line.extend([fr[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "long_tom.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
