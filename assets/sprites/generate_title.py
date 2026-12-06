"""Draws the title screen art as PNGs, in the game's chunky pixel style.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/sprites/generate_title.py

Writes:
  assets/sprites/title/background.png  (384x216, shown 3x on a 1152x648
      window): a river running toward you out of a sunset, the sun going
      down behind the mountains, pine hills, and a pickaxe stuck in the
      bank in front.
  assets/sprites/title/logo.png  "GOLD FEVER" in gold block letters.
Pass a path as the first argument to also write a 3x preview of the
background with the logo on it.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_miner import write_png  # noqa: E402

W, H = 384, 216
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "title")

HORIZON = 120
SUN_X, SUN_Y, SUN_R = 236, 112, 30

OUTLINE = (40, 28, 20, 255)
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def rgb(r, g, b, a=255):
    return (r, g, b, a)


# Sky, top to bottom: night blue through purple and pink to orange.
SKY = [
    (0, rgb(38, 42, 82)),
    (22, rgb(62, 52, 104)),
    (44, rgb(110, 62, 120)),
    (64, rgb(170, 78, 110)),
    (82, rgb(222, 108, 90)),
    (98, rgb(244, 150, 82)),
    (112, rgb(252, 196, 104)),
]


class Canvas:
    def __init__(self, w, h, fill=None):
        self.w, self.h = w, h
        self.px = [[fill] * w for _ in range(h)]

    def set(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[y][x]
        return None

    def line(self, x0, y0, x1, y1, c, thick=1):
        steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for i in range(steps + 1):
            t = i / steps
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            for dx in range(thick):
                for dy in range(thick):
                    self.set(round(x - thick / 2 + 0.5) + dx, round(y - thick / 2 + 0.5) + dy, c)


def dithered(y, bands, x):
    """The banded colour for row y, dithered (Bayer 4x4) across band edges."""
    for i in range(len(bands) - 1):
        y0, c0 = bands[i]
        y1, c1 = bands[i + 1]
        if y0 <= y < y1:
            t = (y - y0) / (y1 - y0)
            return c1 if t * 16 > BAYER[y % 4][x % 4] + 0.5 else c0
    return bands[-1][1] if y >= bands[-1][0] else bands[0][1]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3)) + (255,)


def ridge(x, seed, base, amp, jag):
    """A mountain or hill top line: smooth swells plus pixel jags."""
    r = random.Random(seed * 1000 + x // jag)
    y = base
    y -= amp * (0.55 * math.sin(x * 0.021 + seed) + 0.3 * math.sin(x * 0.053 + seed * 2.1)
                + 0.15 * math.sin(x * 0.11 + seed * 0.7))
    return int(y + r.randint(-1, 1))


def river_edges(y):
    """Left and right edge of the river on row y (wider as it nears you)."""
    t = (y - HORIZON) / (H - HORIZON)  # 0 at the horizon, 1 at the bottom
    center = SUN_X - 6 + 70 * math.sin(t * 2.6) * t - 40 * t * t
    half = 2 + 92 * t ** 1.6
    return center - half, center + half


def background():
    c = Canvas(W, H)
    # Sky.
    for y in range(HORIZON + 10):
        for x in range(W):
            c.px[y][x] = dithered(y, SKY, x)

    # A glow around the sun, then the sun with retro stripes cut into its
    # lower half.
    for y in range(SUN_Y - SUN_R - 18, SUN_Y + 6):
        for x in range(SUN_X - SUN_R - 22, SUN_X + SUN_R + 23):
            d = math.hypot(x - SUN_X, (y - SUN_Y) * 1.1)
            if d < SUN_R + 14 and y < HORIZON + 10:
                t = (d - SUN_R) / 14
                if t > 0 and (1 - t) * 16 > BAYER[y % 4][x % 4] + 3:
                    c.set(x, y, mix(c.get(x, y), rgb(255, 214, 120), 0.45))
    for y in range(SUN_Y - SUN_R, SUN_Y + SUN_R):
        for x in range(SUN_X - SUN_R, SUN_X + SUN_R + 1):
            if math.hypot(x - SUN_X + 0.5, y - SUN_Y + 0.5) <= SUN_R:
                dy = y - SUN_Y
                if dy > 0 and (dy // 3) % 2 == 1 and dy % 3 < 1 + dy // 10:
                    continue  # a stripe of sky shows through
                t = (y - (SUN_Y - SUN_R)) / (2 * SUN_R)
                c.set(x, y, mix(rgb(255, 244, 170), rgb(255, 150, 60), t))

    # Thin clouds lit from below.
    for cx, cy, length in ((70, 40, 60), (120, 52, 38), (300, 30, 70), (330, 58, 44), (190, 70, 30)):
        for i in range(length):
            x = cx - length // 2 + i
            thick = 3 if abs(i - length / 2) < length / 3 else 2
            for k in range(thick):
                c.set(x, cy + k, rgb(250, 170, 130) if k == thick - 1 else rgb(196, 104, 128))
        c.set(cx - length // 2 - 1, cy + 1, rgb(196, 104, 128))

    # Far mountains (cool purple), then nearer hills (darker), both covering
    # the bottom of the sun.
    for x in range(W):
        top = ridge(x, 3, 104, 16, 3)
        for y in range(top, HORIZON + 10):
            lit = y < top + 2 and abs(x - SUN_X) < 90
            c.set(x, y, rgb(150, 82, 110) if lit else rgb(104, 62, 102))
    for x in range(W):
        top = ridge(x, 7, 118, 10, 2)
        for y in range(top, HORIZON + 14):
            c.set(x, y, rgb(70, 44, 78) if y > top else rgb(92, 56, 92))

    # Pines along the hills.
    rnd = random.Random(11)
    for _ in range(70):
        x = rnd.randint(0, W - 1)
        if abs(x - SUN_X) < 14:
            continue
        base = ridge(x, 7, 118, 10, 2) + rnd.randint(2, 8)
        h = rnd.randint(7, 15)
        for k in range(h):
            half = (k * 0.42) if k % 3 else (k * 0.42 - 1)
            for dx in range(-int(half), int(half) + 1):
                c.set(x + dx, base - h + k, rgb(44, 30, 56))
        c.set(x, base, rgb(36, 24, 44))

    # The valley floor: banks of dusky grass and earth, darker toward you.
    floor_bands = [
        (HORIZON + 4, rgb(76, 62, 70)),
        (HORIZON + 22, rgb(68, 70, 58)),
        (HORIZON + 50, rgb(52, 60, 44)),
        (HORIZON + 80, rgb(40, 46, 36)),
        (H, rgb(32, 36, 30)),
    ]
    for y in range(HORIZON + 4, H):
        for x in range(W):
            c.px[y][x] = dithered(y, floor_bands, x)

    # The river, with the sun's reflection broken into ripples.
    for y in range(HORIZON + 2, H):
        left, right = river_edges(y)
        t = (y - HORIZON) / (H - HORIZON)
        mid = (left + right) / 2
        for x in range(int(left), int(right) + 1):
            water = mix(rgb(176, 90, 104), rgb(40, 52, 92), min(1.0, t * 1.4))
            c.set(x, y, water)
        # Sand at the water's edge.
        c.set(int(left) - 1, y, rgb(150, 112, 80))
        c.set(int(right) + 1, y, rgb(150, 112, 80))
        if t > 0.2:
            c.set(int(left) - 2, y, rgb(112, 86, 66))
            c.set(int(right) + 2, y, rgb(112, 86, 66))
        # Glints: short bright dashes down the middle, fewer and wider
        # further down.
        r = random.Random(y * 7)
        spread = 4 + 26 * t
        for _ in range(2 if y % 2 == 0 else 1):
            gx = mid + r.uniform(-spread, spread) * (0.4 if r.random() < 0.5 else 1.0)
            length = r.randint(2, 4 + int(10 * t))
            col = rgb(255, 228, 140) if r.random() < 0.6 - t * 0.3 else rgb(240, 150, 90)
            for i in range(length):
                xx = int(gx) - length // 2 + i
                if left + 1 < xx < right - 1:
                    c.set(xx, y, col)

    # Rocks and tufts on the banks.
    rnd = random.Random(5)
    for _ in range(40):
        y = rnd.randint(HORIZON + 10, H - 4)
        left, right = river_edges(y)
        side = rnd.choice((-1, 1))
        x = int(left - rnd.randint(4, 30)) if side < 0 else int(right + rnd.randint(4, 30))
        t = (y - HORIZON) / (H - HORIZON)
        if rnd.random() < 0.5:
            size = 1 + int(t * 4)
            for dx in range(-size, size + 1):
                for dy in range(-size // 2, 1):
                    c.set(x + dx, y + dy, rgb(84, 80, 88) if dy < 0 else rgb(60, 56, 64))
            c.set(x - size + 1, y - size // 2, rgb(200, 130, 110))  # sunset catch
        else:
            for k in range(1 + int(t * 4)):
                c.set(x + k - 1, y - k % 2 - 1, rgb(84, 100, 58))
                c.set(x + k - 1, y, rgb(62, 76, 44))

    # A mound of dug earth in the front left, a pickaxe stuck in it.
    mound_cx, mound_y = 78, 200
    for y in range(mound_y - 18, H):
        for x in range(mound_cx - 64, mound_cx + 64):
            if ((x - mound_cx) / 62) ** 2 + ((y - mound_y - 8) / 26) ** 2 <= 1.0:
                shade = rgb(112, 78, 52) if (x - mound_cx) > -(y - mound_y) * 1.5 else rgb(150, 102, 64)
                c.set(x, y, shade)
    rnd = random.Random(9)
    for _ in range(40):  # pebbles and a few flecks of gold
        x = mound_cx + rnd.randint(-50, 50)
        y = mound_y + rnd.randint(-10, 15)
        if c.get(x, y) in (rgb(112, 78, 52), rgb(150, 102, 64)):
            c.set(x, y, rgb(255, 214, 70) if rnd.random() < 0.25 else rgb(84, 62, 46))
    outline(c, {rgb(112, 78, 52), rgb(150, 102, 64)})

    pick = Canvas(W, H)
    wood, wood_dark, wood_lit = rgb(150, 110, 62), rgb(104, 72, 40), rgb(214, 150, 86)
    iron, iron_dark, iron_lit = rgb(128, 130, 140), rgb(84, 86, 98), rgb(255, 206, 150)
    # Handle: from the mound up and to the right.
    hx0, hy0, hx1, hy1 = 66, 196, 104, 104
    pick.line(hx0, hy0, hx1, hy1, wood, thick=5)
    pick.line(hx0 + 2, hy0, hx1 + 2, hy1, wood_dark, thick=2)
    pick.line(hx0 - 1, hy0 - 1, hx1 - 1, hy1 - 1, wood_lit, thick=1)  # sunlit edge
    # Iron head: a solid curve across the top of the handle, thick in the
    # middle and tapering to a point at each end.
    p0, p1, p2 = (70, 112), (hx1, 88), (142, 116)
    head = Canvas(W, H)
    for i in range(241):
        t = i / 240
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        r = 0.6 + 3.4 * math.sin(t * math.pi) ** 0.8
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                if dx * dx + dy * dy <= r * r:
                    head.set(round(x + dx), round(y + dy), iron)
    # Shade it: the underside dark, the top edge catching the sunset.
    for y in range(H):
        for x in range(W):
            if head.px[y][x] is None:
                continue
            if head.get(x, y + 1) is None or head.get(x, y + 2) is None:
                pick.set(x, y, iron_dark)
            elif head.get(x, y - 1) is None:
                pick.set(x, y, iron_lit)
            else:
                pick.set(x, y, iron)
    # The eye where the head meets the handle.
    for dx in range(-3, 4):
        for dy in range(-3, 4):
            if abs(dx) + abs(dy) < 4:
                pick.set(hx1 + dx, hy1 + dy - 6, iron_dark)
    outline(pick, None)
    for y in range(H):
        for x in range(W):
            if pick.px[y][x] is not None:
                c.px[y][x] = pick.px[y][x]

    # A gold pan leaning on the mound with a few nuggets in it.
    pan_cx, pan_cy = 140, 202
    for y in range(pan_cy - 12, pan_cy + 12):
        for x in range(pan_cx - 22, pan_cx + 22):
            d = ((x - pan_cx) / 21) ** 2 + ((y - pan_cy) / 10) ** 2
            if d <= 1.0:
                c.set(x, y, rgb(156, 160, 172) if d > 0.55 else rgb(104, 108, 122))
    for x, y in ((136, 202), (140, 204), (143, 201), (138, 205), (145, 204)):
        c.set(x, y, rgb(255, 214, 70))
        c.set(x + 1, y, rgb(214, 160, 40))
    c.set(141, 203, rgb(255, 244, 170))
    return c


def outline(c, inside_colours):
    """Dark outline around every filled pixel (or every pixel of the given
    colours) that touches an empty / other pixel."""
    w, h = c.w, c.h
    src = [row[:] for row in c.px]

    def filled(x, y):
        if not (0 <= x < w and 0 <= y < h):
            return False
        p = src[y][x]
        return p is not None if inside_colours is None else p in inside_colours

    for y in range(h):
        for x in range(w):
            if filled(x, y) or (inside_colours is not None and src[y][x] is None):
                continue
            if any(filled(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                if inside_colours is None or y < h:
                    c.px[y][x] = OUTLINE


# --- The logo ---

GLYPHS = {
    "G": [".#####.", "##...##", "##.....", "##.....", "##.####", "##...##", "##...##", "##...##", ".######"],
    "O": [".#####.", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", ".#####."],
    "L": ["##.....", "##.....", "##.....", "##.....", "##.....", "##.....", "##.....", "##.....", "#######"],
    "D": ["######.", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "######."],
    "F": ["#######", "##.....", "##.....", "##.....", "######.", "##.....", "##.....", "##.....", "##....."],
    "E": ["#######", "##.....", "##.....", "##.....", "######.", "##.....", "##.....", "##.....", "#######"],
    "V": ["##...##", "##...##", "##...##", "##...##", "##...##", ".##.##.", ".##.##.", "..###..", "...#..."],
    "R": ["######.", "##...##", "##...##", "##...##", "######.", "##.##..", "##..##.", "##...##", "##...##"],
    " ": [".....", ".....", ".....", ".....", ".....", ".....", ".....", ".....", "....."],
}
GOLD_ROWS = [
    rgb(255, 244, 170), rgb(255, 228, 120), rgb(255, 206, 64), rgb(255, 206, 64),
    rgb(244, 180, 48), rgb(230, 156, 40), rgb(214, 136, 34), rgb(190, 112, 30), rgb(160, 92, 26),
]


def logo(text="GOLD FEVER"):
    gw = sum(len(GLYPHS[ch][0]) + 1 for ch in text) - 1
    pad = 2
    c = Canvas(gw + pad * 2, 9 + pad * 2 + 1)
    x0 = pad
    for ch in text:
        glyph = GLYPHS[ch]
        for gy, row in enumerate(glyph):
            for gx, cell in enumerate(row):
                if cell == "#":
                    c.set(x0 + gx, pad + gy, GOLD_ROWS[gy])
        # A glint on the top-left of each letter.
        if ch != " ":
            for gx, cell in enumerate(glyph[0]):
                if cell == "#":
                    c.set(x0 + gx, pad, rgb(255, 255, 230))
                    break
        x0 += len(glyph[0]) + 1
    # Drop shadow one pixel down, then an outline around both.
    letters = [row[:] for row in c.px]
    for y in range(c.h - 1, 0, -1):
        for x in range(c.w):
            if letters[y - 1][x] is not None and letters[y][x] is None:
                c.px[y][x] = rgb(110, 54, 20)
    outline(c, None)
    return c


def scaled(c, k):
    return [[p for p in row for _ in range(k)] for row in c.px for _ in range(k)]


def to_pixels(c):
    return [[p if p is not None else (0, 0, 0, 0) for p in row] for row in c.px]


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    bg = background()
    write_png(os.path.join(OUT_DIR, "background.png"), to_pixels(bg))
    lg = logo()
    write_png(os.path.join(OUT_DIR, "logo.png"), to_pixels(lg))
    if len(sys.argv) > 1:
        # Preview: the logo (4x on the 384-wide art) centred near the top.
        k = 3
        big = Canvas(lg.w * k, lg.h * k)
        big.px = scaled(lg, k)
        ox = (W - big.w) // 2
        for y in range(big.h):
            for x in range(big.w):
                p = big.px[y][x]
                if p is not None:
                    bg.set(ox + x, 12 + y, p)
        write_png(sys.argv[1], scaled(bg, 3))
