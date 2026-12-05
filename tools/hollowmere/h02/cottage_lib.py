"""Geometry helpers for the H02 cottage builder (Blender 5.3).

Everything is authored in studs in *building space* (Roblox convention): +x right,
+y up, +z toward the front door, origin = floor centre. Vertices are converted to
Blender metres at creation: Blender = (x, -z, y) * S. A glTF export (Y up) then gives
glTF = building * S, so Studio receives the building frame unchanged (x 1/S scale).

Pieces are collected per *key* (one mesh object each, one material family each).
UVs are box-projected in each piece's own local frame (so wood grain follows the
beam) in studs / tile size, with a random offset per piece (no two pieces identical).
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

S = 0.28  # metres per stud (avatar 5 studs = 1.8 m)
TAU = math.tau


def B(p):
    """building-space studs -> Blender metres"""
    return Vector((p[0] * S, -p[2] * S, p[1] * S))


class Acc:
    def __init__(self, tile):
        self.v, self.f, self.uv = [], [], []
        self.tile = tile

    def add(self, verts, faces, uvs):
        o = len(self.v)
        self.v.extend(B(p) for p in verts)
        if PAINT[0] is not None:  # palette atlas: every loop samples one colour cell
            i = PAINT[0]
            cu, cv = (i % PAL_N + 0.5) / PAL_N, 1 - (i // PAL_N + 0.5) / PAL_N
            uvs = [[(cu, cv)] * len(f) for f in faces]
        for face, fuv in zip(faces, uvs):
            self.f.append([o + i for i in face])
            self.uv.append(fuv)


ACC = {}
TILES = {}
PAL_N = 8          # palette atlas: PAL_N x PAL_N flat colour cells (T_Props_C.png)
PAINT = [None]     # current palette cell, or None for tiled UVs
PALETTE = [  # sRGB, index = cell (row-major from the top-left); names in cottage_furniture.P
    (178, 96, 64), (226, 214, 186), (70, 98, 150), (176, 104, 62), (150, 150, 146), (186, 128, 70), (226, 190, 110), (170, 52, 40),
    (120, 150, 60), (238, 226, 196), (255, 176, 80), (40, 36, 34), (176, 150, 110), (170, 140, 96), (110, 120, 70), (130, 110, 160),
    (200, 70, 60), (230, 190, 80), (110, 70, 44), (220, 206, 176), (150, 52, 44), (70, 56, 44), (160, 132, 102), (52, 50, 52),
    (190, 150, 70), (232, 226, 210), (56, 76, 132), (70, 96, 64), (92, 70, 52), (190, 150, 100), (120, 116, 110), (60, 110, 90),
    # v006 (modelled plants and food): 32 leaf_dark, leaf_light, petal_pink, petal_white, petal_blue, soil, carrot,
    # apple_green, 40 crust_dark, crumb, cabbage, stem, lavender_dark, rose, ivy, thyme
    (58, 92, 48), (104, 140, 66), (214, 120, 150), (236, 232, 218), (110, 130, 200), (74, 56, 40), (214, 112, 40), (150, 170, 70),
    (130, 78, 40), (226, 200, 150), (130, 160, 96), (96, 110, 60), (104, 84, 150), (178, 46, 60), (52, 80, 44), (110, 130, 96),
]


class paint:
    """with paint(cell): pieces made inside use one palette colour"""

    def __init__(self, cell):
        self.cell = cell

    def __enter__(self):
        self.prev = PAINT[0]
        PAINT[0] = self.cell

    def __exit__(self, *a):
        PAINT[0] = self.prev
rng = random.Random(1904)


def acc(key):
    if key not in ACC:
        ACC[key] = Acc(TILES.get(key.split("_")[0], 8.0))
    return ACC[key]


def frame(x, y):
    """orthonormal basis with local x along x, local y as close to y as possible"""
    x = Vector(x).normalized()
    y = Vector(y)
    y = (y - x * y.dot(x))
    if y.length < 1e-6:
        y = Vector((0, 0, 1)) - x * x.z
    y.normalize()
    z = x.cross(y)
    return Matrix((x, y, z)).transposed()  # columns = local axes


BOX_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
BOX_AXIS = [0, 0, 1, 1, 2, 2]  # normal axis of each face: -x,+x,-y,+y,-z,+z


def _box_uv(lp, axis, tile, off):
    a, b = [(1, 2), (0, 2), (0, 1)][axis]
    if axis == 0:
        a, b = 2, 1
    elif axis == 1:
        a, b = 0, 2
    else:
        a, b = 0, 1
    return (lp[a] / tile + off[0], lp[b] / tile + off[1])


def box(key, c, size, basis=None, jitter=0.0, taper=0.0, sag=0.0, uvtile=None, seed=None):
    """Box centred at c with local extents `size` in basis (columns = local axes).
    taper narrows the +y face; sag bows the long (local x) axis down at mid length."""
    r = random.Random(seed) if seed is not None else rng
    basis = basis or Matrix.Identity(3)
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    lps = []
    for ix in (-1, 1):
        for iy in (-1, 1):
            for iz in (-1, 1):
                k = 1 - taper if iy > 0 else 1.0
                p = Vector((ix * hx, iy * hy * 1.0, iz * hz * k))
                if jitter:
                    p += Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))) * jitter
                lps.append(p)
    # order: index = ix*4 + iy*2 + iz  -> faces defined for that ordering
    A = acc(key)
    tile = uvtile or A.tile
    off = (r.random(), r.random())
    verts = [Vector(c) + basis @ p for p in lps]
    # a mirrored basis (det < 0) turns the box inside out: reverse the winding so faces stay outward
    # (v006: v005 shipped 149 inside-out stones; Roblox draws one side only)
    flip = basis.determinant() < 0
    faces, uvs = [], []
    for fi, face in enumerate(BOX_FACES):
        ax = BOX_AXIS[fi]
        face = face[::-1] if flip else face
        faces.append(face)
        uvs.append([_box_uv(lps[i], ax, tile, off) for i in face])
    A.add(verts, faces, uvs)


def beam(key, p0, p1, w, h, up=(0, 1, 0), jitter=0.04, taper=0.0, seed=None, ext=0.0):
    """hand-hewn timber from p0 to p1: local x along the beam, local y ~ up"""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    L = d.length
    if L < 1e-4:
        return
    m = frame(d, up)
    box(key, (p0 + p1) / 2, (L + 2 * ext, h, w), m, jitter=jitter, taper=taper, seed=seed)


def prism(key, pts, depth, origin, basis, uvtile=None, seed=None, bevel_hint=None):
    """extrude a 2D polygon (local xy, counter-clockwise) by depth along local z (centred)."""
    r = random.Random(seed) if seed is not None else rng
    A = acc(key)
    tile = uvtile or A.tile
    off = (r.random(), r.random())
    n = len(pts)
    o = Vector(origin)
    lps = [Vector((x, y, -depth / 2)) for x, y in pts] + [Vector((x, y, depth / 2)) for x, y in pts]
    verts = [o + basis @ p for p in lps]
    faces, uvs = [], []
    back = list(range(n))[::-1]
    front = [n + i for i in range(n)]
    faces += [back, front]
    uvs += [[(lps[i].x / tile + off[0], lps[i].y / tile + off[1]) for i in back],
            [(lps[i].x / tile + off[0], lps[i].y / tile + off[1]) for i in front]]
    run = 0.0
    for i in range(n):
        j = (i + 1) % n
        seg = (lps[j] - lps[i]).length
        faces.append([i, j, n + j, n + i])
        uvs.append([(run / tile + off[0], -depth / 2 / tile), ((run + seg) / tile + off[0], -depth / 2 / tile),
                    ((run + seg) / tile + off[0], depth / 2 / tile), (run / tile + off[0], depth / 2 / tile)])
        run += seg
    # outward faces whatever the basis handedness or the outline's winding (v006)
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    if (basis.determinant() < 0) != (area < 0):
        faces = [f[::-1] for f in faces]
        uvs = [u[::-1] for u in uvs]
    A.add(verts, faces, uvs)


def sweep(key, path, w, h, up=(0, 1, 0), seed=None):
    """rectangular section (w across, h along `up`) swept along a polyline"""
    r = random.Random(seed) if seed is not None else rng
    A = acc(key)
    tile = A.tile
    off = (r.random(), r.random())
    path = [Vector(p) for p in path]
    rings, s, svals = [], 0.0, []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        m = frame(t, up)
        yv, zv = m.col[1], m.col[2]
        rings.append([p - yv * h / 2 - zv * w / 2, p + yv * h / 2 - zv * w / 2,
                      p + yv * h / 2 + zv * w / 2, p - yv * h / 2 + zv * w / 2])
        if i:
            s += (path[i] - path[i - 1]).length
        svals.append(s)
    verts, faces, uvs = [], [], []
    for ring in rings:
        verts += ring
    for i in range(len(rings) - 1):
        for k in range(4):
            a, b = i * 4 + k, i * 4 + (k + 1) % 4
            faces.append([a, b, b + 4, a + 4])
            v0, v1 = k * 0.5, (k + 1) * 0.5
            uvs.append([(svals[i] / tile + off[0], v0 / tile + off[1]), (svals[i] / tile + off[0], v1 / tile + off[1]),
                        (svals[i + 1] / tile + off[0], v1 / tile + off[1]), (svals[i + 1] / tile + off[0], v0 / tile + off[1])])
    last = (len(rings) - 1) * 4
    faces += [[3, 2, 1, 0], [last, last + 1, last + 2, last + 3]]
    uvs += [[(0, 0), (w / tile, 0), (w / tile, h / tile), (0, h / tile)]] * 2
    A.add(verts, faces, uvs)


def cyl(key, p0, p1, r0, r1=None, sides=10, caps=True, seed=None, wobble=0.0):
    rr = random.Random(seed) if seed is not None else rng
    r1 = r0 if r1 is None else r1
    A = acc(key)
    tile = A.tile
    off = (rr.random(), rr.random())
    p0, p1 = Vector(p0), Vector(p1)
    m = frame(p1 - p0, (0, 1, 0) if abs((p1 - p0).normalized().y) < 0.9 else (1, 0, 0))
    yv, zv = m.col[1], m.col[2]
    L = (p1 - p0).length
    verts, faces, uvs = [], [], []
    for ring, (p, r) in enumerate(((p0, r0), (p1, r1))):
        for k in range(sides):
            a = TAU * k / sides
            rad = r * (1 + wobble * rr.uniform(-1, 1))
            verts.append(p + (yv * math.cos(a) + zv * math.sin(a)) * rad)
    circ = TAU * max(r0, r1)
    for k in range(sides):
        j = (k + 1) % sides
        faces.append([k, j, sides + j, sides + k])
        uvs.append([(k / sides * circ / tile + off[0], off[1]), ((k + 1) / sides * circ / tile + off[0], off[1]),
                    ((k + 1) / sides * circ / tile + off[0], L / tile + off[1]), (k / sides * circ / tile + off[0], L / tile + off[1])])
    if caps:
        faces.append(list(range(sides))[::-1])
        uvs.append([(math.cos(TAU * k / sides) * r0 / tile, math.sin(TAU * k / sides) * r0 / tile) for k in range(sides)][::-1])
        faces.append([sides + k for k in range(sides)])
        uvs.append([(math.cos(TAU * k / sides) * r1 / tile, math.sin(TAU * k / sides) * r1 / tile) for k in range(sides)])
    A.add(verts, faces, uvs)


def blob(key, c, radii, seg=8, rings=5, seed=None, rough=0.12):
    """lumpy ellipsoid (foliage, cushions, loaves)"""
    rr = random.Random(seed) if seed is not None else rng
    A = acc(key)
    verts, faces, uvs = [], [], []
    c = Vector(c)
    for i in range(rings + 1):
        th = math.pi * i / rings
        for k in range(seg):
            ph = TAU * k / seg
            n = Vector((math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)))
            f = 1 + rough * rr.uniform(-1, 1) if 0 < i < rings else 1
            verts.append(c + Vector((n.x * radii[0], n.y * radii[1], n.z * radii[2])) * f)
    for i in range(rings):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append([i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k, i * seg + k])
            uvs.append([((k + 1) / seg, i / rings), ((k + 1) / seg, (i + 1) / rings), (k / seg, (i + 1) / rings), (k / seg, i / rings)])
    A.add(verts, faces, uvs)


def wall_rects(L, H0, H1, holes):
    """split the rectangle [0,L]x[H0,H1] minus `holes` (u0,u1,v0,v1) into rectangles"""
    cuts = sorted({0, L, *[h[0] for h in holes], *[h[1] for h in holes]})
    out = []
    for a, b in zip(cuts, cuts[1:]):
        if b - a < 1e-6:
            continue
        mid = (a + b) / 2
        spans = sorted([(h[2], h[3]) for h in holes if h[0] <= mid <= h[1]])
        v = H0
        for v0, v1 in spans:
            if v0 > v:
                out.append((a, b, v, min(v0, H1)))
            v = max(v, v1)
        if v < H1:
            out.append((a, b, v, H1))
    return out


def build_objects(materials, bevels, collection_name, smooth_keys=()):
    """turn the accumulators into mesh objects (bevel + weighted normals as modifiers)"""
    col = bpy.data.collections.get(collection_name) or bpy.data.collections.new(collection_name)
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)
    for ob in list(col.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    made = {}
    for key, A in ACC.items():
        if not A.f:
            continue
        me = bpy.data.meshes.new("SM_Cottage_" + key)
        me.from_pydata([tuple(v) for v in A.v], [], A.f)
        uvl = me.uv_layers.new(name="UVMap")
        li = 0
        for poly, fuv in zip(me.polygons, A.uv):
            for k, idx in enumerate(poly.loop_indices):
                uvl.data[idx].uv = fuv[k]
        me.validate(clean_customdata=False)
        ob = bpy.data.objects.new("SM_Cottage_" + key, me)
        col.objects.link(ob)
        fam = key.split("_")[0]
        mat = materials.get(fam)
        if mat:
            me.materials.append(mat)
        for p in me.polygons:
            p.use_smooth = True
        bw = bevels.get(fam)
        if bw:
            m = ob.modifiers.new("Bevel", "BEVEL")
            m.width = bw * S
            m.segments = 1 if fam not in ("Props", "Furniture") else 2
            m.limit_method = "ANGLE"
            m.angle_limit = math.radians(30)
            m.harden_normals = True
            m.miter_outer = "MITER_ARC"
            m.use_clamp_overlap = True
        wn = ob.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
        wn.weight = 50
        wn.keep_sharp = True
        wn.mode = "FACE_AREA"
        made[key] = ob
    return made
