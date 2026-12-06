"""P07 Smithy on r6: Hobb Ember (Lark Ember's brother), works below, sleeps in the loft.

Identity (v002, kept): a low, heavy, soot-stained rubble forge with one massive chimney; its front an open bay onto the
forge yard; boarded loft gables under a low slate roof; Lark Ember's charcoal by the shelter door.
r6 (A10): 30 x 28, 1.75 storeys: the forge hall open through a 16-wide bay, the forge and its stack on the back wall, the
anvil before it, the quench trough and the workbench beside; Hobb's loft up a ladder.
"""
TINT = {"Plaster": (214, 206, 190), "Plaster_In": (186, 176, 162)}
b = B()
pl = Plan("P07")
E = 0.6
DOORS = {("right", 6): ("P07.ShelterDoor", "lockpick")}
SW = storeys(pl, ["rubble", "rubble"], e=E, doors=DOORS, seed=70, lights=1)
fw = SW[("front", 0)]
bay = next(o for o in pl.ops("front", fw, 0) if o["r6"] == "bay")
for uu in (bay["u0"] - 0.6, bay["u1"] + 0.6):   # jowled oak posts at the bay ends, a heavy bressummer
    box("Oak", wp(fw, uu, (bay["v1"]) / 2, 0.0), (1.2, bay["v1"], fw["t"] + 0.3), wbasis(fw), jitter=0.03)
box("Oak", wp(fw, (bay["u0"] + bay["u1"]) / 2, bay["v1"] + 0.8, 0.0), (bay["u1"] - bay["u0"] + 3.0, 1.6, fw["t"] + 0.4), wbasis(fw), jitter=0.03)
# the massive forge stack: out of the back wall behind the forge, up through the roof
gable_chimney(pl, "back", 7.0, w=8.0, e=E, out=1.6, top=pl.H + 16.0, seed=71)
roof6(pl, "slate", pitch=40, e=E, eave=1.8, verge=1.2, seed=78, gable=("board", "board"))
tie_beams(pl, n=2)
interior(pl, ground="flags")
for i, (u, v, w_, h_) in enumerate(((-7.0, 26.4, 10.0, 12.0), (-10.0, 26.4, 4.0, 8.0))):   # soot on the back wall over the forge
    box("Soot", pl.P(u, v, 4.0 + h_ / 2), (w_, h_, 0.1))
peg_rail(pl, 0, "back", 6.0, L=6.0, items=("tools", "tools", "pan", "tools"), seed=72)
peg_rail(pl, 0, "left", 18.0, L=6.0, items=("tools", "tools", "tools"), seed=73)
for i, (u, v) in enumerate(((9.4, 2.6), (11.0, 3.2), (12.2, 2.4))):   # Lark's charcoal sacks by the shelter door
    sack(pl.P(u, v), yaw=i)
B().collider(pl.P(10.8, 2.9, 1.2), (4.6, 2.4, 2.2))
place("Barrel", _barrel, pl.P(-12.0, 3.0), Matrix.Identity(3))
B().collider(pl.P(-12.0, 3.0, 1.5), (2.2, 3.0, 2.2))
