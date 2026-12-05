"""P04 Bakery (GDE.Site.H.D01.2 Market Bread Oven): Agnes Crust (H.N05) and her apprentice Perrin Rye (D01.2).

Identity: a crooked, leaning, jettied shop-house under warm clay tiles, facing the Weighhouse across the market (the loaf
and the scale stare at each other); a brick oven house with a tall flue in the yard, Perrin's garret over the oven.
Ground: rubble side and back walls, an oak shopfront (stall-board counter, propped shutter) and the shop door.
Upper: jettied front and west side, panel-framed, racked 2 degrees (the canon's "crooked bakery").
Building space: x -8..8 (west..east), z -9..9 (back..front = market). Floor 0 = world 41.5.
"""
TINT = {"Plaster": (250, 246, 236), "Plaster_In": (246, 242, 232)}   # flour-white limewash
b = B()
SW = rect_walls(-8, 8, -9, 9, t=1.8)          # masonry ground storey
FR = rect_walls(-8, 8, -9, 9, t=1.2)["front"]  # oak shopfront between the side walls

# ---- ground storey
gl = SW["left"]   # west, on the Oven Passage: window + the cooling niche hatch (SIDE.006)
stone_storey(gl, -3.5, 12.0, [dict(u0=4.0, u1=7.4, v0=3.2, v1=7.4), dict(u0=10.6, u1=13.6, v0=3.4, v1=6.2, kind="hatch")],
             seed=41, phase=1, trim=(1.8, 0.0))
window(gl, 4.0, 7.4, 3.2, 7.4, bars=False)
hatch(gl, 10.6, 13.6, 3.4, 6.2)
b.socket("SIDE.006.CoolingNiche", wp(gl, 12.1, 3.6, 1.6), "quest", n=gl["n"])
gr = SW["right"]  # east, two studs from the Linen Loft: one high window
stone_storey(gr, -3.5, 12.0, [dict(u0=8.0, u1=10.6, v0=5.0, v1=8.2)], seed=42, phase=1, trim=(0.0, 1.8))
window(gr, 8.0, 10.6, 5.0, 8.2, lights=1)
gb = SW["back"]   # yard side: back door (canon exit) + window
stone_storey(gb, -3.5, 12.0, [dict(u0=4.6, u1=9.4, v0=0.0, v1=8.6, kind="door"), dict(u0=11.6, u1=14.6, v0=3.2, v1=7.2)],
             seed=43, phase=0)
door(gb, 4.6, 9.4, 0.0, 8.6, sid="P04.BackDoor")
window(gb, 11.6, 14.6, 3.2, 7.2)
steps_out(gb, 7.0, 4.8)
# the shopfront: dwarf wall, oak frame with the shop window and the door
plinth_w = W(FR["o"] + FR["u"] * 1.8, FR["u"], FR["n"], 12.4, 1.2)
stone_face("Stone", plinth_w, 0.65, 0, 12.4, -2.5, 2.2, holes=[(7.9, 12.4, -3, 3)], seed=44, course=(0.8, 1.1))
shop = dict(u0=1.2, u1=7.4, v0=3.6, v1=8.6, kind="shop")
dr = dict(u0=8.0, u1=12.2, v0=0.0, v1=9.0, kind="door")
frame_storey(plinth_w, 2.2, 12.0, [shop, dr], trim=(0.0, 0.0), braces=False)
shop_front(plinth_w, shop["u0"], shop["u1"], shop["v0"], shop["v1"])
door(plinth_w, dr["u0"], dr["u1"], 0.0, 9.0, sid="P04.ShopDoor", arched=0.9)
steps_out(plinth_w, (dr["u0"] + dr["u1"]) / 2, 4.6)
b.socket("H.LegacySocket.059", (-2.2, 0.0, 6.6), "MarketCounter", n=(0, 0, 1))
b.socket("H.N05.work", (-2.2, 0.0, 5.0), "npc", n=(0, 0, 1))
b.socket("MERCHANT.001", (-2.2, 0.0, 5.0), "quest", n=(0, 0, 1))

# ---- ground floor: shop (front) and bakehouse (back), flags, counter, bread racks, trough, flour
flags(-6.2, 6.2, -7.2, 8.4, 0.0, seed=45)
counter((-6.4, 0, 6.4), (0.4, 0, 6.4), h=4.0, depth=2.0)
lv, u_, m_ = shelves((-6.6, 0, -1.0), (-6.6, 0, 4.4), h=8.0, depth=1.4, levels=5)
for y in lv[1:]:
    for k in range(3):
        with paint(40):
            blob("Props", y + u_ * (k * 1.6 - 1.6) + V((0.2, 0.25, 0)), (0.55, 0.32, 0.45), seg=8, rings=4, seed=seed_of("loaf", y.y, k))
b.socket("H.LegacySocket.060", (-6.0, 0.0, -4.2), "Cupboard", n=(1, 0, 0))
place("Cupboard", lambda: (box("Furniture", (0, 3.0, 0), (4.0, 6.0, 1.8), jitter=0.02),
                           box("Door", (-0.95, 3.2, 0.95), (1.8, 5.0, 0.2)), box("Door", (0.95, 3.2, 0.95), (1.8, 5.0, 0.2)),
                           box("Furniture", (0, 6.15, 0), (4.4, 0.3, 2.1))),
      (-6.0, 0.0, -4.2), Matrix.Rotation(-math.pi / 2, 3, "Y"))
table((-1.0, 0, -3.0), L=6.5, Wd=2.6, h=3.6)                               # kneading trough on its table
box("Furniture", (-1.0, 4.2, -3.0), (6.0, 1.2, 2.2), jitter=0.02)
with paint(9):
    blob("Props", (-2.0, 4.9, -3.0), (1.0, 0.45, 0.7), seg=8, rings=4)    # dough under a cloth
for i, (x, z) in enumerate(((2.6, -7.0), (3.9, -7.2), (2.0, -5.6))):
    sack((x, 0.0, z), yaw=i * 0.7)
b.socket("H.LegacySocket.061", (3.0, 0.0, -6.4), "GrainSack", n=(0, 0, 1))
for i, (x, z) in enumerate(((-5.0, -7.0), (-3.4, 1.2))):
    barrel((x, 0.0, z), yaw=i)
for k, p in enumerate(((-5.6, 0, 2.2), (0.0, 0, 6.0), (-1.0, 0, -4.6), (3.6, 0, -2.0))):   # D01.2 work drawers
    b.socket(("GDE.Socket.H.D01.02", "GDE.Socket.H.D01.08", "GDE.Socket.H.D01.14", "GDE.Socket.H.D01.20")[k], p, "work drawer")
# stair to the household floor (a steep oak stair, as in a narrow town house)
hole = stair(5.2, 5.6, 0.0, 13.0, (0, -1), width=3.6, tread=1.0, ceiling=13.0)
chimney(1.6, 5.2, -10.8, -8.2, -2.0, 33.0, key="Brick_Chimney", style="brick", pots=2, seed=46)
box("Oak", (0, 12.4, 0), (15.2, 1.0, 1.2), jitter=0.03)                   # bridging beam
boards(-7.1, 7.1, -8.1, 8.1, 13.0, holes=[hole], along="z", seed=47)

# ---- upper storey: jettied front (1.6) and west side (1.2), racked
LEAN = lean((0, 12.4, 0), yaw_deg=-1.6, roll_deg=-1.1, pitch_deg=0.6, shift=(0.1, 0, 0.2))
jetty(FR, 12.4, 1.6, brackets=(1.0, 8.0, 15.0))
jetty(SW["left"], 12.4, 1.2, brackets=(3.0, 15.0))
with xform(LEAN):
    UP = rect_walls(-9.2, 8.0, -9.0, 10.6, t=1.2)
    o1 = [dict(u0=2.2, u1=6.4, v0=15.6, v1=20.2), dict(u0=10.4, u1=14.6, v0=15.6, v1=20.2)]
    frame_storey(UP["front"], 12.4, 23.0, o1, rail=0.36)
    for o in o1:
        window(UP["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=3)
    ol = [dict(u0=8.0, u1=11.6, v0=15.6, v1=20.0)]
    frame_storey(UP["left"], 12.4, 23.0, ol, trim=(1.2, 1.2), rail=0.36)
    window(UP["left"], 8.0, 11.6, 15.6, 20.0)
    frame_storey(UP["right"], 12.4, 23.0, [], trim=(1.2, 1.2), rail=0.36)
    ob = [dict(u0=10.0, u1=13.4, v0=15.6, v1=20.0)]
    frame_storey(UP["back"], 12.4, 23.0, ob, rail=0.36, posts_extra=(4.6,))
    window(UP["back"], 10.0, 13.4, 15.6, 20.0)
    # Agnes's parlour and chamber: a partition, her hearth on the stack, the rota pinned and crossed out
    partition((-8.0, -1.0), (2.0, -1.0), 13.0, 22.2, doors=((4.0, 7.4),))
    b.socket("H.N05.home", (-4.0, 13.0, 4.0), "npc_home", n=(0, 0, 1))
    b.socket("H.N05.rota", (-8.2, 17.0, 6.0), "clue", n=(1, 0, 0))
    table((-3.0, 13.0, 5.0), L=5.0, Wd=3.0, h=3.4)
    bench((-3.0, 13.0, 7.2), L=4.6)
    place("Bed", bed_unit, (-5.2, 13.0, -5.0), Matrix.Identity(3))
    b.socket("H.N05.bed", (-5.2, 13.0, -5.0), "npc_rest")
    # roof: clay tiles, half-hip to the west (the passage), gable east, plate 23.0
    R = roof(-9.2, 8.0, -9.0, 10.6, 23.0, pitch=48, axis="x", eave=1.8, verge=1.2, cover_kind="tile", hip=(0.38, 0.0),
             gable=("plaster", "plaster"), seed=48)
    for x in (-6.0, 0.0, 5.4):   # tie beams
        beam("Oak_Roof", (x, 23.4, -9.0), (x, 23.4, 10.6), 0.8, 1.0)

# ---- yard: oven house (brick), Perrin's garret over it, flue with the draft rune, woodstore, yard wall + gate
OV = rect_walls(-4.6, 4.6, -21.0, -12.0, t=1.4)
gy = b.ground(0, -16)
y_ov = round(gy + 0.4, 1)
with xform(Matrix.Translation((0, y_ov, 0))):
    stone_storey(OV["front"], -2.0, 10.0, [dict(u0=3.2, u1=7.4, v0=0.0, v1=7.6, kind="door")], style="brick", key="Brick",
                 quoin=(False, False), seed=50, inner=None)
    door(OV["front"], 3.2, 7.4, 0.0, 7.6, sid="P04.OvenHouse", arched=0.0)
    stone_storey(OV["left"], -2.0, 10.0, [dict(u0=3.0, u1=5.6, v0=7.6, v1=9.6)], style="brick", key="Brick", quoin=(False, False),
                 seed=51, inner=None)
    window(OV["left"], 3.0, 5.6, 7.6, 9.6, lights=1)
    stone_storey(OV["right"], -2.0, 10.0, [], style="brick", key="Brick", quoin=(False, False), seed=52, inner=None)
    stone_storey(OV["back"], -2.0, 10.0, [], style="brick", key="Brick", quoin=(False, False), seed=53, inner=None)
    dome_oven((0.0, 0.0, -18.2), r=3.0, yaw=0.0)
    flags(-3.4, 3.4, -19.8, -13.2, 0.0, seed=54)
    chimney(-1.2, 1.2, -21.6, -19.2, 2.0, 19.5, key="Brick_Chimney", style="brick", pots=1, seed=55)
    b.socket("SIDE.013.DraftRune", (0.0, 15.2, -19.2 + 0.2), "fixture_clue", n=(0, 0, 1))
    b.socket("GDE.NPC.H.D01.2.work", (0.0, 0.0, -14.4), "npc", n=(0, 0, -1))
    boards(-3.4, 3.4, -19.8, -13.2, 7.6, holes=[(1.4, 3.4, -15.4, -13.2)], along="x", seed=56)
    b.socket("GDE.NPC.H.D01.2.private_rest", (-1.6, 7.6, -16.0), "npc_rest")
    ladder((2.4, 0.0, -13.8), (2.4, 7.8, -15.2), width=1.6)
    roof(-4.6, 4.6, -21.0, -12.0, 10.0, pitch=50, axis="x", eave=1.2, verge=0.9, cover_kind="tile", gable=("brick", "brick"),
         seed=57, barge=False)
    # woodstore lean-to on the oven house's east side
    for z in (-13.0, -20.0):
        beam("Oak", (7.6, -0.5, z), (7.6, 6.4, z), 0.7, 0.7)
    beam("Oak", (7.8, 6.4, -12.6), (7.8, 6.4, -20.4), 0.6, 0.8)
    for i in range(9):
        z = -13.2 - i * 0.78
        box("Tile_E", (6.1, 7.6 - 0.0, z), (3.6, 0.18, 0.95), frame(V((1, -0.45, 0)), V((0, 1, 0))), jitter=0.02)
    for i in range(18):
        r_ = random.Random(i)
        cyl("Oak", (4.9, 0.4 + (i // 6) * 0.8, -13.4 - (i % 6) * 1.1), (7.4, 0.4 + (i // 6) * 0.8, -13.4 - (i % 6) * 1.1 + r_.uniform(-0.2, 0.2)),
            0.38, sides=7, seed=i)
b.socket("SIDE.002.Delivery", (-2.0, y_ov, -11.0), "quest")
