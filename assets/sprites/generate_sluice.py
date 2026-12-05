"""Draws the sluice box sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_sluice.py

Writes sluice.png next to this script: one row of three 16x16 frames of a
wooden sluice box standing in the river, with water running down over its
riffles. Played in a loop, the streaks of water flow downstream. The game
draws it at 2x, so it fills one map square.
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
SIDE = (112, 78, 46, 255)          # trough side boards
SIDE_LIT = (146, 104, 62, 255)
FLOOR = (176, 136, 84, 255)        # trough floor
RIFFLE = (96, 64, 36, 255)         # cross slats that catch the gold
HEADER = (130, 92, 54, 255)        # feed box at the top
DIRT = (104, 76, 48, 255)
POST = (70, 50, 32, 255)
FOAM = (226, 240, 250, 255)
RIFFLE_ROWS = (6, 9, 12, 15)


def blend(a, b, t):
    return tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3)) + (255,)


WATER_ON_FLOOR = blend(FLOOR, (58, 118, 190), 0.72)
STREAK = blend(FLOOR, (150, 200, 240), 0.85)


def frame(f):
    g = [[None] * SIZE for _ in range(SIZE)]
    # posts standing in the river
    for x, y in ((3, 7), (12, 7), (3, 13), (12, 13)):
        g[y][x] = POST
    # trough sides
    for y in range(3, SIZE):
        g[y][4] = SIDE_LIT
        g[y][11] = SIDE
    # floor, with water running over it and streaks moving downstream
    for y in range(3, SIZE):
        for x in range(5, 11):
            g[y][x] = WATER_ON_FLOOR
            if (y - f + x * 2) % FRAMES == 0 and (x + y) % 2 == 0:
                g[y][x] = STREAK
    for y in RIFFLE_ROWS:
        for x in range(5, 11):
            g[y][x] = RIFFLE
        g[y - 1][5 + (y + f) % 6] = FOAM  # water tumbling over the slat
    # feed box at the top, heaped with paydirt
    for y in range(0, 4):
        for x in range(3, 13):
            g[y][x] = HEADER
    for x in range(5, 11):
        g[1][x] = DIRT
        g[2][x] = DIRT
    g[1][7] = (140, 104, 66, 255)
    # outline everything
    marks = []
    for y in range(SIZE):
        for x in range(SIZE):
            if g[y][x] is not None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and g[ny][nx] is not None and g[ny][nx] != OUTLINE:
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE
    # water spilling out of the bottom end
    for x in range(5, 11):
        if (x + f) % 2 == 0:
            g[SIZE - 1][x] = FOAM
    return g


def to_pixels(frames, scale=1):
    out = []
    for y in range(SIZE):
        row = []
        for fr in frames:
            for px in fr[y]:
                row.extend([px or (0, 0, 0, 0)] * scale)
        out.extend([row] * scale)
    return out


if __name__ == "__main__":
    frames = [frame(f) for f in range(FRAMES)]
    write_png(os.path.join(OUT_DIR, "sluice.png"), to_pixels(frames))
    if len(sys.argv) > 1:
        write_png(sys.argv[1], to_pixels(frames, 12))
