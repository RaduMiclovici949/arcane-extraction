"""P02 Mayor's House: Mayor Aldous (H.N01) lives here; he works at the Town Hall (P10, D02).

Identity: the only symmetric, all-ashlar house in Hollowmere: a central classical doorcase, stone mullion-and-transom
windows in matched bays, a string course, a hipped slate roof with twin end stacks; a raised forecourt with gate piers
and steps up from the square; the walled garden behind.
Building space: x -11..11, z -8..8 (+z = the square). Floor 0 = world 35.0 (the square's upper level is 33.5).
"""
TINT = {"Plaster": (232, 226, 210), "Plaster_In": (236, 228, 208)}
b = B()
SW = rect_walls(-11.0, 11.0, -8.0, 8.0, t=1.8)
PL = 24.8

# ---- the ashlar shell: matched bays, string course at the first floor
fw = SW["front"]
fo = [dict(u0=9.4, u1=12.6, v0=0.0, v1=9.0, kind="door")] + [dict(u0=u, u1=u + 4.2, v0=2.8, v1=9.4) for u in (2.6, 15.2)] + \
     [dict(u0=u, u1=u + 4.2, v0=15.0, v1=21.4) for u in (2.6, 15.2)] + [dict(u0=9.6, u1=12.4, v0=15.0, v1=21.4)]
stone_storey(fw, -2.0, PL, fo, style="ashlar", key="Ashlar", seed=21)
door(fw, 9.4, 12.6, 0.0, 9.0, sid="P02.FrontDoor", arched=0.0)
for o in fo[1:]:
    mullion_window(fw, o["u0"], o["u1"], o["v0"], o["v1"], lights=2 if o["u1"] - o["u0"] > 3.5 else 1)
# the doorcase: pilasters, entablature, pediment
for u in (8.6, 13.4):
    box("Ashlar", wp(fw, u, 4.9, 1.05), (1.0, 9.8, 0.5), wbasis(fw), chamfer=0.08)
    box("Ashlar", wp(fw, u, 0.3, 1.1), (1.3, 0.6, 0.7), wbasis(fw), chamfer=0.06)
box("Ashlar", wp(fw, 11.0, 10.2, 1.15), (6.4, 0.9, 0.7), wbasis(fw), chamfer=0.08)
prism("Ashlar", [(-3.6, 0.0), (3.6, 0.0), (0.0, 2.0)], 0.6, wp(fw, 11.0, 10.65, 1.25), wbasis(fw))
for side, w in (("left", SW["left"]), ("right", SW["right"])):
    ops = [dict(u0=12.2, u1=14.8, v0=3.4, v1=9.0), dict(u0=12.2, u1=14.8, v0=15.0, v1=20.6)]
    if side == "right":
        ops = [dict(u0=16 - o["u1"], u1=16 - o["u0"], v0=o["v0"], v1=o["v1"]) for o in ops]
    stone_storey(w, -2.0, PL, ops, style="ashlar", key="Ashlar", seed=22 if side == "left" else 23, phase=1)
    for o in ops:
        mullion_window(w, o["u0"], o["u1"], o["v0"], o["v1"], lights=1)
bo = [dict(u0=9.6, u1=12.4, v0=0.0, v1=8.6, kind="door")] + [dict(u0=u, u1=u + 4.2, v0=3.4, v1=9.0) for u in (2.6, 15.2)] + \
     [dict(u0=u, u1=u + 4.2, v0=15.0, v1=20.6) for u in (2.6, 15.2)]
stone_storey(SW["back"], -2.0, PL, bo, style="ashlar", key="Ashlar", seed=24)
door(SW["back"], 9.6, 12.4, 0.0, 8.6, sid="P02.GardenDoor", arched=0.0)
for o in bo[1:]:
    mullion_window(SW["back"], o["u0"], o["u1"], o["v0"], o["v1"], lights=2)
for w in SW.values():
    string_course(w, 12.4)
    string_course(w, PL - 0.4, proj=0.5, h=0.8)

# ---- ground floor: hall with the stair, study (west front), parlour (east front), pantry and kitchen behind
flags(-9.2, 9.2, -6.2, 6.2, 0.0, seed=25)
partition((-3.5, 6.2), (-3.5, -6.2), 0.0, 12.2, doors=((2.0, 5.2),))
partition((3.5, -6.2), (3.5, 6.2), 0.0, 12.2, doors=((7.0, 10.2),))
partition((-9.2, -2.4), (-3.5, -2.4), 0.0, 12.2, doors=((1.4, 4.2),))
partition((3.5, -2.4), (9.2, -2.4), 0.0, 12.2, doors=((1.4, 4.2),))
hole = stair(1.8, 4.6, 0.0, 13.0, (0, -1), width=3.0, tread=0.85, ceiling=13.0)
b.socket("Mayor (giver)", (-1.2, 0.0, 4.4), "npc", n=(0, 0, 1))
# study: the Mayor's desk by the window, shelves of minutes, his hearth
table((-6.4, 0.0, 3.6), L=5.0, Wd=2.6, h=3.6)
place("MayorsDesk", lambda: (box("Furniture", (0, 1.9, 0), (4.6, 3.8, 2.4), jitter=0.02), box("Furniture", (0, 3.95, 0), (5.0, 0.3, 2.8)),
                             box("Door", (-1.3, 2.4, 1.22), (1.6, 1.6, 0.06)), box("Door", (1.3, 2.4, 1.22), (1.6, 1.6, 0.06))),
      (-6.4, 0.0, 0.0), Matrix.Rotation(math.pi, 3, "Y"))
b.socket("H.LegacySocket.039", (-6.4, 0.0, 0.0), "MayorsDesk", n=(0, 0, 1))
lv, u_, m_ = shelves((-8.8, 0.0, -1.6), (-8.8, 0.0, 1.0), h=8.0, levels=5)
hearth(SW["left"], 9.4, width=3.4, height=4.4, depth=1.6)
# parlour: chairs about the hearth, a long table
hearth(SW["right"], 6.6, width=3.4, height=4.4, depth=1.6)
table((5.6, 0.0, 3.0), L=4.4, Wd=2.4, h=3.4, yaw=math.pi / 2)
bench((7.6, 0.0, 3.0), L=3.6, yaw=math.pi / 2)
# kitchen (east back): range, dresser, barrels; pantry (west back)
box("Stone", (6.4, 1.6, -5.2), (4.6, 3.2, 1.8), jitter=0.02, chamfer=0.1)
lv, u_, m_ = shelves((4.2, 0.0, -5.6), (4.2, 0.0, -3.2), h=7.0, levels=4)
barrel((-8.0, 0.0, -4.8))
barrel((-6.6, 0.0, -5.2), yaw=0.6)
sack((-5.0, 0.0, -5.0))
box("Oak", (0.0, 12.4, -2.4), (21.0, 1.0, 1.1), jitter=0.03)
boards(-9.9, 9.9, -6.9, 6.9, 13.0, holes=[hole], along="z", seed=26)

# ---- first floor: the Mayor's chamber (west), the second chamber (east)
partition((-3.5, 6.2), (-3.5, -6.2), 13.0, PL - 0.6, doors=((6.0, 9.2),))
partition((3.5, -6.2), (3.5, 6.2), 13.0, PL - 0.6, doors=((3.0, 6.2),))
place("Bed", bed_unit, (-6.6, 13.0, -1.4), Matrix.Rotation(math.pi / 2, 3, "Y"))
b.socket("H.N01.home", (-5.0, 13.0, 3.4), "npc_home")
b.socket("H.N01.bed", (-6.6, 13.0, -1.4), "npc_rest")
place("Wardrobe", lambda: (box("Furniture", (0, 4.0, 0), (4.0, 8.0, 2.0), jitter=0.02),
                           box("Door", (-0.95, 4.2, 1.05), (1.8, 6.8, 0.15)), box("Door", (0.95, 4.2, 1.05), (1.8, 6.8, 0.15)),
                           box("Furniture", (0, 8.15, 0), (4.4, 0.3, 2.3))),
      (-7.4, 13.0, 5.0), Matrix.Rotation(math.pi, 3, "Y"))
b.socket("H.LegacySocket.036", (-7.4, 13.0, 5.0), "Wardrobe")
place("Bed", bed_unit, (6.6, 13.0, -1.4), Matrix.Rotation(-math.pi / 2, 3, "Y"))
for k, (x, z) in enumerate(((5.0, 4.8), (8.0, 4.8))):
    place("HouseChest", lambda: (box("Furniture", (0, 1.1, 0), (3.2, 2.2, 1.8), jitter=0.02), box("Iron", (0, 2.25, 0), (3.3, 0.15, 1.9)),
                                 box("Iron", (0, 1.4, 0.92), (0.4, 0.5, 0.08))),
          (x, 13.0, z), Matrix.Rotation(math.pi, 3, "Y"))
    b.socket(("H.LegacySocket.037", "H.LegacySocket.038")[k], (x, 13.0, z), "HouseChest")

# ---- roof: hipped slate, twin end stacks
chimney(-13.4, -10.6, -0.2, 3.0, -1.0, PL + 13.0, key="Ashlar", style="ashlar", pots=2, seed=27)
chimney(10.6, 13.4, -0.2, 3.0, -1.0, PL + 13.0, key="Ashlar", style="ashlar", pots=2, seed=28)
R = roof(-11.0, 11.0, -8.0, 8.0, PL, pitch=42, axis="x", eave=1.8, verge=1.8, cover_kind="slate", hip=(1.0, 1.0), seed=29)

# ---- the raised forecourt to the square: balustraded walls, gate piers with ball finials, steps down
g = b.ground
fc = 12.6
for x0, x1 in ((-11.0, -2.8), (2.8, 11.0)):
    w_ = W((x0, 0, fc), (1, 0, 0), (0, 0, 1), x1 - x0, 1.2)
    lo = min(g(x, fc) for x in (x0, (x0 + x1) / 2, x1)) - 1.0
    ashlar_face("Ashlar", w_, 0.6, 0, x1 - x0, courses(lo, 2.6, 1.0), seed=seed_of(30, x0))
    box("Ashlar_Core", wp(w_, (x1 - x0) / 2, (lo + 2.6) / 2, 0), (x1 - x0, 2.6 - lo, 0.8), wbasis(w_))
    box("Ashlar", wp(w_, (x1 - x0) / 2, 2.85, 0), (x1 - x0 + 0.2, 0.5, 1.6), wbasis(w_), chamfer=0.08)
    B().collider(wp(w_, (x1 - x0) / 2, (lo + 3.1) / 2, 0), (x1 - x0, 3.1 - lo, 1.2), wbasis(w_))
for x in (-11.0, 11.0):
    box("Ashlar", (x, 1.4, (8.0 + fc) / 2), (1.2, 3.2, fc - 8.0), chamfer=0.08)
for x in (-2.8, 2.8):   # gate piers
    box("Ashlar", (x, 2.2, fc), (1.8, 6.0, 1.8), chamfer=0.1)
    box("Ashlar", (x, 5.4, fc), (2.2, 0.5, 2.2), chamfer=0.08)
    blob("Ashlar", (x, 6.4, fc), (0.7, 0.7, 0.7), seg=10, rings=6, rough=0.0)
flags(-10.4, 10.4, 8.0, fc, 0.0, seed=31)
steps_out(W((-2.8, 0, fc), (1, 0, 0), (0, 0, 1), 5.6, 0.0), 2.8, 4.6, depth=1.4)
b.socket("P02.ForecourtGate", (0.0, 0.0, fc), "door", n=(0, 0, 1), lock="none")

# ---- the walled garden behind
garden_wall((-11.0, -8.0), (-11.0, -26.0), h=6.0, seed=32, key="Stone")
garden_wall((-11.0, -26.0), (11.0, -26.0), h=6.0, seed=33)
garden_wall((11.0, -26.0), (11.0, -8.0), h=6.0, seed=34)
raised_bed(-9.0, -3.0, -22.0, -12.0, h=1.2, seed=5, plants=(32, 33, 34, 38))
raised_bed(3.0, 9.0, -22.0, -12.0, h=1.2, seed=6, plants=(32, 33, 35, 39))
bench((0.0, b.ground(0.0, -24.0), -24.0), L=5.0)
