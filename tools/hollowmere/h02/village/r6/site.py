"""r6 village-core site works (world studs; exec'd by scene.py --r6 with the kit + r6arch, b = the SITE target).

The place between the r6 buildings, built on the validated r6 grading (R6M.height) and on the r6 blockout's own
site boxes, whose colliders it keeps exactly: the market terrace's retaining wall and the Market Steps, the well on
the square, the four market stalls. Around them: the sewer hatch over the square shaft (r6 SHAFTS), the Town Hall
arch over the rise, lamp posts at the edges of the open spaces, and the yards and gardens (walls only on their
outer edges, gates where a street or a door meets them). Nothing stands inside a street or a building pad: every
free-standing prop is checked against the r6 zones first (free()).

Socket homes (A10 §3: the art must serve the content): the r6 blockout carried these SITE sockets over from v002 by
bounding-box interpolation, so they fell beside their features; the art re-homes them onto the feature (same ids):
U02.Hatch onto the hatch over the square shaft, well onto the well, U02.Shaft.Square (UNDER) at the ladder foot.
"""
import numpy as np
TINT = {"Plaster": (214, 208, 196)}
g = b.ground
STREETS = R6M.STREETS


def street_dist(x, z):
    """distance from (x, z) to the nearest street's edge (negative inside a street)"""
    best = 1e9
    for name, (pts, half, mat, kind) in STREETS.items():
        for (x0, z0, _), (x1, z1, _) in zip(pts, pts[1:]):
            dx, dz = x1 - x0, z1 - z0
            L2 = dx * dx + dz * dz
            t = max(0.0, min(1.0, ((x - x0) * dx + (z - z0) * dz) / L2))
            best = min(best, math.hypot(x - (x0 + dx * t), z - (z0 + dz * t)) - half)
    return best


def plot_dist(x, z):
    """distance from (x, z) to the nearest building's outer face (negative inside)"""
    best = 1e9
    for pid, p in list(R6M.PLOTS.items()) + [("OVEN", R6M.OVEN)]:
        F = R6M.Frame(p)
        d = np.array([x, 0.0, z]) - F.c
        u, v = float(d @ F.a), p["D"] / 2 - float(d @ F.f)
        du, dv = abs(u) - p["W"] / 2, abs(v - p["D"] / 2) - p["D"] / 2
        best = min(best, math.hypot(max(du, 0), max(dv, 0)) + min(max(du, dv), 0))
    return best


def free(x, z, r=1.5):
    return street_dist(x, z) >= r and plot_dist(x, z) >= r


PLACED = []   # every free-standing prop's footprint check, reported at the end


def at(x, z, r=1.5, what="prop"):
    ok = free(x, z, r)
    PLACED.append((what, round(x, 1), round(z, 1), ok))
    return ok


# ---------------------------------------------------------------- the market terrace: retaining wall + Market Steps
MK = R6M.OPEN["MarketPlace"]["level"]
WALL_Z, WALL_T_, WALL_BOT = -205.0, 2.0, 34.0


def retaining(x0, x1, seed):
    """the r6 retaining wall (2 thick on z -205, from 34) faced in coursed rubble toward the lower court, a coped
    parapet 3.5 over the market behind it; the collider covers the r6 box and the parapet"""
    w = W(V((x0, 0, WALL_Z)), V((1, 0, 0)), V((0, 0, 1)), x1 - x0, WALL_T_)
    nb = max(1, round((x1 - x0) / 6.0))
    for i in range(nb):
        s0, s1 = (x1 - x0) * i / nb, (x1 - x0) * (i + 1) / nb
        top = max(MK(x0 + s0, WALL_Z - 1), MK(x0 + s1, WALL_Z - 1)) + 3.5
        stone_face("Stone", w, WALL_T_ / 2, s0, s1, WALL_BOT, top - 0.5, seed=seed_of(seed, i), course=(0.9, 1.3))
        stone_face("Stone", dict(w, o=w["o"] + V((x1 - x0, 0, 0)), u=V((-1, 0, 0)), n=V((0, 0, -1))), WALL_T_ / 2,
                   (x1 - x0) - s1, (x1 - x0) - s0, MK(x0 + s0, WALL_Z - 1) - 0.4, top - 0.5, seed=seed_of(seed, i, 2),
                   course=(0.8, 1.1))
        box("Stone_Core", wp(w, (s0 + s1) / 2, (WALL_BOT + top) / 2, 0), (s1 - s0, top - WALL_BOT, WALL_T_ - 0.4), wbasis(w))
        box("Ashlar", wp(w, (s0 + s1) / 2, top - 0.25, 0), (s1 - s0 + 0.04, 0.5, WALL_T_ + 0.5), wbasis(w), jitter=0.01, chamfer=0.08)
        B().collider(wp(w, (s0 + s1) / 2, (WALL_BOT + top) / 2, 0), (s1 - s0, top - WALL_BOT, WALL_T_), wbasis(w))
    for s in range(1, int((x1 - x0) // 9) + 1):   # buttresses on the low face
        q = wp(w, s * (x1 - x0) / (int((x1 - x0) // 9) + 1), 0, WALL_T_ / 2 + 0.7)
        box("Stone", (q.x, (WALL_BOT + 44.0) / 2, q.z), (2.2, 44.0 - WALL_BOT, 1.4), taper=0.25, jitter=0.03, chamfer=0.1)


retaining(176.0, 224.0, 301)
retaining(240.0, 262.0, 302)
# the Market Steps: the r6 step boxes (10 risers of 1.06, 16 wide, treads 1.6) as ashlar flights between cheek walls
for i in range(10):
    y = 37.0 + (i + 1) * 1.06
    zc = -192.8 - i * 1.6
    B().collider((232.0, (36.0 + y) / 2, zc), (16.0, y - 36.0, 1.6))
    box("Ashlar", (232.0, y - 0.25, zc + 0.08), (16.0, 0.5, 1.76), jitter=0.01, chamfer=0.06, seed=seed_of("ms", i))
    box("Stone_Core", (232.0, (36.0 + y - 0.5) / 2, zc), (15.8, y - 0.5 - 36.0, 1.6))
for cx in (223.3, 240.7):   # cheek walls (the retaining wall's returns), stepped with the flight, 3 over the nosings
    for i in range(10):
        y = 37.0 + (i + 1) * 1.06
        zc = -192.8 - i * 1.6
        box("Stone", (cx, (36.0 + y + 3.0) / 2, zc), (1.4, y + 3.0 - 36.0, 1.62), jitter=0.02, chamfer=0.08, seed=seed_of(cx, i))
        box("Ashlar", (cx, y + 3.2, zc), (1.8, 0.4, 1.62), jitter=0.01, chamfer=0.06)
        B().collider((cx, (36.0 + y + 3.0) / 2, zc), (1.4, y + 3.0 - 36.0, 1.6))
b.socket("P.Belvedere", (247.4, MK(247.4, -207.0) + 0.1, -207.5), "vantage", n=(0, 0, 1))   # at the parapet, looking out

# ---------------------------------------------------------------- the square: the well and the hatch over the shaft
SQ = R6M.OPEN["VillageSquare"]["level"]
wc = V((60.0, g(60.0, -188.0), -188.0))
n_ = 14
for i in range(n_):
    a0 = TAU * i / n_
    for row in range(3):
        aa = a0 + (0.5 * TAU / n_ if row % 2 else 0)
        box("Stone", wc + V((math.cos(aa) * 2.6, 0.5 + row * 1.0, math.sin(aa) * 2.6)), (1.3, 0.95, 0.9),
            Matrix.Rotation(-aa, 3, "Y") @ Matrix.Rotation(math.pi / 2, 3, "Y"), jitter=0.02, chamfer=0.08, seed=seed_of(i, row))
cyl("Ashlar", wc + V((0, 3.0, 0)), wc + V((0, 3.4, 0)), 3.1, 3.1, sides=n_)
with paint(23):
    cyl("Props", wc + V((0, 2.0, 0)), wc + V((0, 2.9, 0)), 2.1, 2.1, sides=n_)
for s in (-1, 1):
    beam("Oak", wc + V((s * 2.7, 3.2, 0)), wc + V((s * 2.7, 8.6, 0)), 0.6, 0.6)
cyl("Oak", wc + V((-3.0, 6.6, 0)), wc + V((3.0, 6.6, 0)), 0.45, sides=8)
beam("Oak", wc + V((3.1, 6.6, 0)), wc + V((4.0, 5.8, 0.0)), 0.25, 0.25)
beam("Fabric", wc + V((0.4, 6.4, 0)), wc + V((0.4, 4.4, 0)), 0.08, 0.08)
cyl("Boards", wc + V((0.4, 3.6, 0)), wc + V((0.4, 4.6, 0)), 0.6, 0.5, sides=10)
roof(wc.x - 3.4, wc.x + 3.4, wc.z - 2.2, wc.z + 2.2, wc.y + 8.6, pitch=40, axis="x", eave=0.6, verge=0.4, cover_kind="slate",
     gable=(None, None), seed=202, deckit=False)
B().collider(wc + V((0, 1.5, 0)), (6.0, 3.0, 6.0))   # the r6 fixture box
b.socket("well", tuple(wc + V((0, 0, 3.8))), "fixture", n=(0, 0, 1))
# the hatch: the r6 kerb round the 10 x 10 shaft (80, -198) and an iron grate over it (a door: breached, it opens)
HX, HZ = 80.0, -198.0
HY = g(HX, HZ)
for (dx, dz, sx, sz) in ((0, -5.5, 12, 1), (0, 5.5, 12, 1), (-5.5, 0, 1, 10), (5.5, 0, 1, 10)):
    q = V((HX + dx, 35.6, HZ + dz))
    box("Ashlar", q, (sx, 1.2, sz), jitter=0.01, chamfer=0.1)
    B().collider(q, (sx, 1.2, sz))
for k in range(13):
    box("Iron", (HX - 4.5 + k * 0.75, 35.9, HZ), (0.22, 0.24, 10.0))
for k in range(3):
    box("Iron", (HX, 35.95, HZ - 3.3 + k * 3.3), (10.0, 0.3, 0.36))
cyl("Iron", (HX + 4.2, 36.1, HZ - 0.6), (HX + 4.2, 36.1, HZ + 0.6), 0.5, sides=10)   # the padlocked hasp
b.socket("U02.Hatch", (HX, 36.2, HZ), "underground_entry", lock="breach")
b.doors.append(dict(id="U02.Hatch", c=[HX, 35.9, HZ], size=[10.0, 0.6, 10.0], n=[0.0, 1.0, 0.0], lock="breach"))

# ---------------------------------------------------------------- the market stalls (the r6 boxes: 8 x 3.5 x 4, awning at 8.5)
def stall(x, z, face, cloth=(7, 9), seed=1, goods="produce"):
    """a counter stall whose counter fills the r6 box at (x, z), facing `face` (+1 = +x): posts, counter, striped
    awning, baskets of goods; the vendor stands behind"""
    y = g(x, z)
    m = Matrix.Rotation(face * math.pi / 2, 3, "Y")
    c = V((x, y, z)) - m @ V((0, 0, 1.6))   # the counter (local +z 1.6) on the box centre
    r = random.Random(seed)
    for sx in (-1, 1):
        for sz, h in ((1, 8.8), (-1, 7.8)):
            beam("Oak", c + m @ V((sx * 3.8, -0.4, sz * 2.4)), c + m @ V((sx * 3.8, h, sz * 2.4)), 0.45, 0.45)
    box("Boards", c + m @ V((0, 3.4, 1.6)), (8.0, 0.3, 2.6), m, jitter=0.02)
    box("Boards", c + m @ V((0, 1.7, 2.8)), (8.0, 3.4, 0.25), m, jitter=0.02)
    for i in range(6):
        with paint(cloth[i % 2]):
            box("Props", c + m @ V((-3.75 + i * 1.5, 8.5, 0.3)), (1.52, 0.08, 7.0), m @ Matrix.Rotation(0.16, 3, "X"), jitter=0.0)
    for i in range(4):
        q = c + m @ V((-2.8 + i * 1.8, 3.55, 1.6))
        with paint(22):
            cyl("Props", q, q + V((0, 0.7, 0)), 0.65, 0.75, sides=8)
        cells = {"produce": (39, 38, 46, 42), "cloth": (26, 20, 9, 14), "pots": (37, 22, 28, 12), "bread": (40, 29, 40, 24)}[goods]
        for k in range(3):
            with paint(cells[(i + k) % 4]):
                blob("Props", q + V((r.uniform(-0.3, 0.3), 0.85, r.uniform(-0.3, 0.3))), (0.32, 0.28, 0.32), seg=6, rings=3,
                     seed=r.randrange(1 << 20))
    crate(c + m @ V((2.6, 0.0, -1.6)), yaw=face * math.pi / 2 + 0.3)
    B().collider(V((x, y + 1.75, z)), (4.0, 3.5, 8.0))


for k, (x, z, face, cl, gd) in enumerate(((182.0, -246.0, 1, (7, 9), "produce"), (182.0, -230.0, 1, (26, 25), "cloth"),
                                         (256.0, -246.0, -1, (14, 9), "pots"), (256.0, -230.0, -1, (2, 9), "bread"))):
    stall(x, z, face, cloth=cl, seed=k, goods=gd)

# ---------------------------------------------------------------- the Town Hall arch over the rise (H.G2)
AX, AZ, AY = 262.0, -238.0, 49.0
aw = W(V((AX, 0, AZ - 12.6)), V((0, 0, 1)), V((1, 0, 0)), 25.2, 3.0)
arcade(aw, [1.3, 23.9], pw=2.6, spring=AY + 8.0 - 0.0, top=AY + 20.0, key="Ashlar", seed=303)
for u in (1.3, 23.9):
    box("Ashlar", wp(aw, u, (AY - 1.2 + AY + 8.0) / 2, 0), (2.8, 9.2, 3.2), wbasis(aw), chamfer=0.1)
    B().collider(wp(aw, u, (AY - 1.2 + AY + 20.0) / 2, 0), (2.6, 21.2, 3.0), wbasis(aw))
B().collider(wp(aw, 12.6, AY + 19.0, 0), (25.2, 2.0, 3.0), wbasis(aw))
prism("Ashlar", [(-13.2, 0.0), (13.2, 0.0), (0.0, 3.6)], 3.4, wp(aw, 12.6, AY + 20.6, 0), wbasis(aw))
lamp("SITE.Lamp.Arch", wp(aw, 12.6, AY + 13.6, 0), chain=2.4)   # the town's lantern hung from the crown (14 clear)
b.socket("H.G2 Town Hall Arch", (AX, AY, AZ - 0.6), "fixture")

# ---------------------------------------------------------------- lamp posts at the edges of the open spaces
def lamp_post(x, z, h=9.0, seed=1):
    if not free(x, z, 1.0):   # step out of a street or a pad to the nearest free ground (up to 8 studs)
        cands = [(x + dx, z + dz) for r_ in range(1, 9) for dx, dz in ((r_, 0), (-r_, 0), (0, r_), (0, -r_))]
        x, z = next(((cx, cz) for cx, cz in cands if free(cx, cz, 1.0)), (x, z))
    if not at(x, z, 1.0, "lamp"):
        return
    y = g(x, z)
    box("Stone", (x, y + 0.4, z), (1.6, 1.4, 1.6), chamfer=0.12)
    beam("Iron", (x, y + 0.8, z), (x, y + h, z), 0.4, 0.4)
    beam("Iron", (x, y + h - 0.4, z), (x + 1.6, y + h - 0.4, z), 0.22, 0.22)
    beam("Iron", (x, y + h - 2.2, z), (x + 1.4, y + h - 0.5, z), 0.14, 0.14)
    lamp(f"SITE.Lamp.{seed}", (x + 1.6, y + h - 3.2, z), chain=0.6)
    B().collider((x, y + h / 2, z), (1.0, h, 1.0))


for i, (x, z) in enumerate(((46.0, -170.0), (110.0, -232.0), (112.0, -170.0), (44.0, -228.0),        # the square
                            (178.0, -268.0), (260.0, -268.0), (178.0, -210.0), (260.0, -212.0),      # the market
                            (190.0, -186.0), (258.0, -186.0),                                        # the lower court
                            (128.0, -218.0), (162.0, -228.0))):                                      # Market Street
    lamp_post(x, z, seed=i)

# ---------------------------------------------------------------- yards and gardens
def yard_wall(p0, p1, gates=(), h=4.4, seed=1, key="Stone"):
    garden_wall(p0, p1, h=h, t=1.2, gates=gates, seed=seed, key=key)


def fence(p0, p1, h=3.6, spacing=4.0, gates=()):
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    L = (c - a).length
    u = (c - a).normalized()
    nn = max(1, round(L / spacing))
    open_ = lambda s0, s1: any(g0 < s1 and g1 > s0 for g0, g1 in gates)
    for i in range(nn + 1):
        s = L * i / nn
        if open_(s - 0.3, s + 0.3):
            continue
        q = a + u * s
        beam("Oak", (q.x, g(q.x, q.z) - 0.8, q.z), (q.x, g(q.x, q.z) + h, q.z), 0.5, 0.5, seed=i)
    for i in range(nn):
        s0, s1 = L * i / nn, L * (i + 1) / nn
        if open_(s0, s1):
            continue
        q0, q1 = a + u * s0, a + u * s1
        for hh in (h - 0.6, h - 2.0):
            beam("Oak", (q0.x, g(q0.x, q0.z) + hh, q0.z), (q1.x, g(q1.x, q1.z) + hh, q1.z), 0.3, 0.4, seed=i)
        mid = (q0 + q1) / 2
        B().collider((mid.x, g(mid.x, mid.z) + h / 2, mid.z), ((q1 - q0).length, h, 0.5), frame(q1 - q0, YV))


def washing_line(p0, p1, cloths, seed=1, hgt=7.2):
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    ya, yc = g(a.x, a.z) + hgt, g(c.x, c.z) + hgt
    for q, y in ((a, ya), (c, yc)):
        beam("Oak", (q.x, y - hgt - 0.8, q.z), (q.x, y + 0.4, q.z), 0.4, 0.4)
        B().collider((q.x, y - hgt / 2, q.z), (0.6, hgt, 0.6))
    beam("Fabric", (a.x, ya, a.z), (c.x, yc, c.z), 0.06, 0.06, jitter=0.0)
    r = random.Random(seed)
    for i, cell in enumerate(cloths):
        f = (i + 0.7) / (len(cloths) + 0.4)
        q = a.lerp(c, f)
        y = ya + (yc - ya) * f - 0.15
        wd, ht = r.uniform(1.6, 2.6), r.uniform(1.8, 2.6)   # hems stay above 4.4: walked under
        with paint(cell):
            box("Props", (q.x, y - ht / 2, q.z), (wd, ht, 0.06), frame(c - a, YV), jitter=0.0)


def woodpile(x, z, yaw=0.0, n=9):
    m = Matrix.Rotation(yaw, 3, "Y")
    y = g(x, z)
    for k in range(n):
        o = m @ V((0.0, 0.5 + (k % 3) * 0.95, -k // 3 * 0.95 + (k % 3) * 0.2))
        cyl("Oak", V((x, y, z)) + o - m @ V((1.0, 0, 0)), V((x, y, z)) + o + m @ V((1.0, 0, 0)), 0.45, sides=7)
    B().collider(V((x, y + 1.5, z)) + m @ V((0, 0, -0.9)), (2.4, 3.0, 3.4), m)


# the Bakery yard: rubble walls on the Oven Passage (gate) and to the west; the oven house closes the south
yard_wall((203.6, -316.0), (203.6, -332.0), gates=((6.0, 12.0),), seed=311)
yard_wall((172.4, -316.0), (172.4, -332.0), seed=312)
# the Linen Loft yard: a wall on the passage (gate), fences east and south (gate to the Back Lane); waxed-cloth lines
yard_wall((212.4, -312.0), (212.4, -353.0), gates=((14.0, 20.0),), seed=313)
fence((240.0, -312.0), (240.0, -353.0))
fence((212.4, -353.0), (240.0, -353.0), gates=((10.0, 18.0),))
for i, zz in enumerate((-322.0, -330.0, -338.0)):
    washing_line((216.0, zz), (236.0, zz - 1.0), [(2, 9, 34, 26, 15, 1)[(i + k) % 6] for k in range(5)], seed=320 + i)
# the Apothecary's herb court: rubble walls, raised beds above flood height, the drying shelter on the east wall
yard_wall((272.0, -275.4), (294.6, -275.4), seed=314)
yard_wall((294.6, -275.4), (294.6, -300.6), seed=315)
yard_wall((294.6, -300.6), (272.0, -300.6), gates=((8.0, 14.0),), seed=316)
for i, (x0, x1, z0, z1) in enumerate(((274.0, 283.0, -280.0, -276.6), (274.0, 283.0, -299.4, -296.0), (285.0, 288.0, -284.0, -292.0))):
    raised_bed(x0, x1, z0, z1, h=1.4, seed=330 + i, plants=(33, 42, 39, 8, 46))
SX = 291.0
for zz in (-280.0, -290.0):
    beam("Oak", (SX, g(SX, zz) - 0.6, zz), (SX, g(SX, zz) + 8.4, zz), 0.5, 0.5)
roof(SX - 0.2, 294.0, -294.0, -278.0, g(SX, -286.0) + 8.4, pitch=30, axis="z", eave=0.6, verge=0.6, cover_kind="thatch",
     hip=(0.0, 0.0), gable=(None, None), seed=317, deckit=False)
for i, zz in enumerate(range(-292, -278, 2)):
    hanging((292.6, g(292.6, zz) + 8.0, zz + 0.5), "herbs", seed=340 + i)
# the Mayor's walled garden behind the house: walls on three sides (a gate to the north), beds, the gravel walk, a pear
yard_wall((63.4, -123.6), (63.4, -105.4), seed=318)
yard_wall((63.4, -105.4), (100.6, -105.4), gates=((16.0, 22.0),), seed=319)
yard_wall((100.6, -105.4), (100.6, -123.6), seed=321)
for i, (x0, x1) in enumerate(((66.0, 78.0), (86.0, 98.0))):
    raised_bed(x0, x1, -110.0, -107.0, h=1.2, seed=350 + i, plants=(35, 46, 32, 47, 38))
for k in range(8):   # the garden walk: worn flags along the axis from the gate
    zz = -107.0 - k * 2.1
    box("Flag", (82.0 + (0.3 if k % 2 else -0.2), g(82.0, zz) + 0.06, zz), (3.4, 0.2, 1.8), jitter=0.04, seed=seed_of("gw", k))
if at(72.0, -116.0, 2.0, "pear"):
    ty = g(72.0, -116.0)
    cyl("Oak", (72.0, ty - 0.4, -116.0), (72.0, ty + 6.4, -116.0), 0.7, 0.45, sides=8, wobble=0.15)
    with paint(46):
        blob("Props", (72.0, ty + 9.0, -116.0), (4.2, 3.4, 4.2), seg=10, rings=6, seed=355)
    B().collider((72.0, ty + 3.0, -116.0), (1.4, 6.0, 1.4))
bench((92.0, g(92.0, -118.0), -118.0), L=5.0, yaw=math.pi / 2)
# the Jeweler's sunken back court: flags, a drain grate, the barred slit (P05) looking onto it
with quiet():
    flags(192.0, 216.0, -149.6, -139.0, 31.55, seed=360)
box("Iron", (204.0, 31.62, -144.0), (1.6, 0.1, 1.6))
for i, (x, z) in enumerate(((193.0, -141.0), (194.6, -141.4))):
    crate((x, 31.5, z), yaw=0.4 * i)
# the Smithy's forge yard (west of the bay): the quench trough, the shoeing post, the bar rack, a cart wheel
fy_ = lambda x, z: g(x, z)
for (x, z, what) in ((104.0, -244.0, "trough"), (106.0, -236.0, "post"), (104.0, -252.0, "rack"), (108.0, -256.0, "wheel")):
    if not at(x, z, 1.5, "forge yard " + what):
        continue
    y = fy_(x, z)
    if what == "trough":
        box("Stone", (x, y + 1.0, z), (2.4, 2.0, 5.0), jitter=0.03, chamfer=0.1)
        with paint(23):
            box("Props", (x, y + 1.85, z), (1.8, 0.1, 4.4))
        B().collider((x, y + 1.0, z), (2.4, 2.0, 5.0))
    elif what == "post":
        beam("Oak", (x, y - 0.6, z), (x, y + 5.0, z), 0.7, 0.7)
        cyl("Iron", (x - 0.4, y + 4.0, z), (x + 0.4, y + 4.0, z), 0.4, sides=8)
        B().collider((x, y + 2.5, z), (0.8, 5.0, 0.8))
    elif what == "rack":
        for dz in (-1.6, 1.6):
            beam("Oak", (x, y - 0.4, z + dz), (x, y + 4.2, z + dz), 0.5, 0.5)
        beam("Oak", (x, y + 4.0, z - 1.8), (x, y + 4.0, z + 1.8), 0.4, 0.5)
        for k in range(7):
            beam("Iron", (x - 0.4 + (k % 2) * 0.3, y + 0.2, z - 1.2 + k * 0.4), (x + 0.2, y + 4.4, z - 1.2 + k * 0.4), 0.14, 0.14)
        B().collider((x, y + 2.1, z), (1.2, 4.2, 4.0))
    else:
        cyl("Oak", (x - 0.25, y + 2.2, z), (x + 0.25, y + 2.2, z), 2.2, sides=16)
        cyl("Iron", (x - 0.3, y + 2.2, z), (x + 0.3, y + 2.2, z), 0.5, sides=8)
# Thorn House's kitchen yard behind (P11): the rain butt under the downpipe, the wash bench, the woodpile
for (x, z, what) in ((124.0, -158.0, "butt"), (132.0, -158.6, "bench"), (138.0, -160.0, "wood")):
    if not at(x, z, 1.5, "kitchen yard " + what):
        continue
    if what == "butt":
        place("Barrel", _barrel, (x, g(x, z), z), Matrix.Identity(3))
        B().collider((x, g(x, z) + 1.5, z), (2.2, 3.0, 2.2))
    elif what == "bench":
        bench((x, g(x, z), z), L=4.0, yaw=0.0)
        with paint(23):
            cyl("Props", (x - 1.0, g(x, z) + 1.9, z), (x - 1.0, g(x, z) + 2.5, z), 0.7, 0.6, sides=10)
    else:
        woodpile(x, z, yaw=0.2)
# the hen house (P13.HenHouse) where its socket stands, if the ground there is free
hx, hz = 160.4, -272.8
if at(hx, hz, 2.0, "hen house"):
    hy = g(hx, hz)
    for dx in (-1.3, 1.3):
        for dz in (-1.0, 1.0):
            beam("Oak", (hx + dx, hy - 0.4, hz + dz), (hx + dx, hy + 2.2, hz + dz), 0.3, 0.3)
    box("Boards", (hx, hy + 3.4, hz), (3.2, 2.4, 2.6), jitter=0.02)
    prism("Boards", [(-1.9, 0.0), (1.9, 0.0), (0.0, 1.3)], 3.0, V((hx, hy + 4.6, hz + 1.5)), Matrix.Rotation(math.pi, 3, "Y"))
    beam("Boards", (hx - 1.6, hy + 2.4, hz + 1.3), (hx - 3.6, hy + 0.1, hz + 2.4), 0.8, 0.12, jitter=0.0)
    B().collider((hx, hy + 2.3, hz), (3.2, 4.6, 2.6))
# market-day clutter at the stall ends and by the shop fronts (free ground only)
for i, (x, z) in enumerate(((186.4, -254.0), (186.0, -222.0), (252.0, -254.0), (252.4, -222.0), (114.0, -196.0))):
    if at(x, z, 0.8, "crates"):
        crate((x, g(x, z), z), yaw=0.5 * i)
        if i % 2 == 0:
            crate((x + 0.2, g(x, z) + 2.0, z + 0.1), yaw=0.5 * i + 0.4)
        B().collider((x, g(x, z) + 1.0 * (1 + (i % 2 == 0)), z), (2.2, 2.0 * (1 + (i % 2 == 0)), 2.2))
print("SITE_PLACED", [p for p in PLACED if not p[3]], "of", len(PLACED))
