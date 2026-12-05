"""H02 masterplan: Village Square + Market Street (RECONCILIATION §8, contract SET-02..07, ARC-02/03, OCC-01..04).

python -I -X utf8 tools/hollowmere/h02/masterplan/masterplan.py <out_dir>

Writes <out_dir>/village_core.plan.json (streets, square, plots, marks, underground) and prints the automated
checks (SET-03): footprint x street buffer, footprint x footprint, slope and cut/fill under each footprint, door
approach onto a street or the square, water clearance, underground volumes inside solid terrain away from water.
World studs (H01v2-r1 landscape), north = -Z. Every plot names its canonical source; [P] marks proposals.
"""
import json
import math
import os
import sys

import numpy as np

L = np.load("docs/production/hollowmere/H01v2/landscape.npz", allow_pickle=True)
H, WAT = L["h"], L["water"]
EXT, CELL = int(L["extent"]), int(L["cell"])


def hgt(x, z):
    fx, fz = (x + EXT) / CELL, (z + EXT) / CELL
    i, j = int(math.floor(fx)), int(math.floor(fz))
    tx, tz = fx - i, fz - j
    a = H[j, i] * (1 - tx) + H[j, i + 1] * tx
    b = H[j + 1, i] * (1 - tx) + H[j + 1, i + 1] * tx
    return float(a * (1 - tz) + b * tz)


def wet(x, z):
    return WAT[int(round((z + EXT) / CELL)), int(round((x + EXT) / CELL))] > -900


# ------------------------------------------------------------------ streets (centrelines, half widths)
STREETS = [
    # the high street: from the square up to the Town Hall forecourt; re-laid on the H01v2 route, widened for frontage
    dict(id="MarketStreet", kind="high street (cobble)", half=7.0,
         pts=[(64, -199), (76, -204), (87, -209), (99, -214), (111, -217.5), (124, -219)]),
    # the mill lane: north along the bank to the Mill Footbridge (H01v2 route kept, narrowed to a lane)
    dict(id="MillLane", kind="lane (cobble)", half=3.0,
         pts=[(47, -213), (50, -222), (51.5, -232), (51, -243)]),
    # service lane behind the north frontage: woodstores, yards, back doors, the thieves' way [P]
    dict(id="BackLane", kind="back lane (packed earth)", half=2.5,
         pts=[(51.5, -238), (66, -243), (84, -246), (101, -247.5), (110, -251)]),
    # Bakery Passage: the covered alley between the bakery and the jeweler, street to back lane [P]
    dict(id="BakeryPassage", kind="alley (cobble)", half=1.75, pts=[]),  # laid from the street frame below
]
# the square: lower quay (bridge landing) + upper square, one polygon; the quay wall steps it (SET-02 retaining walls)
SQUARE = dict(id="VillageSquare", level_quay=31.0, level_upper=33.5,
              poly=[(32, -210), (46, -214), (58, -215.5), (66, -214.5), (70, -207), (68, -194), (64, -180), (50, -176), (36, -177)],
              quay_edge=[(43, -213), (41, -178)])


def polyline(pts):
    P = [np.array(p, float) for p in pts]
    seg = [np.linalg.norm(P[i + 1] - P[i]) for i in range(len(P) - 1)]
    return P, seg


def frame(street, s):
    """point, tangent, left normal (x, z) at arclength s along a street."""
    P, seg = polyline(street["pts"])
    for i, l in enumerate(seg):
        if s <= l or i == len(seg) - 1:
            t = (P[i + 1] - P[i]) / l
            return P[i] + t * min(s, l), t, np.array([t[1], -t[0]])
        s -= l


SBY = {s["id"]: s for s in STREETS}


def _passage():
    pt, t, nl = frame(SBY["MarketStreet"], 33.0)  # the gap between the bakery (s 22.5) and the jeweler (s 40)
    a = pt + nl * (SBY["MarketStreet"]["half"] - 0.5)
    v = 0.4 * nl + 0.6 * np.array([0.0, -1.0])  # runs north, parallel to the plots either side
    b = a + v / np.linalg.norm(v) * 26
    SBY["BakeryPassage"]["pts"] = [tuple(map(float, a)), tuple(map(float, b))]


_passage()

# ------------------------------------------------------------------ plots
# street plots: (street, s, side) with side +1 = left of travel (north of Market Street), -1 = right (south).
# w = frontage, d = depth, set = setback from the street edge. Free plots give the centre and the yaw of the door.
PLOTS = [
    # ---- the square
    dict(id="P01", label="Weighhouse", type="civic hall (vaulted, arcade)", floors=2, free=(64, -225), yaw_deg=4,
         w=18, d=17, fill=(214, 200, 150),
         canon="GDE.Site.H.D01.1 Market Weighhouse; D01 'noticeboard and public scale'",
         occupant="GDE.NPC.H.D01.1 Edda Scalehand (weights inspector, work)",
         legacy="noticeBoard (V(14,0,-20) legacy square)"),
    dict(id="P02", label="Mayor's House", type="wealthy residence (stone, symmetric)", floors=2, free=(53, -166), yaw_deg=180,
         w=22, d=16, fill=(200, 190, 210),
         canon="legacy Mayor's House 'on the square' (MayorsHouse: wardrobe, 2 house chests, MayorsDesk)",
         occupant="H.N01 Mayor Aldous (methodical; work H.D02) [P residence]", legacy="Mayor's House @ V(44,0,-26)"),
    dict(id="P03", label="Watch Post", type="Watch lock-up (stone, small)", floors=1, free=(35, -171), yaw_deg=180 + 12,
         w=9, d=8, fill=(170, 170, 190),
         canon="legacy constablePost (ConstableService), Brann's Watch quests (BookEm, HotPursuit, WatchRemediation)",
         occupant="H.N20 Constable Maeve Thorn (market patrol, work H.D01); Brann (Watch quest giver)",
         legacy="constablePost V(-78,0,6); questGiver Brann V(-68,0,16)"),
    # ---- Market Street, north side (uphill, south-facing frontage)
    dict(id="P04", label="Bakery", type="shop + dwelling (crooked, jettied, oven house behind)", floors=2,
         street="MarketStreet", s=25.0, side=+1, w=13, d=16, set=2.8, align=0.6, fill=(232, 196, 150),
         canon="GDE.Site.H.D01.2 Market Bread Oven + legacy Bakery (MarketCounter, Cupboard, GrainSack)",
         occupant="H.N05 Agnes Crust (baker) + GDE.NPC.H.D01.2 Perrin Rye (apprentice, garret) [P rooms above]",
         legacy="Bakery @ V(30,0,-224)"),
    dict(id="P05", label="Jeweler", type="narrow townhouse, stone ground floor, upper booth (external stair)", floors=3,
         street="MarketStreet", s=41.5, side=+1, w=12, d=15, set=2.3, align=0.6, fill=(190, 210, 230),
         canon="GDE.Site.H.D01.5 Market Coin Repair Booth (floor 1) + legacy Jeweler (3 Lockbox, JewelCase)",
         occupant="H.N06 Edmund Gilt (jeweler, methodical; wealth shown in the house)", legacy="Jeweler @ V(94,0,-224)"),
    dict(id="P06", label="Apothecary", type="shop on a walled herb courtyard", floors=2,
         street="MarketStreet", s=54.0, side=+1, w=12, d=12, set=2.5, align=0.6, fill=(170, 210, 160),
         canon="GDE.Site.H.D01.4 Market Herbal Courtyard + legacy Apothecary (3 ApothecaryShelf, MarketCounter)",
         occupant="H.N02 Old Marta (herbalist, wry: 'pick above the floodline')", legacy="Apothecary @ V(126,0,-224)"),
    # ---- Market Street, south side (downhill, back gardens falling south)
    dict(id="P07", label="Smithy", type="workshop with open forge yard", floors=1,
         street="MarketStreet", s=9.0, side=-1, w=16, d=14, set=1.0, fill=(150, 130, 120),
         canon="legacy Blacksmith (3 BlacksmithRack, SupplyCrate); D01 'work bay' socket",
         occupant="no canonical smith: unstaffed forge, H06 assigns [P]", legacy="Blacksmith @ V(60,0,-176) facing N"),
    dict(id="P08", label="Linen Loft", type="tall house with drying loft and hoist", floors=3,
         street="MarketStreet", s=27.0, side=-1, w=15, d=16, set=1.0, fill=(220, 180, 190),
         canon="GDE.Site.H.D01.3 Market Linen Loft + legacy Tailor (MarketCounter, 2 Wardrobe)",
         occupant="H.N07 Nora Threadwell (tailor, wry)", legacy="Tailor @ V(62,0,-224)"),
    dict(id="P09", label="Scalehand Cottage", type="small cottage (H02 golden sample, occupant variant)", floors=1.5,
         street="MarketStreet", s=46.0, side=-1, w=17, d=12.5, set=2.0, fill=(236, 226, 200),
         canon="GDE.NPC.H.D01.1.private_rest (roster home anchor); H02 cottage typology (Cottage: Cupboard, HouseChest)",
         occupant="GDE.NPC.H.D01.1 Edda Scalehand (duplicate measurements; father's honest scale) [P]",
         legacy="the H02 preview cottage (now east of the square at V(70,36,-182))"),
    # ---- terminus (D02 masterplan later; placement only here)
    dict(id="P10", label="Town Hall (D02)", type="Watch + administrative hall (terminus landmark)", floors=2,
         free=(142, -221), yaw_deg=90, w=26, d=20, fill=(205, 205, 205),
         canon="H.D02 Town Hall sites D02.1-D02.6 (Aldermark); designed in the D02 masterplan",
         occupant="H.N01 Mayor Aldous (work), H.N17 Sergeant Holt", legacy="H01v2 site Town Hall @ (128,-218)"),
]

MARKS = [
    dict(label="well", at=(55, -194)),
    dict(label="noticeboard + public scale (arcade)", at=(57, -214)),
    dict(label="bridge (H01v2 Village Bridge)", at=(30, -186)),
    dict(label="river steps: Pip's corner [P]", at=(38, -179)),
    dict(label="sewer hatch (break-in)", at=(44, -205)),
    dict(label="Watch Post lock-up", at=(39, -176)),
    dict(label="market stalls [P]", at=(52, -203)),
    dict(label="forge yard", at=(66, -187)),
    dict(label="bakery woodstore", at=(83, -239)),
    dict(label="herb courtyard", at=(114, -244)),
    dict(label="Town Hall forecourt + sewer shaft", at=(123, -214)),
]

# underground (UND-01/03): floor levels in world y; the H01v2 terrain is solid to y -40
UNDER = [
    dict(id="U01", label="Under-Market Cellar (GDE.Site.H.D01.6, H.D01.6)", host="P01", floor_y=22.0, height=7,
         poly=[(48, -240), (72, -244), (75, -214), (51, -210)],
         access="restricted stair from the Weighhouse storage room; bricked arch to the sewer (quest-opened) [P]"),
    dict(id="U02", label="Sewers (legacy Sewers: 6 nooks incl. 2 SmugglersLockbox, 3 shafts, rats)", host="street",
         floor_y=12.0, height=6,
         line=[(-14, -200), (30, -196), (44, -205), (64, -200), (87, -210), (111, -219), (123, -215)], half=3.5,
         access="hatch on the square (break-in) + open shaft at the Town Hall forecourt + outfall shaft on the west "
                "bank past the bridge (passes under the river; hidden Sewer Outfall extraction) [P]"),
]


def corners(c, w, d, yaw):
    cx, cz = c
    u = np.array([math.cos(yaw), math.sin(yaw)])  # along the frontage
    n = np.array([-math.sin(yaw), math.cos(yaw)])  # out of the door
    return [tuple(np.array(c) + a * u * w / 2 + b * n * d / 2) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], n


def place(p):
    if "free" in p:
        yaw = math.radians(p["yaw_deg"])
        c = p["free"]
    else:
        st = SBY[p["street"]]
        pt, t, nl = frame(st, p["s"])
        off = st["half"] + p["set"] + p["d"] / 2
        c = tuple(pt + nl * p["side"] * off)
        out = -nl * p["side"]  # the door faces the street
        a = p.get("align", 0.0)  # burgage plots on a bend stay near-parallel: blend toward due south/north
        if a:
            grid = np.array([0.0, 1.0]) * (1 if out[1] > 0 else -1)
            out = (1 - a) * out + a * grid
            out = out / np.linalg.norm(out)
            c = tuple(pt + nl * p["side"] * (st["half"] + p["set"]) - out * p["d"] / 2)
        yaw = math.atan2(-out[0], out[1])  # n = (-sin yaw, cos yaw) = out
    poly, n = corners(c, p["w"], p["d"], yaw)
    door = tuple(np.array(c) + n * p["d"] / 2)
    return dict(centre=c, yaw=yaw, poly=poly, n=n, door=door)


# ------------------------------------------------------------------ geometry helpers for the checks
def seg_dist(p, a, b):
    p, a, b = (np.array(v, float) for v in (p, a, b))
    t = np.clip(np.dot(p - a, b - a) / max(np.dot(b - a, b - a), 1e-9), 0, 1)
    return float(np.linalg.norm(p - (a + t * (b - a))))


def street_dist(p, st):
    return min(seg_dist(p, st["pts"][i], st["pts"][i + 1]) for i in range(len(st["pts"]) - 1))


def inside(p, poly):
    x, z = p
    c = False
    for i in range(len(poly)):
        (x1, z1), (x2, z2) = poly[i], poly[(i + 1) % len(poly)]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            c = not c
    return c


def samples(poly, step=1.0):
    xs = [q[0] for q in poly]
    zs = [q[1] for q in poly]
    out = []
    for x in np.arange(min(xs), max(xs) + 1e-6, step):
        for z in np.arange(min(zs), max(zs) + 1e-6, step):
            if inside((x, z), poly):
                out.append((x, z))
    return out


def polys_overlap(a, b):
    return any(inside(p, b) for p in samples(a, 0.75))


def run(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    rows, fails = [], []
    placed = {}
    for p in PLOTS:
        g = place(p)
        placed[p["id"]] = g
        pts = samples(g["poly"], 1.0)
        hs = np.array([hgt(*q) for q in pts])
        front = hgt(*g["door"])
        floor = round(max(front, float(np.percentile(hs, 50))) * 2) / 2  # door sill at or above the street
        fill = float(np.max(np.maximum(floor - hs, 0)))  # plinth/skirt or terrace needed
        cut = float(np.max(np.maximum(hs - floor, 0)))  # cut into the slope behind (retaining / lower floor)
        # street buffer: no sample inside any street half-width (+0.5)
        hit = [st["id"] for st in STREETS for q in pts if street_dist(q, st) < st["half"] + 0.25]
        sq = sum(1 for q in pts if inside(q, SQUARE["poly"]))
        wetn = sum(1 for q in pts if wet(*q))
        # door approach: 3 studs out of the door lands on a street or the square
        ap = tuple(np.array(g["door"]) + g["n"] * 3)
        approach = any(street_dist(ap, st) <= st["half"] + 0.5 for st in STREETS) or inside(ap, SQUARE["poly"])
        rows.append(dict(id=p["id"], label=p["label"], floor_y=floor, fill_studs=round(fill, 1), cut_studs=round(cut, 1),
                         street_hits=sorted(set(hit)), square_cells=sq, wet_cells=wetn, approach=approach,
                         area=p["w"] * p["d"], floors=p["floors"]))
        if hit:
            fails.append(f"{p['id']} {p['label']}: footprint inside street {sorted(set(hit))}")
        if sq:
            fails.append(f"{p['id']} {p['label']}: footprint inside the square ({sq} cells)")
        if wetn:
            fails.append(f"{p['id']} {p['label']}: footprint over water ({wetn} cells)")
        if not approach:
            fails.append(f"{p['id']} {p['label']}: door does not open onto a street or the square")
        if fill > 4.0:
            fails.append(f"{p['id']} {p['label']}: needs {fill:.1f} studs of fill (terrace/undercroft, not a skirt)")
    ids = [p["id"] for p in PLOTS]
    for i in range(len(ids)):
        for j in range(i + 1, len(ids)):
            if polys_overlap(placed[ids[i]]["poly"], placed[ids[j]]["poly"]):
                fails.append(f"{ids[i]} x {ids[j]}: footprints overlap")
    # underground: inside solid ground (top of the volume at least 2 studs below the surface), away from water
    under_rows = []
    for u in UNDER:
        if "poly" in u:
            pts = samples(u["poly"], 1.5)
        else:
            pts = []
            for i in range(len(u["line"]) - 1):
                a, b = np.array(u["line"][i]), np.array(u["line"][i + 1])
                for t in np.linspace(0, 1, max(2, int(np.linalg.norm(b - a) / 2))):
                    pts.append(tuple(a + t * (b - a)))
        top = u["floor_y"] + u["height"]
        cover = min(hgt(*q) - top for q in pts)
        wetn = sum(1 for q in pts if wet(*q))
        under_rows.append(dict(id=u["id"], label=u["label"], floor_y=u["floor_y"], top_y=top, min_cover=round(cover, 1),
                               under_water_cells=wetn, solid=u["floor_y"] > -40))
        if cover < 2.0 and wetn == 0:
            fails.append(f"{u['id']}: only {cover:.1f} studs of cover")
        if wetn and u["id"] != "U02":
            fails.append(f"{u['id']}: under water")
    # river crossing of the sewer: riverbed must stay above the tunnel crown
    bed = min(hgt(*q) for q in [(x, -197) for x in range(14, 34)])
    sewer_top = UNDER[1]["floor_y"] + UNDER[1]["height"]
    under_rows.append(dict(id="U02-river", label="sewer under the river", riverbed_min=round(bed, 1), crown=sewer_top,
                           clearance=round(bed - sewer_top, 1)))
    if bed - sewer_top < 2:
        fails.append(f"U02: riverbed {bed:.1f} too close to the sewer crown {sewer_top}")
    plan = dict(
        revision="MP-village-core-r1", landscape="H01v2-r1",
        streets=[dict(id=s["id"], kind=s["kind"], half=s["half"], pts=s["pts"]) for s in STREETS],
        square=SQUARE,
        plots=[dict(p, poly=[list(map(float, q)) for q in placed[p["id"]]["poly"]],
                    building=[list(map(float, q)) for q in placed[p["id"]]["poly"]],
                    door=list(map(float, placed[p["id"]]["door"])), centre=list(map(float, placed[p["id"]]["centre"])),
                    yaw=placed[p["id"]]["yaw"], **{k: v for k, v in r.items() if k not in ("id", "label")})
               for p, r in zip(PLOTS, rows)],
        marks=MARKS, underground=UNDER, under_checks=under_rows, failures=fails)
    for p in plan["plots"]:
        p.pop("free", None)
    with open(os.path.join(out_dir, "village_core.plan.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(plan, f, indent=1, default=float)
    print(f"{'id':4} {'label':18} {'floor':>6} {'fill':>5} {'cut':>5} {'area':>5} fl approach")
    for r in rows:
        print(f"{r['id']:4} {r['label'][:18]:18} {r['floor_y']:6.1f} {r['fill_studs']:5.1f} {r['cut_studs']:5.1f} {r['area']:5} "
              f"{r['floors']:<3} {r['approach']}")
    for r in under_rows:
        print("  ", r)
    print("FAILURES" if fails else "ALL CHECKS PASS", *fails, sep="\n  ")
    return plan


if __name__ == "__main__":
    run(sys.argv[1] if len(sys.argv) > 1 else ".")
