"""Hollowmere H01 landscape generator (single source of truth for the masterplan).

One authored feature set -> one heightfield, water and material map. The same
arrays drive the review plan (matplotlib), the Blender preview mesh and the
Roblox terrain data module, so every view comes from one scene revision
(Contract 08 §3).

Coordinates are Roblox studs: +x east, +z south (north is -z), y up.
Usage:  python tools/hollowmere/terrain.py --option A|B [--out DIR] [--luau PATH]
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter

REVISION = "H01-r9"
EXTENT = 520  # half-size of the generated square (playable half is 450)
CELL = 4  # studs per sample (Roblox terrain voxel)
N = EXTENT * 2 // CELL + 1

xs = np.linspace(-EXTENT, EXTENT, N)
X, Z = np.meshgrid(xs, xs)  # rows = z (north first), cols = x

# Roblox terrain materials used by the plan (index -> name)
MATERIALS = [
    "Grass",  # 0
    "LeafyGrass",  # 1
    "Ground",  # 2 dirt tracks, tilled field
    "Cobblestone",  # 3 village streets
    "Rock",  # 4
    "Basalt",  # 5 Blackstone bluff
    "Slate",  # 6 northern crags
    "Sand",  # 7 shore
    "Mud",  # 8 marsh, bog, riverbed
    "Limestone",  # 9 chapel knoll outcrops / weir stone
]
M = {name: i for i, name in enumerate(MATERIALS)}


# Terrain tints derived from VB04 (Forest #334B30, Foliage #77964F, Stone
# #BCB383, Timber #866248, Sunlight #D3B17D); Roblox multiplies its textures by these.
TINTS = {
    "Grass": (112, 146, 72),
    "LeafyGrass": (100, 134, 64),
    "Ground": (128, 98, 66),
    "Cobblestone": (124, 114, 98),
    "Rock": (142, 132, 112),
    "Basalt": (58, 56, 62),
    "Slate": (128, 122, 108),
    "Sand": (208, 188, 142),
    "Mud": (112, 92, 64),
    "Limestone": (204, 194, 164),
}
WATER_COLOR = (52, 104, 112)

# ---------------------------------------------------------------- geometry
def catmull(points, samples=12):
    """Smooth an authored polyline (Catmull-Rom), returns (k,2)."""
    p = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = map(np.array, (p[i - 1], p[i], p[i + 1], p[i + 2]))
        for t in np.linspace(0, 1, samples, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append(
                0.5
                * (
                    2 * p1
                    + (-p0 + p2) * t
                    + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                    + (-p0 + 3 * p1 - 3 * p2 + p3) * t3
                )
            )
    out.append(np.array(points[-1], float))
    return np.array(out)


def polyline_field(points, smooth=True):
    """Distance to the polyline, signed side (+ = right of travel), and the
    normalised arc position t in [0,1] of the nearest point."""
    pts = catmull(points) if smooth else np.array(points, float)
    seg_len = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg_len)])
    total = cum[-1]
    best = np.full(X.shape, np.inf)
    side = np.zeros(X.shape)
    tpos = np.zeros(X.shape)
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        L2 = max(ab @ ab, 1e-9)
        u = np.clip(((X - a[0]) * ab[0] + (Z - a[1]) * ab[1]) / L2, 0, 1)
        px, pz = a[0] + u * ab[0], a[1] + u * ab[1]
        d = np.hypot(X - px, Z - pz)
        m = d < best
        best = np.where(m, d, best)
        cross = ab[0] * (Z - a[1]) - ab[1] * (X - a[0])
        side = np.where(m, np.sign(cross), side)
        tpos = np.where(m, (cum[i] + u * seg_len[i]) / total, tpos)
    return best, side, tpos


def blob(cx, cz, rx, rz, rot=0.0):
    """Normalised elliptical distance (1 at the rim)."""
    c, s = math.cos(rot), math.sin(rot)
    dx, dz = X - cx, Z - cz
    u = (dx * c + dz * s) / rx
    v = (-dx * s + dz * c) / rz
    return np.hypot(u, v)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def fbm(seed, scale, octaves=4):
    rng = np.random.default_rng(seed)
    out = np.zeros(X.shape)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        g = rng.standard_normal(X.shape)
        out += amp * gaussian_filter(g, sigma=scale / CELL / (2**o), mode="reflect")
        total += amp
        amp *= 0.5
    out /= np.abs(out).max() + 1e-9
    return out


# ---------------------------------------------------------------- the plan
RIVER = [
    (112, -560), (96, -486), (72, -436), (40, -390), (14, -338), (4, -286),
    (16, -238), (38, -192), (44, -144), (28, -94), (4, -50), (-14, 0),
    (-10, 52), (12, 100), (30, 150), (22, 198), (6, 236),
]
FALLS_Z = -420  # the river drops over the northern escarpment here
WEIR_Z = -70  # the Old Mill weir


def plan(option: str) -> dict:
    """Authored features. Option A: the river runs into a tidal estuary bay
    (sea harbor). Option B: the river spreads into an inland mere (lake harbor)
    with dunes and the sea beyond the southern edge."""
    if option == "A":
        water_body = [
            dict(c=(30, 410), r=(250, 150), rot=0.0),
            dict(c=(40, 600), r=(700, 150), rot=0.0),
            dict(c=(14, 268), r=(60, 52), rot=0.3),
        ]
        sea = 1.0
        steps = [(FALLS_Z, 58), (WEIR_Z, 10), (9999, 1)]
    else:
        water_body = [
            dict(c=(40, 330), r=(215, 92), rot=-0.10),
            dict(c=(-60, 300), r=(95, 60), rot=0.45),
            dict(c=(150, 352), r=(100, 62), rot=-0.30),
            dict(c=(0, 640), r=(760, 130), rot=0.0),  # the sea beyond the dunes
        ]
        sea = 2.0
        steps = [(FALLS_Z, 58), (WEIR_Z, 10), (9999, 2)]
    roads = [
        # name, width, material, points
        ("North Road", 12, "Ground", [(-150, -540), (-142, -470), (-120, -420), (-92, -368), (-74, -318), (-62, -270)]),
        ("Market Street", 14, "Cobblestone", [(-62, -262), (-20, -246), (26, -232), (72, -228), (114, -214), (150, -196)]),
        ("Inn Lane", 11, "Cobblestone", [(-62, -262), (-96, -244), (-118, -210)]),
        ("Hall Road", 12, "Cobblestone", [(72, -228), (98, -190), (122, -152)]),
        ("Valley Road", 10, "Ground", [(122, -152), (114, -100), (100, -52), (118, 8), (160, 72), (196, 130), (240, 196), (272, 262), (286, 312)]),
        ("Chapel Bridge Road", 10, "Cobblestone", [(122, -152), (84, -138), (44, -132), (0, -130), (-44, -130), (-86, -128)]),
        ("Chapel Lane", 10, "Ground", [(-118, -210), (-122, -170), (-112, -142)]),
        ("Cemetery Path", 8, "Ground", [(-120, -112), (-156, -72), (-196, -36), (-222, 6)]),
        ("Ford Track", 8, "Ground", [(-196, -36), (-140, 0), (-80, 12), (-14, 20), (50, 14), (100, -52)]),
        ("Wood Road", 9, "Ground", [(-222, 6), (-246, 62), (-232, 124), (-206, 176), (-222, 238), (-246, 286)]),
        ("Sluice Track", 7, "Ground", [(-206, 176), (-140, 188), (-70, 196), (-14, 212), (40, 214), (120, 196), (196, 130)]),
        ("Mill Lane", 8, "Ground", [(100, -52), (72, -66), (54, -74)]),
        ("Mine Road", 9, "Ground", [(150, -196), (196, -240), (226, -290), (238, -340)]),
        ("Watch Path", 6, "Ground", [(150, -196), (220, -186), (282, -168), (318, -160)]),
        ("Bandit Trail", 6, "Ground", [(-246, 62), (-300, 58), (-350, 50), (-378, 46)]),
    ]
    if option == "B":
        roads.append(("Mere Shore", 7, "Ground", [(286, 312), (300, 380), (240, 440), (100, 452), (-60, 440), (-180, 400), (-246, 330)]))
    return dict(option=option, steps=steps, sea=sea, water_body=water_body, roads=roads)


# Sites: name, district/role, position, pad radius, pad offset above local ground
SITES = [
    ("Market Street", "H.D01", (64, -232), 46, 0),
    ("Village Square", "core", (30, -222), 22, 0),
    ("Lantern Inn", "H.D06", (-66, -246), 28, 0),
    ("Town Hall", "H.D02", (132, -160), 30, 0),
    ("Oswin Chapel", "H.D07", (-118, -128), 22, 1),
    ("Dusk Cemetery", "H.D08", (-222, -8), 40, 0),
    ("Barley Fields", "H.D03", (210, 30), 0, 0),
    ("Reed Windmill", "H.D04", (200, 150), 14, 2),
    ("Salt Harbor", "H.D05", (286, 318), 36, 0),
    ("Bramblewood", "H.D09", (-300, 150), 0, 0),
    ("Blackstone Manor", "H.D10", (-262, 318), 46, 0),
    ("Old Mill", "mill", (60, -74), 16, 0),
    ("Old Oak Shrine", "gate", (-206, 186), 18, 0),
    ("Bandit Hollow", "camp", (-380, 46), 30, 0),
    ("Witch's Bog", "hut", (-150, 214), 0, 0),
    ("Watchtower Hill", "view", (330, -160), 12, 0),
    ("Old Mine", "mine", (240, -352), 24, 0),
    ("North Gate", "gate", (-150, -446), 14, 0),
]

HILLS = [  # (x, z, amplitude, sigma)
    (330, -160, 32, 55),  # Watchtower Hill
    (-118, -128, 12, 26),  # Chapel knoll
    (-222, -20, 8, 60),  # cemetery rise
    (-330, 120, 26, 95),  # Bramblewood hills
    (-250, 240, 14, 60),
    (-262, 330, 30, 62),  # Blackstone bluff
    (340, 330, 10, 60),  # harbor headland
    (-380, 46, -16, 38),  # bandit hollow (a sheltered dip)
    (420, 60, 18, 90),  # eastern rim
    (-460, -200, 24, 110),  # western rim
]


# Macro landmarks for H01 sightline review (kind, x, z). OldOak is nature (H01);
# the rest are labelled massing volumes standing in for H02 architecture.
LANDMARKS = [
    ("OldOak", -214, 176),
    ("ChapelTower", -108, -134),
    ("Windmill", 200, 150),
    ("ManorKeep", -268, 322),
    ("Watchtower", 330, -160),
]


def falls_geometry(option: str):
    pts = catmull(RIVER, 40)
    k = int(np.argmin(np.abs(pts[:, 1] - FALLS_Z)))
    a, b = pts[max(k - 1, 0)], pts[min(k + 1, len(pts) - 1)]
    steps = plan(option)["steps"]
    return dict(x=float(pts[k, 0]), z=float(pts[k, 1]), dx=float(b[0] - a[0]), dz=float(b[1] - a[1]),
                top=float(steps[0][1]), bottom=float(steps[1][1]), width=16.0)


def generate(option: str):
    P = plan(option)
    rd, rside, rt = polyline_field(RIVER)
    pts = catmull(RIVER)
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)]) / seg.sum()
    river_z = np.interp(rt, cum, pts[:, 1])
    wl = np.full(X.shape, float(P["steps"][-1][1]))
    for zc, lv in reversed(P["steps"]):
        wl = np.where(river_z < zc, lv, wl)
    # the floodplain follows the reach below the mill, the old village the upper reach
    floor = np.where(river_z < WEIR_Z, 13.0, 6.0)
    floor = gaussian_filter(floor, 14)

    west = rside > 0  # +side is west of a southward river
    dw = np.maximum(rd - 55, 0)  # a low riverside terrace before the west bank climbs
    de = np.maximum(rd - 26, 0)
    bank = np.where(west, 54 * (1 - np.exp(-dw / 160)), 34 * (1 - np.exp(-de / 210)))
    h = floor + bank

    # northern escarpment (a wobbling cliff band), gentler at the North Gate pass
    zline = -400 + 30 * np.sin(X / 95 + 0.4) + 12 * np.sin(X / 41 + 1.3) + 6 * fbm(71, 30, 2)
    steep = 13 + 26 * np.exp(-((X + 135) / 60) ** 2)  # wide ramp at the pass
    esc = 1 / (1 + np.exp((Z - zline) / steep))
    # a lower first step (grassy ledge) in front of the main face breaks the wall
    esc1 = 1 / (1 + np.exp((Z - (zline + 34 + 10 * np.sin(X / 53))) / 10))
    amp = 30 + 12 * np.sin(X / 130 + 0.8) + 8 * fbm(72, 70, 2)
    h += esc1 * 14 + esc * amp + esc * np.maximum(zline - Z, 0) * 0.18 + esc * 6 * fbm(73, 45, 3)
    for x, z, a, s in HILLS:
        h += a * np.exp(-((X - x) ** 2 + (Z - z) ** 2) / (2 * s * s))
    h += 2.6 * fbm(7, 110, 4) + 0.8 * fbm(8, 22, 3)

    # water bodies
    wb = np.full(X.shape, 9.0)
    for b in P["water_body"]:
        wb = np.minimum(wb, blob(b["c"][0], b["c"][1], b["r"][0], b["r"][1], b["rot"]))
    inland = smoothstep(0.92, 1.35, wb)
    bed = P["sea"] - 3 - 5 * smoothstep(0.9, 0.4, wb)
    h = h * inland + bed * (1 - inland)
    # the Blackstone bluff stands sheer above the water
    bluff = blob(-262, 330, 100, 74, 0.2)
    h = np.where((bluff < 1.0) & (wb > 0.95), np.maximum(h, 40 + 8 * smoothstep(1.0, 0.4, bluff)), h)

    # Barley Fields polder below a riverside dyke; reed marsh toward the water
    polder = blob(206, 30, 150, 105, -0.25)
    pw = smoothstep(1.35, 0.7, polder)
    flat = np.minimum(gaussian_filter(h, 30), 16.0) + 0.8 * fbm(21, 60, 2)
    h = h * (1 - pw) + flat * pw
    marsh = blob(160, 208, 96, 32, -0.2)
    mw = smoothstep(1.55, 0.7, marsh) * smoothstep(1.0, 1.3, wb)
    lower = P["steps"][-1][1]
    h = h * (1 - mw) + (lower + 1.6 + 1.3 * fbm(31, 16, 2)) * mw
    bog = blob(-150, 214, 40, 30, 0.5)
    bw = smoothstep(1.5, 0.6, bog)
    bogfloor = np.maximum(gaussian_filter(h, 20) - 7.0, lower + 2.2) + 1.2 * fbm(41, 10, 2)
    h = h * (1 - bw) + bogfloor * bw

    # site pads: flatten toward the local ground, soft shoulders
    hs = gaussian_filter(h, 6)
    for name, role, (cx, cz), r, off in SITES:
        if r <= 0:
            continue
        i, j = int(round((cz + EXTENT) / CELL)), int(round((cx + EXTENT) / CELL))
        target = hs[i, j] + off
        w = smoothstep(r * 2.2, r, np.hypot(X - cx, Z - cz))
        h = h * (1 - w) + target * w

    # roads: follow a smoothed ground, wide shoulders
    road_mat = np.full(X.shape, -1)
    for name, width, mat, rp in P["roads"]:
        dd, _, _ = polyline_field(rp)
        hs = gaussian_filter(h, 4)
        w = smoothstep(width / 2 + 14, width / 2, dd)
        h = h * (1 - w) + hs * w
        road_mat = np.where(dd < width / 2, M[mat], road_mat)

    # river channel (width varies; narrow in the gorge, broad below the mill)
    halfw = 6 + 6 * smoothstep(-430, -300, river_z) + 7 * smoothstep(-80, 200, river_z)
    halfw = halfw + 2 * fbm(61, 60, 2)
    bankw = 7 + 16 * smoothstep(-80, 180, river_z)
    chan = smoothstep(halfw + bankw, halfw - 1, rd)
    bedh = wl - 3.5 - 2.5 * smoothstep(halfw, 0, rd)
    h = h * (1 - chan) + np.minimum(h, bedh) * chan
    # dyke along the polder bank (east side, below the mill)
    dyke = (~west) & (rd > halfw + 3) & (rd < halfw + 11) & (river_z > WEIR_Z) & (river_z < 200)
    h = np.where(dyke, np.maximum(h, 11.5), h)
    # falls: the river notch through the escarpment
    notch = (rd < halfw + 10) & (river_z < FALLS_Z + 6)
    h = np.where(notch, np.minimum(h, wl - 3), h)
    # plunge-pool bowl: the gorge mouth opens so the falls face the village
    fx, fz = 50.0, -398.0
    bowl = blob(fx, fz, 46, 34, 0.0)
    bowlw = smoothstep(1.25, 0.55, bowl) * (Z > fz - 22)
    h = h * (1 - bowlw) + np.minimum(h, 6.0 + 22 * smoothstep(0.55, 1.25, bowl)) * bowlw

    h = 0.75 * h + 0.25 * gaussian_filter(h, 0.8)

    # water surface
    water = np.full(X.shape, -999.0)
    water = np.where(rd < halfw + 6, wl, water)
    water = np.where((bowl < 0.75) & (Z > fz - 18), 10.0, water)
    water = np.where(wb < 1.2, P["sea"], water)
    water = np.where(mw > 0.25, lower + 2.0, water)
    water = np.where(bw > 0.55, bogfloor + 0.9, water)
    water = np.where(water > h + 0.2, water, -999.0)

    # materials
    gy, gx = np.gradient(h, CELL)
    slope = np.degrees(np.arctan(np.hypot(gx, gy)))
    mat = np.full(X.shape, M["Grass"])
    mat = np.where(fbm(51, 40, 3) > 0.2, M["LeafyGrass"], mat)
    wood = smoothstep(0.0, 0.8, fbm(53, 140, 2) + 0.9 * smoothstep(-120, -300, X + 0.3 * Z)) + esc * 0.8
    mat = np.where((wood > 0.5) & (fbm(52, 30, 3) > -0.3), M["LeafyGrass"], mat)
    u = X * 0.94 + Z * 0.34
    v = Z * 0.94 - X * 0.34
    parcel = (np.floor(u / 52) + 2 * np.floor(v / 64)) % 4
    strips = (np.floor(u / 5) % 2) == 0
    mat = np.where((pw > 0.75) & (parcel != 0) & strips, M["Ground"], mat)
    mat = np.where(mw > 0.3, M["Mud"], mat)
    mat = np.where(bw > 0.3, M["Mud"], mat)
    shore = (wb < 1.3) & (h < P["sea"] + 3.5)
    mat = np.where(shore, M["Sand"], mat)
    mat = np.where(slope > 40, M["Rock"], mat)
    mat = np.where((slope > 34) & (esc > 0.2) & (esc < 0.95), M["Slate"], mat)
    mat = np.where((slope > 28) & (bluff < 1.3), M["Basalt"], mat)
    mat = np.where((slope > 26) & (np.hypot(X + 118, Z + 128) < 60), M["Limestone"], mat)
    mat = np.where(road_mat >= 0, road_mat, mat)
    mat = np.where(np.hypot(X - 30, Z + 222) < 20, M["Cobblestone"], mat)
    mat = np.where(rd < halfw + 1, M["Mud"], mat)
    mat = np.where((water > -999) & (rd >= halfw + 1), M["Sand"], mat)
    mat = np.where((water > -999) & ((mw > 0.25) | (bw > 0.3)), M["Mud"], mat)

    # bridges where roads cross the river (temporary walkable decks for H01)
    bridges = []
    for name, width, _, rp in P["roads"]:
        q = catmull(rp, 24)
        dq, _, _ = (None, None, None)
        inside = []
        for k, (qx, qz) in enumerate(q):
            i, j = int(round((qz + EXTENT) / CELL)), int(round((qx + EXTENT) / CELL))
            if 0 <= i < N and 0 <= j < N:
                inside.append(rd[i, j] < halfw[i, j] + 3)
            else:
                inside.append(False)
        k = 0
        while k < len(q):
            if inside[k]:
                s = k
                while k < len(q) and inside[k]:
                    k += 1
                a, b = q[max(s - 2, 0)], q[min(k + 1, len(q) - 1)]
                bridges.append(dict(road=name, a=[round(float(a[0]), 1), round(float(a[1]), 1)],
                                    b=[round(float(b[0]), 1), round(float(b[1]), 1)], width=width))
            k += 1
    trees = place_trees(P, h, water, slope, rd, halfw, wb, pw, mw, esc)
    return dict(plan=P, h=h, water=water, mat=mat, slope=slope, bridges=bridges, trees=trees)


def place_trees(P, h, water, slope, rd, halfw, wb, pw, mw, esc):
    """Forest massing for H01 composition review (blockout trees, not art).
    Density comes from authored masks; clearings keep roads, water, steep
    slopes, site pads and the fields open. Returns [(x, z, y, size, kind)]
    with kind 0 = broadleaf, 1 = conifer, 2 = blossom (lilac, VB04)."""
    road_d = np.full(X.shape, 1e9)
    for name, width, _, rp in P["roads"]:
        dd, _, _ = polyline_field(rp)
        road_d = np.minimum(road_d, dd - width / 2)
    site_d = np.full(X.shape, 1e9)
    for name, role, (cx, cz), r, _ in SITES:
        if r > 0:
            site_d = np.minimum(site_d, np.hypot(X - cx, Z - cz) - r * 1.3)
    noise = fbm(91, 70, 3)
    dens = np.zeros(X.shape)
    # Bramblewood: the western woodland, densest in the hills
    bramble = smoothstep(-150, -250, X + 0.25 * Z + 25 * noise) * smoothstep(-170, -70, Z)
    dens += bramble * 1.1
    # escarpment ledge and highland edge, conifers
    dens += smoothstep(0.15, 0.6, esc) * (0.45 + 0.4 * noise)
    # riverside alders in a broken line along both banks
    bankline = (rd > halfw + 6) & (rd < halfw + 26)
    dens += bankline * smoothstep(0.1, 0.5, noise) * 0.6
    # copses on the eastern hills and a denser outer rim
    dens += smoothstep(0.22, 0.45, noise) * 0.9 * (1 - bramble)
    dens += smoothstep(430, 520, np.maximum(np.abs(X), np.abs(Z))) * 0.9
    # hedgerow lines between field parcels
    u = X * 0.94 + Z * 0.34
    v = Z * 0.94 - X * 0.34
    hedge = (np.abs(((u + 26) % 52) - 26) > 23) | (np.abs(((v + 32) % 64) - 32) > 29)
    dens = np.where(pw > 0.5, hedge * 0.9, dens)
    clear = (
        (road_d < 5)
        | (water > -900)
        | (slope > 34)
        | (site_d < 0)
        | (mw > 0.25)
        | (wb < 1.35)
        | (np.hypot(X - 30, Z + 222) < 90)  # the village core stays open for H02 plots
    )
    dens = np.where(clear, 0, np.clip(dens, 0, 1))
    rng = np.random.default_rng(1234)
    cand = rng.uniform(-EXTENT, EXTENT, size=(220000, 2))
    out, grid = [], {}
    for x, z in cand:
        i, j = int(round((z + EXTENT) / CELL)), int(round((x + EXTENT) / CELL))
        dval = dens[i, j]
        if dval <= 0 or rng.random() > dval:
            continue
        spacing = 11 + 14 * (1 - dval)
        gi, gj = int(x // 24), int(z // 24)
        ok = True
        for a in range(gi - 1, gi + 2):
            for b in range(gj - 1, gj + 2):
                for ox, oz, osp in grid.get((a, b), ()):
                    if (ox - x) ** 2 + (oz - z) ** 2 < (0.5 * (spacing + osp)) ** 2:
                        ok = False
                        break
                if not ok:
                    break
            if not ok:
                break
        if not ok:
            continue
        grid.setdefault((gi, gj), []).append((x, z, spacing))
        conifer = esc[i, j] > 0.12 or h[i, j] > 60
        blossom = (not conifer) and rng.random() < 0.06
        size = 0.8 + 0.5 * rng.random() + (0.25 if dval > 0.7 else 0)
        kind = 1 if conifer else (2 if blossom else 0)
        out.append((round(float(x), 1), round(float(z), 1), round(float(h[i, j]), 1), round(size, 2), kind))
    return out



# ---------------------------------------------------------------- outputs
PALETTE = {
    "Grass": (0.42, 0.55, 0.26),
    "LeafyGrass": (0.33, 0.47, 0.22),
    "Ground": (0.55, 0.43, 0.29),
    "Cobblestone": (0.62, 0.58, 0.52),
    "Rock": (0.50, 0.48, 0.45),
    "Basalt": (0.22, 0.21, 0.23),
    "Slate": (0.40, 0.42, 0.44),
    "Sand": (0.82, 0.74, 0.55),
    "Mud": (0.38, 0.31, 0.22),
    "Limestone": (0.80, 0.77, 0.68),
}


def render_plan(res, path: Path, title: str):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.colors import LightSource

    h, water, mat = res["h"], res["water"], res["mat"]
    rgb = np.zeros(h.shape + (3,))
    for i, name in enumerate(MATERIALS):
        rgb[mat == i] = PALETTE[name]
    ls = LightSource(azdeg=315, altdeg=40)
    shaded = ls.shade_rgb(rgb, h, vert_exag=2.2, blend_mode="soft", dx=CELL, dy=CELL)
    wet = water > -999
    depth = np.clip(water - h, 0, 10) / 10
    wcol = np.stack([0.30 - 0.12 * depth, 0.52 - 0.12 * depth, 0.62 - 0.05 * depth], -1)
    shaded[wet] = 0.25 * shaded[wet] + 0.75 * wcol[wet]

    fig, ax = plt.subplots(figsize=(13, 13), dpi=110)
    ax.imshow(shaded, extent=(-EXTENT, EXTENT, EXTENT, -EXTENT), interpolation="bilinear")
    ax.contour(xs, xs, h, levels=np.arange(0, 130, 8), colors="k", linewidths=0.25, alpha=0.35)
    ax.add_patch(plt.Rectangle((-450, -450), 900, 900, fill=False, ec="white", lw=1.2, ls="--"))
    if res.get("trees"):
        t = np.array([(x, z, k) for x, z, _, _, k in res["trees"]])
        for k, c in ((0, "#2f4a22"), (1, "#1d3320"), (2, "#b48fd6")):
            m = t[:, 2] == k
            ax.scatter(t[m, 0], t[m, 1], s=7, c=c, edgecolors="none")
    for b in res.get("bridges", []):
        ax.plot([b["a"][0], b["b"][0]], [b["a"][1], b["b"][1]], color="#3b2a1a", lw=b["width"] / 2.2, solid_capstyle="butt")
    for name, role, (cx, cz), r, ph in SITES:
        is_d = role.startswith("H.D")
        ax.plot(cx, cz, "o", ms=7 if is_d else 5, mfc="#f3d27a" if is_d else "white", mec="k", mew=0.8)
        label = f"{name}\n{role}" if is_d else name
        ax.text(cx + 8, cz - 8, label, fontsize=8.5 if is_d else 7.5, color="white", weight="bold" if is_d else "normal",
                bbox=dict(boxstyle="round,pad=0.2", fc=(0, 0, 0, 0.45), ec="none"))
    ax.set_xlim(-EXTENT, EXTENT)
    ax.set_ylim(EXTENT, -EXTENT)
    ax.set_title(title, fontsize=13)
    ax.set_xlabel("x (studs, east →)")
    ax.set_ylabel("z (studs, south ↓)")
    fig.tight_layout()
    fig.savefig(path)
    plt.close(fig)


def export_npz(res, path: Path):
    np.savez_compressed(path, h=res["h"].astype(np.float32), water=res["water"].astype(np.float32),
                        mat=res["mat"].astype(np.uint8), extent=EXTENT, cell=CELL)


# Luau export: heights quantised to 1/16 stud in a 2-char alphabet (4096 levels
# from -40 to 216 studs), materials as one char, water level as one char
ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"


def falls_luau(option: str) -> str:
    f = falls_geometry(option)
    return (
        "\tfalls = { at = Vector3.new(%.1f, 0, %.1f), dir = Vector3.new(%.3f, 0, %.3f), top = %.1f, bottom = %.1f, width = %.1f },\n"
        % (f["x"], f["z"], f["dx"], f["dz"], f["top"], f["bottom"], f["width"])
    )


def landmarks_luau() -> str:
    rows = "".join("\t\t{ kind = %s, at = Vector3.new(%s, 0, %s) },\n" % (json.dumps(k), x, z) for k, x, z in LANDMARKS)
    return "\tlandmarks = {\n" + rows + "\t},\n"


def export_luau(res, path: Path, option: str):
    """Heights and water surfaces: 2 chars each, 1/16 stud from -40 (code 0 in
    water = dry). Materials: 1 char index into `materials`."""

    def q(v):
        return np.clip(np.round((v + 40) * 16), 1, 4095).astype(int)

    h = q(res["h"])
    w = np.where(res["water"] > -900, q(res["water"]), 0)
    enc2 = lambda row: "".join(ALPHA[v >> 6] + ALPHA[v & 63] for v in row)
    rows_h = [enc2(h[r]) for r in range(N)]
    rows_w = [enc2(w[r]) for r in range(N)]
    rows_m = ["".join(ALPHA[v] for v in res["mat"][r]) for r in range(N)]

    def block(rows):
        return "{\n" + "".join(f'\t\t"{s}",\n' for s in rows) + "\t}"

    bridges = "".join(
        "\t\t{ road = %s, a = Vector3.new(%s, 0, %s), b = Vector3.new(%s, 0, %s), width = %s },\n"
        % (json.dumps(b["road"]), b["a"][0], b["a"][1], b["b"][0], b["b"][1], b["width"])
        for b in res["bridges"]
    )
    trees = ";".join(f"{x},{z},{s},{k}" for x, z, _, s, k in res["trees"])
    sites = "".join(
        "\t\t{ name = %s, role = %s, at = Vector3.new(%s, 0, %s) },\n" % (json.dumps(nm), json.dumps(role), x, z)
        for nm, role, (x, z), _, _ in SITES
    )
    src = (
        "--!strict\n"
        f"-- GENERATED by tools/hollowmere/terrain.py ({REVISION}, option {option}). Do not edit by hand.\n"
        "-- Hollowmere H01 landscape. Rows run north (-z) to south, columns west to east, `cell` studs apart.\n"
        "-- heights / water: 2 chars per sample, value = (studs + 40) * 16 (water 0 = dry); material: 1 char.\n"
        "return table.freeze({\n"
        f'\trevision = "{REVISION}",\n\toption = "{option}",\n'
        f"\textent = {EXTENT},\n\tcell = {CELL},\n\tsize = {N},\n"
        f'\talphabet = "{ALPHA}",\n'
        f"\tmaterials = {{ {', '.join(json.dumps(m) for m in MATERIALS)} }},\n"
        "\ttints = {\n" + "".join(f"\t\t{k} = Color3.fromRGB({r}, {g}, {b}),\n" for k, (r, g, b) in TINTS.items()) + "\t},\n"
        f"\twaterColor = Color3.fromRGB({WATER_COLOR[0]}, {WATER_COLOR[1]}, {WATER_COLOR[2]}),\n"
        f"\tbridges = {{\n{bridges}\t}},\n"
        f"{falls_luau(option)}{landmarks_luau()}"
        f'\ttrees = "{trees}",\n'
        f"\tsites = {{\n{sites}\t}},\n"
        f"\theights = {block(rows_h)},\n"
        f"\tmaterial = {block(rows_m)},\n"
        f"\twater = {block(rows_w)},\n"
        "})\n"
    )
    path.write_text(src, encoding="utf-8")
    _luaufmt().format_files(path)


def _luaufmt():
    """tools/hollowmere/luaufmt.py, loaded by path (works under python -I): generated Luau must pass StyLua (CI)."""
    import importlib.util

    spec = importlib.util.spec_from_file_location("luaufmt", Path(__file__).resolve().parent / "luaufmt.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--option", default="A", choices=["A", "B"])
    ap.add_argument("--out", default="docs/production/hollowmere/H01")
    ap.add_argument("--luau", default=None)
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    res = generate(a.option)
    names = {"A": "Option A: river to a tidal estuary (sea harbor)", "B": "Option B: river into an inland mere (lake harbor)"}
    render_plan(res, out / f"plan_{a.option}.png", f"Hollowmere masterplan {REVISION} - {names[a.option]}")
    export_npz(res, out / f"terrain_{a.option}.npz")
    if a.luau:
        export_luau(res, Path(a.luau), a.option)
    h = res["h"]
    print(f"option {a.option}: h min {h.min():.1f} max {h.max():.1f}; water cells {(res['water'] > -999).sum()}")


if __name__ == "__main__":
    main()
