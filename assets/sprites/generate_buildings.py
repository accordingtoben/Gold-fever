"""Draws the town's buildings as PNGs, one picture per town tier.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_buildings.py

Writes assets/sprites/buildings/<building>_t<tier>.png for the assay
office ("assay") and the general store ("store"), tiers 1-4. Each is 32
wide; the game draws them at 2x, so the bottom 32 rows cover the
building's 2x2 map squares and the rest rises above them (40 rows tall,
48 for the two-storey store). The town grows up through the tiers:
  1 Tent Camp      - canvas wall tents: the assayer's with a plank counter
                     and scales, the store's with its flaps rolled up over
                     shelves, barrels, crates and flour sacks.
  2 Boomtown       - log cabins: the assay office dark, sturdy and barred;
                     the store honey-coloured with a porch and red door.
  3 Settlement     - painted clapboard frame buildings: a white assay
                     office with green shutters, a false-front store with
                     an awning over the boardwalk.
  4 Prospector's   - brick and iron: a fireproof brick assay office and
    Claim            bank with iron shutters, a two-storey painted store
                     with a balcony over the boardwalk.
Pass a path as the first argument to also write a preview of them all.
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
    for x in range(c.w):
        for y in (c.h - 2, c.h - 1):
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


# --- tier 2: log cabins ---------------------------------------------------------

def assay_t2():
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


def store_t2():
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




# --- more shared parts --------------------------------------------------------

CANVAS_LIGHT = rgb(232, 222, 194)
CANVAS_MID = rgb(208, 194, 160)
CANVAS_DARK = rgb(170, 154, 120)
INTERIOR = rgb(46, 34, 26)


def wall_tent(c, x0, x1, apex_y, eave_y, base_y):
    """A canvas wall tent seen from the front: sloped roof to the eaves,
    straight walls, seams, and a ridge pole poking out the top."""
    mid = (x0 + x1 + 1) / 2
    c.poly([(mid, apex_y), (x1 + 1.5, eave_y), (x1 + 1, base_y + 1), (x0, base_y + 1), (x0 - 0.5, eave_y)], CANVAS_MID)
    for y in range(apex_y, base_y + 1):
        for x in range(x0 - 1, x1 + 2):
            col = c.get(x, y)
            if col != CANVAS_MID:
                continue
            if y < eave_y and x < mid:
                c.set(x, y, CANVAS_LIGHT)               # sunny side of the roof
            elif y >= eave_y and (x - x0) % 6 == 5:
                c.set(x, y, CANVAS_DARK)                # seams in the wall
    for x in range(x0 - 1, x1 + 2):
        if c.get(x, eave_y) is not None:
            c.set(x, eave_y, CANVAS_DARK)               # eave line
    c.set(int(mid), apex_y - 1, rgb(110, 76, 44))       # ridge pole end
    c.set(int(mid) - 1, apex_y - 1, rgb(110, 76, 44))
    for x in range(x0, x1 + 1, 4):
        c.set(x, base_y + 1, rgb(110, 76, 44))          # stakes


def barrel(c, x0, y0, x1, y1):
    c.rect(x0, y0, x1, y1, OUTLINE)
    c.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, rgb(112, 70, 40))
    c.rect(x0 + 2, y0 + 1, x0 + 2, y1 - 1, rgb(140, 94, 56))
    for x in range(x0 + 1, x1):
        c.set(x, y0 + 2, rgb(70, 70, 78))
        c.set(x, y1 - 2, rgb(70, 70, 78))


def crate(c, x0, y0, x1, y1):
    c.rect(x0, y0, x1, y1, OUTLINE)
    c.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, rgb(214, 178, 112))
    n = min(x1 - x0, y1 - y0) - 1
    for i in range(n):
        c.set(x0 + 1 + i, y0 + 1 + i, rgb(150, 112, 64))
        c.set(x1 - 1 - i, y0 + 1 + i, rgb(150, 112, 64))


def sack(c, x0, y0):
    """A tied flour sack, 4 wide and 5 tall."""
    c.rect(x0, y0 + 1, x0 + 3, y0 + 4, rgb(230, 222, 200))
    c.set(x0 + 1, y0, rgb(200, 190, 164))
    c.set(x0 + 2, y0, rgb(200, 190, 164))
    c.set(x0 + 1, y0 + 1, rgb(150, 112, 64))           # the tie
    c.set(x0 + 2, y0 + 1, rgb(150, 112, 64))
    c.set(x0 + 3, y0 + 3, rgb(196, 186, 160))


def clapboard(c, x0, x1, y0, y1, light, dark):
    """Painted horizontal boards: two rows of paint, one of shadow."""
    for y in range(y0, y1 + 1):
        col = dark if (y - y0) % 3 == 2 else light
        for x in range(x0, x1 + 1):
            c.set(x, y, col)


def brick(c, x0, x1, y0, y1):
    """Red brick: courses 3 rows tall, mortar between, staggered joints."""
    for y in range(y0, y1 + 1):
        course = (y - y0) // 3
        for x in range(x0, x1 + 1):
            if (y - y0) % 3 == 2:
                col = rgb(176, 160, 140)                        # mortar
            elif (x + (course % 2) * 3) % 6 == 0:
                col = rgb(176, 160, 140)
            else:
                col = rgb(156, 72, 52) if (x * 7 + course * 5) % 9 else rgb(128, 56, 40)
                if (y - y0) % 3 == 0 and (x + course) % 5 == 1:
                    col = rgb(178, 90, 66)                      # lit brick
            c.set(x, y, col)


def boardwalk(c, x0, x1, y0, y1):
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            c.set(x, y, rgb(150, 112, 70) if (x // 3 + y) % 2 else rgb(126, 92, 56))


def sash_window(c, x0, y0, x1, y1, frame, shutters=None):
    """Painted frame, four panes, optional shutters either side."""
    c.rect(x0, y0, x1, y1, frame)
    c.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, rgb(92, 118, 138))
    c.set(x0 + 1, y0 + 1, rgb(196, 216, 230))
    mx, my = (x0 + x1) // 2, (y0 + y1) // 2
    for y in range(y0 + 1, y1):
        c.set(mx, y, frame)
    for x in range(x0 + 1, x1):
        c.set(x, my, frame)
    if shutters:
        for y in range(y0, y1 + 1):
            c.set(x0 - 1, y, shutters)
            c.set(x1 + 1, y, shutters)


def scales_sign(c, x, y):
    """A tiny hanging sign with a gold balance on it (7x4 at x, y)."""
    c.rect(x, y, x + 6, y + 3, rgb(60, 44, 30))
    c.rect(x + 1, y + 1, x + 5, y + 2, rgb(214, 190, 140))
    c.set(x + 3, y + 1, rgb(200, 150, 40))
    c.set(x + 1, y + 2, rgb(240, 200, 70))
    c.set(x + 5, y + 2, rgb(240, 200, 70))


# --- tier 1: canvas tents -----------------------------------------------------

def assay_t1():
    c = Canvas()
    shadow(c)
    wall_tent(c, 3, 26, 9, 21, 36)
    # front flap open, tied back: dark inside
    c.poly([(15, 14), (20, 36.5), (10, 36.5)], INTERIOR)
    c.poly([(15, 14), (10, 36.5), (8, 36.5), (13, 18)], CANVAS_DARK)
    c.poly([(15, 14), (20, 36.5), (22, 36.5), (17, 18)], CANVAS_DARK)
    c.set(10, 26, rgb(110, 76, 44))                     # flap ties
    c.set(20, 26, rgb(110, 76, 44))
    # plank counter on two barrels out front, gold scales on top
    c.rect(18, 30, 30, 31, rgb(150, 110, 66))
    c.rect(18, 32, 30, 32, rgb(104, 72, 40))
    for x0 in (19, 27):
        c.rect(x0, 33, x0 + 2, 37, rgb(112, 70, 40))
        c.set(x0, 35, rgb(70, 70, 78))
        c.set(x0 + 1, 35, rgb(70, 70, 78))
        c.set(x0 + 2, 35, rgb(70, 70, 78))
    c.rect(24, 25, 24, 29, rgb(60, 60, 66))             # balance post
    c.rect(21, 26, 27, 26, rgb(60, 60, 66))             # beam
    c.rect(20, 28, 22, 29, rgb(220, 180, 70))           # pans
    c.rect(26, 28, 28, 29, rgb(220, 180, 70))
    c.set(21, 27, rgb(60, 60, 66))
    c.set(27, 27, rgb(60, 60, 66))
    # a board nailed to a stake: ASSAY in painted dots
    c.rect(2, 22, 8, 25, rgb(186, 150, 98))
    for x in range(3, 8):
        c.set(x, 23, rgb(70, 46, 28))
    c.rect(5, 26, 5, 34, rgb(110, 76, 44))
    c.outline()
    return c


def store_t1():
    c = Canvas()
    shadow(c)
    wall_tent(c, 2, 29, 8, 19, 36)
    # the whole front rolled up: shelves of goods inside
    c.rect(6, 22, 25, 36, INTERIOR)
    c.rect(5, 20, 26, 21, CANVAS_DARK)                  # rolled-up flap
    c.rect(5, 20, 26, 20, CANVAS_LIGHT)
    for y in (26, 31):
        c.rect(7, y, 24, y, rgb(126, 88, 50))           # shelf boards
    goods = [rgb(168, 56, 42), rgb(92, 118, 138), rgb(214, 190, 140), rgb(90, 120, 70), rgb(220, 180, 70)]
    for i, x in enumerate(range(8, 24, 3)):
        c.rect(x, 24, x + 1, 25, goods[i % len(goods)])  # tins and jars
        c.rect(x + 1, 29, x + 2, 30, goods[(i + 2) % len(goods)])
    # a barrel, crates and flour sacks out front
    barrel(c, 1, 30, 6, 37)
    crate(c, 21, 31, 27, 37)
    crate(c, 23, 26, 28, 31)
    sack(c, 8, 33)
    sack(c, 12, 33)
    sack(c, 10, 29)
    c.outline()
    return c


# --- tier 3: painted clapboard frame buildings --------------------------------

def assay_t3():
    c = Canvas()
    shadow(c)
    white, white_dark = rgb(226, 222, 208), rgb(184, 180, 166)
    green = rgb(62, 104, 76)
    # brick chimney behind the roof
    brick(c, 24, 28, 1, 12)
    c.rect(23, 0, 29, 1, rgb(110, 106, 100))
    # walls and the front gable, all clapboard
    clapboard(c, 2, 28, 17, 36, white, white_dark)
    gable = [(15.5, 5), (1, 17), (30, 17)]
    for y in range(c.h):
        for x in range(c.w):
            if inside(gable, x, y):
                c.px[y][x] = white_dark if (y - 5) % 3 == 2 else white
    # grey shingle roof edges along the gable
    for i in range(15):
        for t in range(3):
            col = rgb(96, 100, 110) if t else rgb(136, 140, 150)
            c.set(15 - i - t, 4 + i, col)
            c.set(16 + i + t, 4 + i, col)
    c.rect(0, 18, 31, 18, rgb(80, 84, 94))               # eave
    # corner boards and a half-round attic window
    for y in range(18, 37):
        c.set(2, y, rgb(240, 238, 228))
        c.set(28, y, rgb(240, 238, 228))
    sash_window(c, 13, 10, 18, 14, rgb(240, 238, 228))
    # panelled door with a transom, a shuttered window, the scales sign
    c.rect(4, 23, 11, 36, rgb(240, 238, 228))
    c.rect(5, 26, 10, 36, green)
    c.rect(5, 24, 10, 24, rgb(92, 118, 138))             # transom
    c.rect(6, 28, 9, 31, rgb(48, 84, 60))                # panels
    c.rect(6, 33, 9, 35, rgb(48, 84, 60))
    c.set(9, 32, rgb(220, 190, 90))
    sash_window(c, 16, 23, 24, 31, rgb(240, 238, 228), shutters=green)
    scales_sign(c, 16, 19)
    # stone steps
    c.rect(3, 37, 12, 37, rgb(140, 136, 128))
    c.outline()
    return c


def store_t3():
    c = Canvas()
    shadow(c)
    paint, paint_dark = rgb(206, 170, 96), rgb(168, 134, 70)    # ochre
    trim = rgb(110, 50, 36)                                      # oxblood
    # the false front: a tall square facade hiding the roof behind it
    clapboard(c, 1, 30, 2, 33, paint, paint_dark)
    c.rect(0, 1, 31, 2, trim)                                    # cornice
    for x in range(1, 31, 3):
        c.set(x, 3, trim)                                        # brackets
    # painted sign board across the top
    c.rect(4, 6, 27, 11, rgb(236, 226, 196))
    c.rect(4, 6, 27, 6, trim)
    c.rect(4, 11, 27, 11, trim)
    for x in range(6, 26, 2):
        c.set(x, 8, trim)                                        # letters
        c.set(x + (x // 2) % 2, 9, trim)
    # awning over the boardwalk on posts
    c.poly([(-0.5, 18), (32, 18), (32, 21), (-0.5, 21)], rgb(150, 92, 64))
    for x in range(0, 32, 2):
        c.set(x, 21, rgb(118, 70, 48))
        c.set(x, 18, rgb(178, 118, 86))
    for x in (1, 30):
        c.rect(x, 22, x, 35, rgb(240, 238, 228))
    # big display windows full of goods and a glazed double door
    for x0 in (3, 20):
        sash_window(c, x0, 23, x0 + 8, 31, trim)
        c.rect(x0 + 1, 29, x0 + 7, 30, rgb(168, 56, 42) if x0 == 3 else rgb(90, 120, 70))
        c.set(x0 + 2, 28, rgb(220, 180, 70))
        c.set(x0 + 6, 28, rgb(214, 190, 140))
    c.rect(13, 23, 18, 34, trim)
    c.rect(14, 24, 15, 29, rgb(92, 118, 138))
    c.rect(17, 24, 17, 29, rgb(92, 118, 138))
    c.rect(14, 30, 17, 34, rgb(140, 64, 46))
    c.set(16, 30, trim)
    boardwalk(c, 0, 31, 35, 37)
    barrel(c, 25, 30, 29, 36)
    c.outline()
    return c


# --- tier 4: brick and iron -------------------------------------------------

def assay_t4():
    c = Canvas()
    shadow(c)
    iron, iron_lit = rgb(52, 54, 60), rgb(84, 88, 96)
    stone, stone_dark = rgb(196, 188, 170), rgb(150, 142, 126)
    # a flat-roofed brick block with a stone cornice and parapet
    brick(c, 2, 29, 5, 35)
    c.rect(1, 2, 30, 5, stone)
    c.rect(1, 5, 30, 5, stone_dark)
    for x in range(2, 30, 3):
        c.set(x, 6, stone_dark)                                   # dentils
    c.rect(11, 0, 20, 2, stone)                                   # pediment
    c.set(15, 1, rgb(220, 180, 70))                               # gilded star
    c.set(16, 1, rgb(220, 180, 70))
    # stone sign band: BANK & ASSAY in gold dots
    c.rect(3, 9, 28, 12, stone)
    for x in range(5, 27, 2):
        c.set(x, 10, rgb(190, 146, 40))
        c.set(x + 1, 11, rgb(190, 146, 40))
    # arched windows with heavy iron shutters swung open
    for x0 in (4, 22):
        c.rect(x0, 16, x0 + 5, 26, stone)
        c.rect(x0 + 1, 17, x0 + 4, 25, rgb(92, 118, 138))
        c.set(x0 + 1, 17, stone)
        c.set(x0 + 4, 17, stone)
        c.set(x0 + 2, 18, rgb(196, 216, 230))
        for y in range(16, 27):
            c.set(x0 - 1, y, iron)
            c.set(x0 + 6, y, iron)
        c.set(x0 - 1, 19, iron_lit)
        c.set(x0 + 6, 23, iron_lit)
    # tall iron double door in a stone surround, steps up to it
    c.rect(11, 15, 20, 35, stone)
    c.rect(12, 18, 19, 35, iron)
    c.rect(15, 18, 16, 35, rgb(36, 38, 44))
    for y in (21, 26, 31):
        c.rect(12, y, 19, y, iron_lit)                            # bands
    c.set(14, 27, rgb(220, 190, 90))
    c.set(17, 27, rgb(220, 190, 90))
    c.rect(12, 16, 19, 17, rgb(92, 118, 138))                     # fanlight
    c.rect(9, 36, 22, 36, stone)
    c.rect(8, 37, 23, 37, stone_dark)
    # gas lamp by the door
    c.rect(25, 29, 25, 37, iron)
    c.rect(24, 27, 26, 28, rgb(250, 220, 120))
    c.outline()
    return c


def store_t4():
    c = Canvas(W, 48)
    shadow(c)
    paint, paint_dark = rgb(116, 140, 128), rgb(90, 112, 102)   # sage green
    trim = rgb(236, 230, 210)
    # a two-storey false front
    clapboard(c, 1, 30, 3, 42, paint, paint_dark)
    c.rect(0, 1, 31, 3, trim)                                   # cornice
    for x in range(1, 31, 3):
        c.set(x, 4, trim)
    c.rect(12, 0, 19, 1, trim)                                  # name pediment
    # sign board under the cornice
    c.rect(4, 6, 27, 10, rgb(150, 56, 42))
    for x in range(6, 26, 2):
        c.set(x, 8, rgb(240, 220, 160))
    # upstairs: three tall windows onto the balcony
    for x0 in (3, 13, 23):
        sash_window(c, x0, 13, x0 + 5, 21, trim)
    # balcony with railings on posts over the boardwalk
    c.rect(0, 22, 31, 23, rgb(150, 112, 70))
    c.rect(0, 24, 31, 24, rgb(104, 72, 40))
    c.rect(0, 18, 31, 18, trim)                                 # handrail
    for x in range(0, 32, 2):
        c.rect(x, 19, x, 21, trim)                              # balusters
    for x in (1, 15, 30):
        c.rect(x, 25, x, 43, trim)                              # posts
    # ground floor: big display windows and a glazed door
    for x0 in (3, 19):
        sash_window(c, x0, 28, x0 + 9, 37, trim)
        c.rect(x0 + 1, 35, x0 + 8, 36, rgb(220, 180, 70) if x0 == 3 else rgb(168, 56, 42))
        c.set(x0 + 3, 34, rgb(92, 118, 138))
        c.set(x0 + 6, 34, rgb(214, 190, 140))
    c.rect(13, 30, 18, 42, rgb(70, 46, 28))
    c.rect(14, 31, 17, 35, rgb(92, 118, 138))
    c.rect(14, 37, 17, 42, rgb(98, 66, 40))
    c.set(17, 38, rgb(220, 190, 90))
    boardwalk(c, 0, 31, 43, 45)
    crate(c, 24, 38, 29, 44)
    c.outline()
    return c


# --- writing them out -----------------------------------------------------------

BUILDINGS = {
    "assay": [assay_t1, assay_t2, assay_t3, assay_t4],
    "store": [store_t1, store_t2, store_t3, store_t4],
}


def preview(canvases, scale, gap=4):
    """Every picture side by side, bottoms lined up."""
    h = max(cv.h for cv in canvases)
    out = []
    for y in range(h):
        row = []
        for i, cv in enumerate(canvases):
            if i:
                row.extend([(0, 0, 0, 0)] * gap * scale)
            yy = y - (h - cv.h)
            for x in range(cv.w):
                p = cv.px[yy][x] if yy >= 0 else None
                row.extend([p or (0, 0, 0, 0)] * scale)
        out.extend([row] * scale)
    return out


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    drawn = []
    for name, tiers in BUILDINGS.items():
        for tier, draw in enumerate(tiers, start=1):
            canvas = draw()
            write_png(os.path.join(OUT_DIR, "%s_t%d.png" % (name, tier)), preview([canvas], 1))
            drawn.append(canvas)
    if len(sys.argv) > 1:
        write_png(sys.argv[1], preview(drawn, 6))
