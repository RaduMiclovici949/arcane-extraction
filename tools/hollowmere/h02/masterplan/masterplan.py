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
# r5 (founder A6 D1): Market Street climbs from the square to a market place on the level crest (y 40-41); the
# Weighhouse stands as an island hall in it, the Town Hall closes it from the east head, the road runs on east.
STREETS = [
    dict(id="MarketStreet", kind="high street (cobble)", half=6.0,
         pts=[(64, -199), (76, -204), (88, -207.5), (99, -209.5)]),
    dict(id="MillLane", kind="lane (cobble)", half=3.0,
         pts=[(47, -213), (50, -222), (51.5, -232), (51, -243)]),
    # service lane behind the north frontage, Mill Lane to the herb courtyard: yards, woodstore, back doors [P]
    dict(id="BackLane", kind="back lane (packed earth)", half=2.5,
         pts=[(51.5, -240), (66, -245), (84, -251), (98, -264), (125, -267), (152, -264)]),
    # Oven Passage: between the granary and the bakery, market place to back lane (shortcut, escape) [P]
    dict(id="OvenPassage", kind="alley (cobble)", half=1.75, pts=[(97.5, -224), (97.5, -252), (98, -264)]),
    # the H01v2 routes east (Watchtower Hill, Old Mine, Barley Fields share one line along z -212 to (201, -207)):
    # rerouted round the south side of the relocated Town Hall, rejoining that line at (201, -207)
    dict(id="EastRoad", kind="road (packed earth)", half=3.5, pts=[(150, -196), (166, -193.5), (182, -194), (194, -199), (201, -207)]),
]
# open spaces: footprints may not enter them (except island plots). The square keeps its two levels.
SQUARE = dict(id="VillageSquare", level_quay=31.0, level_upper=33.5,
              poly=[(32, -210), (46, -214), (58, -215.5), (66, -214.5), (70, -207), (68, -194), (64, -180), (50, -176), (36, -177)],
              quay_edge=[(43, -213), (41, -178)])
MARKET = dict(id="MarketPlace", level=None,  # graded to the crest; falls about 2 studs west to east-head steps
              poly=[(97, -215), (98, -201), (104, -194), (118, -191.5), (136, -190.5), (150, -193), (156, -199),
                    (156, -225), (148, -233), (130, -234), (112, -234), (100, -229)])
OPEN = [SQUARE, MARKET]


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


# ------------------------------------------------------------------ plots
# street plots: (street, s, side) with side +1 = left of travel (north), -1 = right (south). w = frontage, d = depth,
# set = setback. Free plots give the centre and the door yaw (0 = door faces +Z/south, 90 = west, 180 = north).
# programme: canonical rooms (Buildings_280 site rooms, legacy containers) + [P] household rooms, net studs^2;
# "ext" rooms are outdoor (court, yard, balcony) and are not counted against the floor area.
PLOTS = [
    # ---- the Village Square
    dict(id="P02", label="Mayor's House", type="wealthy residence (stone, symmetric, walled garden)", floors=2,
         free=(53, -166), yaw_deg=180, w=22, d=16, fill=(200, 190, 210),
         canon="legacy Mayor's House 'on the square' (MayorsHouse: wardrobe, 2 house chests, MayorsDesk)",
         occupant="H.N01 Mayor Aldous (methodical; work H.D02) [P residence, A6 D2]", legacy="Mayor's House @ V(44,0,-26)",
         programme=[("hall", 70), ("study (MayorsDesk, minutes copies)", 60), ("parlour", 80), ("kitchen", 60),
                    ("chamber", 60), ("second chamber", 50), ("stair", 24), ("walled garden", 220, "ext")]),
    dict(id="P03", label="Watch Post", type="Watch lock-up (stone, small)", floors=1, free=(35, -171), yaw_deg=180 + 12,
         w=10, d=9, fill=(170, 170, 190),
         canon="legacy constablePost (ConstableService), Brann's Watch quests (BookEm, HotPursuit, WatchRemediation)",
         occupant="H.N20 Constable Maeve Thorn (work); Brann (Watch quest giver)",
         legacy="constablePost V(-78,0,6); questGiver Brann V(-68,0,16)",
         programme=[("office + rota board", 34), ("cell", 20), ("kit store", 12)]),
    # ---- lower Market Street, south side (falls south to the valley)
    dict(id="P07", label="Smithy", type="workshop with open forge yard, smith's loft", floors=1.5,
         street="MarketStreet", s=8.0, side=-1, w=16, d=14, set=1.0, fill=(150, 130, 120),
         canon="legacy Blacksmith (3 BlacksmithRack, SupplyCrate)",
         occupant="Hobb Ember, smith [P new inhabitant, A6 D3]: Lark Ember's (GDE.NPC.H.D09.2, charcoal burner) elder "
                  "brother and her buyer; casts and stamps the market weights Edda tests",
         legacy="Blacksmith @ V(60,0,-176) facing N",
         programme=[("forge + anvil", 110), ("iron store (racks)", 40), ("loft: Hobb's room", 60),
                    ("forge yard (shoeing, quench trough)", 120, "ext")]),
    dict(id="P12", label="Holt House", type="narrow two-storey townhouse", floors=2,
         street="MarketStreet", s=27.0, side=-1, w=13, d=12, set=1.5, fill=(205, 200, 180),
         canon="H.N17 Sergeant Holt (patrol supervisor, work H.D02; catalog home H.HOME)",
         occupant="H.N17 Sergeant Holt [P residence, A6 D2]: between the Watch Post and the Town Hall",
         legacy="-",
         programme=[("kitchen-parlour", 60), ("chamber", 45), ("stair", 16), ("back yard", 60, "ext")]),
    # ---- lower Market Street, north side (uphill)
    dict(id="P11", label="Thorn House", type="small two-storey house, Watch-neat", floors=2,
         street="MarketStreet", s=14.5, side=+1, w=12, d=12, set=1.5, align=0.6, fill=(196, 206, 196),
         canon="H.N20 Constable Maeve Thorn (market patrol, work H.D01; catalog home H.HOME)",
         occupant="H.N20 Maeve Thorn [P residence, A6 D2]: a minute from the Watch Post and the market",
         legacy="-",
         programme=[("kitchen-parlour", 55), ("chamber", 45), ("stair", 16), ("yard", 50, "ext")]),
    dict(id="P13", label="Bakery Granary", type="stone granary + flour loft (bakery annex)", floors=2,
         street="MarketStreet", s=26.5, side=+1, w=12, d=16, set=1.5, align=0.6, fill=(222, 190, 140),
         canon="GDE.Site.H.D01.2 storage + the D01 story's 'impossible grain vault' (echo, not the vault itself)",
         occupant="H.N05 Agnes Crust; the flour debt chalked on its door [P]",
         legacy="Bakery GrainSack",
         programme=[("grain floor", 140), ("flour loft (hoist)", 140)]),
    # ---- the Market Place: island hall
    dict(id="P01", label="Weighhouse", type="civic island hall: vaulted arcade below, weigh-master's floor above",
         floors=2, free=(117, -212), yaw_deg=90, w=16, d=22, island=True, fill=(214, 200, 150),
         canon="GDE.Site.H.D01.1 Market Weighhouse (rooms: entry, public_hall, work, storage, balcony, exit); "
               "'a vaulted weighhouse'; D01 noticeboard + public scale",
         occupant="GDE.NPC.H.D01.1 Edda Scalehand (weights inspector, work)",
         legacy="noticeBoard (legacy square)",
         # market-house form: the open vaulted arcade IS the public hall (ground floor); the rest is upstairs
         programme=[("public_hall: open vaulted arcade, public scale", 240), ("stair core (+ restricted stair to U01)", 24),
                    ("entry (upper landing)", 20), ("work (two-loaf weighing)", 100), ("storage", 60),
                    ("weigh-master's room + duplicate ledgers", 90),
                    ("balcony (over the market)", 40, "ext"), ("exit (to the market)", 0)]),
    # ---- the Market Place: north frontage (south-facing shops, yards climbing to the back lane)
    dict(id="P04", label="Bakery", type="crooked jettied shop-house + brick oven house in the yard", floors=2,
         free=(108, -243.5), yaw_deg=0, w=16, d=18, fill=(232, 196, 150),
         canon="GDE.Site.H.D01.2 Market Bread Oven (rooms: entry, work, service_gallery, storage, cooling_niche, exit) "
               "+ legacy Bakery (MarketCounter, Cupboard, GrainSack); adjacent to D01.1",
         occupant="H.N05 Agnes Crust (baker) + GDE.NPC.H.D01.2 Perrin Rye (apprentice) [P homes, A6 D2]",
         legacy="Bakery @ V(30,0,-224)",
         programme=[("entry / shop", 40), ("work (bakehouse)", 100), ("service_gallery", 40), ("storage", 40),
                    ("cooling_niche", 16), ("Agnes: parlour", 70), ("Agnes: chamber", 50), ("stair", 20),
                    ("oven house + Perrin's garret over it", 90, "ext"), ("exit (yard to the passage)", 0)]),
    dict(id="P08", label="Linen Loft", type="three-storey jettied house, hoist gable", floors=3,
         free=(125.5, -243.5), yaw_deg=0, w=15, d=18, fill=(220, 180, 190),
         canon="GDE.Site.H.D01.3 Market Linen Loft (rooms: entry, archive, work, storage, hidden_alcove, reading_loft, "
               "exit) + legacy Tailor (MarketCounter, 2 Wardrobe); adjacent to D01.2",
         occupant="H.N07 Nora Threadwell (tailor, wry) [P home, A6 D2]",
         legacy="Tailor @ V(62,0,-224)",
         programme=[("entry / shop", 40), ("archive", 70), ("work", 100), ("storage", 50), ("hidden_alcove", 12),
                    ("reading_loft", 80), ("Nora: chamber + kitchen", 100), ("stairs", 40), ("exit", 0)]),
    dict(id="P06", label="Apothecary", type="thatched shop on a walled herb courtyard", floors=2,
         free=(142.5, -241.3), yaw_deg=-2, w=15, d=14, fill=(170, 210, 160),
         canon="GDE.Site.H.D01.4 Market Herbal Courtyard (rooms: entry, shelter, work, storage, open_court, exit) "
               "+ legacy Apothecary (3 ApothecaryShelf, MarketCounter); adjacent to D01.3",
         occupant="H.N02 Old Marta (herbalist, wry: 'pick above the floodline') [P home, A6 D2]",
         legacy="Apothecary @ V(126,0,-224)",
         programme=[("entry / shop", 40), ("work (still room)", 90), ("storage", 45), ("shelter (drying)", 40),
                    ("Marta: room + kitchen", 100), ("stair", 16), ("open_court (raised beds)", 170, "ext"),
                    ("exit (court gate to the back lane)", 0)]),
    # ---- the Market Place: south frontage (north-facing, gardens falling to the valley)
    dict(id="P09", label="Scalehand Cottage", type="small cottage (H02 golden sample, occupant variant)", floors=1.5,
         free=(110, -184.5), yaw_deg=180, w=17, d=12.5, fill=(236, 226, 200),
         canon="GDE.NPC.H.D01.1.private_rest (roster home anchor); H02 cottage typology",
         occupant="GDE.NPC.H.D01.1 Edda Scalehand: faces her Weighhouse across the market [P]",
         legacy="the H02 preview cottage",
         programme=[("hall (father's scale on the table)", 90), ("chamber", 45), ("ledger press", 12),
                    ("garden to the south", 90, "ext")]),
    dict(id="P05", label="Jeweler", type="tall narrow townhouse; external stair to the first-floor booth", floors=3,
         free=(128.5, -181.8), yaw_deg=180, w=12, d=15, base="undercroft", fill=(190, 210, 230),
         canon="GDE.Site.H.D01.5 Market Coin Repair Booth (floor 1; rooms: entry, stairs, work, lookout, storage, exit) "
               "+ legacy Jeweler (3 Lockbox, JewelCase); D01.4 across the place",
         occupant="H.N06 Edmund Gilt (jeweler, methodical) [P home, A6 D2]",
         legacy="Jeweler @ V(94,0,-224)",
         programme=[("shop + strongroom (lockboxes)", 80), ("ground workshop", 50), ("entry + stairs (external)", 24),
                    ("booth: work", 60), ("booth: lookout over the market", 24), ("booth: storage", 30),
                    ("Edmund: rooms on floor 2", 120), ("exit", 0)]),
    # ---- the east head of the Market Place (D02 masterplan later; placement and mass here)
    dict(id="P10", label="Town Hall (D02)", type="Watch + administrative hall (terminus landmark, clock stair)", floors=2,
         free=(166, -212), yaw_deg=90, w=24, d=20, base="podium", fill=(205, 205, 205),
         canon="H.D02 Town Hall sites D02.1-D02.6; relocated east to the market place head (A6 D1)",
         occupant="H.N01 Mayor Aldous (work), H.N17 Sergeant Holt", legacy="H01v2 site Town Hall @ (128,-218)",
         programme=[]),
]

MARKS = [
    dict(label="well", at=(55, -194)),
    dict(label="bridge (H01v2 Village Bridge)", at=(30, -186)),
    dict(label="river steps: Pip's market-day pitch (A6 D4)", at=(38, -179)),
    dict(label="sewer hatch (break-in)", at=(44, -205)),
    dict(label="Watch Post lock-up", at=(39, -176)),
    dict(label="forge yard", at=(66, -187)),
    dict(label="noticeboard + public scale (west arcade)", at=(104, -212)),
    dict(label="market stalls", at=(137, -212)),
    dict(label="cellar stair (Weighhouse stair core)", at=(120, -212)),
    dict(label="oven house + Perrin's garret", at=(104, -257)),
    dict(label="herb courtyard", at=(142, -255)),
    dict(label="belvedere terrace (valley view)", at=(146, -187)),
    dict(label="Town Hall steps + sewer shaft", at=(152, -206)),
]

# underground (UND-01/03): floor levels in world y; the H01v2 terrain is solid to y -40
UNDER = [
    dict(id="U01", label="Under-Market Cellar (GDE.Site.H.D01.6, H.D01.6)", host="P01", floor_y=28.0, height=7,
         poly=[(102, -226), (132, -229), (146, -222), (146, -200), (120, -196), (102, -202)],
         rooms=["entry (foot of the Weighhouse stair)", "descent", "work", "branch_chamber", "storage", "retreat",
                "exit (bricked arch, then a stair down to the sewer)"],
         access="restricted stair from the Weighhouse storage (canon: permit or existing crime flow); bread-shaped "
                "stalactites (canon direction)"),
    dict(id="U02", label="Sewers (legacy Sewers: 6 nooks incl. 2 SmugglersLockbox, 3 shafts, rats)", host="street",
         floor_y=12.0, height=6,
         line=[(-14, -200), (30, -196), (44, -205), (64, -200), (88, -207), (99, -209), (120, -205), (150, -206)],
         half=3.5,
         access="hatch on the square (break-in) + shaft at the Town Hall steps + outfall on the west bank past the "
                "bridge (passes under the river; hidden Sewer Outfall extraction)"),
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
        sq = sum(1 for q in pts for o in OPEN if inside(q, o["poly"]))
        wetn = sum(1 for q in pts if wet(*q))
        # door approach: 3 studs out of the door lands on a street or the square
        ap = tuple(np.array(g["door"]) + g["n"] * 3)
        approach = any(street_dist(ap, st) <= st["half"] + 0.5 for st in STREETS) or any(inside(ap, o["poly"]) for o in OPEN)
        # programme (A6 D1): canonical + household rooms must fit the usable floor area (82% of gross per storey)
        need = sum(r[1] for r in p.get("programme", []) if len(r) < 3)
        usable = 0.82 * p["w"] * p["d"] * p["floors"]
        rows.append(dict(id=p["id"], label=p["label"], floor_y=floor, fill_studs=round(fill, 1), cut_studs=round(cut, 1),
                         street_hits=sorted(set(hit)), square_cells=sq, wet_cells=wetn, approach=approach,
                         area=p["w"] * p["d"], floors=p["floors"], base=p.get("base", "plinth"), programme_net=need, usable=round(usable)))
        if need > usable:
            fails.append(f"{p['id']} {p['label']}: programme {need} > usable {usable:.0f}")
        if hit:
            fails.append(f"{p['id']} {p['label']}: footprint inside street {sorted(set(hit))}")
        if p.get("island"):
            if sq < 0.95 * len(pts):
                fails.append(f"{p['id']} {p['label']}: island not inside its open space")
        elif sq:
            fails.append(f"{p['id']} {p['label']}: footprint inside an open space ({sq} cells)")
        if wetn:
            fails.append(f"{p['id']} {p['label']}: footprint over water ({wetn} cells)")
        if not approach:
            fails.append(f"{p['id']} {p['label']}: door does not open onto a street or the square")
        # a plinth/skirt up to 4; a declared base takes more: podium with steps (<= 6) or a back undercroft storey (<= 9)
        limit = {"podium": 6.0, "undercroft": 9.0}.get(p.get("base", ""), 4.0)
        if fill > limit:
            fails.append(f"{p['id']} {p['label']}: needs {fill:.1f} studs of fill (limit {limit} for base "
                         f"{p.get('base', 'plinth')})")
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
    bed = min(hgt(*q) for q in [(x, -197) for x in range(14, 34)])  # where U02 crosses the river
    sewer_top = UNDER[1]["floor_y"] + UNDER[1]["height"]
    under_rows.append(dict(id="U02-river", label="sewer under the river", riverbed_min=round(bed, 1), crown=sewer_top,
                           clearance=round(bed - sewer_top, 1)))
    if bed - sewer_top < 2:
        fails.append(f"U02: riverbed {bed:.1f} too close to the sewer crown {sewer_top}")
    plan = dict(
        revision="MP-village-core-r5", landscape="H01v2-r1",
        streets=[dict(id=s["id"], kind=s["kind"], half=s["half"], pts=s["pts"]) for s in STREETS],
        square=SQUARE, open=OPEN,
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
    print(f"{'id':4} {'label':18} {'floor':>6} {'fill':>5} {'cut':>5} {'area':>6} fl  {'prog':>5}/{'use':<5} approach")
    for r in rows:
        print(f"{r['id']:4} {r['label'][:18]:18} {r['floor_y']:6.1f} {r['fill_studs']:5.1f} {r['cut_studs']:5.1f} {r['area']:6} "
              f"{r['floors']:<3} {r['programme_net']:5}/{r['usable']:<5} {r['approach']}")
    for r in under_rows:
        print("  ", r)
    print("FAILURES" if fails else "ALL CHECKS PASS", *fails, sep="\n  ")
    return plan


if __name__ == "__main__":
    run(sys.argv[1] if len(sys.argv) > 1 else ".")
