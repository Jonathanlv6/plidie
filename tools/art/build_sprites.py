#!/usr/bin/env python3
"""Draws every peg, bumper and coin picture into art/board. Usage: tools/art/build_sprites.py
Needs Pillow. 1 D (one ball across) is 160 pixels; the origin is the middle."""
import math, os
from PIL import Image, ImageChops, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/board")
D, SS = 160, 4
S = D * SS

def canvas(size): return Image.new("RGBA", (round(size * S),) * 2, (0, 0, 0, 0))

def mask(size, draw):
    m = Image.new("L", (round(size * S),) * 2, 0)
    draw(ImageDraw.Draw(m), size * S / 2)
    return m

def circle(r): return lambda d, c: d.ellipse([c - r * S, c - r * S, c + r * S, c + r * S], fill=255)

def poly(pts, soft=0.0):
    """A polygon with rounded corners: drawn smaller, then grown by a round pen."""
    def f(d, c):
        p = [(c + x * S, c + y * S) for x, y in pts]
        d.polygon(p, fill=255)
        if soft:
            w = soft * S
            d.line(p + [p[0], p[1]], fill=255, width=round(w * 2), joint="curve")
            for x, y in p: d.ellipse([x - w, y - w, x + w, y + w], fill=255)
    return f

def star(n, r1, r2, turn=0.0):
    return [((r1 if i % 2 == 0 else r2) * math.sin(math.pi * i / n + turn), -(r1 if i % 2 == 0 else r2) * math.cos(math.pi * i / n + turn)) for i in range(2 * n)]

def paint(im, m, top, bottom):
    """Fills a mask with a gradient from top to bottom."""
    box = m.getbbox()
    g = Image.new("RGBA", (1, 256))
    for i in range(256):
        g.putpixel((0, i), tuple(round(a + (b - a) * i / 255) for a, b in zip(top, bottom)) + (255,))
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    layer.paste(g.resize((box[2] - box[0], box[3] - box[1])), box[:2])
    im.paste(layer, (0, 0), m)

def shine(im, m, x, y, w, h, alpha):
    c = im.size[0] / 2
    s = Image.new("L", im.size, 0)
    ImageDraw.Draw(s).ellipse([c + (x - w) * S, c + (y - h) * S, c + (x + w) * S, c + (y + h) * S], fill=alpha)
    s = ImageChops.multiply(s.filter(ImageFilter.GaussianBlur(0.03 * S)), m)
    im.alpha_composite(Image.merge("RGBA", (Image.new("L", im.size, 255),) * 3 + (s,)))

def finish(im, m, name):
    """Adds a soft shadow and saves."""
    sh = Image.new("L", im.size, 0)
    sh.paste(m, (0, round(0.06 * S)))
    sh = sh.filter(ImageFilter.GaussianBlur(0.035 * S)).point(lambda v: v * 0.32)
    out = Image.merge("RGBA", (Image.new("L", im.size, 20), Image.new("L", im.size, 40), Image.new("L", im.size, 80), sh))
    out.alpha_composite(im)
    out.resize((im.size[0] // SS,) * 2, Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)

def coin(name, size, outer, dark, rim, top, bottom, r):
    im = canvas(size); m = mask(size, outer)
    paint(im, m, dark, dark)
    paint(im, mask(size, circle(r - 0.05)), rim, rim)
    face = mask(size, circle(r - 0.12))
    paint(im, face, top, bottom)
    shine(im, face, -0.12, -0.26, 0.24, 0.12, 170)
    finish(im, m, name)

def main():
    os.makedirs(OUT, exist_ok=True)
    # Plain peg: a small blue button.
    im = canvas(1.0); m = mask(1.0, circle(0.32)); paint(im, m, (38, 74, 128), (30, 60, 110))
    f = mask(1.0, circle(0.265)); paint(im, f, (120, 170, 226), (72, 122, 188)); shine(im, f, -0.07, -0.11, 0.1, 0.07, 190); finish(im, m, "peg")
    # Gold: a round coin. Big gold: the same coin on a sunburst.
    coin("gold", 1.6, circle(0.6), (150, 88, 0), (255, 206, 40), (255, 232, 110), (255, 184, 20), 0.6)
    burst = poly(star(12, 0.70, 0.58), 0.02)
    coin("big_gold", 1.8, burst, (176, 62, 0), (255, 240, 170), (255, 214, 60), (255, 150, 0), 0.58)
    # Pink: a diamond.
    dia = lambda r: [(0, -r), (r, 0), (0, r), (-r, 0)]
    im = canvas(1.8); m = mask(1.8, poly(dia(0.64), 0.08)); paint(im, m, (138, 10, 84), (120, 6, 72))
    paint(im, mask(1.8, poly(dia(0.575), 0.07)), (255, 170, 214), (255, 120, 190))
    f = mask(1.8, poly(dia(0.49), 0.05)); paint(im, f, (255, 92, 172), (232, 32, 128)); finish(im, m, "pink")
    # Bumper: a big purple flower with a white star.
    im = canvas(2.6); m = mask(2.6, poly(star(10, 1.02, 0.92), 0.05)); paint(im, m, (62, 22, 130), (48, 14, 108))
    paint(im, mask(2.6, circle(0.88)), (190, 150, 255), (150, 104, 246))
    f = mask(2.6, circle(0.72)); paint(im, f, (140, 86, 246), (104, 48, 214)); shine(im, f, -0.2, -0.42, 0.3, 0.13, 120)
    paint(im, mask(2.6, poly(star(5, 0.44, 0.2), 0.05)), (255, 255, 255), (232, 222, 255)); finish(im, m, "bumper")
    # A loose coin, for the ones that fly into the bar.
    coin("coin", 1.2, circle(0.5), (150, 88, 0), (255, 206, 40), (255, 232, 110), (255, 184, 20), 0.5)
    im = canvas(1.0); m = mask(1.0, poly(star(5, 0.4, 0.18), 0.04)); paint(im, m, (255, 226, 90), (255, 186, 20)); finish(im, m, "star")
    # A lock for balls that are not unlocked yet.
    im = canvas(1.0); im2 = Image.new("L", im.size, 0); d = ImageDraw.Draw(im2); c = S / 2
    d.arc([c - .2 * S, c - .42 * S, c + .2 * S, c + 0.02 * S], 180, 360, fill=255, width=round(.09 * S))
    d.rectangle([c - .2 * S, c - .22 * S, c - .11 * S, c], fill=255); d.rectangle([c + .11 * S, c - .22 * S, c + .2 * S, c], fill=255)
    d.rounded_rectangle([c - .3 * S, c - .06 * S, c + .3 * S, c + .38 * S], .07 * S, fill=255)
    paint(im, im2, (245, 248, 255), (205, 216, 238)); d2 = ImageDraw.Draw(im); d2.ellipse([c - .07 * S, c + .07 * S, c + .07 * S, c + .21 * S], fill=(60, 80, 130, 255)); d2.rectangle([c - .03 * S, c + .15 * S, c + .03 * S, c + .29 * S], fill=(60, 80, 130, 255)); finish(im, im2, "lock")

main()
