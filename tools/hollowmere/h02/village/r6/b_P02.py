"""P02 Mayor's House on r6: Mayor Aldous (H.N01) lives here; he works at the Town Hall (P10, D02).

Identity (v002, kept): the only symmetric, all-ashlar house in Hollowmere: a central classical doorcase, stone
mullion-and-transom windows in matched bays, a string course, a hipped slate roof with twin end stacks.
r6 (A10): 36 x 26 x 2 storeys facing the square; the great hall across the ground floor (petitions at the long table, the
hearth on the east wall), the stair along the back wall up to the Mayor's chamber across the front.
"""
TINT = {"Plaster": (232, 226, 210), "Plaster_In": (236, 228, 208)}
b = B()
pl = Plan("P02")
E = 0.4
DOORS = {("front", 18): ("P02.FrontDoor", "lockpick"), ("back", 18): ("P02.GardenDoor", "lockpick")}
SW = pl.walls(E)
for k in range(pl.full):
    y1 = pl.H + SLAB if k == pl.full - 1 else (k + 1) * STOREY + 0.6
    for side in SIDES:
        w = SW[side]
        ops = pl.ops(side, w, k)
        stone_storey(w, base_level(pl, w) if k == 0 else k * STOREY, y1, ops, style="ashlar", seed=seed_of(29, side, k), phase=k)
        for o in ops:   # stone mullion-and-transom windows; the doors in oak
            if o["r6"] == "window":
                mullion_window(w, o["u0"], o["u1"], o["v0"], o["v1"], lights=2, transom=True)
        fill(w, [o for o in ops if o["r6"] == "door"], DOORS, arched=0.0)
        if k == 0:
            for o in ops:
                if o["r6"] == "door":
                    steps_out(w, (o["u0"] + o["u1"]) / 2, 8.0, landing=2.4 if side == "front" else 0.0)
string_course(SW["front"], STOREY + 0.2)
string_course(SW["back"], STOREY + 0.2)
string_course(SW["left"], STOREY + 0.2)
string_course(SW["right"], STOREY + 0.2)
# the classical doorcase: fluted pilasters, an entablature and a pediment round the front door
fd = next(o for o in pl.ops("front", SW["front"], 0) if o["r6"] == "door")
fw = SW["front"]
for uu in (fd["u0"] - 1.0, fd["u1"] + 1.0):
    box("Ashlar", wp(fw, uu, 5.4, fw["t"] / 2 + 0.35), (1.4, 10.8, 0.7), wbasis(fw), chamfer=0.08)
    box("Ashlar", wp(fw, uu, 0.4, fw["t"] / 2 + 0.45), (1.8, 0.8, 0.9), wbasis(fw), chamfer=0.08)
    box("Ashlar", wp(fw, uu, 10.6, fw["t"] / 2 + 0.45), (1.8, 0.6, 0.9), wbasis(fw), chamfer=0.08)
uc = (fd["u0"] + fd["u1"]) / 2
span = fd["u1"] - fd["u0"] + 4.0
box("Ashlar", wp(fw, uc, 11.4, fw["t"] / 2 + 0.5), (span, 1.2, 1.0), wbasis(fw), chamfer=0.08)
prism("Ashlar", [(-span / 2 - 0.3, 0.0), (span / 2 + 0.3, 0.0), (0.0, 2.6)], 1.0, wp(fw, uc, 12.0, fw["t"] / 2 + 0.5), wbasis(fw))
# the hipped slate roof and the twin end stacks
roof6(pl, "slate", pitch=42, hip=(1.0, 1.0), e=E, eave=1.8, verge=1.8, seed=29)
gable_chimney(pl, "left", 9.0, w=4.0, e=E, out=1.2, top=pl.H + 16.0, style="ashlar", key="Ashlar_Chimney", seed=291)
gable_chimney(pl, "right", 9.0, w=4.0, e=E, out=1.2, top=pl.H + 16.0, style="ashlar", key="Ashlar_Chimney", seed=292)
tie_beams(pl, n=3)
# inside: the great hall (oak floor upstairs, flags below), the hearth under the east stack, the long table
interior(pl, ground="flags", along="x")
rug(pl, 0, 3.0, 10.0, 12.0, 8.0, cell=45)
rug(pl, 1, 4.0, 9.0, 8.0, 6.0, cell=26)
wall_shelf(pl, 0, "back", -8.0, L=6.0, goods="books", seed=21)
peg_rail(pl, 1, "back", 10.0, L=5.0, items=("cloak", "cloak", "basket"), seed=22)
for i, u in enumerate((-12.0, 12.0)):   # the Mayor's chains of office and the town's charter on the hall's front wall
    box("Furniture", pl.P(u, pl.iv0 + 0.15, 7.0), (3.0, 4.0, 0.3))
    with paint(19):
        box("Props", pl.P(u, pl.iv0 + 0.32, 7.0), (2.4, 3.4, 0.05))
