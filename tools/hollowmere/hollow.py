"""Hollowmere H01 v2 landscape generator: composition first.

Replaces terrain.py's method after the founder rejected H01-r9 (2026-12-05: "a generic
procedurally generated heightmap"). Reference study (VB04, VB01): the village sits where a
river leaves tiered uplands in a chain of cascades; broken, green-capped stone ledges rise
behind it toward high landmarks; layered depth: framing trees, village, forested slopes,
blue mountains. The name: a hollow holding a mere.

  1. macro landforms are authored: the hollow (bowl), tiered uplands whose ledges meander,
     break and soften, rim ridges with spurs running down to the mere, headlands, far
     mountains and the open sea, so the land never ends at a slab edge;
  2. domain warp + fbm give irregularity; stream-power erosion + hillslope diffusion give
     connected drainage, gullies and soft transitions;
  3. hydrography on top: the mere (two lobes, a narrows, the Old Oak islet), the river
     falling down the tiers in cascades, the outflow falls into the sea gorge;
  4. roads are routed by grade (directed Dijkstra): they wind, follow contours, switch back,
     then the terrain is graded to them;
  5. materials follow slope, height and strata; trees follow ecology with sightline
     corridors kept open from the viewpoints; placeholder massing shows landmark scale.

    python -I tools/hollowmere/hollow.py [--out DIR] [--luau DIR] [--quick]
"""

import argparse
import json
from pathlib import Path

import numpy as np
from matplotlib.path import Path as MPath
from scipy.ndimage import distance_transform_edt, gaussian_filter, label, map_coordinates
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

REVISION = "H01v2-r1"
EXTENT, CELL = 900, 4
N = 2 * EXTENT // CELL + 1
xs = np.linspace(-EXTENT, EXTENT, N)
X, Z = np.meshgrid(xs, xs)  # arrays are [row = z, col = x]; z grows south
SEA, MERE = 2.0, 12.0

MATERIALS = ["Grass", "LeafyGrass", "Ground", "Cobblestone", "Rock", "Basalt", "Limestone",
             "Sand", "Mud", "Sandstone", "Asphalt", "Snow", "Slate"]
M = {n: i for i, n in enumerate(MATERIALS)}
TINTS = {  # VB04: forest #334B30, foliage #77964F, stone #BCB383, timber #866248, sunlight #D3B17D
    "Grass": (122, 154, 78), "LeafyGrass": (86, 120, 60), "Ground": (138, 108, 76),
    "Cobblestone": (130, 120, 104), "Rock": (138, 130, 112), "Basalt": (56, 54, 62),
    "Limestone": (176, 168, 136), "Sand": (198, 182, 140), "Mud": (94, 82, 58),
    "Sandstone": (178, 162, 92), "Asphalt": (48, 72, 46), "Snow": (236, 240, 246),
    "Slate": (98, 102, 100),
}
WATER_COLOR = (60, 118, 124)


# ---------------------------------------------------------------- helpers
def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def smax(a, b, k=10.0):
    return 0.5 * (a + b + np.sqrt((a - b) ** 2 + k * k))


def fbm(scale, octaves=4, seed=0, shape=(N, N)):
    r = np.random.default_rng(seed)
    out, amp, tot, s = np.zeros(shape), 1.0, 0.0, scale
    for _ in range(octaves):
        g = gaussian_filter(r.standard_normal(shape), max(s / CELL, 0.6), mode="reflect")
        out += amp * g / (g.std() + 1e-9)
        tot += amp
        amp *= 0.5
        s /= 2
    return out / tot


def noise1d(x, scale, seed):
    r = np.random.default_rng(seed)
    g = gaussian_filter(r.standard_normal(N), scale / CELL, mode="reflect")
    g /= g.std() + 1e-9
    return np.interp(x, xs, g)


def catmull(P, n=24, closed=False):
    P = np.asarray(P, float)
    P = np.vstack([P[-1], P, P[0], P[1]]) if closed else np.vstack([P[0], P, P[-1]])
    out = []
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        out.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(P[-2][None])
    return np.vstack(out)


def resample(P, step=2.0):
    P = np.asarray(P, float)
    seg = np.hypot(np.diff(P[:, 0]), np.diff(P[:, 1]))
    s = np.concatenate([[0], np.cumsum(seg)])
    t = np.arange(0, s[-1], step)
    return np.column_stack([np.interp(t, s, P[:, k]) for k in range(P.shape[1])]), t


def sample(f, x, z, order=1):
    return map_coordinates(f, [np.atleast_1d((np.asarray(z) + EXTENT) / CELL),
                               np.atleast_1d((np.asarray(x) + EXTENT) / CELL)], order=order, mode="nearest")


def nearest(P, qx, qz):
    d, idx = cKDTree(P[:, :2]).query(np.column_stack([qx.ravel(), qz.ravel()]))
    return d.reshape(qx.shape), idx.reshape(qx.shape)


def blob(cx, cz, rx, rz, seed=0, wob=0.18):
    a = np.arctan2(Z - cz, X - cx)
    w = 1 + wob * noise1d((a / np.pi) * EXTENT, 140, seed)
    return np.sqrt(((X - cx) / rx) ** 2 + ((Z - cz) / rz) ** 2) / w


# ---------------------------------------------------------------- the composition
# Sites: (name, role, x, z, pad radius). Districts keep their stable ids (Contract 06).
SITES = [
    ("Market Street", "H.D01", 82, -208, 18), ("Village Square", "square", 40, -192, 16),
    ("Lantern Inn", "H.D06", -50, -204, 16), ("Town Hall", "H.D02", 128, -218, 20),
    ("Oswin Chapel", "H.D07", -152, -64, 16), ("Dusk Cemetery", "H.D08", -224, 96, 20),
    ("Barley Fields", "H.D03", 210, 10, 14), ("Reed Windmill", "H.D04", 182, 192, 12),
    ("Salt Harbor", "H.D05", 150, 388, 22), ("Bramblewood", "H.D09", -262, 214, 14),
    ("Blackstone Manor", "H.D10", -214, 384, 20), ("Old Mill", "mill", 52, -256, 10),
    ("Old Oak Shrine", "shrine", 70, -30, 8), ("Witch's Bog", "bog", -300, 166, 10),
    ("Bandit Hollow", "bandit", -392, 4, 18), ("Watchtower Hill", "tower", 334, -152, 9),
    ("Old Mine", "mine", 262, -392, 10), ("North Gate", "gate", -168, -586, 14),
]
SITE = {s[0]: s for s in SITES}

# the rim: named fells, spurs and saddles (x, z, crest height, half-width); smooth max.
# half-width >= ~1.7 x height keeps slopes walkable; spurs are steeper on purpose.
RIDGES = [
    [(-300, -480, 150, 240), (-380, -330, 128, 220), (-430, -200, 116, 210)],               # Greyback (NW)
    [(-400, -190, 108, 190), (-290, -140, 76, 120), (-210, -95, 56, 84), (-152, -64, 46, 56),
     (-122, -44, 28, 36)],                                                                  # chapel spur
    [(-480, -60, 126, 220), (-530, 80, 112, 210)],                                          # Hollow Fell (W)
    [(-470, 40, 100, 170), (-340, 72, 66, 112), (-250, 94, 47, 80), (-190, 108, 28, 52)],   # cemetery spur
    [(-510, 200, 108, 200), (-430, 262, 96, 180)],                                          # Bramble ridge (SW)
    [(-440, 320, 96, 170), (-320, 350, 80, 120), (-226, 384, 66, 80), (-176, 414, 50, 52),
     (-140, 440, 16, 40)],                                                                  # Blackstone headland
    [(-170, 300, 34, 80), (-70, 300, 46, 70), (-26, 330, 42, 40)],                          # south rim, west of the gap
    [(46, 330, 42, 40), (96, 306, 46, 70), (176, 300, 36, 80)],                             # south rim, east of the gap
    [(300, -470, 150, 240), (420, -360, 130, 220)],                                         # Old Mine fells (NE)
    [(430, -230, 112, 190), (380, -170, 100, 120), (336, -152, 118, 52), (296, -138, 88, 50)],  # watchtower crag
    [(250, -240, 62, 120), (132, -218, 42, 64)],                                            # town hall rise
    [(500, -60, 100, 230), (520, 120, 94, 220), (480, 260, 88, 200)],                       # Eastfold downs
    [(360, 10, 62, 160), (240, 24, 33, 110)],                                               # barley slope
    [(212, 200, 34, 60), (180, 192, 37, 48)],                                               # windmill knoll
    [(440, 280, 92, 180), (350, 330, 66, 120), (266, 386, 44, 70), (236, 436, 22, 50)],      # harbour headland
]
# the mere: an upper lobe below the village, a narrows, a broad reedy lower lobe
SHORE = [(-6, -112), (18, -110), (40, -100), (58, -104), (86, -88), (104, -66), (126, -44), (142, -18),
         (136, 6), (116, 20), (104, 42), (82, 50), (70, 70), (50, 82), (40, 96), (62, 104), (92, 104),
         (118, 118), (140, 132), (170, 150), (188, 178), (178, 206), (152, 216), (160, 240), (136, 254),
         (100, 258), (66, 270), (30, 266), (0, 278), (-36, 268), (-70, 262), (-110, 266), (-150, 256),
         (-176, 236), (-170, 208), (-146, 196), (-130, 170), (-108, 140), (-80, 124), (-54, 116), (-30, 104),
         (-16, 90), (-30, 70), (-58, 56), (-74, 30), (-104, 18), (-118, -6), (-112, -30), (-92, -48),
         (-86, -72), (-66, -92), (-38, -104)]
ISLET = (70, -30, 21)
# the coast (x, z of the shoreline): coves, headlands, the estuary mouth
COAST = [(-900, 330), (-700, 362), (-560, 340), (-470, 392), (-400, 372), (-320, 412), (-250, 450),
         (-190, 456), (-130, 424), (-70, 404), (-22, 398), (30, 398), (76, 404), (104, 388), (136, 380), (172, 382),
         (204, 404), (244, 456), (292, 444), (360, 402), (460, 384), (600, 360), (760, 344), (900, 330)]
ISLANDS = [(-252, 488, 11, 26), (-216, 506, 7, 18), (-290, 470, 8, 20), (430, 650, 70, 46), (-600, 620, 90, 70),
           (120, 720, 40, 30)]  # (x, z, radius, height)
TIER_RAMPS = {1: [-130, 172], 2: [-196, 140], 3: [-150, 232], 4: [-168, 282]}
# river (north -> mere) and the outflow (mere -> sea)
RIVER = [(92, -720), (74, -660), (82, -600), (64, -540), (46, -470), (34, -400), (40, -330),
         (26, -284), (30, -236), (22, -212), (8, -190), (14, -164), (-6, -136), (-2, -104)]
FALLS = [(-545, 126), (-462, 100), (-372, 80), (-282, 58), (-128, 24)]  # (z, level above the fall)
RIVER_TAIL = 12.0
OUTFLOW = [(22, 262), (30, 290), (14, 312), (8, 336), (12, 364), (4, 400), (2, 430)]
TIERS = [(-120, 22, 70), (-282, 34, 8), (-372, 22, 10), (-462, 20, 12), (-545, 28, 14)]  # (z at river, riser, width)

# viewpoints and what must stay visible from them (sightline corridors)
VIEWS = [
    ((40, -192, 6), [(36, -300, 40), (-152, -64, 60), (70, -30, 30), (4, 362, 44), (128, -218, 50)]),
    ((-152, -64, 6), [(70, -30, 30), (40, -192, 34), (182, 192, 50), (-214, 384, 80)]),
    ((334, -152, 8), [(40, -192, 34), (70, -30, 30), (182, 192, 50)]),
    ((182, 192, 6), [(-214, 384, 80), (70, -30, 30), (4, 362, 44)]),
    ((-40, -470, 6), [(40, -192, 34), (70, -30, 30)]),
]


# ---------------------------------------------------------------- macro form
def macro():
    wx = X + 50 * fbm(260, 3, 11) + 14 * fbm(70, 2, 12)
    wz = Z + 50 * fbm(260, 3, 13) + 14 * fbm(70, 2, 14)
    rr = np.sqrt((wx / 360) ** 2 + ((wz - 60) / 330) ** 2)
    h = 8 + 46 * smoothstep(0.45, 1.5, rr) ** 1.3

    # tiered uplands: ledges meander, break into cliffs and soften into ramps, and dissolve
    # into the fells at both ends
    up = np.full_like(h, 4.0)
    for k, (zr, riser, sharp) in enumerate(TIERS):
        xr = np.interp(zr, [p[1] for p in RIVER], [p[0] for p in RIVER])
        curve = lambda x: 46 * np.sin(x / 140 + k * 1.7) + 30 * noise1d(x, 70, 40 + k)
        zc = zr + curve(wx) - curve(np.array([xr]))[0]
        width = sharp + 26 * smoothstep(-0.4, 1.2, noise1d(wx, 60, 60 + k))
        for xm in TIER_RAMPS.get(k, []):
            width = width + 95 * np.exp(-((wx - xm) / 42) ** 2)
        if k:
            width = np.where(np.abs(X - xr) < 40, np.minimum(width, sharp + 4), width)
        fade = smoothstep(520, 330, np.abs(wx)) if k else 1.0
        up += riser * fade * smoothstep(width / 2, -width / 2, wz - zc)
    up += 0.03 * np.maximum(-260 - Z, 0)
    h = smax(h, up, 6)

    # the fells, spurs and headlands
    for R in RIDGES:
        P, _ = resample(catmull(R, 20), 2.0)
        d, idx = nearest(P, wx, wz)
        h = smax(h, P[idx, 2] * np.exp(-2.1 * (d / P[idx, 3]) ** 2), 9)

    # the far ring: rolling forested hills all round, mountains to the north with a glacial
    # valley for the river and a saddle for the North Gate road
    ro = np.sqrt((wx / 640) ** 2 + ((wz + 40) / 610) ** 2)
    rolling = np.clip(1 - 0.6 * np.abs(fbm(200, 4, 23)), 0, 1) ** 1.5
    outer = smoothstep(0.95, 1.45, ro) * (50 + 130 * rolling) * (1 - smoothstep(240, 460, Z))
    h = smax(h, h * 0 + outer + 20 * smoothstep(0.95, 1.45, ro), 12)
    Pr, _ = resample(catmull(RIVER, 20), 4.0)
    dr, _ = nearest(Pr, X, Z)
    valley = smoothstep(170, 50, dr)
    saddle = smoothstep(90, 20, np.abs(wx + 168))
    ridged = np.clip(1 - 0.6 * np.abs(fbm(220, 4, 21)), 0, 1) ** 2.2
    north = smoothstep(-560, -800, Z) * (40 + 150 * ridged) * (1 - 0.8 * valley) * (1 - 0.7 * saddle)
    h += north

    # hollows: Bandit Hollow basin, Witch's Bog kettle
    for cx, cz, rx, rz, dep in [(-392, 4, 62, 50, 34), (-300, 166, 40, 32, 9)]:
        b = blob(cx, cz, rx, rz, abs(int(cx)))
        h -= dep * smoothstep(1.2, 0.35, b)

    # the coast: coves and headlands; sea stacks and islands for depth
    C = catmull(COAST, 12)
    zc = np.interp(X[0], C[:, 0], C[:, 1])[None, :] + 14 * fbm(50, 2, 33)
    sd = Z - zc
    beach = np.clip(smoothstep(140, 40, np.hypot(X - 150, Z - 404)) + 0.8 * smoothstep(150, 50, np.hypot(X + 470, Z - 392))
                    + 0.7 * smoothstep(120, 40, np.hypot(X - 470, Z - 384)) + 0.35 * smoothstep(-0.2, 1.0, fbm(160, 2, 34)), 0, 1)
    cliff = smoothstep(130, 40, np.hypot(X + 210, Z - 420)) + smoothstep(110, 30, np.hypot(X - 262, Z - 440))
    beach = beach * (1 - np.clip(cliff, 0, 1))
    h = h - 100 * smoothstep(-26 - 50 * beach, 50 + 230 * beach, sd)
    for cx, cz, r, ht in ISLANDS:
        b = blob(cx, cz, r, r * 0.8, abs(cx) + 7, 0.3)
        h = np.where(b < 1.6, smax(h, ht * smoothstep(1.4, 0.2, b) ** 0.7 - 6 * (1 - smoothstep(1.4, 0.2, b)), 4), h)

    # detail: stronger on hills, calm on the hollow floor
    hill = smoothstep(18, 70, h)
    h += (2.2 + 6 * hill) * fbm(80, 4, 41) + 1.2 * fbm(22, 2, 42)
    return h


def erode(h, iters=36, k=0.0045, m=0.5, diffuse=0.12):
    n = h.shape[0]
    offs = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
    dist = np.array([1.4142, 1, 1.4142, 1, 1, 1.4142, 1, 1.4142]) * CELL
    iy, ix = np.indices(h.shape)
    dys = np.array([o[0] for o in offs])
    dxs = np.array([o[1] for o in offs])
    for it in range(iters):
        pad = np.pad(h, 1, mode="edge")
        drops = np.stack([(h - pad[1 + dy:1 + dy + n, 1 + dx:1 + dx + n]) / dist[q]
                          for q, (dy, dx) in enumerate(offs)])
        q = drops.argmax(0)
        s = drops.max(0)
        rec = (np.clip(iy + dys[q], 0, n - 1) * n + np.clip(ix + dxs[q], 0, n - 1)).ravel()
        rec[(s <= 0).ravel()] = -1
        A = np.ones(n * n)
        for i in np.argsort(-h, axis=None):
            r = rec[i]
            if r >= 0:
                A[r] += A[i]
        cut = k * (A.reshape(h.shape) * CELL * CELL) ** m * np.clip(s, 0, 1.2)
        cut *= h > SEA + 1
        h = h - np.minimum(cut, 3.0)
        lap = gaussian_filter(h, 1.0) - h
        h = h + diffuse * lap
    return h


# ---------------------------------------------------------------- hydrography
def river_levels(P):
    lv = np.empty(len(P))
    for i, (x, z) in enumerate(P[:, :2]):
        lvl = RIVER_TAIL
        for zf, above in FALLS:
            if z < zf:
                lvl = above
                break
        if z < -600:
            lvl = 126 + 14 * np.floor((-600 - z) * 0.3 / 14)
        lv[i] = lvl
    return lv


def hydro(h, quick=False):
    water = np.full_like(h, -999.0)
    falls = []
    # the mere
    S, sl = resample(catmull(SHORE, 16, closed=True), 2.0)
    tang = np.gradient(S, axis=0)
    nrm = np.column_stack([tang[:, 1], -tang[:, 0]]) / (np.hypot(tang[:, 0], tang[:, 1])[:, None] + 1e-9)
    wob = np.interp(sl, xs + EXTENT, gaussian_filter(np.random.default_rng(17).standard_normal(N), 2.2)) * 14
    S = S + nrm * wob[:, None]
    inside = MPath(S).contains_points(np.column_stack([X.ravel(), Z.ravel()])).reshape(X.shape)
    ix, iz, ir = ISLET
    isl = blob(ix, iz, ir, ir * 0.8, 5, 0.2) < 1.0
    lake = inside & ~isl
    din = distance_transform_edt(lake) * CELL
    dout = distance_transform_edt(~lake) * CELL
    h = np.where(lake, np.minimum(h, MERE - np.minimum(1.2 + din * 0.15, 10)), h)
    steep = smoothstep(60, 20, np.hypot(X + 130, Z + 46)) + smoothstep(50, 16, np.hypot(X + 160, Z - 150)) * 0.6
    shore_w = smoothstep(46, 0, dout) * (1 - 0.85 * np.clip(steep, 0, 1)) * ~lake
    h = h * (1 - shore_w) + np.minimum(h, MERE + 0.6 + dout * 0.16 + 0.004 * dout ** 2) * shore_w
    h = np.where(~lake & (dout < 24), np.maximum(h, MERE + 0.5), h)
    r = np.hypot((X - ix) / ir, (Z - iz) / (ir * 0.8))
    h = np.where(isl, np.maximum(h, MERE + 1.0 + 6.5 * np.clip(1 - r ** 2, 0, 1)), h)
    water[lake] = MERE

    # rivers: inflow down the tiers, outflow to the sea
    for pts, tail_level, widths in [(RIVER, None, (6.5, 9.5)), (OUTFLOW, SEA, (9.0, 26.0))]:
        P, s = resample(catmull(pts, 24), 2.0)
        if tail_level is None:
            lv = river_levels(P)
            hw = np.where(P[:, 1] > -300, widths[1], widths[0]) * (1 + 0.28 * np.interp(s, xs + EXTENT, gaussian_filter(np.random.default_rng(3).standard_normal(N), 6) * 3))
        else:
            lv = np.where(P[:, 1] < 328, MERE, SEA)
            hw = widths[0] + (widths[1] - widths[0]) * smoothstep(330, 470, P[:, 1])
        drops = np.nonzero(np.diff(lv) < -0.5)[0]
        for di in drops:
            near = np.abs(s - s[di]) < 30
            down = (s > s[di]) & (s - s[di] < 26)
            hw = np.where(down, hw * (1 + 0.8 * np.exp(-((s - s[di] - 9) / 9) ** 2)), hw)
            a, b = P[max(di - 2, 0)], P[min(di + 2, len(P) - 1)]
            falls.append(dict(x=float(P[di, 0]), z=float(P[di, 1]), dx=float(b[0] - a[0]), dz=float(b[1] - a[1]),
                              top=float(lv[di]), bottom=float(lv[di + 1]), width=float(2 * hw[di] + 2)))
            del near
        d, idx = nearest(P, X, Z)
        L, W = lv[idx], hw[idx]
        gorge = np.zeros(len(P))
        for di in drops:
            gorge = np.maximum(gorge, np.exp(-((s - s[di]) / 60) ** 2))
        gorge = np.maximum(gorge, (P[:, 1] < -300).astype(float) * 0.7)
        bs = 0.3 + 1.6 * gorge[idx]
        reach = d < W + 90
        chan = d < W
        bed = L - (1.4 + 3.2 * np.clip(1 - (d / np.maximum(W, 1)) ** 2, 0, 1))
        h = np.where(chan, np.minimum(h, bed), h)
        cone = L + 1.2 + (d - W) * bs
        h = np.where(reach & ~chan, np.minimum(h, np.maximum(cone, L + 1.0)), h)
        h = np.where((d >= W) & (d < W + 5), np.maximum(h, L + 0.9), h)
        wet = (d < W + 1.0) & (L - h < 7.5)  # no hanging water columns below a fall lip
        water = np.where(wet & (L > water), L, water)

    # the sea: everything low and connected to the south edge
    low = h < SEA - 0.2
    lab, _ = label(low)
    sea_ids = np.unique(lab[-1][lab[-1] > 0])
    sea = np.isin(lab, sea_ids)
    water = np.where(sea, np.maximum(water, SEA), water)
    h = np.where(sea, np.minimum(h, SEA - 1.5 - 0.06 * distance_transform_edt(sea) * CELL), h)
    h = np.maximum(h, -38)
    return h, water, lake, isl, sea, falls


# ---------------------------------------------------------------- sites and roads
def pads(h):
    base = gaussian_filter(h, 5)
    for name, role, x, z, r in SITES:
        d = np.hypot(X - x, Z - z)
        t = float(sample(base, x, z)[0])
        w = smoothstep(r + 16, r * 0.7, d)
        h = h * (1 - w) + t * w
    return h


BRIDGES = [  # (name, centre x, z, direction x, z, style)
    ("Village Bridge", 13, -186, 1, 0.1, "stone"), ("Mill Footbridge", 34, -238, 1, -0.3, "wood"),
    ("Narrows Causeway", 2, 86, 1, 0.04, "causeway"), ("Oak Footbridge", 106, -36, 1, -0.2, "wood"),
    ("Weir Bridge", 19, 282, 1, 0.1, "stone"), ("Sea Bridge", 4, 362, 1, 0.0, "high"),
]

ROADS = [  # (a, b, half-width, kind) kind: street (cobble) | road | track
    ("Village Square", "Market Street", 6, "street"), ("Market Street", "Town Hall", 5, "street"),
    ("Village Square", "Village Bridge:E", 5, "street"), ("Village Bridge:W", "Lantern Inn", 5, "street"),
    ("Village Square", "Mill Footbridge:E", 3.5, "street"), ("Mill Footbridge:E", "Old Mill", 3.5, "street"),
    ("Lantern Inn", "North Gate", 4.5, "road"), ("Town Hall", "Watchtower Hill", 3.5, "track"),
    ("Market Street", "Old Mine", 4, "road"), ("Lantern Inn", "Oswin Chapel", 4.5, "road"),
    ("Oswin Chapel", "Dusk Cemetery", 3.5, "track"), ("Town Hall", "Barley Fields", 4.5, "road"),
    ("Barley Fields", "Narrows Causeway:E", 4, "road"), ("Narrows Causeway:W", "Dusk Cemetery", 4, "road"),
    ("Barley Fields", "Reed Windmill", 4, "road"), ("Reed Windmill", "Weir Bridge:E", 4, "road"),
    ("Weir Bridge:W", "Bramblewood", 4, "road"), ("Bramblewood", "Witch's Bog", 3, "track"),
    ("Dusk Cemetery", "Bramblewood", 3.5, "track"), ("Bramblewood", "Blackstone Manor", 4, "road"),
    ("Blackstone Manor", "Sea Bridge:W", 4, "road"), ("Sea Bridge:E", "Salt Harbor", 4, "road"),
    ("Salt Harbor", "Reed Windmill", 4, "road"), ("Dusk Cemetery", "Bandit Hollow", 3, "track"),
    ("Barley Fields", "Oak Footbridge:E", 3, "track"),
]


def bridge_ends(h, water):
    out = {}
    for name, cx, cz, dx, dz, style in BRIDGES:
        u = np.array([dx, dz]) / np.hypot(dx, dz)
        ends = []
        for sgn in (-1, 1):
            t, dry = 0.0, 0
            while t < 140:
                t += 2
                px, pz = cx + sgn * u[0] * t, cz + sgn * u[1] * t
                wet = sample(water, px, pz, 0)[0] > -900
                dry = 0 if wet else dry + 1
                if dry >= 3:
                    break
            t += 3
            ends.append((cx + sgn * u[0] * t, cz + sgn * u[1] * t))
        a, b = ends
        ha, hb = float(sample(h, *a)[0]), float(sample(h, *b)[0])
        wl = float(max(sample(water, cx, cz, 0)[0], SEA))
        out[name] = dict(name=name, style=style, a=a, b=b, ha=ha, hb=hb, water=wl)
        out[name + ":W"], out[name + ":E"] = a, b
    return out


def route_all(h, water, ends):
    n = N
    hs = gaussian_filter(h, 1.2)
    flat = hs.ravel()
    wet = (water > -900).ravel()
    near_w = (distance_transform_edt(water <= -900) * CELL < 7).ravel()
    idx = np.arange(n * n).reshape(n, n)
    src, dst, ln = [], [], []
    for dy, dx in [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]:
        a = idx[max(0, -dy):n - max(0, dy), max(0, -dx):n - max(0, dx)]
        b = idx[max(0, dy):n + min(0, dy), max(0, dx):n + min(0, dx)]
        src.append(a.ravel())
        dst.append(b.ravel())
        ln.append(np.full(a.size, CELL * np.hypot(dy, dx)))
    src, dst, ln = np.concatenate(src), np.concatenate(dst), np.concatenate(ln)
    g = np.abs(flat[dst] - flat[src]) / ln
    meander = (1 + 0.9 * smoothstep(-0.6, 1.6, fbm(70, 3, 55))).ravel()  # invisible obstacles: roads bend
    base_w = ln * (1 + 22 * g ** 2 + 2600 * np.maximum(g - 0.15, 0) ** 2) * 0.5 * (meander[src] + meander[dst])
    base_w = base_w * np.where(near_w[dst], 1.6, 1.0) + np.where(wet[dst] | wet[src], 1e6, 0)
    onroad = np.zeros(n * n, bool)
    roads = []

    def pos(key):
        if key in SITE:
            return SITE[key][2], SITE[key][3]
        return ends[key]

    def cell(p):
        return int(round((p[1] + EXTENT) / CELL)) * n + int(round((p[0] + EXTENT) / CELL))

    for a, b, hw, kind in ROADS:
        w = base_w * np.where(onroad[src] & onroad[dst], 0.45, 1.0)
        G = csr_matrix((w, (src, dst)), shape=(n * n, n * n))
        ca, cb = cell(pos(a)), cell(pos(b))
        _, pred = dijkstra(G, directed=True, indices=ca, return_predecessors=True)
        path, c = [cb], cb
        while c != ca and c >= 0:
            c = pred[c]
            path.append(c)
        if path[-1] != ca:
            print("  no route", a, "->", b)
            continue
        path = path[::-1]
        onroad[path] = True
        pts = np.column_stack([xs[np.array(path) % n], xs[np.array(path) // n]])
        pts[0], pts[-1] = pos(a), pos(b)
        for _ in range(3):  # Chaikin: soft curves, not grid steps
            q = 0.75 * pts[:-1] + 0.25 * pts[1:]
            r = 0.25 * pts[:-1] + 0.75 * pts[1:]
            pts = np.vstack([pts[:1], np.column_stack([q, r]).reshape(-1, 2), pts[-1:]])
        P, _ = resample(pts, 3.0)
        if len(P) > 12:
            Q = gaussian_filter(P, (4, 0), mode="nearest")
            Q[:3], Q[-3:] = P[:3], P[-3:]
            P = Q
        roads.append(dict(a=a, b=b, hw=hw, kind=kind, pts=P))
    return roads


def grade_roads(h, roads):
    allp, prof, wid, kind = [], [], [], []
    for r in roads:
        P = r["pts"]
        pr = gaussian_filter(sample(h, P[:, 0], P[:, 1]), 5, mode="nearest")
        allp.append(P)
        prof.append(pr)
        wid.append(np.full(len(P), r["hw"]))
        kind.append(np.full(len(P), {"street": 2, "road": 1, "track": 0}[r["kind"]]))
    P, pr, wd, kd = np.vstack(allp), np.concatenate(prof), np.concatenate(wid), np.concatenate(kind)
    d, idx = nearest(P, X, Z)
    W = wd[idx]
    w = smoothstep(W + 7, W * 0.8, d)
    h = h * (1 - w) + pr[idx] * w
    return h, d, W, kd[idx]


# ---------------------------------------------------------------- surface
def materials(h, water, lake, sea, rd, rw, rk, quick=False):
    gz, gx = np.gradient(h, CELL)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    n1, n2 = fbm(60, 3, 71), fbm(25, 2, 72)
    mat = np.full(h.shape, M["Grass"], np.int8)
    lush = (fbm(140, 3, 73) + 0.5 * n2 > 0.15) | (h < MERE + 8)
    mat[lush] = M["LeafyGrass"]
    ro = np.sqrt((X / 640) ** 2 + ((Z + 40) / 610) ** 2) + 0.12 * n1
    forest_floor = (ro > 1.1) & (h > 22)
    mat[forest_floor & (slope < 34)] = M["Asphalt"]
    # strata on steep ground: warm limestone bands with darker rock courses (VB04 ledges)
    steep = slope > 36 + 4 * n1
    band = np.floor((h + 2.5 * n2) / 4.5).astype(int) % 4
    mat[steep] = np.where(band[steep] == 2, M["Limestone"], M["Rock"])  # Studio repeats the strata on exposed faces
    high = (h > 150) & steep
    mat[high] = np.where(band[high] % 2 == 0, M["Rock"], M["Slate"])
    mat[(h > 248 + 14 * n1) & (slope < 42)] = M["Snow"]
    # Blackstone: basalt crag
    bk = (np.hypot(X + 214, Z - 384) < 120 + 25 * n1) & ((slope > 24) | (h < 30))
    mat[bk] = M["Basalt"]
    # water margins
    dw = distance_transform_edt(water <= -900) * CELL
    beach = (dw < 5 + 4 * n2) & (h < np.where(sea, SEA + 3.5, MERE + 1.4)) & (slope < 22)
    mat[beach] = M["Sand"]
    wetrock = (dw < 6) & (slope > 26)
    mat[wetrock] = M["Slate"]
    reeds = (smoothstep(1.2, 0.6, blob(136, 196, 46, 34, 9)) > 0.5) | (smoothstep(1.2, 0.5, blob(-300, 166, 44, 36, 8)) > 0.5) | (smoothstep(1.2, 0.6, blob(-8, -112, 40, 22, 10)) > 0.5)
    mat[reeds & (h < MERE + 4)] = M["Mud"]
    # roads
    on = rd < rw
    mat[on & (rk == 2)] = M["Cobblestone"]
    mat[on & (rk < 2)] = M["Ground"]
    sq = np.hypot(X - 40, Z + 192) < 16
    mat[sq] = M["Cobblestone"]
    bed = (water > -900) & (h < water - 0.5)
    mat[bed & lake] = M["Sand"]
    mat[bed & ~lake & ~sea] = M["Slate"]
    return mat, slope


def fields(h, slope, mat, rd, rw, water):
    rng = np.random.default_rng(91)
    region = (blob(222, 24, 128, 150, 3, 0.1) < 1) & (slope < 11) & (rd > rw + 2) & (water <= -900)
    region &= mat != M["Sand"]
    seeds = np.column_stack([rng.uniform(100, 350, 60), rng.uniform(-130, 170, 60)])
    d, idx = cKDTree(seeds).query(np.column_stack([X.ravel(), Z.ravel()]))
    idx = idx.reshape(X.shape)
    crop = rng.choice([M["Sandstone"], M["Sandstone"], M["Grass"], M["LeafyGrass"], M["Sandstone"]], len(seeds))
    mat = np.where(region, crop[idx], mat)
    edge = np.zeros_like(region)
    edge[1:, :] |= idx[1:, :] != idx[:-1, :]
    edge[:, 1:] |= idx[:, 1:] != idx[:, :-1]
    return mat, region, edge & region


# ---------------------------------------------------------------- vegetation
def trees(h, slope, water, lake, sea, rd, rw, field, hedge, quick=False):
    rng = np.random.default_rng(5)
    dw = distance_transform_edt(water <= -900) * CELL
    n = fbm(110, 3, 81) + 0.55 * fbm(36, 2, 82)
    bias = np.zeros_like(h)
    bias += 0.45 * smoothstep(14, 32, slope) * smoothstep(48, 36, slope)   # wooded slopes
    bias += 0.35 * smoothstep(40, 80, h)                                     # rims and ledges
    bias -= 0.5 * smoothstep(30, 14, h) * smoothstep(80, 20, dw)            # open shore meadows
    bram = smoothstep(1.3, 0.6, blob(-262, 214, 110, 90, 4))
    bias += 1.1 * bram
    bias -= 1.2 * smoothstep(1.3, 0.8, blob(40, -205, 150, 80, 6))           # village core open
    bias -= 0.9 * smoothstep(1.2, 0.8, blob(-224, 96, 50, 40, 7))            # cemetery lawn
    bias -= 1.4 * smoothstep(1.25, 0.8, blob(150, 384, 80, 44, 12))          # harbour front open to the sea
    glade = smoothstep(0.35, 0.9, fbm(150, 2, 84))
    dens = smoothstep(0.1, 0.6, n + bias - 0.22 - 0.7 * glade)
    dens += 0.28 * smoothstep(30, 10, dw) * smoothstep(4, 10, dw) * ~sea    # riverside / lakeside groves
    dens *= (slope < 44) & (dw > 4) & (rd > rw + 3) & ~field & (h > SEA + 1.5)
    dens *= smoothstep(260, 190, h)
    for (name, role, x, z, r) in SITES:
        dens *= np.clip(np.hypot(X - x, Z - z) / (r + 10), 0, 1) ** 2 > 0.6
    far = np.maximum(np.abs(X), np.abs(Z + 60)) > 620
    dens *= np.where(far, 0.35, 1.0)

    cand = 60000 if quick else 420000
    px, pz = rng.uniform(-EXTENT + 10, EXTENT - 10, cand), rng.uniform(-EXTENT + 10, EXTENT - 10, cand)
    pd = sample(dens, px, pz)
    keep = rng.random(cand) < pd
    px, pz, pd = px[keep], pz[keep], pd[keep]
    out, grid = [], {}

    def ok(x, z, r):
        gx, gz = int(x // 16), int(z // 16)
        for a in range(gx - 2, gx + 3):
            for b in range(gz - 2, gz + 3):
                for (qx, qz, qr) in grid.get((a, b), ()):
                    if (qx - x) ** 2 + (qz - z) ** 2 < (0.5 * (r + qr)) ** 2:
                        return False
        return True

    def put(x, z, r, s, k):
        grid.setdefault((int(x // 16), int(z // 16)), []).append((x, z, r))
        out.append((x, z, s, k))

    # hedgerows along field parcel edges
    hz, hx = np.nonzero(hedge)
    sel = rng.permutation(len(hx))
    for i in sel:
        x, z = xs[hx[i]], xs[hz[i]]
        if ok(x, z, 4.5):
            put(x, z, 4.5, rng.uniform(0.55, 0.8), 5)
    lone = [(-6, -150), (96, -150), (-96, -170), (150, -110), (-60, -110), (164, -40), (-176, 20),
            (258, 112), (60, 150), (-90, 300), (300, 220), (-20, -250)]
    for x, z in lone:
        put(x, z, 14, rng.uniform(1.35, 1.6), 0)
    for x, z, d in zip(px, pz, pd):
        far_t = max(abs(x), abs(z + 60)) > 620
        r = (24 - 15 * d) * (1.6 if far_t else 1.0)
        if not ok(x, z, r):
            continue
        hh = float(sample(h, x, z)[0])
        b = float(sample(bram, x, z)[0])
        if hh > 92 or z < -330 or (hh > 62 and rng.random() < 0.55):
            k = 1
        elif b > 0.5:
            k = 2 if rng.random() < 0.09 else 3
        else:
            k = 2 if rng.random() < 0.03 else 0
        s = rng.uniform(0.85, 1.3) * (1.5 if far_t else 1.0)
        put(x, z, r, s, k)
    for x, z in [(-238, 84), (-210, 112), (-246, 108), (-202, 80)]:
        put(x, z, 6, rng.uniform(0.9, 1.1), 4)

    T = np.array(out)
    th = sample(h, T[:, 0], T[:, 1])
    top = th + np.where(T[:, 3] == 1, 24, 19) * T[:, 2]
    keep = np.ones(len(T), bool)
    for (ex, ez, eh), targets in VIEWS:
        e = np.array([ex, ez, float(sample(h, ex, ez)[0]) + eh])
        for tx, tz, tH in targets:
            t = np.array([tx, tz, float(sample(h, tx, tz)[0]) + tH * 0.6])
            v = t[:2] - e[:2]
            L = np.hypot(*v)
            u = ((T[:, 0] - e[0]) * v[0] + (T[:, 1] - e[1]) * v[1]) / L ** 2
            px_, pz_ = e[0] + u * v[0], e[1] + u * v[1]
            dist = np.hypot(T[:, 0] - px_, T[:, 1] - pz_)
            line = e[2] + u * (t[2] - e[2])
            block = (u > 0.03) & (u < 0.97) & (dist < 7 + 0.05 * u * L) & (top > line - 3)
            keep &= ~block
    return T[keep], th[keep]


# ---------------------------------------------------------------- placeholder massing
COLORS = [(214, 202, 178), (122, 92, 80), (92, 70, 54), (150, 140, 124), (70, 66, 74), (236, 232, 220),
          (110, 116, 140), (170, 150, 110), (64, 92, 58), (176, 146, 210), (100, 84, 64)]
# 0 plaster, 1 roof clay, 2 timber, 3 stone, 4 dark stone, 5 white, 6 slate roof, 7 thatch, 8 leaf, 9 lilac, 10 bark


def massing(h, bridges, falls):
    B = []

    def ground(x, z, r=4):
        a = np.array([-r, 0, r], float)
        gx, gz = np.meshgrid(a, a)
        return float(np.min(sample(h, x + gx.ravel(), z + gz.ravel())))

    def blk(shape, x, y, z, sx, sy, sz, yaw=0.0, col=0, tilt=0.0, solid=1):
        B.append((shape, round(x, 1), round(y, 1), round(z, 1), round(sx, 1), round(sy, 1), round(sz, 1),
                  round(yaw, 3), col, round(tilt, 3), solid))

    def house(x, z, w, d, hgt, yaw, wall=0, roof=6, y=None):
        y = ground(x, z, max(w, d) / 2) - 1 if y is None else y
        blk("B", x, y + hgt / 2, z, w, hgt, d, yaw, wall)
        rh = d * 0.45
        c, s = np.cos(yaw), np.sin(yaw)
        for side in (-1, 1):
            ox, oz = s * side * d / 4, c * side * d / 4
            blk("W", x + ox, y + hgt + rh / 2, z + oz, w + 1.2, rh, d / 2 + 0.6, yaw + (np.pi if side > 0 else 0), roof)

    # village: Market Street climbs east from the square toward the Town Hall
    for i, (x, z, yaw) in enumerate([(56, -176, 0.15), (70, -182, 0.2), (86, -190, 0.25), (102, -198, 0.3),
                                     (60, -224, 0.1), (76, -228, 0.2), (94, -232, 0.3), (24, -214, 1.5),
                                     (28, -168, 1.4), (110, -238, 0.35)]):
        house(x, z, 11, 9, 9 + (i % 3) * 3, yaw, 0, 6 if i % 2 else 1)
    for x, z, yaw in [(-30, -176, -0.2), (-24, -222, 0.1), (-74, -184, -0.3), (-70, -228, 0.2)]:
        house(x, z, 10, 9, 9, yaw, 0, 7)
    house(-50, -204, 24, 12, 13, -0.1, 2, 1)                                   # Lantern Inn
    gy = ground(128, -218, 10) - 1
    house(128, -218, 30, 16, 15, 0.25, 3, 6, gy)                              # Town Hall
    blk("B", 116, gy + 17, -222, 8, 34, 8, 0.25, 3)
    blk("B", 116, gy + 36, -222, 5, 5, 5, 0.25, 6)
    house(54, -258, 12, 10, 10, 1.2, 2, 7)                                    # Old Mill
    my = ground(44, -256, 2)
    blk("C", 44, my + 7, -256, 3, 14, 14, 1.2 + np.pi / 2, 2, 0, 1)            # mill wheel (axis along the house)
    # chapel on its promontory
    cy = ground(-152, -64, 8) - 1
    house(-152, -64, 12, 26, 14, 0.6, 3, 6, cy)
    blk("B", -146, cy + 19, -76, 8, 38, 8, 0.6, 3)
    blk("B", -146, cy + 44, -76, 4.5, 12, 4.5, 0.6, 6)
    # cemetery stones
    rng = np.random.default_rng(3)
    for _ in range(18):
        x, z = -224 + rng.uniform(-18, 18), 96 + rng.uniform(-14, 14)
        blk("B", x, ground(x, z, 1) + 1.4, z, 2.2, 3.2, 0.7, rng.uniform(-0.3, 0.3), 3, rng.uniform(-0.12, 0.12), 1)
    # windmill
    wy = ground(182, 192, 5) - 1
    blk("C", 182, wy + 14, 192, 28, 14, 14, 0, 0, np.pi / 2)
    blk("W", 182, wy + 31, 192, 10, 6, 14, 2.4, 7)
    for r in (0.8, -0.8):
        blk("B", 182 - 6 * np.sin(2.4), wy + 30, 192 - 6 * np.cos(2.4) * -1, 2, 44, 1, 2.4, 5, r, 0)
    # watchtower
    ty = ground(334, -152, 4) - 1
    blk("B", 334, ty + 16, -152, 9, 32, 9, 0.3, 3)
    blk("B", 334, ty + 33.5, -152, 13, 3, 13, 0.3, 4)
    # Blackstone Manor on the crag
    by = ground(-214, 384, 10) - 1
    house(-214, 384, 34, 18, 18, 0.4, 4, 6, by)
    blk("B", -232, by + 24, 374, 12, 48, 12, 0.4, 4)
    blk("B", -232, by + 50, 374, 7, 8, 7, 0.4, 6)
    house(-196, 400, 14, 12, 14, 1.9, 4, 6, by)
    # Salt Harbor: houses down to the water, a pier, the lighthouse on the headland
    for x, z, yaw in [(132, 376, 0.2), (148, 370, 0.1), (166, 376, -0.1), (140, 396, 0.3), (176, 392, -0.2)]:
        house(x, z, 10, 9, 9, yaw, 0, 1)
    blk("B", 156, SEA + 1.2, 430, 6, 1.4, 52, 0.05, 2)
    ly = ground(262, 404, 3) - 1
    blk("C", 262, ly + 15, 404, 30, 8, 8, 0, 5, np.pi / 2)
    blk("B", 262, ly + 31.5, 404, 6, 3, 6, 0, 1)
    # North Gate astride the pass road
    ny = ground(-168, -586, 8) - 1
    for ox in (-12, 12):
        blk("B", -168 + ox, ny + 13, -586, 9, 26, 9, 0, 3)
    blk("B", -168, ny + 22, -586, 18, 7, 6, 0, 3)
    # the aqueduct across the upper gorge (an old Academy work)
    ay = float(sample(h, 64, -505)[0])
    for i in range(-4, 5):
        x = 64 + i * 15
        g = float(sample(h, x, -505)[0])
        blk("B", x, (g + ay + 18) / 2 - 2, -505, 5, ay + 18 - g + 4, 6, 0, 3)
    blk("B", 64, ay + 19, -505, 140, 3, 7, 0, 3)
    # Old Mine portal
    oy = ground(262, -392, 3)
    blk("B", 262, oy + 6, -386, 12, 12, 3, 0, 2)
    # Bandit Hollow tents
    for x, z, yaw in [(-400, 0, 0.3), (-384, 14, 1.1), (-378, -10, 2.2)]:
        blk("W", x, ground(x, z, 2) + 2.5, z, 6, 5, 4, yaw, 7)
        blk("W", x, ground(x, z, 2) + 2.5, z, 6, 5, 4, yaw + np.pi, 7)
    # Witch's hut
    house(-300, 160, 9, 8, 7, 0.7, 2, 7)
    # bridges (decks; stone bridges get piers)
    for br in bridges:
        (ax, az), (bx, bz) = br["a"], br["b"]
        L = np.hypot(bx - ax, bz - az)
        yaw = np.arctan2(-(bz - az), bx - ax)
        mx, mz = (ax + bx) / 2, (az + bz) / 2
        top = max(br["water"] + 2.5, (br["ha"] + br["hb"]) / 2)
        if br["style"] == "high":
            top = min(br["ha"], br["hb"]) - 0.5
        col = 2 if br["style"] == "wood" else 3
        tilt = np.arctan2(br["hb"] - br["ha"], L) if br["style"] in ("wood", "causeway") else 0.0
        width = 7 if br["style"] != "wood" else 5
        blk("B", mx, top, mz, L + 2, 1.6, width, yaw, col, tilt)
        for sgn in (-1, 1):
            ox, oz = -np.sin(yaw) * sgn * width / 2, -np.cos(yaw) * sgn * width / 2
            blk("B", mx + ox, top + 1.6, mz + oz, L + 2, 1.6 if col == 3 else 1.0, 0.8, yaw, col, tilt)
        if br["style"] in ("stone", "high"):
            npier = max(1, int(L // 26))
            for k in range(1, npier + 1):
                f = k / (npier + 1)
                x, z = ax + (bx - ax) * f, az + (bz - az) * f
                g = float(sample(h, x, z)[0])
                blk("B", x, (g + top) / 2, z, 4, top - g + 1, width - 1, yaw, col)
    # Old Oak on the islet (landscape, not architecture)
    oxx, ozz, _ = ISLET
    og = float(sample(h, oxx, ozz)[0])
    blk("C", oxx, og + 14, ozz, 28, 9, 9, 0, 10, np.pi / 2)
    for dx, dy, dz, s, c in [(0, 40, 0, 32, 8), (14, 35, 6, 24, 8), (-13, 36, -6, 25, 8), (4, 36, -14, 22, 8), (-4, 37, 14, 22, 9)]:
        blk("S", oxx + dx, og + dy, ozz + dz, s, s, s, 0, c, 0, 0)
    for a in range(6):
        ang = a * np.pi / 3 + 0.3
        x, z = oxx + 15 * np.cos(ang), ozz + 15 * np.sin(ang)
        blk("B", x, og + 3, z, 2.4, 6 + (a % 2) * 2, 1.4, ang, 3, 0.05)
    return B


# ---------------------------------------------------------------- exports
ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"


def enc2(v):
    v = np.clip(np.round(v), 0, 4095).astype(int)
    return "".join(ALPHA[a >> 6] + ALPHA[a & 63] for a in v)


def rle(tokens):
    out, i = [], 0
    while i < len(tokens):
        j = i
        while j + 1 < len(tokens) and tokens[j + 1] == tokens[i] and j - i < 63:
            j += 1
        out.append(tokens[i] + ALPHA[j - i])
        i = j + 1
    return "".join(out)


def export_luau(res, outdir: Path):
    outdir.mkdir(parents=True, exist_ok=True)
    h, water, mat = res["h"], res["water"], res["mat"]
    hv = (h + 60) * 10
    rows = [enc2(hv[i]) for i in range(N)]
    half = N // 2
    for part, rr in (("A", rows[:half]), ("B", rows[half:])):
        body = ",\n".join('\t"%s"' % r for r in rr)
        (outdir / f"HollowmereHeights{part}.luau").write_text(
            "--!strict\n-- GENERATED by tools/hollowmere/hollow.py (%s). Do not edit.\n-- Height rows (2 chars, (h + 60) * 10).\nreturn {\n%s,\n}\n" % (REVISION, body), encoding="utf-8")
    wv = np.where(water > -900, (water + 60) * 10, 0)
    wrows, mrows = [], []
    for i in range(N):
        wt = [ALPHA[a >> 6] + ALPHA[a & 63] for a in np.clip(np.round(wv[i]), 0, 4095).astype(int)]
        wrows.append(rle_pairs(wt))
        mrows.append(rle([ALPHA[m] for m in mat[i]]))
    (outdir / "HollowmereSurface.luau").write_text(
        "--!strict\n-- GENERATED by tools/hollowmere/hollow.py (%s). Do not edit.\n-- Run-length rows: material (1 char + run), water (2 chars + run; AA = dry).\nreturn {\n\tmaterial = {\n%s,\n\t},\n\twater = {\n%s,\n\t},\n}\n"
        % (REVISION, ",\n".join('\t\t"%s"' % r for r in mrows), ",\n".join('\t\t"%s"' % r for r in wrows)), encoding="utf-8")
    T = res["trees"]
    tree_s = ";".join("%d,%d,%.2f,%d" % (x, z, s, k) for x, z, s, k in T)
    blocks = ";".join(",".join(str(v) for v in b) for b in res["blocks"])
    falls = "".join("\t\t{ at = Vector3.new(%.1f, 0, %.1f), dir = Vector3.new(%.2f, 0, %.2f), top = %.1f, bottom = %.1f, width = %.1f },\n"
                    % (f["x"], f["z"], f["dx"], f["dz"], f["top"], f["bottom"], f["width"]) for f in res["falls"])
    sites = "".join('\t\t{ name = %s, role = %s, at = Vector3.new(%d, %.1f, %d) },\n'
                    % (json.dumps(n), json.dumps(r), x, float(sample(h, x, z)[0]), z) for n, r, x, z, _ in SITES)
    tints = "".join("\t\t%s = Color3.fromRGB(%d, %d, %d),\n" % (k, *v) for k, v in TINTS.items())
    meta = f"""--!strict
-- GENERATED by tools/hollowmere/hollow.py ({REVISION}). Do not edit.
-- Hollowmere H01 v2 landscape: heights in HollowmereHeightsA/B, surface in HollowmereSurface.
return {{
	revision = "{REVISION}",
	extent = {EXTENT},
	cell = {CELL},
	size = {N},
	alphabet = "{ALPHA}",
	materials = {{ {", ".join(json.dumps(m) for m in MATERIALS)} }},
	tints = {{
{tints}	}},
	waterColor = Color3.fromRGB({WATER_COLOR[0]}, {WATER_COLOR[1]}, {WATER_COLOR[2]}),
	palette = {{ {", ".join("Color3.fromRGB(%d, %d, %d)" % c for c in COLORS)} }},
	sites = {{
{sites}	}},
	falls = {{
{falls}	}},
	trees = "{tree_s}",
	blocks = "{blocks}",
}}
"""
    (outdir / "HollowmereLandscape.luau").write_text(meta, encoding="utf-8")
    _luaufmt().format_files(*sorted(outdir.glob("HollowmereHeights*.luau")), outdir / "HollowmereSurface.luau",
                            outdir / "HollowmereLandscape.luau")


def rle_pairs(tokens):
    out, i = [], 0
    while i < len(tokens):
        j = i
        while j + 1 < len(tokens) and tokens[j + 1] == tokens[i] and j - i < 63:
            j += 1
        out.append(tokens[i] + ALPHA[j - i])
        i = j + 1
    return "".join(out)


def render_plan(res, path: Path):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.colors import LightSource

    h, water, mat = res["h"], res["water"], res["mat"]
    pal = np.array([TINTS[m] for m in MATERIALS], float) / 255
    rgb = pal[mat]
    ls = LightSource(azdeg=315, altdeg=38)
    shade = ls.hillshade(h, vert_exag=1.4, dx=CELL, dy=CELL)
    rgb = np.clip(rgb * (0.45 + 0.75 * shade[..., None]), 0, 1)
    wet = water > -900
    depth = np.clip((water - h) / 10, 0, 1)
    wc = np.array(WATER_COLOR) / 255
    rgb[wet] = (rgb[wet] * 0.25 + wc * 0.75) * (1 - 0.25 * depth[wet, None])
    fig, ax = plt.subplots(figsize=(16, 16), dpi=90)
    ax.imshow(rgb, extent=(-EXTENT, EXTENT, EXTENT, -EXTENT))
    ax.contour(xs, xs, h, levels=np.arange(0, 340, 10), colors="k", linewidths=0.25, alpha=0.25)
    T = res["trees"]
    ax.scatter(T[:, 0], T[:, 1], s=np.where(T[:, 3] == 5, 1.2, 3.5), c=np.where(T[:, 3] == 1, "#1f3a22", "#2f5a2a"), linewidths=0)
    for f in res["falls"]:
        ax.plot(f["x"], f["z"], marker="v", color="white", ms=7, mec="#2a6f8a")
    for (ex, ez, _), targets in VIEWS:
        for tx, tz, _ in targets:
            ax.plot([ex, tx], [ez, tz], color="#ffe9a8", lw=0.6, alpha=0.6, ls="--")
    for n, r, x, z, _ in SITES:
        big = r.startswith("H.D")
        ax.plot(x, z, "o", ms=8 if big else 5, mfc="#f4c25a" if big else "white", mec="k")
        ax.annotate(n + ("\n" + r if big else ""), (x, z), xytext=(6, 4), textcoords="offset points", fontsize=8 if big else 7,
                    color="white", weight="bold" if big else None, bbox=dict(fc="black", alpha=0.45, lw=0, pad=1.2))
    ax.add_patch(plt.Rectangle((-450, -450), 900, 900, fill=False, ec="white", ls=":", lw=0.8))
    ax.set_title(f"Hollowmere {REVISION}: the Hollow and the Mere (dotted: legacy 900 x 900 play core)")
    ax.set_xlabel("x (studs, east)")
    ax.set_ylabel("z (studs, south)")
    fig.tight_layout()
    fig.savefig(path)
    plt.close(fig)


def _luaufmt():
    """tools/hollowmere/luaufmt.py, loaded by path (works under python -I): generated Luau must pass StyLua (CI)."""
    import importlib.util

    spec = importlib.util.spec_from_file_location("luaufmt", Path(__file__).resolve().parent / "luaufmt.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="docs/production/hollowmere/H01v2")
    ap.add_argument("--luau", default="")
    ap.add_argument("--quick", action="store_true")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    h = macro()
    h = erode(h, 10 if a.quick else 36)
    h, water, lake, isl, sea, falls = hydro(h)
    h = pads(h)
    ends = bridge_ends(h, water)
    roads = route_all(h, water, ends)
    h, rd, rw, rk = grade_roads(h, roads)
    h = np.where((water > -900) & (h > water - 0.6), np.minimum(h, water - 0.6), h)
    h = np.minimum(h, 345)
    mat, slope = materials(h, water, lake, sea, rd, rw, rk)
    mat, field, hedge = fields(h, slope, mat, rd, rw, water)
    T, th = trees(h, slope, water, lake, sea, rd, rw, field, hedge, a.quick)
    bridges = [v for k, v in ends.items() if isinstance(v, dict)]
    blocks = massing(h, bridges, falls)
    res = dict(h=h, water=water, mat=mat, trees=T, blocks=blocks, falls=falls)
    render_plan(res, out / "plan.png")
    np.savez_compressed(out / "landscape.npz", h=h, water=water, mat=mat, trees=T,
                        blocks=np.array([b[1:] for b in blocks], float),
                        block_shape=np.array([b[0] for b in blocks]), extent=EXTENT, cell=CELL,
                        palette=np.array([TINTS[m] for m in MATERIALS]), colors=np.array(COLORS),
                        roads=np.array(json.dumps([dict(a=r["a"], b=r["b"], pts=r["pts"].round(1).tolist()) for r in roads])))
    if a.luau:
        export_luau(res, Path(a.luau))
    print(f"{REVISION}: h {h.min():.1f}..{h.max():.1f}; trees {len(T)}; blocks {len(blocks)}; falls {len(falls)}; roads {len(roads)}")


if __name__ == "__main__":
    main()
