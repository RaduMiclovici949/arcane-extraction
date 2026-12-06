"""P06 Apothecary on r6 (GDE.Site.H.D01.4 Market Herbal Courtyard): Old Marta (H.N02), herbalist.

Identity (v002, kept): the only thatch on the market: low, old and stubborn. Thick rubble walls with big quoins and small
deep windows, a half-hipped long-straw roof with sage-limewashed timber gable heads, an eyebrow hood over the door, a
raised stoep to the market; the court door to the herb courtyard on the east.
r6 (A10): 26 x 28 x 2 storeys: the shop (the stair up from beside the door along the west wall, the counter and the jar
wall at the back), Marta's room above with the drying rack.
"""
TINT = {"Plaster": (204, 214, 186), "Plaster_In": (236, 232, 214)}   # sage limewash
b = B()
pl = Plan("P06")
E = 0.6
DOORS = {("front", 13): ("P06.ShopDoor", "lockpick"), ("right", 8): ("P06.CourtDoor", "none")}
SW = storeys(pl, ["rubble", "render"], e=E, doors=DOORS, seed=60, steps=False, lights=1)   # sage limewash over the rubble
fw = SW[("front", 0)]
fd = next(o for o in pl.ops("front", fw, 0) if o["r6"] == "door")
steps_out(fw, (fd["u0"] + fd["u1"]) / 2, 10.0, landing=3.0)   # the raised stoep over the market
cw = SW[("right", 0)]
cd = next(o for o in pl.ops("right", cw, 0) if o["r6"] == "door")
steps_out(cw, (cd["u0"] + cd["u1"]) / 2, 6.0)
# the eyebrow hood over the shop door: a little thatched pent on two oak brackets
ub = (fd["u0"] + fd["u1"]) / 2
for s in (-1, 1):
    prism("Oak", [(0.0, 0.0), (0.0, -1.6), (2.2, 0.0)], 0.5, wp(fw, ub + s * 3.6, 11.2, fw["t"] / 2), Matrix((fw["n"], YV, fw["n"].cross(YV))).transposed())
hood = wp(fw, ub, 11.6, fw["t"] / 2 + 1.2)
box("Thatch", hood, (9.0, 0.9, 3.0), frame(fw["u"], YV * 0.94 + fw["n"] * -0.34), jitter=0.05)
wall_lantern(fw, fd["u0"] - 2.4, 8.0)
# the half-hipped long-straw roof with sage timber gable heads
roof6(pl, "thatch", pitch=52, hip=(0.42, 0.42), e=E, eave=2.2, verge=1.4, seed=61, gable=("plaster", "plaster"))
gable_chimney(pl, "left", 20.0, w=3.6, e=E, out=1.0, top=pl.H + 15.0, seed=62)
tie_beams(pl, n=2)
interior(pl, ground="flags", skip=("shelves",))
furn(pl, 0, "shelves", 2.4, 25.6, goods="jars")
wall_shelf(pl, 0, "left", 22.0, L=5.0, goods="crocks", seed=63)
wall_shelf(pl, 0, "right", 18.0, L=5.0, goods="crocks", seed=64)
for i, (u, v) in enumerate(((-6.0, 12.0), (-2.0, 12.0), (2.0, 12.0), (6.0, 16.0), (-6.0, 18.0), (0.0, 20.0))):
    hanging(pl.P(u, v, STOREY - 1.2), "herbs", seed=60 + i)
for i, (u, v) in enumerate(((-4.0, 6.0), (0.0, 6.0), (4.0, 8.0), (-2.0, 20.0))):
    hanging(pl.P(u, v, pl.H + SLAB - 0.3), "herbs", seed=70 + i)
rug(pl, 1, 0.0, 14.0, 8.0, 6.0, cell=42)
