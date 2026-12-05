"""Draws the inventory icons and the paper doll's slot frame as PNGs.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_items.py

Writes assets/sprites/items/<name>.png (16x16 each) and
assets/sprites/items/slot.png (20x20). Tool icons are named after their id
in data/tools.json, so a new tool just needs an icon here with the same name.
Pass a path as the first argument to also write a preview sheet there.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402
from generate_tent import inside, tent  # noqa: E402
from generate_sluice import frame as sluice_frame  # noqa: E402
from generate_rocker import frame as rocker_frame  # noqa: E402
from generate_mule import frame as mule_frame  # noqa: E402
from generate_long_tom import frame as long_tom_frame  # noqa: E402
from generate_coyote_hole import frame as coyote_frame  # noqa: E402
from generate_water_wheel import frame as wheel_frame  # noqa: E402

SIZE = 16
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "items")

OUTLINE = (40, 28, 20, 255)
WOOD = (150, 110, 62, 255)
WOOD_DARK = (104, 72, 40, 255)


def rgb(r, g, b):
    return (r, g, b, 255)


class Canvas:
    def __init__(self, size=SIZE):
        self.size = size
        self.px = [[None] * size for _ in range(size)]

    def set(self, x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.size and 0 <= y < self.size:
            self.px[y][x] = c

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(self.size):
            for x in range(self.size):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                    self.px[y][x] = c

    def poly(self, points, c):
        for y in range(self.size):
            for x in range(self.size):
                if inside(points, x, y):
                    self.px[y][x] = c

    def line(self, x0, y0, x1, y1, c, thick=1):
        steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for i in range(steps + 1):
            x = x0 + (x1 - x0) * i / steps
            y = y0 + (y1 - y0) * i / steps
            self.set(x, y, c)
            if thick > 1:
                self.set(x + 1, y, c)

    def outline(self, c=OUTLINE):
        marks = []
        for y in range(self.size):
            for x in range(self.size):
                if self.px[y][x] is not None:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < self.size and 0 <= ny < self.size and self.px[ny][nx] not in (None, c):
                        marks.append((x, y))
                        break
        for x, y in marks:
            self.px[y][x] = c
        return self


# --- tools -------------------------------------------------------------------

def pan(rim, dish, riffles=None, load=None):
    c = Canvas()
    c.ellipse(8, 9, 7.5, 4.5, rim)
    c.ellipse(8, 9.6, 5.2, 3.0, dish)
    for x, y in ((3, 7), (4, 6), (5, 6)):
        c.set(x, y, rgb(235, 235, 240))  # shine on the rim
    if riffles:
        for y in (9, 11):
            for x in range(5, 12):
                if (x + y) % 2 == 0:
                    c.set(x, y, riffles)
    if load:
        c.ellipse(8, 10.2, 3.8, 1.9, load)
        for x, y in ((6, 10), (9, 9), (10, 11), (7, 11)):
            c.set(x, y, rgb(255, 214, 70))  # gold specks
    return c.outline()


def shovel(blade, blade_dark):
    c = Canvas()
    c.line(13, 2, 7, 9, WOOD, thick=2)
    c.line(11.5, 1.5, 14.5, 1.5, WOOD_DARK)  # T grip
    c.poly([(5, 8), (10, 11), (6, 15.5), (1, 12)], blade)
    c.poly([(7.5, 9.5), (10, 11), (6, 15.5), (5, 13)], blade_dark)
    c.set(4, 11, rgb(235, 238, 242))
    return c.outline()


def pickaxe():
    c = Canvas()
    c.line(3, 14, 11, 4, WOOD, thick=2)  # handle
    head = rgb(140, 142, 150)
    # curved iron head across the top of the handle
    c.line(4, 4, 8, 2.5, head, thick=2)
    c.line(8, 2.5, 12, 3, head, thick=2)
    c.line(12, 3, 15, 6, head)
    c.set(3, 5, head)
    c.set(5, 3, rgb(220, 222, 228))  # shine
    c.set(9, 2, rgb(220, 222, 228))
    return c.outline()


def dry_wash_blanket():
    c = Canvas()
    wool = rgb(176, 58, 46)
    wool_dark = rgb(132, 40, 34)
    c.poly([(1, 6), (15, 4), (15, 13), (1, 14)], wool)
    for x in range(1, 16):  # two dark stripes, Hudson's-blanket style
        c.set(x, 7 - x * 0.14, wool_dark)
        c.set(x, 11 - x * 0.07, wool_dark)
    for x, y in ((6, 9), (8, 9), (10, 10), (7, 10), (9, 8)):
        c.set(x, y, rgb(150, 118, 78))  # dirt being winnowed
    c.set(8, 9, rgb(255, 214, 70))  # a speck of gold
    return c.outline()


def rocker_icon():
    c = Canvas()
    c.px = [row[:] for row in rocker_frame(0.0)]
    return c


def mule_icon():
    """The front of the mule (head, ears and pack), cropped to 16x16."""
    c = Canvas()
    full = mule_frame(0)
    c.px = [row[7:23] for row in full[2:18]]
    return c


def long_tom_icon():
    c = Canvas()
    c.px = [row[:] for row in long_tom_frame(0)]
    return c


def coyote_hole_kit():
    c = Canvas()
    c.px = [row[:] for row in coyote_frame(0)]
    return c


def water_wheel_icon():
    c = Canvas()
    c.px = [row[:] for row in wheel_frame(0)]
    return c


def sluice_line():
    """Two sluice boxes linked end to end, stepping down."""
    c = Canvas()
    box = sluice_frame(0)
    for i, (ox, oy) in enumerate(((-3, -3), (5, 3))):
        for y in range(16):
            for x in range(4, 12):
                p = box[y][x]
                tx, ty = x + ox, y + oy
                if p is not None and 0 <= tx < 16 and 0 <= ty < 16 and (i == 1 or c.px[ty][tx] is None):
                    c.px[ty][tx] = p
    return c


def quicksilver_kit():
    """A wrought-iron quicksilver flask with a bead of quicksilver beside it."""
    c = Canvas()
    iron, iron_dark, iron_lit = rgb(78, 80, 90), rgb(54, 56, 64), rgb(132, 136, 148)
    c.poly([(4, 6), (11, 6), (12, 8), (12, 14), (3, 14), (3, 8)], iron)
    c.poly([(9, 7), (11, 7), (12, 9), (12, 14), (9, 14)], iron_dark)
    c.line(4, 8, 4, 12, iron_lit)
    c.poly([(6, 2), (9, 2), (9, 6), (6, 6)], iron)          # neck
    c.poly([(5.5, 1), (9.5, 1), (9.5, 2.5), (5.5, 2.5)], rgb(160, 120, 70))  # plug
    c.line(4, 10, 11, 10, iron_dark)                        # band
    c.set(13, 13, rgb(210, 216, 226))                       # a bead of quicksilver
    c.set(14, 13, rgb(170, 176, 188))
    c.set(13, 12, rgb(244, 248, 252))
    return c.outline()


def arrastra_icon():
    """The arrastra's stone floor, centre post, sweep arm and drag stone."""
    c = Canvas()
    stone, stone_dark, quartz = rgb(150, 144, 132), rgb(118, 112, 102), rgb(236, 232, 222)
    c.ellipse(8, 11, 7.5, 4.5, stone)
    for x, y in ((3, 10), (6, 13), (11, 9), (12, 13), (9, 12)):
        c.set(x, y, stone_dark)
    for x, y in ((5, 11), (10, 11), (13, 11)):
        c.set(x, y, quartz)
    c.line(7, 3, 7, 11, rgb(110, 76, 42))                  # post
    c.line(8, 3, 8, 11, rgb(150, 108, 62))
    c.line(8, 4, 15, 7, rgb(140, 100, 58))                 # sweep arm
    c.line(12, 6, 12, 11, rgb(70, 70, 78))                 # chain
    c.poly([(10.5, 11), (14.5, 11), (14.5, 14), (10.5, 14)], rgb(96, 92, 88))  # drag stone
    c.set(11, 11, rgb(136, 132, 126))
    return c.outline()


def rations():
    """A tied flour sack with a slab of salt pork and a tin of beans."""
    c = Canvas()
    sack, sack_dark, tie = rgb(230, 222, 200), rgb(196, 186, 160), rgb(150, 112, 64)
    c.poly([(2, 4), (9, 4), (10, 14), (1, 14)], sack)
    c.poly([(7, 5), (9, 5), (10, 14), (7, 14)], sack_dark)
    c.poly([(4, 1), (7, 1), (8, 4), (3, 4)], sack_dark)
    c.line(3, 4, 8, 4, tie)
    c.set(4, 8, rgb(150, 140, 120))
    c.set(5, 9, rgb(150, 140, 120))              # FLOUR stencil, a smudge of it
    # salt pork: a pink slab with a fat stripe
    c.poly([(9, 9), (15, 9), (15, 12), (9, 12)], rgb(206, 120, 112))
    c.line(9, 10, 15, 10, rgb(240, 222, 210))
    # tin of beans
    c.poly([(11, 12), (15, 12), (15, 15), (11, 15)], rgb(156, 158, 166))
    c.line(11, 13, 15, 13, rgb(168, 56, 42))
    return c.outline()


def fresh_food():
    """Potatoes and an onion with its green top."""
    c = Canvas()
    potato, potato_dark, eye = rgb(184, 140, 88), rgb(150, 108, 62), rgb(110, 76, 42)
    c.ellipse(5, 11, 4.5, 3.2, potato)
    c.ellipse(11.5, 12.5, 3.8, 2.8, potato_dark)
    c.ellipse(11, 12, 3.2, 2.2, potato)
    for x, y in ((3, 10), (6, 12), (11, 12)):
        c.set(x, y, eye)
    # the onion behind, with its green shoots
    c.ellipse(9, 6, 3.4, 3.4, rgb(214, 150, 96))
    c.ellipse(8.5, 5.5, 2.2, 2.4, rgb(236, 180, 120))
    c.line(9, 3, 8, 0, rgb(90, 150, 70))
    c.line(10, 3, 12, 0, rgb(110, 170, 80))
    return c.outline()


def ditch_and_flume():
    """A short wooden flume on a trestle, water running along it."""
    c = Canvas()
    wood, wood_dark = rgb(166, 120, 72), rgb(110, 74, 40)
    water, streak = rgb(64, 120, 186), rgb(160, 202, 236)
    c.line(4, 11, 4, 15, wood_dark)  # trestle legs
    c.line(11, 9, 11, 14, wood_dark)
    c.poly([(0, 6), (16, 3), (16, 9), (0, 12)], wood)
    c.poly([(0, 7.5), (16, 4.5), (16, 7.5), (0, 10.5)], water)
    for x, y in ((3, 8), (8, 7), (13, 6)):
        c.set(x, y, streak)
    c.line(0, 12, 16, 9, wood_dark)
    return c.outline()


def hand_lens():
    c = Canvas()
    c.line(9, 9, 14, 14, WOOD_DARK, thick=2)
    c.ellipse(6.5, 6.5, 5.5, 5.5, rgb(200, 160, 60))
    c.ellipse(6.5, 6.5, 3.8, 3.8, rgb(168, 208, 228))
    for x, y in ((4, 4), (5, 4), (4, 5)):
        c.set(x, y, rgb(240, 250, 255))
    return c.outline()


def classifier():
    c = Canvas()
    c.poly([(1, 2), (15, 2), (15, 14), (1, 14)], WOOD)
    c.poly([(3, 4), (13, 4), (13, 12), (3, 12)], rgb(70, 62, 56))
    for i in range(3, 13):
        for j in range(4, 12):
            if i % 2 == 1 or j % 2 == 0:
                c.set(i, j, rgb(176, 176, 182))  # the mesh
    for x in range(1, 15):
        c.set(x, 13, WOOD_DARK)
    return c.outline()


def bucket(c, dx=0, dy=0, metal=rgb(156, 158, 166), dark=rgb(112, 114, 124), dirt=None):
    c.poly([(3 + dx, 6 + dy), (13 + dx, 6 + dy), (12 + dx, 15 + dy), (4 + dx, 15 + dy)], metal)
    c.poly([(9 + dx, 6 + dy), (13 + dx, 6 + dy), (12 + dx, 15 + dy), (9 + dx, 15 + dy)], dark)
    for x in range(4 + dx, 13 + dx):
        c.set(x, 9 + dy, dark)
        c.set(x, 13 + dy, dark)
    c.ellipse(8 + dx, 6 + dy, 5, 1.3, dirt or rgb(60, 60, 66))


def handle(c, dx=0, dy=0):
    """Wire handle, drawn after the outline so it stays thin."""
    for x, y in ((3, 5), (3, 4), (4, 3), (5, 2), (6, 2), (7, 1), (8, 1), (9, 1), (10, 2), (11, 2), (12, 3), (13, 4), (13, 5)):
        c.set(x + dx, y + dy, rgb(58, 58, 64))


def extra_buckets():
    c = Canvas()
    bucket(c, -2, -1, rgb(130, 132, 140), rgb(96, 98, 108))
    bucket(c, 2, 1)
    c.outline()
    handle(c, 2, 1)
    return c


def wheelbarrow():
    c = Canvas()
    c.line(0, 5, 4, 7, WOOD_DARK)  # handles
    c.poly([(2, 5), (14, 5), (12, 10), (4, 10)], rgb(170, 62, 46))
    c.poly([(9, 5), (14, 5), (12, 10), (9, 10)], rgb(132, 44, 34))
    c.ellipse(8, 5.3, 6, 1.1, rgb(96, 34, 26))
    c.line(5, 10, 4, 14, WOOD_DARK)  # leg
    c.ellipse(11.5, 12.5, 2.8, 2.8, rgb(58, 44, 34))
    c.set(11, 12, rgb(150, 150, 150))
    return c.outline()


def sluice_icon():
    c = Canvas()
    c.px = [row[:] for row in sluice_frame(0)]
    return c


def concentrate():
    """A pan of black sand from the sluice, glittering with gold."""
    c = pan(rgb(196, 196, 202), rgb(156, 156, 164), load=rgb(40, 36, 38))
    for x, y in ((5, 9), (8, 10), (11, 10), (6, 11), (9, 9), (7, 10), (10, 11)):
        c.set(x, y, rgb(255, 214, 70))
    return c


def tent_icon():
    c = Canvas()
    c.px = [row[:] for row in tent(True)]
    return c


# --- resources ---------------------------------------------------------------

def gold():
    c = Canvas()
    for bx, by, r in ((7, 9, 4.2), (10.5, 8, 3.3), (5, 10.5, 3), (9, 11.5, 3)):
        c.ellipse(bx, by, r, r * 0.85, rgb(232, 190, 58))
    for bx, by, r in ((10, 11, 2.5), (12, 9, 1.6)):
        c.ellipse(bx, by, r, r * 0.8, rgb(184, 134, 30))
    for x, y in ((6, 7), (7, 6), (5, 8), (10, 6)):
        c.set(x, y, rgb(255, 244, 160))
    return c.outline()


def paydirt():
    c = Canvas()
    bucket(c, dirt=rgb(116, 82, 48))
    for x, y in ((6, 6), (9, 5), (11, 6)):
        c.set(x, y, rgb(84, 58, 34))
    c.outline()
    handle(c)
    return c


def pan_load():
    return pan(rgb(190, 190, 196), rgb(150, 150, 158), load=rgb(52, 46, 46))


def cash():
    c = Canvas()
    for i, y in enumerate((12.5, 10.5, 8.5, 6.5)):
        c.ellipse(8, y + 1, 6, 2.2, rgb(150, 150, 156))
        c.ellipse(8, y, 6, 2.2, rgb(204, 204, 210) if i < 3 else rgb(222, 222, 228))
    c.set(8, 6, rgb(130, 130, 136))
    c.set(7, 6, rgb(130, 130, 136))
    c.set(9, 6, rgb(130, 130, 136))
    return c.outline()


# --- future equipment (shown as faint placeholders for now) -----------------

def hat():
    c = Canvas()
    c.ellipse(8, 11, 7.5, 2.4, rgb(98, 64, 36))
    c.poly([(4, 4), (12, 4), (12.5, 11), (3.5, 11)], rgb(122, 82, 48))
    c.ellipse(8, 4.2, 4, 1.4, rgb(140, 98, 60))
    for x in range(4, 13):
        c.set(x, 9, rgb(58, 40, 26))
    return c.outline()


def coat():
    c = Canvas()
    red, dark = rgb(184, 64, 46), rgb(138, 44, 32)
    c.poly([(4, 2), (12, 2), (15, 7), (13, 9), (12, 7), (12, 15), (4, 15), (4, 7), (3, 9), (1, 7)], red)
    for x in range(1, 16, 3):
        for y in range(2, 16):
            if c.px[y][x] == red:
                c.set(x, y, dark)
    for y in range(3, 16, 3):
        for x in range(1, 16):
            if c.px[y][x] == red:
                c.set(x, y, dark)
    c.poly([(6, 2), (8, 5), (10, 2)], rgb(226, 172, 124))  # collar opening
    return c.outline()


def boots():
    c = Canvas()
    for dx in (0, 6):
        c.poly([(2 + dx, 3), (6 + dx, 3), (6 + dx, 11), (9 + dx, 12), (9 + dx, 14), (2 + dx, 14)], rgb(92, 60, 36))
        for x in range(2 + dx, 9 + dx):
            c.set(x, 14, rgb(52, 36, 24))
        c.set(3 + dx, 4, rgb(130, 90, 56))
    return c.outline()


# --- slot frame ---------------------------------------------------------------

def slot():
    s = 20
    c = Canvas(s)
    for y in range(s):
        for x in range(s):
            if x in (0, s - 1) or y in (0, s - 1):
                col = OUTLINE
            elif x == 1 or y == 1:
                col = rgb(74, 54, 36)  # shaded bevel (inset sits low)
            elif x == s - 2 or y == s - 2:
                col = rgb(170, 134, 92)  # lit bevel
            else:
                col = rgb(118, 92, 66)  # inset
            c.px[y][x] = col
    return c


ICONS = {
    "tin_pan": lambda: pan(rgb(196, 196, 202), rgb(156, 156, 164)),
    "steel_pan": lambda: pan(rgb(132, 144, 160), rgb(96, 108, 124)),
    "riffled_pan": lambda: pan(rgb(132, 144, 160), rgb(96, 108, 124), riffles=rgb(64, 72, 86)),
    "shovel": lambda: shovel(rgb(150, 150, 156), rgb(108, 108, 116)),
    "steel_shovel": lambda: shovel(rgb(170, 186, 206), rgb(118, 134, 158)),
    "pickaxe": pickaxe,
    "dry_wash_blanket": dry_wash_blanket,
    "hand_lens": hand_lens,
    "fine_mesh_classifier": classifier,
    "extra_buckets": extra_buckets,
    "wheelbarrow": wheelbarrow,
    "tent": tent_icon,
    "sluice_box": sluice_icon,
    "rocker": rocker_icon,
    "mule": mule_icon,
    "ditch_and_flume": ditch_and_flume,
    "long_tom": long_tom_icon,
    "coyote_hole_kit": coyote_hole_kit,
    "water_wheel": water_wheel_icon,
    "sluice_line": sluice_line,
    "quicksilver_kit": quicksilver_kit,
    "arrastra": arrastra_icon,
    "rations": rations,
    "fresh_food": fresh_food,
    "concentrate": concentrate,
    "gold": gold,
    "paydirt": paydirt,
    "pan_load": pan_load,
    "cash": cash,
    "hat": hat,
    "coat": coat,
    "boots": boots,
}


def pixels(canvas, scale=1):
    out = []
    for row in canvas.px:
        line = []
        for p in row:
            line.extend([p or (0, 0, 0, 0)] * scale)
        out.extend([line] * scale)
    return out


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    drawn = {}
    for name, draw in ICONS.items():
        drawn[name] = draw()
        write_png(os.path.join(OUT_DIR, name + ".png"), pixels(drawn[name]))
    write_png(os.path.join(OUT_DIR, "slot.png"), pixels(slot()))
    if len(sys.argv) > 1:
        # preview: every icon in a slot frame, 6 per row, at 6x
        frame = slot()
        cols, cell = 6, 20
        rows = (len(drawn) + cols - 1) // cols
        sheet = Canvas(max(cols, rows) * cell)
        for i, canvas in enumerate(drawn.values()):
            ox, oy = (i % cols) * cell, (i // cols) * cell
            for y in range(cell):
                for x in range(cell):
                    sheet.px[oy + y][ox + x] = frame.px[y][x]
            for y in range(SIZE):
                for x in range(SIZE):
                    if canvas.px[y][x] is not None and canvas.px[y][x][3] == 255:
                        sheet.px[oy + y + 2][ox + x + 2] = canvas.px[y][x]
        sheet.px = sheet.px[: rows * cell]
        sheet.px = [r[: cols * cell] for r in sheet.px]
        write_png(sys.argv[1], pixels(sheet, 6))
