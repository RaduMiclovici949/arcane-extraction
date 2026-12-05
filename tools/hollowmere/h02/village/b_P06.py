"""P06 Apothecary (GDE.Site.H.D01.4 Market Herbal Courtyard): Old Marta (H.N02), herbalist; work and home behind the shop.

Identity: the only thatch on the market: low, old and stubborn. Thick rubble walls with big quoins and small deep windows,
a half-hipped long-straw roof with sage-limewashed timber gable heads, an eyebrow hood over the door, a raised stoep to
the market. Behind it the walled herb courtyard climbs the slope in raised beds above flood height, with a drying
shelter and a gate to the Back Lane.
Building space: x -7.5..7.5, z -7..7 (+z = the market). Floor 0 = world 45.5 (the stoep stands over the market).
"""
TINT = {"Plaster": (204, 214, 186), "Plaster_In": (236, 232, 214)}   # sage limewash
b = B()
SW = rect_walls(-7.5, 7.5, -7.0, 7.0, t=2.0)
EAVE = 10.4

# ---- walls: old rubble, big quoins, small deep openings
fo = [dict(u0=6.0, u1=9.4, v0=0.0, v1=8.4, kind="door"), dict(u0=1.8, u1=4.2, v0=3.4, v1=6.8), dict(u0=11.2, u1=13.6, v0=3.4, v1=6.8)]
stone_storey(SW["front"], -1.0, EAVE, fo, seed=61, course=(0.7, 1.3), slen=(1.0, 2.6))
door(SW["front"], 6.0, 9.4, 0.0, 8.4, sid="P06.ShopDoor", arched=0.8)
for o in fo[1:]:
    window(SW["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=1)
lo = [dict(u0=8.6, u1=10.8, v0=3.6, v1=6.6)]
stone_storey(SW["left"], -1.0, EAVE, lo, seed=62, phase=1, course=(0.7, 1.3))
window(SW["left"], 8.6, 10.8, 3.6, 6.6, lights=1)
ro = [dict(u0=3.0, u1=5.2, v0=3.6, v1=6.6)]
stone_storey(SW["right"], -1.0, EAVE, ro, seed=63, phase=1, course=(0.7, 1.3))
window(SW["right"], 3.0, 5.2, 3.6, 6.6, lights=1)
bo = [dict(u0=3.0, u1=6.4, v0=0.0, v1=8.2, kind="door"), dict(u0=10.0, u1=12.4, v0=3.6, v1=6.6)]
stone_storey(SW["back"], -1.0, EAVE, bo, seed=64, course=(0.7, 1.3))
door(SW["back"], 3.0, 6.4, 0.0, 8.2, sid="P06.CourtDoor", arched=0.0, lock="none")
window(SW["back"], 10.0, 12.4, 3.6, 6.6, lights=1)

# ---- the stoep: a flagged platform across the front on a rubble retaining face, steps down to the market
g = b.ground
sw_ = W((-8.5, 0, 11.4), (1, 0, 0), (0, 0, 1), 17.0, 1.2)
low = min(g(x, 11.4) for x in (-8.5, -4, 0, 4, 8.5)) - 1.2
stone_face("Stone", sw_, 0.6, 0, 17.0, low, -0.3, holes=[(6.4, 10.6, low - 1, 1)], seed=65, course=(0.7, 1.1))
for x in (-8.5, 8.5):
    ws = W((x, 0, 7.0), (0, 0, 1), (1 if x > 0 else -1, 0, 0), 4.4, 1.2)
    if x < 0:
        ws = W((x, 0, 11.4), (0, 0, -1), (-1, 0, 0), 4.4, 1.2)
    stone_face("Stone", ws, 0.6, 0, 4.4, low, -0.3, seed=seed_of(66, x), course=(0.7, 1.1))
box("Stone_Core", (0.0, (low - 0.3) / 2, 9.2), (17.0, -0.3 - low, 4.4))
flags(-8.5, 8.5, 7.0, 11.4, 0.0, seed=67)
box("Ashlar", (0.0, -0.15, 11.6), (17.4, 0.3, 0.8), jitter=0.01, chamfer=0.06)     # the stoep's edge stone
B().collider((0.0, (low - 0.3) / 2, 9.2), (17.0, -0.3 - low, 4.4))
steps_out(sw_, 8.5, 4.0, depth=1.4)
for x in (-6.6, 6.6):   # pots by the door, a bench on the stoep
    with paint(37):
        cyl("Props", (x, 0.0, 9.0), (x, 1.6, 9.0), 0.9, 1.1, sides=10)
    with paint((44, 47)[x > 0]):
        blob("Props", (x, 2.2, 9.0), (1.0, 0.9, 1.0), seg=7, rings=4, seed=int(x))
bench((-3.6, 0.0, 8.8), L=4.4)

# ---- inside: the shop (front) and the still-room with Marta's bed alcove (back); herb loft under the thatch
flags(-5.5, 5.5, -5.0, 5.0, 0.0, seed=68)
partition((-5.5, -0.6), (5.5, -0.6), 0.0, EAVE - 0.4, doors=((1.6, 4.8),))
counter((-1.6, 0.0, 1.6), (4.4, 0.0, 1.6), h=4.0, depth=2.0)
b.socket("H.LegacySocket.072", (1.4, 0.0, 2.8), "MarketCounter", n=(0, 0, 1))
b.socket("H.N02.work", (1.4, 0.0, 0.2), "npc", n=(0, 0, 1))
b.socket("MERCHANT.002", (1.4, 0.0, 0.2), "quest", n=(0, 0, 1))
b.socket("TUTORIAL.006", (1.4, 0.0, 4.0), "quest")
for k, (p0, p1) in enumerate((((-5.2, 0.0, 4.6), (-5.2, 0.0, 0.4)), ((5.2, 0.0, 0.6), (5.2, 0.0, 4.4)), ((-4.8, 0.0, -0.2), (-1.8, 0.0, -0.2)))):
    lv, u_, m_ = shelves(p0, p1, h=7.6, depth=1.2, levels=5)
    for i, y in enumerate(lv[1:]):
        jars(y - u_ * ((V(p1) - V(p0)).length / 2 - 0.4), y + u_ * ((V(p1) - V(p0)).length / 2 - 0.4), n=5, seed=k * 10 + i)
    mid = (V(p0) + V(p1)) / 2
    b.socket(("H.LegacySocket.069", "H.LegacySocket.070", "H.LegacySocket.071")[k], tuple(mid), "ApothecaryShelf")
for k in range(9):   # bunches hung from the ceiling beam
    with paint((44, 47, 33, 39)[k % 4]):
        blob("Props", (-4.4 + k * 1.1, EAVE - 2.0, 3.0 + (k % 2) * 0.4), (0.35, 0.8, 0.35), seg=6, rings=4, seed=k)
beam("Oak", (-5.5, EAVE - 0.9, 3.2), (5.5, EAVE - 0.9, 3.2), 0.6, 0.6)
# still-room: hearth with the copper still, the work table, Marta's box bed
hearth(SW["left"], 3.4, width=4.0, height=4.0, depth=2.0)
with paint(3):
    cyl("Props", (-5.0, 0.6, -3.6), (-5.0, 2.4, -3.6), 0.9, 1.0, sides=10)
    cyl("Props", (-5.0, 2.4, -3.6), (-5.0, 3.6, -3.6), 1.0, 0.3, sides=10)
    cyl("Props", (-5.0, 3.6, -3.6), (-3.0, 3.0, -3.6), 0.14, sides=6)
table((0.4, 0.0, -3.2), L=4.6, Wd=2.4, h=3.4)
jars((-1.2, 3.4, -3.2), (2.0, 3.4, -3.2), n=4, seed=77)
place("Bed", bed_unit, (3.6, 0.0, -2.8), Matrix.Rotation(math.pi / 2, 3, "Y"))
b.socket("H.N02.home", (0.4, 0.0, -1.6), "npc_home")
b.socket("H.N02.bed", (3.6, 0.0, -2.8), "npc_rest")
b.socket("SIDE.001", (0.4, 3.4, -3.2), "quest")
box("Oak", (0.0, EAVE - 0.4, 0.0), (11.4, 0.9, 1.0), jitter=0.03)
boards(-5.5, 5.5, -5.0, 5.0, EAVE + 0.2, holes=[(2.4, 4.8, -4.6, -1.6)], along="x", seed=69)
ladder((3.6, 0.0, -1.2), (3.6, EAVE + 0.4, -3.8), width=1.8)
chimney(-9.6, -7.0, -5.2, -1.6, -1.0, EAVE + 11.0, key="Stone_Chimney", pots=1, seed=70)

# ---- roof: half-hipped long-straw thatch, sage gable heads, the eyebrow over the door
R = roof(-7.5, 7.5, -7.0, 7.0, EAVE, pitch=52, axis="x", eave=2.2, verge=1.4, cover_kind="thatch", hip=(0.42, 0.42),
         gable=("plaster", "plaster"), seed=71)
roof(-4.4 + 0.0, 4.4, 5.6, 9.2, EAVE - 1.6, pitch=40, axis="z", eave=1.4, verge=0.8, cover_kind="thatch", hip=(0.0, 1.0),
     gable=(None, None), seed=72, deckit=False)
b.socket("P06.Stoep", (0.0, 0.0, 9.2), "vantage")

# ---- the walled herb courtyard: climbs behind the house in raised beds; drying shelter; gate to the Back Lane
garden_wall((-7.5, -7.0), (-7.5, -24.0), h=5.0, seed=73)
garden_wall((-7.5, -24.0), (7.5, -24.0), h=5.0, gates=[(9.0, 12.6)], seed=74)
garden_wall((7.5, -24.0), (7.5, -7.0), h=5.0, seed=75)
b.socket("P06.CourtGate", (3.6, b.ground(3.6, -24.0), -24.0), "door", n=(0, 0, -1), lock="lockpick")
top1 = raised_bed(-5.8, -0.6, -12.6, -8.6, seed=1)
raised_bed(0.6, 5.8, -12.6, -8.6, seed=2)
raised_bed(-5.8, 0.4, -19.0, -14.6, seed=3, plants=(44, 47, 39, 33))
for k, (x, z) in enumerate(((-5.6, -21.8), (-2.0, -21.8))):
    with paint(37):
        cyl("Props", (x, b.ground(x, z) - 0.2, z), (x, b.ground(x, z) + 1.2, z), 0.7, 0.9, sides=8)
# drying shelter: posts, a thatched lean-to against the east wall, racks of hanging herbs
gs = b.ground(4.0, -17.0)
for z in (-14.6, -21.4):
    beam("Oak", (2.4, gs - 0.6, z), (2.4, gs + 7.0, z), 0.6, 0.6)
beam("Oak", (2.4, gs + 7.0, -14.0), (2.4, gs + 7.0, -22.0), 0.6, 0.7)
for i in range(9):
    z = -13.8 - i * 0.95
    box("Thatch", (4.8, gs + 6.6, z), (6.4, 0.7, 1.2), frame(V((1, -0.42, 0)), V((0, 1, 0))), jitter=0.04)
for y in (gs + 4.4, gs + 6.0):
    beam("Oak", (2.6, y, -14.8), (2.6, y, -21.2), 0.25, 0.25)
    for k in range(6):
        with paint((44, 47, 33, 39)[(k + int(y)) % 4]):
            blob("Props", (2.6, y - 0.8, -15.4 - k * 1.0), (0.3, 0.7, 0.3), seg=6, rings=4, seed=k + int(y))
for k, (x, z) in enumerate(((5.6, -15.4), (5.6, -18.0), (5.6, -20.6), (-3.0, -22.4))):
    crate((x, b.ground(x, z), z), yaw=k * 0.6)
    b.socket(("GDE.Socket.H.D01.04", "GDE.Socket.H.D01.10", "GDE.Socket.H.D01.16", "GDE.Socket.H.D01.22")[k],
             (x, b.ground(x, z), z), "shelter cache")
