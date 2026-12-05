"""H02 golden sample: the Hollowmere cottage (Blender 5.3 builder).

Run inside Blender:  exec(open(<this file>).read(), {"LIB": <cottage_lib.py>, "STAGE": "v001"})
Plan and contract: docs/production/hollowmere/H02/cottage/BRIEF.md (studs, building space).
"""
import math
import random
import zlib  # stable seeds: str hash() changes per Python process

import bpy
from mathutils import Matrix, Vector

_g = {}
exec(open(LIB).read(), _g)  # noqa: F821  (LIB is passed in by the caller)
L = type("L", (), _g)
box, beam, prism, sweep, cyl, blob, wall_rects, frame = L.box, L.beam, L.prism, L.sweep, L.cyl, L.blob, L.wall_rects, L.frame
ACC, TILES, build_objects, paint = _g["ACC"], _g["TILES"], _g["build_objects"], _g["paint"]
LIGHTS, SOCKETS = [], {}
ACC.clear()
R = random.Random(4120)
V = Vector

# ------------------------------------------------------------------ dimensions (studs)
HX, HZ = 15.0, 11.0          # outer wall faces
T = 1.2                      # timber depth (= wall thickness)
CORE = 1.0                   # plaster core thickness (recessed 0.1 each side)
SOLE = (2.2, 3.0)
RAIL = (7.4, 8.0)
WPL = (11.2, 12.0)           # wall plate
EAVE_Z = 12.6
PITCH = math.radians(50)
TN = math.tan(PITCH)
DOOR = (3.0, 9.0)            # half width, height (MapBuilderService DOOR 6 x 9)
DORM_X = 4.0                 # wall-dormer half width (door posts outer faces)
DPL = (16.0, 16.8)           # dormer plate
PART_X = 6.0                 # partition centre line
TRUSS_X = (-6.5, PART_X)
CHIM = dict(x0=-15.0, lo=(-18.4, 3.5, 9.0), hi=(-17.6, 2.8, 27.6))

TILES.update(Stone=6.0, Plaster=8.0, Oak=6.0, Boards=10.0, Slate=7.0, Iron=4.0, Furniture=5.0, Fabric=6.0, Props=4.0,
             Foliage=4.0, Glass=4.0, Door=6.0, DoorIron=4.0)


def y_roof(z):
    """top of the rafters (main roof)"""
    return WPL[1] + (HZ - abs(z)) * TN


def y_dorm(x):
    """top of the rafters of the wall dormer"""
    return DPL[1] + (DORM_X - abs(x)) * TN


def z_valley(x):
    """where the dormer roof meets the main roof (front slope)"""
    return HZ - (y_dorm(x) - WPL[1]) / TN


RIDGE = y_roof(0)
NF = V((0, math.cos(PITCH), math.sin(PITCH)))     # front slope normal
NB = V((0, math.cos(PITCH), -math.sin(PITCH)))    # back slope normal
UPF = V((0, math.sin(PITCH), -math.cos(PITCH)))   # up-slope direction, front
UPB = V((0, math.sin(PITCH), math.cos(PITCH)))    # up-slope direction, back

# ------------------------------------------------------------------ walls
WALLS = {
    "front": dict(o=V((-HX, 0, HZ - T / 2)), u=V((1, 0, 0)), n=V((0, 0, 1)), L=2 * HX),
    "back": dict(o=V((HX, 0, -HZ + T / 2)), u=V((-1, 0, 0)), n=V((0, 0, -1)), L=2 * HX),
    "left": dict(o=V((-HX + T / 2, 0, -HZ)), u=V((0, 0, 1)), n=V((-1, 0, 0)), L=2 * HZ),
    "right": dict(o=V((HX - T / 2, 0, HZ)), u=V((0, 0, -1)), n=V((1, 0, 0)), L=2 * HZ),
}


def wp(w, u, v, d=0.0):
    W = WALLS[w]
    return W["o"] + W["u"] * u + V((0, v, 0)) + W["n"] * d


def wbasis(w):
    W = WALLS[w]
    return Matrix((W["u"], V((0, 1, 0)), W["n"])).transposed()


def timber(w, u0, u1, v0, v1, depth=T, key="Oak", d=0.0):
    """a frame member as a rectangle in wall coordinates (hewn: small jitter)"""
    if u1 - u0 < 0.05 or v1 - v0 < 0.05:
        return
    c = wp(w, (u0 + u1) / 2, (v0 + v1) / 2, d)
    long_u = (u1 - u0) >= (v1 - v0)
    m = wbasis(w)
    if long_u:
        box(key, c, (u1 - u0, v1 - v0, depth), m, jitter=0.035)
    else:  # vertical member: local x along y so the grain runs up
        mv = Matrix((V((0, 1, 0)), -WALLS[w]["u"], WALLS[w]["n"])).transposed()
        box(key, c, (v1 - v0, u1 - u0, depth), mv, jitter=0.035)


def core(w, rects, key="Plaster", depth=CORE, d=0.0):
    for u0, u1, v0, v1 in rects:
        c = wp(w, (u0 + u1) / 2, (v0 + v1) / 2, d)
        box(key, c, (u1 - u0, v1 - v0, depth), wbasis(w), jitter=0.0)


def brace(w, a, b, bow=0.6, width=0.55):
    """curved brace between two wall points (u, v), bowed toward the panel centre"""
    a, b = V((a[0], a[1])), V((b[0], b[1]))
    mid = (a + b) / 2
    nrm = V((-(b - a).y, (b - a).x)).normalized()
    pts = []
    for i in range(9):
        t = i / 8
        p = a.lerp(b, t) + nrm * bow * math.sin(math.pi * t)
        pts.append(wp(w, p.x, p.y))
    sweep("Oak", pts, T * 0.92, width, up=WALLS[w]["n"])


# window and door openings per wall: (u0, u1, v0, v1)
WIN_V = (SOLE[1], RAIL[0])
OPEN = {
    "front": [(HX - DOOR[0], HX + DOOR[0], 0, DOOR[1]), (4.7, 8.3, *WIN_V), (22.2, 25.8, *WIN_V)],
    "back": [(15.2, 18.8, *WIN_V)],
    "left": [(8.4, 13.6, 0, 4.6)],          # firebox through into the stack
    "right": [(5.2, 8.8, *WIN_V)],          # bed-chamber window (the climbable Window)
}
WINDOWS = [("front", 4.7, 8.3, "Glass"), ("front", 22.2, 25.8, "Glass"), ("back", 15.2, 18.8, "Glass"), ("right", 5.2, 8.8, "Window")]


def walls():
    dl, dr = HX - DORM_X, HX + DORM_X      # dormer posts on the front wall (u)
    # plaster cores
    core("front", wall_rects(2 * HX, 0, WPL[0], [(o[0], o[1], o[2], o[3] + (0.8 if o[3] == DOOR[1] else 0)) for o in OPEN["front"]]))
    core("front", [(u0 + dl + 1, u1 + dl + 1, v0, v1) for u0, u1, v0, v1 in
                   wall_rects(2 * DORM_X - 2, WPL[0], DPL[0], [(DORM_X - 2.5, DORM_X + 0.5, 12.8, 15.4)])])
    core("back", wall_rects(2 * HX, 0, WPL[0], OPEN["back"]))
    for side in ("left", "right"):
        core(side, [(max(a, T), min(b, 2 * HZ - T), v0, v1) for a, b, v0, v1 in wall_rects(2 * HZ, 0, WPL[0], OPEN[side])
                    if b > T + 0.01 and a < 2 * HZ - T - 0.01])
    # ---- front frame
    f = "front"
    timber(f, 0, HX - DOOR[0] - 1.0, *SOLE)
    timber(f, HX + DOOR[0] + 1.0, 2 * HX, *SOLE)
    timber(f, 0, T, SOLE[1], WPL[0])
    timber(f, 2 * HX - T, 2 * HX, SOLE[1], WPL[0])
    timber(f, 0, dl, *WPL)
    timber(f, dr, 2 * HX, *WPL)
    timber(f, T, dl, *RAIL)
    timber(f, dr, 2 * HX - T, *RAIL)
    timber(f, dl, dl + 1.0, 0, DPL[0])             # door / dormer posts
    timber(f, dr - 1.0, dr, 0, DPL[0])
    timber(f, dl + 1.0, dr - 1.0, DOOR[1], DOOR[1] + 0.8)   # door head
    timber(f, dl + 1.0, dr - 1.0, 12.2, 12.8)             # dormer sill rail
    timber(f, dl + 1.0, HX - 1.5, 12.8, 15.4)             # dormer window jambs
    timber(f, HX + 1.5, dr - 1.0, 12.8, 15.4)
    timber(f, dl + 1.0, dr - 1.0, 15.4, DPL[0])
    timber(f, dl - 0.4, dr + 0.4, *DPL, depth=T + 0.2)     # dormer plate, proud ends
    for a, b in ((4.7, 8.3), (22.2, 25.8)):
        timber(f, a - 0.6, a, SOLE[1], WPL[0])
        timber(f, b, b + 0.6, SOLE[1], WPL[0])
    brace(f, (T, 6.9), (3.9, SOLE[1]), bow=-0.45)
    brace(f, (2 * HX - T, 6.9), (26.6, SOLE[1]), bow=0.45)
    brace(f, (dl, RAIL[1] + 0.3), (dl - 2.2, WPL[0]), bow=0.35)
    brace(f, (dr, RAIL[1] + 0.3), (dr + 2.2, WPL[0]), bow=-0.35)
    # ---- back frame (u runs right-to-left seen from outside)
    b = "back"
    timber(b, 0, 2 * HX, *SOLE)
    timber(b, 0, T, SOLE[1], WPL[0])
    timber(b, 2 * HX - T, 2 * HX, SOLE[1], WPL[0])
    timber(b, 0, 2 * HX, *WPL)
    timber(b, T, 2 * HX - T, *RAIL)
    pu = HX - PART_X
    timber(b, pu - 0.5, pu + 0.5, SOLE[1], WPL[0])         # partition post
    for a, c in ((15.2, 18.8),):
        timber(b, a - 0.6, a, SOLE[1], WPL[0])
        timber(b, c, c + 0.6, SOLE[1], WPL[0])
    for u in (4.4, 12.0, 22.5, 25.6):
        timber(b, u - 0.3, u + 0.3, SOLE[1], RAIL[0])
    brace(b, (T, 6.9), (3.9, SOLE[1]), bow=-0.45)
    brace(b, (2 * HX - T, 6.9), (26.6, SOLE[1]), bow=0.45)
    # ---- gable walls
    for side, posts in (("left", ((7.0, 7.6), (14.4, 15.0))), ("right", ((4.6, 5.2), (8.8, 9.4)))):
        timber(side, T, 8.4 if side == "left" else 2 * HZ - T, *SOLE)
        if side == "left":
            timber(side, 13.6, 2 * HZ - T, *SOLE)
        timber(side, T, 2 * HZ - T, *WPL)
        timber(side, T, 2 * HZ - T, *RAIL)
        for a, c in posts:
            timber(side, a, c, SOLE[1], WPL[0])
        for u in ((4.0, 17.9) if side == "left" else (13.4, 17.4)):
            timber(side, u - 0.3, u + 0.3, SOLE[1], RAIL[0])
        brace(side, (T, 6.9), (3.9, SOLE[1]), bow=-0.45)
        brace(side, (2 * HZ - T, 6.9), (2 * HZ - 3.9, SOLE[1]), bow=0.45)
        gable(side)


def gable(side):
    """gable triangle above the wall plate: plaster + collar rail + studs"""
    W = WALLS[side]
    pts = []
    for u in (0, HZ, 2 * HZ):
        z = -HZ + u if side == "left" else HZ - u
        pts.append((u, y_roof(z)))
    poly = [(0.0, WPL[1]), (2 * HZ, WPL[1]), (HZ, RIDGE)]
    m = wbasis(side)
    prism("Plaster", [(u - 0.0, v) for u, v in poly] if side == "left" else [(u, v) for u, v in poly], CORE,
          W["o"], m)
    collar = 19.0
    half = HZ - (collar + 0.6 + 0.25 - WPL[1]) / TN
    timber(side, HZ - half, HZ + half, collar, collar + 0.6)
    for u in (HZ - 6.0, HZ - 2.6, HZ + 2.6, HZ + 6.0):
        top = WPL[1] + (HZ - abs(u - HZ)) * TN - 0.3
        top = min(top, collar) if abs(u - HZ) > half else top
        if side == "left" and abs(u - HZ) < 4.0:
            continue
        timber(side, u - 0.3, u + 0.3, WPL[1], top)
    if side == "right":  # owl hole near the apex
        timber(side, HZ - 1.0, HZ + 1.0, 21.2, 21.6)


# ------------------------------------------------------------------ stone
def stone_face(key, origin, u_dir, n_dir, length, v0, v1, depth=1.2, holes=(), proud=(0.05, 0.25), seed=1,
               course=(0.8, 1.25), slen=(1.3, 2.8), jit=0.09, tilt=1.0):
    r = random.Random(seed)
    u_dir, n_dir = V(u_dir).normalized(), V(n_dir).normalized()
    m = Matrix((u_dir, V((0, 1, 0)), n_dir)).transposed()
    v = v0
    row = 0
    while v < v1 - 0.2:
        h = min(r.uniform(*course), v1 - v)
        u = -r.uniform(0, 1.2) if row % 2 else 0.0
        while u < length:
            ln = r.uniform(*slen)
            a, b = max(u, 0.0), min(u + ln, length)
            uc, vc = (a + b) / 2, v + h / 2
            if b - a > 0.35 and not any(h0 - 0.2 < uc < h1 + 0.2 and hv0 - 0.2 < vc < hv1 + 0.2 for h0, h1, hv0, hv1 in holes):
                pr = r.uniform(*proud)
                c = V(origin) + u_dir * uc + V((0, vc, 0)) + n_dir * (pr - depth / 2)
                rot = Matrix.Rotation(r.uniform(-0.05, 0.05) * tilt, 3, "Z") @ Matrix.Rotation(r.uniform(-0.04, 0.04) * tilt, 3, "X")
                box(key, c, (b - a - 0.14, h - 0.14, depth), m @ rot, jitter=jit, seed=r.randrange(1 << 30))
            u += ln
        v += h
        row += 1


def plinth():
    holes_front = [(HX - DOOR[0] - 0.2, HX + DOOR[0] + 0.2, -9, 9)]
    for w, (o, u_dir, n_dir, Ln, holes) in {
        "front": (V((-HX - 0.2, 0, HZ + 0.2)), (1, 0, 0), (0, 0, 1), 2 * HX + 0.4, holes_front),
        "back": (V((HX + 0.2, 0, -HZ - 0.2)), (-1, 0, 0), (0, 0, -1), 2 * HX + 0.4, ()),
        "left": (V((-HX - 0.2, 0, -HZ - 0.2)), (0, 0, 1), (-1, 0, 0), 2 * HZ + 0.4, ()),
        "right": (V((HX + 0.2, 0, HZ + 0.2)), (0, 0, -1), (1, 0, 0), 2 * HZ + 0.4, ()),
    }.items():
        stone_face("Stone_Plinth", o, u_dir, n_dir, Ln, -3.0, SOLE[0], depth=1.3, holes=holes, seed=zlib.crc32(w.encode()) & 0xFFFF)
    # threshold and door step
    box("Stone_Plinth", V((0, -0.25, HZ - 0.4)), (2 * DOOR[0] + 0.6, 0.5, T + 0.4), jitter=0.05)
    box("Stone_Plinth", V((0, -0.55, HZ + 1.3)), (2 * DOOR[0] + 1.6, 0.5, 2.0), jitter=0.08)


def chimney():
    x0 = CHIM["x0"]
    lx, lz, ly = CHIM["lo"]
    hx, hz, hy = CHIM["hi"]
    k = "Stone_Chimney"
    # cores (mortar shows between stones)
    cx, wx = (x0 + lx) / 2, x0 - lx - 0.3
    box(k, V((cx, -1.5, 0)), (wx, 3.0, 2 * lz - 0.3))                          # below the hearth
    box(k, V((cx, (4.6 + ly) / 2, 0)), (wx, ly - 4.6, 2 * lz - 0.3))           # above the firebox
    for zs in (-1, 1):
        box(k, V((cx, 2.3, zs * (lz + 2.6) / 2)), (wx, 4.6, lz - 2.6 - 0.15))  # firebox sides
    box(k, V(((-17.0 + lx) / 2, 2.3, 0)), (-17.0 - lx - 0.15, 4.6, 5.4))       # firebox back
    for zs in (-1, 1):                                                          # jamb cores inside the breast
        box(k, V((-12.6, 2.3, zs * 3.3)), (2.3, 4.6, 1.3))
    box(k, V(((x0 + hx) / 2, (ly + 1.6 + hy) / 2, 0)), (x0 - hx - 0.3, hy - ly - 1.6, 2 * hz - 0.3))
    # set-off: sloped weathering stones between the two stacks
    prism(k, [(0, 0), (x0 - lx, 0), (x0 - hx, 1.6), (0, 1.6)], 2 * lz, V((x0, ly, 0)),
          Matrix(((-1, 0, 0), (0, 1, 0), (0, 0, -1))).transposed())
    for (xa, za, y0, y1, sd) in ((lx, lz, -3.0, ly, 11), (hx, hz, ly + 1.6, hy, 23)):
        stone_face(k, V((xa, 0, -za)), (0, 0, 1), (-1, 0, 0), 2 * za, y0, y1, depth=1.1, seed=sd)      # outer face
        stone_face(k, V((x0, 0, za)), (-1, 0, 0), (0, 0, 1), x0 - xa, y0, y1, depth=1.1, seed=sd + 1)   # front side
        stone_face(k, V((xa, 0, -za)), (1, 0, 0), (0, 0, -1), x0 - xa, y0, y1, depth=1.1, seed=sd + 2)  # back side
    # cap: projecting slab course + two pots
    box(k, V(((x0 + hx) / 2 - 0.05, hy + 0.35, 0)), (x0 - hx + 0.7, 0.7, 2 * hz + 0.7), jitter=0.06)
    box(k, V(((x0 + hx) / 2 - 0.05, hy + 0.85, 0)), (x0 - hx - 0.3, 0.4, 2 * hz - 0.3), jitter=0.06)
    for zz in (-1.1, 1.1):
        with paint(0):  # terracotta pots
            cyl("Props", V(((x0 + hx) / 2, hy + 1.0, zz)), V(((x0 + hx) / 2, hy + 2.9, zz)), 0.55, 0.42, sides=10)
            cyl("Props", V(((x0 + hx) / 2, hy + 2.9, zz)), V(((x0 + hx) / 2, hy + 3.2, zz)), 0.5, 0.5, sides=10)


def hearth():
    """inglenook: stone cheeks, oak bressummer, plastered breast, iron fireback, flagstone hearth"""
    xi = -HX + T                 # inner wall face
    xf = -11.4                   # breast front
    k = "Stone_Chimney"
    for zs in (-1, 1):           # cheeks
        stone_face(k, V((xi, 0, zs * 4.0)), (1, 0, 0), (0, 0, zs), xf - xi, 0.0, 4.6, depth=1.0, seed=31 + zs, course=(0.85, 1.15), slen=(1.2, 2.0), jit=0.035, tilt=0.4)
        stone_face(k, V((xf, 0, zs * 2.6)), (0, 0, zs), (1, 0, 0), 1.4, 0.0, 4.6, depth=1.0, seed=41 + zs, course=(0.85, 1.15), slen=(0.7, 1.4), jit=0.035, tilt=0.4)
    for zs in (-1, 1):           # firebox side walls (inside)
        stone_face(k, V((-17.0, 0, zs * 2.6)), (1, 0, 0), (0, 0, -zs), 17.0 + xf, 0.0, 4.6, depth=0.8, seed=51 + zs, course=(0.85, 1.15), slen=(1.0, 1.8), jit=0.035, tilt=0.4)
    stone_face(k, V((-17.0, 0, 2.6)), (0, 0, -1), (1, 0, 0), 5.2, 0.0, 4.6, depth=0.6, seed=61, course=(0.85, 1.15), slen=(1.0, 1.8), jit=0.035, tilt=0.4)
    beam("Oak", V((xf + 0.1, 5.25, -4.3)), V((xf + 0.1, 5.25, 4.3)), 1.5, 1.3, jitter=0.05)  # bressummer
    # plastered breast above the beam, tapering into the gable
    box("Plaster", V(((xi + xf) / 2, 9.0, 0)), (xf - xi, 6.2, 8.0))
    prism("Plaster", [(0, 0), (xf - xi, 0), (0, 4.0)], 8.0, V((xi, 12.1, 0)), Matrix(((1, 0, 0), (0, 1, 0), (0, 0, 1))))
    box("Iron", V((-16.75, 2.2, 0)), (0.2, 3.6, 3.8), jitter=0.0)        # cast-iron fireback
    for i, zz in enumerate((-3.4, -1.2, 1.0, 3.2)):                          # hearth flagstones
        box("Stone_Chimney", V((-10.5 + (i % 2) * 0.1, -0.12, zz)), (2.0, 0.34, 2.1), jitter=0.05)
    box("Stone_Chimney", V((-14.0, -0.12, 0)), (5.6, 0.3, 5.0), jitter=0.04)   # firebox floor


# ------------------------------------------------------------------ roof
def roof():
    s_eave = -(EAVE_Z - HZ) / math.cos(PITCH)
    s_ridge = HZ / math.cos(PITCH)
    for side, (N, UP) in (("front", (NF, UPF)), ("back", (NB, UPB))):
        zs = 1 if side == "front" else -1
        base = V((0, WPL[1], zs * HZ))       # rafter-top line over the wall plate
        # common rafters
        x = -HX - 0.6
        while x <= HX + 0.7:
            if not (side == "front" and abs(x) < DORM_X + 0.4) and not (x < -HX + 0.2 and False):
                a = base + UP * s_eave + V((x, 0, 0)) - N * 0.45
                bb = base + UP * (s_ridge - 0.4) + V((x, 0, 0)) - N * 0.45
                beam("Oak_Roof", a, bb, 0.6, 0.9, up=N, jitter=0.03)
            x += 2.4
        if side == "front":  # trimmed rafters above the dormer valley
            for x in (-2.4, 0.0, 2.4):
                zv = z_valley(x)
                s0 = (HZ - zv) / math.cos(PITCH)
                a = base + UP * s0 + V((x, 0, 0)) - N * 0.45
                beam("Oak_Roof", a, base + UP * (s_ridge - 0.4) + V((x, 0, 0)) - N * 0.45, 0.6, 0.9, up=N)
        # purlin
        pp = base + UP * (s_ridge * 0.5) - N * 1.2
        beam("Oak_Roof", pp + V((-HX - 0.4, 0, 0)), pp + V((HX + 0.4, 0, 0)), 1.0, 1.2, up=N)
        # sarking boards (visible inside and under the eaves)
        s = s_eave
        while s < s_ridge - 0.05:
            wdt = min(R.uniform(1.4, 1.8), s_ridge - s)
            c0 = base + UP * (s + wdt / 2) + N * 0.15
            y = c0.y
            spans = [(-HX - 1.0, HX + 1.0)]
            if side == "front" and y < y_dorm(0) + 0.2:
                hole = DORM_X if y <= DPL[1] else max(0.0, DORM_X - (y - DPL[1]) / TN)
                if hole > 0:
                    spans = [(-HX - 1.0, -hole), (hole, HX + 1.0)]
            for x0, x1 in spans:
                if x1 - x0 > 0.2:
                    box("Boards_Deck", V(((x0 + x1) / 2, c0.y, c0.z)), (x1 - x0, 0.3, wdt - 0.05),
                        frame(V((1, 0, 0)), N) @ Matrix.Identity(3), jitter=0.02)
            s += wdt
        slates(side, base, N, UP, s_eave, s_ridge)
    ridge()
    dormer_roof()
    bargeboards()


def slates(side, base, N, UP, s_eave, s_ridge, gauge=1.05, length=2.3):
    r = random.Random(7 if side == "front" else 8)
    key = "Slate_Front" if side == "front" else "Slate_Back"
    k = 0
    s = s_eave - 0.15
    while s < s_ridge - 0.5:
        x = -HX - 1.0 - (r.uniform(0.3, 0.9) if k % 2 else 0)
        while x < HX + 1.0:
            wdt = r.uniform(1.35, 1.95)
            x0, x1 = max(x, -HX - 1.0), min(x + wdt, HX + 1.0)
            xc = (x0 + x1) / 2
            p = base + UP * (s + length / 2) + N * (0.36 + r.uniform(0, 0.04)) + V((xc, 0, 0))
            skip = False
            if x0 < CHIM["x0"] + 0.05 and abs(p.z) < CHIM["hi"][1] + 0.3 and p.y > CHIM["lo"][2]:
                skip = True
            if side == "front" and x0 < DORM_X - 0.3 and x1 > -(DORM_X - 0.3):
                near = 0.0 if x0 < 0 < x1 else min(abs(x0), abs(x1))
                if p.y < y_dorm(near) + 0.2:   # under the dormer roof: hidden, skip; the overhang covers the rest
                    skip = True
            if x1 - x0 > 0.4 and not skip:
                m = frame(V((1 if side == "front" else -1, 0, 0)), UP)  # local z = outward normal
                tilt = Matrix.Rotation(-0.05 + r.uniform(-0.015, 0.015), 3, "X") @ Matrix.Rotation(r.uniform(-0.025, 0.025), 3, "Z")
                hw, hl = (x1 - x0 - 0.08) / 2, length / 2
                ch = r.uniform(0.12, 0.3)
                pts = [(-hw + ch, -hl), (hw - ch * r.uniform(0.4, 1), -hl), (hw, -hl + ch), (hw, hl), (-hw, hl), (-hw, -hl + ch * r.uniform(0.4, 1))]
                prism(key, pts, 0.14, p, m @ tilt, seed=r.randrange(1 << 30))
            x += wdt
        s += gauge
        k += 1
    if side == "front":  # doubled under-eave course
        pass


def ridge():
    x = -HX - 1.0
    while x < HX + 1.0:
        ln = min(1.9, HX + 1.0 - x)
        if not (x + ln / 2 < CHIM["x0"] and True):
            box("Slate_Back", V((x + ln / 2, RIDGE + 0.75, 0)), (ln - 0.06, 0.55, 1.5), jitter=0.04)
        x += ln
    # dormer ridge
    zb = z_valley(0)
    z = HZ + 0.6
    while z > zb:
        ln = min(1.9, z - zb + 0.3)
        box("Slate_Front", V((0, y_dorm(0) + 0.75, z - ln / 2)), (1.5, 0.55, ln - 0.06), jitter=0.04)
        z -= ln


def dormer_roof():
    """the wall dormer's own little gable roof, its cheeks and valleys"""
    for xs in (-1, 1):
        n = V((xs * math.sin(PITCH), math.cos(PITCH), 0))
        up = V((-xs * math.cos(PITCH), math.sin(PITCH), 0))
        # boards
        xa = DORM_X + 0.6
        for i in range(4):
            x0 = xa - i * 1.25
            x1 = max(0.0, x0 - 1.25)
            xm = (x0 + x1) / 2
            zb = z_valley(xm)
            c = V((xs * xm, y_dorm(xm), (HZ + 0.6 + zb) / 2)) + n * 0.15
            box("Boards_Deck", c, (HZ + 0.6 - zb, 0.3, (x0 - x1) / math.cos(PITCH) - 0.05), frame(V((0, 0, 1)), n), jitter=0.02)
        # rafters
        for zz in (HZ + 0.3, HZ - 1.8, HZ - 3.9):
            if zz > z_valley(DORM_X) - 0.5:
                a = V((xs * (DORM_X + 0.6), y_dorm(DORM_X + 0.6), zz)) - n * 0.45
                beam("Oak_Roof", a, V((0, y_dorm(0) - 0.3, zz)) - n * 0.45, 0.5, 0.8, up=n)
        # slates
        r = random.Random(30 + xs)
        x = DORM_X + 0.75
        k = 0
        while x > 0.4:
            z = HZ + 0.7 - (r.uniform(0.3, 0.8) if k % 2 else 0)
            while True:
                wdt = r.uniform(1.3, 1.8)
                zlim = z_valley(max(x - 0.41, 0.0)) - 0.2      # the valley under the slate's lowest corner
                if z - zlim < 0.45:
                    break
                wdt = min(wdt, z - zlim)
                zc = z - wdt / 2
                p = V((xs * (x - 1.15), y_dorm(x - 1.15), zc)) + n * (0.38 + r.uniform(0, 0.04))
                m = frame(V((0, 0, -xs)), up)
                hw, hl = (wdt - 0.08) / 2, 1.15
                prism("Slate_Front", [(-hw, -hl), (hw, -hl), (hw, hl), (-hw, hl)], 0.14, p,
                      m @ Matrix.Rotation(-0.05, 3, "X"), seed=r.randrange(1 << 30))
                z -= wdt
            x -= 1.05
            k += 1
        # cheek (plaster triangle between main roof and dormer plate) + lead valley
        zt = HZ - (DPL[0] - WPL[1]) / TN
        prism("Plaster", [(HZ, WPL[1]), (HZ, DPL[0]), (zt, DPL[0])], CORE, V((xs * (DORM_X - 0.5), 0, 0)),
              Matrix(((0, 0, -1), (0, 1, 0), (1, 0, 0))))
        beam("Oak", V((xs * (DORM_X - 0.5), (DPL[0] + DPL[1]) / 2, HZ)), V((xs * (DORM_X - 0.5), (DPL[0] + DPL[1]) / 2, z_valley(DORM_X) - 0.2)),
             T, DPL[1] - DPL[0], jitter=0.03)
        pts = [V((xs * x, y_dorm(x) + 0.42, z_valley(x) - 0.05)) for x in [DORM_X + 0.6 - i * 0.46 for i in range(11)]]
        sweep("Iron", pts, 1.1, 0.06, up=V((0, 1, 0.3)))


def scallop(a, b, lobe, base, depth):
    """lower edge of a carved board: rounded lobes hanging between cusps, from s=a to s=b"""
    n = max(1, round((b - a) / lobe))
    pts = []
    for i in range(n):
        for k in range(6):
            t = k / 6
            pts.append((a + (b - a) * (i + t) / n, -(base + depth * math.sin(math.pi * t) ** 0.6)))
    pts.append((b, -base))
    return pts


def bargeboards():
    """carved verge boards with a scalloped lower edge, and apex finials"""
    for xs in (-1, 1):
        x = xs * (HX + 0.9)
        for zs in (-1, 1):
            UP = UPF if zs > 0 else UPB
            N = NF if zs > 0 else NB
            base = V((x, WPL[1], zs * HZ))
            s0, s1 = -(EAVE_Z - HZ) / math.cos(PITCH) - 0.3, HZ / math.cos(PITCH) + 0.25
            segs = [(s0, s1)]
            if xs < 0:  # the chimney stack interrupts the left verge
                s_stop = (HZ - (CHIM["hi"][1] + 0.2)) / math.cos(PITCH)
                segs = [(s0, s_stop)]
            for a, b in segs:
                pts = [(a, 0.6)] + scallop(a, b, 1.7, 0.8, 0.5) + [(b, 0.6)]
                m = Matrix((UP, N, V((xs, 0, 0)))).transposed()
                poly = [(p[0], p[1]) for p in pts]
                if m.determinant() < 0:
                    m = Matrix((UP, N, V((-xs, 0, 0)))).transposed()
                prism("Oak_Roof", poly, 0.45, base, m)
        if xs > 0:
            cyl("Oak_Roof", V((x, RIDGE - 0.4, 0)), V((x, RIDGE + 2.0, 0)), 0.32, 0.22, sides=8)
            blob("Oak_Roof", V((x, RIDGE + 2.3, 0)), (0.42, 0.55, 0.42), seg=8, rings=5, rough=0.0)
    # dormer bargeboards
    for xs in (-1, 1):
        up = V((-xs * math.cos(PITCH), math.sin(PITCH), 0))
        n = V((xs * math.sin(PITCH), math.cos(PITCH), 0))
        base = V((xs * (DORM_X + 0.6), y_dorm(DORM_X + 0.6), HZ + 0.85))
        ln = (DORM_X + 0.6) / math.cos(PITCH) + 0.2
        pts = [(0, 0.5)] + scallop(0, ln, 1.5, 0.7, 0.42) + [(ln, 0.5)]
        m = Matrix((up, n, V((0, 0, 1)))).transposed()
        if m.determinant() < 0:
            m = Matrix((up, n, V((0, 0, -1)))).transposed()
        prism("Oak_Roof", pts, 0.4, base, m)
    cyl("Oak_Roof", V((0, y_dorm(0) - 0.5, HZ + 0.85)), V((0, y_dorm(0) + 1.6, HZ + 0.85)), 0.28, 0.2, sides=8)
    blob("Oak_Roof", V((0, y_dorm(0) + 1.85, HZ + 0.85)), (0.36, 0.48, 0.36), seg=8, rings=5, rough=0.0)


# ------------------------------------------------------------------ openings
def spandrel(origin, basis, r, right, depth=0.5, key="Oak"):
    """quarter-round corner fill making a rectangular opening read as arched.
    origin = the opening's top corner; right=True for the top-right corner."""
    q = [(0.0, 0.0), (0.0, -r)] + [(r + r * math.cos(t), -r + r * math.sin(t)) for t in
                                     [math.pi - k / 8 * math.pi / 2 for k in range(1, 9)]]
    if right:
        q = [(-x, y) for x, y in q][::-1]
    prism(key, q, depth, origin, basis)


def leaded(w, a, b, lo, hi, d, step=0.75, k=0.62):
    """diamond lead cames across one light"""
    c = a - k * (hi - lo)
    while c < b + k * (hi - lo):
        for sgn in (-1, 1):
            c0 = c if sgn > 0 else c + k * (hi - lo) * 0  # same family offsets
            pts = []
            for t in range(61):
                vv = lo + (hi - lo) * t / 60
                uu = c0 + sgn * k * (vv - lo) if sgn > 0 else c0 + k * (hi - lo) - k * (vv - lo)
                if a <= uu <= b:
                    pts.append((uu, vv))
            if len(pts) >= 2 and (abs(pts[-1][0] - pts[0][0]) + abs(pts[-1][1] - pts[0][1])) > 0.15:
                sweep("Iron", [wp(w, pts[0][0], pts[0][1], d), wp(w, pts[-1][0], pts[-1][1], d)], 0.07, 0.07, up=WALLS[w]["n"])
        c += step


TRANSOM = (5.8, 6.1)


def window(w, u0, u1, kind, v=WIN_V, transom=True, wbox=True):
    m = wbasis(w)
    v0, v1 = v
    wdt = u1 - u0
    fr = 0.42
    d = 0.25  # frames sit toward the outside face
    timber(w, u0, u1, v0, v0 + fr, depth=0.7, d=d)
    timber(w, u0, u1, v1 - fr, v1, depth=0.7, d=d)
    timber(w, u0, u0 + fr, v0 + fr, v1 - fr, depth=0.7, d=d)
    timber(w, u1 - fr, u1, v0 + fr, v1 - fr, depth=0.7, d=d)
    mid = (u0 + u1) / 2
    timber(w, mid - 0.2, mid + 0.2, v0 + fr, v1 - fr, depth=0.6, d=d)
    if transom:
        timber(w, u0 + fr, u1 - fr, *TRANSOM, depth=0.5, d=d)
    lights = [(u0 + fr, mid - 0.2), (mid + 0.2, u1 - fr)]
    for a, b in lights:
        r = min(0.45, (b - a) / 2 - 0.05)
        spandrel(wp(w, a, v1 - fr, d), m, r, False)
        spandrel(wp(w, b, v1 - fr, d), m, r, True)
        if transom:
            leaded(w, a, b, v0 + fr, TRANSOM[0], d - 0.05)
            leaded(w, a, b, TRANSOM[1], v1 - fr, d - 0.05)
        else:
            leaded(w, a, b, v0 + fr, v1 - fr, d - 0.05)
    box("Oak", wp(w, mid, v0 - 0.2, T / 2 + 0.25), (wdt + 0.8, 0.4, 1.2), m, jitter=0.03)   # projecting sill
    # one glass pane per window: a Part in Studio (named Window where it is the climbable one)
    GLASS.append(dict(kind=kind, wall=w, c=wp(w, mid, (v0 + v1) / 2, d - 0.12), size=(wdt - 0.1, v1 - v0 - 0.1, 0.12), basis=m))
    if w == "front" and wbox:
        window_box(w, u0, u1)


GLASS = []


def window_box(w, u0, u1):
    m = wbasis(w)
    c = wp(w, (u0 + u1) / 2, WIN_V[0] - 1.2, T / 2 + 0.9)
    box("Oak", c, (u1 - u0 + 0.4, 1.2, 1.1), m, jitter=0.03)
    r = random.Random(int(u0 * 10))
    for i in range(9):
        p = c + WALLS[w]["u"] * r.uniform(-(u1 - u0) / 2, (u1 - u0) / 2) + V((0, 0.8 + r.uniform(0, 0.4), 0)) + WALLS[w]["n"] * r.uniform(-0.25, 0.25)
        with paint(27 if i % 2 else 8):
            blob("Props", p, (r.uniform(0.45, 0.7), r.uniform(0.35, 0.55), r.uniform(0.4, 0.6)), seg=7, rings=4, seed=r.randrange(1 << 20))
    for i in range(12):
        p = c + WALLS[w]["u"] * r.uniform(-(u1 - u0) / 2, (u1 - u0) / 2) + V((0, 1.2 + r.uniform(0, 0.5), 0)) + WALLS[w]["n"] * r.uniform(0.0, 0.45)
        with paint(16 if i % 3 else 17):
            blob("Props", p, (0.2, 0.17, 0.2), seg=6, rings=3, seed=r.randrange(1 << 20))


def door():
    """oak ledged-and-braced plank door (the gameplay Door part) + strap hinges, ring, porch hood"""
    zc = HZ - T / 2 + 0.1
    hw, h = DOOR[0] - 0.05, DOOR[1] - 0.05
    r = random.Random(77)
    n = 6
    pw = 2 * hw / n
    for i in range(n):
        x0 = -hw + i * pw
        box("Door", V((x0 + pw / 2, h / 2, zc)), (h, pw - 0.07, 0.45), frame(V((0, 1, 0)), V((-1, 0, 0))), jitter=0.02, seed=r.randrange(1 << 20))
    for y in (1.4, 4.5, 7.6):   # ledges on the inside face
        box("Door", V((0, y, zc - 0.4)), (2 * hw - 0.6, 0.9, 0.35), jitter=0.02)
    for y0, y1 in ((1.4, 4.5), (4.5, 7.6)):
        beam("Door", V((-hw + 0.6, y0 + 0.3, zc - 0.4)), V((hw - 0.6, y1 - 0.3, zc - 0.4)), 0.35, 0.8, up=V((0, 0, 1)))
    for y in (1.6, 7.4):        # strap hinges (hinge side = left, x = -hw)
        box("DoorIron", V((-hw + 1.9, y, zc + 0.27)), (3.8, 0.45, 0.08))
        cyl("DoorIron", V((-hw + 3.8, y, zc + 0.27)), V((-hw + 3.8, y, zc + 0.33)), 0.32, sides=8)
        cyl("DoorIron", V((-hw - 0.05, y - 0.5, zc)), V((-hw - 0.05, y + 0.5, zc)), 0.16, sides=8)
    cyl("DoorIron", V((hw - 1.0, 4.4, zc + 0.24)), V((hw - 1.0, 4.4, zc + 0.36)), 0.28, sides=8)   # ring boss
    ring = [V((hw - 1.0 + 0.45 * math.sin(t), 4.0 - 0.45 * math.cos(t) + 0.0, zc + 0.42)) for t in [i / 12 * math.tau for i in range(13)]]
    sweep("DoorIron", ring, 0.11, 0.11, up=V((0, 0, 1)))
    # arched door head: spandrels in the frame, outside the leaf
    spandrel(V((-DOOR[0], DOOR[1], HZ - 0.1)), Matrix.Identity(3), 1.1, False, depth=0.6)
    spandrel(V((DOOR[0], DOOR[1], HZ - 0.1)), Matrix.Identity(3), 1.1, True, depth=0.6)
    # pent porch hood on carved brackets
    side = Matrix(((0, 0, -1), (0, 1, 0), (1, 0, 0)))  # columns: +z (out), +y, -x
    for sgn in (-1, 1):
        prof = [(0.0, 0.0), (0.0, 2.5), (2.9, 1.33)] + [(2.9 * (1 - t), 1.33 * (1 - t) ** 1.8) for t in [k / 8 for k in range(1, 8)]]
        prism("Oak", prof[::-1], 0.6, V((sgn * (DOOR[0] + 0.5), 9.9, HZ)), side)
    a = math.radians(22)
    hood_n = V((0, math.cos(a), math.sin(a)))
    hood_up = V((0, math.sin(a), -math.cos(a)))
    p0 = V((0, 12.3, HZ + 0.2))
    p1 = p0 - hood_up * 3.6
    box("Oak_Roof", (p0 + p1) / 2, (2 * DOOR[0] + 2.6, 0.35, 3.6), frame(V((1, 0, 0)), hood_n))
    for k in range(3):
        s = 3.4 - k * 1.05
        x = -(DOOR[0] + 1.3)
        while x < DOOR[0] + 1.3 - 0.3:
            wdt = min(R.uniform(1.2, 1.6), DOOR[0] + 1.3 - x)
            c = p0 - hood_up * (s - 1.0) + hood_n * 0.32 + V((x + wdt / 2, 0, 0))
            prism("Slate_Front", [(-wdt / 2 + 0.04, -1.1), (wdt / 2 - 0.04, -1.1), (wdt / 2 - 0.04, 1.1), (-wdt / 2 + 0.04, 1.1)], 0.13, c,
                  frame(V((1, 0, 0)), hood_up) @ Matrix.Rotation(-0.06, 3, "X"))
            x += wdt


# ------------------------------------------------------------------ interior architecture
def interior():
    # floor boards (run front-to-back), skipping the hearth
    x = -HX + T
    r = random.Random(5)
    while x < HX - T - 0.05:
        w = min(r.uniform(1.1, 1.5), HX - T - x)
        z = -HZ + T
        while z < HZ - T - 0.05:
            ln = min(r.uniform(6, 13), HZ - T - z)
            xc, zc = x + w / 2, z + ln / 2
            if xc < -9.4 and abs(zc) < 4.2:
                # split the board around the hearth
                for za, zb in ((z, min(z + ln, -4.2)), (max(z, 4.2), z + ln)):
                    if zb - za > 0.3:
                        box("Boards_Floor", V((xc, -0.15 + r.uniform(-0.02, 0.02), (za + zb) / 2)), (zb - za - 0.06, 0.3, w - 0.06),
                            frame(V((0, 0, 1)), V((0, 1, 0))), jitter=0.015)
            else:
                box("Boards_Floor", V((xc, -0.15 + r.uniform(-0.02, 0.02), zc)), (ln - 0.06, 0.3, w - 0.06),
                    frame(V((0, 0, 1)), V((0, 1, 0))), jitter=0.015)
            z += ln
        x += w
    # partition: timber frame + plaster, doorway z 3 .. 7.5, 8 high
    px = PART_X
    zi = HZ - T
    for za, zb in ((-zi, 3.0), (7.5, zi)):
        box("Plaster", V((px, WPL[0] / 2 + 0.3, (za + zb) / 2)), (0.8, WPL[0] + 0.6, zb - za))
    box("Plaster", V((px, (8.8 + WPL[0] + 0.6) / 2, 5.25)), (0.8, WPL[0] + 0.6 - 8.8, 4.5))
    for zz in (-zi + 0.4, -3.5, 2.6, 7.9, zi - 0.4):
        box("Oak", V((px, WPL[0] / 2 + 0.3, zz)), (WPL[0] + 0.6, 1.0, 0.7), frame(V((0, 1, 0)), V((1, 0, 0))), jitter=0.03)
    box("Oak", V((px, 8.4, 5.25)), (1.0, 0.8, 5.6), jitter=0.03)      # door head
    box("Oak", V((px, 0.1, -4.4)), (1.0, 0.4, 10.8), jitter=0.02)     # sole
    box("Oak", V((px, 0.1, 9.0)), (1.0, 0.4, 1.6), jitter=0.02)
    box("Oak", V((px, 4.9, -3.75)), (1.0, 0.6, 12.1), jitter=0.03)    # mid rail
    for zz in (-7.6, -5.6, -1.5, 0.6):                                   # close studding
        box("Oak", V((px, WPL[0] / 2 + 0.3, zz)), (WPL[0] + 0.6, 0.9, 0.5), frame(V((0, 1, 0)), V((1, 0, 0))), jitter=0.03)
    box("Boards_Floor", V((0, -0.45, 0)), (2 * HX - 2 * T + 0.2, 0.3, 2 * HZ - 2 * T + 0.2))   # subfloor under the board gaps
    # trusses
    for tx in TRUSS_X:
        beam("Oak_Roof", V((tx, 11.8, -HZ - 0.2)), V((tx, 11.8, HZ + 0.2)), 1.1, 1.3, jitter=0.05)  # tie beam (sag-free)
        for zs in (-1, 1):
            N = NF if zs > 0 else NB
            a = V((tx, WPL[1], zs * (HZ - 0.6))) - N * 0.7
            b = V((tx, RIDGE - 0.3, zs * 0.4)) - N * 0.7
            beam("Oak_Roof", a, b, 1.0, 1.2, up=N, jitter=0.04)      # principal rafter
            # arched brace under the tie beam from the wall post
            pts = []
            for i in range(9):
                t = i / 8
                zz = zs * (HZ - T - 0.3 - 3.4 * t)
                yy = 8.3 + 2.9 * math.sin(t * math.pi / 2) ** 0.9
                pts.append(V((tx, yy, zz)))
            sweep("Oak_Roof", pts, 0.9, 0.55, up=V((0, 1, 0)))
            box("Oak_Roof", V((tx, 9.7, zs * (HZ - T - 0.25))), (0.9, 3.2, 0.5), jitter=0.03)       # wall post (inside face)
            # arched collar braces
            z0, z1 = 7.4, 3.0
            y0 = y_roof(z0) - 1.45
            pts = [V((tx, y0 + (18.6 - y0) * math.sin(t * math.pi / 2), zs * (z0 - (z0 - z1) * t))) for t in [i / 8 for i in range(9)]]
            sweep("Oak_Roof", pts, 0.8, 0.5)
        half = HZ - (19.5 + 1.0 - WPL[1]) / TN
        beam("Oak_Roof", V((tx, 19.0, -half)), V((tx, 19.0, half)), 0.9, 1.0, jitter=0.04)   # collar
        beam("Oak_Roof", V((tx, 19.4, 0)), V((tx, RIDGE - 0.6, 0)), 0.8, 0.8, up=V((0, 0, 1)))         # king strut
    beam("Oak_Roof", V((-HX - 0.3, RIDGE - 0.55, 0)), V((HX + 0.6, RIDGE - 0.55, 0)), 1.0, 1.1, jitter=0.04)  # ridge beam


def build(stage):
    walls()
    plinth()
    chimney()
    hearth()
    roof()
    for w, u0, u1, kind in WINDOWS:
        window(w, u0, u1, kind)
    window("front", HX - 1.5, HX + 1.5, "Glass", v=(12.8, 15.4), transom=False, wbox=False)   # wall-dormer casement
    door()
    interior()
    if stage != "v001":
        exec(open(FURN).read(), {**globals()})  # noqa: F821


build(STAGE)  # noqa: F821
