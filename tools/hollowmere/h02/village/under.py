"""Village-core underground (world studs; exec'd by scene.py with the kit, b = the UNDER target).

U01 Under-Market Cellar (GDE.Site.H.D01.6): brick-vaulted rooms under the market place, entered only by the restricted
newel stair in the Weighhouse core (its foot at world (123, 28.0, -208.1), leaving +z): entry vestibule, the descent,
the work room (bread-shaped stalactites), the branch chamber, storage, the retreat, and the exit through a bricked arch
to a newel stair down to the sewer.
U02 Sewers (core section): a brick barrel sewer on the plan line (floor 12, crown 18): from the hidden outfall on the
west bank, under the river, up past the square hatch, under Market Street and the market to the Town Hall shaft.
Three shafts (square hatch, Town Hall steps, U01 stair), six nooks (four SewerNooks, two SmugglersLockboxes), rat runs.
Terrain is carved where these run (data, applied in Studio); in Blender they are shown in section.
"""
TINT = {"Plaster_In": (222, 214, 198), "Brick": (132, 108, 98), "Flag": (180, 172, 160)}   # old, sooted brick below ground
U01_Y, U02_Y = 28.0, 12.0
b.air = []   # terrain air-carve volumes for Studio (centre, size, basis columns), walls included


def air(c, size, basis=None):
    m = basis or Matrix.Identity(3)
    b.air.append(dict(c=list(V(c)), size=list(size), basis=[list(m.col[i]) for i in range(3)]))


def _wall(p0, p1, y0, y1, inward, key="Brick", t=1.2, holes=(), face=True):
    """a wall from p0 to p1 (x, z) whose coursed face looks `inward` (a point on the room side)"""
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    L = (c - a).length
    u = (c - a).normalized()
    n = V((u.z, 0, -u.x))
    ins = V((inward[0], 0, inward[1]))
    if (ins - (a + c) / 2).dot(n) < 0:
        n = -n
    w = W(a - n * (t / 2), u, n, L, t)
    rects = wall_rects(L, y0, y1, holes)
    for r_ in rects:
        box(key + "_Core", wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, -0.2), (r_[1] - r_[0], r_[3] - r_[2], t - 0.4), wbasis(w))
    if face:
        if key == "Brick":
            panel("Brick", w, rects, d=t / 2 - 0.3, depth=0.6)
        else:
            stone_face(key, w, t / 2, 0, L, y0, y1, holes=[(h0, h1, v0, v1) for h0, h1, v0, v1 in holes], seed=seed_of(p0, p1),
                       course=(0.7, 1.1))
    for r_ in rects:
        B().collider(wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, 0), (r_[1] - r_[0], r_[3] - r_[2], t), wbasis(w))
    return w


def _vault(a, c, y_spring, half, key="Brick", n=10):
    """a barrel vault over the axis a -> c (x, z) of span 2 * half springing at y_spring (segment boxes, faces down)"""
    a, c = V((a[0], 0, a[1])), V((c[0], 0, c[1]))
    L = (c - a).length
    u = (c - a).normalized()
    s = V((u.z, 0, -u.x))
    mid = (a + c) / 2
    for i in range(n):
        t0, t1 = math.pi * i / n, math.pi * (i + 1) / n
        p0 = s * (-half * math.cos(t0)) + V((0, half * math.sin(t0), 0))
        p1 = s * (-half * math.cos(t1)) + V((0, half * math.sin(t1), 0))
        cm = mid + (p0 + p1) / 2 + V((0, y_spring, 0))
        along = (p1 - p0)
        nrm = along.cross(u).normalized()
        if nrm.y < 0 and abs(math.sin((t0 + t1) / 2)) > 0.2:
            nrm = -nrm
        box(key, cm + nrm * 0.3, (L, along.length + 0.04, 0.6), frame(u, along), jitter=0.0)   # courses run along the axis
    B().collider(mid + V((0, y_spring + half + 0.4, 0)), (2 * half + 1.0, 0.8, L), frame(s, YV))


def room(x0, x1, z0, z1, y, h, holes=None, key="Brick", axis="x", floor_key="Flag", seed=1):
    """a vaulted cellar room: walls to the spring, a barrel vault along `axis`, a flag floor. holes: {side: [(u0, u1, v0, v1)]}
    with sides n/s/e/w; u from the west (n/s walls) or from the north (e/w walls) end; v relative to the floor"""
    holes = holes or {}
    half = ((z1 - z0) if axis == "x" else (x1 - x0)) / 2
    spring = y + h - half
    ins = ((x0 + x1) / 2, (z0 + z1) / 2)
    hs = lambda side: [(u0, u1, y + v0, y + v1) for u0, u1, v0, v1 in holes.get(side, ())]
    _wall((x0, z0), (x1, z0), y - 1.0, spring if axis == "x" else y + h, ins, key, holes=hs("n"))
    _wall((x0, z1), (x1, z1), y - 1.0, spring if axis == "x" else y + h, ins, key, holes=hs("s"))
    _wall((x0, z0), (x0, z1), y - 1.0, spring if axis == "z" else y + h, ins, key, holes=hs("w"))
    _wall((x1, z0), (x1, z1), y - 1.0, spring if axis == "z" else y + h, ins, key, holes=hs("e"))
    if axis == "x":
        _vault((x0, (z0 + z1) / 2), (x1, (z0 + z1) / 2), spring, half, key)
    else:
        _vault(((x0 + x1) / 2, z0), ((x0 + x1) / 2, z1), spring, half, key)
    flags(x0, x1, z0, z1, y, key=floor_key, seed=seed)
    air(((x0 + x1) / 2, y + h / 2 - 0.2, (z0 + z1) / 2), (x1 - x0 + 2.4, h + 2.6, z1 - z0 + 2.4))
    box("Stone_Core", ((x0 + x1) / 2, y - 0.8, (z0 + z1) / 2), (x1 - x0 + 2.0, 1.2, z1 - z0 + 2.0))


def passage(p0, p1, y0, y1=None, width=5.0, h=7.0, key="Brick", seed=1, steps=0):
    """a vaulted passage from p0 to p1 (x, z); floor y0 -> y1 (steps when steps > 0)"""
    y1 = y0 if y1 is None else y1
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    u = (c - a).normalized()
    s = V((u.z, 0, -u.x))
    half = width / 2
    lo = min(y0, y1)
    for sg in (-1, 1):
        q0, q1 = a + s * sg * (half + 0.6), c + s * sg * (half + 0.6)
        _wall((q0.x, q0.z), (q1.x, q1.z), lo - 1.0, max(y0, y1) + h - half, ((a.x + c.x) / 2, (a.z + c.z) / 2), key)
    _vault((a.x, a.z), (c.x, c.z), max(y0, y1) + h - half, half + 0.0, key)
    L = (c - a).length
    m_ = (a + c) / 2
    air((m_.x, (lo + max(y0, y1) + h) / 2 - 0.2, m_.z), (width + 2.4, max(y0, y1) + h - lo + 2.6, L), frame(s, YV))
    if steps and y1 != y0:
        n = steps
        for i in range(n):
            f0, f1 = i / n, (i + 1) / n
            yy = y0 + (y1 - y0) * (i + 0.5) / n
            q = a.lerp(c, (f0 + f1) / 2)
            box("Stone_Stair", (q.x, yy - 0.6, q.z), (width, 1.2 + abs(y1 - y0) / n, L / n + 0.05), frame(s, YV), jitter=0.01, chamfer=0.05,
                seed=seed_of(seed, i))
            B().collider((q.x, yy - 0.4, q.z), (width, 0.8, L / n), frame(s, YV))
    else:
        m = (a + c) / 2
        box("Flag", (m.x, y0 - 0.25, m.z), (width + 0.2, 0.5, L + 0.2), frame(s, YV), jitter=0.0)
        B().collider((m.x, y0 - 0.4, m.z), (width, 0.8, L), frame(s, YV))


def bread_stalactites(x0, x1, z0, z1, y_top, n=12, seed=3):
    r = random.Random(seed)
    for i in range(n):
        x, z = r.uniform(x0 + 1.5, x1 - 1.5), r.uniform(z0 + 1.5, z1 - 1.5)
        L = r.uniform(1.0, 2.2)
        with paint((22, 29, 21)[i % 3]):   # crust browns
            blob("Props", (x, y_top - L * 0.6, z), (0.55, L * 0.6, 0.45), seg=7, rings=4, seed=r.randrange(1 << 20), rough=0.18)


# =========================================================================== U01: Under-Market Cellar
# entry vestibule at the foot of the Weighhouse newel (the newel's arch opens on its north wall at x 121.4..124.6)
Y = U01_Y
room(119.0, 127.0, -207.0, -199.0, Y, 9.0, holes={"n": [(2.4, 5.6, 0.0, 6.6)], "e": [(1.5, 6.5, 0.0, 7.6)]}, axis="z", seed=301)
b.socket("U01.Vestibule", (123.0, Y, -203.0), "room")
b.socket("GDE.Site.H.D01.6", (123.0, Y, -203.0), "site_anchor", n=(0, 0, 1))
b.socket("GDE.Site.H.D01.6.entry", (123.0, Y, -206.0), "site_entry", n=(0, 0, 1))
# the descent: a stepped passage east, down 2 studs to the lower rooms
Y2 = Y - 4.0   # the lower rooms: 11 studs of headroom for the third-person camera, 3+ studs of cover kept
passage((127.0, -203.0), (134.0, -203.0), Y, Y2, width=5.0, h=9.0, steps=6, seed=302)
# the work room: tables, crates, the bread-shaped stalactites (canon direction)
room(134.0, 146.0, -210.0, -197.0, Y2, 11.0, holes={"w": [(4.0, 9.0, 0.0, 9.0)], "n": [(3.5, 8.5, 0.0, 8.0)]}, axis="x", seed=303)
bread_stalactites(135.0, 145.0, -207.0, -200.0, Y2 + 10.8, n=11)
table((140.0, Y2, -203.5), L=6.0, Wd=3.0, h=3.4)
for k, (x, z) in enumerate(((144.4, -199.0), (144.6, -207.6), (135.8, -208.2))):
    crate((x, Y2, z), yaw=k * 0.7)
barrel((136.0, Y2, -199.0))
b.lights.append(dict(name="CellarLamp", kind="Point", p=[140.0, Y2 + 5.0, -203.5], brightness=0.6, range=16, color=(255, 190, 120)))
b.socket("GDE.Quest.H.D01.4", (140.0, Y2, -203.5), "quest")
b.socket("U01.Work", (140.0, Y2, -205.0), "room")
# the branch chamber (north), by a short passage
passage((140.0, -210.0), (140.0, -216.0), Y2, width=5.0, h=9.0, seed=304)
room(133.0, 147.0, -228.0, -216.0, Y2, 11.0, holes={"s": [(4.5, 9.5, 0.0, 8.0)], "w": [(3.5, 8.5, 0.0, 8.0)]}, axis="x", seed=305)
for k, (x, z) in enumerate(((135.6, -226.0), (144.6, -226.0))):
    place("SealedVault", lambda: (box("Brick", (0, 3.0, 0), (4.0, 6.0, 1.2)), box("Iron", (0, 2.6, 0.7), (2.4, 3.6, 0.2)),
                                  cyl("Iron", (0, 2.6, 0.8), (0, 2.6, 1.0), 0.5, sides=8)),
          (x, Y2, z), Matrix.Identity(3))
    b.socket(("GDE.Socket.H.D01.06", "GDE.Socket.H.D01.12")[k], (x, Y2, z + 1.4), "sealed vault")
# storage (west), by a passage under the Weighhouse's north end
passage((133.0, -222.0), (124.0, -222.0), Y2, width=5.0, h=9.0, seed=306)
room(112.0, 124.0, -228.0, -216.0, Y2, 11.0, holes={"e": [(3.5, 8.5, 0.0, 8.0)], "w": [(2.5, 7.0, 0.0, 7.6)]}, axis="x", seed=307)
for k in range(6):
    barrel((114.0 + (k % 3) * 2.4, Y2, -226.0 + (k // 3) * 2.4), yaw=k)
for k in range(4):
    crate((121.6, Y2 + (k // 2) * 2.2, -226.4 + (k % 2) * 2.6), yaw=k * 0.2)
place("SealedVault", lambda: (box("Brick", (0, 3.0, 0), (4.0, 6.0, 1.2)), box("Iron", (0, 2.6, 0.7), (2.4, 3.6, 0.2)),
                              cyl("Iron", (0, 2.6, 0.8), (0, 2.6, 1.0), 0.5, sides=8)),
      (118.0, Y2, -217.4), Matrix.Rotation(math.pi, 3, "Y"))
b.socket("GDE.Socket.H.D01.18", (118.0, Y2, -218.8), "sealed vault")
# the retreat (a hidden pocket): bedroll, candle, the last sealed vault; its west wall is the bricked arch
passage((112.0, -223.5), (108.0, -223.5), Y2, width=4.0, h=8.6, seed=308)
room(102.0, 108.0, -228.0, -219.0, Y2, 9.0, holes={"e": [(2.5, 6.5, 0.0, 7.6)], "s": [(1.6, 4.4, 0.0, 7.0)]}, axis="z", seed=309)
with paint(25):
    box("Props", (104.6, Y2 + 0.2, -225.0), (2.4, 0.4, 5.0))
place("SealedVault", lambda: (box("Brick", (0, 3.0, 0), (4.0, 6.0, 1.2)), box("Iron", (0, 2.6, 0.7), (2.4, 3.6, 0.2)),
                              cyl("Iron", (0, 2.6, 0.8), (0, 2.6, 1.0), 0.5, sides=8)),
      (106.6, Y2, -227.0), Matrix.Identity(3))
b.socket("GDE.Socket.H.D01.24", (106.6, Y2, -225.6), "sealed vault")
b.socket("U01.Retreat", (104.6, Y2, -223.0), "room")
# exit: the bricked arch (part-broken) on the retreat's south wall, then a newel stair down to the sewer
for k in range(9):   # the loose bricks of the broken blocking
    box("Brick", (103.0 + (k % 3) * 0.9 + 0.3, Y2 + 0.3 + (k // 3) * 0.3, -217.6 + (k % 2) * 0.5), (0.8, 0.3, 0.4), jitter=0.06, seed=k)
b.socket("U01.Exit.BrickedArch", (105.0, Y2, -219.0), "door", lock="breach")
NEW = V((105.0, 0, -214.2))
newel_stair(NEW, 3.0, U02_Y, Y2, 90.0, 630.0, ccw=False)
for side, (p0, p1) in {"w": ((101.8, -217.4), (101.8, -211.0)), "e": ((108.2, -217.4), (108.2, -211.0)),
                       "n": ((101.8, -217.4), (108.2, -217.4)), "s": ((101.8, -211.0), (108.2, -211.0))}.items():
    hl = [(1.6, 4.6, U02_Y, U02_Y + 5.8)] if side == "s" else ([(1.6, 4.6, Y2, Y2 + 5.6)] if side == "n" else [])
    _wall(p0, p1, U02_Y - 1.0, Y2 + 9.0, (105.0, -214.2), "Stone", holes=hl)
box("Stone_Core", (105.0, Y2 + 9.6, -214.2), (7.6, 1.2, 7.6))
flags(101.8, 108.2, -217.4, -211.0, U02_Y, seed=310)
air((105.0, (U02_Y - 1.0 + Y2 + 10.2) / 2, -214.2), (8.8, Y2 + 10.2 - U02_Y + 1.0, 8.8))
b.socket("U01.Exit.Stair", (105.0, Y2, -217.0), "underground_entry")

# =========================================================================== U02: the sewer (core section)
LINE = next(u for u in SITE.plan["underground"] if u["id"] == "U02")["line"]
HALF = 3.5
# nooks: six niches cut into the side walls (four SewerNooks, two SmugglersLockboxes), (segment, fraction, side, id, kind)
picks = [(1, 0.45, 1, "H.LegacySocket.130", "SewerNook"), (2, 0.6, -1, "H.LegacySocket.131", "SewerNook"),
         (3, 0.5, 1, "H.LegacySocket.132", "SewerNook"), (4, 0.35, -1, "H.LegacySocket.133", "SewerNook"),
         (6, 0.4, 1, "H.LegacySocket.134", "SmugglersLockbox"), (6, 0.75, -1, "H.LegacySocket.135", "SmugglersLockbox")]
NICHE_W, NICHE_D, NICHE_H = 3.0, 2.6, 2.5   # opening along the wall, depth behind the wall face, height over the walkway
for k, (p0, p1) in enumerate(zip(LINE, LINE[1:])):
    a, c = V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))
    u = (c - a).normalized()
    a2, c2 = a - u * (HALF if k > 0 else 0.0), c + u * (HALF if k < len(LINE) - 2 else 0.0)
    s = V((u.z, 0, -u.x))
    mid = (a2 + c2) / 2
    for sg in (-1, 1):
        q0, q1 = a2 + s * sg * (HALF + 0.6), c2 + s * sg * (HALF + 0.6)
        holes = []
        for si, f, nsg, _, _ in picks:
            if si == k and nsg == sg:
                uc = (a.lerp(c, f) - a2).dot(u)
                holes.append((uc - NICHE_W / 2, uc + NICHE_W / 2, U02_Y, U02_Y + NICHE_H))
        _wall((q0.x, q0.z), (q1.x, q1.z), U02_Y - 2.0, U02_Y + 2.5, (mid.x, mid.z), "Brick", holes=holes)
    _vault((a2.x, a2.z), (c2.x, c2.z), U02_Y + 2.5, HALF + 0.0, "Brick")
    air(((a2.x + c2.x) / 2, U02_Y + 2.2, (a2.z + c2.z) / 2), (2 * HALF + 2.6, 9.4, (c2 - a2).length), frame(s, YV))
    L = (c2 - a2).length
    for sg in (-1, 1):   # walkways either side of the channel
        q = mid + s * sg * 2.3
        box("Flag", (q.x, U02_Y - 0.3, q.z), (2.4, 0.6, L), frame(s, YV), jitter=0.0)
        B().collider((q.x, U02_Y - 0.4, q.z), (2.4, 0.8, L), frame(s, YV))
        box("Ashlar", (mid.x + s.x * sg * 1.05, U02_Y - 0.15, mid.z + s.z * sg * 1.05), (0.3, 0.3, L), frame(s, YV))
    box("Brick", (mid.x, U02_Y - 1.4, mid.z), (2.2, 0.4, L), frame(s, YV))
    box("Glass", (mid.x, U02_Y - 0.75, mid.z), (2.1, 0.08, L), frame(s, YV))      # the water in the channel
    with paint(23):
        box("Props", (mid.x, U02_Y - 0.82, mid.z), (2.1, 0.04, L), frame(s, YV))
u0 = (V((LINE[1][0], 0, LINE[1][1])) - V((LINE[0][0], 0, LINE[0][1]))).normalized()
s0 = V((u0.z, 0, -u0.x))
of = V((LINE[0][0], 0, LINE[0][1])) + u0 * 2.0 + s0 * 2.3   # on the walkway, two studs in from the grille
b.socket("H.LegacyGate.SewerOutfall", (of.x, U02_Y, of.z), "extraction", hidden=True)
og = W((LINE[0][0], 0, LINE[0][1] - HALF), (0, 0, 1), (-1, 0, 0), 2 * HALF, 0.3)
grille(og, 0.4, 2 * HALF - 0.4, U02_Y - 0.4, U02_Y + 5.4, spacing=0.7)
# shafts: the square hatch (44, -205) and the Town Hall steps (152, -206), ladders up to their grates
for hx, hz, top, sid in ((44.0, -205.0, SITE.height(44.0, -205.0), "U02.Shaft.Square"), (151.0, -206.0, SITE.height(151.0, -206.0), "U02.Shaft.TownHall.Ladder")):
    for side, (p0, p1) in {"w": ((hx - 2.0, hz - 2.0), (hx - 2.0, hz + 2.0)), "e": ((hx + 2.0, hz - 2.0), (hx + 2.0, hz + 2.0)),
                           "n": ((hx - 2.0, hz - 2.0), (hx + 2.0, hz - 2.0)), "s": ((hx - 2.0, hz + 2.0), (hx + 2.0, hz + 2.0))}.items():
        _wall(p0, p1, U02_Y + 5.6, top - 0.4, (hx, hz), "Stone")
    air((hx, (U02_Y + 5.0 + top + 0.6) / 2, hz), (4.6, top + 0.6 - U02_Y - 5.0, 4.6))
    for k in range(int((top - U02_Y) / 1.0)):
        beam("Iron", (hx - 0.8, U02_Y + 0.6 + k * 1.0, hz - 1.7), (hx + 0.8, U02_Y + 0.6 + k * 1.0, hz - 1.7), 0.12, 0.12)
    climb((hx, U02_Y, hz - 1.4), (hx, top + 0.5, hz - 1.4), 1.6)
    b.socket(sid, (hx, U02_Y, hz), "underground_entry")
# nooks: six niches in the side walls (four SewerNooks, two SmugglersLockboxes) and the rat runs
st = []
for p0, p1 in zip(LINE, LINE[1:]):
    st.append((V((p0[0], 0, p0[1])), V((p1[0], 0, p1[1]))))
for si, f, sg, sid, kind in picks:
    a, c = st[si]
    u = (c - a).normalized()
    s = V((u.z, 0, -u.x))
    o = s * sg                                  # out of the tunnel, into the niche
    m = a.lerp(c, f)
    face = HALF + 0.6                           # the wall face
    q = m + o * (face + NICHE_D / 2)            # the niche's floor centre
    fu = frame(o, YV)                           # x = into the niche, z = along the tunnel
    air((q.x, U02_Y + 1.6, q.z), (NICHE_D + 2.4, NICHE_H + 3.4, NICHE_W + 2.4), fu)
    box("Flag", (q.x, U02_Y - 0.3, q.z), (NICHE_D, 0.6, NICHE_W), fu)
    B().collider((q.x, U02_Y - 0.4, q.z), (NICHE_D, 0.8, NICHE_W), fu)
    bk = m + o * (face + NICHE_D + 0.4)        # back wall
    box("Brick", (bk.x, U02_Y + NICHE_H / 2 - 0.3, bk.z), (0.8, NICHE_H + 0.6, NICHE_W + 1.6), fu)
    B().collider((bk.x, U02_Y + NICHE_H / 2 - 0.3, bk.z), (0.8, NICHE_H + 0.6, NICHE_W + 1.6), fu)
    for e in (-1, 1):                           # cheeks
        ck = q + u * e * (NICHE_W / 2 + 0.4)
        box("Brick", (ck.x, U02_Y + NICHE_H / 2 - 0.3, ck.z), (NICHE_D, NICHE_H + 0.6, 0.8), fu)
        B().collider((ck.x, U02_Y + NICHE_H / 2 - 0.3, ck.z), (NICHE_D, NICHE_H + 0.6, 0.8), fu)
    hd = m + o * (face + NICHE_D / 2 - 0.3)    # brick head over the opening, flush with the wall face
    box("Brick", (hd.x, U02_Y + NICHE_H + 0.3, hd.z), (NICHE_D + 0.6, 0.6, NICHE_W + 1.6), fu)
    B().collider((hd.x, U02_Y + NICHE_H + 0.3, hd.z), (NICHE_D + 0.6, 0.6, NICHE_W + 1.6), fu)
    if kind == "SmugglersLockbox":
        place("Lockbox", lambda: (box("Furniture", (0, 0.9, 0), (2.2, 1.8, 1.5), jitter=0.02), box("Iron", (0, 1.85, 0), (2.3, 0.2, 1.6))),
              (q.x, U02_Y, q.z), frame(u, YV))
    else:
        crate((q.x, U02_Y, q.z), yaw=si * 0.07)
    b.socket(sid, (q.x, U02_Y, q.z), kind, n=tuple(-o))   # the container on the niche floor, opened from the walkway
for k in range(8):
    si = 1 + k % (len(st) - 1)
    a, c = st[si]
    q = a.lerp(c, 0.2 + 0.6 * ((k * 37) % 10) / 10)
    b.socket(f"U02.GiantRat.{k + 1}", (q.x, U02_Y, q.z), "enemy_spawn", enemy="GiantRat")
