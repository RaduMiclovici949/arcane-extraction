"""P13 Bakery Granary: Agnes Crust's grain store (H.N05; same owner as the Bakery, P04).

Identity: blind rubble walls slit for air, raised over a stone undercroft (the sack bay); a hoist gable to the lane with
loading doors at the granary floor and the loft, a hoist beam and pulley; warm clay tile like the Bakery; the side door
chalked with the flour debts.
Building space: x -6..6, z -8..8 (+z = the lane, south). Floor 0 = world 38.3 (the undercroft); granary floor 10.
"""
TINT = {"Plaster": (226, 214, 190), "Plaster_In": (214, 204, 184)}
b = B()
SW = rect_walls(-6.0, 6.0, -8.0, 8.0, t=1.8)
PL = 21.0
slits = lambda us, v: [dict(u0=u - 0.35, u1=u + 0.35, v0=v, v1=v + 3.0) for u in us]

fo = [dict(u0=3.2, u1=8.8, v0=0.0, v1=7.6, kind="bay"), dict(u0=4.0, u1=8.0, v0=10.4, v1=17.4, kind="door")]
stone_storey(SW["front"], -1.0, PL, fo, seed=131)
door(SW["front"], 4.0, 8.0, 10.4, 17.4, sid="P13.HoistDoor", arched=0.0, lock="none")
beam("Oak", wp(SW["front"], 2.6, 8.0, 0.2), wp(SW["front"], 9.4, 8.0, 0.2), 1.0, 1.4)
for side, us in (("left", (3.0, 8.0, 13.0)), ("right", (3.0, 8.0, 13.0))):
    ops = slits(us, 12.0) + slits((5.5, 10.5), 3.0)
    if side == "left":
        ops.append(dict(u0=10.4, u1=13.4, v0=0.0, v1=8.0, kind="door"))
    stone_storey(SW[side], -1.0, PL, ops, seed=132 if side == "left" else 133, phase=1)
    for o in ops:
        if o["u1"] - o["u0"] < 1.0:
            box("Soot", wp(SW[side], (o["u0"] + o["u1"]) / 2, (o["v0"] + o["v1"]) / 2, 0.0), (0.6, 2.9, 1.6), wbasis(SW[side]))
dl = SW["left"]
door(dl, 10.4, 13.4, 0.0, 8.0, sid="P13.ChalkDoor", arched=0.0)
with paint(9):   # the flour debts, chalked in tallies of five
    for row in range(4):
        for k in range(5):
            box("Props", wp(dl, 10.9 + k * 0.28 + (row % 2) * 1.1, 6.6 - row * 0.9, dl["t"] / 2 + 0.05), (0.07, 0.6, 0.02), wbasis(dl))
        box("Props", wp(dl, 11.45 + (row % 2) * 1.1, 6.6 - row * 0.9, dl["t"] / 2 + 0.06), (1.5, 0.07, 0.02),
            wbasis(dl) @ Matrix.Rotation(0.35, 3, "Z"))
b.socket("P13.ChalkDoor", tuple(wp(dl, 11.9, 4.0, 1.4)), "fixture", n=(-1, 0, 0))
stone_storey(SW["back"], -1.0, PL, slits((3.0, 6.0, 9.0), 12.0), seed=134)

# ---- the undercroft (sack bay) and the granary floor
flags(-4.2, 4.2, -6.2, 6.2, 0.0, seed=135)
for i, (x, z) in enumerate(((-3.0, 4.6), (-1.6, 4.9), (-3.2, 3.2), (2.6, -5.0), (3.2, -3.6), (1.4, -5.2), (-3.0, -5.0))):
    sack((x, 0.0, z), yaw=i * 0.9)
b.socket("P13.SackBay", (0.0, 0.0, 4.0), "container")
b.socket("H.N05.granary", (0.0, 0.0, 2.0), "npc", n=(0, 0, 1))
for x in (-1.6, 1.6):
    beam("Oak", (x, 0.0, 0.0), (x, 9.4, 0.0), 1.0, 1.0)
box("Oak", (0.0, 9.5, 0.0), (11.0, 1.0, 1.2), jitter=0.03)
boards(-5.1, 5.1, -7.1, 7.1, 10.0, holes=[(2.0, 4.4, -6.6, -2.0)], along="x", seed=136)
ladder((3.2, 0.0, -1.4), (3.2, 10.4, -4.2), width=1.8)
for i in range(4):   # grain bins on the granary floor
    box("Boards", (-3.0 + (i % 2) * 0.0, 12.4, -5.0 + i * 3.0), (3.6, 4.8, 2.8), jitter=0.02)
for k in range(8):
    sack((1.0 + (k % 3) * 1.2, 10.0, 3.0 + (k // 3) * 1.3), yaw=k)

# ---- roof: clay tile, hoist gable to the lane; the hoist beam and pulley
R = roof(-6.0, 6.0, -8.0, 9.4, PL, pitch=52, axis="z", eave=1.4, verge=1.0, cover_kind="tile", gable=("stone", "stone"), seed=137)
hb0, hb1 = V((0.0, PL + 5.0, 6.0)), V((0.0, PL + 5.0, 12.6))
beam("Oak", hb0, hb1, 1.0, 1.1)
cyl("Oak", hb1 + V((-0.3, -0.9, -0.4)), hb1 + V((0.3, -0.9, -0.4)), 0.55, sides=10)
beam("Fabric", hb1 + V((0, -1.4, -0.4)), V((0.0, 13.0, 12.2)), 0.12, 0.12)
sack((0.0, 11.6, 12.2))
