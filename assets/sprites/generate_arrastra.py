"""Draws the arrastra sprite sheet as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_arrastra.py

Writes arrastra.png next to this script: one row of six 32x28 frames of a
small mule-driven arrastra seen from above at a slant: a round floor of
flat paving stones inside a low stone rim, a centre post with a sweep arm,
and a heavy drag stone chained to the arm. The mule (an animal, not a
hired hand) is hitched to the end of the arm and walks round and round,
dragging the stone over the quartz to grind it. A seventh frame is the
arrastra standing idle with no mule. The game draws it at 2x, centred on
one map square, so it spills onto the squares around it.
Pass a path as the first argument to also write an 8x preview there.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

W, H = 32, 28
TURN_FRAMES = 6
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

OUTLINE = (40, 28, 20, 255)
FLOOR = (150, 144, 132, 255)
FLOOR_DARK = (118, 112, 102, 255)
FLOOR_LIT = (178, 172, 158, 255)
QUARTZ = (236, 232, 222, 255)
RIM = (126, 118, 106, 255)
RIM_LIT = (164, 156, 142, 255)
POST = (110, 76, 42, 255)
POST_LIT = (150, 108, 62, 255)
ARM = (140, 100, 58, 255)
CHAIN = (70, 70, 78, 255)
DRAG = (96, 92, 88, 255)
DRAG_LIT = (136, 132, 126, 255)
COAT = (128, 112, 98, 255)
COAT_DARK = (98, 84, 72, 255)
MUZZLE = (190, 176, 160, 255)
HOOF = (54, 42, 34, 255)

CX, CY = 16.0, 16.0      # centre of the floor
RX, RY = 9.0, 5.5        # floor radii (squashed: seen at a slant)
WALK_RX, WALK_RY = 11.0, 7.0


def blank():
    return [[None] * W for _ in range(H)]


def put(g, x, y, c):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < W and 0 <= y < H:
        g[y][x] = c


def line(g, x0, y0, x1, y1, c):
    steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(steps + 1):
        put(g, x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps, c)


def floor(g):
    for y in range(H):
        for x in range(W):
            d = ((x + 0.5 - CX) / RX) ** 2 + ((y + 0.5 - CY) / RY) ** 2
            if d <= 1.0:
                col = FLOOR
                if (x * 3 + y * 5) % 7 == 0:
                    col = FLOOR_DARK          # cracks between paving stones
                elif (x + y * 2) % 9 == 0:
                    col = FLOOR_LIT
                elif (x * 5 + y * 3) % 17 == 0:
                    col = QUARTZ              # crushed quartz on the floor
                g[y][x] = col
            elif d <= 1.35 and y + 0.5 > CY - RY - 1:
                g[y][x] = RIM_LIT if y + 0.5 < CY else RIM


def mule(g, x, y, facing_right):
    """The mule, 10x8, hooves on row y, harness collar on its shoulders."""
    shape = [
        "       ee ",
        "       hhh",
        "      hhhm",
        "tbbbbbcbh ",
        "bbbbbbcb  ",
        " dddddd   ",
        " l l  l l ",
        " f f  f f ",
    ]
    cols = {"e": COAT_DARK, "h": COAT, "b": COAT, "d": COAT_DARK, "m": MUZZLE, "t": COAT_DARK,
            "l": COAT_DARK, "f": HOOF, "c": (150, 96, 50, 255)}
    x, y = int(math.floor(x)), int(math.floor(y))   # snap once, so no gaps
    pixels = {}
    for r, row in enumerate(shape):
        for k, ch in enumerate(row):
            if ch != " ":
                dx = k if facing_right else 9 - k
                pixels[(x - 5 + dx, y - 7 + r)] = cols[ch]
    # its own outline, so it stands out against the stone floor too
    for (px, py) in pixels:
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (px + ox, py + oy) not in pixels:
                put(g, px + ox, py + oy, OUTLINE)
    for (px, py), c in pixels.items():
        put(g, px, py, c)


def post(g):
    for y in range(int(CY) - 7, int(CY) + 1):
        put(g, CX - 0.5, y, POST)
        put(g, CX + 0.5, y, POST_LIT)


def frame(f, with_mule=True):
    g = blank()
    floor(g)
    a = 2 * math.pi * f / TURN_FRAMES
    ca, sa = math.cos(a), math.sin(a)
    mx, my = CX + WALK_RX * ca, CY + WALK_RY * sa + 1
    # the drag stone trails a quarter turn behind the arm, on the floor
    b = a - 0.9
    dx, dy = CX + 5.5 * math.cos(b), CY + 3.5 * math.sin(b)
    arm_top = CY - 6
    parts = []
    parts.append((dy, lambda: drag(g, dx, dy, arm_top)))
    parts.append((CY, lambda: post(g)))
    if with_mule:
        parts.append((my, lambda: mule(g, mx, my, sa < 0 if abs(sa) > 0.2 else ca > 0)))
    for _, draw in sorted(parts, key=lambda p: p[0]):
        draw()
    # the sweep arm from the post top out to the mule's harness
    end = (mx, my - 5) if with_mule else (CX + 8 * ca, CY - 6 + 3 * sa)
    line(g, CX, arm_top, end[0], end[1], ARM)
    put(g, CX, arm_top - 1, POST_LIT)
    _outline(g)
    return g


def drag(g, x, y, arm_top):
    line(g, x, y - 1, CX + (x - CX) * 0.6, arm_top + 2, CHAIN)   # chain up to the arm
    for ox, oy, c in ((-1, 0, DRAG), (0, 0, DRAG), (1, 0, DRAG), (-1, 1, DRAG), (0, 1, DRAG),
                      (1, 1, DRAG), (0, -1, DRAG_LIT), (-1, -1, DRAG_LIT)):
        put(g, x + ox, y + oy, c)


def _outline(g):
    marks = []
    for y in range(H):
        for x in range(W):
            if g[y][x] is not None:
                continue
            for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + ddx, y + ddy
                if 0 <= nx < W and 0 <= ny < H and g[ny][nx] not in (None, OUTLINE, ARM, CHAIN):
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE


def frames():
    return [frame(f) for f in range(TURN_FRAMES)] + [frame(1, with_mule=False)]


def sheet(scale=1):
    fs = frames()
    rows = []
    for y in range(H):
        line_px = []
        for fr in fs:
            for x in range(W):
                line_px.extend([fr[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line_px] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "arrastra.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
