"""P09 Scalehand Cottage on r6: Edda Scalehand's home, across the market from her Weighhouse.

Identity (v002, kept): of the cottage family: a rubble ground storey, a timber-framed cross gable to the market over the
door, the garret under a slate roof.
r6 (A10): 30 x 22, 1.75 storeys: the hall-kitchen with the hearth on the west gable; the stair (open beneath) along the
back wall from beside the scullery door to Edda's room in the garret.
"""
TINT = {"Plaster": (236, 226, 204), "Plaster_In": (240, 232, 214)}
b = B()
pl = Plan("P09")
E = 0.4
DOORS = {("front", 15): ("P09.Door", "lockpick"), ("right", 6): ("P09.ScullerDoor", "lockpick")}
SW = storeys(pl, ["rubble", "frame"], e=E, doors=DOORS, seed=90, lights=2)
gable_chimney(pl, "left", 6.0, w=4.0, e=E, out=1.0, top=pl.H + 13.0, seed=91)
# the framed cross gable over the door: its own ridge to the market, the main cover skips under it
CG = 14.0
B().skip.append((-CG / 2, CG / 2, 0.0, pl.hd + 3.0, pl.H))
roof(-CG / 2, CG / 2, -2.0, pl.hd + E, pl.H + SLAB, pitch=50, axis="z", eave=1.4, verge=1.0, cover_kind="slate",
     gable=(None, "plaster"), seed=101)
roof6(pl, "slate", pitch=50, e=E, eave=1.8, verge=1.4, seed=100, gable=("stone", "plaster"))
tie_beams(pl, n=2)
interior(pl, ground="flags")
wall_shelf(pl, 0, "front", -4.0, L=5.0, goods="crocks", seed=92)
peg_rail(pl, 0, "back", -6.0, L=5.0, items=("pan", "basket", "herbs"), seed=93)
rug(pl, 1, -2.0, 10.0, 8.0, 6.0, cell=34)
# Edda's own scale on the chest upstairs: the keeper of the public weights keeps her own
cyl("Iron", pl.P(-6.0, 2.7, STOREY + 2.6), pl.P(-6.0, 2.7, STOREY + 4.6), 0.12, sides=6)
beam("Iron", pl.P(-7.4, 2.7, STOREY + 4.6), pl.P(-4.6, 2.7, STOREY + 4.6), 0.1, 0.1)
