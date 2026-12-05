"""Draws the player's miner sprite sheet as a PNG, pixel by pixel.

Pure Python (standard library only). Run from anywhere:

    python assets/sprites/generate_miner.py

Writes miner.png next to this script: 3 columns x 6 rows of 16x20 frames.
  Rows 0-3 walking: 0 down (toward camera), 1 left, 2 right, 3 up (away)
    Columns: 0 standing, 1 left foot forward, 2 right foot forward
  Rows 4-5 digging: 4 facing left, 5 facing right
    Columns: 0 shovel raised, 1 shovel strikes the ground, 2 lifting dirt
Edit the pictures or the palette below and re-run to change the miner.
Pass a path as the first argument to also write an 8x preview there.
"""

import os
import struct
import sys
import zlib

FRAME_W, FRAME_H = 16, 20
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

PALETTE = {
    ".": None,                 # transparent
    "K": (43, 29, 20),         # outline
    "H": (122, 82, 48),        # hat
    "h": (84, 56, 32),         # hat shade / brim underside
    "b": (58, 40, 26),         # hat band
    "S": (226, 172, 124),      # skin
    "s": (186, 128, 84),       # skin shade (nose)
    "E": (26, 22, 20),         # eye
    "B": (122, 78, 42),        # beard / hair
    "R": (184, 64, 46),        # red flannel shirt
    "r": (138, 44, 32),        # shirt shade
    "U": (64, 44, 30),         # suspenders / belt
    "J": (66, 96, 146),        # jeans
    "j": (46, 68, 108),        # jeans shade
    "O": (58, 38, 24),         # boots
    "W": (156, 114, 62),       # shovel handle
    "M": (160, 166, 172),      # shovel blade
    "m": (104, 110, 118),      # blade shade
    "D": (112, 80, 48),        # dirt
}

# --- the pictures: top 16 rows are the body, then 3 leg poses ------------

FRONT_BODY = [
    "................",
    "......KKKK......",
    "....KKHHHHKK....",
    "...KHHHHHHHhK...",
    "...KbbbbbbbbK...",
    ".KKHHHHHHHHHHKK.",
    ".KhhhhhhhhhhhhK.",
    "..KKSSSSSSSSKK..",
    "...KSESSSSESK...",
    "...KSSSssSSSK...",
    "...KBBSSSSBBK...",
    "...KBBBBBBBBK...",
    "..KRUBBBBBBURK..",
    ".KRRURRrrRRURRK.",
    ".KSrURRrrRRUrSK.",
    "..KKUUUUUUUUKK..",
]

BACK_BODY = [
    "................",
    "......KKKK......",
    "....KKHHHHKK....",
    "...KhHHHHHHHK...",
    "...KbbbbbbbbK...",
    ".KKHHHHHHHHHHKK.",
    ".KhhhhhhhhhhhhK.",
    "..KKBBBBBBBBKK..",
    "...KBBBBBBBBK...",
    "...KBBBBBBBBK...",
    "...KSBBBBBBSK...",
    "...KKRRRRRRKK...",
    "..KRRURRRRURRK..",
    ".KRRRRUrrURRRRK.",
    ".KSrRRUrrURRrSK.",
    "..KKUUUUUUUUKK..",
]

FRONT_LEGS = {
    "stand": [
        "...KJJJjjJJJK...",
        "...KJJJKKJJJK...",
        "...KJJK..KJJK...",
        "...KOOK..KOOK...",
    ],
    "left": [
        "...KJJJjjJJJK...",
        "...KJJJKKJJJK...",
        "...KOOK..KJJK...",
        "...KKK...KOOK...",
    ],
    "right": [
        "...KJJJjjJJJK...",
        "...KJJJKKJJJK...",
        "...KJJK..KOOK...",
        "...KOOK...KKK...",
    ],
}

# Facing left; the right-facing frames are mirror images.
SIDE_BODY = [
    "................",
    "......KKKK......",
    ".....KHHHHKK....",
    "....KHHHHHHhK...",
    "....KbbbbbbbK...",
    ".KKKHHHHHHHHHKK.",
    "KhhhhhhhhhhhhhK.",
    "..KKSSSSBBBBKK..",
    "...KSESSSBBBK...",
    "..KsSSSSSBBK....",
    "...KBBBSSBBK....",
    "...KBBBBBBK.....",
    "....KRRURRRK....",
    "....KRRURrRK....",
    "....KRSUrrRK....",
    "....KUUUUUUK....",
]

SIDE_LEGS = {
    "stand": [
        "....KJJJJjJK....",
        "....KJJJJjJK....",
        "....KJJKJJK.....",
        "....KOOKOOK.....",
    ],
    "left": [
        "....KJJJJjJK....",
        "...KJJJKJjJK....",
        "...KJJK.KJJK....",
        "..KOOK...KOOK...",
    ],
    "right": [
        "....KJJJJjJK....",
        "....KJJJJjJK....",
        "....KJJKKJJK....",
        "...KOOK.KOOK....",
    ],
}

# Digging, facing left (right is the mirror image). Same head as SIDE_BODY;
# only the arms, shovel and dirt change.
DIG_HEAD = SIDE_BODY[:8]

DIG_FRAMES = {
    "raise": DIG_HEAD + [
        ".W.KSESSSBBBK...",
        ".WKsSSSSSBBK....",
        ".W.KBBBSSBBK....",
        ".W.KBBBBBBK.....",
        ".WSSKRRURRRK....",
        ".W..KRRURrRK....",
        ".W..KRSUrrRK....",
        ".W..KUUUUUUK....",
        "MMM.KJJJJjJK....",
        "mMm.KJJJJjJK....",
        ".m..KJJKJJK.....",
        "....KOOKOOK.....",
    ],
    "strike": DIG_HEAD + [
        "...KSESSSBBBK...",
        "..KsSSSSSBBK....",
        "...KBBBSSBBK....",
        "...KBBBBBBK.....",
        "....KRRURRRK....",
        "...KRRRURrRK....",
        "..WSSRRUrrRK....",
        ".W..KUUUUUUK....",
        "MW..KJJJJjJK....",
        "MM..KJJJJjJK....",
        "mM..KJJKJJK.....",
        "DDD.KOOKOOK.....",
    ],
    "lift": DIG_HEAD + [
        "...KSESSSBBBK...",
        "..KsSSSSSBBK....",
        "...KBBBSSBBK....",
        "...KBBBBBBK.....",
        "....KRRURRRK....",
        "...WSSRURrRK....",
        "..W.KRSUrrRK....",
        ".DDDKUUUUUUK....",
        "MMm.KJJJJjJK....",
        "....KJJJJjJK....",
        "....KJJKJJK.....",
        "....KOOKOOK.....",
    ],
}

POSES = ["stand", "left", "right"]
DIG_POSES = ["raise", "strike", "lift"]


def frame(body, legs):
    rows = body + legs
    assert len(rows) == FRAME_H, len(rows)
    for r in rows:
        assert len(r) == FRAME_W, r
    return rows


def mirror(rows):
    return [r[::-1] for r in rows]


def sheet_rows():
    down = [frame(FRONT_BODY, FRONT_LEGS[p]) for p in POSES]
    left = [frame(SIDE_BODY, SIDE_LEGS[p]) for p in POSES]
    right = [mirror(f) for f in left]
    up = [frame(BACK_BODY, FRONT_LEGS[p]) for p in POSES]
    dig_left = [frame(DIG_FRAMES[p][:16], DIG_FRAMES[p][16:]) for p in DIG_POSES]
    dig_right = [mirror(f) for f in dig_left]
    return [down, left, right, up, dig_left, dig_right]


def to_pixels(scale=1):
    """RGBA rows for the whole sheet."""
    grid = sheet_rows()
    out = []
    for frames in grid:
        for y in range(FRAME_H):
            row = []
            for f in frames:
                for ch in f[y]:
                    c = PALETTE[ch]
                    px = (0, 0, 0, 0) if c is None else (*c, 255)
                    row.extend([px] * scale)
            out.extend([row] * scale)
    return out


def write_png(path, pixels):
    h, w = len(pixels), len(pixels[0])
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in pixels)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    print("wrote", path, f"{w}x{h}")


if __name__ == "__main__":
    write_png(os.path.join(OUT_DIR, "miner.png"), to_pixels())
    if len(sys.argv) > 1:
        write_png(sys.argv[1], to_pixels(8))
