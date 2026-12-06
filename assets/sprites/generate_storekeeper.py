"""Draws the general store keeper's talking portrait for the intro window.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_storekeeper.py

Writes assets/sprites/storekeeper.png: a sheet of 6 frames, 56x56 each, in
one row. Frames 0-2 have his eyes open with the mouth closed, half open and
wide open; frames 3-5 are the same with his eyes shut (a blink). So the
frame is mouth + 3 * blink. He's a portly old shopkeeper behind his counter:
green eyeshade, round spectacles, grey mutton chops and a handlebar
moustache, white shirt, brown vest and a red bow tie, with shelves of goods
behind him. Pass a path as the first argument to also write a 4x preview.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

W = H = 56
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "storekeeper.png")

OUTLINE = (43, 29, 20)
WALL = (122, 88, 56)
WALL_DARK = (106, 76, 48)
SHELF = (84, 58, 34)
SHELF_LIT = (140, 100, 60)
SKIN = (230, 176, 128)
SKIN_SHADE = (190, 132, 88)
NOSE = (210, 120, 96)
GREY = (196, 192, 186)
GREY_DARK = (148, 142, 136)
VISOR = (78, 160, 100)
VISOR_DARK = (46, 104, 66)
VISOR_BAND = (38, 70, 48)
GLASS_RIM = (92, 70, 40)
GLASS = (214, 232, 236)
PUPIL = (40, 32, 28)
SHIRT = (236, 232, 220)
SHIRT_SHADE = (196, 190, 176)
VEST = (100, 66, 42)
VEST_SHADE = (76, 48, 30)
BOWTIE = (170, 44, 38)
MOUTH = (96, 34, 30)
TONGUE = (196, 84, 80)
TEETH = (246, 244, 236)
BUTTON = (214, 184, 96)


class Canvas:
    def __init__(self):
        self.px = [[None] * W for _ in range(H)]

    def set(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(H):
            for x in range(W):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                    self.px[y][x] = c


def background():
    bg = [[WALL] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            if (x // 9 + y // 3) % 7 == 0 and y % 3 == 0:
                bg[y][x] = WALL_DARK  # plank grain
    goods = [
        # shelf y, items (x, width, height, colour, lid colour)
        (15, [(2, 4, 6, (60, 90, 140), (200, 200, 210)), (7, 3, 5, (170, 60, 50), (210, 180, 90)),
              (11, 5, 7, (210, 190, 140), (120, 80, 50)), (41, 4, 6, (90, 130, 70), (200, 200, 210)),
              (46, 3, 5, (210, 180, 90), (120, 80, 50)), (50, 5, 7, (150, 110, 70), (90, 60, 40))]),
        (33, [(1, 5, 7, (180, 160, 120), (120, 80, 50)), (7, 3, 4, (60, 90, 140), (200, 200, 210)),
              (44, 3, 5, (170, 60, 50), (210, 180, 90)), (48, 6, 6, (130, 130, 140), (90, 90, 100))]),
    ]
    for shelf_y, items in goods:
        for x in range(W):
            bg[shelf_y][x] = SHELF_LIT
            bg[shelf_y + 1][x] = SHELF
            bg[shelf_y + 2][x] = SHELF
        for x0, w, h, col, lid in items:
            for y in range(shelf_y - h, shelf_y):
                for x in range(x0, x0 + w):
                    if 0 <= x < W:
                        bg[y][x] = lid if y == shelf_y - h else col
            if 0 <= x0 < W:
                bg[shelf_y - h + 1][x0] = tuple(min(255, c + 40) for c in col)  # shine
    return bg


def body(c):
    # Shoulders and chest: shirt, vest panels, bow tie, buttons.
    c.ellipse(28, 60, 25, 16, SHIRT)
    for y in range(45, H):
        for x in range(W):
            if c.px[y][x] == SHIRT:
                if abs(x - 28) > 5 + (y - 45) * 0.35:
                    c.px[y][x] = VEST if x < 28 else VEST_SHADE
                elif x > 29:
                    c.px[y][x] = SHIRT_SHADE
    for y in (49, 53):
        c.set(28, y, BUTTON)
    # Neck.
    c.rect(24, 40, 32, 45, SKIN_SHADE)
    # Bow tie.
    c.rect(26, 44, 30, 46, BOWTIE)
    c.rect(23, 43, 25, 47, BOWTIE)
    c.rect(31, 43, 33, 47, BOWTIE)
    c.set(28, 45, (120, 28, 26))


def head(c, mouth, blink):
    # Face, and a bald crown that shows above the eyeshade.
    c.ellipse(28, 18, 11, 8, SKIN)
    c.ellipse(28, 28, 11.5, 13.5, SKIN)
    for y in range(H):
        for x in range(W):
            if c.px[y][x] == SKIN and x > 33:
                c.px[y][x] = SKIN_SHADE
    # Ears.
    c.ellipse(16.5, 27, 2.2, 3.2, SKIN_SHADE)
    c.ellipse(39.5, 27, 2.2, 3.2, SKIN_SHADE)
    # Mutton chops down the cheeks.
    for x0, x1 in ((17, 20), (36, 39)):
        for y in range(23, 36):
            for x in range(x0, x1 + 1):
                if c.px[y][x] in (SKIN, SKIN_SHADE) and y - 23 < 13 - abs(x - (x0 + x1) / 2) * 1.5:
                    c.px[y][x] = GREY if x < 28 else GREY_DARK
    # Green eyeshade: a band round the head and a brim casting a shadow.
    c.rect(16, 13, 40, 15, VISOR_BAND)
    for y in range(15, 20):
        half = 15 - (y - 15) * 0.4
        for x in range(int(28 - half), int(28 + half) + 1):
            c.set(x, y, VISOR if y < 18 else VISOR_DARK)
    c.rect(19, 15, 23, 15, (130, 200, 150))  # light through the visor
    c.rect(23, 11, 25, 11, (246, 206, 168))  # shine on his bald head
    c.set(22, 12, (246, 206, 168))
    # Grey hair tufts over the ears.
    c.rect(15, 16, 17, 22, GREY_DARK)
    c.rect(39, 16, 41, 22, GREY_DARK)
    # Bushy eyebrows.
    c.rect(20, 21, 25, 21, GREY)
    c.rect(31, 21, 36, 21, GREY_DARK)
    c.set(19, 22, GREY)
    c.set(37, 22, GREY_DARK)
    # Spectacles.
    for ex in (23, 33):
        c.ellipse(ex, 25, 3.6, 3.2, GLASS_RIM)
        c.ellipse(ex, 25, 2.6, 2.2, GLASS)
        if blink:
            c.rect(ex - 2, 25, ex + 1, 25, PUPIL)
        else:
            c.rect(ex - 1, 25, ex, 26, PUPIL)
            c.set(ex - 2, 24, (255, 255, 255))  # glint
    c.rect(26, 24, 29, 24, GLASS_RIM)  # bridge
    # A big round nose.
    c.rect(27, 26, 29, 29, SKIN_SHADE)
    c.ellipse(28, 30, 2.4, 1.8, NOSE)
    c.set(27, 29, (236, 150, 124))
    # The mouth, under the moustache.
    if mouth == 0:
        c.rect(25, 35, 31, 35, MOUTH)
    elif mouth == 1:
        c.rect(25, 34, 31, 36, MOUTH)
        c.rect(26, 34, 30, 34, TEETH)
    else:
        c.ellipse(28, 35.8, 3.8, 2.8, MOUTH)
        c.rect(26, 33, 30, 33, TEETH)
        c.rect(27, 37, 29, 37, TONGUE)
    # Handlebar moustache, curled up at the ends.
    c.rect(22, 31, 34, 33, GREY)
    c.rect(29, 31, 34, 33, GREY_DARK)
    c.rect(19, 30, 21, 32, GREY)
    c.rect(35, 30, 37, 32, GREY_DARK)
    c.set(18, 29, GREY)
    c.set(38, 29, GREY_DARK)
    c.set(27, 31, (220, 216, 210))
    # Chin dimple.
    c.set(28, 39, SKIN_SHADE)


def outline(c):
    out = [row[:] for row in c.px]
    for y in range(H):
        for x in range(W):
            if c.px[y][x] is not None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < W and 0 <= ny < H and c.px[ny][nx] is not None:
                    out[y][x] = OUTLINE
                    break
    c.px = out


def frame(mouth, blink):
    c = Canvas()
    body(c)
    head(c, mouth, blink)
    outline(c)
    bg = background()
    return [[(*(c.px[y][x] or bg[y][x]), 255) for x in range(W)] for y in range(H)]


def sheet(k=1):
    frames = [frame(m, b) for b in (False, True) for m in (0, 1, 2)]
    rows = []
    for y in range(H * k):
        row = []
        for f in frames:
            row += [f[y // k][x // k] for x in range(W * k)]
        rows.append(row)
    return rows


if __name__ == "__main__":
    write_png(OUT, sheet())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], sheet(4))
