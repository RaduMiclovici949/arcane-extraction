"""P03 Watch Post on r6: the Village Watch at the bridgehead. Captain Brann (quest giver), Constable Maeve Thorn (H.N20,
market patrol base); ConstableService spawns here (constablePost).

Identity (v002, kept): a small fortified stone lock-up: thick rubble walls, an ashlar doorcase, a squat hipped slate roof
with a stone bell-cote on the front, barred windows. By the door: the duty rota board, a lamp on an iron bracket, the
mounting block.
r6 (A10): 24 x 22, one storey: one guardroom (the duty desk, the staff rack, the bench, the chest); the lock-up and the
kit store go out through the back door.
"""
TINT = {"Plaster": (220, 214, 200), "Plaster_In": (226, 220, 206)}
b = B()
pl = Plan("P03")
E = 0.8                                  # 2.2 thick: a lock-up
DOORS = {("front", 12): ("P03.Door", "lockpick"), ("back", 17): ("P03.KitDoor", "lockpick")}
SW = storeys(pl, ["rubble"], e=E, doors=DOORS, seed=36, bars=True, arched=0.9)
fw = SW[("front", 0)]
fd = next(o for o in pl.ops("front", fw, 0) if o["r6"] == "door")
wall_lantern(fw, fd["u1"] + 2.0, 8.6)
# the duty rota board beside the door (outside), the mounting block
box("Oak", wp(fw, fd["u0"] - 3.4, 6.6, fw["t"] / 2 + 0.2), (3.6, 4.4, 0.4), wbasis(fw), jitter=0.02)
with paint(19):
    box("Props", wp(fw, fd["u0"] - 3.4, 6.6, fw["t"] / 2 + 0.42), (3.0, 3.8, 0.05), wbasis(fw))
mb = wp(fw, fd["u1"] + 6.0, 0.0, fw["t"] / 2 + 2.2)
box("Stone", mb + V((0, 0.8, 0)), (3.0, 2.0, 2.4), wbasis(fw), jitter=0.03, chamfer=0.1)
box("Stone", mb + V((0, 0.4, 0)) + fw["u"] * 1.9, (1.2, 1.0, 2.4), wbasis(fw), jitter=0.03, chamfer=0.1)
B().collider(mb + V((0, 0.8, 0)) + fw["u"] * 0.4, (4.2, 2.0, 2.4), wbasis(fw))
# the squat hipped slate roof and the stone bell-cote on the front eave over the door
roof6(pl, "slate", pitch=44, hip=(1.0, 1.0), e=E, eave=1.6, verge=1.6, seed=36)
bc = wp(fw, (fd["u0"] + fd["u1"]) / 2, pl.H + SLAB, 0.0)
for s in (-1, 1):
    box("Ashlar", bc + fw["u"] * s * 1.9 + V((0, 2.4, 0)), (1.0, 4.8, 1.4), wbasis(fw), chamfer=0.08)
box("Ashlar", bc + V((0, 5.2, 0)), (5.0, 0.9, 1.6), wbasis(fw), chamfer=0.08)
prism("Ashlar", [(-2.6, 0.0), (2.6, 0.0), (0.0, 1.8)], 1.6, bc + V((0, 5.6, 0)), wbasis(fw))
cyl("Iron", bc + V((0, 2.4, 0)), bc + V((0, 4.6, 0)), 1.0, 0.4, sides=10)
box("Ashlar", bc + V((0, 0.4, 0)), (5.0, 0.8, 1.8), wbasis(fw), chamfer=0.08)
# inside: flags, the desk under the front window, the staff rack, the bench, the chest; the rota inside too
interior(pl, ground="flags")
peg_rail(pl, 0, "left", 4.0, L=5.0, items=("cloak", "cloak", "tools"), seed=31)
wall_shelf(pl, 0, "back", 4.0, L=5.0, goods="books", seed=32)
with paint(19):
    box("Props", pl.P(-5.5, pl.iv0 + 0.1, 6.0), (2.4, 3.0, 0.06))
