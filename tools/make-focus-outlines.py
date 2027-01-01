# Draws the outlines Kit.FocusRing puts on controls that aren't square:
# Wanderlist/Media/Focus*.tga, white on transparent, 64x64, tinted in the game.
# Standard library only. Run from the repository root: python tools/make-focus-outlines.py
# Each goes around the rim of its control's art, so the sizes are measured from that art
# (1.60.1.71619), in interface units. Kit.lua's OUTLINES has the same heights and OUT.
import math
import os
import struct

MEDIA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'Wanderlist', 'Media')
SIZE, SAMPLES = 64, 6
OUT, WIDTH, THICK = 4, 24, 2


# How far a point is inside a box with its corners cut off, by its nearest side.
def cut_box(left, top, right, bottom, cut_x, cut_y):
    long = math.hypot(cut_x, cut_y)

    def inside(x, y):
        across, down = min(x - left, right - x), min(y - top, bottom - y)
        return min(across, down, (across * cut_y + down * cut_x - cut_x * cut_y) / long)
    return inside


def pill(left, top, right, bottom):
    radius = (bottom - top) / 2

    def inside(x, y):
        nearest = max(left + radius, min(right - radius, x))
        return radius - math.hypot(x - nearest, y - top - radius)
    return inside


# name: the control's height, and where the outline starts on a control WIDTH wide.
OUTLINES = {
    'FocusInput': (24, cut_box(0, 0, WIDTH, 24, 3.5, 4.2)),
    'FocusButton': (24, cut_box(3, 1.4, WIDTH - 3, 21.2, 3.6, 2.7)),
    'FocusRed': (24, cut_box(1.9, 1.9, WIDTH - 1.9, 22.1, 2.5, 2.5)),
    # Clear of the switch, which is the outline's own gold when it's on.
    'FocusSwitch': (16, pill(-1.5, -1.5, WIDTH + 1.5, 17.5)),
}

for name, (height, inside) in OUTLINES.items():
    def covered(column, row):
        hits = 0
        for i in range(SAMPLES * SAMPLES):
            x = (column + (i % SAMPLES + 0.5) / SAMPLES) / SIZE * (WIDTH + OUT * 2) - OUT
            y = (row + (i // SAMPLES + 0.5) / SAMPLES) / SIZE * (height + OUT * 2) - OUT
            hits += -THICK <= inside(x, y) < 0
        return hits / SAMPLES ** 2

    # The header of an uncompressed 32-bit TGA, rows from the bottom up.
    data = bytearray(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8))
    for row in range(SIZE - 1, -1, -1):
        for column in range(SIZE):
            data += bytes((255, 255, 255, round(covered(column, row) * 255)))
    with open(os.path.join(MEDIA, name + '.tga'), 'wb') as file:
        file.write(data)
