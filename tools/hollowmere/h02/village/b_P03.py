"""P03 Watch Post: the Village Watch at the bridgehead. Captain Brann (quest giver), Constable Maeve Thorn (H.N20, market
patrol base); ConstableService spawns here (constablePost).

Identity: a small fortified stone lock-up: thick rubble walls, an ashlar doorcase, a squat hipped slate roof with a stone
bell-cote on the front, a barred cell window to the side. By the door: the duty rota board, a lamp on an iron bracket,
the mounting block; behind, the kit store lean-to.
Building space: x -5..5, z -4.5..4.5 (+z = the front, toward the bridge road). Floor 0 = world 33.5.
"""
TINT = {"Plaster": (220, 214, 200), "Plaster_In": (226, 220, 206)}
b = B()
SW = rect_walls(-5.0, 5.0, -4.5, 4.5, t=2.0)
PLATE = 10.4

fo = [dict(u0=3.2, u1=6.8, v0=0.0, v1=8.4, kind="door")]
stone_storey(SW["front"], -1.0, PLATE, fo, seed=31, course=(0.8, 1.2))
door(SW["front"], 3.2, 6.8, 0.0, 8.4, sid="P03.Door", arched=1.0)
steps_out(SW["front"], 5.0, 4.2)
lo = [dict(u0=3.4, u1=5.6, v0=4.6, v1=7.6)]
stone_storey(SW["left"], -1.0, PLATE, lo, seed=32, phase=1)
window(SW["left"], 3.4, 5.6, 4.6, 7.6, lights=1, bars=True)
grille(SW["left"], 3.4, 5.6, 4.6, 7.6, d=0.7, spacing=0.5)
b.socket("P03.CellWindow", tuple(wp(SW["left"], 4.5, 6.0, 1.2)), "window", n=(-1, 0, 0))
ro = [dict(u0=4.6, u1=6.8, v0=3.6, v1=7.2)]
stone_storey(SW["right"], -1.0, PLATE, ro, seed=33, phase=1)
window(SW["right"], 4.6, 6.8, 3.6, 7.2, lights=1, bars=True)
stone_storey(SW["back"], -1.0, PLATE, [dict(u0=6.2, u1=8.8, v0=0.0, v1=7.6, kind="door")], seed=34)
door(SW["back"], 6.2, 8.8, 0.0, 7.6, sid="P03.KitDoor", arched=0.0)

# ---- inside: the duty room (front) and the cell behind an iron grille (back, west)
flags(-3.0, 3.0, -2.5, 2.5, 0.0, seed=35)
gw = W((-3.0, 0, -0.4), (1, 0, 0), (0, 0, 1), 3.4, 0.2)
grille(gw, 0.0, 3.4, 0.0, PLATE - 0.6, spacing=0.45)
b.socket("P03.CellGate", (-1.3, 0.0, -0.4), "door", lock="key")
box("Boards", (-1.4, 1.3, -1.6), (2.8, 0.3, 1.6))      # the cell's plank bed
for x in (-2.6, -0.2):
    box("Boards", (x, 0.6, -1.6), (0.3, 1.2, 1.4))
table((1.6, 0.0, 1.0), L=2.6, Wd=2.2, h=3.4)
bench((1.6, 0.0, 2.4), L=2.4)
b.socket("Brann", (1.6, 0.0, -0.6), "npc", n=(0, 0, 1))
b.socket("constablePost", (0.0, 0.0, 6.4), "fixture")
b.socket("H.N20.post", (2.6, 0.0, 6.0), "npc", n=(0, 0, 1))
box("Oak", (0.0, PLATE - 0.4, 0.0), (7.0, 0.8, 0.9), jitter=0.03)

# ---- outside: rota board, lamp, mounting block
fw = SW["front"]
box("Oak", wp(fw, 1.4, 5.0, fw["t"] / 2 + 0.2), (2.6, 3.6, 0.3), wbasis(fw), jitter=0.02)
for k, (du, dv, wd, ht, rot) in enumerate(((-0.6, 0.7, 0.9, 1.3, 0.05), (0.5, 0.9, 0.8, 1.0, -0.08), (-0.4, -0.8, 1.1, 0.8, -0.03),
                                          (0.6, -0.6, 0.7, 1.1, 0.1))):
    with paint((9, 19, 9, 25)[k]):
        box("Props", wp(fw, 1.4 + du, 5.0 + dv, fw["t"] / 2 + 0.38), (wd, ht, 0.04), wbasis(fw) @ Matrix.Rotation(rot, 3, "Z"))
box("Oak", wp(fw, 1.4, 7.1, fw["t"] / 2 + 0.6), (3.2, 0.3, 1.2), wbasis(fw) @ Matrix.Rotation(-0.25, 3, "X"))   # its drip hood
b.socket("P03.RotaBoard", tuple(wp(fw, 1.4, 4.0, fw["t"] / 2 + 1.0)), "fixture", n=(0, 0, 1))
wall_lantern(fw, 8.6, 7.6)
gy = b.ground(-7.0, 6.0)
for k, h in enumerate((2.7, 1.8, 0.9)):   # the mounting block
    box("Stone", (-7.0, gy - 0.3 + h / 2, 6.0 + k * 1.2), (2.6, h + 0.6, 1.2), jitter=0.02, chamfer=0.08, seed=k)

# ---- the kit store lean-to (back)
for x in (-4.6, 0.4):
    beam("Oak", (x, b.ground(x, -9.4) - 0.6, -9.4), (x, 6.6, -9.4), 0.7, 0.7)
for i in range(8):
    x = -5.0 + i * 1.3
    for j in range(4):
        z = -4.8 - j * 1.3
        box("Slate", (x, 8.0 - (-(z) - 4.5) * 0.28, z), (1.4, 0.16, 1.6), frame(V((1, 0, 0)), V((0, 1, -0.28))), jitter=0.02,
            seed=seed_of(i, j), chamfer=0.05)
gy = b.ground(-2.0, -7.0)
barrel((-3.4, gy, -7.0), yaw=0.2)
crate((-1.0, gy, -7.4), yaw=0.1)
for k in range(4):   # stave rack
    beam("Oak", (0.4 - k * 0.4, gy, -8.6), (0.2 - k * 0.4, gy + 5.4, -8.2), 0.18, 0.18)
b.socket("P03.KitStore", (-2.0, gy, -7.2), "container")

# ---- roof: squat hipped slate; the stone bell-cote rising off the front wall
R = roof(-5.0, 5.0, -4.5, 4.5, PLATE, pitch=44, axis="x", eave=1.6, verge=1.6, cover_kind="slate", hip=(1.0, 1.0), seed=36)
bc = wp(fw, 5.0, PLATE, 0.0)
for s in (-1, 1):
    box("Ashlar", bc + fw["u"] * (s * 1.5) + V((0, 3.0, 0)), (1.0, 6.0, 1.6), wbasis(fw), jitter=0.01, chamfer=0.08)
n = 7
for k in range(n):
    a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
    pts = [(-1.0 * math.cos(a0), 6.0 + 1.0 * math.sin(a0)), (-1.0 * math.cos(a1), 6.0 + 1.0 * math.sin(a1)),
           (-2.0 * math.cos(a1), 6.0 + 1.6 * math.sin(a1)), (-2.0 * math.cos(a0), 6.0 + 1.6 * math.sin(a0))]
    prism("Ashlar", pts, 1.6, bc, wbasis(fw), seed=k)
prism("Ashlar", [(-2.3, 7.4), (2.3, 7.4), (0.0, 9.2)], 1.9, bc, wbasis(fw))
cyl("Iron", bc + V((0, 4.0, 0)), bc + V((0, 5.6, 0)), 0.75, 0.3, sides=10)
beam("Oak", bc + fw["u"] * -1.1 + V((0, 5.8, 0)), bc + fw["u"] * 1.1 + V((0, 5.8, 0)), 0.4, 0.4)
b.socket("P03.Bell", tuple(bc + V((0, 4.6, 0))), "fixture")
chimney(1.4, 3.6, -5.4, -3.4, -1.0, PLATE + 7.0, pots=1, seed=37)
