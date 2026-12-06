"""P04 Bakery on r6 (GDE.Site.H.D01.2 Market Bread Oven): Agnes Crust (H.N05) and her apprentice Perrin Rye (D01.2).

Identity (v002, kept): a crooked, jettied shop-house in flour-white limewash under warm clay tiles, facing the
Weighhouse across the market (the loaf and the scale stare at each other); rubble side and back walls, an oak shopfront
with the stall-board counter and the propped shutter beside the shop door; the upper storey jettied over the market
and the west side, panel-framed and racked; a brick oven house in the yard with its flue (the draft rune), Perrin's
garret over the oven and the woodstore.
r6 (A10): 30 x 44 x 2 storeys, the gable to the market; the shop across the front, the bakehouse behind the partition,
the stair up the west wall, Agnes's room over the shop and the flour store behind; the oven house is the r6 OVEN plot
(28 x 22, 1.75 storeys) in the yard, built here so its sockets stay with the Bakery.
"""
TINT = {"Plaster": (250, 246, 236), "Plaster_In": (246, 242, 232)}   # flour-white limewash
b = B()
pl = Plan("P04")
E = 0.4                                   # masonry 1.8 thick (r6 1.4 + 0.4 outward)
SW = pl.walls(E)
DOORS = {("front", 15): ("P04.ShopDoor", "lockpick"), ("back", 6): ("P04.BackDoor", "lockpick")}

# ---- ground storey: rubble side and back walls (dressed openings), the oak shopfront between them
for side, seed in (("left", 41), ("right", 42), ("back", 43)):
    w = SW[side]
    ops = pl.ops(side, w, 0)
    if side == "left":   # the cooling niche (SIDE.006): a shuttered hatch in the west wall by the shop's back corner
        ops.append(dict(u0=27.2, u1=30.4, v0=3.4, v1=6.4, kind="hatch", r6="hatch", side=side, s=None, k=0))
    top = STOREY if side == "left" else STOREY + 0.6   # under the west jetty the wall stops at the floor it carries; elsewhere at the frame sole
    stone_storey(w, base_level(pl, w), top, ops, seed=seed, phase=1 if side != "back" else 0)
    fill(w, [o for o in ops if o["r6"] != "hatch"], DOORS, lights=2)
    for o in ops:
        if o["r6"] == "hatch":
            hatch(w, o["u0"], o["u1"], o["v0"], o["v1"])
            B().collider(wp(w, (o["u0"] + o["u1"]) / 2, (o["v0"] + o["v1"]) / 2), (o["u1"] - o["u0"], o["v1"] - o["v0"], 0.6), wbasis(w))
        if o["r6"] == "door":
            steps_out(w, (o["u0"] + o["u1"]) / 2, o["u1"] - o["u0"])
# the shopfront: a dwarf rubble wall, an oak frame with the shop window (stall board + shutter), the double door, a
# second glazed window
FR0 = pl.walls(0.0)["front"]
FR = W(FR0["o"] + FR0["u"] * (WALL_T - 0.0), FR0["u"], FR0["n"], pl.W - 2 * WALL_T, WALL_T)
fops = pl.ops("front", FR, 0)
shop, dbl, win = fops[0], fops[1], fops[2]
shop.update(u1=shop["u1"] + 2.0, v0=3.4, v1=9.0, kind="shop")   # the shop window, 6 wide toward the door
stone_face("Stone", FR, 0.65, 0, FR["L"], base_level(pl, FR), 2.4, holes=[(dbl["u0"] - 0.2, dbl["u1"] + 0.2, -9, 9)], seed=44,
           course=(0.8, 1.1))
wall_colliders(FR, base_level(pl, FR), 2.4, [(dbl["u0"], dbl["u1"], -9, 9)])
frame_storey(FR, 2.4, STOREY + SLAB, [shop, dbl, win], braces=True, rail=0.38)
shop_front(FR, shop["u0"], shop["u1"], shop["v0"], shop["v1"])
B().collider(wp(FR, (shop["u0"] + shop["u1"]) / 2, (shop["v0"] + shop["v1"]) / 2), (shop["u1"] - shop["u0"], shop["v1"] - shop["v0"], 0.5),
             wbasis(FR))   # the open shop window: shut to the avatar (a counter, not a door)
fill(FR, [dbl, win], DOORS, lights=3)
steps_out(FR, (dbl["u0"] + dbl["u1"]) / 2, dbl["u1"] - dbl["u0"] + 1.0)
wall_lantern(FR, dbl["u1"] + 1.6, 9.0)
# the bakery sign: a carved loaf on an iron bracket over the door (no lettering)
sb_ = wp(FR, (dbl["u0"] + dbl["u1"]) / 2 + 5.6, 12.4, WALL_T / 2)
beam("Iron", sb_, sb_ + FR["n"] * 3.4, 0.18, 0.18)
beam("Iron", sb_ - V((0, 1.4, 0)), sb_ + FR["n"] * 3.0, 0.12, 0.12)
with paint(40):
    blob("Props", sb_ + FR["n"] * 2.4 - V((0, 1.1, 0)), (1.4, 0.8, 0.5), seg=10, rings=5, seed=4)
beam("Oak", (-pl.hu - E, STOREY - 0.2, pl.hd), (pl.hu + E, STOREY - 0.2, pl.hd), 1.0, 1.2)   # bressummer under the jetty

# ---- upper storey: jettied over the market (1.6) and the west side (1.2), panel-framed, racked
JF, JL = 1.6, 1.2
jetty(SW["front"], STOREY + 0.6, JF, brackets=(2.0, 9.0, 15.4, 21.8, 28.8))
jetty(SW["left"], STOREY + 0.6, JL, brackets=(4.0, 22.0, 40.0))
LEAN = lean((0, STOREY, 0), yaw_deg=-0.6, roll_deg=-0.5, pitch_deg=0.35, shift=(0.0, 0, 0.1))
UPx0, UPz1 = -pl.hu - JL, pl.hd + JF
with xform(LEAN):
    UP = rect_walls(UPx0, pl.hu, -pl.hd, UPz1, t=WALL_T)
    for side in ("front", "left", "right", "back"):
        w = UP[side]
        ops = pl.ops(side, w, 1)
        trim = (WALL_T, WALL_T) if side in ("left", "right") else (0.0, 0.0)
        frame_storey(w, STOREY + 0.6, pl.H + SLAB, ops, trim=trim, rail=0.36, close=side == "front", braces=side != "front")
        fill(w, ops, lights=3 if side == "front" else 2)
    # the jettied gable to the market: framed and plastered, the hoist-less attic window
    R = roof(UPx0, pl.hu, -pl.hd, UPz1, pl.H + SLAB, pitch=48, axis="z", eave=1.8, verge=1.2, cover_kind="tile", hip=(0.42, 0.0),
             gable=("plaster", "plaster"), seed=48)   # half-hipped to the yard, the jettied gable to the market
tie_beams(pl, n=3)
# the jetty floors: boards out over the jetties (the r6 floor stops at the old inner faces)
boards(UPx0 + WALL_T, pl.iu0, -pl.hd + WALL_T, UPz1 - WALL_T, STOREY, along="z", seed=471)
boards(pl.iu0, pl.hu - WALL_T, pl.hd - WALL_T, UPz1 - WALL_T, STOREY, along="x", seed=472, joists=False)
# the bakehouse chimney: a brick stack on the back wall, outside it (clear of the back door and the stair)
chimney(-1.0, 3.0, -pl.hd - E - 2.6, -pl.hd - E, base_level(pl, SW["back"]) + 1.0, pl.H + 20.0, key="Brick_Chimney",
        style="brick", pots=2, seed=46)

# ---- inside, from the plan: flags below, boards above, the stair up the west wall, the partitions, the furniture
interior(pl, ground="flags", along="z", skip=("shelves",))
# the bread racks against the partition (loaves), the cupboard (H.LegacySocket.060) and the shop's dressing
furn(pl, 0, "shelves", -1.0, 22.4, goods="loaves")
for i, (u, v) in enumerate(((6.5, 36.2), (7.9, 37.4), (5.6, 37.8))):   # grain sacks by the GrainSack socket
    sack(pl.P(u, v), yaw=i * 0.9)
for i, (u, v) in enumerate(((12.3, 25.8), (12.3, 27.7))):              # barrels against the east wall by the partition
    barrel(pl.P(u, v), yaw=i)
B().collider(pl.P(12.3, 26.75, 1.5), (2.2, 3.0, 4.1))
# the cupboard (H.LegacySocket.060) against the partition, its back to the shop (clear of the stair and the door)
place("Cupboard", lambda: (box("Furniture", (0, 3.0, 0), (4.0, 6.0, 1.8), jitter=0.02),
                           box("Door", (-0.95, 3.2, 0.95), (1.8, 5.0, 0.2)), box("Door", (0.95, 3.2, 0.95), (1.8, 5.0, 0.2)),
                           box("Furniture", (0, 6.15, 0), (4.4, 0.3, 2.1))),
      pl.P(-4.6, 25.6), Matrix.Rotation(math.pi, 3, "Y"))
B().collider(pl.P(-4.6, 25.6, 3.1), (4.4, 6.2, 2.1))
b.socket("H.LegacySocket.060", pl.P(-4.6, 27.8), "Cupboard", n=(0, 0, -1))
# upstairs: Agnes's rota pinned by her door and crossed out, the bed's socket by her bed
with paint(19):
    box("Props", pl.P(-12.5, 11.6, STOREY + 6.0), (0.06, 2.2, 1.6))
b.socket("H.N05.bed", pl.P(-4.0, 8.5, STOREY), "npc_rest")

# ---- the oven house (r6 OVEN, 28 x 22, 1.75 storeys) in the yard: brick, the dome oven, Perrin's garret, the flue
ov = Plan("OVEN")
OVO = R6M.OVEN
OFF = Matrix.Translation((OVO["c"][0] - pl.p["c"][0], OVO["fy"] - pl.p["fy"], OVO["c"][1] - pl.p["c"][1]))   # same facing
with xform(OFF):
    OW = ov.walls(0.0)
    for side, seed in (("front", 50), ("left", 51), ("right", 52), ("back", 53)):
        w = OW[side]
        ops = ov.ops(side, w)
        stone_storey(w, base_level(ov, w, 0.8), ov.H + SLAB, ops, style="brick", key="Brick", quoin=(False, False),
                     seed=seed, inner="Plaster_In")
        fill(w, ops, {("front", 14): ("P04.OvenHouse", "lockpick")}, lights=1)
        if side == "front":
            steps_out(w, ov.hu, 6.0)
    string_course(OW["front"], STOREY - 0.4, key="Brick")
    interior(ov, ground="flags", along="x")
    R2 = roof6(ov, "tile", pitch=50, hip=(0.0, 0.0), gable=("brick", "brick"), eave=1.2, verge=0.9, seed=57)
    tie_beams(ov, n=2)
    # the flue: up the back-right corner from the oven's crown, out through the roof (the draft rune on its face)
    fx0, fz0 = ov.rect((10.6, 12.6, 18.6, 20.6))[0], ov.rect((10.6, 12.6, 18.6, 20.6))[2]
    chimney(10.6, 12.6, fz0, fz0 + 2.0, 6.0, ov.H + 14.0, key="Brick_Chimney", style="brick", pots=1, seed=55)
    b.socket("SIDE.013.DraftRune", ov.P(10.4, 19.6, STOREY + 4.0), "fixture_clue", n=(-1, 0, 0))
    b.socket("GDE.NPC.H.D01.2.work", ov.P(7.6, 10.4), "npc", n=(0, 0, -1))
    b.socket("GDE.NPC.H.D01.2.private_rest", ov.P(5.0, 14.6, STOREY), "npc_rest")
    b.socket("SIDE.002.Delivery", ov.P(-4.0, -3.0, -0.4), "quest")
    # the peel rack and the bread boards by the oven, the firewood stacked by the door
    for i in range(3):
        beam("Oak", ov.P(1.0 + i * 1.2, 20.2, 0.0), ov.P(1.3 + i * 1.2, 20.0, 9.0), 0.22, 0.22)
    r_ = random.Random(57)
    for i in range(24):
        y, k = 0.4 + (i // 8) * 0.75, i % 8
        cyl("Oak", ov.P(-12.2 + k * 0.8, 1.4, y), ov.P(-12.2 + k * 0.8 + r_.uniform(-0.2, 0.2), 4.0, y), 0.36, sides=7, seed=i)
    B().collider(ov.P(-9.0, 2.7, 1.3), (6.8, 2.6, 3.0))
