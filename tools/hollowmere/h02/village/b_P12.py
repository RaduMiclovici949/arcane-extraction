"""P12 Holt House: Sergeant Holt's home (H.N17.home).

Identity: a narrow gable-fronted townhouse standing close to the street: a rubble ground storey, one jettied oak storey in
pale limewash on carved brackets, a steep slate gable to the street; a lean-to woodstore at the back.
Building space: x -6.5..6.5, z -6..6 (+z = the street, north). Floor 0 = world 38.4.
"""
TINT = {"Plaster": (240, 236, 224), "Plaster_In": (240, 234, 220)}
b = B()
SW = rect_walls(-6.5, 6.5, -6.0, 6.0, t=1.8)

fo = [dict(u0=1.4, u1=4.6, v0=0.0, v1=8.6, kind="door"), dict(u0=7.0, u1=11.0, v0=3.2, v1=7.8)]
stone_storey(SW["front"], -1.0, 12.0, fo, seed=121)
door(SW["front"], 1.4, 4.6, 0.0, 8.6, sid="P12.Door")
window(SW["front"], 7.0, 11.0, 3.2, 7.8, lights=2)
steps_out(SW["front"], 3.0, 3.8)
stone_storey(SW["left"], -1.0, 12.0, [dict(u0=4.6, u1=7.0, v0=3.6, v1=7.4)], seed=122, phase=1)
window(SW["left"], 4.6, 7.0, 3.6, 7.4, lights=1)
stone_storey(SW["right"], -1.0, 12.0, [], seed=123, phase=1)
stone_storey(SW["back"], -1.0, 12.0, [dict(u0=7.4, u1=10.4, v0=0.0, v1=8.4, kind="door")], seed=124)
door(SW["back"], 7.4, 10.4, 0.0, 8.4, sid="P12.BackDoor", lock="none")

flags(-4.7, 4.7, -4.2, 4.2, 0.0, seed=125)
hearth(SW["right"], 6.0, width=3.4, height=4.2, depth=1.6)
chimney(5.6, 8.2, -1.6, 1.4, -1.0, 33.0, pots=1, seed=126)
table((-1.2, 0.0, -0.4), L=4.2, Wd=2.4, h=3.4)
bench((-1.2, 0.0, 1.4), L=3.8)
hole = stair(-3.2, 3.2, 0.0, 13.0, (0, -1), width=2.4, tread=0.58, ceiling=13.0)
box("Oak", (0.0, 12.4, 0.0), (12.0, 0.9, 1.0), jitter=0.03)
boards(-5.6, 5.6, -5.1, 5.1, 13.0, holes=[hole], along="x", seed=127)

jetty(SW["front"], 12.4, 1.4, brackets=(1.0, 6.5, 12.0))
UP = rect_walls(-6.5, 6.5, -6.0, 7.4, t=1.2)
f1 = [dict(u0=2.0, u1=6.0, v0=15.4, v1=20.4), dict(u0=7.6, u1=11.0, v0=15.4, v1=20.4)]
frame_storey(UP["front"], 12.4, 23.4, f1, rail=0.36)
for o in f1:
    window(UP["front"], o["u0"], o["u1"], o["v0"], o["v1"], lights=2)
frame_storey(UP["left"], 12.4, 23.4, [], trim=(1.2, 1.2), rail=0.36)
frame_storey(UP["right"], 12.4, 23.4, [], trim=(1.2, 1.2), rail=0.36)
frame_storey(UP["back"], 12.4, 23.4, [dict(u0=4.4, u1=7.4, v0=15.6, v1=20.0)], rail=0.36)
window(UP["back"], 4.4, 7.4, 15.6, 20.0, lights=1)
place("Bed", bed_unit, (-2.4, 13.0, -2.0), Matrix.Identity(3))
b.socket("H.N17.home", (-1.2, 0.0, 1.0), "npc_home")
b.socket("H.N17.bed", (-2.4, 13.0, -2.0), "npc_rest")
R = roof(-6.5, 6.5, -6.0, 7.4, 23.4, pitch=55, axis="z", eave=1.4, verge=1.2, cover_kind="slate", gable=("plaster", "plaster"), seed=128)

# ---- the woodstore lean-to at the back
for x in (-6.0, 0.0):
    beam("Oak", (x, b.ground(x, -10.6) - 0.6, -10.6), (x, 6.4, -10.6), 0.7, 0.7)
for i in range(5):
    for j in range(5):
        x = -6.6 + j * 1.4
        z = -6.4 - i * 1.0
        box("Slate", (x + 0.7, 8.4 - i * 0.55, z - 0.4), (1.36, 0.16, 1.5), frame(V((1, 0, 0)), V((0, 1, -0.55))), jitter=0.015,
            seed=seed_of(i, j), chamfer=0.05)
gy = b.ground(-3.0, -8.6)
for i in range(16):
    cyl("Oak", (-5.6 + (i % 8) * 0.0, gy + 0.5 + (i // 8) * 0.8, -7.2 - (i % 8) * 0.42), (-0.6, gy + 0.5 + (i // 8) * 0.8, -7.2 - (i % 8) * 0.42),
        0.38, sides=7, seed=i)
