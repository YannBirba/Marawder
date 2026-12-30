"""Sculpts and renders the wax seals in assets/wax.

    pip install bpy scipy pillow
    python tool/seals.py [name ...]

Each seal is a height field: a pool of wax that ran a little, the well left by
the stamp, and an emblem drawn below. Blender lights it. The normals go to a
second picture, so that the app can move a light over the wax.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'wax')
N = 900  # points on a side of the height field
HALF = 1.28  # half the width of the picture, the wax is about 1 in radius
SIZE = 448

COLORS = {
    'oxblood': (0.165, 0.004, 0.006),
    'moss': (0.003, 0.052, 0.040),
    'red': (0.52, 0.016, 0.012),
    'yellow': (0.80, 0.36, 0.015),
    'green': (0.04, 0.20, 0.018),
    'blue': (0.008, 0.075, 0.34),
    'purple': (0.13, 0.018, 0.27),
}

# name: color, emblem, seed, stamped
SEALS = {
    'moss_check': ('moss', 'check', 3, 1),
    'moss_check2': ('moss', 'check', 11, 1),
    'moss_check3': ('moss', 'check', 23, 1),
    'moss_drop': ('moss', None, 3, 0),
    'oxblood_key': ('oxblood', 'key', 5, 1),
    'oxblood_photos': ('oxblood', 'photos', 8, 1),
    'oxblood_prints': ('oxblood', 'prints', 14, 1),
    'oxblood_scan': ('oxblood', 'scan', 17, 1),
    'red': ('red', 'star', 31, 1),
    'yellow': ('yellow', 'star', 32, 1),
    'green': ('green', 'star', 33, 1),
    'blue': ('blue', 'star', 34, 1),
    'purple': ('purple', 'star', 35, 1),
}


# Emblems, on a square from -1 to 1.

def bezier(*p, n=40):
    t = np.linspace(0, 1, n)[:, None]
    p = [np.array(q, float) for q in p]
    if len(p) == 3:
        r = (1 - t) ** 2 * p[0] + 2 * t * (1 - t) * p[1] + t ** 2 * p[2]
    else:
        r = ((1 - t) ** 3 * p[0] + 3 * t * (1 - t) ** 2 * p[1]
             + 3 * t ** 2 * (1 - t) * p[2] + t ** 3 * p[3])
    return [tuple(q) for q in r]


class Pen:
    S = 1400

    def __init__(self):
        self.im = Image.new('L', (self.S, self.S), 0)
        self.d = ImageDraw.Draw(self.im)

    def at(self, p):
        return ((p[0] + 1) * self.S / 2, (p[1] + 1) * self.S / 2)

    def fill(self, pts, v=255):
        self.d.polygon([self.at(p) for p in pts], fill=v)

    def dot(self, c, r, v=255):
        x, y = self.at(c)
        r *= self.S / 2
        self.d.ellipse([x - r, y - r, x + r, y + r], fill=v)

    def line(self, pts, w, v=255, end=None):
        """A stroke whose width goes from w to end."""
        end = w if end is None else end
        # Close together, or the stroke is a string of beads.
        dense = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            k = max(1, int(math.dist(a, b) / 0.006))
            dense += [(a[0] + (b[0] - a[0]) * i / k, a[1] + (b[1] - a[1]) * i / k) for i in range(1, k + 1)]
        for i, p in enumerate(dense):
            self.dot(p, (w + (end - w) * i / max(1, len(dense) - 1)) / 2, v)

    def array(self):
        return np.asarray(self.im, float) / 255


def leaf(pen, at, angle, size):
    c, s = math.cos(angle), math.sin(angle)
    pts = bezier((0, 0), (0.45, -0.5), (1, 0)) + bezier((1, 0), (0.45, 0.5), (0, 0))
    pen.fill([(at[0] + size * (x * c - y * s), at[1] + size * (x * s + y * c)) for x, y in pts])


def draw(emblem):
    pen = Pen()
    if emblem == 'check':
        pen.fill(bezier((-.52, -.02), (-.30, -.12), (-.13, .27)) + bezier((-.13, .27), (.10, -.34), (.60, -.62))
                 + bezier((.60, -.62), (.20, -.10), (-.05, .60)) + bezier((-.05, .60), (-.27, .20), (-.52, -.02)))
        # A sprig on each side.
        for side in (-1, 1):
            stem = bezier((side * .08, .84), (side * .66, .80), (side * .80, .16))
            pen.line(stem, .035)
            for i in range(6, 40, 7):
                x, y = stem[i]
                a = math.atan2(stem[i][1] - stem[i - 1][1], stem[i][0] - stem[i - 1][0])
                leaf(pen, (x, y), a + .75, .2)
                leaf(pen, (x, y), a - .75, .2)
    elif emblem == 'key':
        def t(x, y):
            a = -math.pi / 4
            return (x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a))
        for c in ((-.60, 0), (-.40, -.20), (-.40, .20)):
            pen.dot(t(*c), .185)
        for c in ((-.60, 0), (-.40, -.20), (-.40, .20)):
            pen.dot(t(*c), .085, 0)
        pen.dot(t(-.40, 0), .1)
        pen.line([t(-.3, 0), t(.80, 0)], .115)
        for x, w in ((-.16, .30), (-.06, .22)):
            pen.line([t(x, -w / 2), t(x, w / 2)], .06)
        pen.fill([t(.42, 0), t(.76, 0), t(.76, .34), t(.65, .34), t(.65, .20), t(.54, .20), t(.54, .34), t(.42, .34)])
        pen.dot(t(.80, 0), .085)
    elif emblem == 'photos':
        def t(x, y, a=-.09):
            return (x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a))
        def box(x, y, v, a=-.09):
            pen.fill([t(-x, -y, a), t(x, -y, a), t(x, y, a), t(-x, y, a)], v)
        box(.66, .50, 255, .16)
        box(.72, .56, 0)
        box(.67, .51, 255)
        box(.57, .41, 0)
        pen.fill([t(-.57, .41), t(-.20, -.12), t(-.02, .12), t(.17, -.04), t(.57, .41)])
        pen.dot(t(.28, -.20), .105)
    elif emblem == 'prints':
        for c, side in (((-.30, .22), -1), ((.30, -.22), 1)):
            a = .28
            def t(x, y):
                x *= side
                return (c[0] + x * math.cos(a) - y * math.sin(a), c[1] + x * math.sin(a) + y * math.cos(a))
            pen.fill([t(*p) for p in bezier((-.17, -.02), (-.30, -.58), (.02, -.56), n=60)
                      + bezier((.02, -.56), (.28, -.52), (.15, -.02), n=60) + bezier((.15, -.02), (0, .06), (-.17, -.02))])
            pen.fill([t(*p) for p in bezier((-.14, .10), (0, .16), (.14, .10)) + bezier((.14, .10), (.22, .46), (0, .46))
                      + bezier((0, .46), (-.20, .46), (-.14, .10))])
    elif emblem == 'scan':
        for i in range(4):
            a = i * math.pi / 2
            def t(x, y):
                return (x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a))
            pen.line([t(-.62, -.28), t(-.62, -.62), t(-.28, -.62)], .1)
        star(pen, (0, 0), .46, .15, 4)
        star(pen, (0, 0), .28, .12, 4, math.pi / 4)
    elif emblem == 'star':
        star(pen, (0, .02), .74, .33, 5)
    return pen.array()


def star(pen, c, far, near, n, turn=0.0):
    pts = []
    for i in range(n * 2):
        a = turn - math.pi / 2 + i * math.pi / n
        r = far if i % 2 == 0 else near
        pts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    pen.fill(pts)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, scale):
    n = nd.gaussian_filter(rng.standard_normal((N, N)), scale, mode='wrap')
    return n / n.std()


def sculpt(emblem, seed, stamped):
    """Heights, and where gold powder was rubbed."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[-HALF:HALF:N * 1j, -HALF:HALF:N * 1j]
    a, r = np.arctan2(y, x), np.hypot(x, y)
    # The pool: a round drop, pushed out unevenly by the stamp.
    edge = 1.0 + 0 * a
    for k, amp in ((2, .035), (3, .035), (5, .028), (7, .016), (11, .007)):
        edge += amp * rng.uniform(.5, 1.2) * np.cos(k * a + rng.uniform(0, 6.3))
    for _ in range(rng.integers(1, 3)):  # where it ran
        at, w = rng.uniform(0, 6.3), rng.uniform(.22, .34)
        d = np.angle(np.exp(1j * (a - at)))
        edge += rng.uniform(.06, .11) * np.exp(-(d / w) ** 2)
    if not stamped:
        edge *= .88
    d = np.clip(r / edge, 0, 1)
    z = .27 * np.clip(1 - d ** 5.5, 0, 1) ** .5
    if stamped:
        well = .70
        # Wax rises around the stamp, more on one side.
        lift = 1 + .35 * np.cos(a - rng.uniform(0, 6.3)) + .15 * np.cos(3 * a + rng.uniform(0, 6.3))
        z += .075 * lift * np.exp(-((r - well - .125) / .095) ** 2)
        z += .010 * noise(rng, 26) * smooth(well, well + .1, r) * smooth(1, .9, d)
        floor = .155 + .004 * noise(rng, 40)
        inside = 1 - smooth(well - .022, well + .022, r)
        z = z * (1 - inside) + floor * inside
        # A thin ring and pearls, then the emblem.
        z += .022 * np.exp(-((r - .662) / .012) ** 2)
        k = 44
        near = np.angle(np.exp(1j * a * k)) / k * .628
        z += .024 * np.sqrt(np.clip(1 - (near ** 2 + (r - .628) ** 2) / .020 ** 2, 0, 1)) * .8
        if emblem:
            m = draw(emblem)
            c = np.linspace(0, 1, N) * 2 * HALF - HALF
            scale = .60
            px = (c / scale + 1) / 2 * (m.shape[0] - 1)
            gy, gx = np.meshgrid(px, px, indexing='ij')
            m = nd.map_coordinates(m, [gy, gx], order=1, mode='constant')
            # Rounded sides, as pressed in something soft.
            deep = nd.distance_transform_edt(m > .5) * (2 * HALF / N)
            relief = np.sqrt(np.clip(1 - (1 - np.clip(deep / .05, 0, 1)) ** 2, 0, 1))
            z += .075 * nd.gaussian_filter(relief, 1.6)
    else:
        z += .016 * noise(rng, 60) * smooth(1, .7, d) + .03 * smooth(1, 0, d)
    z = nd.gaussian_filter(z, 2.0)
    # A few bubbles and dust.
    for _ in range(7):
        q, w = rng.uniform(0, 6.3), rng.uniform(.74, .93)
        z -= .012 * np.exp(-((x - w * np.cos(q)) ** 2 + (y - w * np.sin(q)) ** 2) / .012 ** 2)
    z += .0009 * noise(rng, 5)
    # Gold only on the ridges, and worn.
    high = z - nd.gaussian_filter(z, 16)
    worn = noise(rng, 7) * .5 + noise(rng, 2.2) * .35
    gold = smooth(.014, .030, high + .005 * worn) * (r < .685) if stamped else z * 0
    return x, y, z, r < edge * .997, gold


def picture(name):
    import bpy
    color, emblem, seed, stamped = SEALS[name]
    x, y, z, inside, gold = sculpt(emblem, seed, stamped)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    index = np.arange(N * N).reshape(N, N)
    a, b, c, d = index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]
    keep = inside[:-1, :-1] | inside[1:, 1:] | inside[:-1, 1:] | inside[1:, :-1]
    faces = np.stack([a[keep], d[keep], c[keep], b[keep]], 1)
    mesh = bpy.data.meshes.new('wax')
    mesh.from_pydata(np.stack([x.ravel(), -y.ravel(), z.ravel()], 1).tolist(), [], faces.tolist())
    mesh.polygons.foreach_set('use_smooth', [True] * len(faces))
    rub = mesh.attributes.new('gold', 'FLOAT', 'POINT')
    rub.data.foreach_set('value', gold.ravel().astype('f'))
    wax = bpy.data.objects.new('wax', mesh)
    scene.collection.objects.link(wax)

    m = bpy.data.materials.new('wax')
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    p = nodes['Principled BSDF']
    rgb = COLORS[color]
    p.inputs['Base Color'].default_value = (*rgb, 1)
    p.inputs['Subsurface Weight'].default_value = .55
    p.inputs['Subsurface Radius'].default_value = tuple(.25 + 1.2 * v / max(rgb) for v in rgb)
    p.inputs['Subsurface Scale'].default_value = .07
    p.inputs['Roughness'].default_value = .38
    p.inputs['Specular IOR Level'].default_value = .45
    p.inputs['Coat Weight'].default_value = .25
    p.inputs['Coat Roughness'].default_value = .12
    g = nodes.new('ShaderNodeBsdfPrincipled')
    g.inputs['Base Color'].default_value = (.83, .52, .17, 1)
    g.inputs['Metallic'].default_value = 1
    g.inputs['Roughness'].default_value = .36
    mix, attr = nodes.new('ShaderNodeMixShader'), nodes.new('ShaderNodeAttribute')
    attr.attribute_name = 'gold'
    links.new(attr.outputs['Fac'], mix.inputs[0])
    links.new(p.outputs[0], mix.inputs[1])
    links.new(g.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes['Material Output'].inputs['Surface'])
    mesh.materials.append(m)

    def area(at, size, power, tint=(1, 1, 1)):
        light = bpy.data.lights.new('l', 'AREA')
        light.shape, light.size, light.size_y = 'RECTANGLE', size[0], size[1]
        light.energy, light.color = power, tint
        o = bpy.data.objects.new('l', light)
        o.location = at
        from mathutils import Vector
        o.rotation_euler = (-Vector(at)).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(o)

    area((-2.6, 3.0, 3.2), (1.6, 1.0), 235, (1, .92, .80))
    area((3.4, 1.0, 2.0), (.6, 3), 45, (.80, .88, 1))
    area((.5, -3.6, 1.8), (3, .5), 38, (1, .80, .60))
    world = bpy.data.worlds.new('w')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (.80, .72, .60, 1)
    world.node_tree.nodes['Background'].inputs[1].default_value = .38
    scene.world = world

    camera = bpy.data.cameras.new('c')
    camera.type, camera.ortho_scale = 'ORTHO', 2 * HALF
    eye = bpy.data.objects.new('c', camera)
    eye.location = (0, 0, 5)
    scene.collection.objects.link(eye)
    scene.camera = eye

    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.view_settings.view_transform = 'Standard'
    path = os.path.join(OUT, f'{name}.png')
    scene.render.filepath = path
    scene.render.image_settings.color_mode = 'RGBA'
    bpy.ops.render.render(write_still=True)
    im = Image.open(path)
    im.save(path.replace('.png', '.webp'), quality=88, method=6)
    os.remove(path)

    # Normals in red and green, how much it shines in blue.
    gy, gx = np.gradient(z, 2 * HALF / N)
    n = 1 / np.sqrt(gx ** 2 + gy ** 2 + 1)
    shine = np.where(inside, .55 + .45 * gold, 0)
    maps = np.stack([-gx * n * .5 + .5, -gy * n * .5 + .5, shine], 2)
    maps = Image.fromarray((np.clip(maps, 0, 1) * 255).astype('uint8'))
    maps.resize((SIZE // 2, SIZE // 2), Image.LANCZOS).save(
        os.path.join(OUT, f'{name}_n.webp'), quality=90, method=6)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or SEALS:
        picture(name)
        print('sealed', name)
