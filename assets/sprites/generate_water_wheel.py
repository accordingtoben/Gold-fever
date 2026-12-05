"""Draws the water wheel rig sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_water_wheel.py

Writes water_wheel.png next to this script: one row of four 16x16 frames
of a wooden undershot water wheel standing in the current, seen side on:
a rim with eight paddles on spokes round an axle, turning through the four
frames, foam where the paddles dip in, and the rig's sluice trough running
off to the right on a post, fed from the top of the wheel. A fifth frame
is the wheel standing still (no water). The game draws it at 2x, so it
fills one map square.
Pass a path as the first argument to also write an 8x preview there.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

SIZE = 16
TURN_FRAMES = 4
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

OUTLINE = (40, 28, 20, 255)
RIM = (150, 108, 62, 255)
RIM_LIT = (184, 140, 88, 255)
SPOKE = (164, 120, 72, 255)
PADDLE = (126, 88, 50, 255)
AXLE = (70, 72, 80, 255)
TROUGH = (146, 104, 62, 255)
TROUGH_DARK = (104, 72, 40, 255)
WATER = (64, 120, 186, 255)
FOAM = (222, 238, 250, 255)
POST = (84, 58, 34, 255)

CENTRE = (6.5, 8.5)
R_OUT = 6.2
R_IN = 4.6


def frame(f, running=True):
    g = [[None] * SIZE for _ in range(SIZE)]
    angle0 = (f / TURN_FRAMES) * (math.pi / 4)  # 8 paddles: 1/8 turn repeats
    cx, cy = CENTRE
    # rim
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if R_IN <= d <= R_OUT:
                g[y][x] = RIM_LIT if y + 0.5 < cy - 2 else RIM
    # spokes and paddles sticking out past the rim
    for k in range(8):
        a = angle0 + k * math.pi / 4
        ca, sa = math.cos(a), math.sin(a)
        for t in [i * 0.5 for i in range(1, 10)]:
            x, y = int(cx + ca * t), int(cy + sa * t)
            if 0 <= x < SIZE and 0 <= y < SIZE and g[y][x] is None:
                g[y][x] = SPOKE
        for t in (R_OUT + 0.4, R_OUT + 1.2):
            x, y = int(cx + ca * t), int(cy + sa * t)
            if 0 <= x < SIZE and 0 <= y < SIZE:
                g[y][x] = PADDLE
    # axle
    for x, y in ((6, 8), (7, 8), (6, 9), (7, 9)):
        g[y][x] = AXLE
    # the rig's trough off to the right, on a post, fed from the wheel top
    for x in range(10, 16):
        g[5][x] = TROUGH
        g[6][x] = WATER if running else TROUGH_DARK
        g[7][x] = TROUGH_DARK
    for y in range(8, 15):
        g[y][13] = POST
    if running:
        g[6][11 + f % 4] = FOAM
    # the river at the bottom, foaming where the paddles dip in
    for x in range(0, 13):
        y = 15
        if g[y][x] is None or g[y][x] in (SPOKE,):
            g[y][x] = WATER
    if running:
        for x in (2 + f % 2, 5, 8 - f % 2, 10):
            g[14][x] = FOAM if g[14][x] is None else g[14][x]
    _outline(g)
    return g


def _outline(g):
    marks = []
    for y in range(SIZE):
        for x in range(SIZE):
            if g[y][x] is not None:
                continue
            if math.hypot(x + 0.5 - CENTRE[0], y + 0.5 - CENTRE[1]) < R_IN:
                continue  # leave the gaps between the spokes open
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and g[ny][nx] not in (None, OUTLINE, WATER, FOAM):
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE


def frames():
    return [frame(f) for f in range(TURN_FRAMES)] + [frame(0, running=False)]


def sheet(scale=1):
    fs = frames()
    rows = []
    for y in range(SIZE):
        line = []
        for fr in fs:
            for x in range(SIZE):
                line.extend([fr[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "water_wheel.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
