"""P07 Smithy: Hobb Ember (A6 D3, provisional low-scope NPC; Lark Ember's brother), work below, sleeps in the loft.

Identity: a low, heavy, soot-stained rubble forge with one massive chimney, its front an open bay on oak posts onto the
forge yard by the bridge road; boarded loft gables under a low slate roof; a lean-to shelter on the east flank holds the
charcoal (Lark Ember's sacks) and the shoeing stall. Yard: quench trough, shoeing post, bar rack, a waiting cart wheel.
Building space: x -8..8, z -7..7 (+z = the forge yard). Floor 0 = world 35.6.
"""
TINT = {"Plaster": (214, 206, 190), "Plaster_In": (200, 192, 178)}
b = B()
SW = rect_walls(-8.0, 8.0, -7.0, 7.0, t=1.8)
PLATE = 9.0

# ---- rubble walls; the open front bay on a great oak lintel and two posts
stone_storey(SW["front"], -1.0, PLATE, [dict(u0=1.8, u1=14.2, v0=0.0, v1=7.4, kind="bay")], seed=71, dress=False, inner="Plaster_In")
beam("Oak", wp(SW["front"], 1.2, 7.9, 0.0), wp(SW["front"], 14.8, 7.9, 0.0), 1.8, 1.1)
for u in (6.0, 10.0):
    beam("Oak", wp(SW["front"], u, -0.4, 0.2), wp(SW["front"], u, 7.4, 0.2), 1.0, 1.0)
    box("Stone", wp(SW["front"], u, 0.1, 0.2), (1.6, 0.6, 1.6), wbasis(SW["front"]), chamfer=0.1)
lo = [dict(u0=4.2, u1=6.6, v0=3.4, v1=6.4)]
stone_storey(SW["left"], -1.0, PLATE, lo, seed=72, phase=1, inner="Plaster_In")
window(SW["left"], 4.2, 6.6, 3.4, 6.4, lights=1)
ro = [dict(u0=3.2, u1=6.6, v0=0.0, v1=7.8, kind="door")]
stone_storey(SW["right"], -1.0, PLATE, ro, seed=73, phase=1, inner="Plaster_In")
door(SW["right"], 3.2, 6.6, 0.0, 7.8, sid="P07.ShelterDoor", arched=0.0)
stone_storey(SW["back"], -1.0, PLATE, [], seed=74, inner="Plaster_In")
for w, us in ((SW["front"], (2.0, 6.0, 10.0, 14.0)), (SW["left"], (7.0,))):   # soot drift over the bay
    for u in us:
        with paint(11):
            box("Props", wp(w, u, 8.4, w["t"] / 2 + 0.02), (3.4, 1.2, 0.05), wbasis(w), jitter=0.2)

# ---- the forge: raised hearth on the back wall under a stone hood into the great stack; bellows; anvil; quench tub
flags(-6.2, 6.2, -5.2, 5.2, 0.0, seed=75)
box("Stone", (-1.0, 1.5, -3.6), (6.4, 3.0, 3.2), jitter=0.03, chamfer=0.12)
box("Soot", (-1.0, 3.05, -3.6), (4.6, 0.1, 2.4))
for k in range(6):
    with paint((11, 10, 11, 21, 10, 11)[k]):
        blob("Props", (-2.4 + k * 0.55, 3.2, -3.4 + (k % 2) * 0.4), (0.4, 0.25, 0.4), seg=6, rings=3, seed=k)
b.lights.append(dict(name="ForgeFire", kind="Fire", p=[-1.0, 3.4, -3.6], brightness=1.6, range=22, color=(255, 120, 50)))
b.fx.append(dict(name="Forge", kind="Fire", p=[-1.0, 3.2, -3.6], n=[0, 1, 0]))
hood = [(-4.4, 4.4), (4.4, 4.4), (1.6, 8.8), (-1.6, 8.8)]
prism("Stone", [(x, y) for x, y in hood], 3.6, V((-1.0, 0.0, -4.0)), Matrix.Identity(3))
chimney(-4.4, 2.4, -9.6, -5.2, -1.0, 24.0, key="Stone_Chimney", pots=0, seed=76)
with paint(11):
    box("Props", (-1.0, 24.4, -7.4), (7.2, 0.5, 4.8))
b.fx.append(dict(name="ForgeSmoke", kind="ChimneySmoke", p=[-1.0, 26.0, -7.4], n=[0, 1, 0]))


def bellows_unit():
    with paint(21):
        prism("Props", [(0.0, -0.9), (4.0, -0.3), (4.0, 0.3), (0.0, 0.9)], 2.6, V((0, 3.0, 0)), Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0))))
    box("Boards", (2.0, 3.95, 0.0), (4.4, 0.2, 2.8), Matrix.Rotation(0.12, 3, "Z"))
    box("Boards", (2.0, 2.05, 0.0), (4.4, 0.2, 2.8))
    for x in (0.6, 3.6):
        beam("Oak", (x, 0.0, -1.2), (x, 2.0, -1.2), 0.4, 0.4)
        beam("Oak", (x, 0.0, 1.2), (x, 2.0, 1.2), 0.4, 0.4)
    beam("Oak", (4.2, 4.0, 0.0), (6.4, 5.6, 0.0), 0.3, 0.3)
    cyl("Iron", (-0.2, 3.0, 0.0), (-1.2, 2.8, 0.0), 0.25, sides=6)


place("Bellows", bellows_unit, (3.4, 0.0, -3.4), Matrix.Identity(3))


def anvil_unit():
    cyl("Oak", (0, 0.0, 0), (0, 2.2, 0), 1.0, 1.05, sides=10)
    box("Iron", (0.0, 2.5, 0.0), (1.4, 0.6, 1.0))
    box("Iron", (0.0, 3.1, 0.0), (2.6, 0.6, 1.0), chamfer=0.08)
    prism("Iron", [(1.3, 0.0), (2.6, 0.18), (2.6, 0.32), (1.3, 0.6)], 0.8, V((0.0, 2.8, 0.0)), Matrix.Identity(3))
    box("Iron", (-1.5, 3.25, 0.0), (0.6, 0.3, 0.8))


place("Anvil", anvil_unit, (-0.6, 0.0, 1.0), Matrix.Rotation(0.3, 3, "Y"))
beam("Iron", (0.2, 3.5, 1.2), (1.4, 3.6, 1.8), 0.18, 0.18)                    # hammer on the anvil
box("Oak", (1.5, 3.62, 1.85), (0.4, 0.5, 0.4))
b.socket("HobbEmber.work", (1.4, 0.0, 2.6), "npc", n=(-0.3, 0, -1))
with paint(21):
    cyl("Props", (-5.0, 0.0, 1.4), (-5.0, 2.2, 1.4), 1.3, 1.4, sides=12)       # quench tub
for k, (p0, p1) in enumerate((((-6.6, 0.0, -4.4), (-6.6, 0.0, -0.4)), ((6.6, 0.0, -0.6), (6.6, 0.0, 2.6)), ((5.4, 0.0, -5.6), (1.2, 0.0, -5.6)))):
    a, c = V(p0), V(p1)
    m = frame(c - a, YV)
    for t in (0.0, 1.0):
        q = a.lerp(c, t)
        beam("Oak", q, q + V((0, 6.6, 0)), 0.5, 0.5)
    beam("Oak", a + V((0, 6.2, 0)), c + V((0, 6.2, 0)), 0.4, 0.6)
    for i in range(6):   # tongs, rods and hammers hung on the rack
        q = a.lerp(c, (i + 0.5) / 6)
        beam("Iron", q + V((0, 6.0, 0)), q + V((0.0, 2.6 + (i % 3) * 0.5, 0.0)), 0.12, 0.12)
    mid = a.lerp(c, 0.5)
    b.socket(("H.LegacySocket.073", "H.LegacySocket.074", "H.LegacySocket.075")[k], tuple(mid), "BlacksmithRack")

# ---- Hobb's loft over the back half, by ladder
box("Oak", (0.0, PLATE - 0.4, -1.0), (15.0, 0.9, 1.0), jitter=0.03)
boards(-6.2, 6.2, -5.2, -1.0, PLATE, along="x", seed=77, holes=[(-4.6, 2.6, -5.2, -2.6)])
ladder((5.2, 0.0, 0.2), (5.2, PLATE + 0.4, -1.6), width=1.8)
with paint(9):
    box("Props", (4.0, PLATE + 0.5, -3.6), (2.6, 0.5, 4.8))                  # Hobb's pallet
b.socket("HobbEmber.loft", (4.0, PLATE, -3.6), "npc_rest")
crate((-5.2, PLATE, -3.8), yaw=0.2)

# ---- roof: low heavy slate, boarded loft gables
R = roof(-8.0, 8.0, -7.0, 7.0, PLATE, pitch=40, axis="x", eave=1.8, verge=1.2, cover_kind="slate", gable=("board", "board"), seed=78)

# ---- the lean-to shelter on the east flank: charcoal and the shoeing stall
for z in (-6.0, 0.0, 6.0):
    beam("Oak", (14.0, b.ground(14.0, z) - 0.8, z), (14.0, 6.6, z), 0.8, 0.8)
beam("Oak", (14.0, 6.8, -6.6), (14.0, 6.8, 6.6), 0.7, 0.9)
for i in range(11):
    z = -6.8 + i * 1.36
    for j in range(5):
        x = 8.8 + j * 1.28
        box("Slate", (x, 8.4 - (x - 8.0) * 0.27 + 0.0, z), (1.6, 0.16, 1.2), frame(V((1, -0.27, 0)), YV), jitter=0.02,
            seed=seed_of(i, j), chamfer=0.05)
gy = b.ground(11.0, -3.0)
for k in range(9):
    with paint((11, 23, 21)[k % 3]):
        blob("Props", (9.4 + (k % 3) * 1.4, gy + 0.8 + (k // 3) * 0.9, -4.6 + (k // 3) * 0.3 + (k % 2) * 0.4), (0.8, 0.65, 0.6), seg=7, rings=4, seed=k)
b.socket("LarkEmber.charcoal", (10.8, gy, -4.4), "fixture")
crate((11.6, b.ground(11.6, 3.6), 3.6), yaw=0.4)
b.socket("H.LegacySocket.076", (11.6, b.ground(11.6, 3.6), 3.6), "SupplyCrate")
beam("Oak", (13.6, b.ground(13.6, 2.0) + 3.6, -1.0), (13.6, b.ground(13.6, 2.0) + 3.6, 5.0), 0.4, 0.4)

# ---- the forge yard
gy = b.ground(-4.0, 11.0)
box("Stone", (-4.6, gy + 1.0, 11.4), (5.4, 2.4, 2.2), jitter=0.03, chamfer=0.1)           # quench trough
box("Soot", (-4.6, gy + 2.1, 11.4), (4.6, 0.1, 1.4))
for x in (3.0, 6.0):   # the shoeing post (a pair, with rings and a cross-rail)
    beam("Oak", (x, b.ground(x, 12.0) - 0.8, 12.0), (x, b.ground(x, 12.0) + 5.4, 12.0), 0.9, 0.9)
    cyl("Iron", (x, b.ground(x, 12.0) + 3.8, 12.5), (x, b.ground(x, 12.0) + 3.8, 12.6), 0.5, sides=8)
beam("Oak", (2.6, b.ground(4.5, 12.0) + 4.8, 12.0), (6.4, b.ground(4.5, 12.0) + 4.8, 12.0), 0.5, 0.6)
wc = V((-8.6, b.ground(-8.6, 9.0) + 2.5, 9.3))     # a spoked cart wheel leaning on the wall, waiting for its tyre
cyl("Oak", wc + V((0, 0, -0.5)), wc + V((0, 0, 0.5)), 0.55, sides=10)
for k in range(10):
    a0 = TAU * k / 10
    beam("Oak", wc + V((math.cos(a0) * 0.5, math.sin(a0) * 0.5, 0)), wc + V((math.cos(a0) * 2.2, math.sin(a0) * 2.2, 0)), 0.22, 0.3)
for k in range(12):
    a0, a1 = TAU * k / 12, TAU * (k + 1) / 12
    beam("Oak", wc + V((math.cos(a0) * 2.4, math.sin(a0) * 2.4, 0)), wc + V((math.cos(a1) * 2.4, math.sin(a1) * 2.4, 0)), 0.45, 0.4, up=(0, 0, 1))
b.socket("P07.ForgeYard", (0.0, gy, 11.0), "fixture")
