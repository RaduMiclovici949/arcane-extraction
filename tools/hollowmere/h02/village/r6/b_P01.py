"""P01 Weighhouse on r6 (GDE.Site.H.D01.1 Market Weighhouse): Edda Scalehand (D01.1) keeps the public scale and the tally.

Identity (v002, kept): the civic heart of the market. An open ashlar arcade below where weighing is done in public; a
close-studded oak hall in ochre limewash above; a hipped slate roof with a timber lantern carrying the weigh bell; a
balcony over the stalls.
r6 (A10): 44 x 32 x 2 storeys. The arcade hall is open on three sides (the r6 island rule: 9-wide, 12-high bays, cut
here as round arches springing at 7.5 so the crown meets the 12 clearance); the closed ashlar back holds both stairs:
the public flight up to the hall and the restricted flight down to U01. Upstairs the weigh-master's office (east) and
the records room (west); the balcony door on the west wall opens onto a gallery over the arcade.
"""
TINT = {"Plaster": (222, 192, 142), "Plaster_In": (238, 228, 206)}   # ochre limewash outside, pale inside
b = B()
pl = Plan("P01")
E = 0.6
TOP = 13.4                     # the arcade's coursed spandrels stop under the hall's sole plate
SW = pl.walls(E)
t_ = WALL_T + E
# ---- ground storey: the arcade on the island sides, the closed stair core behind
for side in SIDES:
    w = SW[side]
    lo = base_level(pl, w)
    if side == "back":
        stone_storey(w, lo, STOREY + 0.6, pl.ops(side, w, 0), style="ashlar", seed=seed_of(11, side), phase=0)
        continue
    bays, gap = pl.arcade_bays(side, w)
    piers = ([bays[0]["u0"] - gap / 2] + [(a["u1"] + c["u0"]) / 2 for a, c in zip(bays, bays[1:])]
             + [bays[-1]["u1"] + gap / 2])
    arcade(w, piers, pw=gap, spring=12.0 - 4.5, top=TOP, key="Ashlar", seed=seed_of(12, side))
    m = wbasis(w)
    for u in piers:   # pier plinths down to the ground, one collider per pier
        if lo < -0.05:
            box("Ashlar", wp(w, u, lo / 2, 0), (gap + 0.3, -lo, w["t"] + 0.3), m, chamfer=0.1)
        B().collider(wp(w, u, (lo + TOP) / 2, 0), (gap, TOP - lo, w["t"]), m)
    for bay in bays:   # the threshold flags across the wall line under each bay (walked on: one collider)
        tc = wp(w, (bay["u0"] + bay["u1"]) / 2, -0.4, 0)
        box("Stone", tc, (bay["u1"] - bay["u0"] + 0.2, 0.8, w["t"] + 0.3), m, jitter=0.02, chamfer=0.1)
        B().collider(tc, (bay["u1"] - bay["u0"], 0.8, w["t"]), m)
    for bay in bays:   # over each bay: the spandrel band above the 12 clearance
        B().collider(wp(w, (bay["u0"] + bay["u1"]) / 2, (12.0 + TOP) / 2 + 0.3, 0), (bay["u1"] - bay["u0"], TOP - 12.0 + 0.6, w["t"]), m)
    string_course(w, TOP + 0.3)
for sx in (-1, 1):   # ashlar corner columns where the arcades meet
    for sz in (-1, 1):
        cx, cz = sx * (pl.hu + E - t_ / 2), sz * (pl.hd + E - t_ / 2)
        lo = min(b.ground(cx + sx * t_, cz + sz * t_), 0.0) - 1.2
        box("Ashlar", (cx, (lo + TOP + 0.6) / 2, cz), (t_ + 0.2, TOP + 0.6 - lo, t_ + 0.2), chamfer=0.12)
        B().collider((cx, (lo + TOP) / 2, cz), (t_, TOP - lo, t_))
string_course(SW["back"], TOP + 0.3)
# ---- the hall: close-studded oak in ochre limewash, the balcony door on the west wall
DOORS = {("left", 14): ("P01.BalconyDoor", "none")}
UP = storeys(pl, lambda side, k: "frame" if k == 1 else None, doors=DOORS, seed=13, lights=3, close=SIDES, steps=False)
# the gallery over the west arcade: oak deck on curved brackets, a turned balustrade, reached from the balcony door
lw = UP[("left", 1)]
bd = next(o for o in pl.ops("left", lw, 1) if o["r6"] == "door")
GU, GL, GP = (bd["u0"] + bd["u1"]) / 2, 16.0, 4.0
gm = wbasis(lw)
o_ = wp(lw, GU, STOREY - 0.4, lw["t"] / 2 + E + GP / 2)
box("Boards_Deck", o_, (GL, 0.6, GP), gm, jitter=0.02)
B().collider(o_ - YV * 0.1, (GL, 0.8, GP), gm)
for i in range(5):
    uu = GU - GL / 2 + 0.6 + i * (GL - 1.2) / 4
    prism("Oak", [(0.0, 0.0), (0.0, -2.6), (GP - 0.4, 0.0)], 0.6, wp(lw, uu, STOREY - 0.7, lw["t"] / 2 + E),
          Matrix((lw["n"], YV, lw["n"].cross(YV))).transposed())
ga, gb = wp(lw, GU - GL / 2 + 0.3, STOREY, lw["t"] / 2 + E + GP - 0.3), wp(lw, GU + GL / 2 - 0.3, STOREY, lw["t"] / 2 + E + GP - 0.3)
balustrade(ga, gb)
for p_, q_ in ((ga, ga - lw["n"] * (GP - 0.3)), (gb, gb - lw["n"] * (GP - 0.3))):
    balustrade(q_, p_)
for p_, q_ in ((ga, gb), (ga, ga - lw["n"] * (GP - 0.3)), (gb, gb - lw["n"] * (GP - 0.3))):
    d_ = q_ - p_
    B().collider((p_ + q_) / 2 + YV * 1.75, (max(d_.length, 0.5), 3.5, 0.5), frame(d_, YV))
# ---- the hipped slate roof and the timber lantern with the weigh bell on the ridge (over the bell socket, u -2)
roof6(pl, "slate", pitch=47, hip=(1.0, 1.0), e=E, eave=2.0, verge=1.6, seed=23)
ridge = pl.H + SLAB + (pl.hd + E) * math.tan(math.radians(47))
box("Oak", (-2.0, ridge - 1.6, 0.0), (6.4, 3.2, 6.4), jitter=0.02)
cupola((-2.0, ridge - 0.2, 0.0), size=6.0, h=5.4, roof_h=4.6)
tie_beams(pl, n=4)
# ---- inside: the arcade hall (flags), the office and the records room
interior(pl, ground="flags", along="x")
nb, na, nn = wall_frame(pl, "back", -13.9, 6.5)   # the noticeboard on the back wall over the bench
box("Oak", nb + nn * 0.2, (7.0, 4.6, 0.4), Matrix((na, YV, nn)).transposed(), jitter=0.02)
r = random.Random(14)
for i in range(7):
    with paint(r.choice((19, 19, 25, 41))):
        box("Props", nb + nn * 0.45 + na * r.uniform(-2.8, 2.8) + YV * r.uniform(-1.4, 1.4), (r.uniform(0.9, 1.4), r.uniform(1.1, 1.6), 0.05),
            Matrix((na, YV, nn)).transposed() @ Matrix.Rotation(r.uniform(-0.12, 0.12), 3, "Z"))
for side, at, goods, sd in (("back", -10.0, "books", 15), ("back", -16.0, "books", 16), ("front", 15.0, "books", 17)):
    wall_shelf(pl, 1, side, at, L=5.0, goods=goods, seed=sd)
peg_rail(pl, 1, "right", 16.0, L=5.0, items=("cloak", "basket", "cloak"), seed=18)
rug(pl, 1, 11.0, 9.0, 8.0, 6.0, cell=45)
