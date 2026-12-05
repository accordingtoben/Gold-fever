"""Draws the map's tree sprites as a PNG.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_trees.py

Writes trees.png next to this script: one row of 24x32 frames,
  0 pine, 1 tall pine, 2 oak
each with its trunk base at the bottom centre, standing on a soft shadow.
The game draws them at 2x, like the miner. Pass a path as the first
argument to also write an 8x preview there.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402  (same PNG writer)

FRAME_W, FRAME_H = 24, 32
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
rng = random.Random(1849)

OUTLINE = (28, 38, 26, 255)
TRUNK_OUTLINE = (40, 26, 18, 255)
SHADOW = (0, 0, 0, 70)
TRUNK = [(110, 74, 44, 255), (84, 54, 32, 255)]           # light, dark
PINE = [(86, 140, 74, 255), (52, 104, 60, 255), (34, 74, 46, 255)]   # light, mid, dark
OAK = [(124, 160, 70, 255), (86, 128, 54, 255), (56, 92, 42, 255)]


def blank():
    return [[None] * FRAME_W for _ in range(FRAME_H)]


def shade(palette, x, y, cx, cy, radius):
    """Light from the top-left: pick light/mid/dark by distance from a
    highlight point, with a little speckle so it isn't banded."""
    lx, ly = cx - radius * 0.45, cy - radius * 0.5
    d = math.hypot(x - lx, y - ly) / (radius * 1.6) + rng.uniform(-0.12, 0.12)
    if d < 0.45:
        return palette[0]
    if d < 0.85:
        return palette[1]
    return palette[2]


def outline(grid, color, kinds):
    """Draws `color` on empty pixels next to any pixel whose colour is in
    `kinds` (4-neighbourhood)."""
    marks = []
    for y in range(FRAME_H):
        for x in range(FRAME_W):
            if grid[y][x] is not None and grid[y][x] != SHADOW:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < FRAME_W and 0 <= ny < FRAME_H and grid[ny][nx] in kinds:
                    marks.append((x, y))
                    break
    for x, y in marks:
        grid[y][x] = color


def shadow(grid, rx=7, ry=2):
    cx, cy = FRAME_W / 2 - 0.5, FRAME_H - 3
    for y in range(FRAME_H):
        for x in range(FRAME_W):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                grid[y][x] = SHADOW


def trunk(grid, top, width=2):
    left = FRAME_W // 2 - width // 2
    for y in range(top, FRAME_H - 2):
        for x in range(left, left + width):
            grid[y][x] = TRUNK[1] if x == left + width - 1 else TRUNK[0]
    outline(grid, TRUNK_OUTLINE, TRUNK)


def pine(tiers, top, bottom):
    grid = blank()
    shadow(grid, 6, 2)
    trunk(grid, bottom - 1)
    cx = FRAME_W / 2 - 0.5
    span = bottom - top
    tier_h = span / tiers
    for t in range(tiers):
        t_top = top + t * tier_h * 0.8
        t_bot = t_top + tier_h * 1.35
        max_half = 2.5 + (t + 1) * (8.5 / tiers)
        for y in range(int(t_top), min(int(t_bot), FRAME_H - 3)):
            frac = (y - t_top) / (t_bot - t_top)
            half = max_half * frac
            for x in range(FRAME_W):
                if abs(x - cx) <= half:
                    grid[y][x] = shade(PINE, x, y, cx, (top + bottom) / 2, span / 2)
    outline(grid, OUTLINE, PINE)
    return grid


def oak():
    grid = blank()
    shadow(grid, 8, 2)
    trunk(grid, 18, 3)
    # two little branches into the canopy
    for x, y in ((9, 19), (8, 18), (14, 19), (15, 18)):
        grid[y][x] = TRUNK[0]
    blobs = [(12, 11, 8.5), (6.5, 14, 5.5), (17.5, 14, 5.5), (12, 6.5, 5.5), (8, 8.5, 4.5), (16, 8.5, 4.5)]
    for y in range(FRAME_H):
        for x in range(FRAME_W):
            if any((x - bx) ** 2 + (y - by) ** 2 <= r * r for bx, by, r in blobs):
                if 1 <= x < FRAME_W - 1 and 1 <= y:
                    grid[y][x] = shade(OAK, x, y, 12, 11, 10)
    outline(grid, OUTLINE, OAK)
    return grid


def to_pixels(frames, scale=1):
    out = []
    for y in range(FRAME_H):
        row = []
        for f in frames:
            for px in f[y]:
                row.extend([px or (0, 0, 0, 0)] * scale)
        out.extend([row] * scale)
    return out


if __name__ == "__main__":
    frames = [pine(3, 3, 26), pine(4, 0, 26), oak()]
    write_png(os.path.join(OUT_DIR, "trees.png"), to_pixels(frames))
    if len(sys.argv) > 1:
        write_png(sys.argv[1], to_pixels(frames, 8))
