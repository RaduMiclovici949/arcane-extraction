"""P01 Weighhouse (GDE.Site.H.D01.1 Market Weighhouse): Edda Scalehand (D01.1) keeps the public scale and the tally.

Identity: the civic heart of the market. An open ashlar arcade below (one grand arch to Market Street, three arches
down each side) where weighing is done in public; a close-studded oak hall in ochre limewash above; a hipped slate roof
with a timber lantern carrying the weigh bell; a balcony over the stalls on the east. The back third of the ground floor
is the enclosed stone stair core: the stair up to the hall and the restricted stair down to the Under-Market Cellar (U01).
Building space: x -8..8 (south..north), z -11..11 (east..west; +z = front = Market Street). Floor 0 = world 40.5.
"""
TINT = {"Plaster": (222, 192, 142), "Plaster_In": (238, 228, 206)}   # ochre limewash outside, pale inside
CARVES = [(-3.4, 3.4, -9.4, -2.6, -12.5)]   # the newel shaft down to U01 (terrain taken out)
b = B()
SW = rect_walls(-8, 8, -11, 11, t=1.8)
CORE_Z = -2.0          # the stair core: interior z -9.2..-2.0, its wall to the arcade z -2.0..-0.2

# ---- ground storey: the arcade
fr = SW["front"]
arcade(fr, [2.85, 13.15], pw=2.0, spring=5.6, top=11.8, seed=11)            # the grand arch to Market Street
for side in ("left", "right"):
    w = SW[side]
    # u runs 0..22; left: z -11 -> 11; right: z 11 -> -11 (mirrored), so the core end differs
    if side == "left":
        piers, core = [11.6, 21.2], (0.0, 10.8)
    else:
        piers, core = [0.8, 10.4], (11.2, 22.0)
    arcade(w, piers, pw=1.6, spring=6.2, top=11.8, seed=12 if side == "left" else 13)
    trim = (core[0], 22.0 - core[1])
    ops = [dict(u0=4.2 if side == "left" else 16.0, u1=6.6 if side == "left" else 18.4, v0=4.0, v1=7.6)]
    stone_storey(w, -1.0, 11.8, ops, style="ashlar", key="Ashlar", trim=trim, quoin=(False, False), seed=14 if side == "left" else 15)
    window(w, ops[0]["u0"], ops[0]["u1"], 4.0, 7.6, lights=1, bars=True)
    grille(w, ops[0]["u0"], ops[0]["u1"], 4.0, 7.6, d=w["t"] / 2 - 0.3)
gb = SW["back"]   # east, to the stalls: a blind ashlar wall with two barred lights (the core holds the stairs)
gops = [dict(u0=3.0, u1=5.0, v0=4.4, v1=7.8), dict(u0=11.0, u1=13.0, v0=4.4, v1=7.8)]
stone_storey(gb, -1.0, 11.8, gops, style="ashlar", key="Ashlar", seed=16)
for o in gops:
    window(gb, o["u0"], o["u1"], o["v0"], o["v1"], lights=1)
    grille(gb, o["u0"], o["u1"], o["v0"], o["v1"], d=gb["t"] / 2 - 0.3)
# the core's wall to the arcade, with the core door in the middle (u runs with x from -6.2)
cw = W((-6.2, 0, CORE_Z + 0.9), (1, 0, 0), (0, 0, 1), 12.4, 1.8)
stone_storey(cw, 0.0, 11.8, [dict(u0=4.6, u1=7.8, v0=0.0, v1=8.6, kind="door")], style="ashlar", key="Ashlar",
             quoin=(False, False), seed=17)
door(cw, 4.6, 7.8, 0.0, 8.6, sid="P01.CoreDoor", arched=1.2)
flags(-8.0, 8.0, CORE_Z + 1.8, 11.0, 0.0, seed=18)
plinth(-8.0, 8.0, -11.0, 11.0, top=0.0, holes={"front": [(3.0, 13.0)]}, seed=19, out=0.0)
steps_out(fr, 8.0, 9.6, depth=1.6)
# vaulted arcade ceiling: two groin bays under the hall floor (side walls' inner faces at x +-6.2, front wall at z 9.2)
for z0, z1 in ((CORE_Z + 1.8, 4.5), (4.5, 9.2)):
    groin_vault(-6.2, 6.2, z0, z1, 7.4, rise=4.4)

# ---- the public scale (west arcade, under the grand arch) and the noticeboard
def scale_unit():
    """the town balance, hung from an iron hook on the scale beam: beam, pans on four chains each"""
    beam("Iron", (-4.6, 0.0, 0.0), (4.6, 0.0, 0.0), 0.35, 0.5)
    cyl("Iron", (0.0, 0.0, -0.5), (0.0, 0.0, 0.5), 0.45, sides=8)
    box("Iron", (0.0, 0.9, 0.0), (0.3, 1.6, 0.3))
    beam("Iron", (0.0, 0.0, 0.0), (0.0, -1.4, 0.0), 0.12, 0.12)     # the pointer
    for s in (-1, 1):
        for k in (-1, 1):
            beam("Iron", (s * 4.4, -0.1, 0.0), (s * 4.4 + k * 1.1, -4.3, 0.0), 0.07, 0.07)
            beam("Iron", (s * 4.4, -0.1, 0.0), (s * 4.4, -4.3, k * 1.1), 0.07, 0.07)
        cyl("Iron", (s * 4.4, -4.5, 0.0), (s * 4.4, -4.2, 0.0), 1.5, 1.4, sides=12)


beam("Oak", (-6.6, 8.6, 5.0), (6.6, 8.6, 5.0), 1.2, 1.4)          # the scale beam, built into the side walls
place("PublicScale", scale_unit, (0.0, 7.0, 5.0), Matrix.Identity(3))
box("Furniture", (0.0, 1.2, 7.4), (3.0, 2.4, 2.0), jitter=0.02)  # the weigher's block, with the tally slate
for i in range(4):
    cyl("Iron", (-0.8 + i * 0.5, 2.4, 7.4), (-0.8 + i * 0.5, 2.7 + 0.1 * i, 7.4), 0.2 + 0.05 * i, sides=8)
b.socket("GDE.NPC.H.D01.1.work", (2.8, 0.0, 5.0), "npc", n=(0, 0, 1))
b.socket("P01.PublicScale", (0.0, 0.0, 5.0), "fixture")
for i, (x, z) in enumerate(((-4.6, 8.8), (-5.4, 7.0), (4.8, 9.0))):
    sack((x, 0.0, z), yaw=i * 1.1)
crate((5.2, 0.0, 6.8), yaw=0.3)
# noticeboard on the south-west pier (left wall, by the grand arch)
nb = W((-8.0 + 1.8, 0, 0), (0, 0, -1), (1, 0, 0), 22, 0.0)
box("Oak", wp(nb, -8.2, 6.0, 0.2), (5.6, 4.2, 0.4), wbasis(nb), jitter=0.02)
box("Oak", wp(nb, -8.2, 8.4, 0.5), (6.4, 0.5, 1.2), wbasis(nb))
with paint(9):
    for k, (du, dv, a) in enumerate(((-1.6, 0.9, 0.05), (0.1, 1.1, -0.04), (1.6, 0.6, 0.08), (-0.9, -0.9, -0.06), (1.0, -1.0, 0.03))):
        box("Props", wp(nb, -8.2 + du, 6.0 + dv, 0.45), (1.3, 1.6, 0.05), wbasis(nb) @ Matrix.Rotation(a, 3, "Z"))
b.socket("noticeBoard", wp(nb, -8.2, 4.0, 1.2), "fixture", n=(1, 0, 0))

# ---- the stair core: one stone newel stair from the Under-Market Cellar (U01, y -12) through the ground floor (y 0,
# landing to the core door) to the hall (y 13). Below the ground floor it is the restricted stair, behind an iron gate.
NC = V((0.0, 0.0, -6.0))
NR = 3.1
HOLE = (-3.3, 3.3, -9.2, -2.8)
flags(-6.2, 6.2, -9.2, CORE_Z, 0.0, seed=20, holes=[HOLE])
newel_stair(NC, NR, -12.5, 0.0, -360.0, 450.0)           # 15 treads to U01 (floor world 28.0), bottom tread at plan angle 0 (+x), top at 90 (+z, the door)
newel_stair(NC, NR, 0.0, 13.0, 90.0, 480.0)              # 16 treads to the hall, leaving at 210 degrees onto the hall floor
UP_HOLE = HOLE
SH = {  # shaft walls below the ground floor, each facing into the shaft
    "w": W((-3.6, 0, -2.8), (0, 0, -1), (1, 0, 0), 6.4, 0.6),
    "e": W((3.6, 0, -9.2), (0, 0, 1), (-1, 0, 0), 6.4, 0.6),
    "s": W((-3.3, 0, -9.5), (1, 0, 0), (0, 0, 1), 6.6, 0.6),
    "n": W((3.3, 0, -2.5), (-1, 0, 0), (0, 0, -1), 6.6, 0.6),
}
for k, w_ in SH.items():
    hole = [(1.6, 4.8, -12.5, -5.9)] if k == "e" else []     # the arch out to U01 (+x), centred on z -6.0
    for r_ in wall_rects(w_["L"], -13.3, -0.3, hole):
        box("Stone_Core", wp(w_, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, -0.1), (r_[1] - r_[0], r_[3] - r_[2], 0.6), wbasis(w_))
    stone_face("Stone", w_, 0.3, 0, w_["L"], -13.3, -0.3, holes=hole, seed=seed_of(21, k), course=(0.7, 1.0))
box("Stone_Core", (0.0, -13.4, -6.0), (8.0, 1.2, 8.0))
flags(-3.3, 3.3, -9.2, -2.8, -12.5, seed=25)
b.socket("U01.Entry.Stair", (0.0, 0.0, -2.4), "underground_entry", restricted=True)
b.socket("U01.Entry.Door", (3.9, -12.5, -6.0), "door", n=(1, 0, 0), lock="lockpick")
b.socket("GDE.Quest.H.D01.1", (2.0, -12.5, -6.0), "quest")
# the iron gate across the flight just below the landing (radial, at plan angle 60 degrees)
ga = math.radians(60.0)
gw = W(NC + V((math.cos(ga) * 0.7, 0, math.sin(ga) * 0.7)), (math.cos(ga), 0, math.sin(ga)), (math.sin(ga), 0, -math.cos(ga)), NR - 0.7, 0.2)
grille(gw, 0.0, NR - 0.7, -1.6, 4.0, spacing=0.6)
b.socket("P01.DownGate", tuple(wp(gw, 1.2, 0.0)), "door", lock="lockpick", restricted=True)
# side bays of the core: the weights store (west) and the tally chest (east)
lv, u_, m_ = shelves((-5.6, 0.0, -8.4), (-5.6, 0.0, -3.2), h=7.0, levels=4)
for y in lv[:3]:
    for k in range(3):
        cyl("Iron", y + u_ * (k * 1.5 - 1.5), y + u_ * (k * 1.5 - 1.5) + V((0, 0.5 + 0.2 * k, 0)), 0.35 + 0.1 * k, sides=8)
b.socket("P01.WeightsStore", (-5.0, 0.0, -5.8), "container")
box("Oak", (0.0, 12.4, CORE_Z + 0.9), (14.0, 1.0, 1.2))
boards(-7.1, 7.1, -10.1, 10.1, 13.0, holes=[UP_HOLE], along="x", seed=22)

# ---- the hall: close-studded oak, ochre plaster, jettied 1.2 to Market Street; balcony east
jetty(fr, 12.4, 1.2, brackets=(2.0, 8.0, 14.0))
UP = rect_walls(-8.0, 8.0, -11.0, 12.2, t=1.2)
o_front = [dict(u0=2.0, u1=6.6, v0=15.4, v1=20.6), dict(u0=9.4, u1=14.0, v0=15.4, v1=20.6)]
frame_storey(UP["front"], 12.4, 23.4, o_front, close=True, rail=0.3)
for o in o_front:
    window(UP["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=3, transom=0.6)
for side in ("left", "right"):
    ops = [dict(u0=u, u1=u + 3.4, v0=15.6, v1=20.4) for u in (3.4, 9.8, 16.2)]
    frame_storey(UP[side], 12.4, 23.4, ops, close=True, trim=(1.2, 1.2), rail=0.3)
    for o in ops:
        window(UP[side], o["u0"], o["u1"], o["v0"], o["v1"], lights=2)
ob = [dict(u0=6.0, u1=10.0, v0=13.0, v1=21.4, kind="door")]
frame_storey(UP["back"], 12.4, 23.4, ob, close=True, rail=0.3)
door(UP["back"], 6.0, 10.0, 13.0, 21.4, sid="P01.BalconyDoor", lock="none")
# balcony: joists out of the floor, boards, oak balustrade, two posts down to the ground
for x in (-6.0, -2.0, 2.0, 6.0):
    beam("Oak", (x, 12.4, -10.0), (x, 12.4, -14.4), 0.8, 1.0)
box("Boards_Deck", (0.0, 13.0, -12.7), (14.0, 0.4, 3.6), jitter=0.02)
balustrade((-7.0, 13.2, -14.4), (7.0, 13.2, -14.4))
for x in (-7.0, 7.0):
    balustrade((x, 13.2, -14.4), (x, 13.2, -11.2))
    beam("Oak", (x, b.ground(x, -14.2) - 0.6, -14.2), (x, 12.0, -14.2), 0.9, 0.9)
    prism("Oak", [(0, 0), (0, -2.4), (2.4, 0)], 0.6, V((x, 12.0, -14.2)), Matrix(((0, 0, 1), (0, 1, 0), (-1, 0, 0))))
b.socket("P01.Balcony", (0.0, 13.0, -13.0), "vantage")
# hall interior: the tally desk, the trade chests (D01.1 sockets), Edda's ledgers
counter((-4.0, 13.0, 4.0), (4.0, 13.0, 4.0), h=4.0, depth=2.4)
shelves((-7.0, 13.0, -2.0), (-7.0, 13.0, 6.0), h=7.0, levels=4)
table((0.0, 13.0, -4.0), L=8.0, Wd=3.6, h=3.6)
bench((0.0, 13.0, -6.4), L=7.0)
bench((0.0, 13.0, -1.6), L=7.0)
b.socket("SIDE.012", (0.0, 13.0, 4.0), "quest")
b.socket("GDE.NPC.H.D01.1.desk", (0.0, 13.0, 5.6), "npc", n=(0, 0, -1))
for k, (x, z) in enumerate(((-6.2, 9.4), (6.0, 9.4), (6.2, 2.0), (-6.2, -6.2), (6.0, -6.6))):
    sid = ("GDE.Socket.H.D01.01", "GDE.Socket.H.D01.07", "GDE.Socket.H.D01.13", "GDE.Socket.H.D01.19", "GDE.Socket.H.D01.25")[k]
    place("TradeChest", lambda: (box("Furniture", (0, 1.2, 0), (4.0, 2.4, 2.4), jitter=0.02),
                                 box("Furniture", (0, 2.6, 0), (4.2, 0.5, 2.6), jitter=0.02),
                                 box("Iron", (-1.4, 1.4, 1.25), (0.3, 2.6, 0.12)), box("Iron", (1.4, 1.4, 1.25), (0.3, 2.6, 0.12))),
          (x, 13.0, z), Matrix.Rotation(0.0 if abs(x) < 6.1 else (math.pi / 2 if x < 0 else -math.pi / 2), 3, "Y"))
    b.socket(sid, (x, 13.0, z), "trade chest")
# hall roof: hipped slate along z, tie beams showing, the lantern with the weigh bell on the ridge
R = roof(-8.0, 8.0, -11.0, 12.2, 23.4, pitch=47, axis="z", eave=2.0, verge=1.6, cover_kind="slate", hip=(1.0, 1.0), seed=23)
for z in (-6.0, 0.5, 7.0):
    beam("Oak_Roof", (-7.4, 23.8, z), (7.4, 23.8, z), 1.0, 1.2)
cupola((0.0, R["ridge_y"] - 0.4, 0.6), size=4.0, h=4.6, roof_h=3.8)
b.socket("P01.WeighBell", (0.0, R["ridge_y"] + 2.4, 0.6), "fixture")
chimney(5.0, 7.6, -11.6, -9.0, -1.0, R["ridge_y"] - 2.0, key="Stone_Chimney", pots=1, seed=24)
for z in (-8.0, 8.0):
    wall_lantern(SW["front"] if z > 0 else SW["back"], 1.0 if z > 0 else 15.0, 8.4)
