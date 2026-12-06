"""P11 Thorn House on r6: Constable Maeve Thorn's home (H.N20.home).

Identity (v002, kept): plain, square and Watch-neat: two storeys of limewashed render over rubble between dressed quoins,
windows set in strict pairs, a timber-framed upper gable to the lane, plain verges, a slate roof.
r6 (A10): 26 x 32 x 2 storeys: the hall-kitchen (hearth, table and bench along the east wall, the dresser further back,
the stair up the west wall), Maeve's room above with the curtained box-room corner at the back.
"""
TINT = {"Plaster": (238, 236, 228), "Plaster_In": (240, 236, 226)}
b = B()
pl = Plan("P11")
E = 0.4
DOORS = {("front", 13): ("P11.Door", "lockpick"), ("back", 8): ("P11.YardDoor", "none")}
SW = storeys(pl, ["render", "render"], e=E, doors=DOORS, seed=110, lights=2)
fw = SW[("front", 0)]
fd = next(o for o in pl.ops("front", fw, 0) if o["r6"] == "door")
box("Ashlar", wp(fw, (fd["u0"] + fd["u1"]) / 2, fd["v1"] + 1.0, fw["t"] / 2 + 0.3), (fd["u1"] - fd["u0"] + 2.0, 0.6, 1.0), wbasis(fw), chamfer=0.08)
gable_chimney(pl, "right", 10.5, w=4.0, e=E, out=1.0, top=pl.H + 17.0, seed=111)
roof6(pl, "slate", pitch=48, e=E, eave=1.4, verge=0.6, seed=118, gable=("stone", "plaster"))
tie_beams(pl, n=2)
interior(pl, ground="flags")
peg_rail(pl, 0, "front", 6.0, L=5.0, items=("cloak", "cloak", "basket"), seed=112)   # the Watch cloaks by the door
peg_rail(pl, 0, "right", 4.0, L=4.0, items=("pan", "pan"), seed=113)
wall_shelf(pl, 1, "left", 6.0, L=5.0, goods="books", seed=114)
# the curtain round the box-room corner upstairs (the second bed): a rail and a drawn cloth
beam("Iron", pl.P(1.6, 20.4, STOREY + 9.0), pl.P(11.6, 20.4, STOREY + 9.0), 0.1, 0.1)
with paint(9):
    box("Props", pl.P(9.6, 20.4, STOREY + 4.6), (4.0, 8.6, 0.1))
rug(pl, 1, 0.0, 10.0, 6.0, 8.0, cell=2)
