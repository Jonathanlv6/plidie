"""Pegs and small contraptions. Run: Blender -b --factory-startup -P tools/art/build_pegs.py -- [names...]"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from lib import *

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'art', 'pegs')
PPD = 128
only = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []


def base(r, material='brass_dim', h=0.34):
    """Shank and collar shared by all round pegs; its rim is exactly the collider radius."""
    lathe([(r * 0.96, 0), (r * 0.96, h - 0.10), (r, h - 0.07), (r, h - 0.03), (r * 0.95, h), (r * 0.80, h + 0.01)], material)
    return h


def cross(a, b):
    return [(b, b), (b, a), (-b, a), (-b, b), (-a, b), (-a, -b), (-b, -b), (-b, -a), (b, -a), (b, -b), (a, -b), (a, b)]


def pin(lit):
    r = 0.22
    lathe([(r * .9, 0), (r * .9, .26), (r, .30), (r, .34), (r * .93, .375), (r * .80, .385)] + dome(r * .76, .15, .375),
          'gold' if lit else 'brass_dim')


def stud(lit):
    """Empty peg socket. Flush with the board and dull, so it never reads as something to bounce off."""
    c = 64
    ring(ngon(c, .25), ngon(c, .15), 0, .025, 'bronze', .01)
    lathe([(.155, .004), (.001, .004)], 'black')
    ring(ngon(c, .115), ngon(c, .095), 0, .012, 'steel', 0)   # thread, deep in the hole
    for i in range(4):
        a = math.radians(45 + 90 * i)
        lathe([(.018, .02), (.018, .03), (.001, .03)], 'black', at=(.20 * math.cos(a), .20 * math.sin(a), 0), seg=16)


def add(lit):
    r = 0.28; h = base(r, 'brass')
    lathe([(r * .74, h - .02), (r * .74, h + .035), (r * .68, h + .05), (0.001, h + .05)], 'ivory_lit' if lit else 'ivory')
    prism(cross(.12, .031), h + .04, h + .085, 'brass', .012)


def mult(lit):
    r = 0.30; h = .34
    prism(ngon(6, r * 1.05, math.pi / 6), 0, h, 'bronze', .035)
    prism(ngon(6, r * .84, math.pi / 6), h - .01, h + .05, 'brass', .02)
    prism(ngon(6, r * .66, math.pi / 6), h, h + .075, 'amber_lit' if lit else 'amber_dim', .02)
    prism(cross(.135, .0275), h + .07, h + .11, 'black' if lit else 'gold', .01, rot=math.radians(45))


def compound(lit):
    r = 0.30; h = .34
    prism(ngon(4, r * 1.12, 0), 0, h, 'silver', .04)
    prism(ngon(4, r * .84, 0), h - .01, h + .05, 'silver_lit' if lit else 'steel', .025)
    prism(ngon(3, r * .42, math.pi / 2), h + .04, h + .10, 'black' if lit else 'chrome', .012)


def chain(lit):
    r = 0.32; h = base(r, 'copper')
    lathe([(r * .74, h - .02), (r * .74, h + .03), (0.001, h + .03)], 'black')
    bolt = [(-.02, -.20), (.12, .035), (.02, .035), (.05, .20), (-.12, -.035), (-.02, -.035)]
    prism(bolt, h + .02, h + .09, 'amber_lit' if lit else 'copper', .01)


def refresh(lit):
    r = 0.34; h = base(r, 'brass')
    lathe([(r * .76, h - .02), (r * .76, h + .03), (0.001, h + .03)], 'green_lit' if lit else 'green_dim')
    pts_o, pts_i = [], []
    for i in range(25):
        a = math.radians(50 + 270 * i / 24)
        pts_o.append((.17 * math.cos(a), .17 * math.sin(a))); pts_i.append((.105 * math.cos(a), .105 * math.sin(a)))
    prism(pts_o + pts_i[::-1], h + .02, h + .08, 'black' if lit else 'gold', .008)
    a = math.radians(50)
    c = (.1375 * math.cos(a), .1375 * math.sin(a))
    prism([(c[0] - .09, c[1] - .03), (c[0] + .05, c[1] - .07), (c[0] + .05, c[1] + .08)], h + .02, h + .08,
          'black' if lit else 'gold', .008)


def bell(lit):
    r = 0.42
    lathe([(r, .0), (r, .10), (r * .97, .15), (r * .80, .22), (r * .66, .36), (r * .55, .50), (r * .36, .60), (r * .14, .64),
           (.001, .645)], 'gold' if lit else 'brass')
    lathe([(.085, .62), (.085, .68)] + dome(.08, .06, .68), 'amber_lit' if lit else 'bronze')


def mirror(lit):
    r = 0.32; h = .30
    prism(ngon(8, r * 1.03, math.pi / 8), 0, h, 'steel', .03)
    prism(ngon(4, r * .80, 0), h - .02, h + .10, 'chrome', .055, segs=1)
    if lit:
        prism(ngon(4, r * .28, 0), h + .1, h + .16, 'silver_lit', .02)


def risk(lit):
    r = 0.32; h = .32
    prism(star(9, r * 1.10, r * .88), 0, h, 'iron', .015)
    prism(ngon(3, r * .92, math.pi / 2), h - .02, h + .08, 'crimson_lit' if lit else 'crimson', .03)
    crack = [(.02, .24), (-.075, .03), (.0, .015), (-.05, -.13), (.085, .055), (.005, .075)]
    prism(crack, h + .07, h + .10, 'black' if lit else 'gold', 0)


def magnet(lit):
    r = 0.34; h = .34
    c = 72
    ring(ngon(c, r), ngon(c, r * .56), 0, h, 'steel', .03)
    ring(ngon(c, r * .88), ngon(c, r * .66), h - .01, h + .035, 'cyan_lit' if lit else 'cyan_dim', .012)
    lathe([(r * .56, 0), (r * .56, .10), (.001, .10)], 'black')
    for s in (1, -1):
        prism([(-.13, s * .20), (0, s * .29), (.13, s * .20), (.13, s * .255), (0, s * .345), (-.13, s * .255)][::s],
              h + .02, h + .07, 'copper', .01)


def hazard(lit):
    r = 0.32; h = .30
    prism(star(12, r * 1.08, r * .80), 0, h, 'steel', .02)
    lathe([(r * .62, h - .02), (r * .62, h + .06)] + dome(r * .60, .07, h + .06), 'crimson_lit' if lit else 'iron')


def bumper(lit, r=1.10):
    lathe([(r * .97, 0), (r * .97, .26), (r, .30), (r, .44), (r * .95, .50), (r * .86, .52)], 'brass')
    lathe([(r * .86, .48), (r * .86, .53), (r * .80, .58), (r * .68, .58), (r * .64, .53)], 'amber_lit' if lit else 'amber_dim')
    lathe([(r * .64, .50), (r * .64, .60), (r * .60, .64), (r * .52, .66)] + dome(r * .50, .16, .66, 14), 'brass')
    for i in range(12):
        a = 2 * math.pi * i / 12
        rivet(r * .905 * math.cos(a), r * .905 * math.sin(a), .515, .045, 'gold')
    k = r / 1.1
    prism(star(8, .30 * k, .13 * k), .80, .86, 'gold' if lit else 'bronze', .012)


def chucker(lit):
    """Hanger and star behind the 1.45 D gate. The two gate_post pegs are drawn separately, on top."""
    prism(rrect(2.3, .20, .09, 0, .62), .0, .12, 'bronze', .03)
    for s in (-1, 1):
        prism(rect(.12, .62, s * .945, .32), 0, .10, 'bronze', .02)
    prism(star(5, .44, .20), .10, .20, 'brass', .03, at=(0, .62, 0))
    prism(star(5, .29, .13), .18, .25, 'green_lit' if lit else 'green_dim', .02, at=(0, .62, 0))


def gate_post(lit):
    lathe([(.20, 0), (.20, .40), (.22, .44), (.22, .50)] + dome(.20, .12, .50), 'gold' if lit else 'brass')


def tulip_base(lit):
    lathe([(.57, 0), (.57, .22), (.60, .26), (.60, .34), (.56, .38), (.44, .39), (.40, .34), (.001, .34)], 'brass')
    prism(star(8, .37, .20, 0), .33, .40, 'bronze', .02)
    lathe([(.19, .36), (.19, .45)] + dome(.18, .05, .45), 'green_lit' if lit else 'green_dim')


def tulip_petal(lit):
    """Left petal, closed. Pivot is the sprite centre; mirror it for the right side and rotate to open."""
    n, inner, outer = 16, [], []
    for i in range(n + 1):
        t = i / n
        x = -0.20 - 0.30 * math.sin(t * math.pi * .80)
        y = 1.15 * t
        w = .13 * (1 - .55 * t)
        inner.append((x + w * .5, y)); outer.append((x - w * .5, y))
    prism(inner + outer[::-1], .05, .42, 'green_lit' if lit else 'brass', .03)
    prism([(-.08, -.08), (.04, -.02), (.02, .08), (-.16, .16), (-.27, .10), (-.22, -.02)], .05, .38, 'brass', .03)
    lathe([(.10, 0), (.10, .46)] + dome(.09, .05, .46), 'bronze')


# name: (builder, sprite width, sprite height, has a lit version)
SPRITES = {
    'stud': (stud, 1, 1, 0),
    'pin': (pin, 1.25, 1.25, 1), 'add': (add, 1.25, 1.25, 1), 'mult': (mult, 1.25, 1.25, 1), 'compound': (compound, 1.25, 1.25, 1),
    'chain': (chain, 1.25, 1.25, 1), 'refresh': (refresh, 1.25, 1.25, 1), 'bell': (bell, 1.5, 1.5, 1),
    'mirror': (mirror, 1.25, 1.25, 1), 'risk': (risk, 1.25, 1.25, 1), 'magnet': (magnet, 1.25, 1.25, 1),
    'hazard': (hazard, 1.25, 1.25, 1), 'bumper': (bumper, 3, 3, 1),
    'small_bumper': (lambda lit: bumper(lit, 0.75), 2.25, 2.25, 1), 'chucker': (chucker, 3, 2.5, 1),
    'tulip_base': (tulip_base, 2, 2, 1), 'gate_post': (gate_post, 1.25, 1.25, 1), 'tulip_petal': (tulip_petal, 3, 3, 1),
}

reset()
for name, (fn, w, h, both) in SPRITES.items():
    if only and name not in only:
        continue
    for lit in ((0, 1) if both else (0,)):
        clear_objects()
        fn(lit)
        catcher()
        render(os.path.join(OUT, name + ('_lit' if lit else '') + '.png'), w, h, PPD)
