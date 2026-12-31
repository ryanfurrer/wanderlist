# Draws the icons for views of the list (Kit.ICONS): Wanderlist/Media/TabHere.tga,
# TabList.tga, TabShopping.tga, TabFarming.tga, TabQuests.tga and TabRepeating.tga.
# White lines on transparent, 64x64, tinted in the game. Standard library only.
# Run from the repository root: python tools/make-tab-icons.py
import math
import os
import struct

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'Wanderlist', 'Media')
SIZE, LINE = 64, 2.6


def segment(ax, ay, bx, by):
    def distance(x, y):
        dx, dy = bx - ax, by - ay
        t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(x - ax - t * dx, y - ay - t * dy)
    return distance


def path(points, closed=False):
    ends = points[1:] + (points[:1] if closed else [])
    return [segment(*a, *b) for a, b in zip(points, ends)]


# Degrees, 0 = right, clockwise (the image's y runs down).
def arc(cx, cy, radius, start, end):
    steps = 24
    turns = [math.radians(start + (end - start) * step / steps) for step in range(steps + 1)]
    return path([(cx + radius * math.cos(turn), cy + radius * math.sin(turn)) for turn in turns])


ICONS = {
    'TabHere': arc(32, 25, 14, 150, 390) + path([(19.9, 32), (32, 54), (44.1, 32)]) + arc(32, 25, 4, 0, 360),
    'TabList': path([(14, 19), (50, 19)]) + path([(14, 32), (50, 32)]) + path([(14, 45), (50, 45)]),
    'TabShopping': path([(13, 25), (51, 25), (46, 52), (18, 52)], closed=True) + arc(32, 25, 10, 180, 360),
    'TabFarming': path([(14, 52), (41, 23)]) + path([(20, 12), (31, 13), (42, 20), (50, 31), (52, 44)]),
    'TabQuests': path([(32, 12), (32, 38)]) + path([(32, 51), (32, 52)]),
    'TabRepeating': (
        arc(32, 32, 18, 200, 335) + path([(48.3, 12.5), (48.3, 24.4), (36.4, 24.4)])
        + arc(32, 32, 18, 20, 155) + path([(15.7, 51.5), (15.7, 39.6), (27.6, 39.6)])
    ),
}

for name, shapes in ICONS.items():
    # The header of an uncompressed 32-bit TGA, rows from the bottom up.
    data = bytearray(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8))
    for row in range(SIZE - 1, -1, -1):
        for column in range(SIZE):
            away = min(shape(column + 0.5, row + 0.5) for shape in shapes)
            alpha = max(0, min(1, LINE + 0.5 - away))
            data += bytes((255, 255, 255, round(alpha * 255)))
    with open(os.path.join(OUT, name + '.tga'), 'wb') as file:
        file.write(data)
