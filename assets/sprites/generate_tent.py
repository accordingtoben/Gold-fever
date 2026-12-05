"""Draws the camping tent sprite as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_tent.py

Writes tent.png next to this script: one row of 16x16 frames,
  0 door open, 1 door flap closed (someone's asleep inside)
The game draws it at 2x, so it fills exactly one 32x32 map square.
Pass a path as the first argument to also write an 8x preview there.
"""

import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402  (same PNG writer)

SIZE = 16
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
rng = random.Random(1849)

OUTLINE = (52, 38, 26, 255)
CANVAS = (226, 204, 150, 255)       # sunlit side
CANVAS_SHADE = (212, 188, 136, 255)  # front, right of the door
DOOR = (54, 40, 30, 255)             # dark inside
FLAP = (170, 146, 98, 255)           # closed door flap
POLE = (122, 86, 50, 255)
PEG = (90, 64, 40, 255)
SHADOW = (0, 0, 0, 70)

ROOF = (176, 150, 102, 255)          # side roof, going back (in shade)
ROOF_STRIPE = (160, 134, 90, 255)

# Corners (in pixels) of the front gable and the side roof behind it.
FRONT = [(5.5, 2.5), (0.0, 13.0), (11.0, 13.0)]
ROOF_QUAD = [(5.5, 2.5), (11.0, 0.5), (16.0, 11.0), (11.0, 13.0)]
DOOR_TRI = [(5.5, 6.0), (2.6, 13.0), (8.4, 13.0)]


def inside(poly, x, y):
    """Point-in-polygon (even-odd), sampling the pixel centre."""
    px, py = x + 0.5, y + 0.5
    hit = False
    n = len(poly)
    for i in range(n):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % n]
        if (y0 > py) != (y1 > py):
            if px < x0 + (py - y0) * (x1 - x0) / (y1 - y0):
                hit = not hit
    return hit


def tent(door_open):
    g = [[None] * SIZE for _ in range(SIZE)]
    # shadow on the ground
    for y in range(SIZE):
        for x in range(SIZE):
            if ((x - 8.0) / 8.0) ** 2 + ((y - 13.5) / 2.2) ** 2 <= 1.0:
                g[y][x] = SHADOW
    # side roof, with a stripe or two so it reads as canvas
    for y in range(SIZE):
        for x in range(SIZE):
            if inside(ROOF_QUAD, x, y):
                g[y][x] = ROOF_STRIPE if (x + y) % 5 == 0 else ROOF
    # front gable: lit on the left, a touch darker on the right
    for y in range(SIZE):
        for x in range(SIZE):
            if inside(FRONT, x, y):
                g[y][x] = CANVAS if x < 6 else CANVAS_SHADE
    # crease between the front gable and the roof
    for y in range(SIZE):
        for x in range(1, SIZE):
            if g[y][x] in (ROOF, ROOF_STRIPE) and inside(FRONT, x - 1, y):
                g[y][x] = OUTLINE
    # door
    for y in range(SIZE):
        for x in range(SIZE):
            if inside(DOOR_TRI, x, y):
                if door_open:
                    g[y][x] = DOOR
                else:
                    g[y][x] = OUTLINE if x == 5 else FLAP  # closed, with a seam
    # outline around everything that's tent
    tent_colors = (CANVAS, CANVAS_SHADE, ROOF, ROOF_STRIPE, DOOR, FLAP)
    marks = []
    for y in range(SIZE):
        for x in range(SIZE):
            if g[y][x] in tent_colors:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and g[ny][nx] in tent_colors:
                    marks.append((x, y))
                    break
    for x, y in marks:
        g[y][x] = OUTLINE
    # ridge line between the gable and the roof, and the front pole
    for x, y in ((6, 2), (7, 2), (8, 1), (9, 1), (10, 1)):
        g[y][x] = OUTLINE
    g[1][5] = POLE
    g[0][5] = POLE
    # tent pegs
    g[14][0] = PEG
    g[14][15] = PEG
    return g


def to_pixels(frames, scale=1):
    out = []
    for y in range(SIZE):
        row = []
        for f in frames:
            for px in f[y]:
                row.extend([px or (0, 0, 0, 0)] * scale)
        out.extend([row] * scale)
    return out


if __name__ == "__main__":
    frames = [tent(True), tent(False)]
    write_png(os.path.join(OUT_DIR, "tent.png"), to_pixels(frames))
    if len(sys.argv) > 1:
        write_png(sys.argv[1], to_pixels(frames, 12))
