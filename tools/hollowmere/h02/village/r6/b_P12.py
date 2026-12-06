"""P12 Holt House on r6: Sergeant Holt's home (H.N17.home).

Identity (v002, kept): a narrow gable-fronted townhouse close to the street: a rubble ground storey, one jettied oak
storey in pale limewash on carved brackets, a steep slate gable to the street.
r6 (A10): 22 x 26 x 2 storeys: the door beside the stair foot, the hall-kitchen with the hearth on the east wall and the
dresser by the back door, Holt's room above.
"""
TINT = {"Plaster": (240, 236, 224), "Plaster_In": (240, 234, 220)}
b = B()
pl = Plan("P12")
E = 0.4
JF = 1.4
DOORS = {("front", 13): ("P12.Door", "lockpick"), ("back", 8): ("P12.BackDoor", "none")}
SW = storeys(pl, ["rubble", None], e=E, doors=DOORS, seed=120, lights=2, jettied=("front",))
jetty(pl.walls(E)["front"], STOREY + 0.6, JF, brackets=(2.0, 8.0, 14.4, 20.8))
UP = rect_walls(-pl.hu, pl.hu, -pl.hd, pl.hd + JF, t=WALL_T)
for side in SIDES:
    w = UP[side]
    ops = pl.ops(side, w, 1)
    frame_storey(w, STOREY + 0.6, pl.H + SLAB, ops, trim=(WALL_T, WALL_T) if side in ("left", "right") else (0, 0),
                 rail=0.36, close=side == "front", braces=side != "front")
    fill(w, ops, lights=2)
boards(pl.iu0, pl.iu1, pl.hd - WALL_T, pl.hd + JF - WALL_T, STOREY, along="x", seed=121, joists=False)
roof(-pl.hu, pl.hu, -pl.hd, pl.hd + JF, pl.H + SLAB, pitch=55, axis="z", eave=1.4, verge=1.2, cover_kind="slate",
     gable=("plaster", "plaster"), seed=128)
gable_chimney(pl, "right", 13.0, w=4.0, e=E, out=1.0, top=pl.H + 18.0, seed=122)
tie_beams(pl, n=2)
interior(pl, ground="flags")
peg_rail(pl, 0, "front", 6.0, L=4.0, items=("cloak", "basket"), seed=123)
wall_shelf(pl, 0, "back", -4.0, L=4.0, goods="crocks", seed=124)
