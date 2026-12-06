"""Draws the big gold pans for the panning minigame, seen from above.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_pans.py

Writes assets/sprites/panning/<tool id>.png (88x88), one per pan in
data/tools.json: tin_pan, steel_pan, riffled_pan. The minigame draws the
water, gravel and gold on top, inside the flat bottom (radius BOTTOM_R) and
the sloping wall (out to WALL_R). Pass a path as the first argument to also
write a 4x preview sheet there.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

SIZE = 88
C = SIZE / 2.0
RIM_R = 43.0     # outside of the rolled rim
WALL_R = 39.0    # inside of the rim, top of the sloping wall
BOTTOM_R = 27.0  # the flat bottom
OUTLINE = (40, 28, 20, 255)
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "panning")

# Light comes from the upper left.
LIGHT = (-0.6, -0.8)


def rgb(r, g, b, a=255):
    return (r, g, b, a)


def shade(colour, k):
    """Lighter (k > 0) or darker (k < 0) version of a colour."""
    if k >= 0:
        return tuple(int(c + (255 - c) * k) for c in colour[:3]) + (255,)
    return tuple(int(c * (1 + k)) for c in colour[:3]) + (255,)


def pan(metal, dents=False, riffles=False, rust=False):
    px = [[None] * SIZE for _ in range(SIZE)]
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x + 0.5 - C, y + 0.5 - C
            r = math.hypot(dx, dy)
            if r > RIM_R:
                continue
            # How much this spot faces the light (-1..1), by its direction.
            facing = 0.0 if r == 0 else (dx * LIGHT[0] + dy * LIGHT[1]) / r
            if r > WALL_R:
                # The rolled rim: bright on the lit side, a thin highlight line.
                k = 0.25 * facing
                if WALL_R + 1.2 < r < WALL_R + 2.4 and facing > 0.3:
                    k = 0.55
                c = shade(metal, k)
            elif r > BOTTOM_R:
                # The sloping wall faces inward, so it's lit on the far side
                # from the light (the lower right) and shaded near it.
                t = (r - BOTTOM_R) / (WALL_R - BOTTOM_R)
                k = -0.28 * facing - 0.08 * t
                c = shade(metal, k)
                # Banded, the way the wall catches light in steps.
                if int(r) % 4 == 0:
                    c = shade(c, -0.05)
            else:
                # The flat bottom, a little darker, with a soft sheen.
                k = -0.12 + 0.06 * max(0.0, -facing) * (r / BOTTOM_R)
                c = shade(metal, k)
            px[y][x] = c

    if riffles:
        # Three ridges round the near half: they trap the heavy gold.
        for ring in (BOTTOM_R + 2.5, BOTTOM_R + 6.0, BOTTOM_R + 9.5):
            for i in range(240):
                a = math.pi * (0.1 + 0.8 * i / 240)  # lower half
                x, y = C + math.cos(a) * ring, C + math.sin(a) * ring
                px[int(y)][int(x)] = shade(metal, -0.45)
                lx, ly = C + math.cos(a) * (ring - 1), C + math.sin(a) * (ring - 1)
                if px[int(ly)][int(lx)] is not None:
                    px[int(ly)][int(lx)] = shade(metal, 0.25)
    if dents:
        # A couple of dents in a well-used tin pan.
        for cx, cy, rr in ((C + 14, C - 22, 3.5), (C - 25, C + 12, 3.0)):
            for y in range(int(cy - rr), int(cy + rr) + 1):
                for x in range(int(cx - rr), int(cx + rr) + 1):
                    d = math.hypot(x - cx, y - cy)
                    if d <= rr and px[y][x] is not None:
                        px[y][x] = shade(px[y][x], -0.15 if (x - cx) + (y - cy) < 0 else 0.1)
    if rust:
        for x, y in ((C + 30, C + 22), (C + 31, C + 23), (C - 33, C - 18), (C + 5, C + 39), (C + 6, C + 39)):
            px[int(y)][int(x)] = rgb(150, 96, 60)

    # Outline round the outside.
    out = [row[:] for row in px]
    for y in range(SIZE):
        for x in range(SIZE):
            if px[y][x] is not None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and px[ny][nx] is not None:
                    out[y][x] = OUTLINE
                    break
    return out


PANS = {
    "tin_pan": lambda: pan(rgb(178, 178, 184), dents=True, rust=True),
    "steel_pan": lambda: pan(rgb(120, 132, 150)),
    "riffled_pan": lambda: pan(rgb(120, 132, 150), riffles=True),
}


def to_pixels(px):
    return [[p if p is not None else (0, 0, 0, 0) for p in row] for row in px]


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    sheets = []
    for name, make in PANS.items():
        px = make()
        write_png(os.path.join(OUT_DIR, name + ".png"), to_pixels(px))
        sheets.append(px)
    if len(sys.argv) > 1:
        k = 4
        sheet = []
        for y in range(SIZE * k):
            row = []
            for px in sheets:
                row += [px[y // k][x // k] or (30, 60, 80, 255) for x in range(SIZE * k)]
            sheet.append(row)
        write_png(sys.argv[1], sheet)
