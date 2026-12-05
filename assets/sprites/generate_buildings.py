"""Draws the town's log cabins as PNGs.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_buildings.py

Writes assets/sprites/buildings/assay.png and store.png, each 32x40.
The game draws them at 2x: the bottom 32 rows cover the building's 2x2
map squares, and the roof rises 8 rows (16 world pixels) above them.
Both share the same log walls and outline so they look like one town:
  assay  - small and sturdy: dark stained logs, front gable with an attic
           window, barred window, iron-bound door, stone chimney.
  store  - wide and welcoming: honey logs, long side-gable shingle roof
           with a stovepipe, two windows, red door, plank porch, barrel
           and crates out front.
Pass a path as the first argument to also write a side-by-side preview.
"""

import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402
from generate_tent import inside  # noqa: E402

W, H = 32, 40
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "buildings")
OUTLINE = (40, 28, 20, 255)


def rgb(r, g, b, a=255):
    return (r, g, b, a)


class Canvas:
    def __init__(self, w=W, h=H):
        self.w, self.h = w, h
        self.px = [[None] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[y][x]
        return None

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def poly(self, points, c):
        for y in range(self.h):
            for x in range(self.w):
                if inside(points, x, y):
                    self.px[y][x] = c

    def outline(self, c=OUTLINE):
        marks = []
        for y in range(self.h):
            for x in range(self.w):
                if self.px[y][x] is not None and self.px[y][x][3] == 255:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = self.get(x + dx, y + dy)
                    if n is not None and n[3] == 255 and n != c:
                        marks.append((x, y))
                        break
        for x, y in marks:
            self.px[y][x] = c


# --- shared parts -----------------------------------------------------------

def shadow(c):
    """Soft shadow on the ground along the bottom."""
    for x in range(W):
        for y in (H - 2, H - 1):
            c.set(x, y, rgb(0, 0, 0, 60))


def log_wall(c, x0, x1, y0, y1, logs, rng, ends=True):
    """Horizontal logs, 3 pixels each: highlight, body, shadow, with knots,
    and round log ends sticking out at the corners."""
    light, mid, dark = logs
    for y in range(y0, y1 + 1):
        k = (y - y0) % 3
        for x in range(x0, x1 + 1):
            c.set(x, y, (light, mid, dark)[k])
        if k == 1:
            for _ in range(2):
                c.set(rng.randint(x0 + 1, x1 - 1), y, dark)  # knots and grain
            if ends:
                ring = rgb(206, 170, 118)
                c.set(x0 - 1, y, ring)
                c.set(x1 + 1, y, ring)
                c.set(x0 - 1, y - 1, mid)
                c.set(x1 + 1, y - 1, mid)


def window(c, x0, y0, x1, y1, bars=False):
    c.rect(x0, y0, x1, y1, rgb(122, 86, 50))                 # frame
    c.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, rgb(92, 118, 138))  # glass
    c.set(x0 + 1, y0 + 1, rgb(196, 216, 230))                # glint
    c.set(x0 + 2, y0 + 1, rgb(150, 178, 198))
    if bars:
        for x in range(x0 + 2, x1, 2):
            for y in range(y0 + 1, y1):
                c.set(x, y, rgb(46, 46, 52))
    else:
        mx, my = (x0 + x1) // 2, (y0 + y1) // 2
        for y in range(y0 + 1, y1):
            c.set(mx, y, rgb(122, 86, 50))
        for x in range(x0 + 1, x1):
            c.set(x, my, rgb(122, 86, 50))
    for x in range(x0 - 1, x1 + 2):
        c.set(x, y1 + 1, rgb(150, 110, 66))                  # sill


def door(c, x0, y0, x1, y1, color, dark, iron=False):
    c.rect(x0 - 1, y0 - 1, x1 + 1, y1, rgb(92, 62, 36))      # frame
    c.rect(x0, y0, x1, y1, color)
    for x in range(x0 + 1, x1, 2):
        for y in range(y0, y1 + 1):
            c.set(x, y, dark)                                # planks
    if iron:
        for y in (y0 + 2, y1 - 2):
            for x in range(x0, x1 + 1):
                c.set(x, y, rgb(52, 52, 58))
    c.set(x1 - 1, (y0 + y1) // 2, rgb(220, 190, 90))         # handle


def shingles(c, points, base, dark, light):
    """Fill a roof shape with rows of shingles."""
    for y in range(c.h):
        for x in range(c.w):
            if inside(points, x, y):
                col = base
                if y % 3 == 2:
                    col = dark
                elif (x + (y // 3) * 2) % 4 == 0:
                    col = dark
                elif y % 3 == 0 and x % 4 == 1:
                    col = light
                c.px[y][x] = col


# --- the assay office ---------------------------------------------------------

def assay():
    rng = random.Random(49)
    c = Canvas()
    shadow(c)
    logs = (rgb(124, 86, 54), rgb(98, 66, 40), rgb(70, 46, 28))   # dark stained
    # stone chimney on the right, behind the roof edge
    for y in range(2, 38):
        for x in range(26, 31):
            stone = rgb(132, 128, 120) if (x + (y // 2) * 3) % 5 else rgb(98, 94, 88)
            if y % 2 == 0 and x % 3 == 0:
                stone = rgb(86, 82, 78)
            c.set(x, y, stone)
    c.rect(25, 1, 31, 2, rgb(110, 106, 100))                    # chimney cap
    # front wall
    log_wall(c, 2, 24, 17, 36, logs, rng)
    # front gable: vertical boards in a triangle, roof edges on top
    gable = [(13.5, 4), (1, 17), (26, 17)]
    for y in range(c.h):
        for x in range(c.w):
            if inside(gable, x, y):
                c.px[y][x] = rgb(112, 80, 50) if x % 2 else rgb(132, 96, 60)
    # attic window (round-ish)
    for x, y in ((12, 10), (13, 10), (14, 10), (12, 11), (14, 11), (12, 12), (13, 12), (14, 12)):
        c.set(x, y, rgb(92, 62, 36))
    c.set(13, 11, rgb(92, 118, 138))
    # roof edges: thick shingle bands along the gable
    for i in range(14):
        for t in range(3):
            c.set(13 - i - t, 3 + i, rgb(84, 80, 86) if t else rgb(120, 116, 122))
            c.set(14 + i + t, 3 + i, rgb(84, 80, 86) if t else rgb(120, 116, 122))
    c.rect(0, 17, 27, 17, rgb(70, 66, 72))                     # eave line
    # door (iron-bound, green) and barred window
    door(c, 5, 26, 10, 36, rgb(62, 104, 76), rgb(48, 84, 60), iron=True)
    window(c, 14, 22, 22, 29, bars=True)
    # hanging sign bracket with a little gold scale-pan sign
    c.rect(13, 19, 22, 19, rgb(60, 60, 66))
    c.rect(15, 20, 20, 21, rgb(170, 128, 70))
    c.set(17, 20, rgb(240, 200, 70))
    c.set(18, 20, rgb(240, 200, 70))
    # stone step
    c.rect(4, 37, 11, 37, rgb(140, 136, 128))
    c.outline()
    return c


# --- the general store --------------------------------------------------------

def store():
    rng = random.Random(50)
    c = Canvas()
    shadow(c)
    logs = (rgb(196, 150, 92), rgb(166, 120, 70), rgb(126, 88, 50))  # honey logs
    # stovepipe
    c.rect(23, 0, 24, 6, rgb(70, 70, 76))
    c.rect(22, 0, 25, 0, rgb(56, 56, 62))
    # front wall
    log_wall(c, 2, 29, 17, 35, logs, rng)
    # long side-gable roof with shingles, overhanging the porch
    shingles(c, [(5, 3), (26, 3), (32, 16.5), (-1, 16.5)],
             rgb(150, 92, 64), rgb(118, 70, 48), rgb(178, 118, 86))
    c.rect(0, 16, 31, 16, rgb(96, 58, 40))                     # eave
    # porch posts
    for x in (2, 29):
        c.rect(x, 17, x, 36, rgb(110, 76, 44))
    # sign board under the eave (the game writes the name above the roof)
    c.rect(9, 18, 22, 20, rgb(214, 190, 140))
    for x in range(10, 22, 2):
        c.set(x, 19, rgb(120, 86, 54))                         # painted letters
    # two windows and a red door
    window(c, 4, 23, 10, 29)
    window(c, 21, 23, 27, 29)
    door(c, 13, 25, 18, 35, rgb(168, 56, 42), rgb(138, 42, 32))
    # plank porch along the front
    for x in range(1, 31):
        for y in (36, 37):
            c.set(x, y, rgb(150, 112, 70) if (x // 3 + y) % 2 else rgb(126, 92, 56))
    # barrel and a crate out front, outlined so they stand off the logs
    c.rect(22, 30, 27, 36, OUTLINE)
    c.rect(23, 31, 26, 35, rgb(112, 70, 40))
    c.rect(24, 31, 24, 35, rgb(140, 94, 56))                   # staves
    for x in range(23, 27):
        c.set(x, 32, rgb(70, 70, 78))                          # iron hoops
        c.set(x, 34, rgb(70, 70, 78))
    c.rect(5, 31, 11, 36, OUTLINE)
    c.rect(6, 32, 10, 35, rgb(214, 178, 112))
    for i in range(4):
        c.set(6 + i, 32 + i, rgb(150, 112, 64))                # cross brace
        c.set(10 - i, 32 + i, rgb(150, 112, 64))
    c.outline()
    return c


def pixels(canvases, scale=1, gap=4):
    out = []
    for y in range(H):
        row = []
        for i, canvas in enumerate(canvases):
            if i:
                row.extend([(0, 0, 0, 0)] * gap * scale)
            for p in canvas.px[y]:
                row.extend([p or (0, 0, 0, 0)] * scale)
        out.extend([row] * scale)
    return out


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    drawn = {"assay": assay(), "store": store()}
    for name, canvas in drawn.items():
        write_png(os.path.join(OUT_DIR, name + ".png"), pixels([canvas]))
    if len(sys.argv) > 1:
        write_png(sys.argv[1], pixels(list(drawn.values()), 8))
