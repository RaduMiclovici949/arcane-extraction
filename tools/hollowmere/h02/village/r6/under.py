"""r6 village-core underground (world studs; exec'd by scene.py --r6 with the kit + r6arch, b = the UNDER target).

Built on the r6 blockout's validated volumes (R6M.SEWER, SHAFTS, U01_ROOMS, the corridors between them, the U01 -> U02
dog-leg, the outfall): every r6 air box keeps its full size. The art stands outside it: brick walls with their inner
face on the box faces, flagged and paved floors on the r6 floor boxes (same colliders), and a segmental brick vault
that springs from the box's ceiling and rises above it; that rise is carved as extra air (b.air, applied in Studio
after the r6 carve), so clearances only grow. Each vault's rise is limited so 3 studs of ground stay over its crown;
where the ground is too close the ceiling is a flat flagged slab on oak beams set into a shallow carve instead.

U01 Under-Market Cellar: the vestibule under the Weighhouse's restricted flight, the work room (the bread-shaped
stalactites of v002), the branch chamber and its sealed vaults, storage, the retreat with the bricked arch to the
exit stair down to the sewer. U02 sewer: brick walls and vault, paved walkways either side of the channel, the square
hatch shaft and the Town Hall shaft with their ladders, the exit door to U01, and the outfall chamber, its stair and
the ladder shaft up into the meadow.
"""
import numpy as np
TINT = {"Plaster_In": (222, 214, 198), "Brick": (132, 108, 98), "Flag": (180, 172, 160)}   # old, sooted brick below ground
b.air = []
H = R6M.height
SEWER, SW_, SH_ = R6M.SEWER, R6M.SEWER_W, R6M.SEWER_H
COVER = 3.0
REPORT = []


def air(c, size, basis=None):
    m = basis or Matrix.Identity(3)
    b.air.append(dict(c=list(V(c)), size=list(size), basis=[list(m.col[i]) for i in range(3)]))


def wall_run(p0, p1, y0, y1, inward, key="Brick", t=1.2, holes=(), course=True):
    """a wall whose inner face lies on the line p0 -> p1 (x, z), standing outside it (away from `inward`); holes are
    (u0, u1, v0, v1) along the line from p0, v absolute; colliders on every solid piece"""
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
        B().collider(wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2, 0), (r_[1] - r_[0], r_[3] - r_[2], t), wbasis(w))
    if course:
        panel(key, w, rects, d=t / 2 - 0.3, depth=0.6)
    for h0, h1, v0, v1 in holes:   # a brick arch ring over every opening, dressed jambs
        if v1 - v0 > 4.0 and 2.0 < h1 - h0 <= 12.0:
            uc, half = (h0 + h1) / 2, (h1 - h0) / 2
            for k in range(9):
                t0, t1 = math.pi * k / 9, math.pi * (k + 1) / 9
                ri, ro = half * 0.98, half * 0.98 + 1.0
                pts = [(uc - ri * math.cos(t0), v1 + 0.2 + 0.35 * ri * math.sin(t0)), (uc - ri * math.cos(t1), v1 + 0.2 + 0.35 * ri * math.sin(t1)),
                       (uc - ro * math.cos(t1), v1 + 0.2 + 0.35 * ro * math.sin(t1)), (uc - ro * math.cos(t0), v1 + 0.2 + 0.35 * ro * math.sin(t0))]
                prism("Ashlar", pts, t + 0.1, wp(w, 0, 0, 0), wbasis(w), seed=seed_of(p0, k))
            for uu in (h0 - 0.45, h1 + 0.45):
                box("Ashlar", wp(w, uu, (v0 + v1) / 2, 0), (0.9, v1 - v0, t + 0.15), wbasis(w), chamfer=0.08)
    return w


def ground_at(x, z):
    """the lowest solid level over (x, z): the graded ground, or under a building its carved floor void"""
    g = float(H(x, z))
    for pid in list(R6M.PLOTS) + ["OVEN"]:
        p = R6M.OVEN if pid == "OVEN" else R6M.PLOTS[pid]
        F = R6M.Frame(p)
        d = np.array([x, 0.0, z]) - F.c
        u, v = float(d @ F.a), p["D"] / 2 - float(d @ F.f)
        if abs(u) < p["W"] / 2 + 1.0 and -1.0 < v < p["D"] + 1.0:
            y = p["fy"] - 1.6
            uc = R6M.plan_of(pid).get("undercroft")
            if uc and uc["rect"][0] - 1 <= u <= uc["rect"][1] + 1 and uc["rect"][2] - 1 <= v <= uc["rect"][3] + 1:
                y = p["fy"] - R6M.SLAB - uc["depth"] - 1.6
            g = min(g, y)
    return g


# the U01 cellar's footprint (rooms + walls, corridors, the exit well): a sewer vault under it stays a flat slab
_U = R6M.U01_ROOMS
FOOT_R = [(x - sx / 2 - 1.6, x + sx / 2 + 1.6, z - sz / 2 - 1.6, z + sz / 2 + 1.6) for (x, z), (sx, sz), _h in _U.values()]
FOOT_S = [(_U[a_][0], _U[c_][0]) for a_, c_ in (("vestibule", "work"), ("work", "branch"), ("work", "storage"),
                                                ("branch", "retreat"), ("storage", "retreat"))]


def under_u01(x, z):
    if any(x0 <= x <= x1 and z0 <= z <= z1 for x0, x1, z0, z1 in FOOT_R):
        return True
    for (ax, az), (cx, cz) in FOOT_S:
        dx, dz = cx - ax, cz - az
        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
        if math.hypot(x - ax - dx * t, z - az - dz * t) < 6.6:
            return True
    return R6M.EXIT_X - 1.6 <= x <= R6M.EXIT_X + 13.6 and z <= R6M.sewer_at(R6M.EXIT_X + 3)[0] - SW_ / 2 + 1.0


def cover_rise(pts, y_spring, want, sewer=False):
    """the vault rise that keeps COVER studs of ground over the crown at every sample point (0 = no room); -1 = no
    room even for a flat carve (the U01 cellar floor lies right over this sewer bay)"""
    if sewer and any(under_u01(x, z) for x, z in pts):
        return -1.0
    room = min(ground_at(x, z) for x, z in pts) - COVER - 0.8 - y_spring
    return max(0.0, min(want, room))


def ceiling(a, c, y_spring, half, want=4.0, key="Brick", ribs=10.0, samples=None, sewer=False):
    """over the axis a -> c (x, z) of span 2 * half: a segmental vault rising up to `want` above y_spring (transverse
    ashlar ribs every `ribs`), or a flat flagged slab on oak beams where the ground is too close; carves its own air"""
    a, c = V((a[0], 0, a[1])), V((c[0], 0, c[1]))
    L = (c - a).length
    u = (c - a).normalized()
    s = V((u.z, 0, -u.x))
    mid = (a + c) / 2
    pts = samples or [((a + (c - a) * f + s * g_).x, (a + (c - a) * f + s * g_).z) for f in (0, 0.5, 1) for g_ in (-half, 0, half)]
    rise = cover_rise(pts, y_spring, want, sewer)
    REPORT.append((round(mid.x), round(mid.z), round(rise, 1)))
    fm = frame(s, YV)
    if rise < 0:   # a thin brick slab on the r6 box top, no carve (the cellar floor above)
        box(key, mid + V((0, y_spring + 0.3, 0)), (2 * half + 2.8, 0.6, L + 0.04), fm, jitter=0.0)
        return 0.0
    if rise >= 1.2:
        R = (half * half + rise * rise) / (2 * rise)
        yc = y_spring + rise - R
        th = math.asin(min(1.0, half / R))
        n = 10
        for i in range(n):
            t0, t1 = -th + 2 * th * i / n, -th + 2 * th * (i + 1) / n
            p0 = s * (R * math.sin(t0)) + V((0, yc + R * math.cos(t0), 0))
            p1 = s * (R * math.sin(t1)) + V((0, yc + R * math.cos(t1), 0))
            along = p1 - p0
            out = (p0 + p1) / 2 - V((0, yc, 0))
            out = (out - u * out.dot(u)).normalized()
            box(key, mid + (p0 + p1) / 2 + out * 0.3, (L, along.length + 0.04, 0.6), frame(u, along), jitter=0.0)
        nr = max(1, int(L // ribs))
        for k in range(nr + 1):   # transverse ribs, set into the vault (their soffit 0.3 below it)
            q = a + u * (L * k / nr if nr else 0)
            for i in range(n):
                t0, t1 = -th + 2 * th * i / n, -th + 2 * th * (i + 1) / n
                p0 = s * (R * math.sin(t0)) + V((0, yc + R * math.cos(t0), 0))
                p1 = s * (R * math.sin(t1)) + V((0, yc + R * math.cos(t1), 0))
                along = p1 - p0
                out = ((p0 + p1) / 2 - V((0, yc, 0))).normalized()
                box("Ashlar", q + (p0 + p1) / 2 + out * 0.15, (1.0, along.length + 0.06, 0.9), frame(u, along), chamfer=0.05)
        air((mid.x, y_spring + (rise + 1.4) / 2, mid.z), (2 * half, rise + 1.4, L), fm)
        return rise
    # flat: oak beams across every 4, flags over them (a 1.2 carve)
    nb = max(1, int(L // 4.0))
    for k in range(nb + 1):
        q = a + u * (L * k / nb)
        beam("Oak", q - s * half + V((0, y_spring + 0.4, 0)), q + s * half + V((0, y_spring + 0.4, 0)), 0.8, 0.8)
    box("Flag", mid + V((0, y_spring + 1.0, 0)), (2 * half + 0.4, 0.4, L + 0.4), fm, jitter=0.0)
    air((mid.x, y_spring + 0.7, mid.z), (2 * half, 1.4, L), fm)
    return 0.0


def floor_box(c, size, basis=None, key="Flag", seed=1):
    """the r6 floor box (top at c.y + size.y / 2): its collider exactly, a flag or brick paving on top"""
    m = basis or Matrix.Identity(3)
    B().collider(c, size, m)
    box(key, V(c) + V((0, size[1] / 2 - 0.2, 0)), (size[0], 0.4, size[2]), m, jitter=0.0)


# =========================================================================== U02: the sewer
SHAFT_XZ = [(x, z) for (x, z, _) in R6M.SHAFTS]
zx, _ = R6M.sewer_at(R6M.EXIT_X + 3)
for i in range(len(SEWER) - 1):
    (x0, z0, y0), (x1, z1, y1) = SEWER[i], SEWER[i + 1]
    a2, c2 = np.array([x0, z0], float), np.array([x1, z1], float)
    L = float(np.linalg.norm(c2 - a2))
    dirh = (c2 - a2) / L
    nb = max(1, int(round(L / 6.0)))
    for k in range(nb):   # 6-stud bays, each level (the fall is 2 in 30: half a stud a bay at most)
        f0, f1 = k / nb, (k + 1) / nb
        p0, p1 = a2 + (c2 - a2) * f0, a2 + (c2 - a2) * f1
        ym = y0 + (y1 - y0) * (f0 + f1) / 2
        ylo, yhi = min(y0 + (y1 - y0) * f0, y0 + (y1 - y0) * f1), max(y0 + (y1 - y0) * f0, y0 + (y1 - y0) * f1)
        side = np.array([dirh[1], -dirh[0]])   # +side = the travel direction's left... resolved per wall below
        mid = (p0 + p1) / 2
        u = V((dirh[0], 0, dirh[1]))
        s = V((-dirh[1], 0, dirh[0]))
        for sg in (-1, 1):
            q0, q1 = p0 + np.array([s.x, s.z]) * sg * SW_ / 2, p1 + np.array([s.x, s.z]) * sg * SW_ / 2
            holes = []
            north = (q0[1] + q1[1]) / 2 < (p0[1] + p1[1]) / 2   # the north wall (-z) carries the U01 exit door
            if north and min(q0[0], q1[0]) < R6M.EXIT_X + 6 and max(q0[0], q1[0]) > R6M.EXIT_X:
                Lq = float(np.linalg.norm(q1 - q0))
                kx = abs(q1[0] - q0[0]) / Lq   # along-wall distance per stud of x
                hs, he = sorted(((q0[0] - (R6M.EXIT_X + 6)) / kx * (1 if q1[0] < q0[0] else -1),
                                 (q0[0] - R6M.EXIT_X) / kx * (1 if q1[0] < q0[0] else -1)))
                if he > 0.05 and hs < Lq - 0.05:
                    holes.append((max(0.0, hs), min(Lq, he), ylo, ylo + 10.0))
            wall_run((q0[0], q0[1]), (q1[0], q1[1]), ylo - 1.0, yhi + SH_, (mid[0], mid[1]), holes=holes)
        # floor: the r6 slab (1 thick under the floor); paved walkways, the channel between them
        fm = frame(u, YV)
        floor_box(V((mid[0], ym - 0.5, mid[1])), (L / nb + 0.05, 1.0, SW_), fm, key="Flag", seed=seed_of("sw", i, k))
        with paint(23):
            box("Props", V((mid[0], ym + 0.03, mid[1])), (L / nb + 0.05, 0.06, 5.0), fm, jitter=0.0)
        for sg in (-1, 1):
            box("Ashlar", V((mid[0], ym + 0.12, mid[1])) + s * sg * 3.1, (L / nb + 0.04, 0.24, 0.5), fm, jitter=0.01)
        # the vault, open under a shaft that crosses this bay
        under_shaft = any(abs(float(np.dot(np.array(sx_) - mid, dirh))) < 5.0 + L / nb / 2 and
                          abs(float(np.cross(dirh, np.array(sx_) - mid))) < 2.0 for sx_ in SHAFT_XZ)
        if not under_shaft:
            ceiling((p0[0], p0[1]), (p1[0], p1[1]), yhi + SH_, SW_ / 2, want=4.5, ribs=6.0, sewer=True)
        else:
            for sg in (-1, 1):   # flat slabs either side of the shaft's mouth
                box("Brick", V((mid[0], yhi + SH_ + 0.7, mid[1])) + s * sg * 7.0, (L / nb, 1.4, 4.0), fm)
    if i % 2 == 0:   # a lamp hung on every other run (the smugglers' lanterns)
        mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
        lamp(f"U02.Lamp.{i}", (mx, (y0 + y1) / 2 + 10.0, mz), chain=2.0)
# the shafts: brick-lined 10 x 10 from the vault to the surface, a ladder on the south face
for (sx, sz, top) in R6M.SHAFTS:
    zc_, ys = R6M.sewer_at(sx) if sx < 290 else (sz, 12.0)
    for (p0, p1) in (((sx - 5, sz - 5), (sx + 5, sz - 5)), ((sx + 5, sz - 5), (sx + 5, sz + 5)),
                     ((sx + 5, sz + 5), (sx - 5, sz + 5)), ((sx - 5, sz + 5), (sx - 5, sz - 5))):
        wall_run(p0, p1, ys + SH_, top - 0.6, (sx, sz))
    foot, head = V((sx, ys, sz - 4.0)), V((sx, top + 0.5, sz - 4.0))
    B().ladders.append(dict(p0=list(foot), p1=list(head), width=2.0, face=[0.0, 0.0, 1.0]))
    for sd_ in (-1, 1):
        beam("Iron", foot + V((sd_ * 1.0, 0, -0.5)), head + V((sd_ * 1.0, 0, -0.5)), 0.25, 0.3)
    nr = int((top - ys) / 1.1)
    for k in range(1, nr + 1):
        q = foot.lerp(head, k / (nr + 1)) + V((0, 0, -0.5))
        cyl("Iron", q - V((1.0, 0, 0)), q + V((1.0, 0, 0)), 0.12, sides=6)
b.socket("U02.Shaft.Square", (80.0, 6.0, -200.0), "underground_entry", n=(0, 0, 1))   # at the square shaft's ladder foot
# the exit stair door into the U01 dog-leg is cut above; the outfall: chamber, 22-riser stair north, landing, shaft
OX = -18.0
wall_run((-24.0, -191.0), (-24.0, -209.0), 1.0, 16.0, (OX, -200.0))
wall_run((-24.0, -191.0), (-12.0, -191.0), 1.0, 16.0, (OX, -200.0))
for xa_, xb_ in ((-24.0, -23.0), (-13.0, -12.0)):   # the chamber's south face either side of the stair passage
    wall_run((xa_, -209.0), (xb_, -209.0), 1.0, 16.0, (OX, -200.0), course=False)
floor_box(V((OX, 1.5, -200.0)), (12.0, 1.0, 18.0), key="Flag", seed=401)
ceiling((-24.0, -200.0), (-12.0, -200.0), 16.0, 9.0, want=3.0)
for i in range(22):
    top = 2.0 + (i + 1) * 1.0
    zc = -209 - (i + 0.5) * 1.6
    B().collider((OX, (top + 2.0) / 2, zc), (8.0, top - 2.0, 1.6))
    box("Stone_Stair", (OX, top - 0.3, zc + 0.08), (8.0, 0.6, 1.76), jitter=0.01, chamfer=0.05, seed=seed_of("of", i))
    box("Stone_Core", (OX, (top - 0.6 + 2.0) / 2, zc), (7.8, top - 0.6 - 2.0, 1.6))
for x_ in (-23.0, -13.0):
    wall_run((x_, -209.0), (x_, -244.2), 1.0, 28.0, (OX, -226.0))
ceiling((OX, -209.0), (OX, -244.2), 28.0, 5.0, want=2.5)
floor_box(V((OX, 23.5, -250.0)), (12.0, 1.0, 12.0), key="Flag", seed=402)
for (p0, p1) in (((-24.0, -244.0), (-24.0, -256.0)), ((-24.0, -256.0), (-12.0, -256.0)), ((-12.0, -256.0), (-12.0, -244.0))):
    wall_run(p0, p1, 23.0, float(H(-18.0, -250.0)) - 0.6, (OX, -250.0))
B().ladders.append(dict(p0=[OX, 24.0, -245.0], p1=[OX, 37.5, -245.0], width=2.0, face=[0.0, 0.0, -1.0]))
ladder((OX, 24.0, -244.6), (OX, 38.5, -244.6), width=2.0, key="Iron")
gy = float(H(-18.0, -250.0))
for (dx, dz, sx_, sz_) in ((0, -6.6, 13.2, 1.2), (-6.6, 0, 1.2, 12.0), (6.6, 0, 1.2, 12.0)):   # a kerb on three sides; open north
    box("Ashlar", (OX + dx, gy + 0.3, -250.0 + dz), (sx_, 1.0, sz_), chamfer=0.1)
    B().collider((OX + dx, gy + 0.3, -250.0 + dz), (sx_, 1.0, sz_))

# =========================================================================== U01: the Under-Market Cellar
Y = R6M.U01_Y
ROOMS = R6M.U01_ROOMS
LINKS = (("vestibule", "work"), ("work", "branch"), ("work", "storage"), ("branch", "retreat"), ("storage", "retreat"))


def rect_of(name):
    (x, z), (sx, sz), h = ROOMS[name]
    return x - sx / 2, x + sx / 2, z - sz / 2, z + sz / 2, h


def exit_point(name, p, d):
    """where the ray p + t d (x, z) leaves the room's rectangle"""
    x0, x1, z0, z1, _ = rect_of(name)
    ts = []
    for lo, hi, pc, dc in ((x0, x1, p[0], d[0]), (z0, z1, p[1], d[1])):
        if abs(dc) > 1e-9:
            ts += [(lo - pc) / dc, (hi - pc) / dc]
    t = min(t_ for t_ in ts if t_ > 1e-6 and all(
        lo - 1e-6 <= p[i] + d[i] * t_ <= hi + 1e-6 for i, (lo, hi) in enumerate(((x0, x1), (z0, z1)))))
    return (p[0] + d[0] * t, p[1] + d[1] * t)


# corridor mouths per room side: (room, side) -> [(centre along the side, half width)]
MOUTHS = {}
CORR = []
for a_, c_ in LINKS:
    (xa, za), (xb, zb) = ROOMS[a_][0], ROOMS[c_][0]
    L = math.hypot(xb - xa, zb - za)
    d = ((xb - xa) / L, (zb - za) / L)
    pa = exit_point(a_, (xa, za), d)
    pb = exit_point(c_, (xb, zb), (-d[0], -d[1]))
    CORR.append((pa, pb, d))
    for room_, q in ((a_, pa), (c_, pb)):
        x0, x1, z0, z1, _ = rect_of(room_)
        side = min((("w", abs(q[0] - x0)), ("e", abs(q[0] - x1)), ("n", abs(q[1] - z0)), ("s", abs(q[1] - z1))), key=lambda t_: t_[1])[0]
        along = q[1] if side in ("w", "e") else q[0]
        cosang = abs(d[1]) if side in ("w", "e") else abs(d[0])   # a slanting corridor cuts a wider mouth
        MOUTHS.setdefault((room_, side), []).append((along, 5.0 / max(0.35, cosang)))
# the exit stair (r6 world_dogleg from the sewer's north wall up to the retreat): its well meets the retreat's west wall
zx2, yx = R6M.sewer_at(R6M.EXIT_X + 3)
P0 = V((R6M.EXIT_X, 0, zx2 - SW_ / 2))
NST = int(round((Y - yx) / 1.0))
N1 = NST // 2
RR = (Y - yx) / NST
RUN = N1 * 1.6
TOPZ = P0.z - (RUN - (NST - 1 - N1 + 0.5) * 1.6)   # the last tread's centre: stepped off east into the retreat
MOUTHS.setdefault(("retreat", "w"), []).append((TOPZ - 0.6, 3.4))
ARCH = (R6M.EXIT_X + 12.0, TOPZ - 0.6)


# the Weighhouse's restricted flight (P01 "below") comes down into the work room along a strip; the strip stays open
# to its shaft: the work room's east wall has a full-height mouth there and its vault is split either side of it
P1 = R6M.PLOTS["P01"]
F1 = R6M.Frame(P1)
BL = R6M.plan_of("P01")["below"][0]
corner = lambda u_, v_: (float(F1.w(u_, v_, 0)[0]), float(F1.w(u_, v_, 0)[2]))
SZ0, SZ1 = sorted((corner(0, BL[2])[1], corner(0, BL[3])[1]))   # the strip's z range (P01 faces +z: u = x - cx)
MOUTHS.setdefault(("work", "e"), []).append(((SZ0 + SZ1) / 2, (SZ1 - SZ0) / 2))
FULL = {("work", "e")}


def room(name, floor_key="Flag", seed=1):
    x0, x1, z0, z1, h = rect_of(name)
    ins = ((x0 + x1) / 2, (z0 + z1) / 2)
    sides = {"n": ((x0, z0), (x1, z0), x0), "s": ((x0, z1), (x1, z1), x0), "w": ((x0, z0), (x0, z1), z0), "e": ((x1, z0), (x1, z1), z0)}
    for sd_, (p0, p1, origin) in sides.items():
        top_ = Y + h + 0.2 if (name, sd_) in FULL else Y + min(h, 11.0) - 0.2
        holes = [(c - hw - origin, c + hw - origin, Y, top_) for c, hw in MOUTHS.get((name, sd_), [])]
        if (name, sd_) == ("retreat", "w"):   # the stair's top flight runs along this face: the wall stands in the room
            wall_run(p0, p1, Y - 1.0, Y + h, (x0 - 10.0, ins[1]), holes=holes, t=0.8)
        else:
            wall_run(p0, p1, Y - 1.0, Y + h, ins, holes=holes)
    floor_box(V((ins[0], Y - 0.5, ins[1])), (x1 - x0, 1.0, z1 - z0), key=floor_key, seed=seed)
    lz = ins[1]
    if name == "work":   # two vaults along x either side of the flight's strip
        for za, zb in ((z0, SZ0), (SZ1, z1)):
            ceiling((x0, (za + zb) / 2), (x1, (za + zb) / 2), Y + h, (zb - za) / 2, want=3.0, ribs=8.0)
        lz = (SZ1 + z1) / 2
    elif (x1 - x0) >= (z1 - z0):
        ceiling((x0, ins[1]), (x1, ins[1]), Y + h, (z1 - z0) / 2, want=3.5, ribs=8.0)
    else:
        ceiling((ins[0], z0), (ins[0], z1), Y + h, (x1 - x0) / 2, want=3.5, ribs=8.0)
    lamp(f"U01.{name}", (ins[0], Y + h - 3.6, lz), chain=2.6)


for k, name in enumerate(ROOMS):
    room(name, seed=410 + k)
for k, (pa, pb, d) in enumerate(CORR):   # 10 x 11 corridors between the rooms' mouths
    a, c = V((pa[0], 0, pa[1])), V((pb[0], 0, pb[1]))
    L = (c - a).length
    if L < 0.5:
        continue
    u = (c - a).normalized()
    s = V((u.z, 0, -u.x))
    mid = (a + c) / 2
    for sg in (-1, 1):
        q0, q1 = a + s * sg * 5.0, c + s * sg * 5.0
        wall_run((q0.x, q0.z), (q1.x, q1.z), Y - 1.0, Y + 11.0, (mid.x, mid.z))
    floor_box(V((mid.x, Y - 0.5, mid.z)), (L + 0.1, 1.0, 10.0), frame(u, YV), key="Flag", seed=430 + k)
    ceiling((a.x, a.z), (c.x, c.z), Y + 11.0, 5.0, want=2.5, ribs=5.0)
# the exit dog-leg: steps (the r6 boxes), its well walls, the bricked arch into the retreat (breached to pass)
dv, sv = V((0, 0, -1)), V((1, 0, 0))
for i in range(NST):
    top = yx + (i + 1) * RR
    if i < N1:
        q = P0 + dv * ((i + 0.5) * 1.6) + sv * 3.0
    else:
        q = P0 + dv * (RUN - (i - N1 + 0.5) * 1.6) + sv * 9.0
    B().collider(q + YV * ((top + yx) / 2), (6.0, top - yx, 1.6), frame(sv, YV))
    box("Stone_Stair", q + YV * (top - 0.3) + dv * (0.08 if i < N1 else -0.08), (6.0, 0.6, 1.76), frame(sv, YV), jitter=0.01,
        chamfer=0.05, seed=seed_of("ex", i))
    zb = min(q.z + 0.8, P0.z - 1.3)   # the body stays behind the sewer's brick face (the r6 collider is flush with it)
    if zb - (q.z - 0.8) > 0.1:
        box("Stone", V((q.x, (top - 0.6 + yx) / 2, (zb + q.z - 0.8) / 2)), (5.9, top - 0.6 - yx, zb - q.z + 0.8), frame(sv, YV),
            jitter=0.02, seed=seed_of("exc", i))
ql = P0 + dv * (RUN + 2.5) + sv * 6.0
B().collider(ql + YV * ((yx + N1 * RR + yx) / 2), (12.0, N1 * RR, 5.0), frame(sv, YV))
box("Flag", ql + YV * (yx + N1 * RR - 0.2), (12.0, 0.4, 5.0), frame(sv, YV))
WZ0, WZ1 = P0.z - RUN - 5.0, P0.z
wall_run((R6M.EXIT_X, WZ0), (R6M.EXIT_X + 12.0, WZ0), yx - 1.0, Y + 12.0, (R6M.EXIT_X + 6.0, (WZ0 + WZ1) / 2))
wall_run((R6M.EXIT_X, WZ1), (R6M.EXIT_X, WZ0), yx - 1.0, Y + 12.0, (R6M.EXIT_X + 6.0, (WZ0 + WZ1) / 2))
RZ0 = rect_of("retreat")[2]
if WZ0 < RZ0:
    wall_run((R6M.EXIT_X + 12.0, RZ0), (R6M.EXIT_X + 12.0, WZ0), yx - 1.0, Y + 12.0, (R6M.EXIT_X + 6.0, (WZ0 + WZ1) / 2))
beam("Oak", (R6M.EXIT_X + 6.0, yx + 7.0, WZ1 + 0.2), (R6M.EXIT_X + 6.0, Y + 11.6, WZ0), 0.3, 0.3)   # the handrail's spine
ceiling((R6M.EXIT_X, (WZ0 + WZ1) / 2), (R6M.EXIT_X + 12.0, (WZ0 + WZ1) / 2), Y + 12.0, (WZ1 - WZ0) / 2, want=2.0)
b.socket("U01.Exit.Stair", (R6M.EXIT_X + 9.0, Y, TOPZ), "underground_entry", n=(1, 0, 0))
b.socket("U01.Exit.BrickedArch", (ARCH[0] + 1.0, Y, ARCH[1]), "door", n=(-1, 0, 0))
b.doors.append(dict(id="U01.Exit.BrickedArch", c=[ARCH[0] + 0.4, Y + 5.0, ARCH[1]], size=[0.8, 10.0, 6.8], n=[1.0, 0.0, 0.0],
                    lock="breach"))
for k in range(26):   # the bricking-up: rough courses filling the arch (the door's visual)
    row, col = divmod(k, 4)
    box("Brick", (ARCH[0] + 0.4, Y + 0.75 + row * 1.5, ARCH[1] - 2.55 + col * 1.7), (0.7, 1.45, 1.65), jitter=0.06, seed=seed_of("ba", k))
# the flight's shaft: lined from the work room's ceiling up inside the room, from the cellar floor up beyond it
wx1 = rect_of("work")[1]
wh_ = rect_of("work")[4]
ua = wx1 - P1["c"][0]
mid_ = corner((BL[0] + BL[1]) / 2, (BL[2] + BL[3]) / 2)
for vv in (BL[2], BL[3]):
    wall_run(corner(BL[0], vv), corner(ua, vv), Y + wh_, P1["fy"] - 1.0, mid_)
    wall_run(corner(ua, vv), corner(BL[1], vv), Y - 1.0, P1["fy"] - 1.0, mid_)
wall_run(corner(BL[1], BL[2]), corner(BL[1], BL[3]), Y - 1.0, P1["fy"] - 1.0, mid_)

# ---------------------------------------------------------------- U01 story: what the cellar is used for
wx0, wx1_, wz0, wz1, wh = rect_of("work")
r = random.Random(77)
for i in range(14):   # the bread-shaped stalactites over the work room (v002 identity), above the camera's band
    x, z = r.uniform(wx0 + 3, wx1_ - 3), r.choice((r.uniform(wz0 + 3, SZ0 - 2), r.uniform(SZ1 + 2, wz1 - 3)))
    Ls = r.uniform(1.0, 2.0)
    with paint((22, 29, 21)[i % 3]):
        blob("Props", (x, Y + wh + 0.4 - Ls * 0.6, z), (0.55, Ls * 0.6, 0.45), seg=7, rings=4, seed=r.randrange(1 << 20), rough=0.18)
table((wx0 + 6.0, Y, wz0 + 4.0), L=6.0, Wd=3.0, h=3.4)
B().collider((wx0 + 6.0, Y + 1.7, wz0 + 4.0), (6.0, 3.4, 3.0))
for k in range(4):   # weights and a balance on the table: the market's false measures
    cyl("Iron", (wx0 + 4.0 + k * 1.2, Y + 3.4, wz0 + 4.0), (wx0 + 4.0 + k * 1.2, Y + 3.4 + 0.4 + k * 0.15, wz0 + 4.0), 0.3 + 0.08 * k, sides=8)
sx0, sx1, sz0, sz1, sh = rect_of("storage")
for k, (x, z) in enumerate(((sx0 + 2.0, sz0 + 2.0), (sx0 + 4.4, sz0 + 2.0), (sx0 + 2.0, sz0 + 4.4), (sx1 - 2.0, sz1 - 2.0),
                            (sx1 - 4.4, sz1 - 2.0))):
    place("Barrel", _barrel, (x, Y, z), Matrix.Identity(3))
    B().collider((x, Y + 1.5, z), (2.2, 3.0, 2.2))
for k, (x, z) in enumerate(((sx1 - 2.0, sz0 + 2.0), (sx1 - 2.0, sz0 + 4.4), (sx1 - 4.4, sz0 + 2.0))):
    crate((x, Y, z), yaw=0.3 * k)
    crate((x, Y + 2.0, z), yaw=0.3 * k + 0.5) if k == 0 else None
    B().collider((x, Y + 1.0 * (2 if k == 0 else 1), z), (2.2, 2.0 * (2 if k == 0 else 1), 2.2))
for k in range(5):
    sack(V((sx0 + 2.0 + k * 1.6, Y, sz1 - 1.8)), yaw=k)
B().collider(((sx0 + 2.0 + sx0 + 2.0 + 6.4) / 2, Y + 1.0, sz1 - 1.8), (8.0, 2.0, 2.4))
rx0, rx1, rz0, rz1, rh = rect_of("retreat")
with paint(18):   # the bedroll and the blanket
    box("Props", (rx1 - 3.0, Y + 0.25, rz1 - 4.0), (3.0, 0.5, 6.0))
with paint(26):
    box("Props", (rx1 - 3.0, Y + 0.55, rz1 - 3.2), (2.8, 0.2, 3.6))
place("Lantern", _lantern, V((rx1 - 5.4, Y, rz1 - 2.0)), Matrix.Identity(3))
crate((rx1 - 2.0, Y, rz0 + 2.0), yaw=0.2)
B().collider((rx1 - 2.0, Y + 1.0, rz0 + 2.0), (2.2, 2.0, 2.2))
bx0, bx1, bz0, bz1, bh = rect_of("branch")
for k, (x, z, n_) in enumerate(((bx0 + 0.0, (bz0 + bz1) / 2 - 4.5, V((1, 0, 0))), (bx0 + 0.0, (bz0 + bz1) / 2 + 4.5, V((1, 0, 0))),
                                ((bx0 + bx1) / 2, bz1, V((0, 0, -1))))):   # the sealed vaults: arched doorways walled up in rubble
    t_ = n_.cross(YV)
    m_ = frame(t_, YV)
    q = V((x, Y, z))
    box("Stone", q + V((0, 3.5, 0)) + n_ * 0.15, (4.4, 7.0, 0.6), m_, jitter=0.03, seed=seed_of("sv", k))
    for sd_ in (-1, 1):   # dressed jambs standing proud of the brick
        box("Ashlar", q + t_ * (sd_ * 2.75) + V((0, 3.5, 0)) + n_ * 0.35, (1.1, 7.0, 0.9), m_, chamfer=0.08)
    for j in range(7):   # a round arch of voussoirs over it
        a0, a1 = math.pi * j / 7, math.pi * (j + 1) / 7
        ri, ro = 2.2, 3.3
        pts = [(-ri * math.cos(a0), 7.0 + ri * math.sin(a0)), (-ri * math.cos(a1), 7.0 + ri * math.sin(a1)),
               (-ro * math.cos(a1), 7.0 + ro * math.sin(a1)), (-ro * math.cos(a0), 7.0 + ro * math.sin(a0))]
        prism("Ashlar", pts, 0.9, q + n_ * 0.35, Matrix((t_, YV, n_)).transposed(), seed=seed_of("sva", k, j))
    box("Stone", q + V((0, 8.1, 0)) + n_ * 0.15, (4.4, 2.2, 0.6), m_, jitter=0.03, seed=seed_of("svt", k))
    for yy in (2.0, 5.2):   # iron cramps across the infill: whoever sealed it meant it to stay shut
        box("Iron", q + V((0, yy, 0)) + n_ * 0.5, (4.8, 0.3, 0.12), m_)
        for sd_ in (-1, 1):
            cyl("Iron", q + t_ * (sd_ * 2.2) + V((0, yy, 0)) + n_ * 0.5, q + t_ * (sd_ * 2.2) + V((0, yy, 0)) + n_ * 0.62, 0.2, sides=6)
# someone has been at the middle vault: a chipped hole, spoil heaped below, a pick and a shovel against the wall
hx, hz = bx0 + 0.6, (bz0 + bz1) / 2 - 4.5
r2 = random.Random(31)
for i in range(9):
    with paint((21, 22, 29)[i % 3]):
        blob("Props", (hx + 1.4 + r2.uniform(0, 1.6), Y + 0.3, hz + r2.uniform(-1.6, 1.6)), (r2.uniform(0.35, 0.7), r2.uniform(0.25, 0.45), r2.uniform(0.35, 0.6)),
             seg=6, rings=3, seed=r2.randrange(1 << 20), rough=0.25)
B().collider((hx + 2.2, Y + 0.4, hz), (2.4, 0.8, 3.6))
beam("Oak", (hx + 1.0, Y + 0.1, hz + 3.2), (hx + 0.7, Y + 4.4, hz + 3.0), 0.22, 0.22)
box("Iron", (hx + 0.8, Y + 4.4, hz + 3.0), (0.3, 0.3, 1.6))
beam("Oak", (hx + 1.0, Y + 0.1, hz - 3.4), (hx + 0.65, Y + 4.0, hz - 3.2), 0.2, 0.2)
box("Iron", (hx + 1.0, Y + 0.6, hz - 3.4), (0.15, 1.2, 0.9))
place("Lantern", _lantern, V((hx + 3.6, Y, hz + 1.2)), Matrix.Identity(3))
print("UNDER_VAULTS", len(REPORT), "slab", sum(1 for r_ in REPORT if r_[2] < 0), "flat", sum(1 for r_ in REPORT if 0 <= r_[2] < 1.2), "min_rise", min(r_[2] for r_ in REPORT),
      "air", len(b.air))
