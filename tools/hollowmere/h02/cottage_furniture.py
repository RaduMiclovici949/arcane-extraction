"""H02 cottage: furnishing (SC06). Executed by cottage.py with its globals (studs, building space).

Story: a Hollowmere household of two. The hall is kitchen + living room around the inglenook: the dresser
(the Cupboard loot socket) holds the good plates, bread and a jug wait on the trestle table, herbs dry from
the tie beam, a cauldron hangs on the crane. The bed chamber behind the partition has the marriage chest
(the HouseChest socket) at the foot of the bed and the window that a quiet burglar climbs through.
Clusters: hearth (focal), table, dresser + worktable (kitchen wall), bed + chest, washstand; the routes
door -> hall -> chamber doorway -> window landing stay clear (>= 4 studs).
"""

P = {  # palette cells (cottage_lib.PALETTE)
    "terracotta": 0, "cream": 1, "blueglaze": 2, "copper": 3, "pewter": 4, "crust": 5, "cheese": 6, "apple": 7,
    "greenveg": 8, "wax": 9, "flame": 10, "soot": 11, "wicker": 12, "rope": 13, "herb": 14, "lavender": 15,
    "flower_r": 16, "flower_y": 17, "leather": 18, "wool": 19, "redwool": 20, "darkwood": 21, "lightwood": 22,
    "iron": 23, "brass": 24, "linen": 25, "bluecloth": 26, "greencloth": 27, "bark": 28, "logend": 29, "ash": 30,
    "bottle": 31,
}
FR = random.Random(2207)


def yaw(a):
    return Matrix.Rotation(a, 3, "Y")


def at(o, rot, p):
    """local point p (in a piece's frame: +z = its front) -> building space"""
    return V(o) + rot @ V(p)


def lbox(key, o, rot, c, size, jit=0.02):
    box(key, at(o, rot, c), size, rot, jitter=jit)


def leg(key, o, rot, p0, p1, w=0.45):
    beam(key, at(o, rot, p0), at(o, rot, p1), w, w, jitter=0.02)


def disc(o, rot, c, r, t, cell, axis=(0, 0, 1), sides=12):
    with paint(cell):
        a = rot @ V(axis).normalized()
        p = at(o, rot, c)
        cyl("Props", p - a * t / 2, p + a * t / 2, r, sides=sides)


def jug(p, h=1.0, r=0.42, cell=P["cream"]):
    p = V(p)
    with paint(cell):
        cyl("Props", p, p + V((0, h * 0.55, 0)), r * 0.8, r, sides=10)
        cyl("Props", p + V((0, h * 0.55, 0)), p + V((0, h, 0)), r, r * 0.62, sides=10)
        cyl("Props", p + V((0, h, 0)), p + V((0, h * 1.12, 0)), r * 0.62, r * 0.72, sides=10)
        sweep("Props", [p + V((r * 0.95, h * 0.85, 0)), p + V((r * 1.45, h * 0.72, 0)), p + V((r * 1.4, h * 0.4, 0)), p + V((r * 0.85, h * 0.28, 0))],
              0.12, 0.12)


def bowl(p, r=0.6, cell=P["cream"]):
    p = V(p)
    with paint(cell):
        cyl("Props", p, p + V((0, r * 0.45, 0)), r * 0.55, r, sides=12)


def candle(p, cell_holder=P["brass"], tall=0.7, light=None):
    p = V(p)
    with paint(cell_holder):
        cyl("Props", p, p + V((0, 0.08, 0)), 0.42, sides=10)
        cyl("Props", p + V((0, 0.08, 0)), p + V((0, 0.3, 0)), 0.12, 0.16, sides=8)
    with paint(P["wax"]):
        cyl("Props", p + V((0, 0.3, 0)), p + V((0, 0.3 + tall, 0)), 0.1, 0.09, sides=8)
    with paint(P["flame"]):
        blob("Props", p + V((0, 0.42 + tall, 0)), (0.07, 0.15, 0.07), seg=6, rings=3, rough=0.0)
    if light:
        LIGHTS.append(dict(name=light, kind="Point", p=p + V((0, 0.55 + tall, 0)), color=(255, 186, 110), brightness=0.9, range=14))


def barrel(p, r=1.05, h=3.0, key="Furniture"):
    p = V(p)
    prof = [(0.0, 0.9), (0.18, 0.97), (0.5, 1.0), (0.82, 0.97), (1.0, 0.9)]
    for (t0, k0), (t1, k1) in zip(prof, prof[1:]):
        cyl(key, p + V((0, h * t0, 0)), p + V((0, h * t1, 0)), r * k0, r * k1, sides=14, caps=(t0 == 0 or t1 == 1))
    for t in (0.1, 0.32, 0.68, 0.9):
        k = 0.92 + 0.08 * math.sin(math.pi * t) + 0.015
        cyl("Iron", p + V((0, h * t - 0.12, 0)), p + V((0, h * t + 0.12, 0)), r * k, sides=14, caps=False)


# ------------------------------------------------------------------ the hall
def dresser():
    """Welsh dresser on the back wall: closed base (doors + drawers), open plate rack. Cupboard socket."""
    o, rot = V((-8.0, 0, -9.8)), yaw(0)
    w = 5.4
    lbox("Furniture", o, rot, (0, 0.2, 0.95), (w - 0.4, 0.4, 1.5))                       # recessed plinth
    lbox("Furniture", o, rot, (0, 1.85, 0.9), (w, 2.9, 1.8))                            # carcass
    lbox("Furniture", o, rot, (0, 3.42, 1.0), (w + 0.4, 0.24, 2.1))                     # worktop
    for sx in (-1, 1):
        lbox("Furniture", o, rot, (sx * w / 4, 2.82, 1.84), (w / 2 - 0.25, 0.62, 0.14))   # drawers
        lbox("Furniture", o, rot, (sx * w / 4, 1.38, 1.84), (w / 2 - 0.25, 1.86, 0.12))   # doors
        lbox("Furniture", o, rot, (sx * w / 4, 1.38, 1.93), (w / 2 - 1.0, 1.2, 0.1))      # fielded panels
        with paint(P["brass"]):
            cyl("Props", at(o, rot, (sx * w / 4, 2.82, 1.9)), at(o, rot, (sx * w / 4, 2.82, 2.05)), 0.12, sides=8)
            cyl("Props", at(o, rot, (sx * 0.45, 1.5, 1.95)), at(o, rot, (sx * 0.45, 1.5, 2.1)), 0.1, sides=8)
    lbox("Furniture", o, rot, (0, 1.38, 1.86), (0.3, 1.86, 0.1))                          # centre stile
    for sx in (-1, 1):                                                                       # rack sides
        lbox("Furniture", o, rot, (sx * (w / 2 - 0.15), 5.5, 0.48), (0.3, 4.1, 0.95))
    lbox("Furniture", o, rot, (0, 5.5, 0.08), (w - 0.3, 4.1, 0.16))                        # back boards
    for y in (4.75, 6.05):
        lbox("Furniture", o, rot, (0, y, 0.5), (w - 0.5, 0.18, 0.85))                     # shelves
    lbox("Furniture", o, rot, (0, 7.62, 0.6), (w + 0.5, 0.36, 1.25))                      # cornice
    lbox("Furniture", o, rot, (0, 7.34, 0.55), (w - 0.4, 0.3, 1.0))
    # plates standing on the shelves, bowls and jugs below
    for row, y in enumerate((4.84, 6.14)):
        n = 5
        for i in range(n):
            x = -w / 2 + 0.75 + i * (w - 1.5) / (n - 1)
            cell = P["blueglaze"] if (i + row) % 2 == 0 else P["cream"]
            if row == 1 and i == 3:
                continue  # one plate is missing (it is on the table)
            r = 0.56
            disc(o, rot, (x, y + r, 0.34), r, 0.08, cell, axis=(0, 0.25, 1), sides=18)
    for x, cell in ((-1.9, P["cream"]), (-0.6, P["blueglaze"]), (0.7, P["cream"])):
        bowl(at(o, rot, (x, 3.54, 0.55)), 0.48, cell)
    jug(at(o, rot, (1.85, 3.54, 0.7)), 1.1, 0.42, P["blueglaze"])
    with paint(P["crust"]):
        blob("Props", at(o, rot, (-2.0, 3.85, 1.35)), (0.75, 0.32, 0.45), seg=8, rings=4, seed=11, rough=0.06)
    SOCKETS["Cupboard"] = dict(at=V((-8.0, 0, -8.6)), visual="dresser")


def table_and_benches():
    o, rot = V((-3.4, 0, 3.0)), yaw(0.03)
    L, Wd, H = 6.2, 2.8, 2.75
    for i in range(3):                                                                       # three boards
        lbox("Furniture", o, rot, (0, H - 0.15, -Wd / 2 + Wd / 6 + i * Wd / 3), (L, 0.3, Wd / 3 - 0.05), jit=0.02)
    for sx in (-1, 1):                                                                       # trestles
        x = sx * (L / 2 - 0.9)
        lbox("Furniture", o, rot, (x, 1.3, 0), (0.55, 2.3, 0.6))
        lbox("Furniture", o, rot, (x, 0.2, 0), (0.7, 0.4, Wd - 0.2))
        lbox("Furniture", o, rot, (x, H - 0.45, 0), (0.6, 0.3, Wd - 0.6))
    lbox("Furniture", o, rot, (0, 0.9, 0), (L - 1.4, 0.4, 0.4))                             # stretcher
    for zs in (-1, 1):                                                                       # benches
        bz = zs * (Wd / 2 + 1.05)
        lbox("Furniture", o, rot, (0.1, 1.55, bz), (L - 0.8, 0.22, 1.0))
        for sx in (-1, 1):
            leg("Furniture", o, rot, (sx * (L / 2 - 1.0), 1.45, bz), (sx * (L / 2 - 0.7), 0.0, bz + zs * 0.3), 0.32)
            leg("Furniture", o, rot, (sx * (L / 2 - 1.0), 1.45, bz), (sx * (L / 2 - 0.7), 0.0, bz - zs * 0.3), 0.32)
    # supper being laid
    top = H
    disc(o, rot, (-1.6, top + 0.04, 0.5), 0.56, 0.08, P["blueglaze"], axis=(0, 1, 0), sides=18)
    disc(o, rot, (1.2, top + 0.04, 0.6), 0.56, 0.08, P["cream"], axis=(0, 1, 0), sides=18)
    with paint(P["lightwood"]):
        lbox("Props", o, rot, (0.0, top + 0.06, -0.6), (1.8, 0.12, 1.1))                    # bread board
    with paint(P["crust"]):
        blob("Props", at(o, rot, (-0.2, top + 0.4, -0.6)), (0.7, 0.32, 0.42), seg=8, rings=4, seed=21, rough=0.05)
    with paint(P["cheese"]):
        prism("Props", [(0, 0), (0.8, 0), (0.0, 0.5)], 0.42, at(o, rot, (0.4, top + 0.33, -0.4)), rot @ Matrix.Rotation(-math.pi / 2, 3, "X"))
    with paint(P["pewter"]):
        lbox("Props", o, rot, (0.9, top + 0.15, -0.3), (0.9, 0.05, 0.12), jit=0)          # knife
    jug(at(o, rot, (-0.9, top, 0.0)), 1.0, 0.4, P["cream"])
    for x, cell in ((-1.9, P["copper"]), (1.6, P["terracotta"])):
        with paint(cell):
            p = at(o, rot, (x, top, -0.2))
            cyl("Props", p, p + V((0, 0.7, 0)), 0.3, 0.34, sides=10)
    with paint(P["apple"]):
        for i in range(3):
            blob("Props", at(o, rot, (2.2 + 0.32 * i, top + 0.22, -0.7 + 0.2 * (i % 2))), (0.22, 0.2, 0.22), seg=7, rings=4, rough=0.03)
    candle(at(o, rot, (0.4, top, 0.7)), light="TableCandle")


def armchair():
    o = V((-9.0, 0, 4.7))
    rot = yaw(math.atan2(-3.0, -4.7))    # faces the fire
    lbox("Furniture", o, rot, (0, 1.55, 0), (2.3, 0.3, 2.2))                               # seat
    for sx in (-1, 1):
        for sz in (-1, 1):
            leg("Furniture", o, rot, (sx * 0.95, 1.45, sz * 0.9), (sx * 1.0, 0.0, sz * 0.98), 0.38)
        lbox("Furniture", o, rot, (sx * 1.05, 2.9, 0.1), (0.3, 0.22, 2.1))                 # arms
        leg("Furniture", o, rot, (sx * 1.05, 1.6, 0.95), (sx * 1.05, 2.85, 0.95), 0.3)
    back = rot @ Matrix.Rotation(-0.2, 3, "X")
    for i in range(5):
        box("Furniture", at(o, rot, (-0.8 + i * 0.4, 3.4, -1.15)), (0.26, 3.5, 0.18), back, jitter=0.02)
    box("Furniture", at(o, rot, (0, 5.1, -1.45)), (2.4, 0.45, 0.3), back, jitter=0.02)
    box("Fabric", at(o, rot, (0, 1.88, 0.05)), (2.0, 0.4, 1.9), rot, jitter=0.07)         # cushion
    with paint(P["redwool"]):                                                                # shawl over the arm
        box("Props", at(o, rot, (1.1, 2.6, -0.1)), (0.5, 0.9, 1.4), rot, jitter=0.08)


def hearth_dressing():
    # fire: andirons, logs, embers; crane + cauldron; kettle, bellows, poker
    for zs in (-1, 1):
        sweep("Iron", [V((-15.6, 0.0, zs * 1.1)), V((-13.0, 0.0, zs * 1.1)), V((-12.7, 0.9, zs * 1.1)), V((-12.5, 1.2, zs * 1.1))], 0.22, 0.22)
    with paint(P["bark"]):
        for i, (dz, dy) in enumerate(((-0.45, 0.35), (0.4, 0.35), (0.0, 0.85))):
            cyl("Props", V((-15.6, dy, dz)), V((-12.9, dy + 0.12, dz * 0.8)), 0.36, 0.32, sides=8)
    with paint(P["flame"]):
        for i in range(7):
            blob("Props", V((-14.8 + FR.uniform(-0.6, 0.8), 0.25, FR.uniform(-0.9, 0.9))), (0.32, 0.12, 0.3), seg=6, rings=3, rough=0.1)
        for i in range(3):
            blob("Props", V((-14.4 + i * 0.5, 1.1 + 0.2 * (i % 2), FR.uniform(-0.3, 0.3))), (0.18, 0.55, 0.18), seg=6, rings=4, rough=0.15)
    with paint(P["ash"]):
        box("Props", V((-14.3, 0.05, 0)), (3.2, 0.1, 2.6), jitter=0.1)
    LIGHTS.append(dict(name="HearthFire", kind="Point", p=V((-13.6, 1.6, 0)), color=(255, 140, 64), brightness=2.2, range=26, flicker=True))
    # crane pivoting on the right-hand cheek
    cyl("Iron", V((-12.2, 0.2, -2.35)), V((-12.2, 4.3, -2.35)), 0.11, sides=8)
    sweep("Iron", [V((-12.2, 4.0, -2.35)), V((-14.3, 4.0, -0.2))], 0.18, 0.2)
    sweep("Iron", [V((-12.2, 2.2, -2.35)), V((-13.4, 3.95, -1.1))], 0.12, 0.12)
    cyl("Iron", V((-14.2, 4.0, -0.25)), V((-14.2, 2.75, -0.25)), 0.05, sides=6)
    cyl("Iron", V((-14.2, 1.3, -0.25)), V((-14.2, 2.75, -0.25)), 0.75, 0.62, sides=12)  # cauldron
    cyl("Iron", V((-14.2, 0.95, -0.25)), V((-14.2, 1.3, -0.25)), 0.5, 0.75, sides=12)
    sweep("Iron", [V((-14.95, 2.6, -0.25)), V((-14.6, 3.1, -0.25)), V((-13.8, 3.1, -0.25)), V((-13.45, 2.6, -0.25))], 0.07, 0.07)
    with paint(P["copper"]):                                                                # kettle on the hearth stone
        p = V((-10.4, 0.15, -2.0))
        cyl("Props", p, p + V((0, 0.8, 0)), 0.55, 0.45, sides=10)
        cyl("Props", p + V((0, 0.8, 0)), p + V((0, 1.0, 0)), 0.45, 0.15, sides=10)
        sweep("Props", [p + V((0.45, 0.5, 0)), p + V((0.95, 0.85, 0))], 0.12, 0.12)
        sweep("Props", [p + V((-0.3, 1.0, 0)), p + V((0, 1.45, 0)), p + V((0.3, 1.0, 0))], 0.08, 0.08)
    with paint(P["leather"]):                                                               # bellows
        prism("Props", [(-0.5, 0), (0.5, 0), (0.25, 1.6), (-0.25, 1.6)], 0.35, V((-11.0, 0.1, -3.6)), yaw(0.3) @ Matrix.Rotation(-1.35, 3, "X"))
    cyl("Iron", V((-11.0, 0.1, 3.9)), V((-11.25, 3.4, 4.05)), 0.07, sides=6)               # poker + tongs
    cyl("Iron", V((-10.8, 0.1, 4.1)), V((-11.15, 3.3, 4.15)), 0.07, sides=6)
    # mantel shelf on the bressummer
    box("Furniture", V((-11.2, 6.05, 0)), (0.9, 0.2, 7.8), jitter=0.02)
    candle(V((-11.15, 6.15, -3.0)), P["pewter"], 0.8)
    candle(V((-11.15, 6.15, 3.0)), P["pewter"], 0.8)
    for z, cell, h in ((-1.4, P["terracotta"], 0.9), (-0.6, P["blueglaze"], 0.7), (1.1, P["cream"], 1.0)):
        with paint(cell):
            cyl("Props", V((-11.2, 6.15, z)), V((-11.2, 6.15 + h, z)), 0.3, 0.26, sides=10)
    # log basket and stacked logs by the fire
    with paint(P["wicker"]):
        cyl("Props", V((-11.6, 0, 6.9)), V((-11.6, 1.4, 6.9)), 0.95, 1.1, sides=12)
        sweep("Props", [V((-12.65, 1.4, 6.9)), V((-12.2, 2.3, 6.9)), V((-11.0, 2.3, 6.9)), V((-10.55, 1.4, 6.9))], 0.14, 0.14)
    with paint(P["bark"]):
        for i in range(4):
            a = i * 0.8
            cyl("Props", V((-11.6 - 0.7 * math.cos(a), 1.3 + 0.15 * i, 6.9 - 0.5 * math.sin(a))),
                V((-11.6 + 0.7 * math.cos(a), 1.5 + 0.15 * i, 6.9 + 0.5 * math.sin(a))), 0.24, sides=7)


def rug(c, sx, sz, cell_border=P["redwool"]):
    c = V(c)
    box("Fabric", c + V((0, 0.05, 0)), (sx, 0.1, sz), jitter=0.0)
    with paint(cell_border):
        for zs in (-1, 1):
            box("Props", c + V((0, 0.06, zs * (sz / 2 - 0.4))), (sx - 0.1, 0.1, 0.35), jitter=0.0)
        for i in range(int(sx / 0.35)):
            for zs in (-1, 1):
                box("Props", c + V((-sx / 2 + 0.2 + i * 0.35, 0.03, zs * (sz / 2 + 0.18))), (0.08, 0.05, 0.36), jitter=0.02)


def kitchen_wall():
    """worktable under the back window, barrel, crocks; herbs drying from the tie beam"""
    o, rot = V((-2.0, 0, -9.8)), yaw(0)
    lbox("Furniture", o, rot, (0, 3.0, 1.0), (5.0, 0.3, 1.9))
    for sx in (-1, 1):
        for zz in (0.3, 1.7):
            leg("Furniture", o, rot, (sx * 2.2, 2.9, zz), (sx * 2.2, 0, zz), 0.4)
    lbox("Furniture", o, rot, (0, 0.65, 1.0), (4.6, 0.2, 1.6))                             # pot shelf
    with paint(P["terracotta"]):
        for x in (-1.5, -0.4):
            p = at(o, rot, (x, 0.75, 1.0))
            cyl("Props", p, p + V((0, 1.0, 0)), 0.42, 0.5, sides=10)
    with paint(P["wicker"]):
        lbox("Props", o, rot, (1.2, 1.15, 1.0), (1.6, 0.8, 1.1))
    with paint(P["greenveg"]):
        for i in range(4):
            blob("Props", at(o, rot, (0.8 + 0.3 * i, 1.65, 0.9 + 0.15 * (i % 2))), (0.25, 0.2, 0.25), seg=7, rings=4, rough=0.08)
    bowl(at(o, rot, (-1.2, 3.15, 1.0)), 0.85, P["cream"])                                   # dough bowl
    with paint(P["lightwood"]):
        lbox("Props", o, rot, (0.9, 3.21, 1.1), (1.6, 0.12, 1.0))
        cyl("Props", at(o, rot, (0.3, 3.4, 1.55)), at(o, rot, (1.6, 3.4, 1.55)), 0.13, sides=8)
    with paint(P["greenveg"]):
        for i in range(3):
            blob("Props", at(o, rot, (0.6 + 0.4 * i, 3.45, 1.0)), (0.2, 0.18, 0.2), seg=6, rings=3, rough=0.05)
    with paint(P["ash"]):
        p = at(o, rot, (2.0, 3.15, 0.6))
        cyl("Props", p, p + V((0, 0.5, 0)), 0.36, 0.42, sides=10)
    barrel(V((2.4, 0, -8.5)), 1.0, 2.9)
    with paint(P["lightwood"]):
        cyl("Props", V((2.4, 2.92, -8.5)), V((2.4, 3.02, -8.5)), 0.95, sides=14)
    with paint(P["pewter"]):
        p = V((2.5, 3.02, -8.2))
        cyl("Props", p, p + V((0, 0.5, 0)), 0.25, 0.28, sides=8)
    # herbs drying from the west tie beam: tied bunches of stems, heads down
    for i, z in enumerate((-7.4, -5.6, -3.8, 3.6, 5.4, 7.2)):
        x = -6.5 + (0.25 if i % 2 else -0.25)
        head = (P["herb"], P["lavender"], P["herb"], P["flower_y"], P["herb"], P["lavender"])[i]
        drop = 10.3 - 0.25 * (i % 3)
        with paint(P["rope"]):
            cyl("Props", V((x, 11.15, z)), V((x, drop, z)), 0.04, sides=4)
            cyl("Props", V((x, drop + 0.05, z)), V((x, drop - 0.25, z)), 0.13, sides=6)
        for k in range(9):
            a = k / 9 * math.tau + FR.uniform(-0.2, 0.2)
            spread = FR.uniform(0.18, 0.4)
            tip = V((x + spread * math.cos(a), drop - FR.uniform(1.1, 1.6), z + spread * math.sin(a)))
            root = V((x, drop - 0.1, z))
            with paint(P["herb"] if head != P["herb"] else P["greenveg"]):
                cyl("Props", root, tip, 0.045, 0.03, sides=4, caps=False)
            with paint(head):
                for t in (0.45, 0.7, 0.95):
                    q = root.lerp(tip, t)
                    blob("Props", q, (0.08, 0.2, 0.08), seg=4, rings=2, rough=0.15)


def front_wall_inside():
    # peg rail by the door with a cloak and a basket; broom in the corner
    box("Furniture", V((-11.0, 6.6, 9.65)), (3.6, 0.35, 0.25), jitter=0.02)
    for x in (-12.2, -11.0, -9.8):
        cyl("Furniture", V((x, 6.6, 9.6)), V((x, 6.85, 8.95)), 0.1, sides=6)
    with paint(P["greencloth"]):
        box("Props", V((-12.2, 4.6, 9.3)), (1.4, 3.8, 0.4), taper=0.0, jitter=0.12)
    with paint(P["wicker"]):
        cyl("Props", V((-9.8, 5.6, 9.2)), V((-9.8, 6.4, 9.2)), 0.45, 0.6, sides=10)
    with paint(P["lightwood"]):
        cyl("Props", V((4.9, 0.6, 9.3)), V((5.2, 6.4, 9.55)), 0.09, sides=6)
    with paint(P["wicker"]):
        cyl("Props", V((4.85, 0.0, 9.2)), V((4.9, 1.0, 9.25)), 0.5, 0.25, sides=8)


# ------------------------------------------------------------------ the bed chamber
def bed_and_chest():
    o, rot = V((11.0, 0, -9.8)), yaw(0)                     # head against the back wall, foot toward +z
    Wb, Lb = 5.2, 7.0
    for sx in (-1, 1):
        lbox("Furniture", o, rot, (sx * (Wb / 2 - 0.25), 2.6, 0.3), (0.5, 5.2, 0.5))          # head posts
        lbox("Furniture", o, rot, (sx * (Wb / 2 - 0.25), 1.5, Lb - 0.3), (0.5, 3.0, 0.5))      # foot posts
        lbox("Furniture", o, rot, (sx * (Wb / 2 - 0.2), 1.3, Lb / 2), (0.3, 0.6, Lb - 0.9))    # side rails
        with paint(P["darkwood"]):
            blob("Props", at(o, rot, (sx * (Wb / 2 - 0.25), 5.35, 0.3)), (0.3, 0.32, 0.3), seg=8, rings=4, rough=0.0)
    prism("Furniture", [(-Wb / 2 + 0.5, 0), (Wb / 2 - 0.5, 0), (Wb / 2 - 0.5, 1.6), (0.9, 2.1), (0, 2.25), (-0.9, 2.1), (-Wb / 2 + 0.5, 1.6)],
          0.3, at(o, rot, (0, 2.4, 0.3)), rot)                                                  # carved headboard
    lbox("Furniture", o, rot, (0, 2.2, Lb - 0.3), (Wb - 1.0, 1.4, 0.3))                         # footboard
    with paint(P["linen"]):
        lbox("Props", o, rot, (0, 2.0, Lb / 2), (Wb - 0.7, 0.8, Lb - 0.8), jit=0.06)           # mattress
        for sx in (-1, 1):
            blob("Props", at(o, rot, (sx * 1.1, 2.65, 1.25)), (1.0, 0.38, 0.6), seg=8, rings=4, rough=0.04)
    box("Fabric", at(o, rot, (0, 2.5, 4.3)), (Wb - 0.4, 0.25, 4.6), rot, jitter=0.05)          # quilt
    box("Fabric", at(o, rot, (0, 2.6, 2.1)), (Wb - 0.4, 0.3, 0.6), rot, jitter=0.05)           # turned-down edge
    with paint(P["redwool"]):
        box("Props", at(o, rot, (0.6, 2.7, 5.6)), (Wb - 0.2, 0.2, 1.4), rot @ Matrix.Rotation(0.05, 3, "Y"), jitter=0.06)
    # marriage chest at the foot: HouseChest socket
    c = V((11.0, 0, -1.4))
    box("Furniture", c + V((0, 1.0, 0)), (3.2, 1.75, 1.9), jitter=0.02)
    box("Furniture", c + V((0, 1.98, 0)), (3.4, 0.22, 2.05), jitter=0.02)
    box("Furniture", c + V((0, 0.1, 0)), (3.3, 0.2, 2.0), jitter=0.02)
    for x in (-1.1, 1.1):
        box("Iron", c + V((x, 1.1, 0.0)), (0.22, 2.0, 2.12), jitter=0.0)
    box("Iron", c + V((0, 1.5, 0.99)), (0.5, 0.6, 0.06), jitter=0.0)
    for x in (-1.75, 1.75):
        sweep("Iron", [c + V((x, 1.3, -0.35)), c + V((x * 1.08, 1.15, 0)), c + V((x, 1.3, 0.35))], 0.08, 0.08)
    SOCKETS["HouseChest"] = dict(at=V((11.0, 0, -1.4)), visual="chest")
    # bedside stool + candle, washstand, pegs, rug
    with paint(P["lightwood"]):
        cyl("Props", V((7.3, 1.75, -8.4)), V((7.3, 2.0, -8.4)), 0.75, sides=12)
    for k in range(3):
        a = k / 3 * math.tau
        beam("Furniture", V((7.3 + 0.4 * math.cos(a), 1.75, -8.4 + 0.4 * math.sin(a))),
             V((7.3 + 0.65 * math.cos(a), 0.0, -8.4 + 0.65 * math.sin(a))), 0.2, 0.2)
    candle(V((7.3, 2.0, -8.4)), P["brass"], 0.6, light="ChamberCandle")
    o2, rot2 = V((13.8, 0, 8.3)), yaw(-math.pi / 2)
    lbox("Furniture", o2, rot2, (0, 2.9, 0.8), (2.4, 0.2, 1.6))
    for sx in (-1, 1):
        for zz in (0.15, 1.45):
            leg("Furniture", o2, rot2, (sx * 1.0, 2.8, zz), (sx * 1.0, 0, zz), 0.3)
    lbox("Furniture", o2, rot2, (0, 0.6, 0.8), (2.1, 0.15, 1.3))
    bowl(at(o2, rot2, (0, 3.0, 0.8)), 0.75, P["cream"])
    jug(at(o2, rot2, (0.6, 0.75, 0.8)), 1.2, 0.42, P["cream"])
    with paint(P["linen"]):
        box("Props", at(o2, rot2, (-0.9, 2.5, 1.62)), (0.7, 1.0, 0.08), rot2, jitter=0.04)
    box("Furniture", V((6.45, 6.4, -5.2)), (0.25, 0.35, 3.4), jitter=0.02)
    for z in (-6.4, -4.0):
        cyl("Furniture", V((6.5, 6.4, z)), V((7.1, 6.6, z)), 0.1, sides=6)
    with paint(P["redwool"]):
        box("Props", V((6.85, 4.3, -6.4)), (0.4, 4.0, 1.5), jitter=0.12)
    rug(V((10.6, 0, 3.0)), 4.6, 3.6, P["wool"])


def outside():
    # lantern on a wrought bracket by the door
    box("Iron", V((4.2, 9.0, HZ + 0.06)), (0.5, 1.6, 0.1))                                    # back plate
    sweep("Iron", [V((4.2, 9.6, HZ + 0.1)), V((4.2, 9.6, HZ + 1.6)), V((4.2, 9.75, HZ + 1.85)), V((4.2, 10.0, HZ + 1.75))], 0.14, 0.14)
    sweep("Iron", [V((4.2, 8.4, HZ + 0.1))] + [V((4.2, 9.6 - 1.1 * math.cos(t), HZ + 0.1 + 1.1 * math.sin(t))) for t in (0.3, 0.6, 0.9, 1.2, 1.5)], 0.1, 0.1)
    cyl("Iron", V((4.2, 9.6, HZ + 1.3)), V((4.2, 8.95, HZ + 1.3)), 0.05, sides=4)               # hanger
    lp = V((4.2, 8.15, HZ + 1.3))
    for dx in (-0.35, 0.35):
        for dz in (-0.35, 0.35):
            cyl("Iron", lp + V((dx, -0.6, dz)), lp + V((dx, 0.6, dz)), 0.05, sides=4)
    cyl("Iron", lp + V((0, 0.6, 0)), lp + V((0, 1.1, 0)), 0.55, 0.12, sides=8)
    cyl("Iron", lp + V((0, -0.75, 0)), lp + V((0, -0.6, 0)), 0.5, sides=8)
    with paint(P["flame"]):
        cyl("Props", lp + V((0, -0.55, 0)), lp + V((0, 0.55, 0)), 0.3, sides=8)
    LIGHTS.append(dict(name="DoorLantern", kind="Point", p=lp, color=(255, 190, 120), brightness=1.2, range=18))
    # water butt at the back corner, log stack under the back eaves
    barrel(V((13.2, 0, -12.9)), 1.15, 3.3)
    with paint(P["bark"]):
        for row in range(5):
            n = 11 - (row % 2)
            for i in range(n):
                x = -10.6 + i * 0.68 + (0.34 if row % 2 else 0)
                y = 0.33 + row * 0.6
                cyl("Props", V((x, y, -11.7)), V((x, y, -13.2)), 0.32, 0.3, sides=7, caps=False)
    with paint(P["logend"]):
        for row in range(5):
            n = 11 - (row % 2)
            for i in range(n):
                x = -10.6 + i * 0.68 + (0.34 if row % 2 else 0)
                y = 0.33 + row * 0.6
                cyl("Props", V((x, y, -13.2)), V((x, y, -13.26)), 0.3, sides=7)
    box("Furniture", V((-7.25, 3.35, -12.45)), (7.8, 0.2, 1.7), jitter=0.03)               # plank over the logs


dresser()
table_and_benches()
armchair()
hearth_dressing()
rug(V((-8.6, 0, 0.2)), 4.0, 5.0)
kitchen_wall()
front_wall_inside()
bed_and_chest()
outside()
