"""A9 spatial correction: the expanded village-core blockout r6 (SPA-04 step 3).

python -I -X utf8 tools/hollowmere/spatial/r6_blockout.py
Writes
  src/server/Config/Landscape/HollowmereBlockoutR6.luau   grading layer (same format as HollowmereVillageCore)
  src/server/Config/SpatialBlockout.luau                   blockout parts, air volumes, ladders, sockets, probe spaces
  docs/production/hollowmere/H02/spatial/r6/layout_r6.json  layout (targets -> sockets) for crosswalk_check.py
  docs/production/hollowmere/H02/spatial/r6/siteplan_r6.png plan drawing with r5 overlaid
Studio: Workspace LandscapePreview = "HollowmereBlockout", Play.

Standards applied (H02/spatial/STANDARDS.md, from the playable tests): high street 24 clear, streets 16, alleys 8
only as named exceptions; public rooms >= 24 on the short axis, home main rooms >= 20, secondary rooms >= 16;
storey 14 (13 clear); exterior doors 6 x 10, interior 5 x 9; stairs riser 1 / tread 1.6, 6 (homes) to 8 (public)
wide, dog-leg with an open well; sewer 18 x 14 with 6-stud walkways; cellar rooms >= 20, passages 10.
Furniture, doors and windows keep their real proportions: the spaces around them grow, nothing is scaled.
World studs, x east, z south (as the r5 plan).
"""
import importlib.util
import json
import math
import os
import re

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../.."))
spec = importlib.util.spec_from_file_location("site_data", os.path.join(REPO, "tools/hollowmere/h02/village/site_data.py"))
sd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sd)
site = sd.Site(REPO)
OLD = json.load(open(os.path.join(REPO, "art/export/H02_VillageCore_v002.layout.json"), encoding="utf-8"))
OUT_DOC = os.path.join(REPO, "docs/production/hollowmere/H02/spatial/r6")
os.makedirs(OUT_DOC, exist_ok=True)

STOREY, SLAB, WALL_T = 14.0, 1.0, 1.4
DOOR_EXT, DOOR_INT = (6.0, 10.0), (5.0, 9.0)


def V(x, y, z):
    return np.array([x, y, z], dtype=float)


# ------------------------------------------------------------------------------------------------ the plan
# open spaces: polygon (x, z) + level function; streets: centre line with levels at the vertices + half width
def plane(x0, h0, x1, h1, axis=0):
    return lambda x, z: h0 + (h1 - h0) * max(0.0, min(1.0, ((x if axis == 0 else z) - x0) / (x1 - x0)))


OPEN = {
    "VillageSquare": dict(poly=[(42, -236), (114, -238), (118, -162), (50, -154), (40, -184)], level=plane(42, 33.0, 114, 37.0),
                          mat="Cobblestone"),
    "MarketPlace": dict(poly=[(176, -272), (262, -272), (262, -206), (176, -206)], level=plane(176, 45.0, 262, 49.0), mat="Cobblestone"),
    "LowerCourt": dict(poly=[(188, -204), (262, -204), (262, -182), (188, -182)], level=lambda x, z: 37.0, mat="Cobblestone"),
}
STREETS = {   # id: (points [(x, z, level)], half width, material, kind)
    "MarketStreet": ([(110, -205, 37.0), (144, -212, 41.0), (178, -224, 45.2)], 12.0, "Cobblestone", "high street"),
    "MillLane": ([(64, -234, 34.0), (60, -262, 38.0)], 8.0, "Cobblestone", "street"),
    "MereRoad": ([(116, -160, 36.0), (150, -144, 33.0), (200, -134, 31.5), (250, -132, 33.5)], 8.0, "Ground", "street"),
    "LowerCourtLink": ([(180, -184, 37.0), (170, -150, 32.5)], 6.0, "Ground", "path"),
    "MarketSteps": ([(232, -206, 47.6), (232, -189, 37.0)], 8.0, "Cobblestone", "steps"),
    "BackLane": ([(146, -364, 56.0), (200, -364, 58.0), (244, -362, 61.0)], 8.0, "Ground", "street"),
    "BackLaneWest": ([(146, -224, 43.0), (146, -364, 56.0)], 6.0, "Ground", "street"),
    "OvenPassage": ([(208, -272, 46.6), (208, -358, 57.6)], 4.0, "Cobblestone", "alley (named exception)"),
    "TownHallRise": ([(262, -238, 49.0), (272, -238, 52.0)], 10.0, "Cobblestone", "steps"),
}
# buildings: centre (x, z), facing (unit vector out of the front door), W along the front, D deep, storeys, floor level
#   rep = representative interior designed in full for the A9 validation; others get an open ground floor, the stair
#   and an open upper floor until their layouts are planned after the founder's review
PLOTS = {
    "P01": dict(label="Weighhouse", c=(219, -239), f=(0, 1), W=44, D=32, n=2, fy=47.4, roof="Slate", tint=(214, 200, 150),
                rep=True, island=("front", "left", "right")),
    "P02": dict(label="Mayor's House", c=(82, -138), f=(0, -1), W=36, D=26, n=2, fy=35.6, roof="Slate", tint=(200, 190, 210)),
    "P03": dict(label="Watch Post", c=(40, -141), f=(0.6, -0.8), W=24, D=22, n=1, fy=33.6, roof="Slate", tint=(170, 170, 190)),
    "P04": dict(label="Bakery", c=(188, -294), f=(0, 1), W=30, D=44, n=2, fy=46.0, roof="Tile", tint=(232, 196, 150), rep=True),
    "P05": dict(label="Jeweler", c=(204, -167), f=(0, -1), W=28, D=36, n=3, fy=38.0, roof="Slate", tint=(190, 210, 230), rep=True,
                base=True),
    "P06": dict(label="Apothecary", c=(258, -286), f=(0, 1), W=26, D=28, n=2, fy=49.0, roof="Thatch", tint=(170, 210, 160)),
    "P07": dict(label="Smithy", c=(124, -240), f=(0.2, 0.98), W=30, D=28, n=1.75, fy=40.0, roof="Slate", tint=(150, 140, 130)),
    "P08": dict(label="Linen Loft", c=(226, -292), f=(0, 1), W=28, D=40, n=3, fy=47.6, roof="Tile", tint=(220, 180, 190)),
    "P09": dict(label="Scalehand Cottage", c=(237, -168), f=(0, -1), W=30, D=22, n=1.75, fy=37.6, roof="Thatch", tint=(236, 226, 200)),
    "P10": dict(label="Town Hall (D02 mass)", c=(292, -240), f=(-1, 0), W=40, D=32, n=2, fy=52.6, roof="Slate", tint=(205, 205, 205)),
    "P11": dict(label="Thorn House", c=(128, -180), f=(-0.2, -0.98), W=26, D=32, n=2, fy=37.6, roof="Slate", tint=(225, 215, 200),
                rep=True),
    "P12": dict(label="Holt House", c=(165, -254), f=(0.3, 0.95), W=22, D=26, n=2, fy=43.6, roof="Slate", tint=(200, 185, 160)),
    "P13": dict(label="Granary", c=(160, -186), f=(-0.3, -0.95), W=24, D=28, n=2, fy=40.6, roof="Tile", tint=(210, 190, 150)),
}
# the Bakery's oven house (A10: 28 x 22) stands in the Bakery yard, built with its own layout in main()
OVEN = dict(label="Oven House", c=(188, -343), f=(0, 1), W=28, D=22, n=1.75, fy=50.2, roof="Tile", tint=(170, 90, 70))
YARDS = {  # walled / fenced yards and gardens behind the buildings: polygon + level (graded flat)
    "P04.Yard": ([(173, -316), (203, -316), (203, -353), (173, -353)], 50.0),
    "P08.Yard": ([(213, -312), (240, -312), (240, -353), (213, -353)], 52.0),
    "P06.HerbCourt": ([(272, -276), (294, -276), (294, -300), (272, -300)], 50.0),
    "P02.Garden": ([(64, -124), (100, -124), (100, -106), (64, -106)], 30.0),
    # A10: the Jeweler's sunken back court at Mere Road level, so the undercroft's back wall (and its breach slit)
    # stands 6.5 out of the ground as in v002 ("the plot falls south: a blind, slit-lit basement at the back")
    # (priority 4 over the plot's pad, from the wall's inner face: the 4-stud grading grid puts the step in the wall)
    "P05.BackCourt": ([(190, -150.4), (218, -150.4), (218, -138), (190, -138)], 31.5, 4),
}

# ------------------------------------------------------------------------------------------------ geometry
parts = {}      # style -> list of packed boxes
wedges = {}     # style -> list of packed wedges
air = []        # packed boxes carved out of the terrain: building interiors (through the floor, tight at the walls)
air_under = []  # cellars, tunnels, stairwells, shafts (grown behind their walls; tight where they break the surface)
air_shaft = []  # shafts that open inside a building: grown behind their walls all the way up (the floor hides the rim)
ladders = []
sockets = {}    # target -> list of {id, kind, p, n}
NUDGE_FAIL = []
probes = []     # spaces the probe measures: {name, kind, box}
YV = V(0, 1, 0)


def pack(c, X, size, Y=None):
    X = X / np.linalg.norm(X)
    Y = YV if Y is None else Y / np.linalg.norm(Y)
    return [round(float(v), 3) for v in (*c, *X, *Y, *size)]


def box(style, c, X, size, wedge=False, Y=None):
    (wedges if wedge else parts).setdefault(style, []).append(pack(c, X, size, Y))


class Frame:
    """a building's local frame: u along the front (left to right seen from the street), v from the front face back,
    y from the ground floor level"""

    def __init__(self, p):
        self.f = np.array([p["f"][0], 0.0, p["f"][1]])
        self.f /= np.linalg.norm(self.f)
        self.a = np.array([self.f[2], 0.0, -self.f[0]])   # seen from outside, looking at the front: to the right
        self.c = np.array([p["c"][0], 0.0, p["c"][1]])
        self.W, self.D, self.y0 = p["W"], p["D"], p["fy"]

    def w(self, u, v, y):
        return self.c + self.a * u + self.f * (self.D / 2 - v) + YV * (self.y0 + y)


def wall_rects(L, H, holes):
    """rectangles (s0, s1, y0, y1) covering a wall 0..L x 0..H minus the holes (s0, s1, y0, y1)"""
    cuts = sorted({0.0, L, *[h[0] for h in holes], *[h[1] for h in holes]})
    out = []
    for s0, s1 in zip(cuts, cuts[1:]):
        if s1 - s0 < 0.05:
            continue
        spans = [(0.0, H)]
        for h in holes:
            if h[0] < s1 - 1e-6 and h[1] > s0 + 1e-6:
                spans = [(a, b) for a0, b0 in spans for a, b in ((a0, min(b0, h[2])), (max(a0, h[3]), b0)) if b - a > 0.05]
        out += [(s0, s1, a, b) for a, b in spans]
    return out


def wall(F, style, p0, p1, y0, H, t, holes):
    """a wall from local (u, v) p0 to p1 at height y0, thickness t, holes (s0, s1, y0, y1) measured along it"""
    p0, p1 = np.array(p0, float), np.array(p1, float)
    L = float(np.linalg.norm(p1 - p0))
    d = (p1 - p0) / L
    for s0, s1, a, b in wall_rects(L, H, holes):
        m = p0 + d * (s0 + s1) / 2
        c = F.w(m[0], m[1], y0 + (a + b) / 2)
        X = F.w(m[0] + d[0], m[1] + d[1], 0) - F.w(m[0], m[1], 0)
        box(style, c, X, (s1 - s0, b - a, t))


def slab(F, style, u0, u1, v0, v1, y, holes=(), t=SLAB):
    """a floor slab with its top at local height y over the rectangle, minus rectangular holes (u0, u1, v0, v1)"""
    us = sorted({u0, u1, *[h[0] for h in holes], *[h[1] for h in holes]})
    for a, b in zip(us, us[1:]):
        spans = [(v0, v1)]
        for h in holes:
            if h[0] < b - 1e-6 and h[1] > a + 1e-6:
                spans = [(p, q) for p0, q0 in spans for p, q in ((p0, min(q0, h[2])), (max(p0, h[3]), q0)) if q - p > 0.05]
        for p, q in spans:
            c = F.w((a + b) / 2, (p + q) / 2, y - t / 2)
            box(style, c, F.a, (b - a, t, q - p))


def furniture(F, style, u, v, y, size, rot=0):
    """an axis-aligned piece standing on the floor at local height y; size (along u, height, along v); rot 90 swaps"""
    su, h, sv = size if rot == 0 else (size[2], size[1], size[0])
    box(style, F.w(u, v, y + h / 2), F.a, (su, h, sv))


def dogleg(F, style, u, v, y, w, along="v", sign=1, side=1):
    # (u, v) is the OPEN end: flight 1 starts there and runs `sign` toward the landing at the wall; flight 2 returns
    # and tops out beside the start. Above the ground floor the steps are 2 thick (sloped soffit), so the flight
    # below keeps its headroom.
    """a dog-leg stair from local (u, v) at height y up one storey: flight 1 runs `along` in direction `sign`, a
    landing, flight 2 returns beside it (offset `side` across). Returns the well (u0, u1, v0, v1) to cut above."""
    # y is local (above the ground floor); every step is solid down to the floor it starts from
    n1, rise, tread, land = 7, 1.0, 1.6, 5.0
    run = n1 * tread
    for k in range(2):
        for i in range(n1):
            top = y + (k * n1 + i + 1) * rise
            s = (i + 0.5) * tread if k == 0 else run - (i + 0.5) * tread
            off = 0 if k == 0 else side * w
            if along == "v":
                cu, cv = u + off + side * w / 2, v + sign * s
                bot = y if y < 0.5 else max(y, top - 2.0)
                box(style, F.w(cu, cv, (bot + top) / 2), F.a, (w, top - bot, tread))
            else:
                cu, cv = u + sign * s, v + off + side * w / 2
                bot = y if y < 0.5 else max(y, top - 2.0)
                box(style, F.w(cu, cv, (bot + top) / 2), F.a, (tread, top - bot, w))
    # the landing at mid height
    if along == "v":
        cu, cv = u + side * w, v + sign * (run + land / 2)
        lt = n1 * rise if y < 0.5 else 1.5
        box(style, F.w(cu, cv, y + n1 * rise - lt / 2), F.a, (2 * w, lt, land))
        us = sorted([u, u + side * 2 * w])
        vs = sorted([v, v + sign * (run + land)])
    else:
        cu, cv = u + sign * (run + land / 2), v + side * w
        lt = n1 * rise if y < 0.5 else 1.5
        box(style, F.w(cu, cv, y + n1 * rise - lt / 2), F.a, (land, lt, 2 * w))
        us = sorted([u, u + sign * (run + land)])
        vs = sorted([v, v + side * 2 * w])
    return (us[0], us[1], vs[0], vs[1])


def rail(F, u0, v0, u1, v1, y):
    p0, p1 = np.array([u0, v0]), np.array([u1, v1])
    L = float(np.linalg.norm(p1 - p0))
    m = (p0 + p1) / 2
    X = F.w(u1, v1, 0) - F.w(u0, v0, 0)
    box("Rail", F.w(m[0], m[1], y + 1.75), X, (L, 3.5, 0.5))


# ------------------------------------------------------------------------------------------------ buildings
FURN = {  # real proportions (studs; the avatar is 5.3 tall, a real 1.75 m person): along u, height, along v
    "counter": (14, 3.5, 3), "shelves": (12, 7, 2), "table": (6, 3, 4), "bench": (6, 1.8, 1.6), "bed": (5, 2.4, 7.5),
    "chest": (4, 2.6, 2.6), "wardrobe": (4.5, 8, 2.6), "desk": (6, 3.4, 3), "hearth": (8, 7, 3), "oven": (8, 6, 8),
    "flour": (6, 3, 3), "kneading": (10, 3.2, 4), "case": (8, 4, 2.6), "anvil": (2.5, 2.8, 1.6), "forge": (8, 4, 6),
    "scale": (6, 9, 6), "loom": (8, 6, 6), "rack": (6, 7, 2), "sacks": (6, 3, 6), "cabinet": (8, 7, 2.6), "dresser": (6, 7, 2.6),
    "trough": (6, 2.6, 2.6), "workbench": (8, 3.4, 3), "counter_s": (10, 3.5, 3),
}
# openings: width, height, sill above the storey's floor (doors and bays from the floor)
OPENING = {"door": (6.0, 10.0, 0.0), "double": (8.0, 11.0, 0.0), "bay": (16.0, 11.0, 0.0), "loft": (6.0, 8.0, 2.0),
           "window": (4.0, 5.0, 4.0)}
STAIR_W = {"public": 8.0, "home": 6.0}


def building(pid, p):
    F = Frame(p)
    W, D = p["W"], p["D"]
    n = p["n"]
    full = int(math.ceil(n))
    H = STOREY * n
    t = WALL_T
    tint = f"Wall:{pid}"
    roofs = f"Roof:{p['roof']}"
    hu, iu0, iu1, iv0, iv1 = W / 2, -W / 2 + t, W / 2 - t, t, D - t
    rep = p.get("rep", False)
    plan = plan_of(pid)
    # walls with openings
    holes = {"front": [], "back": [], "left": [], "right": []}
    for side, s, kind, k in plan["openings"]:
        dw, dh, sill = OPENING.get(kind, OPENING["window"])
        y = k * STOREY + sill
        holes[side].append((s - dw / 2, s + dw / 2, y, y + dh))
    if p.get("island"):  # the Weighhouse: an open arcade at the ground floor on the sides listed
        for side, L in (("front", W), ("back", W), ("left", D), ("right", D)):
            if side not in p["island"]:
                continue
            span = 9.0
            k = int((L - 4) // (span + 2.5))
            gap = (L - k * span) / (k + 1)
            for i in range(k):
                s0 = gap + i * (span + gap)
                holes[side].append((s0, s0 + span, 0.0, 12.0))
    wall(F, tint, (-hu, t / 2), (hu, t / 2), 0, H, t, holes["front"])
    wall(F, tint, (hu, D - t / 2), (-hu, D - t / 2), 0, H, t, holes["back"])
    wall(F, tint, (-hu + t / 2, D - t), (-hu + t / 2, t), 0, H, t, holes["left"])
    wall(F, tint, (hu - t / 2, t), (hu - t / 2, D - t), 0, H, t, holes["right"])
    # foundations down into the ground so no slope shows under a wall
    for (a, b) in (((-hu, t / 2), (hu, t / 2)), ((hu, D - t / 2), (-hu, D - t / 2)), ((-hu + t / 2, D - t), (-hu + t / 2, t)),
                   ((hu - t / 2, t), (hu - t / 2, D - t))):
        wall(F, "Plinth", a, b, -4, 4, t + 0.4, [])
    # floors, the stair well(s), ceiling
    for k in range(0, full):
        wells = [w for (kk, w) in plan["wells"] if kk == k]
        slab(F, "Floor", iu0, iu1, iv0, iv1, k * STOREY, [w_[:4] for w_ in wells])
        for (u0, u1, v0, v1, *open_) in wells:   # a balustrade round the well, open where the stair or ladder meets the floor
            # "v0+" etc.: a straight flight tops out at that edge; the side rails stop 8 short of it so the top can be
            # left sideways as well as straight on
            ends = [o[:2] for o in open_]
            trim = {o[:2] for o in open_ if o.endswith("+")}
            sv0, sv1 = v0 + (8 if "v0" in trim else 0), v1 - (8 if "v1" in trim else 0)
            su0, su1 = u0 + (8 if "u0" in trim else 0), u1 - (8 if "u1" in trim else 0)
            for edge, (a, b, c_, d) in (("v0", (su0, v0, su1, v0)), ("u1", (u1, sv0, u1, sv1)), ("v1", (su0, v1, su1, v1)),
                                        ("u0", (u0, sv0, u0, sv1))):
                if edge not in ends and (abs(c_ - a) > 0.5 or abs(d - b) > 0.5):
                    rail(F, a, b, c_, d, k * STOREY)
    if n == full:
        slab(F, "Ceiling", iu0, iu1, iv0, iv1, H + SLAB)
    else:   # a garret under the roof: only the wall plates, so the room opens up into the roof
        slab(F, "Ceiling", -hu, hu, 0, D, H + SLAB, [(iu0 + 2, iu1 - 2, iv0 + 2, iv1 - 2)])
    # roof: a gable over the long axis, eaves 1.5 out
    rise = min(W, D) / 2 * math.tan(math.radians(42 if p["roof"] != "Thatch" else 50))
    if W >= D:
        for side in (-1, 1):
            c = F.w(0, D / 2 + side * (D / 4 + 0.75), H + SLAB + rise / 2)
            X = F.a if side == 1 else -F.a
            box(roofs, c, X, (W + 3, rise, D / 2 + 1.5), wedge=True)
    else:
        for side in (-1, 1):
            c = F.w(side * (W / 4 + 0.75), D / 2, H + SLAB + rise / 2)
            fv = F.f if side == 1 else -F.f
            box(roofs, c, fv, (D + 3, rise, W / 2 + 1.5), wedge=True)
    for k, (style, *rest) in plan["items"]:
        if style == "stair":
            u, v, kind, along, sign, side = rest
            dogleg(F, "Stair", u, v, k * STOREY, STAIR_W[kind], along, sign, side)
        elif style == "flight":   # a straight flight up one storey hugging a wall
            u0, v0, w, along, sign, *thin = rest
            for i in range(14):
                top = k * STOREY + (i + 1) * 1.0
                bot = max(k * STOREY, top - 2.0) if thin else k * STOREY   # thin: open beneath (another flight below)
                a_ = (i + 0.5) * 1.6 * sign
                if along == "v":
                    box("Stair", F.w(u0 + w / 2, v0 + a_, (bot + top) / 2), F.a, (w, top - bot, 1.6))
                else:
                    box("Stair", F.w(u0 + a_, v0 + w / 2, (bot + top) / 2), F.a, (1.6, top - bot, w))
        elif style == "ladder":   # (u, v, height): a TrussPart squared to the building (climbed from behind)
            u, v, h = rest
            foot = F.w(u, v, k * STOREY)
            ladders.append(dict(foot=[round(float(q), 2) for q in foot], head=[round(float(q), 2) for q in foot + YV * h],
                                width=2.0, face=[round(float(q), 4) for q in F.f]))
        elif style == "down":   # a straight public flight down from this floor along -u (into the cellar)
            u, v, drop, n, w = rest
            r = drop / n
            for i in range(n):
                top = k * STOREY - (i + 1) * r
                box("Stair", F.w(u - (i + 0.5) * 1.6, v, (top - drop) / 2), F.a, (1.6, top + drop, w))
        elif style == "wall":
            (u0, v0), (u1, v1), doors = rest
            hs = [(s - DOOR_INT[0] / 2, s + DOOR_INT[0] / 2, 0, DOOR_INT[1]) for s in doors]
            wall(F, "Partition", (u0, v0), (u1, v1), k * STOREY, STOREY, 1.0, hs)
        else:
            name, u, v, *rot = rest
            furniture(F, "Furniture" if style == "f" else "Fixture", u, v, k * STOREY, FURN[name], rot[0] if rot else 0)
    # terrain kept out of the building: the footprint above the floor
    air.append(pack(F.w(0, D / 2, H / 2 + 1), F.a, (W - 1.0, H + 2, D - 1.0)))
    uc = plan.get("undercroft")
    if uc:   # a cellar under part of the building: terrain carved, a floor, the building's walls carried down to it
        u0, u1, v0, v1 = uc["rect"]
        dpt = uc["depth"]
        air_under.append(pack(F.w((u0 + u1) / 2, (v0 + v1) / 2, -SLAB - dpt / 2), F.a, (u1 - u0, dpt, v1 - v0)))
        box("CellarFloor", F.w((u0 + u1) / 2, (v0 + v1) / 2, -SLAB - dpt - 0.5), F.a, (u1 - u0 + 2 * t, 1, v1 - v0 + t))
        yb, hb = -SLAB - dpt - 1.0, SLAB + dpt + 1.0
        wall(F, tint, (hu, D - t / 2), (-hu, D - t / 2), yb, hb, t, [uc["slit"][:2] + (uc["slit"][2] - yb, uc["slit"][3] - yb)])
        wall(F, tint, (-hu + t / 2, D - t), (-hu + t / 2, v0 - t), yb, hb, t, [])
        wall(F, tint, (hu - t / 2, v0 - t), (hu - t / 2, D - t), yb, hb, t, [])
        wall(F, tint, (u0, v0 - t / 2), (u1, v0 - t / 2), yb, hb, t, [])
    for (u0, u1, v0, v1, depth) in plan.get("below", []):   # stairwells and shafts under the ground floor
        air_under.append(pack(F.w((u0 + u1) / 2, (v0 + v1) / 2, -depth / 2 - SLAB), F.a, (u1 - u0, depth, v1 - v0)))
    # probe spaces: each designed room, else each storey's interior
    for (k, rname, (u0, u1, v0, v1)) in plan.get("rooms", []):
        hb = min(12.5, H - k * STOREY - 0.5)   # never above the storey's ceiling (a garret's walls are 7 high)
        probes.append(dict(name=f"{pid} {p['label'][:10]} L{k} {rname}", kind="interior", rep=rep,
                           box=pack(F.w((u0 + u1) / 2, (v0 + v1) / 2, k * STOREY + 0.25 + hb / 2), F.a, (u1 - u0, hb, v1 - v0))))
    for k in range(full) if not plan.get("rooms") else ():
        probes.append(dict(name=f"{pid} {p['label'][:14]} L{k}", kind="interior",
                           box=pack(F.w(0, D / 2, k * STOREY + 6.5), F.a, (W - 2 * t, 12.5, D - 2 * t)), rep=rep))
    return F


GROUND_HOLES = {"P10": [(10.0, 18.0, 10.0, 18.0, "u0")]}   # the U02 Town Hall shaft opens in the ground floor


def flight_well(u0, v0, w, along, sign):
    """the opening over a straight 14-riser flight (all of it but the first 1.6: headroom 12+ everywhere)"""
    run = 14 * 1.6
    a, b = (v0, v0 + sign * run) if along == "v" else (u0, u0 + sign * run)
    lo, hi = min(a, b), max(a, b)
    if sign > 0:
        lo += 1.6
    else:
        hi -= 1.6
    top = (("v0" if sign < 0 else "v1") if along == "v" else ("u0" if sign < 0 else "u1")) + "+"
    return (u0, u0 + w, lo, hi, top) if along == "v" else (lo, hi, v0, v0 + w, top)


def generic_layout(p):
    """until the building's own plan is drawn: front door, windows, a straight stair hugging the left wall (or the
    back wall when the building is too shallow), open floors"""
    W, D, n = p["W"], p["D"], p["n"]
    full = int(math.ceil(n))
    sw = STAIR_W["home"]
    items, wells = [], []
    for k in range(full - 1):
        if D - 2 * WALL_T >= 22.4 + 2.8:   # a 2.8 approach at the foot (the pathfinder can't stand on treads at a wall)
            fl = (-W / 2 + WALL_T, D - WALL_T - 2.8, sw, "v", -1)
        elif D - 2 * WALL_T >= 23:
            fl = (-W / 2 + WALL_T, D - WALL_T, sw, "v", -1)
        else:
            fl = (-W / 2 + WALL_T, D - WALL_T - sw, sw, "u", 1)
        items.append((k, ("flight", *fl)))
        wells.append((k + 1, flight_well(*fl)))
    openings = [("front", W / 2, "door", 0), ("back", W / 2 + 6, "door", 0)]
    for k in range(full):
        for s_ in np.arange(4.0, W - 3.0, 9.0):
            if k == 0 and abs(s_ - W / 2) < 6:
                continue
            openings.append(("front", float(s_), "window", k))
            openings.append(("back", float(s_), "window", k))
    wells += [(0, h) for h in GROUND_HOLES.get(p["id"], [])]
    return dict(openings=openings, wells=wells, items=items)


# the representative interiors (SPA-04 step 4): designed rooms, stairs and furniture. u across the front (-W/2 left ..
# +W/2 seen from inside looking out is mirrored; the numbers are what counts), v from the front wall back.
LAYOUTS = {
    # Bakery 30 x 44: the shop across the front (27.2 x 22.1 clear) with the counter, bread shelves and a table; the
    # bakehouse behind (27.2 x 18) with the kneading table and flour; a straight stair hugs the left wall from the
    # bakehouse up over the shop's back corner; back door to the yard (17 deep) and the oven house; upstairs
    # Agnes's room over the shop, the flour store behind
    "P04": dict(
        openings=[("front", 15, "double", 0), ("back", 6, "door", 0), ("front", 5, "window", 0), ("front", 25, "window", 0),
                  ("front", 6, "window", 1), ("front", 15, "window", 1), ("front", 24, "window", 1), ("left", 30, "window", 1),
                  ("right", 12, "window", 0), ("right", 30, "window", 0), ("back", 22, "window", 1)],
        wells=[(1, (-13.6, -7.6, 20.2, 41.0, "v0+"))],
        rooms=[(0, "shop", (-13.6, 13.6, 1.4, 23.5)), (0, "bakehouse", (-13.6, 13.6, 24.5, 42.6)),
               (1, "Agnes room", (-13.6, 13.6, 1.4, 23.5)), (1, "flour store", (-13.6, 13.6, 24.5, 42.6))],
        items=[(0, ("wall", (-7.6, 24.0), (13.6, 24.0), [15.0])),
               (0, ("f", "counter", 1.0, 17.3)), (0, ("f", "shelves", -1.0, 22.4)), (0, ("f", "table", 11.6, 8.0, 90)),
               (0, ("f", "case", -12.3, 9.0, 90)),
               (0, ("flight", -13.6, 42.6, 6.0, "v", -1)),
               (0, ("f", "kneading", 3.0, 31.0)), (0, ("f", "flour", 12.1, 33.0, 90)),
               (1, ("wall", (-7.6, 24.0), (13.6, 24.0), [14.0])),
               (1, ("f", "bed", -9.0, 6.0)), (1, ("f", "chest", -4.0, 2.9)), (1, ("f", "table", 6.0, 10.0)),
               (1, ("f", "wardrobe", 11.0, 2.7)), (1, ("f", "sacks", 9.0, 38.0)), (1, ("f", "flour", 9.0, 28.0))]),
    # Jeweler 28 x 36, three storeys: the shop at the front (25.2 x 20.1) with wall cases and the counter, the stair
    # hall behind (25.2 x 12) with the dog-leg stair along the back wall and the back door; floor 1 the booth, floor 2
    # Edmund's room and the lookout. (The strongroom under the shop is planned with the architecture pass.)
    "P05": dict(
        openings=[("front", 14, "door", 0), ("front", 5, "window", 0), ("front", 23, "window", 0), ("back", 6, "door", 0),
                  ("front", 14, "window", 1), ("front", 5, "window", 2), ("front", 23, "window", 2), ("left", 10, "window", 2),
                  ("right", 24, "window", 1)],
        wells=[(0, (-12.6, -7.4, 15.6, 20.6, "v0")),
               (1, (-12.4, 3.8, 22.5, 34.5, "u1")), (2, (-12.4, 3.8, 22.5, 34.5, "u1"))],
        # the strongroom undercroft (A10, v002 identity) under the whole house, 13 clear: the ladder from the shop's
        # trapdoor and the breach slit in the back wall (standing out of the sunken back court) land in the
        # antechamber (25.2 x 20.6); the strongroom proper lies under the shop's front behind a breach-locked door,
        # a deliberately small vault (25.2 x 11.6, as v002's)
        undercroft=dict(rect=(-12.6, 12.6, 1.4, 34.6), depth=13.0, slit=(18.0, 22.0, -6.0, -4.0)),
        rooms=[(0, "shop", (-12.6, 12.6, 1.4, 21.5)), (0, "stair hall", (-12.6, 12.6, 22.5, 34.6)),
               (1, "booth", (-12.6, 12.6, 1.4, 21.5)), (1, "stair hall", (-12.6, 12.6, 22.5, 34.6)),
               (2, "Edmund room", (-12.6, 12.6, 1.4, 34.6)),
               (-1, "undercroft antechamber", (-12.6, 12.6, 14.0, 34.6)), (-1, "strongroom", (-12.6, 12.6, 1.4, 13.0))],
        items=[(0, ("wall", (-12.6, 22.0), (12.6, 22.0), [20.0])),
               (0, ("f", "case", -11.2, 8.0, 90)), (0, ("f", "case", 11.2, 10.0, 90)), (0, ("f", "desk", 0.0, 16.0)),
               (0, ("f", "cabinet", -1.5, 20.2)),
               (-1, ("ladder", -10.0, 16.6, 14.0)), (-1, ("wall", (-12.6, 13.5), (12.6, 13.5), [20.0])),
               (-1, ("f", "chest", 0.0, 2.9)), (-1, ("f", "case", 11.3, 6.0, 90)), (-1, ("f", "case", 4.0, 33.3)),
               (-1, ("f", "chest", 11.3, 24.0, 90)),
               (0, ("stair", 3.8, 34.5, "home", "u", -1, -1)), (0, ("f", "chest", 12.0, 30.0, 90)),
               (1, ("wall", (-12.6, 22.0), (12.6, 22.0), [20.0])),
               (1, ("f", "desk", 4.0, 9.0)), (1, ("f", "case", -6.0, 2.9)), (1, ("f", "cabinet", 8.0, 2.9)),
               (1, ("stair", 3.8, 34.5, "home", "u", -1, -1)),
               (2, ("f", "bed", 6.0, 6.0)), (2, ("f", "chest", 1.0, 2.9)), (2, ("f", "table", -6.0, 9.0)),
               (2, ("f", "desk", 8.0, 30.0))]),
    # Thorn House 26 x 32: the hall-kitchen fills the ground floor (23.2 x 29.2) with the hearth, the table and its bench
    # lined up along the right wall (A10), the dresser further back on the same wall, a straight stair hugging the left
    # wall and the middle left free; upstairs one
    # open room for Maeve with a curtained box-room corner at the back
    "P11": dict(
        openings=[("front", 13, "door", 0), ("back", 8, "door", 0), ("front", 5, "window", 0), ("front", 21, "window", 0),
                  ("front", 6, "window", 1), ("front", 20, "window", 1), ("left", 14, "window", 1), ("right", 16, "window", 0)],
        wells=[(1, (-11.6, -3.6, 8.2, 29.0, "v0+"))],
        rooms=[(0, "hall-kitchen", (-11.6, 11.6, 1.4, 30.6)), (1, "Maeve room", (-11.6, 11.6, 1.4, 30.6))],
        items=[(0, ("f", "hearth", 10.1, 10.5, 90)), (0, ("f", "table", 9.6, 20.0, 90)), (0, ("f", "bench", 6.4, 20.0, 90)),
               (0, ("f", "dresser", 10.3, 27.6, 90)),
               (0, ("flight", -11.6, 30.6, 8.0, "v", -1)),
               (1, ("f", "bed", 4.0, 6.0)), (1, ("f", "chest", 9.0, 2.9)), (1, ("f", "wardrobe", 11.0, 29.3)),
               (1, ("f", "bed", 6.0, 24.0, 90)), (1, ("f", "chest", 0.0, 29.3))]),
    # Weighhouse 44 x 32 (A10): the arcade hall (public hall, open on three sides) with the public scale and the
    # noticeboard bench keeps the whole front 21 deep; both stairs stack along the closed back wall: the restricted
    # flight down to U01 starts at the right end and runs west under the public flight up (thin steps), which tops
    # out sideways into the weigh-master's office wing; records room on the left, balcony door on the left wall
    "P01": dict(
        openings=[("front", 22, "window", 1), ("front", 11, "window", 1), ("front", 33, "window", 1), ("back", 11, "window", 1),
                  ("back", 33, "window", 1), ("left", 14, "door", 1), ("right", 8, "window", 1)],
        wells=[(1, flight_well(-4.6, 22.6, 8.0, "u", 1)), (0, (-2.6, 18.6, 22.6, 30.6, "u0", "u1+"))],
        rooms=[(0, "arcade hall", (-20.6, 20.6, 1.4, 22.6)), (1, "office", (0.5, 20.6, 1.4, 22.6)),
               (1, "records", (-20.6, -0.5, 1.4, 22.6))],
        below=[(-16.6, 18.6, 22.6, 30.6, 21.4)],
        items=[(0, ("f", "scale", 4.0, 11.0)), (0, ("f", "bench", -14.0, 19.0)),
               (0, ("flight", -4.6, 22.6, 8.0, "u", 1, "thin")),
               (0, ("down", 18.6, 26.6, 22.4, 22, 8.0)),
               (1, ("wall", (0.0, 1.4), (0.0, 22.6), [6.0])),
               (1, ("f", "desk", 11.0, 9.0)), (1, ("f", "cabinet", 17.0, 2.9)), (1, ("f", "rack", 19.6, 4.5, 90)),
               (1, ("f", "table", -10.0, 10.0)), (1, ("f", "chest", -16.0, 4.0)), (1, ("f", "cabinet", -10.0, 21.3))]),
}

# A9 step 6: the other buildings' own plans (rooms, stairs, furniture), drawn before their architecture is detailed
# (A10 §5: spatial proportions before heavy detail). Stairs are 8 wide wherever an NPC sleeps upstairs.
LAYOUTS.update({
    # Mayor's House 36 x 26, facing the square: a symmetric front (central door, matched bays); the great hall takes the
    # whole ground floor (petitions at the long table, the hearth on the east wall), the stair rises along the back
    # wall (open beneath, a 4-stud approach at its foot) to the Mayor's chamber across the front of the upper floor
    "P02": dict(
        openings=[("front", 18, "door", 0), ("front", 6, "window", 0), ("front", 11, "window", 0), ("front", 25, "window", 0),
                  ("front", 30, "window", 0), ("front", 6, "window", 1), ("front", 12, "window", 1), ("front", 18, "window", 1),
                  ("front", 24, "window", 1), ("front", 30, "window", 1), ("back", 18, "door", 0), ("back", 8, "window", 0),
                  ("back", 28, "window", 0), ("back", 8, "window", 1), ("back", 28, "window", 1), ("right", 6, "window", 1),
                  ("right", 18, "window", 1), ("left", 20, "window", 1)],
        wells=[(1, flight_well(-12.6, 16.6, 8.0, "u", 1))],
        rooms=[(0, "great hall", (-16.6, 16.6, 1.4, 24.6)), (1, "Mayor chamber", (-16.6, 16.6, 1.4, 16.1))],
        items=[(0, ("flight", -12.6, 16.6, 8.0, "u", 1, "thin")), (0, ("f", "hearth", 15.1, 11.0, 90)),
               (0, ("f", "table", 3.0, 10.0)), (0, ("f", "bench", 3.0, 6.6)), (0, ("f", "bench", 3.0, 13.4)),
               (0, ("f", "cabinet", 15.3, 20.6, 90)), (0, ("f", "chest", -6.5, 2.7)),
               (1, ("f", "bed", 12.0, 5.2)), (1, ("f", "chest", 15.3, 13.0, 90)), (1, ("f", "chest", -14.0, 2.7)),
               (1, ("f", "wardrobe", -15.3, 11.0, 90)), (1, ("f", "desk", 4.0, 2.9))]),
    # Watch Post 24 x 22 (A10: 20 x 18 measured p50 9.2 / 35% < 6 for a public room; grown 4 x 4 and moved 4 west,
    # away from the Mayor's House, gap 7.8): one guardroom with the duty desk and the staff rack (a cell inside cut
    # it to p50 6.9: the lock-up and the kit store stand in the lean-to behind, through the back door)
    "P03": dict(
        openings=[("front", 12, "door", 0), ("front", 5, "window", 0), ("front", 19, "window", 0), ("right", 13, "window", 0),
                  ("back", 17, "door", 0), ("left", 15, "window", 0)],
        wells=[],
        rooms=[(0, "guardroom", (-10.6, 10.6, 1.4, 20.6))],
        items=[(0, ("f", "desk", -7.6, 2.9)), (0, ("f", "rack", -9.6, 12.0, 90)), (0, ("f", "bench", 4.0, 19.3)),
               (0, ("f", "chest", 8.6, 2.7))]),
    # Apothecary 26 x 28: the shop across the ground floor, the stair rising from beside the door along the west wall,
    # the counter and the jar wall at the back, a display case under the east window, the court door on the east
    # wall to the herb courtyard; Marta's room above with the drying rack
    "P06": dict(
        openings=[("front", 13, "door", 0), ("front", 5, "window", 0), ("front", 21, "window", 0), ("front", 6, "window", 1),
                  ("front", 20, "window", 1), ("right", 8, "door", 0), ("right", 20, "window", 0), ("left", 10, "window", 1),
                  ("back", 8, "window", 0), ("back", 8, "window", 1)],
        wells=[(1, flight_well(-11.6, 4.2, 8.0, "v", 1))],
        rooms=[(0, "shop", (-11.6, 11.6, 1.4, 26.6)), (1, "Marta room", (-11.6, 11.6, 1.4, 26.6))],
        items=[(0, ("flight", -11.6, 4.2, 8.0, "v", 1)), (0, ("f", "counter_s", 6.6, 20.0)), (0, ("f", "shelves", 2.4, 25.6)),
               (1, ("f", "bed", 8.5, 22.85)), (1, ("f", "chest", 0.0, 2.7)), (1, ("f", "table", 4.0, 8.0)),
               (1, ("f", "rack", 10.6, 9.0, 90))]),
    # Smithy 30 x 28: the forge hall open to the yard through a 16-wide bay; the forge and its stack on the back wall,
    # the anvil before it, quench trough and workbench beside; the shelter door east; Hobb's loft up a ladder
    "P07": dict(
        openings=[("front", 15, "bay", 0), ("right", 6, "door", 0), ("left", 8, "window", 0), ("back", 8, "window", 0),
                  ("left", 13, "window", 1), ("right", 13, "window", 1)],
        wells=[(1, (8.6, 13.6, 15.6, 20.6, "v0"))],
        rooms=[(0, "forge hall", (-13.6, 13.6, 1.4, 26.6)), (1, "loft", (-13.6, 13.6, 1.4, 26.6))],
        items=[(0, ("f", "forge", -7.0, 23.6)), (0, ("f", "anvil", -6.0, 15.0)), (0, ("f", "trough", 0.0, 25.3)),
               (0, ("f", "workbench", 7.6, 25.1)), (0, ("f", "rack", -12.6, 7.0, 90)), (0, ("ladder", 11.1, 16.6, 14.0)),
               (1, ("f", "bed", -9.0, 6.0)), (1, ("f", "chest", -3.0, 2.7))]),
    # Linen Loft 28 x 40, three storeys: the cloth shop at the front (the bolt case, the cutting counter, the two
    # wardrobes), the stair hall behind with an 8-wide dog-leg on the back wall (Nora sleeps on floor 2: a 6-wide
    # dog-leg passed or failed pathfinding with the nav-grid alignment) and the yard door; floor 1 the workroom with the loom; floor 2 the loft (bolts, sample crates, Nora's bed) behind the
    # hoist door in the gable
    "P08": dict(
        openings=[("front", 14, "door", 0), ("front", 5, "window", 0), ("front", 23, "window", 0), ("front", 6, "window", 1),
                  ("front", 14, "window", 1), ("front", 22, "window", 1), ("front", 14, "loft", 2), ("front", 6, "window", 2),
                  ("front", 22, "window", 2), ("back", 6, "door", 0), ("left", 10, "window", 1), ("right", 24, "window", 1),
                  ("left", 30, "window", 2), ("right", 8, "window", 2), ("back", 20, "window", 1)],
        wells=[(1, (-12.4, 3.8, 22.5, 38.5, "u1")), (2, (-12.4, 3.8, 22.5, 38.5, "u1"))],
        rooms=[(0, "shop", (-12.6, 12.6, 1.4, 21.5)), (0, "stair hall", (-12.6, 12.6, 22.5, 38.6)),
               (1, "workroom", (-12.6, 12.6, 1.4, 21.5)), (1, "stair hall", (-12.6, 12.6, 22.5, 38.6)),
               (2, "loft", (-12.6, 12.6, 1.4, 38.6))],
        items=[(0, ("wall", (-12.6, 22.0), (12.6, 22.0), [20.0])), (0, ("stair", 3.8, 38.5, "public", "u", -1, -1)),
               (0, ("f", "counter", -3.0, 16.5)), (0, ("f", "case", -11.3, 8.0, 90)), (0, ("f", "wardrobe", 11.3, 6.0, 90)),
               (0, ("f", "wardrobe", 11.3, 12.0, 90)),
               (1, ("wall", (-12.6, 22.0), (12.6, 22.0), [20.0])), (1, ("stair", 3.8, 38.5, "public", "u", -1, -1)),
               (1, ("f", "loom", -8.6, 8.0)), (1, ("f", "table", 8.6, 6.0)), (1, ("f", "rack", 11.6, 15.0, 90)),
               (1, ("f", "chest", -10.0, 2.7)),
               (2, ("f", "bed", 9.5, 5.2)), (2, ("f", "sacks", -8.0, 14.0)), (2, ("f", "chest", 0.0, 3.0)),
               (2, ("f", "chest", -9.0, 3.0))]),
    # Scalehand Cottage 30 x 22 (2 wider than r6, east, for a 4.4-stud approach at the stair foot), facing the Weighhouse across the market: the hall-kitchen with the hearth on the west
    # gable; the stair (6 wide, open beneath) climbs along the back wall from beside the scullery door to Edda's room
    "P09": dict(
        openings=[("front", 15, "door", 0), ("front", 5, "window", 0), ("front", 25, "window", 0), ("right", 6, "door", 0),
                  ("left", 10, "window", 1), ("right", 10, "window", 1), ("front", 7, "window", 1), ("front", 23, "window", 1)],
        wells=[(1, flight_well(9.2, 14.6, 6.0, "u", -1))],
        rooms=[(0, "hall-kitchen", (-13.6, 13.6, 1.4, 20.6)), (1, "Edda room", (-13.6, 13.6, 1.4, 20.6))],
        items=[(0, ("flight", 9.2, 14.6, 6.0, "u", -1, "thin")), (0, ("f", "hearth", -12.1, 6.0, 90)), (0, ("f", "table", -3.0, 7.0)),
               (0, ("f", "chest", 8.0, 2.7)),
               (1, ("f", "bed", 8.0, 6.0, 90)), (1, ("f", "chest", -6.0, 2.7))]),
    # Holt House 22 x 26, the narrow townhouse: the door opens beside the stair foot; the hall-kitchen to the east with
    # the hearth on the east wall and the dresser by the back door to the woodstore; Holt's room above
    "P12": dict(
        openings=[("front", 13, "door", 0), ("front", 5, "window", 0), ("front", 18.5, "window", 0), ("front", 6, "window", 1),
                  ("front", 16, "window", 1), ("back", 8, "door", 0), ("back", 16, "window", 0), ("back", 4, "window", 1),
                  ("right", 4, "window", 0), ("right", 16, "window", 1)],
        wells=[(1, flight_well(-9.6, 2.2, 6.0, "v", 1))],
        rooms=[(0, "hall-kitchen", (-9.6, 9.6, 1.4, 24.6)), (1, "Holt room", (-9.6, 9.6, 1.4, 24.6))],
        items=[(0, ("flight", -9.6, 2.2, 6.0, "v", 1, "thin")), (0, ("f", "hearth", 8.1, 13.0, 90)), (0, ("f", "table", 2.6, 12.0, 90)),
               (0, ("f", "dresser", 8.3, 21.4, 90)),
               (1, ("f", "bed", 6.0, 5.2)), (1, ("f", "chest", 6.6, 23.3)), (1, ("f", "wardrobe", 8.3, 12.6, 90))]),
    # Granary 24 x 28: the sack bay behind the cart doors, the stair up the west wall, the chalk door east; the granary
    # floor above with the bins and the hoist door in the gable to the lane
    "P13": dict(
        openings=[("front", 12, "double", 0), ("right", 19, "door", 0), ("front", 12, "loft", 1), ("right", 8, "window", 1),
                  ("left", 12, "window", 1), ("back", 12, "window", 1), ("front", 4, "window", 0), ("front", 20, "window", 0)],
        wells=[(1, flight_well(-10.6, 4.2, 8.0, "v", 1))],
        rooms=[(0, "sack bay", (-10.6, 10.6, 1.4, 26.6)), (1, "granary", (-10.6, 10.6, 1.4, 26.6))],
        items=[(0, ("flight", -10.6, 4.2, 8.0, "v", 1)), (0, ("f", "sacks", 6.0, 22.0)),
               (1, ("f", "flour", 5.0, 25.1)), (1, ("f", "flour", -1.5, 25.1)), (1, ("f", "sacks", 6.0, 12.0))]),
})


# the Bakery's oven house in its yard: 28 x 22 (A10), one and a half storeys (Perrin's garret), door to the yard; the
# ladder up to the garret in the back-left corner, climbed from behind and left forward onto the garret floor
LAYOUTS["OVEN"] = dict(openings=[("front", 14, "door", 0), ("left", 8, "window", 0), ("front", 20, "window", 1)],
                       wells=[(1, (-12.6, -7.6, 15.6, 20.6, "v0"))],
                       rooms=[(0, "bake room", (-12.6, 12.6, 1.4, 20.6)), (1, "garret", (-12.6, 12.6, 1.4, 20.6))],
                       items=[(0, ("f", "oven", 7.6, 16.6)), (0, ("ladder", -10.1, 16.6, 14.0)), (1, ("f", "bed", 5.0, 10.0, 90))])


def plan_of(pid):
    """the r6 plan of a building (designed layout, else the generic one): what the detailed architecture is built to
    (tools/hollowmere/h02/village/r6arch.py reads PLOTS / OVEN / plan_of, so the art can never drift from the plan)"""
    p = OVEN if pid == "OVEN" else PLOTS[pid]
    return LAYOUTS.get(pid) or generic_layout({**p, "id": pid})


# ------------------------------------------------------------------------------------------------ underground
def tunnel_segment(a, b, w, h, ya, yb, name, holes=(), shafts=()):
    """a straight sewer run, its floor sloping ya -> yb: brick floor, a 6-stud channel between the walkways,
    walls and vault; holes = (station0, station1, side) door openings in a wall, side +1 = X cross up;
    shafts = world (x, z) centres of SHAFT-wide ladder shafts rising out of the vault (the roof opens under them)"""
    a, b = np.array(a, float), np.array(b, float)
    L = float(np.linalg.norm(b - a))
    X = np.array([b[0] - a[0], yb - ya, b[1] - a[1]])
    X /= np.linalg.norm(X)
    Y = YV - X * float(np.dot(YV, X))
    Y /= np.linalg.norm(Y)
    side = np.cross(X, Y)
    c = V((a[0] + b[0]) / 2, (ya + yb) / 2, (a[1] + b[1]) / 2)
    ext = L + 2
    air_under.append(pack(c + Y * (h / 2), X, (ext, h, w), Y))
    box("SewerFloor", c - Y * 0.5, X, (ext, 1.0, w), Y=Y)
    box("Channel", c - Y * 0.25, X, (ext, 0.6, 6.0), Y=Y)
    for sgn in (-1, 1):
        cuts = sorted([(h0 + 1, h1 + 1) for (h0, h1, sd_) in holes if sd_ == sgn])
        segs, at = [], 0.0
        for (h0, h1) in cuts:
            segs.append((at, h0))
            at = h1
        segs.append((at, ext))
        for (s0, s1) in segs:
            if s1 - s0 > 0.05:
                cc = c + X * ((s0 + s1) / 2 - ext / 2) + side * sgn * (w / 2 + 0.7) + Y * (h / 2)
                box("SewerWall", cc, X, (s1 - s0, h, 1.4), Y=Y)
        for (h0, h1) in cuts:   # lintel over a door 10 high
            cc = c + X * ((h0 + h1) / 2 - ext / 2) + side * sgn * (w / 2 + 0.7) + Y * (10 + (h - 10) / 2)
            box("SewerWall", cc, X, (h1 - h0, h - 10, 1.4), Y=Y)
    # the vault roof, open SHAFT x SHAFT under each shaft that crosses this run (roof strips stay either side)
    xh = math.hypot(X[0], X[2])
    dirh = (b - a) / L
    cuts = []
    for (sx, sz) in shafts:
        d = float(np.dot(np.array([sx, sz]) - a, dirh))
        lat = float(np.cross(dirh, np.array([sx, sz]) - a))
        if -SHAFT / 2 <= d <= L + SHAFT / 2 and abs(lat) < 0.5:
            cuts.append((max(0.0, 1 + (d - SHAFT / 2) / xh), min(ext, 1 + (d + SHAFT / 2) / xh)))
    at, rw = 0.0, w + 2.8
    for (p0, p1) in sorted(cuts) + [(ext, ext)]:
        if p0 - at > 0.05:
            box("SewerWall", c + X * ((at + p0) / 2 - ext / 2) + Y * (h + 0.7), X, (p0 - at, 1.4, rw), Y=Y)
        if p1 - p0 > 0.05:
            for sg in (-1, 1):
                box("SewerWall", c + X * ((p0 + p1) / 2 - ext / 2) + side * sg * (SHAFT / 2 + (rw - SHAFT) / 4) + Y * (h + 0.7),
                    X, (p1 - p0, 1.4, (rw - SHAFT) / 2), Y=Y)
        at = max(at, p1)
    probes.append(dict(name=name, kind="tunnel", box=pack(c + Y * (h / 2), X, (L, h, w), Y), rep=True))


def sewer_at(x):
    """the sewer centre line (z) and floor (y) at x"""
    for (x0, z0, y0), (x1, z1, y1) in zip(SEWER, SEWER[1:]):
        if min(x0, x1) <= x <= max(x0, x1):
            t = (x - x0) / (x1 - x0)
            return z0 + (z1 - z0) * t, y0 + (y1 - y0) * t
    raise ValueError(x)


def world_dogleg(p0, d, s, y0, y1, w, landing=5.0, tread=1.6):
    """a dog-leg stair in the ground: flight 1 from p0 (x, z: the start of its outer edge) along d, lateral 0..w
    along s, landing, flight 2 back along -d at lateral w..2w; climbs y0 -> y1. Every step solid to y0."""
    d, s = np.array([d[0], 0, d[1]], float), np.array([s[0], 0, s[1]], float)
    n = int(round((y1 - y0) / 1.0))
    n1 = n // 2
    r = (y1 - y0) / n
    p0 = V(p0[0], 0, p0[1])
    run = n1 * tread
    for i in range(n):
        top = y0 + (i + 1) * r
        if i < n1:
            q = p0 + d * ((i + 0.5) * tread) + s * (w / 2)
        else:
            q = p0 + d * (run - (i - n1 + 0.5) * tread) + s * (1.5 * w)
        box("Stair", q + YV * ((top + y0) / 2), d, (tread, top - y0, w))
    q = p0 + d * (run + landing / 2) + s * w
    box("Stair", q + YV * ((y0 + n1 * r + y0) / 2), d, (landing, n1 * r, 2 * w))
    well = p0 + d * ((run + landing) / 2) + s * w
    air_under.append(pack(well + YV * ((y0 + y1 + 12) / 2), d, (run + landing, y1 + 12 - y0, 2 * w)))


SEWER = [(290, -226, 12.0), (250, -214, 11.0), (176, -210, 9.0), (110, -204, 7.0), (80, -198, 6.0), (44, -198, 4.0),
         (20, -198, 2.0), (-12, -200, 2.0)]
SEWER_W, SEWER_H = 18.0, 14.0
SPAWN = (70, 0, -214)   # the square arrival point, clear of the hatch, the well and the streets
SHAFT = 10.0   # ladder shafts from the sewer: the square hatch and the Town Hall
SHAFTS = [(80, -198, 36.0), (290, -226, 52.6)]
U01_Y = 25.0
U01_ROOMS = {   # name: centre (x, z), size (sx, sz), height; the work room takes the Weighhouse stair
    "vestibule": ((232, -231), (16, 12), 12), "work": ((206, -248), (28, 24), 13), "branch": ((178, -248), (22, 20), 12),
    "storage": ((206, -222), (22, 18), 12), "retreat": ((178, -224), (18, 16), 11),
}
EXIT_X = 157.0   # the U01 -> U02 stairwell (two 6-wide flights) west of the retreat room


def underground():
    zx, _ = sewer_at(EXIT_X + 3)
    for i in range(len(SEWER) - 1):
        (x0, z0, y0), (x1, z1, y1) = SEWER[i], SEWER[i + 1]
        holes = []
        if min(x0, x1) <= EXIT_X + 3 <= max(x0, x1):   # the stair door in the north wall (travel is west: north = right)
            L = math.dist((x0, z0), (x1, z1))
            st = (x0 - (EXIT_X + 6)) / (x0 - x1) * L
            holes.append((st, st + 6, 1))   # +1 = north of a westward run
        tunnel_segment((x0, z0), (x1, z1), SEWER_W, SEWER_H, y0, y1, f"U02 sewer {i + 1}", holes,
                       shafts=[(x, z) for (x, z, _) in SHAFTS])
    # shafts: the square hatch (break-in) and the Town Hall shaft (opens in its ground floor); ladders on the wall
    for (x, z, top) in SHAFTS:
        _, y = sewer_at(x) if x < 290 else (0, 12.0)
        indoor = x >= 290   # the Town Hall shaft opens in the hall's ground floor; the square hatch in open ground
        (air_shaft if indoor else air_under).append(pack(V(x, (y + top) / 2 + 1, z), V(1, 0, 0), (SHAFT, top - y + 2, SHAFT)))
        ladders.append(dict(foot=[x, y, z - 4.0], head=[x, top + 0.5, z - 4.0], width=2.0))
    for (dx, dz, sx, sz) in ((0, -5.5, 12, 1), (0, 5.5, 12, 1), (-5.5, 0, 1, 10), (5.5, 0, 1, 10)):   # the hatch kerb
        box("Hatch", V(80 + dx, 35.6, -198 + dz), V(1, 0, 0), (sx, 1.2, sz))
    # outfall: the sewer ends in a chamber under the west bank; 22 risers climb north to y 24, then a ladder shaft
    # comes up in the meadow north of the Lantern Inn (A10 walk: the old westward run surfaced under the inn)
    air_under.append(pack(V(-18, 9.0, -200), V(1, 0, 0), (12, 14, 18)))
    box("SewerFloor", V(-18, 1.5, -200), V(1, 0, 0), (12, 1, 18))
    for i in range(22):
        top = 2.0 + (i + 1) * 1.0
        box("Stair", V(-18, (top + 2.0) / 2, -209 - (i + 0.5) * 1.6), V(1, 0, 0), (8, top - 2.0, 1.6))
    air_under.append(pack(V(-18, 15.0, -226.6), V(1, 0, 0), (10, 26, 35.2)))
    box("Stair", V(-18, 23.5, -250), V(1, 0, 0), (12, 1, 12))
    air_under.append(pack(V(-18, 31.5, -250), V(1, 0, 0), (12, 17, 12)))
    ladders.append(dict(foot=[-18, 24, -245], head=[-18, 37.5, -245], width=2.0))   # climbed from the north, left south
    # U01 Under-Market Cellar under the Weighhouse and the market: floor 25, rooms >= 20 (the vestibule 16 x 12)
    y = U01_Y
    for name, ((x, z), (sx, sz), h) in U01_ROOMS.items():
        air_under.append(pack(V(x, y + h / 2, z), V(1, 0, 0), (sx, h, sz)))
        box("CellarFloor", V(x, y - 0.5, z), V(1, 0, 0), (sx, 1, sz))
        probes.append(dict(name=f"U01 {name}", kind="room", box=pack(V(x, y + h / 2, z), V(1, 0, 0), (sx, h, sz)), rep=True))
    for (a, b) in (("vestibule", "work"), ("work", "branch"), ("work", "storage"), ("branch", "retreat"),
                   ("storage", "retreat")):
        (xa, za), (xb, zb) = U01_ROOMS[a][0], U01_ROOMS[b][0]
        L = math.hypot(xb - xa, zb - za)
        X = V((xb - xa) / L, 0, (zb - za) / L)
        c = V((xa + xb) / 2, y + 5.5, (za + zb) / 2)
        air_under.append(pack(c, X, (L, 11, 10)))
        box("CellarFloor", c - YV * 6, X, (L, 1, 10))
    # the stairwell from the sewer's north walkway up to the retreat room (flight 1 north, flight 2 back south)
    zx, yx = sewer_at(EXIT_X + 3)
    world_dogleg((EXIT_X, zx - SEWER_W / 2), (0, -1), (1, 0), yx, y, 6.0)   # flight 2 tops out beside the retreat


# ------------------------------------------------------------------------------------------------ sockets
def old_frame(pid):
    """the r5 building's front edge and depth, for carrying its sockets across proportionally"""
    p = site.plot(pid)
    poly = [np.array(q, float) for q in p["poly"]]
    doors = [d for d in OLD["targets"][pid]["doors"] if abs(d["n"][1]) < 0.5]
    front = next((d for d in doors if re.search(r"Shop|Front|\.Door$", d["id"])), doors[0] if doors else None)
    edges = [(poly[i], poly[(i + 1) % 4]) for i in range(4)]
    if front:
        q = np.array([front["c"][0], front["c"][2]])
        k = min(range(4), key=lambda i: np.linalg.norm((edges[i][0] + edges[i][1]) / 2 - q))
    else:
        k = 0
    a, b = edges[k]
    back = edges[(k + 2) % 4]
    depth = float(np.linalg.norm((back[0] + back[1]) / 2 - (a + b) / 2))
    return a, b, depth, OLD["targets"][pid]["floor_y"]


def carry_building(pid, F):
    a, b, depth, fy0 = old_frame(pid)
    ab = b - a
    L = float(np.linalg.norm(ab))
    e = ab / L
    nrm = np.array([-e[1], e[0]])
    mid = (a + b) / 2
    # inward normal points to the building centre
    cen = np.mean([np.array(q, float) for q in site.plot(pid)["poly"]], axis=0)
    if np.dot(cen - mid, nrm) < 0:
        nrm = -nrm
    out = []
    for s in OLD["targets"][pid]["sockets"]:
        q = np.array([s["p"][0], s["p"][2]])
        su = float(np.dot(q - a, e)) / L          # 0..1 along the old front
        sv = float(np.dot(q - mid, nrm)) / depth  # 0..1 from the old front back
        dy = s["p"][1] - fy0
        level = -1 if dy < -2.5 else max(0, int(math.floor(dy / 11.5 + 0.2)))
        full = int(math.ceil(PLOTS[pid]["n"]))
        level = min(level, full - 1)
        u = (0.5 - su) * (F.W - 2 * WALL_T - 4) if not mirrored_front(F, a, b) else (su - 0.5) * (F.W - 2 * WALL_T - 4)
        v = WALL_T + 2 + min(1.0, max(0.0, sv)) * (F.D - 2 * WALL_T - 4)
        y = level * STOREY if level >= 0 else -10.0
        if s["id"] in SOCKET_AT:   # placed by hand where the carried spot can't stand (A10)
            u, v, y = SOCKET_AT[s["id"]]
        elif level >= 0:
            u, v = clear_spot(F, u, v, y)
        elif pid == "P01":   # the Weighhouse's cellar sockets belong to U01 (down its restricted flight)
            w_ = F.w(u, v, 0)
            qx, qz = nearest_u01(w_[0], w_[2])
            out.append({**s, "p": [round(float(qx), 2), U01_Y, round(float(qz), 2)], "n": [0.0, 0.0, 1.0]})
            continue
        p = F.w(u, v, y)
        out.append({**s, "p": [round(float(x), 2) for x in p], "n": [0.0, 0.0, 1.0]})
    return out


SOCKET_AT = {   # building sockets placed by hand in r6: (u, v, y) in the building frame
    "P05.Trapdoor": (-10.0, 13.6, 0.0),             # at the trapdoor's open edge
    "P05.Undercroft.Slit": (-6.0, 37.6, -6.5),      # on the sunken back court, in front of the slit
    "P05.Strongbox": (0.0, 5.6, -14.0),             # in front of the strongroom chest
}


def nearest_u01(nx, nz):
    """the nearest point of a U01 room, 3 studs off its walls"""
    best = None
    for (cx, cz), (sx, sz), _ in U01_ROOMS.values():
        qx = min(max(nx, cx - sx / 2 + 3), cx + sx / 2 - 3)
        qz = min(max(nz, cz - sz / 2 + 3), cz + sz / 2 - 3)
        dist = math.hypot(qx - nx, qz - nz)
        if best is None or dist < best[0]:
            best = (dist, qx, qz)
    return best[1], best[2]


def _inside(b, q, pad):
    """q inside the oriented box b (pack format), grown by pad"""
    c, X, Y, size = np.array(b[0:3]), np.array(b[3:6]), np.array(b[6:9]), b[9:12]
    Z = np.cross(X, Y)
    d = q - c
    return all(abs(float(np.dot(d, ax))) <= sz / 2 + pad for ax, sz in ((X, size[0]), (Y, size[1]), (Z, size[2])))


def clear_spot(F, u, v, y):
    """A10: a carried socket stands on open floor, never inside a stair, rail, wall or piece of furniture: the
    nearest spot (1-stud rings, up to 16 out, inside the walls) with 1.2 clear round the socket from knee to head
    height and a floor slab under it"""
    near = [b for st, bs in parts.items() for b in bs if np.linalg.norm(np.array(b[0:3]) - F.w(u, v, y)) < 60]
    floors = [b for st, bs in parts.items() if st == "Floor" for b in bs if np.linalg.norm(np.array(b[0:3]) - F.w(u, v, y)) < 60]
    lo_u, hi_u, lo_v, hi_v = -F.W / 2 + WALL_T + 1.2, F.W / 2 - WALL_T - 1.2, WALL_T + 1.2, F.D - WALL_T - 1.2

    def ok(uu, vv):
        if not (lo_u <= uu <= hi_u and lo_v <= vv <= hi_v):
            return False
        if any(_inside(b, F.w(uu, vv, y + h), 1.2 if h > 0 else 0.0) for b in near for h in (1.5, 3.5)):
            return False
        return any(_inside(b, F.w(uu, vv, y - 0.3), 0.0) for b in floors)

    if ok(u, v):
        return u, v
    for r in range(1, 17):
        ring = sorted({(du, dv) for du in range(-r, r + 1) for dv in range(-r, r + 1) if max(abs(du), abs(dv)) == r},
                      key=lambda d: math.hypot(*d))
        for du, dv in ring:
            if ok(u + du, v + dv):
                return u + du, v + dv
    NUDGE_FAIL.append((u, v, y))
    return u, v


def mirrored_front(F, a, b):
    """True when the old front edge runs the same way as the new frame's u axis seen from outside"""
    e = (b - a) / np.linalg.norm(b - a)
    of = np.array([e[1], -e[0]])  # an outward normal candidate
    return False


SITE_AT = {   # site / underground sockets placed by hand in r6 (world x, y, z; A10 socket walk)
    "U02.Shaft.TownHall": (290.0, 52.6, -232.0),           # on the Town Hall floor where its shaft ladder tops out
    "MarketStreetRoofLadders.1": (142.3, 40.0, -232.5),    # outside the Smithy's front-east corner, on Market Street
    "GDE.Socket.H.D01.06": (196.0, 25.0, -256.0),          # U01 work room, clear of the Weighhouse's restricted flight
}


def carry_site(target, mapping):
    out = []
    for s in OLD["targets"][target]["sockets"]:
        p = np.array(SITE_AT[s["id"]]) if s["id"] in SITE_AT else mapping(np.array(s["p"], float))
        out.append({**s, "p": [round(float(x), 2) for x in p]})
    return out


def map_under(p):
    """sockets of U02 by their station along the old sewer line -> the same station along the new one; U01 by its
    old bounding box -> the new cellar's"""
    old = OLD_PLAN_U02
    x, y, z = p
    if y > 20:  # U01
        ox0, ox1, oz0, oz1 = 102, 146, -229, -196
        nx0, nx1, nz0, nz1 = 168, 240, -260, -216
        nx, nz = nx0 + (x - ox0) / (ox1 - ox0) * (nx1 - nx0), nz0 + (z - oz0) / (oz1 - oz0) * (nz1 - nz0)
        qx, qz = nearest_u01(nx, nz)   # into the nearest room, 3 studs off its walls
        return np.array([qx, U01_Y, qz])
    st, _ = station(old, (x, z))
    tot_old = length(old)
    new = [(q[0], q[1]) for q in SEWER][::-1]
    nx, nz = at_station(new, st / tot_old * length(new))
    zc, ny = sewer_at(nx)
    return np.array([nx, ny, zc + 6.0])   # on the south walkway


def length(pts):
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def station(pts, q):
    best, acc, s_best = 1e9, 0.0, 0.0
    for i in range(len(pts) - 1):
        a, b = np.array(pts[i], float), np.array(pts[i + 1], float)
        d = b - a
        L = float(np.linalg.norm(d))
        t = max(0.0, min(1.0, float(np.dot(np.array(q) - a, d) / (L * L))))
        dist = float(np.linalg.norm(a + d * t - np.array(q)))
        if dist < best:
            best, s_best = dist, acc + t * L
        acc += L
    return s_best, best


def at_station(pts, s):
    acc = 0.0
    for i in range(len(pts) - 1):
        L = math.dist(pts[i], pts[i + 1])
        if acc + L >= s:
            t = (s - acc) / L
            return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t)
        acc += L
    return pts[-1]


OLD_PLAN_U02 = [tuple(q) for q in next(u for u in site.plan["underground"] if u["id"] == "U02")["line"]]
OLD_SQ = site.square["poly"]
OLD_MK = site.market


def map_site(p):
    """square sockets -> the new square, market sockets -> the new market, the rest by the nearest r5 feature"""
    x, y, z = p

    def bb(poly):
        xs, zs = [q[0] for q in poly], [q[1] for q in poly]
        return min(xs), max(xs), min(zs), max(zs)

    def lerp(src, dst, lvl):
        a = bb(src)
        b = bb(dst)
        nx = b[0] + (x - a[0]) / (a[1] - a[0]) * (b[1] - b[0])
        nz = b[2] + (z - a[2]) / (a[3] - a[2]) * (b[3] - b[2])
        return np.array([nx, lvl(nx, nz), nz])

    if sd.inside((x, z), OLD_SQ) or sd.poly_dist((x, z), OLD_SQ) < 6:
        return lerp(OLD_SQ, OPEN["VillageSquare"]["poly"], OPEN["VillageSquare"]["level"])
    if sd.inside((x, z), OLD_MK) or sd.poly_dist((x, z), OLD_MK) < 6:
        return lerp(OLD_MK, OPEN["MarketPlace"]["poly"], OPEN["MarketPlace"]["level"])
    # elsewhere: the whole r5 core box -> the r6 core box
    nx = 40 + (x - 30) / (160 - 30) * (290 - 40)
    nz = -320 + (z + 265) / (-170 + 265) * (-150 + 320)
    return np.array([nx, height(nx, nz), nz])


# ------------------------------------------------------------------------------------------------ grading
X0, X1, Z0, Z1 = -20, 320, -376, -96
ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
MATERIALS = ["Grass", "LeafyGrass", "Ground", "Cobblestone", "Rock", "Basalt", "Limestone", "Sand", "Mud", "Sandstone",
             "Asphalt", "Snow", "Slate"]
BLEND = 14.0


def seg_level(pts, q):
    """distance to a street centre line and the level there"""
    best = (1e9, 0.0)
    for i in range(len(pts) - 1):
        a, b = np.array(pts[i][:2], float), np.array(pts[i + 1][:2], float)
        d = b - a
        L2 = float(np.dot(d, d))
        t = max(0.0, min(1.0, float(np.dot(np.array(q) - a, d) / L2)))
        dist = float(np.linalg.norm(a + d * t - np.array(q)))
        if dist < best[0]:
            best = (dist, pts[i][2] + (pts[i + 1][2] - pts[i][2]) * t)
    return best


def zones(x, z):
    """(signed distance outside the zone, level, material, priority) for every graded feature"""
    out = []
    for pid, p in PLOTS.items():
        F = Frame(p)
        corners = [F.w(u, v, 0) for u, v in ((-p["W"] / 2 - 2, -2), (p["W"] / 2 + 2, -2), (p["W"] / 2 + 2, p["D"] + 2),
                                              (-p["W"] / 2 - 2, p["D"] + 2))]
        poly = [(c[0], c[2]) for c in corners]
        out.append((sd.poly_dist((x, z), poly), p["fy"] - 0.6, None, 3))
    for name, (poly, lvl, *pri) in YARDS.items():
        out.append((sd.poly_dist((x, z), poly), lvl, "Ground" if "Yard" in name or "Court" in name else None,
                    pri[0] if pri else 2))
    for name, o in OPEN.items():
        out.append((sd.poly_dist((x, z), o["poly"]), o["level"](x, z), o["mat"], 2))
    for name, (pts, half, mat, kind) in STREETS.items():
        dist, lvl = seg_level(pts, (x, z))
        out.append((dist - half, lvl, mat, 1))
    return out


def height(x, z):
    nat = site.natural(x, z)
    if site.water(x, z) > nat + 0.3:
        return nat
    inside = [zz for zz in zones(x, z) if zz[0] <= 0]
    if inside:
        return max(inside, key=lambda zz: (zz[3], -zz[0]))[1]
    near = min(zones(x, z), key=lambda zz: zz[0])
    w = sd.smooth(1 - near[0] / BLEND)
    return nat + (near[1] - nat) * w


def material(x, z):
    if site.water(x, z) > site.natural(x, z) + 0.3:
        return 0
    inside = [zz for zz in zones(x, z) if zz[0] <= 0]
    if inside:
        m = max(inside, key=lambda zz: (zz[3], -zz[0]))[2]
        if m:
            return MATERIALS.index(m) + 1
    E, C = site.E, site.C
    old = int(site.MAT[int(round((z + E) / C)), int(round((x + E) / C))])
    return 1 if old in (2, 3) else 0   # an H01 road through the core that r6 does not keep -> grass


def write_layer():
    cols, rows = (X1 - X0) // 4 + 1, (Z1 - Z0) // 4 + 1
    hrows, mrows = [], []
    for r in range(rows):
        z = Z0 + r * 4
        hr, mr = [], []
        for c in range(cols):
            x = X0 + c * 4
            v = int(round((height(x, z) + 60) * 10))
            hr.append(ALPHA[v // 64] + ALPHA[v % 64])
            mr.append(ALPHA[material(x + 2, z + 2)])
        hrows.append("".join(hr))
        mrows.append("".join(mr))
    out = os.path.join(REPO, "src/server/Config/Landscape/HollowmereBlockoutR6.luau")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("--!strict\n-- GENERATED by tools/hollowmere/spatial/r6_blockout.py (A9 village-core blockout r6). Do not edit.\n")
        f.write("-- Grading layer over the H01v2 height grid, same format as HollowmereVillageCore: rows +z from z0, columns +x\n")
        f.write("-- from x0 (4-stud samples); heights 2 chars (h + 60) * 10; materials 1 char, A = keep.\nreturn {\n")
        f.write(f'\trevision = "r6-blockout",\n\tx0 = {X0},\n\tz0 = {Z0},\n\tcols = {cols},\n\trows = {rows},\n')
        f.write("\theights = {\n" + "".join(f'\t\t"{h}",\n' for h in hrows) + "\t},\n")
        f.write("\tmaterials = {\n" + "".join(f'\t\t"{m}",\n' for m in mrows) + "\t},\n}\n")
    return cols * rows


# ------------------------------------------------------------------------------------------------ site works
def site_works():
    # the market terrace's south retaining wall with the Market Steps (16 wide) down to the lower terrace
    for (x0, x1) in ((176, 224), (240, 262)):
        L = x1 - x0
        box("Retaining", V((x0 + x1) / 2, 41.0, -205.0), V(1, 0, 0), (L, 14.0, 2.0))
    for i in range(10):  # 10 steps of 1.06 from 47.6 to 37
        y = 37.0 + (i + 1) * 1.06
        box("Stair", V(232, (37.0 + y) / 2 - 0.5, -200 - 0.8 - i * 1.6 + 8), V(1, 0, 0), (16, y - 36.0, 1.6))
    # the well on the square, clear of the sewer hatch at (80, -198)
    box("Fixture", V(60, 35.0, -188), V(1, 0, 0), (6, 3, 6))
    # market stalls: 4 west and east of the island, each 10 x 6 with a 4-stud standing strip, 10 clear of the
    # Weighhouse (A10: 44 wide)
    for (x, z) in ((182, -246), (182, -230), (256, -246), (256, -230)):
        box("Stall", V(x, 47.0 + 1.75, z), V(0, 0, 1), (8, 3.5, 4))
        box("Awning", V(x, 47.0 + 8.5, z), V(0, 0, 1), (10, 0.4, 7))
    for name, (pts, half, mat, kind) in STREETS.items():   # every street along its centre line
        probes.append(dict(name=f"{name} ({kind}, {half * 2:g})", kind="route", pts=[[q[0], q[1]] for q in pts], rep=True))
    probes.append(dict(name="Village Square", kind="route", pts=[[56, -200], [84, -214], [104, -190], [76, -172]], rep=True))
    probes.append(dict(name="Market Place", kind="route", pts=[[184, -262], [254, -262], [254, -214], [184, -214], [184, -262]],
                       rep=True))
    probes.append(dict(name="P04 yard", kind="route", pts=[[177, -320], [199, -320], [199, -330], [177, -330]], rep=True))


# ------------------------------------------------------------------------------------------------ main
def main():
    frames = {pid: building(pid, p) for pid, p in PLOTS.items()}
    building("OVEN", OVEN)
    underground()
    site_works()
    # sockets: every v002 socket carried to its host in r6 (crosswalk hosts unchanged)
    for pid in frames:
        if pid in OLD["targets"]:
            sockets[pid] = carry_building(pid, frames[pid])
    sockets["UNDER"] = carry_site("UNDER", map_under)
    sockets["SITE"] = carry_site("SITE", map_site)
    graded = write_layer()
    # layout json (crosswalk_check reads targets -> sockets)
    lay = dict(revision="r6-blockout", targets={t: dict(label=PLOTS.get(t, {}).get("label", t), sockets=s) for t, s in sockets.items()})
    json.dump(lay, open(os.path.join(OUT_DOC, "layout_r6.json"), "w", encoding="utf-8"), indent=1)
    write_config()
    write_plan_png()
    np_ = sum(len(v) for v in parts.values()) + sum(len(v) for v in wedges.values())
    print(f"r6 blockout: {len(PLOTS)} plots + oven house, {np_} parts, {len(air)}+{len(air_under)}+{len(air_shaft)} air volumes, {len(ladders)} ladders, "
          f"{sum(len(s) for s in sockets.values())} sockets, {len(probes)} probe spaces, {graded} graded samples, {len(NUDGE_FAIL)} sockets without clear floor")


STYLE = {  # blockout colours and materials (Roblox Material names)
    "Plinth": ((120, 112, 100), "Slate"), "Floor": ((140, 104, 70), "WoodPlanks"), "Ceiling": ((120, 92, 64), "WoodPlanks"),
    "Partition": ((222, 214, 196), "SmoothPlastic"), "Stair": ((110, 80, 52), "WoodPlanks"), "Rail": ((90, 64, 40), "Wood"),
    "Furniture": ((96, 66, 42), "Wood"), "Fixture": ((150, 150, 150), "Concrete"), "Retaining": ((150, 140, 125), "Cobblestone"),
    "Stall": ((120, 86, 50), "Wood"), "Awning": ((180, 60, 50), "Fabric"), "Hatch": ((70, 60, 50), "WoodPlanks"),
    "SewerFloor": ((96, 70, 60), "Brick"), "SewerWall": ((140, 70, 55), "Brick"), "Channel": ((60, 80, 70), "Slate"),
    "CellarFloor": ((150, 135, 110), "Cobblestone"),
    "Roof:Slate": ((70, 80, 105), "Slate"), "Roof:Tile": ((170, 80, 55), "Brick"), "Roof:Thatch": ((190, 160, 90), "Grass"),
}


def write_config():
    styles = dict(STYLE)
    for pid, p in {**PLOTS, "OVEN": dict(tint=(170, 90, 70))}.items():
        styles[f"Wall:{pid}"] = (p["tint"], "SmoothPlastic")

    def rows(boxes):
        return "".join("\t\t\t{ " + ", ".join(f"{v:g}" for v in b) + " },\n" for b in boxes)

    o = ["--!strict", "-- GENERATED by tools/hollowmere/spatial/r6_blockout.py (A9 village-core blockout r6). Do not edit.",
         "-- Review only (Workspace LandscapePreview = \"HollowmereBlockout\"): plain parts, never saved into the place.",
         "-- Box = { x, y, z, Xx, Xy, Xz, Yx, Yy, Yz, sx, sy, sz } (as Config/VillageCore).",
         "export type Box = { number }",
         "export type Style = { color: Color3, material: string }",
         "export type Socket = { id: string, kind: string, host: string, at: Vector3 }",
         "export type Ladder = { foot: Vector3, head: Vector3, width: number, face: Vector3? }",
         "export type Probe = { name: string, kind: string, rep: boolean, box: Box?, pts: { Vector3 }? }",
         "export type Blockout = { revision: string, spawn: Vector3, styles: { [string]: Style }, parts: { [string]: { Box } }, "
         "wedges: { [string]: { Box } }, air: { Box }, airUnder: { Box }, airShaft: { Box }, ladders: { Ladder }, sockets: { Socket }, probes: { Probe } }",
         "local V = Vector3.new", "local B: Blockout = {", '\trevision = "r6-blockout",',
         "\tspawn = V(%g, %g, %g)," % SPAWN, "\tstyles = {"]
    for k, (col, mat) in sorted(styles.items()):
        o.append(f'\t\t["{k}"] = {{ color = Color3.fromRGB({col[0]}, {col[1]}, {col[2]}), material = "{mat}" }},')
    o.append("\t},")
    for name, coll in (("parts", parts), ("wedges", wedges)):
        o.append(f"\t{name} = {{")
        for k in sorted(coll):
            o.append(f'\t\t["{k}"] = {{\n' + rows(coll[k]) + "\t\t},")
        o.append("\t},")
    for name, coll in (("air", air), ("airUnder", air_under), ("airShaft", air_shaft)):
        o.append(f"\t{name} = {{\n" + "".join("\t\t{ " + ", ".join(f"{v:g}" for v in b) + " },\n" for b in coll) + "\t},")
    o.append("\tladders = {")
    for l in ladders:
        face = f", face = V({l['face'][0]:g}, {l['face'][1]:g}, {l['face'][2]:g})" if "face" in l else ""
        o.append(f"\t\t{{ foot = V({l['foot'][0]:g}, {l['foot'][1]:g}, {l['foot'][2]:g}), head = V({l['head'][0]:g}, "
                 f"{l['head'][1]:g}, {l['head'][2]:g}), width = {l['width']:g}{face} }},")
    o.append("\t},")
    o.append("\tsockets = {")
    for host, ss in sockets.items():
        for s in ss:
            o.append(f'\t\t{{ id = {json.dumps(s["id"], ensure_ascii=False)}, kind = "{s["kind"]}", host = "{host}", '
                     f'at = V({s["p"][0]:g}, {s["p"][1]:g}, {s["p"][2]:g}) }},')
    o.append("\t},")
    o.append("\tprobes = {")
    for p in probes:
        if "box" in p:
            o.append(f'\t\t{{ name = "{p["name"]}", kind = "{p["kind"]}", rep = {str(p["rep"]).lower()}, box = {{ '
                     + ", ".join(f"{v:g}" for v in p["box"]) + " } },")
        else:
            o.append(f'\t\t{{ name = "{p["name"]}", kind = "{p["kind"]}", rep = {str(p["rep"]).lower()}, pts = {{ '
                     + ", ".join(f"V({q[0]:g}, 0, {q[1]:g})" for q in p["pts"]) + " } },")
    o.append("\t},")
    o += ["}", "return B", ""]
    open(os.path.join(REPO, "src/server/Config/SpatialBlockout.luau"), "w", encoding="utf-8", newline="\n").write("\n".join(o))


def write_plan_png():
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, ax = plt.subplots(figsize=(16, 11))
    xs = np.arange(X0, X1 + 1, 4)
    zs = np.arange(Z0, Z1 + 1, 4)
    Hh = np.array([[height(x, z) for x in xs] for z in zs])
    ax.imshow(Hh, extent=[X0 - 2, X1 + 2, Z1 + 2, Z0 - 2], cmap="terrain", vmin=0, vmax=110, alpha=0.55)
    cs = ax.contour(xs, zs, Hh, levels=np.arange(20, 90, 2), colors="k", linewidths=0.3, alpha=0.5)
    W = np.array([[1.0 if site.water(x, z) > site.natural(x, z) + 0.3 else np.nan for x in xs] for z in zs])
    ax.imshow(W, extent=[X0 - 2, X1 + 2, Z1 + 2, Z0 - 2], cmap="Blues", vmin=0, vmax=1.5, alpha=0.8)
    for name, o in OPEN.items():
        p = np.array(o["poly"] + [o["poly"][0]])
        ax.fill(p[:, 0], p[:, 1], color="#d8c9a0", alpha=0.6)
        ax.text(p[:, 0].mean(), p[:, 1].mean(), name, fontsize=8, ha="center", style="italic")
    for name, (pts, half, mat, kind) in STREETS.items():
        p = np.array([q[:2] for q in pts])
        ax.plot(p[:, 0], p[:, 1], color="#a08860", lw=half * 2 * 0.78, alpha=0.7, solid_capstyle="butt")
        ax.text(p[:, 0].mean(), p[:, 1].mean(), f"{name}\n{half * 2:g} wide", fontsize=6.5, ha="center", color="#402000")
    for name, (poly, lvl, *_) in YARDS.items():
        p = np.array(poly + [poly[0]])
        ax.plot(p[:, 0], p[:, 1], "g--", lw=1)
    for pid, p in {**PLOTS, "OVEN": OVEN}.items():
        F = Frame(p)
        cs_ = [F.w(u, v, 0) for u, v in ((-p["W"] / 2, 0), (p["W"] / 2, 0), (p["W"] / 2, p["D"]), (-p["W"] / 2, p["D"]),
                                          (-p["W"] / 2, 0))]
        q = np.array([(c[0], c[2]) for c in cs_])
        ax.fill(q[:, 0], q[:, 1], color=np.array(p["tint"]) / 255, ec="k", lw=1.2)
        fr = F.w(0, 0, 0)
        ax.annotate("", xy=(fr[0] + F.f[0] * 5, fr[2] + F.f[2] * 5), xytext=(fr[0], fr[2]),
                    arrowprops=dict(arrowstyle="->", lw=1.2))
        ax.text(p["c"][0], p["c"][1], f"{pid}\n{p['label']}\n{p['W']}x{p['D']}, {p['n']:g} st", fontsize=6.5, ha="center",
                va="center")
    # r5 for comparison
    for pid, pl in site.plots.items():
        poly = site.plot(pid).get("poly")
        if poly:
            q = np.array(poly + [poly[0]])
            ax.plot(q[:, 0], q[:, 1], color="#c00000", lw=0.7, ls=":")
    for o in site.plan["open"]:
        q = np.array(o["poly"] + [o["poly"][0]])
        ax.plot(q[:, 0], q[:, 1], color="#c00000", lw=0.7, ls=":")
    p = np.array([(q[0], q[1]) for q in SEWER])
    ax.plot(p[:, 0], p[:, 1], color="#6040ff", lw=2, ls="--", label="U02 sewer (18 x 14)")
    ax.add_patch(plt.Rectangle((170, -258), 71, 44, fill=False, ec="#6040ff", lw=1.5, ls="-.", label="U01 cellar"))
    ax.set_xlim(X0, X1)
    ax.set_ylim(Z1, Z0)
    ax.set_aspect("equal")
    ax.grid(alpha=0.25)
    ax.legend(loc="lower right", fontsize=8)
    ax.set_title("Village core blockout r6 (A9): expanded spatial layout. Red dotted = r5 footprints and open spaces at the same "
                 "scale. Arrows = front doors.", fontsize=10)
    plt.savefig(os.path.join(OUT_DOC, "siteplan_r6.png"), dpi=110, bbox_inches="tight")


def _format_luau():
    """Generated Luau must pass StyLua (tools/check.ps1, CI): tools/hollowmere/luaufmt.py, loaded by path (-I safe)."""
    import importlib.util

    spec = importlib.util.spec_from_file_location("luaufmt", os.path.join(REPO, "tools/hollowmere/luaufmt.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod.format_files(os.path.join(REPO, "src/server/Config/SpatialBlockout.luau"),
                     os.path.join(REPO, "src/server/Config/Landscape/HollowmereBlockoutR6.luau"))


if __name__ == "__main__":
    main()
    _format_luau()
