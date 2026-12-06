"""P13 Granary on r6: Agnes Crust's grain store (H.N05; same owner as the Bakery).

Identity (v002, kept): blind rubble walls slit for air, a hoist gable to the lane with the loading door at the granary
floor, a hoist beam and pulley; warm clay tile like the Bakery; the side door chalked with the flour debts.
r6 (A10): 24 x 28 x 2 storeys: the sack bay behind the cart doors, the stair up the west wall, the chalk door east; the
granary floor above with the bins.
"""
TINT = {"Plaster": (226, 214, 190), "Plaster_In": (214, 204, 184)}
b = B()
pl = Plan("P13")
E = 0.6
DOORS = {("front", 12): ("P13.CartDoor", "lockpick"), ("right", 19): ("P13.ChalkDoor", "lockpick")}
SW = storeys(pl, ["rubble", "rubble"], e=E, doors=DOORS, seed=130, lights=1, bars=True)
for side, us in (("left", (6.0, 12.0, 18.0, 24.0)), ("back", (5.0, 12.5, 20.0))):
    for k in range(2):
        slits(SW[(side, k)], us, k * STOREY + 4.0, k * STOREY + 8.0)
# the flour debts chalked on the side door
cw = SW[("right", 0)]
cd = next(o for o in pl.ops("right", cw, 0) if o["r6"] == "door")
with paint(25):
    for i in range(9):
        uu = cd["u0"] + 1.0 + (i % 5) * 0.55
        vv = 4.0 + (i // 5) * 1.6
        box("Props", wp(cw, uu, vv, cw["t"] / 2 - 0.05), (0.08, 1.1, 0.05), wbasis(cw))
    box("Props", wp(cw, cd["u0"] + 2.1, 4.0, cw["t"] / 2 - 0.04), (2.8, 0.08, 0.05), wbasis(cw) @ Matrix.Rotation(0.35, 3, "Z"))
roof6(pl, "tile", pitch=52, e=E, eave=1.4, verge=1.0, seed=137, gable=("stone", "stone"))
tie_beams(pl, n=2)
interior(pl, ground="flags", along="z")
