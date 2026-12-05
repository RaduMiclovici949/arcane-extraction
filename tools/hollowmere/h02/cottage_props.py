"""H02 cottage v006: small props modelled as what they are (founder review: flowers, herbs and food read as
primitive blobs). Executed by cottage.py into its own globals (studs, building space, palette cells).

Each helper builds the recognisable anatomy at prop scale:
- flowers: stems, petals radiating from a centre, leaves;
- pelargonium umbels: clustered star florets over round scalloped leaves;
- ivy: trailing stems with leaves;
- herb bunches: tied stems with leaves, lavender spikes or flat yarrow heads;
- cottage loaf: two tiers with a dimple and slashes;
- apples: with stem and leaf;
- cheese: a wheel with a wedge cut out;
- carrots: tapered roots with fronds;
- cabbages: a head with cupped outer leaves.

Triangle cost stays small: low-sided cylinders, prism leaves and petals, no subdivision.
"""
C = dict(leaf_dark=32, leaf_light=33, petal_pink=34, petal_white=35, petal_blue=36, soil=37, carrot=38, apple_green=39,
         crust_dark=40, crumb=41, cabbage=42, stem=43, lavender_dark=44, rose=45, ivy=46, thyme=47,
         crust=5, cheese=6, apple=7, flower_r=16, flower_y=17, lavender=15, rope=13, herb=14, bark=28, greenveg=8)
PR = random.Random(6006)
KEY = ["Props"]   # mesh key; exterior planting builds into "Props_Garden" (Roblox: <= 20k triangles per MeshPart)


class garden:
    """with garden(): pieces go to the Props_Garden mesh (same Props material)"""

    def __enter__(self):
        KEY[0] = "Props_Garden"

    def __exit__(self, *a):
        KEY[0] = "Props"


def _plane_basis(d, n):
    """local x along d, local z = n (made perpendicular), local y = z x x"""
    d = V(d).normalized()
    n = V(n)
    n = (n - d * n.dot(d))
    if n.length < 1e-6:
        n = V((0, 1, 0)) - d * d.y
    n.normalize()
    y = n.cross(d)
    return Matrix((d, y, n)).transposed()


def leaf(p, d, n, ln, wd, cell, depth=0.035, shape="lance"):
    """a flat leaf from p along direction d, its face toward n"""
    if shape == "round":   # pelargonium / nasturtium: round, scalloped
        pts = [(ln * 0.5 + ln * 0.5 * math.cos(a) * (1 - 0.08 * (k % 2)), wd * 0.5 * math.sin(a) * (1 - 0.08 * (k % 2)))
               for k, a in enumerate([math.pi + i / 10 * math.tau for i in range(10)])]
    elif shape == "ovate":
        pts = [(0, 0), (ln * 0.25, wd * 0.45), (ln * 0.6, wd * 0.5), (ln, 0), (ln * 0.6, -wd * 0.5), (ln * 0.25, -wd * 0.45)]
    else:
        pts = [(0, 0), (ln * 0.3, wd * 0.5), (ln * 0.75, wd * 0.3), (ln, 0), (ln * 0.75, -wd * 0.3), (ln * 0.3, -wd * 0.5)]
    pts = pts[::-1] if _ccw(pts) < 0 else pts
    with paint(cell):
        prism(KEY[0], pts, depth, V(p), _plane_basis(d, n))


def _ccw(pts):
    return sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]))


def flower(p, face, cell, r=0.22, petals=5, centre=C["flower_y"], pw=0.55):
    """open flower at p facing `face`: petals radiating from a small centre"""
    face = V(face).normalized()
    side = face.cross(V((0, 1, 0)) if abs(face.y) < 0.9 else V((1, 0, 0))).normalized()
    up = side.cross(face)
    a0 = PR.uniform(0, math.tau)
    for i in range(petals):
        a = a0 + i / petals * math.tau
        d = side * math.cos(a) + up * math.sin(a)
        d = (d + face * 0.25).normalized()        # petals cup forward a little
        leaf(V(p) + d * r * 0.15 + face * (0.012 * i), d, face, r, r * pw, cell, depth=0.03, shape="ovate")   # staggered: no coplanar overlap
    with paint(centre):
        cyl(KEY[0], V(p) - face * 0.02, V(p) + face * 0.07, r * 0.28, r * 0.22, sides=6)


def star(p, face, cell, r):
    """one small 5-point floret (pelargonium umbels are made of these)"""
    face = V(face).normalized()
    pts = []
    for i in range(10):
        a = i / 10 * math.tau
        rr = r if i % 2 == 0 else r * 0.55
        pts.append((rr * math.cos(a), rr * math.sin(a)))
    side = face.cross(V((0, 1, 0)) if abs(face.y) < 0.9 else V((1, 0, 0))).normalized()
    with paint(cell):
        prism(KEY[0], pts, 0.04, V(p), _plane_basis(side, face))


def stem(a, b, cell=C["stem"], r=0.035, sides=4):
    with paint(cell):
        cyl(KEY[0], V(a), V(b), r, r * 0.8, sides=sides, caps=False)


def pelargonium(base, cell, height=1.0, florets=8):
    """a potted geranium: a fan of round leaves low down, one or two umbels of florets above"""
    base = V(base)
    for i in range(6):
        a = PR.uniform(0, math.tau)
        d = V((math.cos(a), PR.uniform(0.15, 0.45), math.sin(a))).normalized()
        q = base + V((0, PR.uniform(0.05, 0.25), 0))
        stem(q, q + d * 0.25)
        leaf(q + d * 0.22, d, V((0, 1, 0)), 0.5, 0.5, C["leaf_dark"] if i % 2 else C["leaf_light"], shape="round")
    for u in range(1 if height < 0.9 else 2):
        top = base + V((PR.uniform(-0.25, 0.25), height * PR.uniform(0.85, 1.05), PR.uniform(-0.2, 0.2)))
        stem(base, top)
        for k in range(florets):
            a = k / florets * math.tau + PR.uniform(-0.2, 0.2)
            rr = 0.12 + 0.12 * (k % 2)
            q = top + V((rr * math.cos(a), PR.uniform(-0.04, 0.1), rr * math.sin(a)))
            star(q, (q - top + V((0, 0.35, 0))), cell, 0.13)


def daisy(base, cell=C["petal_white"], height=0.8, centre=C["flower_y"], face=None):
    base = V(base)
    top = base + V((PR.uniform(-0.15, 0.15), height, PR.uniform(-0.15, 0.15)))
    stem(base, top)
    leaf(base + V((0, 0.08, 0)), V((PR.uniform(-1, 1), 0.6, PR.uniform(-1, 1))), V((0, 1, 0)), 0.42, 0.14, C["leaf_light"])
    leaf(base + V((0, 0.2, 0)), V((PR.uniform(-1, 1), 0.7, PR.uniform(-1, 1))), V((0, 1, 0)), 0.36, 0.12, C["leaf_dark"])
    flower(top, face or V((PR.uniform(-0.3, 0.3), 1.0, 0.6)), cell, r=0.22, petals=7, centre=centre, pw=0.4)


def ivy(start, direction, length, droop=1.0, leaves=6):
    """a trailing stem that falls over an edge, leaves alternating"""
    start, direction = V(start), V(direction).normalized()
    pts = []
    for i in range(7):
        t = i / 6
        pts.append(start + direction * length * 0.45 * t + V((0, -droop * length * t * t, 0)))
    with paint(C["ivy"]):
        sweep(KEY[0], pts, 0.05, 0.05)
    for k in range(leaves):
        t = (k + 0.5) / leaves
        i = min(int(t * 6), 5)
        q = pts[i].lerp(pts[i + 1], t * 6 - i)
        side = direction.cross(V((0, 1, 0))).normalized() * (1 if k % 2 else -1)
        leaf(q, (side + V((0, -0.3, 0))).normalized(), direction, 0.3, 0.26, C["ivy"] if k % 3 else C["leaf_dark"], shape="ovate")


def window_box_planting(c, u, n, width):
    """geraniums in the middle, daisies at the ends, ivy trailing over the front"""
    c, u, n = V(c), V(u), V(n)
    with paint(C["soil"]):
        box(KEY[0], c + V((0, 0.55, 0)), (width - 0.3, 0.08, 0.8), frame(u, V((0, 1, 0))), jitter=0.02)
    base = c + V((0, 0.55, 0))
    for k, (t, cell) in enumerate(((-0.22, C["flower_r"]), (0.0, C["petal_pink"]), (0.22, C["flower_r"]))):
        pelargonium(base + u * (t * width) + n * PR.uniform(-0.1, 0.1), cell, height=PR.uniform(0.85, 1.15))
    for t in (-0.42, 0.42):
        for j in range(2):
            daisy(base + u * (t * width + PR.uniform(-0.15, 0.15)) + n * (0.15 - 0.3 * j),
                  C["petal_white"] if j == 0 else C["flower_y"], height=PR.uniform(0.6, 0.85),
                  centre=C["flower_y"] if j == 0 else C["crust_dark"], face=n + V((0, 1.2, 0)))
    for t in (-0.32, -0.08, 0.18, 0.38):
        ivy(base + u * (t * width) + n * 0.35, n + u * PR.uniform(-0.3, 0.3), PR.uniform(1.4, 2.0), droop=0.8)


def herb_bunch(top, kind, drop=1.4, stems=8):
    """a bunch hung heads-down from a tie: twine wrap, stems fanning, then lavender spikes,
    green sage-like leaves or flat yellow yarrow heads"""
    top = V(top)
    with paint(C["rope"]):
        cyl(KEY[0], top + V((0, 0.05, 0)), top - V((0, 0.3, 0)), 0.14, 0.13, sides=6)
    tie = top - V((0, 0.15, 0))
    for k in range(stems):
        a = k / stems * math.tau + PR.uniform(-0.25, 0.25)
        spread = PR.uniform(0.2, 0.42)
        tip = tie + V((spread * math.cos(a), -drop * PR.uniform(0.8, 1.1), spread * math.sin(a)))
        stem(tie, tip, C["stem"] if kind != "lavender" else C["thyme"], r=0.03)
        d = (tip - tie).normalized()
        if kind == "lavender":
            with paint(C["lavender"] if k % 2 else C["lavender_dark"]):
                cyl(KEY[0], tip - d * 0.42, tip + d * 0.05, 0.075, 0.04, sides=5)
        elif kind == "yarrow":
            with paint(C["flower_y"]):
                cyl(KEY[0], tip, tip + d * 0.08, 0.2, 0.16, sides=7)
            leaf(tie.lerp(tip, 0.5), (d + V((math.cos(a), 0, math.sin(a)))).normalized(), V((0, 1, 0)), 0.32, 0.1, C["leaf_light"])
        else:  # sage / mint: paired ovate leaves along the stem
            for t in (0.45, 0.75, 0.95):
                q = tie.lerp(tip, t)
                out = V((math.cos(a), 0, math.sin(a)))
                for sg in (-1, 1):
                    sd = (out * 0.6 + d.cross(V((0, 1, 0))).normalized() * sg * 0.8 + d * 0.3).normalized()
                    leaf(q, sd, out, 0.32, 0.18, C["thyme"] if t > 0.6 else C["leaf_dark"], shape="ovate")


def apple(p, cell=None, r=0.22):
    p = V(p)
    cell = cell if cell is not None else (C["apple"] if PR.random() < 0.6 else C["apple_green"])
    with paint(cell):
        blob(KEY[0], p + V((0, r * 0.9, 0)), (r, r * 0.9, r), seg=9, rings=5, rough=0.02, seed=PR.randrange(1 << 20))
    with paint(C["bark"]):
        cyl(KEY[0], p + V((0, r * 1.7, 0)), p + V((PR.uniform(-0.04, 0.04), r * 2.05, 0.03)), 0.022, sides=4)
    if PR.random() < 0.4:
        leaf(p + V((0, r * 1.95, 0)), V((PR.uniform(-1, 1), 0.3, PR.uniform(-1, 1))), V((0, 1, 0)), 0.2, 0.09, C["leaf_light"])


def cottage_loaf(p, rot, size=1.0):
    """two tiers, the top pressed down into the base with a floured dimple, slashed round the base"""
    p = V(p)
    with paint(C["crust"]):
        blob(KEY[0], p + V((0, 0.28 * size, 0)), (0.62 * size, 0.3 * size, 0.62 * size), seg=12, rings=5, rough=0.02, seed=1)
        blob(KEY[0], p + V((0, 0.66 * size, 0)), (0.38 * size, 0.24 * size, 0.38 * size), seg=10, rings=4, rough=0.02, seed=2)
    with paint(C["crumb"]):
        cyl(KEY[0], p + V((0, 0.86 * size, 0)), p + V((0, 0.92 * size, 0)), 0.08 * size, 0.05 * size, sides=6)
    with paint(C["crust_dark"]):
        for i in range(8):
            a = i / 8 * math.tau
            d = V((math.cos(a), 0, math.sin(a)))
            box(KEY[0], p + d * 0.6 * size + V((0, 0.33 * size, 0)), (0.05, 0.18 * size, 0.04), _plane_basis(V((0, 1, 0)), d), jitter=0.0)


def cheese_wheel(p, rot, r=0.75, h=0.5, cut=0.9):
    """a wheel with a wedge cut out (the cut wedge lies beside it)"""
    p = V(p)
    arc = [cut / 2 + (math.tau - cut) * i / 16 for i in range(17)]
    pts = [(0.0, 0.0)] + [(r * math.cos(a), r * math.sin(a)) for a in arc]
    lay = rot @ Matrix.Rotation(-math.pi / 2, 3, "X")       # local z -> up
    with paint(C["cheese"]):
        prism(KEY[0], pts, h, p + V((0, h / 2, 0)), lay)
        w = [(0.0, 0.0), (r * 0.95, -r * 0.24), (r * 0.95, r * 0.24)]
        prism(KEY[0], w, h * 0.95, p + rot @ V((r * 1.2, 0, r * 0.7)) + V((0, h * 0.48, 0)),
              lay @ Matrix.Rotation(0.6, 3, "Z"))


def carrots(p, d, n=4):
    p, d = V(p), V(d).normalized()
    side = d.cross(V((0, 1, 0))).normalized()
    for i in range(n):
        q = p + side * (i - n / 2) * 0.22 + V((0, 0.12, 0))
        dd = (d + side * PR.uniform(-0.15, 0.15)).normalized()
        with paint(C["carrot"]):
            cyl(KEY[0], q, q + dd * 0.85, 0.11, 0.02, sides=6)
        for k in range(3):
            fd = (-dd + side * (k - 1) * 0.35 + V((0, 0.25, 0))).normalized()
            leaf(q, fd, V((0, 1, 0)), 0.45, 0.1, C["leaf_light"] if k % 2 else C["leaf_dark"])


def cabbage(p, r=0.4):
    p = V(p)
    with paint(C["cabbage"]):
        blob(KEY[0], p + V((0, r * 0.85, 0)), (r * 0.85, r * 0.8, r * 0.85), seg=9, rings=5, rough=0.04, seed=PR.randrange(1 << 20))
    for i in range(5):
        a = i / 5 * math.tau + PR.uniform(-0.2, 0.2)
        out = V((math.cos(a), 0, math.sin(a)))
        leaf(p + out * r * 0.35 + V((0, 0.08, 0)), (out + V((0, 1.1, 0))).normalized(), out, r * 1.5, r * 1.3,
             C["cabbage"] if i % 2 else C["leaf_light"], shape="round")


def climbing_rose(base, u, n, height, spread):
    """rambling rose stems on a trellis, with leaves and open flowers"""
    base, u, n = V(base), V(u).normalized(), V(n).normalized()
    for s in range(5):
        pts = []
        x = PR.uniform(-0.3, 0.3)
        for i in range(9):
            t = i / 8
            x += PR.uniform(-0.5, 0.5) + (s - 1.5) * spread * 0.08
            pts.append(base + u * x + V((0, height * t, 0)) + n * 0.25)
        with paint(C["bark"]):
            sweep(KEY[0], pts, 0.07, 0.07, up=n)
        for i in range(1, 9):
            q = pts[i]
            for sg in (-1, 1):
                for j in range(2):   # compound leaves: a pair of leaflets at each node
                    q2 = q + V((0, 0.18 * j, 0)) + n * PR.uniform(0.0, 0.18)
                    tiltn = (n + u * PR.uniform(-0.45, 0.45) + V((0, PR.uniform(0.1, 0.5), 0))).normalized()   # leaves face the light, not the wall plane
                    leaf(q2, (u * sg + V((0, 0.4 + 0.3 * j, 0))).normalized(), tiltn, 0.4, 0.26,
                         C["leaf_dark"] if PR.random() < 0.6 else C["leaf_light"], shape="ovate")
            if i > 2 and PR.random() < 0.75:
                flower(q + n * 0.12 + u * PR.uniform(-0.2, 0.2), n + V((0, 0.2, 0)), C["rose"] if PR.random() < 0.7 else C["petal_pink"], r=0.2, petals=5,
                       centre=C["flower_y"], pw=0.7)
