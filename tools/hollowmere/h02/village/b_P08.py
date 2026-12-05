"""P08 Linen Loft (GDE.Site.H.D01.3 Market Linen Loft): Nora Threadwell (H.N07), tailor, works and lives here.

Identity: the tallest gable on the market. A rubble shop storey with a glazed cloth window, two jettied close-studded
storeys in rose limewash, a steep slate roof with its gable to the market, a loft door and a hoist beam at the apex
(bolts go up by rope). Behind: the yard to the Back Lane with drying poles of waxed cloth.
Floors: ground 0 (cloth shop), 13 (workroom with the loom; Nora's chamber at the back), 24.4 (the loft: bolts, sample
crates). Building space: x -7.5..7.5, z -9..9 (+z = the market). Floor 0 = world 43.5.
"""
TINT = {"Plaster": (232, 196, 184), "Plaster_In": (240, 230, 216)}   # rose limewash
b = B()
SW = rect_walls(-7.5, 7.5, -9.0, 9.0, t=1.8)

# ---- ground storey (rubble; dressed quoins and surrounds)
fo = [dict(u0=1.4, u1=5.2, v0=0.0, v1=9.0, kind="door"), dict(u0=6.6, u1=13.6, v0=2.8, v1=8.6)]
stone_storey(SW["front"], -1.0, 12.0, fo, seed=81)
door(SW["front"], 1.4, 5.2, 0.0, 9.0, sid="P08.ShopDoor", arched=0.0)
window(SW["front"], 6.6, 13.6, 2.8, 8.6, lights=4, transom=0.62)
steps_out(SW["front"], 3.3, 4.4)
stone_storey(SW["left"], -1.0, 12.0, [], seed=82, phase=1)
stone_storey(SW["right"], -1.0, 12.0, [], seed=83, phase=1)        # blind: the Apothecary is two studs away
bo = [dict(u0=3.5, u1=7.3, v0=0.0, v1=8.6, kind="door"), dict(u0=10.4, u1=13.0, v0=3.4, v1=7.4)]
stone_storey(SW["back"], -1.0, 12.0, bo, seed=84)
door(SW["back"], 3.5, 7.3, 0.0, 8.6, sid="P08.YardDoor")
window(SW["back"], 10.4, 13.0, 3.4, 7.4)
steps_out(SW["back"], 5.4, 3.8)
b.socket("SIDE.014", (0.0, 0.0, -6.0), "quest")

# ---- shop: counter across, bolts on shelves, the cutting table, a long mirror
flags(-5.7, 5.7, -7.2, 7.2, 0.0, seed=85)
counter((-1.6, 0.0, 2.4), (4.4, 0.0, 2.4), h=4.0, depth=2.0)
b.socket("H.LegacySocket.062", (1.4, 0.0, 3.6), "MarketCounter", n=(0, 0, 1))
b.socket("H.N07.work", (1.4, 0.0, 0.8), "npc", n=(0, 0, 1))
b.socket("MERCHANT.003", (1.4, 0.0, 0.8), "quest", n=(0, 0, 1))
lv, u_, m_ = shelves((5.2, 0.0, -2.6), (5.2, 0.0, 1.6), h=9.0, depth=1.6, levels=5)
for i, y in enumerate(lv):
    for k in range(4):
        with paint((26, 20, 9, 14, 1, 28, 12, 19)[(i * 3 + k) % 8]):
            cyl("Props", y + u_ * (k * 1.6 - 2.4) + V((0.1, 0.45, -0.5)), y + u_ * (k * 1.6 - 2.4) + V((0.1, 0.45, 0.6)), 0.5, sides=8)
table((1.0, 0.0, -3.4), L=5.0, Wd=3.0, h=3.6, yaw=math.pi / 2)
with paint(9):
    box("Props", (1.0, 3.75, -3.4), (2.6, 0.1, 4.2), Matrix.Rotation(0.12, 3, "Y"))
for k in range(2):   # wardrobes (the legacy containers), against the east wall either side of the window
    z = (-5.2, 5.0)[k]
    place("Wardrobe", lambda: (box("Furniture", (0, 4.0, 0), (4.0, 8.0, 2.0), jitter=0.02),
                               box("Door", (-0.95, 4.2, 1.05), (1.8, 6.8, 0.15)), box("Door", (0.95, 4.2, 1.05), (1.8, 6.8, 0.15)),
                               box("Furniture", (0, 8.15, 0), (4.4, 0.3, 2.3))),
          (5.4, 0.0, z), Matrix.Rotation(-math.pi / 2, 3, "Y"))
    b.socket(("H.LegacySocket.063", "H.LegacySocket.064")[k], (5.0, 0.0, z), "Wardrobe", n=(-1, 0, 0))
hole1 = stair(-4.2, -6.4, 0.0, 13.0, (0, 1), width=3.0, tread=0.92, ceiling=13.0)
box("Oak", (0.0, 12.4, 0.0), (13.8, 1.0, 1.2), jitter=0.03)
boards(-6.6, 6.6, -8.1, 8.1, 13.0, holes=[hole1], along="z", seed=86)

# ---- first jettied storey: workroom (front, the loom) and Nora's chamber (back)
jetty(SW["front"], 12.4, 1.4, brackets=(1.0, 7.5, 14.0))
U1 = rect_walls(-7.5, 7.5, -9.0, 10.4, t=1.2)
f1 = [dict(u0=1.4, u1=6.6, v0=15.4, v1=20.6), dict(u0=8.4, u1=13.6, v0=15.4, v1=20.6)]
frame_storey(U1["front"], 12.4, 23.8, f1, close=True, rail=0.3)
for o in f1:
    window(U1["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=3, transom=0.6)
frame_storey(U1["left"], 12.4, 23.8, [], close=True, trim=(1.2, 1.2), rail=0.3)
s1 = [dict(u0=4.0, u1=7.0, v0=15.6, v1=20.2)]
frame_storey(U1["right"], 12.4, 23.8, s1, close=True, trim=(1.2, 1.2), rail=0.3)
window(U1["right"], 4.0, 7.0, 15.6, 20.2, lights=2)
b1 = [dict(u0=8.0, u1=11.0, v0=15.6, v1=20.2)]
frame_storey(U1["back"], 12.4, 23.8, b1, close=True, rail=0.3)
window(U1["back"], 8.0, 11.0, 15.6, 20.2, lights=2)
partition((-6.3, -2.6), (6.3, -2.6), 13.0, 23.4, doors=((7.6, 11.0),))


def loom_unit():
    """a counterbalance floor loom: four posts, cloth and warp beams, the beater, heddle frames, a bench"""
    for x in (-3.0, 3.0):
        for z in (-2.6, 2.6):
            beam("Oak", (x, 0.0, z), (x, 7.0, z), 0.5, 0.5)
        beam("Oak", (x, 7.0, -2.8), (x, 7.0, 2.8), 0.45, 0.5)
        beam("Oak", (x, 1.0, -2.8), (x, 1.0, 2.8), 0.4, 0.4)
    for z, y in ((2.6, 3.4), (-2.6, 3.0)):
        cyl("Oak", (-3.2, y, z), (3.2, y, z), 0.4, sides=8)
    beam("Oak", (-3.2, 7.0, 0.0), (3.2, 7.0, 0.0), 0.45, 0.5)
    for k in range(2):
        beam("Oak", (-2.6, 4.2 + k * 1.2, -0.4 + k * 0.4), (2.6, 4.2 + k * 1.2, -0.4 + k * 0.4), 0.2, 0.2)
    beam("Oak", (-2.8, 3.6, 1.2), (2.8, 3.6, 1.2), 0.3, 0.6)
    with paint(19):
        box("Props", (0.0, 3.2, -0.2), (5.6, 0.04, 5.2), Matrix.Rotation(-0.08, 3, "X"))   # the warp
    with paint(26):
        box("Props", (0.0, 3.42, 2.1), (5.6, 0.06, 0.9))                                   # woven cloth on the breast beam
    box("Furniture", (0.0, 2.0, 4.0), (5.0, 0.4, 1.4))
    for x in (-2.2, 2.2):
        box("Furniture", (x, 1.0, 4.0), (0.4, 2.0, 1.2))


place("Loom", loom_unit, (-0.1, 13.0, 2.6), Matrix.Rotation(-math.pi / 2, 3, "Y"))
b.socket("H.N07.loom", (4.0, 13.0, 2.6), "npc", n=(-1, 0, 0))
b.socket("GDE.Quest.H.D01.3", (-0.1, 13.0, 7.4), "quest")
place("Bed", bed_unit, (-2.2, 13.0, -5.2), Matrix.Rotation(math.pi / 2, 3, "Y"))
b.socket("H.N07.home", (2.0, 13.0, -5.6), "npc_home")
b.socket("H.N07.bed", (-2.2, 13.0, -5.2), "npc_rest")
hearth(U1["left"], 4.4, width=3.4, height=3.6, depth=1.6)
chimney(-8.9, -6.3, -6.2, -3.0, -1.0, 44.0, key="Stone_Chimney", pots=2, seed=87)
hole2 = stair(4.1, 8.0, 13.0, 24.4, (0, -1), width=3.0, tread=0.92, ceiling=24.4)
boards(-6.9, 6.9, -8.4, 9.8, 24.4, holes=[hole2], along="x", seed=88)

# ---- second jettied storey and the loft
jetty(U1["front"], 23.8, 1.2, brackets=(1.0, 7.5, 14.0))
U2 = rect_walls(-7.5, 7.5, -9.0, 11.6, t=1.2)
f2 = [dict(u0=2.0, u1=6.2, v0=26.6, v1=31.2), dict(u0=8.8, u1=13.0, v0=26.6, v1=31.2)]
frame_storey(U2["front"], 23.8, 34.0, f2, close=True, rail=0.3)
for o in f2:
    window(U2["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=3)
frame_storey(U2["left"], 23.8, 34.0, [], close=True, trim=(1.2, 1.2), rail=0.3)
frame_storey(U2["right"], 23.8, 34.0, [dict(u0=8.0, u1=11.0, v0=26.8, v1=30.8)], close=True, trim=(1.2, 1.2), rail=0.3)
window(U2["right"], 8.0, 11.0, 26.8, 30.8, lights=2)
frame_storey(U2["back"], 23.8, 34.0, [], close=True, rail=0.3)
for k, (x, z) in enumerate(((-4.6, -6.4), (4.4, -6.6), (-5.0, 2.4), (-5.0, 6.8))):
    place("SampleCrate", lambda: (box("Boards", (0, 1.1, 0), (3.2, 2.2, 2.4), jitter=0.03), box("Oak", (0, 2.3, 0), (3.4, 0.25, 2.6))),
          (x, 24.4, z), Matrix.Rotation(k * 0.4, 3, "Y"))
    b.socket(("GDE.Socket.H.D01.03", "GDE.Socket.H.D01.09", "GDE.Socket.H.D01.15", "GDE.Socket.H.D01.21")[k], (x, 24.4, z), "sample crate")
for k in range(10):   # bales and bolts stacked in the loft
    with paint((19, 1, 9, 25)[k % 4]):
        blob("Props", (-1.0 + (k % 5) * 1.3, 25.2 + (k // 5) * 1.2, -7.2 + (k % 2) * 0.3), (0.7, 0.6, 1.0), seg=8, rings=4, seed=k)

# ---- roof: steep slate, gable to the market, loft door + hoist beam at the apex
R = roof(-7.5, 7.5, -9.0, 11.6, 34.0, pitch=56, axis="z", eave=1.6, verge=1.4, cover_kind="slate", gable=("plaster", "plaster"),
         seed=89)
gf = W((-7.5, 0, 11.6 - 0.6), (1, 0, 0), (0, 0, 1), 15.0, 1.2)
door(gf, 5.6, 9.4, 35.0, 42.0, sid="P08.LoftDoor", arched=0.0, d=0.75, lock="none")
for u in (5.0, 10.0):
    timber(gf, u - 0.6, u + 0.6, 34.0, 43.2, d=0.2)
timber(gf, 4.4, 10.6, 42.0, 42.8, d=0.2)
hb0, hb1 = V((0.0, R["ridge_y"] - 2.6, 9.0)), V((0.0, R["ridge_y"] - 2.6, 15.6))
beam("Oak", hb0, hb1, 1.0, 1.1)
prism("Oak", [(0, 0), (0, -2.6), (2.6, 0)], 0.6, hb0 + V((0, -0.5, 2.6)), Matrix(((0, 0, 1), (0, 1, 0), (-1, 0, 0))))
cyl("Oak", hb1 + V((-0.3, -0.9, -0.3)), hb1 + V((0.3, -0.9, -0.3)), 0.55, sides=10)
beam("Fabric", hb1 + V((0, -1.3, -0.3)), V((0.0, 31.0, 15.3)), 0.12, 0.12)
with paint(19):
    blob("Props", (0.0, 30.0, 15.3), (1.0, 1.1, 0.9), seg=8, rings=4)
b.socket("P08.Hoist", (0.0, 30.0, 15.3), "fixture")

# ---- yard: drying poles with waxed cloth
gy = b.ground(0.0, -15.0)
for x in (-6.0, 0.0, 6.0):
    beam("Oak", (x, gy - 1.0, -15.0), (x, gy + 8.4, -15.0), 0.6, 0.6)
beam("Oak", (-6.4, gy + 8.2, -15.0), (6.4, gy + 8.2, -15.0), 0.4, 0.4)
for i, (x0, c) in enumerate(((-5.6, 26), (-0.6, 7), (2.4, 17))):
    with paint(c):
        box("Props", (x0 + 1.4, gy + 5.4, -15.0), (2.8 + i * 0.4, 5.4, 0.06), Matrix.Rotation(0.05 * (i - 1), 3, "Z"))
