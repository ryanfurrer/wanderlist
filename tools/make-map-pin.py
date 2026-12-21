# Draws Wanderlist/Media/MapPin.tga, the map marker: the green disc with a
# gold rim like the game's quest markers, and the mark (docs/logo-mark.png) in
# the middle. 64x64, drawn at 8x and scaled down. Also Media/Circle.tga and
# Media/Pill.tga, a white disc and pill the Keep location switch (Kit.Switch)
# is drawn from, and Media/Shade.tga, the Trail skin's soft shade behind a
# window (Kit.Dialog), and Media/Grain.tga and Glint.tga, the frosted skins'
# tiled grain and corner glint. Needs Pillow.
# Run from the repository root: python tools/make-map-pin.py
import os
from PIL import Image, ImageDraw, ImageFilter
repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(repo, 'Wanderlist', 'Media')
K, N = 8, 64
W = N * K
mark = Image.open(os.path.join(repo, 'docs', 'logo-mark.png')).convert('RGBA')
c = W / 2
def circle(draw, r, fill):
    draw.ellipse((c - r, c - r, c + r, c + r), fill=fill)
img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
# Soft shadow under the disc, a little low.
shadow = Image.new('RGBA', (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(shadow)
d.ellipse((c - 29 * K, c - 28 * K, c + 29 * K, c + 30 * K), fill=(0, 0, 0, 150))
shadow = shadow.filter(ImageFilter.GaussianBlur(2 * K))
img.alpha_composite(shadow)
# Rim: dark edge, gold band (lighter on top), thin bright inner line.
rim = Image.new('RGBA', (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(rim)
circle(d, 28.5 * K, (60, 38, 10, 255))
gold = Image.new('RGBA', (W, W), (0, 0, 0, 0))
gd = ImageDraw.Draw(gold)
for y in range(W):
    t = y / W
    r = int(236 * (1 - t) + 150 * t); g = int(190 * (1 - t) + 105 * t); b = int(80 * (1 - t) + 30 * t)
    gd.line((0, y, W, y), fill=(r, g, b, 255))
mask = Image.new('L', (W, W), 0)
circle(ImageDraw.Draw(mask), 27.5 * K, 255)
rim.paste(gold, (0, 0), mask)
d = ImageDraw.Draw(rim)
circle(d, 25 * K, (70, 48, 14, 255))
img.alpha_composite(rim)
# Disc: the brand green, a touch lighter up top.
disc = Image.new('RGBA', (W, W), (0, 0, 0, 0))
dd = ImageDraw.Draw(disc)
for y in range(W):
    t = y / W
    r = int(30 * (1 - t) + 14 * t); g = int(82 * (1 - t) + 50 * t); b = int(76 * (1 - t) + 46 * t)
    dd.line((0, y, W, y), fill=(r, g, b, 255))
mask = Image.new('L', (W, W), 0)
circle(ImageDraw.Draw(mask), 24.25 * K, 255)
img.paste(disc, (0, 0), mask)
# The mark.
mw = int(30 * K)
mh = round(mw * mark.size[1] / mark.size[0])
m = mark.resize((mw, mh), Image.LANCZOS)
img.alpha_composite(m, (int(c - mw / 2 - 0.5 * K), int(c - mh / 2 + 0.5 * K)))
small = img.resize((N, N), Image.LANCZOS)
small.save(os.path.join(out, 'MapPin.tga'))

# A white disc on transparent, tinted in the game (Kit.Switch).
disc = Image.new('L', (W, W), 0)
ImageDraw.Draw(disc).ellipse((K, K, W - K - 1, W - K - 1), fill=255)
circle = Image.new('RGBA', (N, N), (255, 255, 255, 0))
circle.putalpha(disc.resize((N, N), Image.LANCZOS))
circle.save(os.path.join(out, 'Circle.tga'))

# A white pill (2:1) on transparent, the switch's track (Kit.Switch).
PW, PH = 64, 32
pill = Image.new('L', (PW * K, PH * K), 0)
pd = ImageDraw.Draw(pill)
# Two discs and the bar between, a pixel in from the edge (like Circle).
top, bottom = K, PH * K - K - 1
r = (bottom - top) / 2
pd.ellipse((K, top, K + 2 * r, bottom), fill=255)
pd.ellipse((PW * K - K - 1 - 2 * r, top, PW * K - K - 1, bottom), fill=255)
pd.rectangle((K + r, top, PW * K - K - 1 - r, bottom), fill=255)
track = Image.new('RGBA', (PW, PH), (255, 255, 255, 0))
track.putalpha(pill.resize((PW, PH), Image.LANCZOS))
track.save(os.path.join(out, 'Pill.tga'))

# Trail's shade: black, darkest on the left, easing to nothing at the right,
# with soft top, bottom and left edges so it reads as a shadow, not a box.
# The edges ease in along a gaussian's curve (a blurred edge), which starts
# and ends gently; Kit lets them spill past the window (SHADE_SPILL).
import math
SW, SH = 256, 256
def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)
def soft(t):
    # 0 at 0, 1 at 1, like a blurred edge: erf scaled to meet both ends.
    t = max(0.0, min(1.0, t))
    k = 1.8
    return (math.erf(k * (2 * t - 1)) / math.erf(k) + 1) / 2
shade = Image.new('RGBA', (SW, SH), (0, 0, 0, 0))
px = shade.load()
for x in range(SW):
    u = (x + 0.5) / SW
    across = 1 - 0.3 * smooth(u / 0.6) if u < 0.6 else 0.7 * (1 - soft((u - 0.6) / 0.4))
    across *= soft(u / 0.16)
    for y in range(SH):
        v = (y + 0.5) / SH
        down = soft(v / 0.14) * soft((1 - v) / 0.14)
        px[x, y] = (0, 0, 0, int(round(255 * across * down)))
shade.save(os.path.join(out, 'Shade.tga'))

# The frosted skins' grain: fine, dense white noise on transparent, 64x64,
# tiled across a window and tinted faint in the game. Fixed seed, so it's the
# same each run.
import random
rng = random.Random(7)
grain = Image.new('RGBA', (64, 64), (255, 255, 255, 0))
gp = grain.load()
for x in range(64):
    for y in range(64):
        gp[x, y] = (255, 255, 255, max(0, min(255, int(rng.gauss(128, 45)))))
grain.save(os.path.join(out, 'Grain.tga'))

# Their glint: white, brightest in the top-left corner, fading along the
# diagonal and gone a little past the middle. Stretched over a window.
GW = 128
glint = Image.new('RGBA', (GW, GW), (255, 255, 255, 0))
lp = glint.load()
for x in range(GW):
    for y in range(GW):
        d = ((x + 0.5) + (y + 0.5)) / (2 * GW)   # 0 top-left .. 1 bottom-right
        a = 1 - smooth(d / 0.30) * 0.75 if d < 0.30 else 0.25 * (1 - smooth((d - 0.30) / 0.28))
        lp[x, y] = (255, 255, 255, int(round(255 * max(0.0, a))))
glint.save(os.path.join(out, 'Glint.tga'))
