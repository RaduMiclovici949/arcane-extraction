"""P11 Thorn House: Constable Maeve Thorn's home (H.N20.home).

Identity: plain, square and Watch-neat. Two storeys of limewashed render over rubble between dressed quoins, windows
set in strict pairs, a timber-framed upper gable to the lane, plain verges, a slate roof; behind, a swept kitchen yard
with a rain butt under the downpipe and a wash bench.
Building space: x -6..6, z -6..6 (+z = the lane, south). Floor 0 = world 36.5.
"""
TINT = {"Plaster": (238, 236, 228), "Plaster_In": (240, 236, 226)}
b = B()
SW = rect_walls(-6.0, 6.0, -6.0, 6.0, t=1.8)
PL = 23.4

fo = [dict(u0=4.4, u1=7.6, v0=0.0, v1=8.6, kind="door"), dict(u0=1.2, u1=3.6, v0=3.4, v1=7.6), dict(u0=8.4, u1=10.8, v0=3.4, v1=7.6),
      dict(u0=1.2, u1=3.6, v0=15.4, v1=19.6), dict(u0=8.4, u1=10.8, v0=15.4, v1=19.6)]
stone_storey(SW["front"], -1.0, PL, fo, style="render", seed=111)
door(SW["front"], 4.4, 7.6, 0.0, 8.6, sid="P11.Door", arched=0.0)
for o in fo[1:]:
    window(SW["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=1)
steps_out(SW["front"], 6.0, 3.8)
for side, seed in (("left", 112), ("right", 113)):
    ops = [dict(u0=4.8, u1=7.2, v0=15.4, v1=19.6)]
    stone_storey(SW[side], -1.0, PL, ops, style="render", seed=seed, phase=1)
    window(SW[side], 4.8, 7.2, 15.4, 19.6, lights=1)
bo = [dict(u0=7.0, u1=10.0, v0=0.0, v1=8.4, kind="door"), dict(u0=2.0, u1=4.4, v0=3.4, v1=7.6)]
stone_storey(SW["back"], -1.0, PL, bo, style="render", seed=114)
door(SW["back"], 7.0, 10.0, 0.0, 8.4, sid="P11.YardDoor", lock="none")
window(SW["back"], 2.0, 4.4, 3.4, 7.6, lights=1)

flags(-4.2, 4.2, -4.2, 4.2, 0.0, seed=115)
hearth(SW["left"], 3.2, width=3.4, height=4.2, depth=1.6)
chimney(-8.0, -5.4, -4.6, -1.4, -1.0, PL + 10.0, pots=1, seed=116)
table((0.6, 0.0, 0.4), L=4.2, Wd=2.4, h=3.4)
bench((0.6, 0.0, 2.2), L=3.8)
place("Wardrobe", lambda: (box("Furniture", (0, 3.0, 0), (3.2, 6.0, 1.6), jitter=0.02), box("Door", (0, 3.2, 0.82), (2.8, 5.0, 0.1))),
      (3.4, 0.0, -3.2), Matrix.Rotation(-math.pi / 2, 3, "Y"))     # the Watch kit press: cloak, staff, lantern
hole = stair(3.0, 3.4, 0.0, 13.0, (0, -1), width=2.4, tread=0.62, ceiling=13.0)
box("Oak", (0.0, 12.4, 0.0), (11.0, 0.9, 1.0), jitter=0.03)
boards(-5.1, 5.1, -5.1, 5.1, 13.0, holes=[hole], along="x", seed=117)
place("Bed", bed_unit, (-2.0, 13.0, -1.6), Matrix.Identity(3))
b.socket("H.N20.home", (0.6, 0.0, 1.6), "npc_home")
b.socket("H.N20.bed", (-2.0, 13.0, -1.6), "npc_rest")

R = roof(-6.0, 6.0, -6.0, 6.0, PL, pitch=48, axis="z", eave=1.4, verge=0.6, cover_kind="slate", gable=("stone", "plaster"), seed=118,
         barge=False)

# ---- the kitchen yard: low wall, rain butt, wash bench, a swept flag path
garden_wall((-6.0, -6.0), (-6.0, -14.0), h=4.0, t=1.1, seed=119)
garden_wall((-6.0, -14.0), (6.0, -14.0), h=4.0, t=1.1, gates=[(8.4, 11.0)], seed=120)
garden_wall((6.0, -14.0), (6.0, -6.0), h=4.0, t=1.1, seed=121)
gy = b.ground(4.4, -8.0)
barrel((4.4, gy, -8.0))
beam("Lead", (5.6, PL - 1.4, -6.3), (4.8, gy + 3.4, -7.4), 0.3, 0.3)
bench((-3.0, b.ground(-3.0, -8.0), -8.0), L=4.0)
with paint(21):
    cyl("Props", (-3.0, b.ground(-3.0, -8.0) + 1.8, -8.0), (-3.0, b.ground(-3.0, -8.0) + 2.6, -8.0), 1.0, 1.1, sides=10)
b.socket("P11.YardGate", (3.6, b.ground(3.6, -14.0), -14.0), "door", n=(0, 0, -1), lock="none")
