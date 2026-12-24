"""Cabinet pieces. Run: Blender -b --factory-startup -P tools/art/build_board.py -- [names...]"""
import sys, os, math, random, json
sys.path.insert(0, os.path.dirname(__file__))
from lib import *

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
OUT = os.path.join(ROOT, 'art', 'board')
with open(os.path.join(ROOT, 'data', 'boards', 'brass_assay_frame.json')) as fh:
    BOARD = json.load(fh)          # rails and cheeks are modelled from the real colliders
only = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []

FIELD_W, FIELD_H = 20.0, 30.0    # inner playfield, D
CORNER_R = 0.3                   # inner corner radius of the frame
FRAME_X, FRAME_Y = 1.6, 1.8      # frame thickness outside the playfield
MOUTH = 3.0                      # chute opening
LIP_R = 0.22                     # chute lip radius
FURNACE_TOP = 26.5               # board Y of the top of the furnace sprites
FURNACE_H = 3.5
DEPTH = 1.4                      # chute wall length below the lip centres
RAIL_R = 0.10                    # collider radius of rails and cheeks


def walnut():
    m = bpy.data.materials.get('walnut')
    if m: return m
    m = principled('walnut', (0.05, 0.02, 0.009), 0, 0.5, coat=0.12, spec=0.25, bump=0.15, bump_scale=3.0, stretch=(6, .5, 6))
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    n = next(n for n in nt.nodes if n.type == 'TEX_NOISE')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.36; ramp.color_ramp.elements[0].color = (0.014, 0.0055, 0.0028, 1)
    ramp.color_ramp.elements[1].position = 0.66; ramp.color_ramp.elements[1].color = (0.085, 0.034, 0.014, 1)
    nt.links.new(n.outputs[0], ramp.inputs[0]); nt.links.new(ramp.outputs[0], b.inputs['Base Color'])
    return m


def slate(name='slate', k=1.0):
    """Matte playfield. Kept very dark so every orb and peg reads against it."""
    m = principled(name, (0.0062 * k, 0.0092 * k, 0.0142 * k), 0, 0.85, bump=0.12, bump_scale=5.0, stretch=(1, 14, 1))
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Specular IOR Level'].default_value = 0.05
    return m


def backplate(_):
    prism(rect(FIELD_W + 2, FIELD_H + 2), -1, 0, slate(), 0)
    inlay = slate('inlay', 1.7)
    # Art Deco fan rising from the furnace, cut very faintly into the slate
    for i in range(-7, 8):
        a = math.radians(90 + i * 11)
        L = 23.5 - abs(i) * .55
        o = prism(rect(L - 5, .07, (L + 5) / 2, 0), 0, .012, inlay, 0, at=(0, -13, .0005 * (i + 8)), rot=a)
    for k, rr in enumerate((5.0, 5.35, 14.0, 14.3)):
        out = [((rr + .05) * math.cos(math.radians(10 + 160 * i / 80)), (rr + .05) * math.sin(math.radians(10 + 160 * i / 80))) for i in range(81)]
        inn = [((rr - .02) * math.cos(math.radians(10 + 160 * i / 80)), (rr - .02) * math.sin(math.radians(10 + 160 * i / 80))) for i in range(81)]
        prism(out + inn[::-1], 0, .02, inlay, 0, at=(0, -13, .001 * k))
    # baize edge
    ring(rect(FIELD_W + 1, FIELD_H + 1), rect(FIELD_W - .36, FIELD_H - .36), 0, .03, 'baize', 0)


def frame(_):
    n = 14
    outer = rrect(FIELD_W + 2 * FRAME_X, FIELD_H + 2 * FRAME_Y, .16, n=n)
    inner = rrect(FIELD_W, FIELD_H, CORNER_R, n=n)
    mid = rrect(FIELD_W + 1.0, FIELD_H + 1.0, CORNER_R + .3, n=n)
    ring(outer, mid, 0, 1.0, walnut(), .14)
    ring(mid, inner, 0, 1.15, 'brass', .10)
    ring(rrect(FIELD_W + .62, FIELD_H + .62, CORNER_R + .2, n=n), rrect(FIELD_W + .42, FIELD_H + .42, CORNER_R + .15, n=n), 1.0, 1.19, 'bronze', .02)
    ring(rrect(FIELD_W + 2 * FRAME_X - .3, FIELD_H + 2 * FRAME_Y - .3, .1, n=n),
         rrect(FIELD_W + 2 * FRAME_X - .46, FIELD_H + 2 * FRAME_Y - .46, .06, n=n), .95, 1.05, 'brass', .025)
    X, Y = FIELD_W / 2, FIELD_H / 2
    for s in (-1, 1):
        for i in range(9):
            rivet(s * (X + .25), -13 + i * 3.25, 1.17, .085, 'gold')
        for i in range(7):
            rivet(-8.4 + i * 2.8, s * (Y + .25), 1.17, .085, 'gold')
        # stepped deco corner plates
        for t in (-1, 1):
            for k, w in enumerate((1.9, 1.35, .8)):
                a, b = s * (X + FRAME_X - .15), t * (Y + FRAME_Y - .15)
                p = [(a, b), (a - s * w, b), (a - s * w * .55, b - t * w * .55), (a, b - t * w)]
                if s * t > 0: p = p[::-1]
                if sum(p[i][0] * p[(i + 1) % 4][1] - p[(i + 1) % 4][0] * p[i][1] for i in range(4)) < 0: p = p[::-1]
                prism(p, .9, 1.08 + .07 * k, ('bronze', 'brass', 'gold')[k], .03)
    # blank nameplate, top centre; the game draws the text
    prism(rrect(8.4, 1.05, .3, 0, Y + 1.12), .9, 1.24, 'brass', .06)
    prism(rrect(7.9, .72, .2, 0, Y + 1.12), 1.2, 1.27, 'black', .02)
    for s in (-1, 1):
        rivet(s * 4.07, Y + 1.12, 1.24, .06, 'gold')
    # banker's-lamp fans either side of the nameplate
    for s in (-1, 1):
        for i in range(5):
            prism([(0, -.05), (.95 - .1 * i, -.03), (.95 - .1 * i, .03), (0, .05)], 1.0, 1.10, 'gold', .01,
                  at=(s * 5.0, Y + .82, .01 * i), rot=math.radians(18 * i if s > 0 else 180 - 18 * i))


# Chute sprites: the origin is the middle of the mouth, level with the lip centres.
# Posts are separate so the game can change the opening; the rest stretches sideways.
def chute_back(_):
    w = MOUTH / 2 + LIP_R
    prism(rect(2 * w, 1.62, 0, -.81), 0, .10, 'black', .02)
    prism(rect(2 * w - .2, 1.1, 0, -.72), .08, .16, 'baize', .03)
    prism(rect(1.0, .16, 0, -.24), .14, .22, 'gold_lit', .03)   # centre bullseye band


def chute_front(_):
    w = MOUTH / 2 + LIP_R
    prism([(-w * .62, -2.15), (w * .62, -2.15), (w, -1.50), (w, -.42), (-w, -.42), (-w, -1.50)], .5, .9, 'brass', .06)
    prism([(-w * .57, -2.00), (w * .57, -2.00), (w * .90, -1.42), (w * .90, -.58), (-w * .90, -.58), (-w * .90, -1.42)], .86, .95, 'iron', .03)
    for k in range(3):
        y = -.70 - .34 * k; hw = .78 - .18 * k; d = hw * .42
        prism([(-hw, y), (0, y - d), (hw, y), (hw, y - .16), (0, y - d - .16), (-hw, y - .16)][::-1], .93, 1.02, 'gold_lit', .02)


def chute_post(_):
    prism(rrect(2 * LIP_R, DEPTH + 2 * LIP_R, LIP_R * .99, 0, -DEPTH / 2, 12), .3, 1.02, 'brass', .06)
    lathe([(LIP_R, .9), (LIP_R, 1.06)] + dome(LIP_R * .95, .14, 1.06), 'gold')
    for y in (-.55, -1.0, -1.4):
        rivet(0, y, 1.02, .06, 'gold')


def shutter(_):
    w = MOUTH / 2 + LIP_R; L = math.hypot(w, .6); a = math.atan2(.6, w)
    prism([(-w, -.1), (w, -.1), (w, 0), (0, .6), (-w, 0)], .45, .7, 'iron', .02)
    for s in (-1, 1):
        prism(rrect(L + .2, .2, .099, 0, 0, 8), .5, 1.1, 'crimson_lit', .05, at=(s * w / 2, .3, .02 * s), rot=-s * a)


def chute_track(_):
    prism(rect(FIELD_W, .34), .05, .30, 'steel', .05)
    prism(rect(FIELD_W, .10), .28, .36, 'brass', .02)
    for i in range(39):
        prism(rect(.09, .16, -9.5 + .5 * i, -.20), .05, .24, 'steel', .015)


def bricks(w, h, y0, z):
    random.seed(4)
    tones = [principled('brick%d' % i, (0.020 + .007 * i, 0.007 + .0015 * i, 0.004), 0, .9, bump=.6, bump_scale=9) for i in range(4)]
    r, y = 0, y0
    while y < y0 + h:
        x = -w / 2 - (r % 2) * .55
        while x < w / 2:
            prism(rect(1.02, .42, x + .55, y + .25), z, z + .16 + random.random() * .08, random.choice(tones), .035, segs=2)
            x += 1.1
        y += .5; r += 1


def furnace_back(_):
    prism(rect(FIELD_W, FURNACE_H, 0, -FURNACE_H / 2), -.3, 0, 'black', 0)
    bricks(FIELD_W, FURNACE_H, -FURNACE_H, 0)


def ccw(p):
    area = sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p)))
    return p if area > 0 else p[::-1]


def bar(a, b, r, z0, z1, material):
    """Capsule from a to b, matching a segment collider of radius r."""
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    prism(rrect(L + 2 * r, 2 * r, r * .99, 0, 0, 8), z0, z1, material, .04,
          at=((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0), rot=math.atan2(b[1] - a[1], b[0] - a[0]))


def rails(_):
    """All fixed rails of the board, in place, as one 20 x 30 overlay."""
    for e in BOARD['elements']:
        if e['type'] != 'rail':
            continue
        p = [(x - FIELD_W / 2, FIELD_H / 2 - y) for x, y in e['points']]
        body = list(p)
        if len(p) == 2:   # corner bevel: fill to the corner
            body.append((math.copysign(FIELD_W / 2, p[0][0]), FIELD_H / 2))
        prism(ccw(body), .1, .80, walnut(), .02)
        for i in range(len(p) - 1):
            bar(p[i], p[i + 1], RAIL_R, .3, .95 + .004 * i, 'brass')
        for x, y in p[1:-1]:
            lathe([(RAIL_R, .9), (RAIL_R, 1.0)] + dome(RAIL_R * .9, .06, 1.0), 'gold', at=(x, y, 0), seg=32)
        if len(p) == 3:
            cx, cy = sum(q[0] for q in p) / 3, sum(q[1] for q in p) / 3
            rivet(cx, cy, .8, .13, 'gold')


def furnace_front(_):
    H = FURNACE_H
    ends = []
    for e in BOARD['elements']:
        if e['type'] != 'cheek':
            continue
        a, b = [(x - FIELD_W / 2, FURNACE_TOP - y) for x, y in e['points']]
        ends.append(b[0])
        s = -1 if a[0] < 0 else 1
        prism(ccw([a, b, (b[0], -H), (a[0], -H)]), .1, .95, 'iron', .04)
        bar(a, b, RAIL_R, .3, 1.06, 'brass')
        for t in (.15, .4, .65, .9):
            rivet(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - .32, .95, .07, 'gold')
        for x in (.45, 1.6, 2.75):
            rivet(a[0] - s * x, -H + .3, .95, .10, 'steel')
    throat = max(ends) - min(ends)
    n = 13
    for i in range(n):
        x = -throat / 2 + throat * (i + .5) / n
        prism([(x - .15, -H), (x + .15, -H), (x + .13, -2.05), (x, -1.72), (x - .13, -2.05)], .55, .85, 'iron', .04)
    prism(rect(throat, .22, 0, -2.45), .60, .93, 'iron', .05)
    prism(rect(throat, .62, 0, -H + .31), .5, 1.0, 'iron', .06)
    for i in range(14):   # hazard teeth
        x = -throat / 2 + .15 + i * .955
        prism([(x, -H + .10), (x + .36, -H + .10), (x + .70, -H + .52), (x + .34, -H + .52)], .98, 1.03, 'amber_dim', .01)


def bypass(is_open):
    """Side slot in the right wall. The origin is the wall line, halfway down the slot."""
    h = BOARD['bypass']['y2'] - BOARD['bypass']['y1']
    ring(rrect(.62, h + .5, .12, -.26, 0), rrect(.34, h + .1, .08, -.22, 0), 0, .25, 'brass', .04)
    prism(rrect(.36, h + .12, .08, -.22, 0), .0, .06, 'black' if is_open else 'iron', .01)
    for k in range(3):
        y = (k - 1) * .36
        prism([(-.32, y - .13), (-.12, y), (-.32, y + .13), (-.32, y + .06), (-.22, y), (-.32, y - .06)][::1], .05, .11,
              'green_lit' if is_open else 'steel', 0)


def launcher_carriage(_):
    prism(rrect(3.0, .62, .2, 0, .62), .1, .5, 'steel', .05)
    prism(rrect(2.5, .40, .16, 0, .62), .45, .62, 'brass', .04)
    for s in (-1, 1):
        lathe([(.30, 0), (.30, .60), (.24, .66), (.10, .66), (.001, .70)], 'bronze', at=(s * 1.12, .62, 0))
    ring(ngon(64, .86), ngon(64, .60), .1, .55, 'brass', .05)


def launcher_barrel(_):
    """Pivot at the sprite centre, muzzle pointing down the board."""
    for s in (-1, 1):
        prism(rect(.16, 1.55, s * .62, -.62), .45, 1.0, 'brass', .05)
        prism(rect(.26, .20, s * .62, -1.38), .42, 1.08, 'gold', .04)
    ring(ngon(64, .72), ngon(64, .54), .5, 1.08, 'brass', .05)
    for y in (-.62, -.98):
        prism(rect(1.36, .10, 0, y), .95, 1.07, 'bronze', .03)
    prism([(-.13, .66), (.13, .66), (.09, 1.15), (-.09, 1.15)], .5, .9, 'steel', .03)
    lathe([(.18, .4), (.18, .9)] + dome(.17, .1, .9), 'crimson', at=(0, 1.2, 0))


# name: (builder, width, height, centre x, centre y, pixels per D, cast shadow)
SPRITES = {
    'backplate': (backplate, 20, 30, 0, 0, 64, 0),
    'frame': (frame, 24, 34, 0, 0, 80, 0),
    'chute_back': (chute_back, 4, 4, 0, 0, 128, 0),
    'chute_front': (chute_front, 4, 5, 0, 0, 128, 0),
    'chute_post': (chute_post, 1, 4, 0, 0, 128, 0),
    'shutter': (shutter, 4, 2, 0, 0, 128, 0),
    'rails': (rails, 20, 30, 0, 0, 80, 1),
    'bypass': (bypass, 1.5, 2.5, 0, 0, 128, 0),
    'bypass_open': (lambda _: bypass(True), 1.5, 2.5, 0, 0, 128, 0),
    'chute_track': (chute_track, 20, 1, 0, 0, 96, 1),
    'furnace_back': (furnace_back, 20, 3.5, 0, -1.75, 64, 0),
    'furnace_front': (furnace_front, 20, 3.5, 0, -1.75, 96, 0),
    'launcher_carriage': (launcher_carriage, 4, 3, 0, 0, 128, 1),
    'launcher_barrel': (launcher_barrel, 3, 4, 0, 0, 128, 0),
}

reset()
for name, (fn, w, h, cx, cy, ppd, shadow) in SPRITES.items():
    if only and name not in only:
        continue
    clear_objects()
    fn(0)
    if shadow:
        catcher()
    render(os.path.join(OUT, name + '.png'), w, h, ppd, cx, cy)
