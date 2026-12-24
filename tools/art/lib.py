"""Shared helpers for the PliDie sprite build. 1 Blender unit = 1 orb diameter (D).

The board lies in the XY plane, +Y is up the board, and the camera looks down -Z.
Everything is generated from code, so no .blend or third-party asset is needed.
"""
import bpy, math, os
from mathutils import Vector


def reset(samples=64):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 6
    s.cycles.seed = 7
    try:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        prefs.compute_device_type = 'METAL'
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == 'METAL'
        s.cycles.device = 'GPU'
    except Exception as e:  # CPU gives the same picture, only slower
        print('GPU unavailable, using CPU:', e)
    s.render.film_transparent = True
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    s.render.image_settings.compression = 90
    s.view_settings.view_transform = 'Standard'
    s.view_settings.look = 'None'
    _world(s)
    _lights()
    return s


def _world(s):
    """Dark studio: warm lamp from the top left, cool fill right, ember bounce below."""
    w = bpy.data.worlds.new('Studio')
    s.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputWorld')
    tc = nt.nodes.new('ShaderNodeTexCoord')

    def lobe(direction, color, lo, hi, strength):
        dot = nt.nodes.new('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'
        nt.links.new(tc.outputs['Generated'], dot.inputs[0])
        dot.inputs[1].default_value = Vector(direction).normalized()
        mr = nt.nodes.new('ShaderNodeMapRange'); mr.interpolation_type = 'SMOOTHSTEP'
        mr.inputs['From Min'].default_value = lo
        mr.inputs['From Max'].default_value = hi
        mr.inputs['To Max'].default_value = strength
        nt.links.new(dot.outputs['Value'], mr.inputs['Value'])
        bg = nt.nodes.new('ShaderNodeBackground')
        bg.inputs['Color'].default_value = (*color, 1)
        nt.links.new(mr.outputs['Result'], bg.inputs['Strength'])
        return bg.outputs[0]

    base = nt.nodes.new('ShaderNodeBackground')
    base.inputs['Color'].default_value = (0.9, 0.95, 1.0, 1)
    base.inputs['Strength'].default_value = 0.10
    acc = base.outputs[0]
    for args in [((-0.5, 0.7, 0.55), (1.0, 0.86, 0.66), 0.55, 0.97, 2.4),
                 ((0.0, 0.1, 1.0), (1.0, 0.93, 0.82), 0.55, 1.0, 0.45),
                 ((0.9, 0.1, 0.35), (0.62, 0.76, 1.0), 0.70, 1.0, 0.7),
                 ((0.1, -0.95, 0.3), (1.0, 0.42, 0.16), 0.72, 1.0, 0.7)]:
        add = nt.nodes.new('ShaderNodeAddShader')
        nt.links.new(acc, add.inputs[0]); nt.links.new(lobe(*args), add.inputs[1])
        acc = add.outputs[0]
    nt.links.new(acc, out.inputs['Surface'])


def _lights():
    d = bpy.data.lights.new('Key', 'SUN')
    d.energy = 2.2; d.angle = math.radians(9); d.color = (1.0, 0.89, 0.72)
    o = bpy.data.objects.new('Key', d)
    o.rotation_euler = Vector((0.42, -0.58, -1.0)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(o)


# ---------- materials ----------
_mats = {}


def principled(name, color, metallic=0.0, rough=0.4, emit=None, estr=0.0, coat=0.0,
               noise=0.0, bump=0.0, bump_scale=18.0, dirt=0.0, stretch=(1, 1, 1), spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metallic
    b.inputs['Roughness'].default_value = rough
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Specular IOR Level'].default_value = spec
    b.inputs['Coat Roughness'].default_value = 0.08
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1)
        b.inputs['Emission Strength'].default_value = estr
    if noise or bump:
        tc = nt.nodes.new('ShaderNodeTexCoord')
        mp = nt.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = stretch
        nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])
        n = nt.nodes.new('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value = bump_scale
        n.inputs['Detail'].default_value = 5
        nt.links.new(mp.outputs[0], n.inputs['Vector'])
        if noise:
            r = nt.nodes.new('ShaderNodeMapRange')
            r.inputs['From Min'].default_value = 0.3; r.inputs['From Max'].default_value = 0.7
            r.inputs['To Min'].default_value = max(0.03, rough - noise)
            r.inputs['To Max'].default_value = min(1, rough + noise)
            nt.links.new(n.outputs[0], r.inputs['Value'])
            nt.links.new(r.outputs[0], b.inputs['Roughness'])
        if bump:
            bp = nt.nodes.new('ShaderNodeBump')
            bp.inputs['Strength'].default_value = bump
            bp.inputs['Distance'].default_value = 0.02
            nt.links.new(n.outputs[0], bp.inputs['Height'])
            nt.links.new(bp.outputs[0], b.inputs['Normal'])
    if dirt:
        ao = nt.nodes.new('ShaderNodeAmbientOcclusion')
        ao.inputs['Distance'].default_value = 0.16
        r = nt.nodes.new('ShaderNodeMapRange')
        r.inputs['From Min'].default_value = 0.35; r.inputs['From Max'].default_value = 0.85
        nt.links.new(ao.outputs['AO'], r.inputs['Value'])
        mix = nt.nodes.new('ShaderNodeMixRGB')
        mix.inputs[1].default_value = tuple(c * (1 - dirt) for c in color) + (1,)
        mix.inputs[2].default_value = (*color, 1)
        nt.links.new(r.outputs[0], mix.inputs[0])
        nt.links.new(mix.outputs[0], b.inputs['Base Color'])
    return m


def mat(key):
    if key in _mats:
        return _mats[key]
    f = {
        'brass': lambda: principled('brass', (0.62, 0.40, 0.14), 1, 0.27, noise=0.08, bump=0.05, dirt=0.75),
        'brass_dim': lambda: principled('brass_dim', (0.36, 0.27, 0.15), 1, 0.36, noise=0.08, bump=0.08, dirt=0.75),
        'gold': lambda: principled('gold', (0.90, 0.60, 0.20), 1, 0.17, noise=0.05, dirt=0.6),
        'bronze': lambda: principled('bronze', (0.42, 0.21, 0.09), 1, 0.33, noise=0.08, bump=0.06, dirt=0.75),
        'copper': lambda: principled('copper', (0.72, 0.32, 0.18), 1, 0.28, noise=0.06, dirt=0.6),
        'silver': lambda: principled('silver', (0.70, 0.72, 0.75), 1, 0.20, noise=0.06, dirt=0.7),
        'chrome': lambda: principled('chrome', (0.85, 0.88, 0.92), 1, 0.06, dirt=0.4),
        'iron': lambda: principled('iron', (0.026, 0.026, 0.028), 0.8, 0.5, noise=0.12, bump=0.5, bump_scale=26, dirt=0.6, spec=0.2),
        'steel': lambda: principled('steel', (0.20, 0.21, 0.23), 1, 0.36, noise=0.1, bump=0.1, dirt=0.6),
        'black': lambda: principled('black', (0.006, 0.006, 0.007), 0, 0.7, spec=0.08),
        'ivory': lambda: principled('ivory', (0.20, 0.165, 0.11), 0, 0.35, coat=0.2, dirt=0.3),
        'baize': lambda: principled('baize', (0.008, 0.050, 0.030), 0, 0.95, bump=0.7, bump_scale=60, spec=0.05),
        'crimson': lambda: principled('crimson', (0.33, 0.022, 0.018), 0.2, 0.28, coat=0.7, dirt=0.4),
        'cyan_dim': lambda: principled('cyan_dim', (0.006, 0.07, 0.09), 0, 0.3, coat=0.5),
        'amber_dim': lambda: principled('amber_dim', (0.15, 0.045, 0.004), 0, 0.3, coat=0.5),
        'green_dim': lambda: principled('green_dim', (0.006, 0.07, 0.034), 0, 0.3, coat=0.5),
        'amber_lit': lambda: principled('amber_lit', (0.1068, 0.0432, 0.0036), 0, 0.3, (0.89, 0.36, 0.03), 0.72, 0.4),
        'ivory_lit': lambda: principled('ivory_lit', (0.1104, 0.084, 0.0432), 0, 0.3, (0.92, 0.7, 0.36), 0.72, 0.4),
        'crimson_lit': lambda: principled('crimson_lit', (0.096, 0.0042, 0.0034), 0, 0.3, (0.8, 0.035, 0.028), 0.72, 0.4),
        'cyan_lit': lambda: principled('cyan_lit', (0.0036, 0.06, 0.0768), 0, 0.3, (0.03, 0.5, 0.64), 0.72, 0.4),
        'green_lit': lambda: principled('green_lit', (0.006, 0.0552, 0.0252), 0, 0.3, (0.05, 0.46, 0.21), 0.72, 0.4),
        'silver_lit': lambda: principled('silver_lit', (0.0504, 0.072, 0.102), 0, 0.3, (0.42, 0.6, 0.85), 0.72, 0.4),
        'gold_lit': lambda: principled('gold_lit', (0.114, 0.0672, 0.0108), 0, 0.3, (0.95, 0.56, 0.09), 0.72, 0.4),
    }[key]
    _mats[key] = f()
    return _mats[key]


# ---------- geometry ----------
def _add(name, verts, faces, material, smooth=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate(); me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat(material) if isinstance(material, str) else material)
    if smooth is not None:
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(smooth))
    return o


def lathe(profile, material, at=(0, 0, 0), seg=96, name='lathe', smooth=40):
    """Revolve [(radius, z), ...] about Z. List it from the outside bottom to the centre top."""
    v, f = [], []
    for r, z in profile:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            v.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            f.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    f.append([(len(profile) - 1) * seg + i for i in range(seg)])
    o = _add(name, v, f, material, smooth)
    o.location = at
    return o


def dome(r, h, z0=0.0, n=10):
    return [(r * math.cos(t), z0 + h * math.sin(t))
            for t in [math.pi / 2 * i / n * 0.985 for i in range(n + 1)]]


def prism(points, z0, z1, material, bevel=0.03, at=(0, 0, 0), rot=0.0, name='prism', segs=3):
    """Extrude a counter-clockwise outline between z0 and z1, with bevelled edges."""
    n = len(points)
    v = [(x, y, z0) for x, y in points] + [(x, y, z1) for x, y in points]
    f = [list(range(n))[::-1], [n + i for i in range(n)]]
    f += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    o = _add(name, v, f, material, 35)
    o.location = at
    o.rotation_euler[2] = rot
    if bevel:
        b = o.modifiers.new('bevel', 'BEVEL')
        b.width = bevel; b.segments = segs; b.limit_method = 'ANGLE'
        b.angle_limit = math.radians(25)
    return o


def ngon(n, r, phase=0.0):
    return [(r * math.cos(phase + 2 * math.pi * i / n), r * math.sin(phase + 2 * math.pi * i / n)) for i in range(n)]


def star(n, r1, r2, phase=math.pi / 2):
    return [((r1 if i % 2 == 0 else r2) * math.cos(phase + math.pi * i / n),
             (r1 if i % 2 == 0 else r2) * math.sin(phase + math.pi * i / n)) for i in range(2 * n)]


def rect(w, h, cx=0.0, cy=0.0):
    return [(cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), (cx + w / 2, cy + h / 2), (cx - w / 2, cy + h / 2)]


def rrect(w, h, r, cx=0.0, cy=0.0, n=10):
    p = []
    for sx, sy, a0 in [(1, -1, -90), (1, 1, 0), (-1, 1, 90), (-1, -1, 180)]:
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            p.append((cx + sx * (w / 2 - r) + r * math.cos(a), cy + sy * (h / 2 - r) + r * math.sin(a)))
    return p


def ring(outer, inner, z0, z1, material, bevel=0.03, at=(0, 0, 0), name='ring'):
    """Plate with a hole. Both outlines must have the same number of points."""
    n = len(outer)
    v = ([(x, y, z0) for x, y in outer] + [(x, y, z1) for x, y in outer]
         + [(x, y, z0) for x, y in inner] + [(x, y, z1) for x, y in inner])
    f = []
    for i in range(n):
        j = (i + 1) % n
        f += [(i, j, n + j, n + i), (n + i, n + j, 3 * n + j, 3 * n + i),
              (2 * n + j, 2 * n + i, 3 * n + i, 3 * n + j), (j, i, 2 * n + i, 2 * n + j)]
    o = _add(name, v, f, material, 35)
    o.location = at
    if bevel:
        b = o.modifiers.new('bevel', 'BEVEL')
        b.width = bevel; b.segments = 3; b.limit_method = 'ANGLE'
        b.angle_limit = math.radians(40)
    return o


def rivet(x, y, z, r=0.07, material='brass'):
    return lathe([(r, z)] + dome(r, r * 0.6, z), material, at=(x, y, 0), seg=24, name='rivet')


# ---------- rendering ----------
def catcher(size=60.0, z=0.0):
    o = _add('catcher', [(x, y, z) for x, y in rect(size, size)], [(0, 1, 2, 3)], 'black')
    o.is_shadow_catcher = True
    return o


def render(path, w, h, ppd, cx=0.0, cy=0.0):
    """Orthographic render of a w x h D window centred on (cx, cy)."""
    s = bpy.context.scene
    cam = s.camera
    if cam is None:
        cam = bpy.data.objects.new('Cam', bpy.data.cameras.new('Cam'))
        s.collection.objects.link(cam)
        s.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = max(w, h)
    cam.data.clip_end = 100
    cam.location = (cx, cy, 30)
    s.render.resolution_x = round(w * ppd)
    s.render.resolution_y = round(h * ppd)
    s.render.resolution_percentage = 100
    s.render.filepath = path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print('WROTE', path)


def clear_objects():
    for o in list(bpy.data.objects):
        if o.name not in ('Key', 'Cam'):
            bpy.data.objects.remove(o, do_unlink=True)


def clear_materials():
    _mats.clear()
