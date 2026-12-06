"""P10 Town Hall (D02 mass) on r6: the shell only in this batch (D02 is its own district); the U02 shaft opens in its
ground floor. A plain civic ashlar block: a string course, a hipped slate roof, a pedimented door.
r6 (A10): 40 x 32 x 2 storeys, the generic plan (front and back doors, the stair on the left wall, open floors).
"""
TINT = {"Plaster": (226, 222, 214), "Plaster_In": (232, 228, 220)}
b = B()
pl = Plan("P10")
E = 0.4
SW = storeys(pl, ["ashlar", "ashlar"], e=E, doors={("front", 20): ("P10.Door", "lockpick"), ("back", 26): ("P10.BackDoor", "lockpick")},
             seed=100, lights=2)
for side in SIDES:
    string_course(SW[(side, 1)], STOREY + 0.2)
roof6(pl, "slate", pitch=40, hip=(1.0, 1.0), e=E, eave=1.8, verge=1.8, seed=103)
interior(pl, ground="flags")
