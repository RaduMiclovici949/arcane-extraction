"""Hollowmere village kit (H02 village core, A7): the v006 cottage's construction rules, generalised.

exec(open(kit.py).read(), ns)  -> ns holds the kit (bpy needed only for build_objects in scene.py).

Space: building space in studs (Roblox convention): +x right, +y up, +z out of the main door, origin = ground-floor
level at the footprint centre. Blender = (x, -z, y) * S.

Budget rules (one 20 MB upload holds ~380k triangles without tangents, measured 2026-12-05):
- stones, slates and tiles are *chamfered by shape* (front face inset), not by a bevel modifier: 10-20 tris each;
- windows, doors, pots, lanterns and other repeated pieces are *units*: modelled once, placed as instances.
Pieces collect per (target, key); target = a building id or "KIT_<unit>"; key family = key.split("_")[0] -> material.
"""
import math
import random
import zlib

from mathutils import Matrix, Vector

V = Vector
S = 0.28
TAU = math.tau
YV = V((0, 1, 0))
T = 1.2          # timber depth (= framed wall thickness)
CORE = 1.0       # plaster core
DOOR = (3.0, 9.0)
FLOOR = 0.8      # board floor build-up (joists below)

TILE = {"Plaster": 8.0, "Oak": 8.0, "Boards": 8.0, "Furniture": 8.0, "Stone": 6.0, "Ashlar": 6.0, "Brick": 5.0,
        "Slate": 4.0, "Tile": 3.0, "Thatch": 8.0, "Iron": 4.0, "Soot": 6.0, "Lead": 6.0, "Fabric": 4.0, "Props": 8.0,
        "Door": 8.0, "Flag": 8.0}
PAL_N = 8
PAINT = [None]
XF = [None]       # building-space 4x4 applied to geometry, instances and colliders made inside `with xform(M)`
TARGET = ["_"]
ACCS = {}


class Acc:
    def __init__(self, tile):
        self.v, self.f, self.uv, self.marks = [], [], [], []
        self.tile = tile

    def add(self, verts, faces, uvs):
        o = len(self.v)
        if XF[0] is not None:
            verts = [XF[0] @ V(p) for p in verts]
        self.v.extend((p[0] * S, -p[2] * S, p[1] * S) for p in verts)
        if PAINT[0] is not None:
            i = PAINT[0]
            cu, cv = (i % PAL_N + 0.5) / PAL_N, 1 - (i // PAL_N + 0.5) / PAL_N
            uvs = [[(cu, cv)] * len(f) for f in faces]
        for face, fuv in zip(faces, uvs):
            self.f.append([o + i for i in face])
            self.uv.append([tuple(u) for u in fuv])
        self.marks.append(len(self.f))


def acc(key):
    t = ACCS.setdefault(TARGET[0], {})
    if key not in t:
        t[key] = Acc(TILE.get(key.split("_")[0], 8.0))
    return t[key]


class paint:
    def __init__(self, cell):
        self.cell = cell

    def __enter__(self):
        self.prev = PAINT[0]
        PAINT[0] = self.cell

    def __exit__(self, *a):
        PAINT[0] = self.prev


class xform:
    def __init__(self, m):
        self.m = m

    def __enter__(self):
        self.prev = XF[0]
        XF[0] = self.m if self.prev is None else self.prev @ self.m

    def __exit__(self, *a):
        XF[0] = self.prev


def lean(pivot, yaw_deg=0.0, roll_deg=0.0, pitch_deg=0.0, shift=(0, 0, 0)):
    """a crooked frame: rotate about a pivot (y = yaw, z = roll, x = pitch) and shift"""
    pv = V(pivot)
    r = Matrix.Rotation(math.radians(yaw_deg), 4, "Y") @ Matrix.Rotation(math.radians(roll_deg), 4, "Z") @ Matrix.Rotation(math.radians(pitch_deg), 4, "X")
    return Matrix.Translation(pv + V(shift)) @ r @ Matrix.Translation(-pv)


class target:
    def __init__(self, name):
        self.name = name

    def __enter__(self):
        self.prev = TARGET[0]
        TARGET[0] = self.name

    def __exit__(self, *a):
        TARGET[0] = self.prev


rng = random.Random(1904)


def seed_of(*a):
    return zlib.crc32(repr(a).encode()) & 0x7FFFFFFF


def frame(x, y):
    x = V(x).normalized()
    y = V(y)
    y = y - x * y.dot(x)
    if y.length < 1e-6:
        y = V((0, 0, 1)) - x * x.z
    y.normalize()
    return Matrix((x, y, x.cross(y))).transposed()


# ------------------------------------------------------------------ primitives (studs)
BOX_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
BOX_AXIS = [0, 0, 1, 1, 2, 2]


def _uv(lp, axis, tile, off):
    a, b = ((2, 1), (0, 2), (0, 1))[axis]
    return (lp[a] / tile + off[0], lp[b] / tile + off[1])


def box(key, c, size, basis=None, jitter=0.0, taper=0.0, seed=None, chamfer=0.0, open_back=False):
    """box centred at c, extents `size` along the basis columns. chamfer > 0 insets the local +z face (a stone's or
    slate's exposed face) so the slanted sides catch light like a bevel; open_back drops the hidden -z face."""
    r = random.Random(seed) if seed is not None else rng
    basis = basis or Matrix.Identity(3)
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    lps = []
    for ix in (-1, 1):
        for iy in (-1, 1):
            for iz in (-1, 1):
                k = 1 - taper if iy > 0 else 1.0
                cx = min(chamfer, hx * 0.45) if iz > 0 else 0.0
                cy = min(chamfer, hy * 0.45) if iz > 0 else 0.0
                p = V((ix * (hx - cx), iy * (hy - cy), iz * hz * k))
                if jitter:
                    p += V((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))) * jitter
                lps.append(p)
    A = acc(key)
    off = (r.random(), r.random())
    verts = [V(c) + basis @ p for p in lps]
    flip = basis.determinant() < 0
    faces, uvs = [], []
    for fi, face in enumerate(BOX_FACES):
        if open_back and fi == 4:
            continue
        face = face[::-1] if flip else face
        faces.append(face)
        uvs.append([_uv(lps[i], BOX_AXIS[fi], A.tile, off) for i in face])
    A.add(verts, faces, uvs)


def beam(key, p0, p1, w, h, up=(0, 1, 0), jitter=0.04, seed=None, ext=0.0, taper=0.0):
    p0, p1 = V(p0), V(p1)
    d = p1 - p0
    if d.length < 1e-4:
        return
    box(key, (p0 + p1) / 2, (d.length + 2 * ext, h, w), frame(d, up), jitter=jitter, seed=seed, taper=taper)


def prism(key, pts, depth, origin, basis, seed=None, back=True):
    r = random.Random(seed) if seed is not None else rng
    A = acc(key)
    tile = A.tile
    off = (r.random(), r.random())
    n = len(pts)
    o = V(origin)
    lps = [V((x, y, -depth / 2)) for x, y in pts] + [V((x, y, depth / 2)) for x, y in pts]
    verts = [o + basis @ p for p in lps]
    faces, uvs = [], []
    bk = list(range(n))[::-1]
    fr = [n + i for i in range(n)]
    if back:
        faces.append(bk)
        uvs.append([(lps[i].x / tile + off[0], lps[i].y / tile + off[1]) for i in bk])
    faces.append(fr)
    uvs.append([(lps[i].x / tile + off[0], lps[i].y / tile + off[1]) for i in fr])
    run = 0.0
    for i in range(n):
        j = (i + 1) % n
        seg = (lps[j] - lps[i]).length
        faces.append([i, j, n + j, n + i])
        uvs.append([(run / tile + off[0], -depth / 2 / tile), ((run + seg) / tile + off[0], -depth / 2 / tile),
                    ((run + seg) / tile + off[0], depth / 2 / tile), (run / tile + off[0], depth / 2 / tile)])
        run += seg
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    if (basis.determinant() < 0) != (area < 0):
        faces = [f[::-1] for f in faces]
        uvs = [u[::-1] for u in uvs]
    A.add(verts, faces, uvs)


def sweep(key, path, w, h, up=(0, 1, 0), seed=None, caps=True):
    r = random.Random(seed) if seed is not None else rng
    A = acc(key)
    tile = A.tile
    off = (r.random(), r.random())
    path = [V(p) for p in path]
    rings, s, sv = [], 0.0, []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        m = frame(t, up)
        yv, zv = m.col[1], m.col[2]
        rings.append([p - yv * h / 2 - zv * w / 2, p + yv * h / 2 - zv * w / 2, p + yv * h / 2 + zv * w / 2, p - yv * h / 2 + zv * w / 2])
        if i:
            s += (path[i] - path[i - 1]).length
        sv.append(s)
    verts, faces, uvs = [], [], []
    for ring in rings:
        verts += ring
    for i in range(len(rings) - 1):
        for k in range(4):
            a, b = i * 4 + k, i * 4 + (k + 1) % 4
            faces.append([a, b, b + 4, a + 4])
            v0, v1 = k * 0.5, (k + 1) * 0.5
            uvs.append([(sv[i] / tile + off[0], v0 / tile + off[1]), (sv[i] / tile + off[0], v1 / tile + off[1]),
                        (sv[i + 1] / tile + off[0], v1 / tile + off[1]), (sv[i + 1] / tile + off[0], v0 / tile + off[1])])
    if caps:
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
    p0, p1 = V(p0), V(p1)
    m = frame(p1 - p0, (0, 1, 0) if abs((p1 - p0).normalized().y) < 0.9 else (1, 0, 0))
    yv, zv = m.col[1], m.col[2]
    L = (p1 - p0).length
    verts, faces, uvs = [], [], []
    for p, r in ((p0, r0), (p1, r1)):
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
    rr = random.Random(seed) if seed is not None else rng
    A = acc(key)
    verts, faces, uvs = [], [], []
    c = V(c)
    for i in range(rings + 1):
        th = math.pi * i / rings
        for k in range(seg):
            ph = TAU * k / seg
            n = V((math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)))
            f = 1 + rough * rr.uniform(-1, 1) if 0 < i < rings else 1
            verts.append(c + V((n.x * radii[0], n.y * radii[1], n.z * radii[2])) * f)
    for i in range(rings):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append([i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k, i * seg + k])
            uvs.append([((k + 1) / seg, i / rings), ((k + 1) / seg, (i + 1) / rings), (k / seg, (i + 1) / rings), (k / seg, i / rings)])
    A.add(verts, faces, uvs)


def wall_rects(L, H0, H1, holes, a=0.0):
    cuts = sorted({a, L, *[min(max(h[0], a), L) for h in holes], *[min(max(h[1], a), L) for h in holes]})
    out = []
    for u0, u1 in zip(cuts, cuts[1:]):
        if u1 - u0 < 1e-6:
            continue
        mid = (u0 + u1) / 2
        spans = sorted([(h[2], h[3]) for h in holes if h[0] <= mid <= h[1]])
        v = H0
        for v0, v1 in spans:
            if v0 > v:
                out.append((u0, u1, v, min(v0, H1)))
            v = max(v, v1)
        if v < H1:
            out.append((u0, u1, v, H1))
    return out


# ------------------------------------------------------------------ building record
class Bld:
    def __init__(self, bid, label):
        self.id, self.label = bid, label
        self.sockets, self.glass, self.lights, self.fx, self.colliders, self.doors, self.inst = [], [], [], [], [], [], []
        self.ladders = []   # climbable runs for Studio (TrussParts): p0 foot, p1 head, width
        self.skip = []          # roof covering skipped inside these (x0, x1, z0, z1, ymin): chimney stacks
        self.ground = lambda x, z: -3.0
        self.tint = {}

    def socket(self, sid, p, kind, n=(0, 0, 1), **kw):
        self.sockets.append(dict(id=sid, kind=kind, p=list(V(p)), n=list(V(n)), **kw))

    def light(self, name, kind, p, brightness=1.0, rng_=12, color=(255, 190, 120)):
        self.lights.append(dict(name=name, kind=kind, p=list(V(p)), brightness=brightness, range=rng_, color=color))

    def collider(self, c, size, basis=None):
        b = basis or Matrix.Identity(3)
        if XF[0] is not None:
            c = XF[0] @ V(c)
            b = XF[0].to_3x3() @ b
        self.colliders.append(dict(c=list(V(c)), size=list(size), basis=[list(b.col[i]) for i in range(3)]))


CUR = [None]


def B():
    return CUR[0]


# ------------------------------------------------------------------ units (instanced pieces)
UNITS = {}


def unit(name, build):
    """define-once instanced piece built in its own frame by build(u) where u is a fresh Bld for glass/fx"""
    if name not in UNITS:
        u = Bld("KIT_" + name, name)
        prev = CUR[0]
        CUR[0] = u
        with target("KIT_" + name):
            build()
        CUR[0] = prev
        UNITS[name] = u
    return UNITS[name]


def place(name, build, p, basis):
    u = unit(name, build)
    m = Matrix.Translation(V(p)) @ basis.to_4x4()
    if XF[0] is not None:
        m = XF[0] @ m
        basis = m.to_3x3()
    b = B()
    b.inst.append(dict(unit=name, m=[list(r) for r in m]))
    for g in u.glass:
        b.glass.append(dict(kind=g["kind"], c=list(m @ V(g["c"])), size=g["size"],
                            basis=[list(basis @ V(c)) for c in g["basis"]]))
    for f in u.fx:
        b.fx.append(dict(name=f"{f['name']}_{len(b.fx) + 1}", kind=f["kind"], p=list(m @ V(f["p"])), n=list(basis @ V(f["n"]))))
    for l in u.lights:
        b.lights.append(dict(l, name=f"{l['name']}_{len(b.lights) + 1}", p=list(m @ V(l["p"]))))
    return m


# ------------------------------------------------------------------ walls
def W(o, u, n, L, t=T):
    return dict(o=V(o), u=V(u).normalized(), n=V(n).normalized(), L=L, t=t)


def rect_walls(x0, x1, z0, z1, t=T):
    """outer faces at x0..x1, z0..z1; o on the wall centre plane; u runs left->right seen from outside"""
    return {
        "front": W((x0, 0, z1 - t / 2), (1, 0, 0), (0, 0, 1), x1 - x0, t),
        "back": W((x1, 0, z0 + t / 2), (-1, 0, 0), (0, 0, -1), x1 - x0, t),
        "left": W((x0 + t / 2, 0, z0), (0, 0, 1), (-1, 0, 0), z1 - z0, t),
        "right": W((x1 - t / 2, 0, z1), (0, 0, -1), (1, 0, 0), z1 - z0, t),
    }


def wp(w, u, v, d=0.0):
    return w["o"] + w["u"] * u + V((0, v, 0)) + w["n"] * d


def wbasis(w):
    return Matrix((w["u"], YV, w["n"])).transposed()


def timber(w, u0, u1, v0, v1, depth=T, key="Oak", d=0.0, jit=0.035):
    if u1 - u0 < 0.05 or v1 - v0 < 0.05:
        return
    c = wp(w, (u0 + u1) / 2, (v0 + v1) / 2, d)
    if (u1 - u0) >= (v1 - v0):
        box(key, c, (u1 - u0, v1 - v0, depth), wbasis(w), jitter=jit)
    else:
        mv = Matrix((YV, -w["u"], w["n"])).transposed()
        box(key, c, (v1 - v0, u1 - u0, depth), mv, jitter=jit)


def plaster(w, rects, key="Plaster", depth=CORE, d=0.0):
    for u0, u1, v0, v1 in rects:
        if u1 - u0 > 0.05 and v1 - v0 > 0.05:
            box(key, wp(w, (u0 + u1) / 2, (v0 + v1) / 2, d), (u1 - u0, v1 - v0, depth), wbasis(w))


def brace(w, a, b, bow=0.6, width=0.55, key="Oak"):
    a, b = V((a[0], a[1])), V((b[0], b[1]))
    nrm = V((-(b - a).y, (b - a).x)).normalized()
    pts = [wp(w, *(a.lerp(b, i / 8) + nrm * bow * math.sin(math.pi * i / 8))) for i in range(9)]
    sweep(key, pts, w["t"] * 0.92, width, up=w["n"])


def wall_colliders(w, v0, v1, holes, a=0.0, b=None):
    """invisible gameplay walls (Studio): one box per solid rectangle; every opening stays open (doors walk through,
    windows are closed by their glass pane colliders)"""
    b = w["L"] if b is None else b
    for r_ in wall_rects(b, v0, v1, holes, a):
        if r_[1] - r_[0] > 0.05 and r_[3] - r_[2] > 0.05:
            B().collider(wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2), (r_[1] - r_[0], r_[3] - r_[2], w["t"]), wbasis(w))


def frame_storey(w, v0, v1, ops=(), close=False, trim=(0.0, 0.0), rail=0.42, spacing=6.0, braces=True, sole=True,
                 key="Oak", pkey="Plaster", plate=True, posts_extra=()):
    """a timber-framed storey from v0 (sole underside) to v1 (plate top). ops: openings dicts (u0,u1,v0,v1,kind)."""
    a, b = trim[0], w["L"] - trim[1]
    holes = [(o["u0"], o["u1"], o["v0"], o["v1"]) for o in ops]
    plaster(w, [r for r in wall_rects(b, v0, v1, holes, a)], key=pkey)
    wall_colliders(w, v0, v1, holes, a, b)
    sv = (v0, v0 + 0.8)
    pv = (v1 - 0.8, v1)
    if sole:
        cuts = [(a, b)]
        for o in ops:
            if o["v0"] <= v0 + 0.3:
                cuts = [(x, y) for c0, c1 in cuts for x, y in ((c0, min(c1, o["u0"])), (max(c0, o["u1"]), c1)) if y - x > 0.2]
        for x, y in cuts:
            timber(w, x, y, *sv, key=key)
    if plate:
        timber(w, a, b, *pv, key=key)
    posts = []
    if trim[0] == 0:
        posts.append((a, a + T))
    if trim[1] == 0:
        posts.append((b - T, b))
    for o in ops:
        for p in ((o["u0"] - 0.7, o["u0"]), (o["u1"], o["u1"] + 0.7)):
            if p[0] > a - 0.01 and p[1] < b + 0.01 and not any(abs((p[0] + p[1]) / 2 - (q[0] + q[1]) / 2) < 1.2 for q in posts):
                posts.append(p)
    for u in posts_extra:
        posts.append((u - 0.4, u + 0.4))
    posts.sort()
    # intermediate posts where a panel is wider than `spacing`
    ext = [(a, a)] + posts + [(b, b)]
    for p, q in zip(ext, ext[1:]):
        gap = q[0] - p[1]
        if gap > spacing:
            k = int(gap // spacing)
            for i in range(1, k + 1):
                uc = p[1] + gap * i / (k + 1)
                if not any(o["u0"] - 0.5 < uc < o["u1"] + 0.5 for o in ops):
                    posts.append((uc - 0.4, uc + 0.4))
    posts.sort()
    for p in posts:
        timber(w, p[0], p[1], sv[1] if sole else v0, pv[0])
    vr = v0 + (v1 - v0) * rail
    panels = [(p[1], q[0]) for p, q in zip(posts, posts[1:]) if q[0] - p[1] > 0.3]
    if trim[0] > 0 and posts:
        panels.insert(0, (a, posts[0][0]))
    if trim[1] > 0 and posts:
        panels.append((posts[-1][1], b))
    for p0, p1 in panels:
        inside = [o for o in ops if o["u0"] < p1 - 0.1 and o["u1"] > p0 + 0.1]
        if not inside and rail:
            timber(w, p0, p1, vr - 0.3, vr + 0.3, key=key)
        if close and not inside:
            n = max(1, int((p1 - p0) / 2.0))
            for i in range(1, n):
                uc = p0 + (p1 - p0) * i / n
                timber(w, uc - 0.28, uc + 0.28, sv[1], vr - 0.3 if rail else pv[0], key=key, jit=0.02)
                if rail:
                    timber(w, uc - 0.28, uc + 0.28, vr + 0.3, pv[0], key=key, jit=0.02)
    for o in ops:
        if o["v1"] < pv[0] - 0.9:
            timber(w, o["u0"] - 0.7, o["u1"] + 0.7, o["v1"], o["v1"] + 0.6, key=key)
        if o["v0"] > sv[1] + 0.9:
            timber(w, o["u0"] - 0.7, o["u1"] + 0.7, o["v0"] - 0.6, o["v0"], key=key)
    if braces and not close and len(panels) >= 2:
        for (p0, p1), sgn in ((panels[0], 1), (panels[-1], -1)):
            if any(o["u0"] < p1 and o["u1"] > p0 for o in ops) or p1 - p0 < 2.5:
                continue
            if sgn > 0:
                brace(w, (p0, vr - 0.3), (p0 + min(3.0, p1 - p0 - 0.5), sv[1]), bow=-0.45, key=key)
            else:
                brace(w, (p1, vr - 0.3), (p1 - min(3.0, p1 - p0 - 0.5), sv[1]), bow=0.45, key=key)
    return posts


def stone_face(key, w, d, u0, u1, v0, v1, holes=(), course=(0.8, 1.25), slen=(1.3, 2.8), depth=1.0, proud=(0.04, 0.16),
               jit=0.06, tilt=0.4, seed=1, chamfer=0.14, tri=None):
    """coursed rubble on the plane d of wall w. tri=(u_apex, v_apex) clips rows to a gable triangle."""
    r = random.Random(seed)
    m = wbasis(w)
    v = v0
    row = 0
    while v < v1 - 0.2:
        h = min(r.uniform(*course), v1 - v)
        a_row, b_row = u0, u1
        if tri:
            ua, va = tri
            f = max(0.0, 1 - (v + h - v0) / (va - v0))
            half = (u1 - u0) / 2 * f
            a_row, b_row = ua - half, ua + half
            if b_row - a_row < 0.6:
                break
        u = a_row - (r.uniform(0, 1.0) if row % 2 else 0.0)
        while u < b_row:
            ln = r.uniform(*slen)
            a, b = max(u, a_row), min(u + ln, b_row)
            uc, vc = (a + b) / 2, v + h / 2
            if b - a > 0.35 and not any(h0 - 0.15 < uc < h1 + 0.15 and hv0 - 0.15 < vc < hv1 + 0.15 for h0, h1, hv0, hv1 in holes):
                pr = r.uniform(*proud)
                c = wp(w, uc, vc, d + pr - depth / 2)
                rot = Matrix.Rotation(r.uniform(-0.05, 0.05) * tilt, 3, "Z") @ Matrix.Rotation(r.uniform(-0.04, 0.04) * tilt, 3, "X")
                box(key, c, (b - a - 0.12, h - 0.12, depth), m @ rot, jitter=jit, seed=r.randrange(1 << 30), chamfer=chamfer, open_back=True)
            u += ln
        v += h
        row += 1


def ashlar_face(key, w, d, u0, u1, courses, holes=(), lens=(1.6, 2.8), depth=1.0, proud=0.05, seed=1, chamfer=0.06):
    r = random.Random(seed)
    m = wbasis(w)
    for row, (v0, v1) in enumerate(zip(courses, courses[1:])):
        cuts = [u0]
        u = u0 + (r.uniform(0.4, 1.0) if row % 2 else 0.0)
        while u < u1 - 0.5:
            u += r.uniform(*lens)
            cuts.append(min(u, u1))
        if cuts[-1] < u1:
            cuts.append(u1)
        vc = (v0 + v1) / 2
        row_holes = [(h0, h1) for h0, h1, hv0, hv1 in holes if hv0 < v1 - 0.15 and hv1 > v0 + 0.15]
        for a, b in zip(cuts, cuts[1:]):
            segs = [(a, b)]
            for h0, h1 in row_holes:   # blocks are cut to the opening, so the coursing runs tight up to every dressing
                segs = [(x, y) for s0, s1 in segs for x, y in ((s0, min(s1, h0)), (max(s0, h1), s1)) if y - x > 0.3]
            for x, y in segs:
                box(key, wp(w, (x + y) / 2, vc, d + proud - depth / 2), (y - x - 0.05, v1 - v0 - 0.05, depth), m, jitter=0.008,
                    seed=r.randrange(1 << 30), chamfer=chamfer, open_back=True)


def panel(key, w, rects, d=0.0, depth=1.0, vofs=0.0):
    """flat wall panels whose UVs follow the wall's own (u, v): drawn courses (brick) line up across pieces"""
    A = acc(key)
    tile = A.tile
    for u0, u1, v0, v1 in rects:
        if u1 - u0 < 0.05 or v1 - v0 < 0.05:
            continue
        lp = [(u, v, dd) for u in (u0, u1) for v in (v0, v1) for dd in (-depth / 2, depth / 2)]
        verts = [wp(w, u, v, d + dd) for u, v, dd in lp]
        faces, uvs = [], []
        for fi, face in enumerate(BOX_FACES):
            ax = BOX_AXIS[fi]
            faces.append(face)
            if ax == 2:
                uvs.append([(lp[i][0] / tile, (lp[i][1] + vofs) / tile) for i in face])
            elif ax == 0:
                uvs.append([(lp[i][2] / tile, (lp[i][1] + vofs) / tile) for i in face])
            else:
                uvs.append([(lp[i][0] / tile, lp[i][2] / tile) for i in face])
        A.add(verts, faces, uvs)


def courses(v0, v1, h=1.2):
    n = max(1, round((v1 - v0) / h))
    return [v0 + (v1 - v0) * i / n for i in range(n + 1)]


def quoins(w, d, end, v0, v1, key="Ashlar", phase=0, h=1.2, long=(1.8, 1.0), depth=1.2):
    """alternating long/short dressed corner stones at u = 0 ('start') or u = L ('end')"""
    m = wbasis(w)
    for i, (a, b) in enumerate(zip(courses(v0, v1, h), courses(v0, v1, h)[1:])):
        ln = long[(i + phase) % 2]
        u0, u1 = (0.0, ln) if end == "start" else (w["L"] - ln, w["L"])
        box(key, wp(w, (u0 + u1) / 2, (a + b) / 2, d + 0.12 - depth / 2), (u1 - u0 - 0.06, b - a - 0.06, depth), m,
            jitter=0.01, seed=seed_of(w["o"].x, w["o"].z, i, end), chamfer=0.12, open_back=True)
    return long[0] + 0.2


def stone_storey(w, v0, v1, ops=(), style="rubble", key="Stone", dkey="Ashlar", trim=(0.0, 0.0), quoin=(True, True),
                 phase=0, inner="Plaster_In", seed=1, dress=True, course=(0.8, 1.25), slen=(1.3, 2.8)):
    """a masonry storey: mortar core, coursed outer face, dressed quoins and opening surrounds, plastered inside"""
    t = w["t"]
    if style == "ashlar":   # an ashlar wall is its own dressing: no proud quoins
        quoin = (False, False)
    a, b = trim[0], w["L"] - trim[1]
    holes = [(o["u0"], o["u1"], o["v0"], o["v1"]) for o in ops]
    wall_colliders(w, v0, v1, holes, a, b)
    for r_ in wall_rects(b, v0, v1, holes, a):
        box("Stone_Core" if key == "Stone" else key + "_Core", wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, -0.15),
            (r_[1] - r_[0], r_[3] - r_[2], t - 0.6), wbasis(w))
    if inner:
        plaster(w, wall_rects(b, v0, v1, holes, a), key=inner, depth=0.3, d=-t / 2 + 0.15)
        for o in ops:   # plastered reveals
            for (ua, ub, va, vb) in ((o["u0"] - 0.3, o["u0"], o["v0"], o["v1"]), (o["u1"], o["u1"] + 0.3, o["v0"], o["v1"]),
                                     (o["u0"], o["u1"], o["v1"], o["v1"] + 0.3)):
                box(inner, wp(w, (ua + ub) / 2, (va + vb) / 2, -0.25), (ub - ua, vb - va, t - 0.7), wbasis(w))
    dholes = list(holes)
    q0 = q1 = 0.0
    if quoin[0] and a == 0:
        q0 = quoins(w, t / 2, "start", v0, v1, key=dkey, phase=phase)
    if quoin[1] and b == w["L"]:
        q1 = quoins(w, t / 2, "end", v0, v1, key=dkey, phase=phase + 1)
    if dress:
        for o in ops:
            dholes.append(dress_opening(w, o, dkey))
    if style == "ashlar":
        ashlar_face(key, w, t / 2, a + q0 - 0.2, b - q1 + 0.2, courses(v0, v1, 1.2), holes=dholes, seed=seed)
    elif style == "brick":
        panel(key, w, wall_rects(b, v0, v1, holes, a), d=t / 2 - 0.3, depth=0.6)
    elif style == "render":   # limewashed render over rubble: a smooth coat between the dressed quoins and surrounds
        panel("Plaster", w, wall_rects(b - q1 + 0.1, max(v0, -0.6), v1, dholes, a + q0 - 0.1), d=t / 2 - 0.2, depth=0.5)
        stone_face(key, w, t / 2 - 0.25, a, b, v0, -0.4, seed=seed, course=course, slen=slen) if v0 < -0.4 else None
    else:
        stone_face(key, w, t / 2, a + q0 - 0.2, b - q1 + 0.2, v0, v1, holes=dholes, seed=seed, course=course, slen=slen)


def dress_opening(w, o, key="Ashlar"):
    """dressed jambs (alternating blocks), lintel or voussoirs, sill: returns the hole the rubble must avoid"""
    m = wbasis(w)
    t = w["t"]
    d = t / 2 + 0.1
    u0, u1, v0, v1 = o["u0"], o["u1"], o["v0"], o["v1"]
    kind = o.get("kind", "win")
    arch = kind in ("arch", "door_arch")
    vs = v1 - ((u1 - u0) / 2 if arch else 0.0)
    cs = courses(v0, vs, 1.15)
    for i, (a, b) in enumerate(zip(cs, cs[1:])):
        ln = (1.3, 0.8)[i % 2]
        for side in (0, 1):
            ua, ub = (u0 - ln, u0) if side == 0 else (u1, u1 + ln)
            box(key, wp(w, (ua + ub) / 2, (a + b) / 2, d - 0.6), (ub - ua - 0.06, b - a - 0.06, 1.2), m, jitter=0.01,
                seed=seed_of(u0, v0, i, side), chamfer=0.1, open_back=True)
    if arch:
        rad = (u1 - u0) / 2
        uc = (u0 + u1) / 2
        n = max(7, int(rad * 2.2) | 1)
        for k in range(n):
            t0, t1 = math.pi * k / n, math.pi * (k + 1) / n
            ri, ro = rad, rad + 1.4 + (0.3 if k == n // 2 else 0)
            pts = [(uc - ri * math.cos(t0), vs + ri * math.sin(t0)), (uc - ri * math.cos(t1), vs + ri * math.sin(t1)),
                   (uc - ro * math.cos(t1), vs + ro * math.sin(t1)), (uc - ro * math.cos(t0), vs + ro * math.sin(t0))]
            pts = [(x + 0.03 * math.cos((t0 + t1) / 2), y) for x, y in pts]
            prism(key, pts, 1.2, wp(w, 0, 0, d - 0.6), m, seed=seed_of(uc, vs, k))
        return (u0 - 1.4, u1 + 1.4, v0 - 0.3, v1 + 1.8)
    box(key, wp(w, (u0 + u1) / 2, v1 + 0.6, d - 0.6), (u1 - u0 + 2.2, 1.2, 1.25), m, jitter=0.01, seed=seed_of(u0, v1), chamfer=0.1)
    if kind not in ("door", "shop", "open", "hoist"):
        box(key, wp(w, (u0 + u1) / 2, v0 - 0.3, d - 0.4), (u1 - u0 + 1.0, 0.6, 1.6), m, jitter=0.01, seed=seed_of(u0, v0), chamfer=0.08)
    return (u0 - 1.4, u1 + 1.4, v0 - 0.7, v1 + 1.3)


# ------------------------------------------------------------------ openings (units)
def _glass(kind, c, size):
    B().glass.append(dict(kind=kind, c=list(V(c)), size=list(size), basis=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))


def _leaded(a, b, lo, hi, d, step=0.75, k=0.62):
    um, vm = (a + b) / 2, (lo + hi) / 2
    span = k * (hi - lo) + (b - a)
    i0 = -int(span / step) - 2
    for i in range(i0, -i0 + 1):
        c = um + i * step
        for sgn in (1, -1):
            va, vb = vm + (a - c) / (sgn * k), vm + (b - c) / (sgn * k)
            q0, q1 = max(lo, min(va, vb)), min(hi, max(va, vb))
            if q1 - q0 > 0.08:
                p0 = (c + sgn * k * (q0 - vm), q0)
                p1 = (c + sgn * k * (q1 - vm), q1)
                dd = d + (0.012 if sgn > 0 else -0.012)
                sweep("Iron", [V((p0[0], p0[1], dd)), V((p1[0], p1[1], dd))], 0.06, 0.06, up=(0, 0, 1), caps=False)
    e = 0.025
    for u0_, u1_, v0_, v1_ in ((a + e, b - e, lo + e, lo + e + 0.06), (a + e, b - e, hi - e - 0.06, hi - e),
                               (a + e, a + e + 0.06, lo + e, hi - e), (b - e - 0.06, b - e, lo + e, hi - e)):
        box("Iron", ((u0_ + u1_) / 2, (v0_ + v1_) / 2, d + 0.03), (u1_ - u0_, v1_ - v0_, 0.05))


def _spandrel(x, y, r, right, depth=0.5, z=0.0, key="Oak"):
    q = [(0.0, 0.0), (0.0, -r)] + [(r + r * math.cos(t), -r + r * math.sin(t)) for t in [math.pi - k / 8 * math.pi / 2 for k in range(1, 9)]]
    if right:
        q = [(-x_, y_) for x_, y_ in q][::-1]
    prism(key, q, depth, (x, y, z), Matrix.Identity(3))


def casement_unit(wd, ht, bars=False, transom=None, lights=2, sill=True, glass="Glass", frame_key="Oak"):
    """leaded oak casement in a unit frame: x across, y up from the sill line, z out; frame plane at z = 0"""
    def build():
        fr = 0.42
        hw = wd / 2
        box(frame_key, (0, fr / 2, 0), (wd, fr, 0.7), jitter=0.02)
        box(frame_key, (0, ht - fr / 2, 0), (wd, fr, 0.7), jitter=0.02)
        for s in (-1, 1):
            box(frame_key, (s * (hw - fr / 2), ht / 2, 0), (fr, ht - 2 * fr, 0.7), jitter=0.02)
        xs = [-hw + fr + (wd - 2 * fr) * i / lights for i in range(lights + 1)]
        for x in xs[1:-1]:
            box(frame_key, (x, ht / 2, 0), (0.4, ht - 2 * fr, 0.6), jitter=0.01)
        tr = transom if transom is not None else (ht * 0.62 if ht > 4.6 else None)
        if tr:
            box(frame_key, (0, tr, 0), (wd - 2 * fr, 0.3, 0.5), jitter=0.01)
        for i in range(lights):
            a, b = xs[i] + (0.2 if i else 0), xs[i + 1] - (0.2 if i < lights - 1 else 0)
            r = min(0.45, (b - a) / 2 - 0.05)
            _spandrel(a, ht - fr, r, False)
            _spandrel(b, ht - fr, r, True)
            if tr:
                _leaded(a, b, fr, tr - 0.15, -0.02)
                _leaded(a, b, tr + 0.15, ht - fr, -0.02)
            else:
                _leaded(a, b, fr, ht - fr, -0.02)
        if bars:
            n = max(2, int(wd / 1.1))
            for i in range(1, n):
                x = -hw + wd * i / n
                cyl("Iron", (x, fr * 0.6, 0.45), (x, ht - fr * 0.6, 0.45), 0.13, sides=6)
            box("Iron", (0, ht * 0.5, 0.45), (wd - 0.4, 0.22, 0.12))
        if sill:
            box(frame_key, (0, -0.2, 0.35), (wd + 0.8, 0.4, 1.2), jitter=0.03)
        B().glass.append(dict(kind=glass, c=[0, ht / 2, -0.16], size=[wd - 0.1, ht - 0.1, 0.08], basis=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))
        B().fx.append(dict(name="WindowGlow", kind="WindowGlow", p=[0, ht / 2, -1.2], n=[0, 0, 1]))
    return f"Casement_{wd:g}x{ht:g}_{lights}{'b' if bars else ''}{'s' if sill else ''}{frame_key}", build


def window(w, u0, u1, v0, v1, d=None, **kw):
    name, build = casement_unit(round(u1 - u0, 2), round(v1 - v0, 2), **kw)
    d = w["t"] / 2 - 0.35 if d is None else d
    return place(name, build, wp(w, (u0 + u1) / 2, v0, d), wbasis(w))


def door_unit(wd, ht, arched=0.0, key="Door"):
    def build():
        r = random.Random(77)
        hw, h = wd / 2 - 0.05, ht - 0.05
        n = max(4, int(wd / 1.0))
        pw = 2 * hw / n
        for i in range(n):
            x0 = -hw + i * pw
            box(key, (x0 + pw / 2, h / 2, 0), (h, pw - 0.07, 0.45), frame(V((0, 1, 0)), V((-1, 0, 0))), jitter=0.02, seed=r.randrange(1 << 20))
        for y in (1.4, h / 2, h - 1.4):
            box(key, (0, y, -0.4), (2 * hw - 0.6, 0.9, 0.35), jitter=0.02)
        beam(key, (-hw + 0.6, 1.7, -0.4), (hw - 0.6, h / 2 - 0.3, -0.4), 0.35, 0.8, up=(0, 0, 1))
        beam(key, (-hw + 0.6, h / 2 + 0.3, -0.4), (hw - 0.6, h - 1.7, -0.4), 0.35, 0.8, up=(0, 0, 1))
        for y in (1.6, h - 1.6):
            box("Iron", (-hw + wd * 0.32, y, 0.27), (wd * 0.62, 0.45, 0.08))
            cyl("Iron", (-hw + wd * 0.63, y, 0.27), (-hw + wd * 0.63, y, 0.33), 0.32, sides=8)
        cyl("Iron", (hw - 1.0, h * 0.49, 0.24), (hw - 1.0, h * 0.49, 0.36), 0.28, sides=8)
        ring = [V((hw - 1.0 + 0.45 * math.sin(t), h * 0.45 - 0.45 * math.cos(t), 0.42)) for t in [i / 12 * TAU for i in range(13)]]
        sweep("Iron", ring, 0.11, 0.11, up=(0, 0, 1))
        if arched:
            _spandrel(-wd / 2, ht, arched, False, depth=0.6, z=0.3)
            _spandrel(wd / 2, ht, arched, True, depth=0.6, z=0.3)
    return f"Door_{wd:g}x{ht:g}_{arched:g}", build


def door(w, u0, u1, v0=0.0, v1=DOOR[1], d=None, arched=1.1, sid=None, lock="lockpick"):
    name, build = door_unit(round(u1 - u0, 2), round(v1 - v0, 2), arched)
    d = w["t"] / 2 - 0.4 if d is None else d
    place(name, build, wp(w, (u0 + u1) / 2, v0, d), wbasis(w))
    b = B()
    b.doors.append(dict(id=sid or f"Door{len(b.doors) + 1}", c=list(wp(w, (u0 + u1) / 2, (v0 + v1) / 2, d)),
                        size=[u1 - u0, v1 - v0, 0.5], n=list(w["n"]), lock=lock))


# ------------------------------------------------------------------ floors, stairs, partitions
def boards(x0, x1, z0, z1, y, holes=(), along="x", key="Boards_Floor", joists=True, seed=1):
    r = random.Random(seed)
    if along == "x":
        z = z0
        while z < z1 - 0.05:
            wdt = min(r.uniform(1.3, 1.8), z1 - z)
            spans = [(x0, x1)]
            for hx0, hx1, hz0, hz1 in holes:
                if z < hz1 and z + wdt > hz0:
                    spans = [(a, b) for s0, s1 in spans for a, b in ((s0, min(s1, hx0)), (max(s0, hx1), s1)) if b - a > 0.2]
            for a, b in spans:
                box(key, ((a + b) / 2, y - 0.15, z + wdt / 2), (b - a, 0.3, wdt - 0.06), jitter=0.01)
            z += wdt
    else:
        x = x0
        while x < x1 - 0.05:
            wdt = min(r.uniform(1.3, 1.8), x1 - x)
            spans = [(z0, z1)]
            for hx0, hx1, hz0, hz1 in holes:
                if x < hx1 and x + wdt > hx0:
                    spans = [(a, b) for s0, s1 in spans for a, b in ((s0, min(s1, hz0)), (max(s0, hz1), s1)) if b - a > 0.2]
            for a, b in spans:
                box(key, (x + wdt / 2, y - 0.15, (a + b) / 2), (wdt - 0.06, 0.3, b - a), jitter=0.01)
            x += wdt
    if joists:
        # joists run across the boards, every 2.4, trimmed round the holes; a bridging beam down the middle
        if along == "x":
            x = x0 + 1.2
            while x < x1 - 0.6:
                spans = [(z0, z1)]
                for hx0, hx1, hz0, hz1 in holes:
                    if hx0 - 0.4 < x < hx1 + 0.4:
                        spans = [(a, b) for s0, s1 in spans for a, b in ((s0, min(s1, hz0)), (max(s0, hz1), s1)) if b - a > 0.4]
                for a, b in spans:
                    beam("Oak", (x, y - 0.75, a), (x, y - 0.75, b), 0.55, 0.9, jitter=0.03)
                x += 2.4
        else:
            z = z0 + 1.2
            while z < z1 - 0.6:
                spans = [(x0, x1)]
                for hx0, hx1, hz0, hz1 in holes:
                    if hz0 - 0.4 < z < hz1 + 0.4:
                        spans = [(a, b) for s0, s1 in spans for a, b in ((s0, min(s1, hx0)), (max(s0, hx1), s1)) if b - a > 0.4]
                for a, b in spans:
                    beam("Oak", (a, y - 0.75, z), (b, y - 0.75, z), 0.55, 0.9, jitter=0.03)
                z += 2.4
    for (a0, a1, c0, c1) in _rect_minus((x0, x1, z0, z1), holes):
        B().collider(((a0 + a1) / 2, y - 0.4, (c0 + c1) / 2), (a1 - a0, 0.8, c1 - c0))


def _rect_minus(rect, holes):
    x0, x1, z0, z1 = rect
    out = []
    for (u0, u1, v0, v1) in wall_rects(x1, z0, z1, [(h[0], h[1], h[2], h[3]) for h in holes], x0):
        out.append((u0, u1, v0, v1))
    return out


def flags(x0, x1, z0, z1, y, key="Flag", seed=2, holes=()):
    """stone flag floor (irregular courses)"""
    r = random.Random(seed)
    z = z0
    while z < z1 - 0.1:
        h = min(r.uniform(1.6, 2.6), z1 - z)
        x = x0 - r.uniform(0, 1.2)
        while x < x1:
            ln = r.uniform(1.8, 3.2)
            a, b = max(x, x0), min(x + ln, x1)
            if b - a > 0.3 and not any(hx0 < (a + b) / 2 < hx1 and hz0 < z + h / 2 < hz1 for hx0, hx1, hz0, hz1 in holes):
                box(key, ((a + b) / 2, y - 0.3 + r.uniform(-0.02, 0.03), z + h / 2), (b - a - 0.1, 0.6, h - 0.1), jitter=0.02,
                    seed=r.randrange(1 << 30), chamfer=0.06)
            x += ln
        z += h
    B().collider(((x0 + x1) / 2, y - 0.4, (z0 + z1) / 2), (x1 - x0, 0.8, z1 - z0))


def stair(x, z, y0, y1, dirn, width=4.0, tread=1.3, key="Boards", rail=True, ceiling=None):
    """straight oak stair from (x, y0, z) (front of the bottom step, centre) climbing along dirn (unit xz) to y1.
    Returns the floor opening (x0, x1, z0, z1) the storey above needs for >= 7.5 studs headroom."""
    d = V((dirn[0], 0, dirn[1])).normalized()
    side = V((-d.z, 0, d.x))
    n = max(2, round((y1 - y0) / 1.0))
    rise = (y1 - y0) / n
    p0 = V((x, y0, z))
    for i in range(n):
        c = p0 + d * (tread * (i + 0.5)) + V((0, rise * (i + 1) - 0.18, 0))
        box(key + "_Stair", c, (width - 0.4, 0.36, tread + 0.15), frame(side, YV), jitter=0.01)
        box(key + "_Stair", p0 + d * (tread * i + 0.12) + V((0, rise * (i + 0.5), 0)), (width - 0.5, rise - 0.36, 0.2), frame(side, YV))
    L = tread * n
    for s in (-1, 1):
        a = p0 + side * s * (width / 2 - 0.2) + V((0, rise * 0.3, 0))
        bb = p0 + side * s * (width / 2 - 0.2) + d * L + V((0, y1 - y0 + rise * 0.3, 0))
        beam("Oak", a - d * 0.3, bb + d * 0.2, 0.4, 1.3, up=(0, 1, 0))
    if rail:
        s = 1
        top = p0 + side * s * (width / 2 + 0.1) + d * L + V((0, y1 - y0, 0))
        bot = p0 + side * s * (width / 2 + 0.1)
        for t_ in (0.0, 0.5, 1.0):
            q = bot.lerp(top, t_)
            beam("Oak", q, q + V((0, 3.4, 0)), 0.4, 0.4)
        beam("Oak", bot + V((0, 3.4, 0)), top + V((0, 3.4, 0)), 0.35, 0.35)
    # collider: a ramp
    mid = p0 + d * (L / 2) + V((0, (y1 - y0) / 2 - 0.4, 0))
    slope = (d * L + V((0, y1 - y0, 0)))
    B().collider(mid, (slope.length, 0.8, width), frame(slope, YV) @ Matrix(((1, 0, 0), (0, 1, 0), (0, 0, 1))))
    # opening above: from the step where headroom < 7.5 to the top
    k = max(0, math.floor(((ceiling or y1) - 7.5 - y0) / rise))
    a = p0 + d * (tread * k)
    bb = p0 + d * (L + 0.6)
    xs = sorted([(a - side * width / 2).x, (a + side * width / 2).x, (bb - side * width / 2).x, (bb + side * width / 2).x])
    zs = sorted([(a - side * width / 2).z, (a + side * width / 2).z, (bb - side * width / 2).z, (bb + side * width / 2).z])
    return (xs[0] - 0.2, xs[-1] + 0.2, zs[0] - 0.2, zs[-1] + 0.2)


def partition(p0, p1, y0, y1, doors=(), key="Plaster_In", posts=True):
    """internal wall from p0 to p1 (xz), doors = (u0, u1) along it (8.5 high)"""
    a, b = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    u = (b - a).normalized()
    n = u.cross(YV)
    w = W(a, u, n, (b - a).length, 0.7)
    holes = [(d0, d1, y0, y0 + 8.5) for d0, d1 in doors]
    plaster(w, wall_rects(w["L"], y0, y1, holes), key=key, depth=0.6)
    if posts:
        for d0, d1 in doors:
            timber(w, d0 - 0.6, d0, y0, y1, depth=0.75)
            timber(w, d1, d1 + 0.6, y0, y1, depth=0.75)
            timber(w, d0 - 0.6, d1 + 0.6, y0 + 8.5, y0 + 9.1, depth=0.75)
    for r_ in wall_rects(w["L"], y0, y1, holes):
        B().collider(wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2), (r_[1] - r_[0], r_[3] - r_[2], 0.7), wbasis(w))
    return w


# ------------------------------------------------------------------ plinth, steps, chimneys
def plinth(x0, x1, z0, z1, top=2.2, holes=None, key="Stone", seed=3, out=0.2):
    """rubble plinth under a framed storey, run down below the ground under each wall"""
    holes = holes or {}
    walls = rect_walls(x0 - out, x1 + out, z0 - out, z1 + out, t=1.3)
    g = B().ground
    for side, w in walls.items():
        lo = min(g(*_xz(wp(w, u, 0, 0.65))) for u in [w["L"] * i / 8 for i in range(9)]) - 1.2
        hs = [(h0, h1, lo - 1, top + 1) for h0, h1 in holes.get(side, ())]
        stone_face(key, w, 0.65, 0, w["L"], min(lo, -0.5), top, holes=hs, seed=seed_of(seed, side), course=(0.8, 1.2))
        for r_ in wall_rects(w["L"], min(lo, -0.5), top, hs):
            box("Stone_Core", wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, -0.2), (r_[1] - r_[0], r_[3] - r_[2], 1.0), wbasis(w))


def _xz(p):
    return (p.x, p.z)


def steps_out(w, uc, width, y_top=0.0, depth=1.5, key="Stone", rise=0.85, landing=0.0):
    """stone steps from a door threshold (y_top) down to the ground in front of wall w"""
    g = B().ground
    m = wbasis(w)
    base = wp(w, uc, y_top, w["t"] / 2)
    if landing:
        box(key, base + w["n"] * (landing / 2) + V((0, -0.3, 0)), (width + 1.0, 0.6, landing), m, jitter=0.02, chamfer=0.06)
        B().collider(base + w["n"] * (landing / 2) + V((0, -0.4, 0)), (width + 1.0, 0.8, landing), m)
    y = y_top
    k = 0
    while True:
        dist = landing + depth * (k + 0.5)
        gy = g(*_xz(base + w["n"] * dist))
        if y - gy < rise * 0.6 or k > 14:
            break
        y -= rise
        c = base + w["n"] * dist + V((0, y + rise / 2 - 0.3 - (y + rise / 2 - 0.3 - gy) / 2 - 0.0, 0))
        hgt = (y + rise) - gy + 0.6
        box(key, base + w["n"] * dist + V((0, y + rise - hgt / 2, 0)), (width + 0.6 + 0.2 * (k % 2), hgt, depth + 0.1), m,
            jitter=0.02, seed=seed_of(uc, k), chamfer=0.08)
        B().collider(base + w["n"] * dist + V((0, y + rise - 0.4, 0)), (width + 0.6, 0.8, depth), m)
        k += 1
    return k


def chimney(x0, x1, z0, z1, y0, y1, key="Stone_Chimney", style="rubble", pots=2, seed=5, cap=True):
    """a masonry stack (outer faces coursed), cap course and pots; registers the roof skip and smoke sockets"""
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    box(key + "_Core" if key != "Stone_Chimney" else "Stone_Core", (cx, (y0 + y1) / 2, cz), (x1 - x0 - 0.4, y1 - y0, z1 - z0 - 0.4))
    ws = rect_walls(x0, x1, z0, z1, t=0.01)
    for i, (s, w) in enumerate(ws.items()):
        if style == "brick":
            panel(key, w, [(0, w["L"], y0, y1)], d=-0.3, depth=0.6, vofs=0.21 * (i % 2))
        elif style == "ashlar":
            ashlar_face(key, w, 0.0, 0, w["L"], courses(y0, y1, 1.2), seed=seed + i)
        else:
            stone_face(key, w, 0.0, 0, w["L"], y0, y1, seed=seed + i, course=(0.7, 1.1), slen=(1.0, 2.0), depth=0.9, proud=(0.03, 0.1), tilt=0.3)
    if cap:
        box(key, (cx, y1 + 0.35, cz), (x1 - x0 + 0.7, 0.7, z1 - z0 + 0.7), jitter=0.04, chamfer=0.1)
        box(key, (cx, y1 + 0.85, cz), (x1 - x0 - 0.2, 0.4, z1 - z0 - 0.2), jitter=0.04)
    span = (x1 - x0) if (x1 - x0) >= (z1 - z0) else (z1 - z0)
    for k in range(pots):
        f = (k + 0.5) / pots - 0.5
        px, pz = (cx + f * (x1 - x0 - 1.2), cz) if (x1 - x0) >= (z1 - z0) else (cx, cz + f * (z1 - z0 - 1.2))
        place("ChimneyPot", _pot, (px, y1 + 1.05, pz), Matrix.Identity(3))
        B().fx.append(dict(name="ChimneySmoke", kind="ChimneySmoke", p=[px, y1 + 3.4, pz], n=[0, 1, 0]))
    B().skip.append((x0 - 0.3, x1 + 0.3, z0 - 0.3, z1 + 0.3, y0))
    B().collider((cx, (y0 + y1) / 2, cz), (x1 - x0, y1 - y0, z1 - z0))
    return span


def _pot():
    with paint(0):
        cyl("Props", (0, 0, 0), (0, 1.9, 0), 0.55, 0.42, sides=10)
        cyl("Props", (0, 1.9, 0), (0, 2.2, 0), 0.5, 0.5, sides=10)


# ------------------------------------------------------------------ roofs
def _span(poly, t):
    xs = []
    n = len(poly)
    for i in range(n):
        (x0, t0), (x1, t1) = poly[i], poly[(i + 1) % n]
        if (t0 - t) * (t1 - t) <= 0 and abs(t1 - t0) > 1e-9:
            xs.append(x0 + (x1 - x0) * (t - t0) / (t1 - t0))
        elif abs(t1 - t0) <= 1e-9 and abs(t0 - t) < 1e-9:
            xs += [x0, x1]
    return (min(xs), max(xs)) if xs else None


def _vspan(poly, x):
    return _span([(t, x_) for x_, t in poly], x)


class Plane:
    def __init__(self, E0, ex, es, poly):
        self.E0, self.ex, self.es = V(E0), V(ex).normalized(), V(es).normalized()
        self.n = self.ex.cross(self.es)
        self.poly = poly

    def at(self, x, t, h=0.0):
        return self.E0 + self.ex * x + self.es * t + self.n * h


def cover(P, kind, key, seed, holes=(), tmax=None):
    """lay slates / plain clay tiles / thatch coats over plane P inside its polygon"""
    r = random.Random(seed)
    tops = [t for _, t in P.poly]
    t_top = max(tops) if tmax is None else tmax
    m = frame(P.ex, P.es)
    skips = B().skip
    def skipped(x, t, wdt=0.0):
        p = P.at(x, t)
        if any(a - wdt / 2 < p.x < b + wdt / 2 and c < p.z < d and p.y > ymin for a, b, c, d, ymin in skips):
            return True
        return any(h0 < x < h1 and ht0 < t < ht1 for h0, h1, ht0, ht1 in holes)
    if kind in ("slate", "tile"):
        s = -0.15
        k = 0
        while s < t_top - 0.45:
            f = max(0.0, s / t_top)
            if kind == "slate":
                length = 2.7 - 0.8 * f
                gauge = 0.46 * length
                wmin, wmax, th, lift = 1.35 * (1.08 - 0.25 * f), 1.95 * (1.08 - 0.25 * f), 0.14, 0.36
            else:
                length, gauge, wmin, wmax, th, lift = 1.7, 0.62, 1.0, 1.15, 0.16, 0.34
            sp_lo = _span(P.poly, max(0.0, min(s + 0.1, t_top)))
            sp_hi = _span(P.poly, min(s + length * 0.9, t_top))
            if not sp_lo or not sp_hi:
                s += gauge
                k += 1
                continue
            xa, xb = max(sp_lo[0], sp_hi[0]) - 0.15, min(sp_lo[1], sp_hi[1]) + 0.15
            if k == 0 and kind == "slate":   # doubled eave course
                x = xa
                while x < xb:
                    wdt = min(r.uniform(1.6, 2.2), xb - x)
                    if wdt > 0.4 and not skipped(x + wdt / 2, s + 0.6):
                        prism(key, [(-wdt / 2 + 0.04, -0.6), (wdt / 2 - 0.04, -0.6), (wdt / 2 - 0.04, 0.6), (-wdt / 2 + 0.04, 0.6)], 0.12,
                              P.at(x + wdt / 2, s + 0.6, 0.16), m, seed=r.randrange(1 << 30), back=False)
                    x += wdt
            x = xa - (r.uniform(0.3, 0.9) if k % 2 else 0)
            while x < xb:
                wdt = r.uniform(wmin, wmax)
                x0, x1 = max(x, xa), min(x + wdt, xb)
                xc = (x0 + x1) / 2
                if x1 - x0 > 0.35 and not skipped(xc, s + length / 2, x1 - x0):
                    tilt = Matrix.Rotation(-0.046 + r.uniform(-0.008, 0.008), 3, "X") @ Matrix.Rotation(r.uniform(-0.012, 0.012), 3, "Z")
                    hw, hl = (x1 - x0 - 0.07) / 2, length / 2
                    if kind == "slate":
                        ch = r.uniform(0.08, 0.2)
                        pts = [(-hw + ch, -hl), (hw - ch * r.uniform(0.4, 1), -hl), (hw, -hl + ch), (hw, hl), (-hw, hl), (-hw, -hl + ch * r.uniform(0.4, 1))]
                        prism(key, pts, th, P.at(xc, s + length / 2, lift + r.uniform(0, 0.04)), m @ tilt, seed=r.randrange(1 << 30), back=False)
                    else:   # plain tile with a camber: a 3-facet front
                        box(key, P.at(xc, s + length / 2, lift + r.uniform(0, 0.03)), (2 * hw, 2 * hl, th), m @ tilt,
                            jitter=0.015, seed=r.randrange(1 << 30), chamfer=0.07, open_back=True)
                x += wdt
            s += gauge
            k += 1
    elif kind == "thatch":
        # long-straw coats: full-width courses with a rounded, proud nose that thins upslope, so each coat's nose stands
        # over the one below (the banded look of a real thatch), the whole a thick soft blanket; chunks 2.4-3.6 wide
        # undulate a little in reach and thickness
        o0 = P.at(0, 0, 0)
        es = (P.at(0, 1, 0) - o0).normalized()
        ex = (P.at(1, 0, 0) - o0).normalized()
        nrm = (P.at(0, 0, 1) - o0).normalized()
        basis = Matrix((es, nrm, ex)).transposed()
        gauge, L = 1.45, 3.4
        s = -1.2
        k = 0
        while s < t_top - 0.6:
            sp_lo = _span(P.poly, max(0.0, min(s + 0.4, t_top)))
            sp_hi = _span(P.poly, min(s + L * 0.7, t_top))
            if sp_lo and sp_hi:
                ext = 0.7 if k == 0 else 0.3
                xa, xb = max(sp_lo[0], sp_hi[0]) - ext, min(sp_lo[1], sp_hi[1]) + ext
                x = xa
                while x < xb - 0.3:
                    wdt = min(r.uniform(3.6, 5.6), xb - x)
                    if xb - (x + wdt) < 1.0:
                        wdt = xb - x
                    xc = x + wdt / 2
                    if not skipped(xc, s + L / 2, wdt):
                        th = (1.9 if k == 0 else 1.35) + r.uniform(-0.08, 0.1)
                        ds = r.uniform(-0.06, 0.06)
                        prof = [(0.35, 0.0), (L, 0.0), (L, th * 0.5), (1.1, th), (0.55, th * 0.96), (0.18, th * 0.78), (0.0, th * 0.45),
                                (0.06, th * 0.15)]
                        prism(key, prof, wdt + 0.02, P.at(xc, s + ds, 0.25), basis, seed=r.randrange(1 << 30))
                    x += wdt
            s += gauge
            k += 1


def deck(P, key="Boards_Deck", rafter_key="Oak_Roof", spacing=2.4, seed=1, rafters=True):
    r = random.Random(seed)
    tops = [t for _, t in P.poly]
    t_top = max(tops)
    m = frame(P.ex, P.es)
    s = 0.0
    while s < t_top - 0.05:
        wdt = min(r.uniform(1.4, 1.8), t_top - s)
        sp = _span(P.poly, s + wdt / 2)
        if sp and sp[1] - sp[0] > 0.3:
            box(key, P.at((sp[0] + sp[1]) / 2, s + wdt / 2, 0.15), (sp[1] - sp[0], wdt - 0.05, 0.3), m, jitter=0.02)
        s += wdt
    if rafters:
        xs = [x for x, _ in P.poly]
        x = min(xs) + 0.6
        while x < max(xs) - 0.3:
            vs = _vspan(P.poly, x)
            if vs and vs[1] - vs[0] > 0.8:
                beam(rafter_key, P.at(x, vs[0], -0.45), P.at(x, vs[1] - 0.3, -0.45), 0.6, 0.9, up=P.n, jitter=0.03)
            x += spacing


def roof(x0, x1, z0, z1, y, pitch=50.0, axis="x", eave=1.8, verge=1.4, cover_kind="slate", hip=(0.0, 0.0),
         gable=("plaster", "plaster"), key=None, seed=11, barge=True, ridge=True, holes=None, deckit=True, lean=0.0):
    """pitched roof over the wall-plate rectangle (outer faces). axis = ridge direction. hip = hip fraction per end
    (0 gable, 0.3-0.5 half-hip, 1 full hip), ends ordered along the ridge axis (-, +). Returns geometry facts."""
    key = key or {"slate": "Slate", "tile": "Tile", "thatch": "Thatch"}[cover_kind]
    p = math.radians(pitch)
    cp, sp_, tp = math.cos(p), math.sin(p), math.tan(p)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    if axis == "x":
        hx, hz = (x1 - x0) / 2, (z1 - z0) / 2
        R = Matrix.Identity(3)
    else:
        hx, hz = (z1 - z0) / 2, (x1 - x0) / 2
        R = Matrix(((0, 0, -1), (0, 1, 0), (1, 0, 0)))   # local X -> +z, local Z -> -x
    C = V((cx, 0, cz))
    shear = Matrix(((1, lean, 0), (0, 1, 0), (0, 0, 1)))

    def G(q):  # roof-local -> building
        return C + R @ (shear @ V(q))

    def D(q):
        return R @ V(q)

    rise = hz * tp
    yr = y + rise
    ye = y - eave * tp
    fa, fb = hip
    va = eave if fa > 0 else verge
    vb = eave if fb > 0 else verge
    tr = (hz + eave) / cp
    qa, qb = (1 - fa) * hz, (1 - fb) * hz

    def main_poly(fl, fr, vl, vr, ql, qr):
        pts = [(-hx - vl, 0.0), (hx + vr, 0.0)]
        if fr > 0:
            pts += [(hx + vr, ql * 0 + qr / cp), (hx - fr * hz, tr)]
        else:
            pts += [(hx + vr, tr)]
        if fl > 0:
            pts += [(-hx + fl * hz, tr), (-hx - vl, ql / cp)]
        else:
            pts += [(-hx - vl, tr)]
        return pts

    planes = []
    planes.append(("front", Plane(G((0, ye, hz + eave)), D((1, 0, 0)), D((0, sp_, -cp)), main_poly(fa, fb, va, vb, qa, qb))))
    planes.append(("back", Plane(G((0, ye, -(hz + eave))), D((-1, 0, 0)), D((0, sp_, cp)), main_poly(fb, fa, vb, va, qb, qa))))
    yh = {}
    for end, f, sgn in (("a", fa, -1), ("b", fb, 1)):
        yh[end] = y + rise * (1 - f)
        if f > 0:
            wdt = f * hz + eave
            E0 = G((sgn * (hx + eave), yh[end] - eave * tp, 0))
            es = D((-sgn * cp, sp_, 0))
            ex = D((0, 0, 1 if sgn < 0 else -1))
            planes.append((end, Plane(E0, ex, es, [(-wdt, 0.0), (wdt, 0.0), (0.0, wdt / cp)])))
    hl = holes or {}
    for name, P in planes:   # a walkable slab under each roof plane (roof ladders, chases over the roofs)
        xs, ts = [q[0] for q in P.poly], [q[1] for q in P.poly]
        nrm = P.n if P.n.y > 0 else -P.n
        B().collider(P.at((min(xs) + max(xs)) / 2, (min(ts) + max(ts)) / 2) - nrm * 0.4, (max(xs) - min(xs), max(ts) - min(ts), 0.8),
                     Matrix((P.ex, P.es, P.ex.cross(P.es))).transposed())
    for name, P in planes:
        if deckit:
            deck(P, seed=seed_of(seed, name), rafters=cover_kind != "thatch" or True)
        cover(P, cover_kind, f"{key}_{'F' if name == 'front' else 'B' if name == 'back' else 'E'}", seed_of(seed, name, 2), holes=hl.get(name, ()))
    # ridge, hips
    ra, rb = (-hx + fa * hz, hx - fb * hz)
    ra = ra if fa > 0 else -hx - verge
    rb = rb if fb > 0 else hx + verge
    rkey = f"{key}_R"
    if ridge:
        if cover_kind == "thatch":
            a, b = G((ra - 0.4, yr + 1.1, 0)), G((rb + 0.4, yr + 1.1, 0))
            cyl(rkey, a, b, 1.25, sides=10)
            # block-cut ridge with points, pinned by hazel liggers
            n = int((rb - ra) / 2.0)
            for side in (1, -1):
                for i in range(n):
                    xa_ = ra + (rb - ra) * i / n
                    xb_ = ra + (rb - ra) * (i + 1) / n
                    q = [(xa_, 0.0), (xb_, 0.0), ((xa_ + xb_) / 2, -1.4)]
                    base = G(((xa_ + xb_) / 2, yr + 0.55, side * 0.95))
                    mm = frame(D((1, 0, 0)), D((0, -sp_, side * cp)))
                    prism(rkey, [(-(xb_ - xa_) / 2, 0), ((xb_ - xa_) / 2, 0), (0, 1.6)], 0.5, base, mm, seed=seed_of(seed, i, side))
                lig = [G((ra + (rb - ra) * i / 24, yr + 0.55 + 0.25, side * 1.55)) for i in range(25)]
                sweep("Oak_Roof", lig, 0.16, 0.16, up=D((0, cp, side * sp_)))
        elif cover_kind == "tile":
            x = ra
            while x < rb - 0.2:
                ln = min(1.5, rb - x)
                cyl(rkey, G((x, yr + 0.55, 0)), G((x + ln - 0.05, yr + 0.55, 0)), 0.62, sides=8, seed=seed_of(seed, x))
                x += ln
        else:
            x = ra
            while x < rb - 0.2:
                ln = min(1.9, rb - x)
                box(rkey, G((x + ln / 2, yr + 0.75, 0)), (ln - 0.06, 0.55, 1.5), R, jitter=0.04, chamfer=0.08)
                x += ln
    for end, f, sgn in (("a", fa, -1), ("b", fb, 1)):
        if f <= 0:
            continue
        top = G((sgn * (hx - f * hz), yr, 0))
        for zs in (1, -1):
            low = G((sgn * (hx + eave), yh[end] - eave * tp, zs * (f * hz + eave)))
            dl = (top - low)
            L = dl.length
            nn = (D((-sgn * sp_, cp, 0)) + D((0, cp, zs * sp_))).normalized()
            k = 0
            while k * 1.6 < L:
                c = low + dl.normalized() * min(L - 0.4, k * 1.6 + 0.8) + nn * 0.75
                if cover_kind == "thatch":
                    pass
                elif cover_kind == "tile":
                    cyl(rkey, c - dl.normalized() * 0.75, c + dl.normalized() * 0.75, 0.55, sides=8)
                else:
                    box(rkey, c, (1.55, 0.5, 1.3), frame(dl, nn), jitter=0.03, chamfer=0.06)
                k += 1
    # gables
    out = dict(ridge_y=yr, eave_y=ye, planes={n: P for n, P in planes}, hip_y=yh, R=R, C=C, hx=hx, hz=hz)
    for end, f, sgn, gk in (("a", fa, -1, gable[0]), ("b", fb, 1, gable[1])):
        if f >= 1 or gk is None:
            continue
        wl = W(G((sgn * (hx - T / 2), 0, sgn * hz)), D((0, 0, -sgn)), D((sgn, 0, 0)), 2 * hz,
               T if gk in ("plaster", "board") else 1.6)
        top_v = yh[end]
        if gk == "plaster":
            poly = [(0, y), (2 * hz, y)] + ([(hz + f * hz, top_v), (hz - f * hz, top_v)] if f > 0 else [(hz, yr - 0.3)])
            prism("Plaster", poly, CORE, wl["o"], wbasis(wl))
            collar = y + (top_v - y) * 0.55
            half = hz - (collar + 0.8 - y) / tp
            if half > 1.0:
                timber(wl, hz - half, hz + half, collar, collar + 0.6)
            for du in (-0.62, -0.26, 0.26, 0.62):
                u = hz + du * hz
                tv = y + (hz - abs(u - hz)) * tp - 0.4
                tv = min(tv, top_v - 0.3)
                if tv > y + 1:
                    timber(wl, u - 0.3, u + 0.3, y, tv)
            timber(wl, 0, 2 * hz, y - 0.8, y)
        elif gk == "board":
            u = 0.0
            while u < 2 * hz:
                wd = 1.1
                tv = min(y + (hz - abs(u + wd / 2 - hz)) * tp, top_v) - 0.2
                if tv > y + 0.3:
                    box("Boards_Gable", wp(wl, u + wd / 2, (y + tv) / 2, 0.1 * ((int(u / wd)) % 2)), (wd - 0.05, tv - y, 0.35), wbasis(wl), jitter=0.02)
                u += wd
        elif gk in ("stone", "brick", "ashlar"):
            kk = {"stone": "Stone", "brick": "Brick", "ashlar": "Ashlar"}[gk]
            prism("Stone_Core", [(0, y), (2 * hz, y)] + ([(hz + f * hz, top_v), (hz - f * hz, top_v)] if f > 0 else [(hz, yr - 0.6)]),
                  1.0, wp(wl, 0, 0, -0.2), wbasis(wl))
            if gk == "brick":
                prism(kk, [(0, y), (2 * hz, y)] + ([(hz + f * hz, top_v), (hz - f * hz, top_v)] if f > 0 else [(hz, yr - 0.6)]),
                      0.6, wp(wl, 0, 0, wl["t"] / 2 - 0.3), wbasis(wl))
            else:
                stone_face(kk, wl, wl["t"] / 2, 0, 2 * hz, y, top_v if f > 0 else yr - 0.6, seed=seed_of(seed, end),
                           tri=None if f > 0 else (hz, yr - 0.6))
        out["gable_" + end] = wl
        if barge and cover_kind != "thatch":
            for zs in (1, -1):
                lo = G((sgn * (hx + verge - 0.2), ye - 0.3, zs * (hz + eave)))
                hi_ = G((sgn * (hx + verge - 0.2), (top_v if f > 0 else yr) + 0.1, zs * (f * hz if f > 0 else 0.0)))
                beam("Oak_Roof", lo, hi_, 0.35, 1.2, up=D((0, cp, zs * sp_)), jitter=0.03)
    return out


# ------------------------------------------------------------------ jetties and trim
def jetty(w, v, proj, spacing=1.6, key="Oak", brackets=()):
    """joist ends projecting through wall w at level v (top of the joists), bressumer at the outer end,
    curved brackets under the bressumer at the listed u positions"""
    m = wbasis(w)
    u = 0.6
    while u < w["L"] - 0.4:
        beam(key, wp(w, u, v - 0.45, -w["t"] / 2), wp(w, u, v - 0.45, w["t"] / 2 + proj - 0.3), 0.7, 0.9, up=(0, 1, 0))
        u += spacing
    box(key, wp(w, w["L"] / 2, v - 0.55, w["t"] / 2 + proj - 0.1), (w["L"] + 2 * proj, 1.1, 0.8), m, jitter=0.03)
    for ub in brackets:
        prof = [(0.0, 0.0), (0.0, 0.6), (proj - 0.2, 0.0)] + [(proj - 0.2 - (proj - 0.2) * (1 - math.cos(t)), -2.6 * math.sin(t))
                                                               for t in [k / 6 * math.pi / 2 for k in range(1, 7)]]
        prof = [(x, y) for x, y in prof]
        prism(key, prof[::-1], 0.6, wp(w, ub, v - 1.1, w["t"] / 2), Matrix((w["n"], YV, w["n"].cross(YV))).transposed())


def string_course(w, v, u0=None, u1=None, key="Ashlar", proj=0.35, h=0.6):
    u0 = 0 if u0 is None else u0
    u1 = w["L"] if u1 is None else u1
    box(key, wp(w, (u0 + u1) / 2, v, w["t"] / 2 + proj / 2), (u1 - u0 + 2 * proj, h, proj + 0.4), wbasis(w), jitter=0.01, chamfer=0.08)


# ------------------------------------------------------------------ furniture and props (units where repeated)
def counter(p0, p1, h=4.2, depth=2.2, key="Furniture"):
    a, b = V(p0), V(p1)
    u = (b - a).normalized()
    m = frame(u, YV)
    L = (b - a).length
    c = (a + b) / 2
    box(key, c + V((0, h - 0.2, 0)), (L + 0.3, 0.4, depth + 0.3), m, jitter=0.02)
    box(key, c + V((0, (h - 0.4) / 2, 0)) + m.col[2] * (depth / 2 - 0.2), (L, h - 0.4, 0.35), m, jitter=0.02)
    for s in (-1, 1):
        box(key, c + u * s * (L / 2 - 0.2) + V((0, (h - 0.4) / 2, 0)), (0.4, h - 0.4, depth), m, jitter=0.02)
    box(key, c + V((0, 1.4, 0)), (L - 0.4, 0.25, depth - 0.4), m)
    B().collider(c + V((0, h / 2, 0)), (L + 0.3, h, depth + 0.3), m)


def shelves(p0, p1, h=8.0, depth=1.4, levels=4, key="Furniture"):
    a, b = V(p0), V(p1)
    u = (b - a).normalized()
    m = frame(u, YV)
    L = (b - a).length
    c = (a + b) / 2
    for s in (-1, 1):
        box(key, c + u * s * (L / 2 - 0.15) + V((0, h / 2, 0)), (0.3, h, depth), m, jitter=0.02)
    for i in range(levels):
        y = 0.6 + (h - 1.0) * i / (levels - 1)
        box(key, c + V((0, y, 0)), (L, 0.22, depth), m, jitter=0.02)
    return [c + V((0, 0.6 + (h - 1.0) * i / (levels - 1) + 0.12, 0)) for i in range(levels)], u, m


def _barrel():
    r, h = 1.05, 3.0
    pts = []
    for i in range(7):
        t = i / 6
        y = h * t
        rr = r * (0.86 + 0.14 * math.sin(math.pi * t))
        pts.append((y, rr))
    A = 12
    for (y0, r0), (y1, r1) in zip(pts, pts[1:]):
        cyl("Furniture", (0, y0, 0), (0, y1, 0), r0, r1, sides=A, caps=False)
    cyl("Furniture", (0, 0, 0), (0, 0.05, 0), 0.9, sides=A)
    cyl("Furniture", (0, h - 0.05, 0), (0, h, 0), 0.9, sides=A)
    for y in (0.5, h - 0.5):
        rr = r * (0.86 + 0.14 * math.sin(math.pi * y / h)) + 0.04
        cyl("Iron", (0, y - 0.15, 0), (0, y + 0.15, 0), rr, sides=A, caps=False)


def _crate():
    s = 2.4
    for y in (0.15, s - 0.15):
        for z in (-s / 2 + 0.15, s / 2 - 0.15):
            box("Furniture", (0, y, z), (s, 0.3, 0.3))
        for x in (-s / 2 + 0.15, s / 2 - 0.15):
            box("Furniture", (x, y, 0), (0.3, 0.3, s - 0.6))
    for x in (-s / 2 + 0.15, s / 2 - 0.15):
        for z in (-s / 2 + 0.15, s / 2 - 0.15):
            box("Furniture", (x, s / 2, z), (0.3, s - 0.6, 0.3))
    for f, (c, sz) in enumerate((((0, s / 2, s / 2 - 0.05), (s - 0.4, s - 0.5, 0.12)), ((0, s / 2, -s / 2 + 0.05), (s - 0.4, s - 0.5, 0.12)),
                                 ((s / 2 - 0.05, s / 2, 0), (0.12, s - 0.5, s - 0.4)), ((-s / 2 + 0.05, s / 2, 0), (0.12, s - 0.5, s - 0.4)),
                                 ((0, s - 0.05, 0), (s - 0.4, 0.12, s - 0.4)))):
        box("Boards", c, sz)


def _sack():
    with paint(9):
        blob("Props", (0, 0.9, 0), (0.95, 0.95, 0.75), seg=8, rings=5, rough=0.1)
        cyl("Props", (0, 1.7, 0), (0, 2.2, 0), 0.32, 0.4, sides=6)


def _lantern():
    box("Iron", (0, 1.45, 0), (0.9, 0.12, 0.9))
    box("Iron", (0, 0.05, 0), (0.8, 0.1, 0.8))
    for x in (-0.38, 0.38):
        for z in (-0.38, 0.38):
            box("Iron", (x, 0.75, z), (0.08, 1.4, 0.08))
    cyl("Iron", (0, 1.5, 0), (0, 1.9, 0), 0.25, 0.1, sides=6)
    B().glass.append(dict(kind="LanternGlass", c=[0, 0.75, 0], size=[0.7, 1.25, 0.7], basis=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))
    B().lights.append(dict(name="Lantern", kind="Lantern", p=[0, 0.8, 0], brightness=0.7, range=14, color=(255, 190, 120)))


def wall_lantern(w, u, v, d=None):
    """iron bracket + lantern on a wall"""
    d = w["t"] / 2 if d is None else d
    m = wbasis(w)
    beam("Iron", wp(w, u, v + 2.6, d), wp(w, u, v + 2.6, d + 1.8), 0.18, 0.18)
    beam("Iron", wp(w, u, v + 1.2, d), wp(w, u, v + 2.5, d + 1.5), 0.14, 0.14)
    place("Lantern", _lantern, wp(w, u, v + 0.5, d + 1.6), m)


def barrel(p, yaw=0.0):
    place("Barrel", _barrel, p, Matrix.Rotation(yaw, 3, "Y"))


def crate(p, yaw=0.0):
    place("Crate", _crate, p, Matrix.Rotation(yaw, 3, "Y"))


def sack(p, yaw=0.0):
    place("Sack", _sack, p, Matrix.Rotation(yaw, 3, "Y"))


def table(c, L=6.0, Wd=3.0, h=3.4, yaw=0.0, key="Furniture"):
    m = Matrix.Rotation(yaw, 3, "Y")
    c = V(c)
    box(key, c + V((0, h - 0.2, 0)), (L, 0.35, Wd), m, jitter=0.02)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(key, c + m @ V((sx * (L / 2 - 0.5), (h - 0.35) / 2, sz * (Wd / 2 - 0.4))), (0.45, h - 0.35, 0.45), m, jitter=0.02)
    box(key, c + m @ V((0, 0.9, 0)), (L - 1.2, 0.3, 0.35), m)
    B().collider(c + V((0, h / 2, 0)), (L, h, Wd), m)


def bench(c, L=5.0, yaw=0.0, h=1.8, key="Furniture"):
    m = Matrix.Rotation(yaw, 3, "Y")
    c = V(c)
    box(key, c + V((0, h - 0.15, 0)), (L, 0.3, 1.2), m, jitter=0.02)
    for sx in (-1, 1):
        box(key, c + m @ V((sx * (L / 2 - 0.5), (h - 0.3) / 2, 0)), (0.35, h - 0.3, 1.0), m, jitter=0.02)


def hearth(w, uc, width=7.0, height=5.0, depth=2.6, key="Stone_Hearth", fire=True, oven=False):
    """open fireplace in the inside face of wall w (into its thickness and a stack behind): jambs, oak lintel, soot back"""
    m = wbasis(w)
    d_in = -w["t"] / 2
    for s in (-1, 1):
        box(key, wp(w, uc + s * (width / 2 + 0.7), height / 2, d_in - 0.6), (1.4, height, 1.4), m, jitter=0.03, chamfer=0.1)
    beam("Oak", wp(w, uc - width / 2 - 1.4, height + 0.55, d_in - 0.6), wp(w, uc + width / 2 + 1.4, height + 0.55, d_in - 0.6), 1.4, 1.1)
    box("Soot", wp(w, uc, height / 2, d_in + depth / 2 - 0.4), (width, height, 0.4), m)
    box("Soot", wp(w, uc, 0.15, d_in - 0.2), (width, 0.3, depth), m)
    if fire:
        p = wp(w, uc, 1.0, d_in - 0.3)
        B().lights.append(dict(name="HearthFire", kind="Fire", p=list(p), brightness=1.0, range=18, color=(255, 150, 70)))
        B().fx.append(dict(name="Hearth", kind="Fire", p=list(p), n=list(-w["n"])))
        for k in range(3):
            beam("Oak", wp(w, uc - 1.4 + k * 1.2, 0.45, d_in - 0.2 - 0.3 * k), wp(w, uc + 1.0 - k * 0.6, 0.6, d_in - 0.9 + 0.2 * k), 0.4, 0.4)


# ------------------------------------------------------------------ shop fronts, hatches, ovens, ladders
def shop_front(w, u0, u1, v0, v1, d=None, key="Oak"):
    """unglazed medieval shop window: a lower shutter let down on brackets as the sales counter (stall board),
    an upper shutter propped up as an awning on iron stays, a central oak post"""
    m = wbasis(w)
    d = w["t"] / 2 if d is None else d
    wd = u1 - u0
    uc = (u0 + u1) / 2
    timber(w, uc - 0.3, uc + 0.3, v0, v1, depth=0.9, key=key)
    timber(w, u0, u1, v0 - 0.5, v0, depth=1.0, key=key)
    # stall board (counter) hinged at the sill, resting on two brackets
    box("Boards_Shop", wp(w, uc, v0 - 0.25, d + 1.45), (wd - 0.2, 0.32, 2.7), m, jitter=0.02)
    for uu in (u0 + 0.6, u1 - 0.6):
        prism(key, [(0.0, 0.0), (0.0, -1.8), (0.4, -1.8), (2.6, -0.3), (2.6, 0.0)], 0.45, wp(w, uu, v0 - 0.4, d),
              Matrix((w["n"], YV, w["n"].cross(YV))).transposed())
    # upper shutter: boards on a frame, hinged at the head, propped out at ~35 degrees
    a = math.radians(35)
    up = YV * math.cos(a) + w["n"] * math.sin(a)
    hl = (v1 - v0) * 0.55
    top = wp(w, uc, v1 + 0.1, d + 0.2)
    sh_c = top + up * 0 - YV * 0 + (w["n"] * math.cos(a) - YV * math.sin(a)) * (hl / 2) * -1 * -1
    sh_basis = frame(w["u"], -(w["n"] * math.cos(a) - YV * math.sin(a)) * -1)
    centre = top + (w["n"] * math.cos(math.radians(55)) * 0 + (w["n"] * math.sin(math.radians(55)) + YV * -math.cos(math.radians(55))) * 0)
    out_dir = (w["n"] * math.cos(a) + YV * math.sin(a)).normalized()   # from the hinge outward and slightly up
    c = top + out_dir * (hl / 2)
    box("Boards_Shop", c, (wd - 0.1, 0.3, hl), frame(w["u"], out_dir.cross(w["u"]).normalized() * -1) @ Matrix.Identity(3), jitter=0.02)
    for uu in (u0 + 0.5, u1 - 0.5):
        beam("Iron", wp(w, uu, v1 - 2.2, d + 0.1), top + out_dir * (hl - 0.4) + w["u"] * (uu - uc), 0.12, 0.12)
    B().socket(f"{B().id}.ShopCounter", wp(w, uc, v0 + 0.2, d + 1.6), "counter", n=w["n"])


def hatch(w, u0, u1, v0, v1, d=None, shelf=True):
    """small shuttered hatch (e.g. a cooling niche): oak frame, one side-hung shutter standing open, a shelf"""
    m = wbasis(w)
    d = w["t"] / 2 if d is None else d
    for uu0, uu1, vv0, vv1 in ((u0 - 0.4, u0, v0, v1), (u1, u1 + 0.4, v0, v1), (u0 - 0.4, u1 + 0.4, v1, v1 + 0.4), (u0 - 0.4, u1 + 0.4, v0 - 0.4, v0)):
        timber(w, uu0, uu1, vv0, vv1, depth=0.8, d=d - 0.3)
    sh = (u1 - u0)
    hinge = wp(w, u1 + 0.4, (v0 + v1) / 2, d + 0.1)
    box("Door", hinge + w["n"] * (sh / 2) * 0.94 + w["u"] * (sh / 2) * 0.34, (sh, v1 - v0, 0.3),
        frame(w["u"] * 0.34 + w["n"] * 0.94, YV), jitter=0.02)
    if shelf:
        box("Boards", wp(w, (u0 + u1) / 2, v0 - 0.1, d + 0.7), (sh + 1.2, 0.25, 1.6), m)
        prism("Oak", [(0.0, 0.0), (0.0, -1.0), (1.4, 0.0)], 0.35, wp(w, (u0 + u1) / 2, v0 - 0.22, d), Matrix((w["n"], YV, w["n"].cross(YV))).transposed())


def dome_oven(c, r=3.2, yaw=0.0, mouth=(1.8, 1.6), key="Brick_Oven"):
    """brick beehive bread oven on a stone hearth plinth; mouth faces local +z"""
    c = V(c)
    m = Matrix.Rotation(yaw, 3, "Y")
    box("Stone", c + V((0, 1.4, 0)), (2 * r + 1.4, 2.8, 2 * r + 1.4), m, jitter=0.03, chamfer=0.1)
    rings = 6
    for i in range(rings):
        a0, a1 = math.pi / 2 * i / rings, math.pi / 2 * (i + 1) / rings
        y0, y1 = 2.8 + r * math.sin(a0), 2.8 + r * math.sin(a1)
        r0, r1 = r * math.cos(a0), r * math.cos(a1)
        n = max(6, int(TAU * r0 / 1.1))
        for k in range(n):
            t0, t1 = TAU * k / n + (0.5 * i), TAU * (k + 1) / n + (0.5 * i)
            mid = (t0 + t1) / 2
            if i < 2 and abs(((mid - math.pi / 2 + math.pi) % TAU) - math.pi) < 0.35:   # the mouth (+z)
                continue
            p = c + m @ V((math.cos(mid) * (r0 + r1) / 2, (y0 + y1) / 2, math.sin(mid) * (r0 + r1) / 2))
            nrm = (m @ V((math.cos(mid) * math.cos((a0 + a1) / 2), math.sin((a0 + a1) / 2), math.sin(mid) * math.cos((a0 + a1) / 2)))).normalized()
            tang = m @ V((-math.sin(mid), 0, math.cos(mid)))
            box(key, p, (max(0.4, (t1 - t0) * (r0 + r1) / 2 - 0.08), y1 - y0 - 0.08, 0.7), frame(tang, nrm.cross(tang) * -1 if False else (nrm.cross(tang)).normalized() * -1) if False else frame(tang, nrm.cross(tang)),
                jitter=0.02, seed=seed_of(i, k), chamfer=0.06)
    box(key, c + V((0, 2.8 + r + 0.2, 0)), (1.0, 0.4, 1.0), m)
    mo = c + m @ V((0, 2.8 + mouth[1] / 2, r - 0.2))
    box("Soot", mo, (mouth[0], mouth[1], 1.2), m)
    beam("Iron", mo + m @ V((-mouth[0] / 2 - 0.2, mouth[1] / 2 + 0.2, 0.4)), mo + m @ V((mouth[0] / 2 + 0.2, mouth[1] / 2 + 0.2, 0.4)), 0.2, 0.3)
    B().lights.append(dict(name="OvenFire", kind="Fire", p=list(mo), brightness=0.8, range=14, color=(255, 140, 60)))
    B().collider(c + V((0, 2.8, 0)), (2 * r + 1.4, 5.6, 2 * r + 1.4), m)


def climb(p0, p1, width):
    """record a climbable run (Studio builds an invisible TrussPart along it)"""
    p0, p1 = V(p0), V(p1)
    if XF[0] is not None:
        p0, p1 = XF[0] @ p0, XF[0] @ p1
    B().ladders.append(dict(p0=list(p0), p1=list(p1), width=width))


def ladder(p0, p1, width=2.2, key="Oak"):
    p0, p1 = V(p0), V(p1)
    climb(p0, p1, width)
    d = (p1 - p0)
    side = d.cross(YV).normalized() if abs(d.normalized().y) < 0.99 else V((1, 0, 0))
    for s in (-1, 1):
        beam(key, p0 + side * s * width / 2, p1 + side * s * width / 2, 0.35, 0.45, up=side.cross(d).normalized())
    n = int(d.length / 1.1)
    for i in range(1, n + 1):
        q = p0.lerp(p1, i / (n + 1))
        cyl(key, q - side * width / 2, q + side * width / 2, 0.14, sides=6)


def bed_unit():
    box("Furniture", (0, 1.2, 0), (4.6, 0.6, 8.0), jitter=0.02)
    box("Furniture", (0, 2.6, -3.9), (4.8, 5.2, 0.5), jitter=0.02)
    box("Furniture", (0, 1.4, 3.9), (4.8, 2.8, 0.4), jitter=0.02)
    for sx in (-2.1, 2.1):
        for sz in (-3.7, 3.7):
            box("Furniture", (sx, 0.5, sz), (0.45, 1.0, 0.45))
    with paint(9):
        blob("Props", (0, 1.9, 0.6), (2.1, 0.5, 3.3), seg=8, rings=4, rough=0.05)
        blob("Props", (0, 2.1, -3.0), (1.6, 0.4, 0.7), seg=8, rings=4, rough=0.05)
    with paint(7):
        box("Props", (0, 2.05, 1.6), (4.5, 0.25, 4.6), jitter=0.04)


def groin_vault(x0, x1, z0, z1, y_spring, rise=None, key="Plaster_In", rib_key="Ashlar", n=8):
    """a groin vault over one bay: the lower of two crossing barrel vaults (rendered), with stone diagonal ribs"""
    hx, hz = (x1 - x0) / 2, (z1 - z0) / 2
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    rx, rz = (rise or hx), (rise or hz)

    def y(u, v):   # u, v in [-1, 1]
        bx = rx * math.sqrt(max(0.0, 1 - u * u))
        bz = rz * math.sqrt(max(0.0, 1 - v * v))
        return y_spring + max(bx, bz)
    verts, faces, uvs = [], [], []
    for i in range(n + 1):
        for j in range(n + 1):
            u, v = -1 + 2 * i / n, -1 + 2 * j / n
            verts.append(V((cx + u * hx, y(u, v), cz + v * hz)))
    for i in range(n):
        for j in range(n):
            a = i * (n + 1) + j
            faces.append([a, a + 1, a + n + 2, a + n + 1])
            uvs.append([(i / n, j / n), (i / n, (j + 1) / n), ((i + 1) / n, (j + 1) / n), ((i + 1) / n, j / n)])
    acc(key).add(verts, faces, uvs)
    for s in (-1, 1):
        pts = [V((cx + t * hx, y(t, s * t) - 0.35, cz + s * t * hz)) for t in [-1 + 2 * k / 12 for k in range(13)]]
        sweep(rib_key, pts, 0.7, 0.7, up=(0, 1, 0))


def balustrade(p0, p1, h=3.4, key="Oak", spacing=1.0):
    a, b = V(p0), V(p1)
    d = b - a
    L = d.length
    beam(key, a + V((0, h, 0)), b + V((0, h, 0)), 0.6, 0.45)
    beam(key, a + V((0, 0.3, 0)), b + V((0, 0.3, 0)), 0.5, 0.4)
    n = max(2, int(L / spacing))
    for i in range(n + 1):
        q = a.lerp(b, i / n)
        if i in (0, n):
            beam(key, q, q + V((0, h + 0.5, 0)), 0.6, 0.6)
        else:
            cyl(key, q + V((0, 0.5, 0)), q + V((0, h - 0.2, 0)), 0.16, 0.2, sides=6)


def cupola(c, size=3.6, h=4.2, roof_h=3.4, key="Oak", bell=True):
    """timber lantern on a roof ridge: corner posts, louvres, pyramidal slated roof, finial, a bell inside"""
    c = V(c)
    hs = size / 2
    box("Lead", c + V((0, 0.2, 0)), (size + 0.6, 0.4, size + 0.6))
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam(key, c + V((sx * (hs - 0.3), 0.4, sz * (hs - 0.3))), c + V((sx * (hs - 0.3), h, sz * (hs - 0.3))), 0.55, 0.55)
    for s, ax in ((1, 0), (-1, 0), (1, 2), (-1, 2)):
        for k in range(6):
            yy = 1.0 + k * (h - 1.6) / 6
            if ax == 0:
                box(key, c + V((s * (hs - 0.25), yy, 0)), (0.12, 0.5, size - 0.9), Matrix.Rotation(s * 0.5, 3, "Z"))
            else:
                box(key, c + V((0, yy, s * (hs - 0.25))), (size - 0.9, 0.5, 0.12), Matrix.Rotation(-s * 0.5, 3, "X"))
    box(key, c + V((0, h + 0.2, 0)), (size + 0.4, 0.4, size + 0.4))
    apex = c + V((0, h + 0.4 + roof_h, 0))
    e = hs + 0.7
    corners = [c + V((-e, h + 0.4, -e)), c + V((e, h + 0.4, -e)), c + V((e, h + 0.4, e)), c + V((-e, h + 0.4, e))]
    verts = corners + [apex]
    acc("Slate_Cupola").add(verts, [[0, 3, 4], [3, 2, 4], [2, 1, 4], [1, 0, 4], [0, 1, 2, 3]],
                            [[(0, 0), (1, 0), (0.5, 1)]] * 4 + [[(0, 0), (1, 0), (1, 1), (0, 1)]])
    cyl("Iron", apex, apex + V((0, 2.6, 0)), 0.12, sides=6)
    beam("Iron", apex + V((-1.0, 2.0, 0)), apex + V((1.0, 2.0, 0)), 0.1, 0.1)
    if bell:
        cyl("Iron", c + V((0, h - 2.2, 0)), c + V((0, h - 0.6, 0)), 0.9, 0.35, sides=10)
        beam(key, c + V((-hs + 0.3, h - 0.4, 0)), c + V((hs - 0.3, h - 0.4, 0)), 0.5, 0.5)


def arcade(w, piers, pw=1.6, spring=6.4, top=11.8, key="Ashlar", both=True, seed=7):
    """an ashlar arcade in wall w: square piers at u = piers (centres), round arches between them, coursed
    spandrels up to `top` (both faces dressed), a moulded string course on top"""
    t = w["t"]
    m = wbasis(w)
    r = random.Random(seed)
    cs = courses(0.0, spring, 1.1)
    for u in piers:
        for i, (a, b) in enumerate(zip(cs, cs[1:])):
            box(key, wp(w, u, (a + b) / 2, 0), (pw - 0.06, b - a - 0.06, t), m, jitter=0.01, seed=r.randrange(1 << 30), chamfer=0.1)
        box(key, wp(w, u, spring - 0.25, 0), (pw + 0.5, 0.5, t + 0.4), m, chamfer=0.1)   # impost
    arches = []
    for ua, ub in zip(piers, piers[1:]):
        a, b = ua + pw / 2, ub - pw / 2
        rad = (b - a) / 2
        uc = (a + b) / 2
        arches.append((uc, rad))
        n = max(7, int(rad * 2.2) | 1)
        for k in range(n):
            t0, t1 = math.pi * k / n, math.pi * (k + 1) / n
            ri, ro = rad, rad + 1.3
            pts = [(uc - ri * math.cos(t0), spring + ri * math.sin(t0)), (uc - ri * math.cos(t1), spring + ri * math.sin(t1)),
                   (uc - ro * math.cos(t1), spring + ro * math.sin(t1)), (uc - ro * math.cos(t0), spring + ro * math.sin(t0))]
            gap = 0.04
            prism(key, pts, t - 0.02, wp(w, 0, 0, 0), m, seed=r.randrange(1 << 30))
        # soffit (under the arch): plain boards of stone following the intrados
        pass
    # spandrels: courses from the spring to the top, skipping the arch rings
    sc = courses(spring, top, 1.1)
    u_lo, u_hi = piers[0] - pw / 2, piers[-1] + pw / 2
    for row, (a, b) in enumerate(zip(sc, sc[1:])):
        cuts = [u_lo]
        u = u_lo + (r.uniform(0.4, 1.0) if row % 2 else 0.0)
        while u < u_hi - 0.5:
            u += r.uniform(1.4, 2.4)
            cuts.append(min(u, u_hi))
        if cuts[-1] < u_hi:
            cuts.append(u_hi)
        vc = (a + b) / 2
        for p0, p1 in zip(cuts, cuts[1:]):
            # split the block where it meets an arch extrados
            segs = [(p0, p1)]
            for uc, rad in arches:
                ro = rad + 1.3
                if vc - spring < ro:
                    half = math.sqrt(max(0.0, ro * ro - (vc - spring) ** 2))
                    segs = [(x, y) for s0, s1 in segs for x, y in ((s0, min(s1, uc - half)), (max(s0, uc + half), s1)) if y - x > 0.25]
            for x, y in segs:
                box(key, wp(w, (x + y) / 2, vc, 0), (y - x - 0.06, b - a - 0.06, t), m, jitter=0.01, seed=r.randrange(1 << 30), chamfer=0.09)
    string_course(w, top + 0.3, u_lo, u_hi, key=key)
    return arches


def grille(w, u0, u1, v0, v1, d=0.0, spacing=0.9):
    n = max(2, int((u1 - u0) / spacing))
    for i in range(1, n):
        u = u0 + (u1 - u0) * i / n
        cyl("Iron", wp(w, u, v0, d), wp(w, u, v1, d), 0.14, sides=6)
    for v in (v0 + 0.6, (v0 + v1) / 2, v1 - 0.4):
        beam("Iron", wp(w, u0, v, d), wp(w, u1, v, d), 0.12, 0.3)


def newel_stair(c, r, y0, y1, a0, sweep_deg, key="Stone", post_key="Ashlar", post_r=0.6, ccw=True):
    """a stone newel (spiral) stair round a central post: wedge treads from a0 (degrees, plan angle in x-z) through
    sweep_deg, climbing y0 -> y1. Each tread is a solid wedge down to the previous tread (a helical stone flight).
    Returns the plan angle (degrees) of the top tread."""
    c = V(c)
    n = max(3, round(sweep_deg / 30.0))
    da = sweep_deg / n * (1 if ccw else -1)
    rise = (y1 - y0) / n
    for i in range(n):
        a = math.radians(a0 + da * i)
        b_ = math.radians(a0 + da * (i + 1.08))
        top = y0 + rise * (i + 1)
        pts = [(post_r * math.cos(a), post_r * math.sin(a))]
        for k in range(4):
            t = a + (b_ - a) * k / 3
            pts.append((r * math.cos(t), r * math.sin(t)))
        pts.append((post_r * math.cos(b_), post_r * math.sin(b_)))
        if not ccw:
            pts = pts[::-1]
        thick = min(2.0, rise + 1.0)
        prism(key + "_Stair", pts, thick, c + V((0, top - thick / 2, 0)), Matrix(((1, 0, 0), (0, 0, 1), (0, 1, 0))),
              seed=seed_of("newel", i))
        mid = (a + b_) / 2
        cc = c + V((math.cos(mid) * (r + post_r) / 2, top - 0.4, math.sin(mid) * (r + post_r) / 2))
        B().collider(cc, (r - post_r, 0.8, 2 * math.sin(abs(b_ - a) / 2) * r), frame(V((math.cos(mid), 0, math.sin(mid))), YV))
    cyl(post_key, c + V((0, y0 - 0.5, 0)), c + V((0, y1 + 3.6, 0)), post_r + 0.05, sides=10)
    return a0 + da * n


def garden_wall(p0, p1, h=5.0, t=1.4, key="Stone", gates=(), seed=9, coping="Ashlar", ground=None):
    """a rubble boundary wall from p0 to p1 (x, z) following the ground in stepped bays: the footing runs 1.2 below
    the lowest ground of each bay, the top steps with the ground; coping stones on top. gates: (u0, u1) openings."""
    g = ground or B().ground
    a, b_ = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    L = (b_ - a).length
    u = (b_ - a).normalized()
    n = V((u.z, 0, -u.x))
    w = W(a, u, n, L, t)
    nb = max(1, round(L / 4.0))
    bay = L / nb
    for i in range(nb):
        s0, s1 = i * bay, (i + 1) * bay
        gs = [g(*_xz(wp(w, s0 + (s1 - s0) * k / 4, 0))) for k in range(5)]
        lo, top = min(gs) - 1.2, max(gs) + h
        holes = [(g0, g1, lo - 1, top + 2) for g0, g1 in gates if g0 < s1 and g1 > s0]
        for r_ in wall_rects(s1, lo, top, [(max(h0, s0), min(h1, s1), v0, v1) for h0, h1, v0, v1 in holes], s0):
            box(key + "_Core", wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, 0), (r_[1] - r_[0], r_[3] - r_[2], t - 0.5), wbasis(w))
        for side in (1, -1):
            ws = w if side > 0 else dict(w, o=w["o"] + u * L, u=-u, n=-n)
            ss0, ss1 = (s0, s1) if side > 0 else (L - s1, L - s0)
            hs = [(h0, h1, v0, v1) if side > 0 else (L - h1, L - h0, v0, v1) for h0, h1, v0, v1 in holes]
            stone_face(key, ws, t / 2, ss0, ss1, lo, top, holes=hs, seed=seed_of(seed, i, side), course=(0.7, 1.1), slen=(1.0, 2.2))
        segs = [(s0, s1)]
        for h0, h1, _, _ in holes:
            segs = [(x, y) for c0, c1 in segs for x, y in ((c0, min(c1, h0)), (max(c0, h1), c1)) if y - x > 0.3]
        for x, y in segs:
            box(coping, wp(w, (x + y) / 2, top + 0.25, 0), (y - x + 0.05, 0.5, t + 0.4), wbasis(w), jitter=0.02, chamfer=0.08)
            prism(coping, [(-t / 2 - 0.2, 0), (t / 2 + 0.2, 0), (0, 0.45)], y - x, wp(w, (x + y) / 2, top + 0.5, 0),
                  Matrix((n, YV, u)).transposed())
            B().collider(wp(w, (x + y) / 2, (lo + top) / 2, 0), (y - x, top - lo, t), wbasis(w))
    return w


def raised_bed(x0, x1, z0, z1, h=1.6, plants=(32, 33, 44, 47), seed=3):
    """a stone-edged raised herb bed with planted clumps"""
    g = B().ground
    y0 = min(g(x0, z0), g(x1, z1), g(x0, z1), g(x1, z0)) - 0.6
    top = max(g(x0, z0), g(x1, z1), g(x0, z1), g(x1, z0)) + h
    for (a0, a1, b0, b1) in ((x0, x1, z0, z0 + 0.8), (x0, x1, z1 - 0.8, z1), (x0, x0 + 0.8, z0, z1), (x1 - 0.8, x1, z0, z1)):
        box("Stone", ((a0 + a1) / 2, (y0 + top) / 2, (b0 + b1) / 2), (a1 - a0, top - y0, b1 - b0), jitter=0.03, chamfer=0.08,
            seed=seed_of(seed, a0, b0))
    with paint(37):
        box("Props", ((x0 + x1) / 2, top - 0.3, (z0 + z1) / 2), (x1 - x0 - 1.6, 0.4, z1 - z0 - 1.6))
    r = random.Random(seed)
    nx, nz = max(1, int((x1 - x0 - 1.6) / 1.4)), max(1, int((z1 - z0 - 1.6) / 1.4))
    for i in range(nx):
        for j in range(nz):
            c = V((x0 + 0.8 + (i + 0.5) * (x1 - x0 - 1.6) / nx + r.uniform(-0.2, 0.2), top - 0.1,
                   z0 + 0.8 + (j + 0.5) * (z1 - z0 - 1.6) / nz + r.uniform(-0.2, 0.2)))
            with paint(plants[(i + j * 2 + seed) % len(plants)]):
                blob("Props", c + V((0, 0.4, 0)), (0.65, 0.55 + r.uniform(0, 0.3), 0.65), seg=7, rings=4, seed=r.randrange(1 << 20))
    B().collider(((x0 + x1) / 2, (y0 + top) / 2, (z0 + z1) / 2), (x1 - x0, top - y0, z1 - z0))
    return top


def jars(p0, p1, n=6, seed=1, cells=(12, 13, 14, 21, 22, 29, 30, 9, 4, 31)):
    a, b_ = V(p0), V(p1)
    r = random.Random(seed)
    for i in range(n):
        q = a.lerp(b_, (i + 0.5) / n)
        h = r.uniform(0.6, 1.1)
        rr = r.uniform(0.22, 0.35)
        with paint(r.choice(cells)):
            cyl("Props", q, q + V((0, h, 0)), rr, rr * 0.8, sides=8)
        with paint(18):
            cyl("Props", q + V((0, h, 0)), q + V((0, h + 0.18, 0)), rr * 0.6, sides=6)


def dormer(xc, z_face, y0, width=4.4, depth=5.6, h=5.4, pitch=50.0, cover_kind="slate", seed=1, lights=2):
    """a small gabled dormer facing +z, its window wall at z_face, sill y0; the roof's back end runs into the main roof.
    Call before the main roof() so the main cover skips the dormer hole."""
    x0, x1 = xc - width / 2, xc + width / 2
    B().skip.append((x0 - 0.2, x1 + 0.2, z_face - depth - 0.5, z_face + 0.6, y0 - 1.0))
    fw = W((x0, 0, z_face - 0.4), (1, 0, 0), (0, 0, 1), width, 0.8)
    win = dict(u0=0.9, u1=width - 0.9, v0=y0 + 0.6, v1=y0 + h - 0.8)
    plaster(fw, wall_rects(width, y0, y0 + h, [(win["u0"], win["u1"], win["v0"], win["v1"])]))
    for u in (0.0, width - 0.7):
        timber(fw, u, u + 0.7, y0, y0 + h, d=0.1)
    timber(fw, 0.0, width, y0 - 0.4, y0 + 0.4, d=0.1)
    timber(fw, 0.0, width, y0 + h - 0.6, y0 + h, d=0.1)
    window(fw, win["u0"], win["u1"], win["v0"], win["v1"], lights=lights)
    for x in (x0 + 0.3, x1 - 0.3):   # cheeks
        cw = W((x, 0, z_face - depth), (0, 0, 1), (1 if x > xc else -1, 0, 0), depth, 0.6)
        box("Plaster", (x, y0 + h / 2 - 0.6, z_face - depth / 2), (0.6, h + 1.2, depth), jitter=0.0)
    roof(x0, x1, z_face - depth, z_face, y0 + h, pitch=pitch, axis="z", eave=0.6, verge=0.5, cover_kind=cover_kind,
         gable=(None, "plaster"), seed=seed, deckit=False)


def mullion_window(w, u0, u1, v0, v1, lights=2, transom=True):
    """a stone mullion-and-transom window: dressed surround, stone mullions in front of leaded lights"""
    n = max(1, lights)
    window(w, u0, u1, v0, v1, lights=1)
    m = wbasis(w)
    d = w["t"] / 2 - 0.15
    for i in range(1, n):
        u = u0 + (u1 - u0) * i / n
        box("Ashlar", wp(w, u, (v0 + v1) / 2, d), (0.55, v1 - v0, 0.7), m, chamfer=0.08)
    if transom and v1 - v0 > 4.0:
        box("Ashlar", wp(w, (u0 + u1) / 2, v0 + (v1 - v0) * 0.68, d), (u1 - u0, 0.5, 0.7), m, chamfer=0.08)
    box("Ashlar", wp(w, (u0 + u1) / 2, v1 + 0.9, w["t"] / 2 + 0.2), (u1 - u0 + 1.4, 0.4, 0.5), m, chamfer=0.06)   # hood mould
