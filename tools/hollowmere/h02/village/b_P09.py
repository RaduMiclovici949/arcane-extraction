"""P09 Scalehand Cottage: Edda Scalehand's home (GDE.NPC.H.D01.1.private_rest), across the market from her Weighhouse.

Identity: of the cottage family but not the v006 copy: a rubble ground storey, a timber-framed cross gable to the market
over the door, two small gabled dormers in the front slope, and a long catslide roof over the rear outshot (the plot falls
south). A low front garden wall faces the Weighhouse.
Building space: x -8.5..8.5, z -6.25..6.25 (+z = the market, north). Floor 0 = world 39.5.
"""
TINT = {"Plaster": (236, 226, 204), "Plaster_In": (240, 232, 214)}
b = B()
SW = rect_walls(-8.5, 8.5, -6.25, 6.25, t=1.8)
PL = 11.6

fo = [dict(u0=8.0, u1=11.2, v0=0.0, v1=8.6, kind="door"), dict(u0=2.0, u1=5.2, v0=3.2, v1=7.4), dict(u0=13.0, u1=15.4, v0=3.2, v1=7.4)]
stone_storey(SW["front"], -1.0, PL, fo, seed=91)
door(SW["front"], 8.0, 11.2, 0.0, 8.6, sid="P09.Door")
window(SW["front"], 2.0, 5.2, 3.2, 7.4, lights=2)
window(SW["front"], 13.0, 15.4, 3.2, 7.4, lights=1)
steps_out(SW["front"], 9.6, 3.6)
lo = [dict(u0=8.4, u1=10.8, v0=3.6, v1=7.2)]
stone_storey(SW["left"], -1.0, PL, lo, seed=92, phase=1)
window(SW["left"], 8.4, 10.8, 3.6, 7.2, lights=1)
stone_storey(SW["right"], -1.0, PL, [], seed=93, phase=1)
stone_storey(SW["back"], -1.0, PL, [dict(u0=7.0, u1=10.2, v0=0.0, v1=8.4, kind="door")], seed=94)
door(SW["back"], 7.0, 10.2, 0.0, 8.4, sid="P09.InnerDoor", lock="none")

# ---- inside: hall-kitchen with the hearth on the west gable, the stair up into the roof
flags(-6.7, 6.7, -4.45, 4.45, 0.0, seed=95)
hearth(SW["left"], 3.4, width=4.0, height=4.4, depth=1.8)
chimney(-10.4, -8.0, -4.6, -1.0, -1.0, 24.0, pots=2, seed=96)
table((-1.6, 0.0, -0.4), L=5.0, Wd=2.6, h=3.4)
bench((-1.6, 0.0, 1.6), L=4.4)
lv, u_, m_ = shelves((6.4, 0.0, -2.6), (6.4, 0.0, 2.0), h=7.6, levels=4)
jars(lv[2] - u_ * 1.8, lv[2] + u_ * 1.8, n=4, seed=91, cells=(12, 13, 30, 4))
hole = stair(4.4, -3.8, 0.0, 12.2, (0, 1), width=2.6, tread=0.9, ceiling=12.2)
box("Oak", (0.0, PL - 0.4, 0.0), (16.0, 0.9, 1.0), jitter=0.03)
boards(-6.7, 6.7, -5.35, 5.35, 12.2, holes=[hole], along="x", seed=97)
place("Bed", bed_unit, (-4.0, 12.2, 0.0), Matrix.Rotation(math.pi / 2, 3, "Y"))
b.socket("GDE.NPC.H.D01.1.private_rest", (-4.0, 12.2, 0.0), "npc_rest")
b.socket("P09.home", (-1.6, 0.0, 1.2), "npc_home")

# ---- the timber cross gable to the market, the dormers, the main roof
dormer(-5.4, 5.6, 12.6, width=4.0, depth=6.0, h=4.8, seed=98, lights=2)
dormer(6.0, 5.6, 12.6, width=3.6, depth=6.0, h=4.8, seed=99, lights=1)
B().skip.append((-2.2, 4.2, -1.0, 7.0, PL + 0.5))
R = roof(-8.5, 8.5, -6.25, 6.25, PL, pitch=50, axis="x", eave=1.8, verge=1.4, cover_kind="slate", gable=("plaster", "stone"), seed=100)
cg = W((-2.0, 0, 6.25 - 0.6), (1, 0, 0), (0, 0, 1), 6.0, 1.2)
frame_storey(cg, PL - 0.6, PL + 0.6, [], close=False, rail=0.0, braces=False)
roof(-2.0, 4.0, -1.0, 6.25, PL + 0.6, pitch=52, axis="z", eave=1.6, verge=1.0, cover_kind="slate", gable=(None, "plaster"), seed=101)
window(cg, 1.2, 4.8, 13.0, 16.6, lights=2, d=0.75)

# ---- the catslide over the rear outshot (scullery and store), its own rubble walls
OS = rect_walls(-8.5, 8.5, -11.6, -6.25, t=1.4)
for side in ("left", "right", "back"):
    w = OS[side]
    ops = [dict(u0=2.0, u1=5.0, v0=0.0, v1=7.0, kind="door")] if side == "right" else []
    stone_storey(w, -2.0, 6.8, ops, seed=seed_of(102, side))
    if ops:
        door(w, 2.0, 5.0, 0.0, 7.0, sid="P09.ScullerDoor", arched=0.0)
flags(-7.1, 7.1, -10.2, -6.25, 0.0, seed=103)
for i in range(6):   # the catslide: a broken pitch (31 deg) tucked under the main eave, down over the outshot
    z = -8.4 - i * 0.95
    y = 9.2 - i * 0.95 * 0.6
    x = -9.6
    while x < 9.6:
        wdt = 1.7
        box("Slate", (x + wdt / 2, y, z), (wdt - 0.06, 0.16, 1.7), frame(V((1, 0, 0)), V((0, 1, -0.6))), jitter=0.015,
            seed=seed_of(i, int(x * 10)), chamfer=0.05)
        x += wdt
for x in (-8.0, -3.0, 2.0, 7.0):
    beam("Oak_Roof", (x, 9.4, -6.6), (x, 6.6, -12.0), 0.6, 0.8)
barrel((5.6, 0.0, -8.8))
with paint(21):
    cyl("Props", (-5.0, 0.0, -8.6), (-5.0, 1.8, -8.6), 1.2, 1.3, sides=10)   # wash tub

# ---- the front garden wall facing the Weighhouse
garden_wall((-8.5, 11.4), (8.5, 11.4), h=2.4, t=1.1, gates=[(7.6, 11.6)], seed=104)
for x in (-8.5, 8.5):
    garden_wall((x, 6.4), (x, 11.4), h=2.4, t=1.1, seed=seed_of(105, x))
raised_bed(-7.6, -1.4, 7.4, 10.4, h=0.8, seed=7, plants=(34, 35, 36, 38))
raised_bed(2.2, 7.6, 7.4, 10.4, h=0.8, seed=8, plants=(34, 39, 35, 46))
b.socket("P09.Gate", (0.0, b.ground(0.0, 11.4), 11.4), "door", n=(0, 0, 1), lock="none")
