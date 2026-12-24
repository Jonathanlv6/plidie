"""The title picture. Run: Blender -b --factory-startup -P tools/art/build_title.py -- title [draft]

A low, close view up the real board from the furnace mouth: an orb falling to the chute with the fire
under it. It reuses the sprite builders, so the picture shows the pieces that are in the game.
The subject sits near the middle, because the title menu covers the left third and wide or tall
windows crop the edges.
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
import build_board as B     # with "title" as the only name, neither module renders a sprite
import build_pegs as P

DRAFT = 'draft' in sys.argv
OUT = os.path.join(B.ROOT, 'art', 'title', 'title.webp')
CHUTE_X = 0.55
Y = lambda y: B.FIELD_H / 2 - y      # board row to Blender
LOOK = {'pin': 'pin', 'add_peg': 'add', 'mult_peg': 'mult', 'compound_peg': 'compound', 'risk_peg': 'risk', 'bumper': 'bumper',
        'small_bumper': 'small_bumper', 'gate_post': 'gate_post', 'chucker': 'chucker', 'tulip': 'tulip_base'}
LIT = {'add_peg', 'mult_peg', 'compound_peg', 'risk_peg', 'chucker'}


def place(fn, arg, x, y, z=0.0, mirror=False):
    before = set(bpy.data.objects)
    fn(arg)
    for o in set(bpy.data.objects) - before:
        if mirror:
            o.scale.x = -1; o.location.x *= -1; o.rotation_euler[2] *= -1
        o.location += Vector((x, y, z))


def nodes(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    return m, m.node_tree, m.node_tree.nodes, m.node_tree.links


def case_hardened():
    """Blue, violet and gold heat colours on polished brass."""
    m = principled('hero', (0.8, 0.5, 0.15), 1, 0.13)
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tc = nt.nodes.new('ShaderNodeTexCoord'); n = nt.nodes.new('ShaderNodeTexNoise'); r = nt.nodes.new('ShaderNodeValToRGB')
    n.inputs['Scale'].default_value = 2.1; n.inputs['Detail'].default_value = 7; n.inputs['Distortion'].default_value = 1.1
    stops = [(.30, (.95, .62, .16)), (.43, (.95, .50, .10)), (.485, (.45, .07, .30)), (.53, (.05, .10, .75)), (.60, (.04, .38, .95)), (.70, (.55, .80, .92))]
    e = r.color_ramp.elements
    while len(e) < len(stops): e.new(.5)
    for s, (p, c) in zip(e, stops): s.position = p; s.color = (*c, 1)
    nt.links.new(tc.outputs['Object'], n.inputs['Vector']); nt.links.new(n.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs['Base Color'])
    return m


def glass():
    m = principled('glass', (0.55, 0.95, 0.90), 0, 0.03)
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Transmission Weight'].default_value = 1; b.inputs['IOR'].default_value = 1.47
    return m


def orb(at, r, material, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=r, location=at, rotation=turn)
    o = bpy.context.object; o.data.shade_smooth(); o.data.materials.append(material if not isinstance(material, str) else mat(material))
    return o


def flame(seed, y, h, strength, tilt):
    """A sheet of fire across the furnace throat, standing up from the coals."""
    m, nt, N, L = nodes('flame%d' % seed)
    N.clear()
    out = N.new('ShaderNodeOutputMaterial'); tc = N.new('ShaderNodeTexCoord'); sep = N.new('ShaderNodeSeparateXYZ')
    mp = N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (17, 2.0, 1); mp.inputs['Location'].default_value = (seed * 3.7, seed * 5.1, 0)
    n = N.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 1; n.inputs['Detail'].default_value = 3.5; n.inputs['Distortion'].default_value = .9
    L.new(tc.outputs['UV'], sep.inputs[0]); L.new(tc.outputs['UV'], mp.inputs['Vector']); L.new(mp.outputs[0], n.inputs['Vector'])
    def op(kind, a, b):
        q = N.new('ShaderNodeMath'); q.operation = kind
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)): q.inputs[i].default_value = v
            else: L.new(v, q.inputs[i])
        return q.outputs[0]
    heat = op('SUBTRACT', op('ADD', op('MULTIPLY', n.outputs[0], 1.9), -.42), op('MULTIPLY', sep.outputs['Y'], 1.05))
    r = N.new('ShaderNodeValToRGB'); e = r.color_ramp.elements
    stops = [(0.0, (0, 0, 0)), (.14, (.22, .012, .001)), (.34, (.75, .085, .004)), (.62, (1, .30, .02)), (.95, (1, .62, .13))]
    while len(e) < len(stops): e.new(.5)
    for s, (p, c) in zip(e, stops): s.position = p; s.color = (*c, 1)
    L.new(heat, r.inputs[0])
    em = N.new('ShaderNodeEmission'); em.inputs['Strength'].default_value = strength; L.new(r.outputs[0], em.inputs['Color'])
    tr = N.new('ShaderNodeBsdfTransparent'); add = N.new('ShaderNodeAddShader')
    L.new(tr.outputs[0], add.inputs[0]); L.new(em.outputs[0], add.inputs[1]); L.new(add.outputs[0], out.inputs['Surface'])
    w = 14.5
    o = _card(w, h, m)
    o.location = (0, y, 0.1); o.rotation_euler = (math.radians(tilt), 0, 0)


def _card(w, h, m):
    me = bpy.data.meshes.new('card')
    me.from_pydata([(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, h, 0), (-w / 2, h, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for i, c in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]): uv.data[i].uv = c
    me.materials.append(m)
    o = bpy.data.objects.new('card', me); bpy.context.scene.collection.objects.link(o)
    return o


def emitter(name, color, strength):
    m, nt, N, L = nodes(name); N.clear()
    e = N.new('ShaderNodeEmission'); e.inputs[0].default_value = (*color, 1); e.inputs[1].default_value = strength
    L.new(e.outputs[0], N.new('ShaderNodeOutputMaterial').inputs[0])
    return m


def coals():
    m = principled('coal', (.012, .008, .006), 0, .9, (1, .16, .012), 1)
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 3
    r = nt.nodes.new('ShaderNodeMapRange')
    for k, v in zip(('From Min', 'From Max', 'To Min', 'To Max'), (.45, .68, 0, 9)): r.inputs[k].default_value = v
    nt.links.new(n.outputs[0], r.inputs['Value']); nt.links.new(r.outputs[0], b.inputs['Emission Strength'])
    for i in range(150):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(.2, .42),
            location=(random.uniform(-6.6, 6.6), random.uniform(-14.6, -12.7), random.uniform(.1, .5)),
            rotation=[random.uniform(0, 6) for _ in range(3)])
        bpy.context.object.data.materials.append(m)


def sparks():
    ms = [emitter('spark%d' % i, c, s) for i, (c, s) in enumerate([((1, .30, .04), 3.0), ((1, .50, .10), 4.5)])]
    for i in range(75):
        t = random.random() ** 1.6
        r = random.uniform(.008, .020)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=r,
            location=(random.gauss(.4, 3.0), -12.5 + 9 * t, random.uniform(.8, 1.6) + 3.4 * t))
        o = bpy.context.object
        o.scale = (1, 1, random.uniform(1, 5)); o.rotation_euler = (random.uniform(-.7, .1), random.uniform(-.5, .5), 0)
        o.data.materials.append(random.choice(ms))


def area(at, to, size, power, color):
    d = bpy.data.lights.new('area', 'AREA'); d.energy = power; d.size = size; d.color = color
    o = bpy.data.objects.new('area', d); o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    o.visible_camera = False
    bpy.context.scene.collection.objects.link(o)


def scene():
    random.seed(12)
    B.backplate(0); B.frame(0); B.rails(0)
    place(B.furnace_back, 0, 0, Y(B.FURNACE_TOP)); place(B.furnace_front, 0, 0, Y(B.FURNACE_TOP))
    cy = Y(B.BOARD['chute']['y'])
    place(B.chute_track, 0, 0, cy - 1.0)
    for fn in (B.chute_back, B.chute_front): place(fn, 0, CHUTE_X, cy)
    for s in (-1, 1): place(B.chute_post, 0, CHUTE_X + s * (B.MOUTH / 2 + B.LIP_R), cy)
    place(B.launcher_carriage, 0, 0, Y(1.5)); place(B.launcher_barrel, 0, 0, Y(1.5))
    for e in B.BOARD['elements']:
        if e['type'] not in LOOK: continue
        x, y = e['x'] - B.FIELD_W / 2, Y(e['y'])
        place(P.SPRITES[LOOK[e['type']]][0], e['type'] in LIT, x, y)
        if e['type'] == 'tulip':
            for s in (-1, 1): place(P.tulip_petal, 0, x + s * .36, y + .30, 0, s > 0)
    for e in B.BOARD['studs']: place(P.stud, 0, e['x'] - B.FIELD_W / 2, Y(e['y']))
    coals(); sparks()
    for m in bpy.data.materials:      # small lamps need more light in this view than in the flat sprites
        if m.name.endswith('_lit'):
            next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Emission Strength'].default_value = 1.6
    flame(1, -11.9, 3.4, 1.0, 62); flame(2, -12.7, 2.6, 1.0, 66); flame(3, -13.5, 1.9, .9, 70)
    hero = orb((CHUTE_X + .1, cy + 1.5, 2.15), .74, case_hardened(), (.5, .3, 1.1))
    orb((-2.3, cy + 7.6, 2.2), .55, 'chrome'); orb((3.3, cy + 9.6, 2.4), .55, glass())
    # Fire from below, a cool rim from behind, and the lamp over the cabinet
    area((0, -14.2, 1.2), (CHUTE_X, -8, 2.0), 5, 330, (1, .36, .08))
    area((6, 6, 8), (CHUTE_X, cy, 1), 4, 420, (.45, .62, 1))
    area((-5, 2, 9), (0, -3, 0), 4, 420, (1, .78, .48))
    area((CHUTE_X - 3.2, -13.5, 7.5), (CHUTE_X, cy + 1.5, 2.1), 1.6, 130, (1, .86, .66))
    return hero


def shoot(hero):
    s = bpy.context.scene
    bpy.data.objects['Key'].data.energy = .35
    s.render.film_transparent = False
    s.cycles.samples = 48 if DRAFT else 128
    s.cycles.max_bounces = 8; s.cycles.transparent_max_bounces = 16
    s.view_settings.view_transform = 'Standard'   # AgX turns the fire pink
    cam = bpy.data.objects.new('TitleCam', bpy.data.cameras.new('TitleCam'))
    s.collection.objects.link(cam); s.camera = cam
    cam.location = (.2, -20.0, 7.0)
    cam.rotation_euler = (Vector((.2, -8.4, 1.75)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.angle = math.radians(44)
    cam.data.dof.use_dof = True; cam.data.dof.focus_object = hero; cam.data.dof.aperture_fstop = .15
    s.render.resolution_x, s.render.resolution_y = 2560, 1440
    s.render.resolution_percentage = 38 if DRAFT else 100
    s.render.image_settings.color_mode = 'RGB'
    s.render.image_settings.file_format = 'WEBP'; s.render.image_settings.quality = 92
    s.render.filepath = os.path.join(os.environ.get('TITLE_DIR', os.path.dirname(OUT)), 'title.webp')
    os.makedirs(os.path.dirname(s.render.filepath), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print('WROTE', s.render.filepath)


clear_objects()
shoot(scene())
