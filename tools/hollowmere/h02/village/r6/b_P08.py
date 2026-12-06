"""P08 Linen Loft on r6 (GDE.Site.H.D01.3 Market Linen Loft): Nora Threadwell (H.N07), tailor, works and lives here.

Identity (v002, kept): the tallest gable on the market: a rubble shop storey with a glazed cloth window, two jettied
close-studded storeys in rose limewash, a steep slate roof with its gable to the market, the loft door and the hoist
beam under the apex (bolts go up by rope).
r6 (A10): 28 x 40 x 3 storeys: the cloth shop and the stair hall behind its partition; the workroom with the loom
above; the loft at the top (bolts, sample crates, Nora's bed by the gable window).
"""
TINT = {"Plaster": (232, 196, 184), "Plaster_In": (240, 230, 216)}   # rose limewash
b = B()
pl = Plan("P08")
E = 0.4
J = 1.4                                  # each upper storey jetties 1.4 further over the market
DOORS = {("front", 14): ("P08.ShopDoor", "lockpick"), ("back", 6): ("P08.YardDoor", "none")}
SW = storeys(pl, ["rubble"], e=E, doors=DOORS, seed=80, lights=3, jettied=("front",))
prev = pl.walls(E)["front"]
for k in (1, 2):
    jetty(prev, k * STOREY + 0.6, J, brackets=(2.0, 8.0, 14.4, 20.8, 26.8))
    UP = rect_walls(-pl.hu, pl.hu, -pl.hd, pl.hd + k * J, t=WALL_T)
    y0 = k * STOREY + 0.6
    for side in SIDES:
        w = UP[side]
        # the front under the next jetty stops at the floor it carries; the other walls run up to the next sole
        y1 = pl.H + SLAB if k == 2 else ((k + 1) * STOREY if side == "front" else (k + 1) * STOREY + 0.6)
        ops = pl.ops(side, w, k)
        frame_storey(w, y0, y1, ops, trim=(WALL_T, WALL_T) if side in ("left", "right") else (0.0, 0.0), rail=0.36,
                     close=True, braces=False, spacing=5.0)
        fill(w, ops, {("front", 14): ("P08.HoistDoor", "none")}, lights=3)
    boards(pl.iu0, pl.iu1, pl.hd - WALL_T, pl.hd + k * J - WALL_T, k * STOREY, along="x", seed=81 + k, joists=False)
    beam("Oak", (-pl.hu - 0.2, k * STOREY + 0.2, pl.hd + k * J), (pl.hu + 0.2, k * STOREY + 0.2, pl.hd + k * J), 0.9, 1.1)
    prev = UP["front"]
roof(-pl.hu, pl.hu, -pl.hd, pl.hd + 2 * J, pl.H + SLAB, pitch=56, axis="z", eave=1.6, verge=1.4, cover_kind="slate",
     gable=("plaster", "plaster"), seed=86)
gable_chimney(pl, "right", 30.0, w=4.0, e=E, out=1.0, top=pl.H + 20.0, seed=87)
tie_beams(pl, n=3)
# the glazed cloth window: bolts in the window bays, a hanging cloth sign (no lettering) by the door
fw = SW[("front", 0)]
fd = next(o for o in pl.ops("front", fw, 0) if o["r6"] == "door")
wall_lantern(fw, fd["u1"] + 1.8, 9.0)
sb_ = wp(fw, fd["u0"] - 2.0, 12.6, fw["t"] / 2)
beam("Iron", sb_, sb_ + fw["n"] * 3.2, 0.16, 0.16)
with paint(45):
    box("Props", sb_ + fw["n"] * 2.0 - YV * 1.6, (0.12, 2.6, 2.2), wbasis(fw))
interior(pl, ground="flags", along="z")
wall_shelf(pl, 0, "left", 30.0, L=6.0, goods="bolts", seed=82)
peg_rail(pl, 1, "left", 14.0, L=6.0, items=("cloak", "cloak", "herbs", "cloak"), seed=85)
wall_shelf(pl, 2, "left", 26.0, L=6.0, goods="bolts", seed=88)
rug(pl, 1, 2.0, 10.0, 8.0, 6.0, cell=15)
for i, (u, v) in enumerate(((-6.0, 30.0), (0.0, 26.0), (6.0, 32.0))):   # cloth drying from the loft rafters
    with paint((2, 9, 34)[i]):
        box("Props", pl.P(u, v, 2 * STOREY + 7.0), (6.0, 3.0, 0.1))
