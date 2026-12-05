"""Draws the pack mule sprite sheet as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_mule.py

Writes mule.png next to this script: one row of four 24x20 frames of a
grey-brown pack mule seen from the side, facing right (the game flips it
to face left): standing, two walking frames, and standing with a swish of
the tail. It wears a pack saddle with a sack and a bucket slung on it.
The game draws it at 2x. Pass a path as the first argument to also write
an 8x preview there.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

W, H = 24, 20
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

OUTLINE = (40, 28, 20, 255)
COAT = (128, 112, 98, 255)        # grey-brown
COAT_LIT = (156, 140, 124, 255)
COAT_DARK = (98, 84, 72, 255)
MUZZLE = (190, 176, 160, 255)
EYE = (30, 22, 18, 255)
HOOF = (54, 42, 34, 255)
MANE = (70, 56, 46, 255)
SADDLE = (150, 96, 50, 255)
SADDLE_DARK = (110, 68, 36, 255)
SACK = (196, 176, 128, 255)
SACK_DARK = (160, 140, 96, 255)
BUCKET = (150, 152, 160, 255)
BUCKET_DARK = (110, 112, 120, 255)
ROPE = (210, 190, 140, 255)


def blank():
    return [[None] * W for _ in range(H)]


def rect(g, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= x < W and 0 <= y < H:
                g[y][x] = c


def put(g, pts, c):
    for x, y in pts:
        if 0 <= x < W and 0 <= y < H:
            g[y][x] = c


# Leg x positions: back pair and front pair.
LEGS = {"back_far": 5, "back_near": 7, "front_far": 14, "front_near": 16}


def legs(g, pose):
    """pose 0 = standing, 1 and 2 = mid-stride (opposite pairs forward)."""
    shift = {0: (0, 0), 1: (1, -1), 2: (-1, 1)}[pose]
    for name, x in LEGS.items():
        near = name.endswith("near")
        dx = shift[0] if near else shift[1]
        colour = COAT_DARK if not near else COAT
        for y in range(13, 18):
            # lean the lower leg toward its step
            lx = x + (dx if y >= 16 else 0)
            put(g, [(lx, y)], colour)
        put(g, [(x + dx, 18)], HOOF)


def body(g):
    # barrel of the body
    rect(g, 4, 8, 17, 13, COAT)
    rect(g, 5, 8, 16, 8, COAT_LIT)
    rect(g, 5, 13, 16, 13, COAT_DARK)
    # rump rounds off at the back, chest at the front
    put(g, [(3, 9), (3, 10), (3, 11), (3, 12)], COAT)
    put(g, [(18, 9), (18, 10), (18, 11)], COAT)
    # neck up and forward to the head
    rect(g, 17, 5, 19, 9, COAT)
    put(g, [(16, 7), (16, 6)], COAT)
    # head, long and low at the front
    rect(g, 19, 4, 21, 7, COAT)
    rect(g, 21, 6, 22, 8, MUZZLE)
    put(g, [(20, 5)], EYE)
    # the long ears that make it a mule
    put(g, [(18, 1), (18, 2), (18, 3), (19, 0), (19, 1), (19, 2), (19, 3)], COAT_DARK)
    put(g, [(17, 2), (17, 3)], COAT_DARK)
    # short upright mane down the neck
    put(g, [(17, 4), (16, 5), (15, 6)], MANE)


def tail(g, swish):
    if swish:
        put(g, [(2, 8), (1, 8), (0, 9), (0, 10)], MANE)
    else:
        put(g, [(2, 9), (2, 10), (2, 11), (1, 12), (1, 13)], MANE)


def pack(g):
    # pack saddle over the back
    rect(g, 7, 6, 14, 8, SADDLE)
    rect(g, 7, 8, 14, 8, SADDLE_DARK)
    # a sack on top and a bucket hanging off the near side
    rect(g, 8, 3, 12, 5, SACK)
    put(g, [(8, 5), (12, 5), (10, 3)], SACK_DARK)
    put(g, [(9, 2), (10, 2), (11, 2)], SACK)
    rect(g, 11, 9, 13, 12, BUCKET)
    put(g, [(13, 10), (13, 11), (13, 12)], BUCKET_DARK)
    put(g, [(11, 8), (13, 8)], ROPE)
    # girth strap under the belly
    put(g, [(9, 9), (9, 10), (9, 11), (9, 12), (9, 13)], ROPE)


def outline(g):
    marks = []
    for y in range(H):
        for x in range(W):
            if g[y][x] is not None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < W and 0 <= ny < H and g[ny][nx] not in (None, OUTLINE):
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE


def frame(pose, swish=False):
    g = blank()
    legs(g, pose)
    tail(g, swish)
    body(g)
    pack(g)
    outline(g)
    return g


def frames():
    return [frame(0), frame(1), frame(2), frame(0, swish=True)]


def sheet(scale=1):
    fs = frames()
    rows = []
    for y in range(H):
        line = []
        for f in fs:
            for x in range(W):
                line.extend([f[y][x] or (0, 0, 0, 0)] * scale)
        rows.extend([line] * scale)
    return rows


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "mule.png"), sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(8))
