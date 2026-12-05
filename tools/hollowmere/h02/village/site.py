"""Village-core site works (world studs; exec'd by scene.py with the kit, b = the SITE target, SITE = the site model).

The place between the buildings: the quay wall and river steps on the square, the well, the sewer hatch, Market Street's
gutter and stepped footway, the market stalls, the belvedere rail, the Town Hall mass (D02 placeholder) with the sewer
shaft at its steps, plot boundaries. Ground itself is never meshed here: grading and paint are data (site_data.py).
"""
TINT = {"Plaster": (214, 208, 196)}
g = b.ground
mp = lambda x, z: SITE.height(x, z)


def seg_wall(p0, p1, top, face_low=True, t=1.6, key="Stone", coping="Ashlar", seed=1):
    """a retaining wall from p0 to p1 (x, z) with its top at `top` (number or f(x, z)); the face toward the low side is
    coursed down to 1.2 below the low ground"""
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    L = (c - a).length
    u = (c - a).normalized()
    n = V((u.z, 0, -u.x))
    if face_low:   # orient n toward the lower ground
        mid = (a + c) / 2
        if g(mid.x + n.x * 3, mid.z + n.z * 3) > g(mid.x - n.x * 3, mid.z - n.z * 3):
            n = -n
            a, c = c, a
            u = -u
    w = W(a, u, n, L, t)
    nb = max(1, round(L / 5.0))
    for i in range(nb):
        s0, s1 = L * i / nb, L * (i + 1) / nb
        q0, q1 = wp(w, s0, 0), wp(w, s1, 0)
        tp = top if not callable(top) else max(top(q0.x, q0.z), top(q1.x, q1.z))
        lo = min(g(*_xz(wp(w, s0 + (s1 - s0) * k / 3, 0, t / 2 + 1.5))) for k in range(4)) - 1.2
        stone_face(key, w, t / 2, s0, s1, lo, tp - 0.4, seed=seed_of(seed, i), course=(0.8, 1.2))
        box(key + "_Core", wp(w, (s0 + s1) / 2, (lo + tp) / 2, -0.2), (s1 - s0, tp - lo, t - 0.4), wbasis(w))
        box(coping, wp(w, (s0 + s1) / 2, tp - 0.2, 0.15), (s1 - s0 + 0.04, 0.5, t + 0.5), wbasis(w), jitter=0.01, chamfer=0.08)
        B().collider(wp(w, (s0 + s1) / 2, (lo + tp) / 2, 0), (s1 - s0, tp - lo, t), wbasis(w))
    return w


# ---- the square: quay wall on the quay edge, river steps at the north end (Pip's market-day pitch)
SQ = SITE.square
qa, qb = SQ["quay_edge"]
up = SQ["level_upper"]
quay = seg_wall(qa, qb, lambda x, z: up - 0.012 * (x - 56) + 0.1, seed=201)
rs = V((38.0, 0, -180.5))
qd = quay["n"]
for k in range(5):   # steps down from the upper square to the quay, along the wall
    y = up - 0.5 * (k + 1)
    c = V((41.6 + qd.x * (1.4 + k * 1.3), 0, -181.0 + qd.z * (1.4 + k * 1.3)))
    box("Stone", (c.x, (y + g(c.x, c.z) - 1.0) / 2 + 0.25, c.z), (1.3, y - g(c.x, c.z) + 1.5, 5.0), frame(qd, YV), jitter=0.02, chamfer=0.06,
        seed=k)
    B().collider((c.x, y - 0.4, c.z), (1.3, 0.8, 5.0), frame(qd, YV))
b.socket("H.N03.marketday", (37.0, SQ["level_quay"], -180.0), "npc", n=(1, 0, 0))
b.socket("WATCH.002", (52.0, g(52.0, -200.0), -200.0), "quest")
for k in range(3):   # bollards on the quay
    x, z = 39.4 - k * 0.1, -186.0 - k * 9.0
    cyl("Stone", (x, g(x, z) - 0.6, z), (x, g(x, z) + 2.2, z), 0.7, 0.55, sides=10)

# ---- the well
wc = V((55.0, g(55.0, -194.0), -194.0))
n = 14
for i in range(n):
    a0 = TAU * i / n
    for row in range(3):
        aa = a0 + (0.5 * TAU / n if row % 2 else 0)
        box("Stone", wc + V((math.cos(aa) * 3.0, 0.5 + row * 1.0, math.sin(aa) * 3.0)), (1.45, 0.95, 1.0),
            Matrix.Rotation(-aa, 3, "Y") @ Matrix.Rotation(math.pi / 2, 3, "Y"), jitter=0.02, chamfer=0.08, seed=seed_of(i, row))
cyl("Ashlar", wc + V((0, 3.0, 0)), wc + V((0, 3.4, 0)), 3.6, 3.6, sides=n)
with paint(23):
    cyl("Props", wc + V((0, 2.0, 0)), wc + V((0, 2.9, 0)), 2.5, 2.5, sides=n)
for s in (-1, 1):
    beam("Oak", wc + V((s * 3.1, 3.2, 0)), wc + V((s * 3.1, 8.6, 0)), 0.6, 0.6)
cyl("Oak", wc + V((-3.4, 6.6, 0)), wc + V((3.4, 6.6, 0)), 0.45, sides=8)
beam("Oak", wc + V((3.5, 6.6, 0)), wc + V((4.4, 5.8, 0.0)), 0.25, 0.25)
beam("Fabric", wc + V((0.4, 6.4, 0)), wc + V((0.4, 4.4, 0)), 0.08, 0.08)
cyl("Boards", wc + V((0.4, 3.6, 0)), wc + V((0.4, 4.6, 0)), 0.6, 0.5, sides=10)
roof(wc.x - 3.8, wc.x + 3.8, wc.z - 2.4, wc.z + 2.4, wc.y + 8.6, pitch=40, axis="x", eave=0.6, verge=0.4, cover_kind="slate",
     gable=(None, None), seed=202, deckit=False)
B().collider(wc + V((0, 1.7, 0)), (7.2, 3.4, 7.2))
b.socket("well", tuple(wc + V((0, 0, 3.8))), "fixture", n=(0, 0, 1))

# ---- the sewer hatch in the square (break-in to U02)
hc = V((44.0, g(44.0, -205.0), -205.0))
box("Ashlar", hc + V((0, -0.1, 0)), (4.4, 0.5, 4.4), chamfer=0.08)
for k in range(7):
    box("Iron", hc + V((-1.5 + k * 0.5, 0.18, 0)), (0.18, 0.2, 3.2))
box("Iron", hc + V((0, 0.2, 0)), (3.4, 0.22, 0.3))
b.socket("U02.Hatch", tuple(hc), "underground_entry", lock="breach")
b.doors.append(dict(id="U02.Hatch", c=list(hc + V((0, -0.1, 0))), size=[4.4, 0.6, 4.4], n=[0.0, 1.0, 0.0], lock="breach"))

# ---- Market Street: a sett gutter down the crown, a stepped footway on its north side where it is steep
ms = [V((x, 0, z)) for x, z in next(s for s in SITE.plan["streets"] if s["id"] == "MarketStreet")["pts"]]
for p0, p1 in zip(ms, ms[1:]):
    L = (p1 - p0).length
    u = (p1 - p0).normalized()
    nrm = V((u.z, 0, -u.x))
    k = 0
    while k * 2.0 < L:
        q = p0 + u * (k * 2.0 + 1.0)
        box("Flag", (q.x, g(q.x, q.z) - 0.25, q.z), (2.04, 0.4, 1.1), frame(u, YV), jitter=0.02, seed=seed_of("gut", q.x))
        k += 1
    # footway: 2.4 wide on the north side, stepped every 3 studs
    k = 0
    while k * 3.0 < L - 1.0:
        q = p0 + u * (k * 3.0 + 1.5) + nrm * (-4.6)
        q2 = p0 + u * (k * 3.0 + 3.0) + nrm * (-4.6)
        y = max(g(q.x, q.z), g(q2.x, q2.z)) + 0.35
        box("Flag", (q.x, y - 0.6, q.z), (3.0, 1.2, 2.4), frame(u, YV), jitter=0.01, seed=seed_of("fw", k, q.x), chamfer=0.05)
        box("Ashlar", (q.x + nrm.x * 1.25, y - 0.5, q.z + nrm.z * 1.25), (3.02, 1.1, 0.35), frame(u, YV), chamfer=0.04)
        B().collider((q.x, y - 0.6, q.z), (3.0, 1.2, 2.4), frame(u, YV))
        k += 1


# ---- the market stalls (east of the Weighhouse, under its balcony), two rows either side of an aisle
def stall(c, yaw, cloth=(7, 9), seed=1, goods="produce"):
    m = Matrix.Rotation(yaw, 3, "Y")
    c = V(c)
    r = random.Random(seed)
    for sx in (-1, 1):
        for sz, h in ((1, 7.6), (-1, 6.6)):
            beam("Oak", c + m @ V((sx * 3.6, -0.4, sz * 2.2)), c + m @ V((sx * 3.6, h, sz * 2.2)), 0.45, 0.45)
    box("Boards", c + m @ V((0, 3.4, 1.6)), (7.8, 0.3, 2.4), m, jitter=0.02)
    box("Boards", c + m @ V((0, 1.7, 2.7)), (7.8, 3.4, 0.25), m, jitter=0.02)
    for i in range(5):
        with paint(cloth[i % 2]):
            box("Props", c + m @ V((-3.2 + i * 1.6, 7.25, 0.0)), (1.62, 0.08, 5.4), m @ Matrix.Rotation(0.18, 3, "X"), jitter=0.0)
    for i in range(4):   # baskets and goods on the counter
        q = c + m @ V((-2.8 + i * 1.8, 3.55, 1.6))
        with paint(22):
            cyl("Props", q, q + V((0, 0.7, 0)), 0.65, 0.75, sides=8)
        cells = {"produce": (39, 38, 46, 42), "cloth": (26, 20, 9, 14), "pots": (37, 22, 28, 12)}[goods]
        for k in range(3):
            with paint(cells[(i + k) % 4]):
                blob("Props", q + V((r.uniform(-0.3, 0.3), 0.85, r.uniform(-0.3, 0.3))), (0.32, 0.28, 0.32), seg=6, rings=3, seed=r.randrange(1 << 20))
    crate(c + m @ V((2.6, 0.0, -1.4)), yaw=yaw + 0.3)
    B().collider(c + m @ V((0, 1.8, 1.6)), (7.8, 3.6, 2.6), m)


for k, (x, z, yaw, cl, gd) in enumerate(((136.0, -201.0, math.pi / 2, (7, 9), "produce"), (136.0, -210.5, math.pi / 2, (26, 25), "cloth"),
                                       (136.0, -220.0, math.pi / 2, (14, 9), "pots"), (146.0, -205.5, -math.pi / 2, (20, 1), "produce"),
                                       (146.0, -215.0, -math.pi / 2, (2, 9), "pots"))):
    stall((x, mp(x, z), z), yaw, cloth=cl, seed=k, goods=gd)
b.socket("MarketStalls", (141.0, mp(141.0, -210.0), -210.0), "fixture")

# ---- the belvedere terrace (valley view) on the market's south-east lip
bp = [(140.0, -189.5), (147.0, -190.4), (153.0, -193.0)]
for p0, p1 in zip(bp, bp[1:]):
    balustrade((p0[0], mp(*p0) - 0.1, p0[1]), (p1[0], mp(*p1) - 0.1, p1[1]), h=3.2, key="Oak", spacing=1.2)
bench((146.0, mp(146.0, -192.0), -192.4), L=5.0, yaw=0.1)
b.socket("P.Belvedere", (146.0, mp(146.0, -192.0), -192.0), "vantage")

# ---- the Town Hall (D02): placement and mass only in this batch; the sewer shaft at its steps
TH = SITE.plot("P10")
cx, cz = TH["centre"]
fy = TH["floor_y"]
box("Plaster", (cx, fy + 11.0, cz), (TH["d"], 22.0, TH["w"]), jitter=0.0)
box("Stone_Core", (cx, fy - 1.5, cz), (TH["d"] + 1.0, 3.0 + 2.0, TH["w"] + 1.0))
roof(cx - TH["d"] / 2, cx + TH["d"] / 2, cz - TH["w"] / 2, cz + TH["w"] / 2, fy + 22.0, pitch=45, axis="z", eave=1.6, verge=1.6,
     cover_kind="slate", hip=(1.0, 1.0), seed=203, deckit=False)
for k in range(3):   # steps from the market to the hall door
    x = cx - TH["d"] / 2 - 1.0 - k * 1.3
    box("Ashlar", (x, fy - 0.45 - k * 0.6 - 0.6, cz), (1.4, 1.2 + 1.2, 10.0), jitter=0.01, chamfer=0.06)
sh = V((152.0, mp(152.0, -206.0), -206.0))
box("Ashlar", sh + V((0, -0.1, 0)), (4.0, 0.5, 4.0), chamfer=0.08)
for k in range(6):
    box("Iron", sh + V((-1.25 + k * 0.5, 0.18, 0)), (0.18, 0.2, 3.0))
b.socket("U02.Shaft.TownHall", tuple(sh), "underground_entry")
b.doors.append(dict(id="U02.Shaft.TownHall", c=list(sh + V((0, -0.1, 0))), size=[4.0, 0.6, 4.0], n=[0.0, 1.0, 0.0], lock="none"))
b.socket("H.G2 Town Hall Arch", (cx - TH["d"] / 2, fy, cz), "fixture")


# ---- plot boundaries: post-and-rail fences on the softer edges, a wall along the Oven Passage
def fence(p0, p1, h=3.6, spacing=4.0):
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    L = (c - a).length
    nn = max(1, round(L / spacing))
    for i in range(nn + 1):
        q = a.lerp(c, i / nn)
        beam("Oak", (q.x, g(q.x, q.z) - 0.8, q.z), (q.x, g(q.x, q.z) + h, q.z), 0.5, 0.5, seed=i)
    for i in range(nn):
        q0, q1 = a.lerp(c, i / nn), a.lerp(c, (i + 1) / nn)
        for hh in (h - 0.6, h - 2.0):
            beam("Oak", (q0.x, g(q0.x, q0.z) + hh, q0.z), (q1.x, g(q1.x, q1.z) + hh, q1.z), 0.3, 0.4, seed=i)


fence((66.0, -222.0), (66.0, -236.0))     # Thorn House / Granary yards to the Mill Lane side
fence((80.0, -233.0), (96.0, -233.0))
fence((100.0, -256.0), (116.0, -258.0))   # the bakery yard to the Back Lane
fence((117.0, -256.0), (133.0, -257.0))   # the Linen Loft yard (drying poles)
garden_wall((99.6, -236.0), (99.6, -252.0), h=4.4, t=1.1, seed=204)   # the Bakery yard wall on the Oven Passage


# ---- the back gardens behind Thorn House and the Granary, down to the Back Lane: beds, a washing line, the woodpile,
#      the hen house; the fences keep the lane out
def washing_line(p0, p1, cloths, seed=1):
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    ya, yc = g(a.x, a.z) + 6.2, g(c.x, c.z) + 6.2
    for q, y in ((a, ya), (c, yc)):
        beam("Oak", (q.x, y - 7.0, q.z), (q.x, y + 0.4, q.z), 0.4, 0.4)
    beam("Fabric", (a.x, ya, a.z), (c.x, yc, c.z), 0.06, 0.06, jitter=0.0)
    r = random.Random(seed)
    for i, cell in enumerate(cloths):
        f = (i + 0.7) / (len(cloths) + 0.4)
        q = a.lerp(c, f)
        y = ya + (yc - ya) * f - 0.15
        wd, ht = r.uniform(1.4, 2.4), r.uniform(1.6, 2.6)
        with paint(cell):
            box("Props", (q.x, y - ht / 2, q.z), (wd, ht, 0.06), frame(c - a, YV), jitter=0.0)


for x0, x1, z0, z1, sd in ((68.0, 79.0, -240.0, -231.5, 11), (82.0, 95.0, -244.0, -234.5, 12)):
    raised_bed(x0 + 1.0, x0 + 5.0, z0 + 1.5, z1 - 1.5, h=0.8, seed=sd, plants=(34, 35, 38, 46))
    raised_bed(x0 + 6.4, x1 - 1.0, z0 + 1.5, z0 + 4.4, h=0.8, seed=sd + 10, plants=(39, 33, 35, 47))
washing_line((70.0, -229.6), (79.0, -230.6), (9, 25, 26, 1, 19), seed=13)
for k in range(9):   # Thorn House's woodpile against the fence
    x, z = 67.2 + (k % 3) * 0.0, -233.0 - (k // 3) * 0.0
    cyl("Oak", (66.9, g(66.9, -233.0 - k * 0.55) + 0.5 + (k % 3) * 0.95, -233.0 - k * 0.55 + (k % 3) * 0.2),
        (68.9, g(66.9, -233.0 - k * 0.55) + 0.5 + (k % 3) * 0.95, -233.0 - k * 0.55 + (k % 3) * 0.2), 0.45, sides=7)
cyl("Oak", (70.6, g(70.6, -236.0), -236.0), (70.6, g(70.6, -236.0) + 1.6, -236.0), 0.9, sides=9)   # chopping block
hx, hz = 92.6, -238.6   # the hen house on legs, its ramp
hy = g(hx, hz)
for dx in (-1.3, 1.3):
    for dz in (-1.0, 1.0):
        beam("Oak", (hx + dx, hy - 0.4, hz + dz), (hx + dx, hy + 2.2, hz + dz), 0.3, 0.3)
box("Boards", (hx, hy + 3.4, hz), (3.2, 2.4, 2.6), jitter=0.02)
prism("Boards", [(-1.9, 0.0), (1.9, 0.0), (0.0, 1.3)], 3.0, V((hx, hy + 4.6, hz + 1.5)), Matrix.Rotation(math.pi, 3, "Y"))
beam("Boards", (hx - 1.6, hy + 2.4, hz + 1.3), (hx - 3.6, hy + 0.1, hz + 2.4), 0.8, 0.12, jitter=0.0)
b.socket("P13.HenHouse", (hx, hy, hz), "fixture")
fence((67.0, -241.0), (80.0, -241.0))
fence((80.0, -241.0), (80.0, -233.0))
fence((81.0, -245.5), (96.0, -245.5))

# ---- Market Street: the quest mark on the footway; the roof ladders in the Back Lane yards (north frontage), the
#      thieves' way up onto the roofs over Market Street (CONTENT_T1 traversal)
q = V((82.0, 0, -202.4))
b.socket("GDE.Quest.H.D01.2", (q.x, g(q.x, q.z), q.z), "quest")
for k, (bx, bz, top, tz) in enumerate(((72.0, -227.2, 37.0 + 21.0, -224.0), (86.0, -234.6, 37.5 + 16.0, -231.4))):
    ladder((bx, g(bx, bz) - 0.2, bz), (bx, top, tz), width=2.2)
    b.socket(f"MarketStreetRoofLadders.{k + 1}", (bx, g(bx, bz), bz), "traversal", n=(0, 0, 1))
