"""r6 architecture layer (A10 step 6): the v002 kit built to the approved r6 plans.

exec'd into the kit namespace by scene.py --r6 (R6M = tools/hollowmere/spatial/r6_blockout.py), so the per-building
scripts r6/b_<plot>.py read their footprint, storeys, openings, wells, stairs, ladders, partitions, furniture and
undercroft from the plan itself and the art can never drift from the validated spatial layout.

Building space (kit): x = r6 u (left to right seen from the street), +z = the street front (z = D/2 - v), y up from the
ground floor. Rules that keep the r6 clearances (STANDARDS.md):
- walls thicken outward only: the inner faces, the floors, the wells and the stairs stay where they were measured;
- every stair keeps the r6 step boxes as its colliders (what the avatar and the pathfinder walked); the detail is
  treads, risers, strings and rails around them;
- furniture keeps the r6 FURN box as its collider and is modelled inside it, its back to the nearest wall;
- balustrades keep the r6 rail collider (0.5 x 3.5) on the well edge; partitions keep 1.0 thick with 5 x 9 doorways.
"""
STOREY, SLAB, WALL_T = R6M.STOREY, R6M.SLAB, R6M.WALL_T   # noqa: F821  (R6M injected by scene.py)
OPENING, FURN, STAIR_W = R6M.OPENING, R6M.FURN, R6M.STAIR_W   # noqa: F821
DOOR_INT = R6M.DOOR_INT   # noqa: F821
KIND = {"window": "win", "door": "door", "double": "door", "bay": "open", "loft": "hoist"}

# the r6 sockets are pre-loaded into every building record: a script that places an id again moves it
_socket0 = Bld.socket


def _socket(self, sid, p, kind, n=(0, 0, 1), **kw):
    self.sockets = [s for s in self.sockets if s["id"] != sid]
    _socket0(self, sid, p, kind, n, **kw)


Bld.socket = _socket


def socket_at(sid):
    return next((s for s in B().sockets if s["id"] == sid), None)


# ------------------------------------------------------------------ kit fixes (r6 only)
# The v002 kit applied an `xform` to geometry and colliders but not to the records a piece adds (lights, fx, glass,
# doors, sockets, ladders), and a unit first built inside an xform baked it in. Here a unit is always built in its own
# frame, `place` writes its records in the local frame, and leaving an xform carries every record made inside it.
_unit0 = unit


def unit(name, build):
    prev = XF[0]
    XF[0] = None
    try:
        return _unit0(name, build)
    finally:
        XF[0] = prev


def place(name, build, p, basis):
    u = unit(name, build)
    m0 = Matrix.Translation(V(p)) @ basis.to_4x4()
    m = XF[0] @ m0 if XF[0] is not None else m0
    b = B()
    b.inst.append(dict(unit=name, m=[list(r) for r in m]))
    b3 = m0.to_3x3()
    for g in u.glass:
        b.glass.append(dict(kind=g["kind"], c=list(m0 @ V(g["c"])), size=g["size"], basis=[list(b3 @ V(c)) for c in g["basis"]]))
    for f in u.fx:
        b.fx.append(dict(name=f"{f['name']}_{len(b.fx) + 1}", kind=f["kind"], p=list(m0 @ V(f["p"])), n=list(b3 @ V(f["n"]))))
    for l in u.lights:
        b.lights.append(dict(l, name=f"{l['name']}_{len(b.lights) + 1}", p=list(m0 @ V(l["p"]))))
    return m


_REC = {"lights": (("p",), ()), "fx": (("p",), ("n",)), "glass": (("c",), ()), "doors": (("c",), ("n",)),
        "sockets": (("p",), ("n",)), "ladders": (("p0", "p1"), ("face",))}


class xform:
    def __init__(self, m):
        self.m = m

    def __enter__(self):
        self.prev = XF[0]
        XF[0] = self.m if self.prev is None else self.prev @ self.m
        b = B()
        self.n = {k: len(getattr(b, k)) for k in _REC}
        self.g = b.ground   # the ground in this frame: the outer frame's ground at the mapped point, less its height
        b.ground = lambda x, z, g=self.g, M=self.m: (lambda q: g(q.x, q.z) - q.y)(M @ V((x, 0.0, z)))

    def __exit__(self, *a):
        XF[0] = self.prev
        b = B()
        b.ground = self.g
        R = self.m.to_3x3()
        for k, (pts, dirs) in _REC.items():
            for r in getattr(b, k)[self.n[k]:]:
                for f in pts:
                    r[f] = list(self.m @ V(r[f]))
                for f in dirs:
                    if r.get(f) is not None:
                        r[f] = list(R @ V(r[f]))
                if k == "glass":
                    r["basis"] = [list(R @ V(c)) for c in r["basis"]]


class quiet:
    """geometry only: colliders made inside are dropped (the r6 box stands for the piece)"""

    def __enter__(self):
        self.n = len(B().colliders)

    def __exit__(self, *a):
        del B().colliders[self.n:]


# ------------------------------------------------------------------ the plan
class Plan:
    def __init__(self, pid):
        self.pid = pid
        self.p = R6M.OVEN if pid == "OVEN" else R6M.PLOTS[pid]   # noqa: F821
        self.plan = R6M.plan_of(pid)   # noqa: F821
        p = self.p
        self.W, self.D, self.n = p["W"], p["D"], p["n"]
        self.full = int(math.ceil(self.n))
        self.H = STOREY * self.n
        self.garret = self.full != self.n
        self.hu, self.hd = self.W / 2, self.D / 2
        t = WALL_T
        self.iu0, self.iu1, self.iv0, self.iv1 = -self.hu + t, self.hu - t, t, self.D - t
        self.items = self.plan["items"]

    # coordinates
    def P(self, u, v, y=0.0):
        return V((u, y, self.hd - v))

    def rect(self, r):
        """(u0, u1, v0, v1) -> (x0, x1, z0, z1)"""
        return (r[0], r[1], self.hd - r[3], self.hd - r[2])

    def walls(self, e=0.0, t=None):
        """outer walls thickened outward by e (inner faces stay on the r6 plan)"""
        return rect_walls(-self.hu - e, self.hu + e, -self.hd - e, self.hd + e, t=(t or WALL_T) + e)

    def side_point(self, side, s):
        """an r6 opening position (wall, distance along it) -> (u, v) on the outer face line"""
        t = WALL_T
        return {"front": (-self.hu + s, 0.0), "back": (self.hu - s, self.D), "left": (-self.hu, self.D - t - s),
                "right": (self.hu, t + s)}[side]

    def ops(self, side, w, k=None, kinds=None):
        """the plan's openings in wall `side` (storey k, or all) in kit-wall coordinates of w"""
        out = []
        for (sd, s, kind, kk) in self.plan["openings"]:
            if sd != side or (k is not None and kk != k) or (kinds and kind not in kinds):
                continue
            dw, dh, sill = OPENING.get(kind, OPENING["window"])
            u, v = self.side_point(side, s)
            q = self.P(u, v)
            sk = (V((q.x, 0, q.z)) - V((w["o"].x, 0, w["o"].z))).dot(w["u"])
            y0 = kk * STOREY + sill
            out.append(dict(u0=sk - dw / 2, u1=sk + dw / 2, v0=y0, v1=y0 + dh, kind=KIND[kind], r6=kind, k=kk, s=s, side=side))
        return sorted(out, key=lambda o: o["u0"])

    def arcade_bays(self, side, w):
        """the Weighhouse's open ground-floor bays (r6 island rule) in kit-wall coordinates"""
        L = self.W if side in ("front", "back") else self.D
        span = 9.0
        k = int((L - 4) // (span + 2.5))
        gap = (L - k * span) / (k + 1)
        out = []
        for i in range(k):
            s0 = gap + i * (span + gap)
            a, b = self.side_point(side, s0), self.side_point(side, s0 + span)
            qa, qb = self.P(*a), self.P(*b)
            sa = (V((qa.x, 0, qa.z)) - V((w["o"].x, 0, w["o"].z))).dot(w["u"])
            sb = (V((qb.x, 0, qb.z)) - V((w["o"].x, 0, w["o"].z))).dot(w["u"])
            out.append(dict(u0=min(sa, sb), u1=max(sa, sb), v0=0.0, v1=12.0, kind="arch", r6="arch", k=0, side=side))
        return out, gap

    def wells(self, k):
        return [w_ for (kk, w_) in self.plan["wells"] if kk == k]

    def storey_items(self, k, style=None):
        return [it for (kk, it) in self.items if kk == k and (style is None or it[0] == style)]

    def partitions(self, k):
        return [((it[1][0], it[1][1]), (it[2][0], it[2][1])) for it in self.storey_items(k, "wall")]


# ------------------------------------------------------------------ openings
def door_pair(w, o, sid, lock="lockpick", arched=0.0):
    """a pair of leaves in one opening (cart doors, the shop's double door): one door record, both leaves swing as one"""
    half = (o["u1"] - o["u0"]) / 2
    name, build = door_unit(round(half, 2), round(o["v1"] - o["v0"], 2), 0.0)
    d = w["t"] / 2 - 0.4
    for k in range(2):
        place(name, build, wp(w, o["u0"] + half * (k + 0.5), o["v0"], d), wbasis(w))
    B().doors.append(dict(id=sid, c=list(wp(w, (o["u0"] + o["u1"]) / 2, (o["v0"] + o["v1"]) / 2, d)),
                          size=[o["u1"] - o["u0"], o["v1"] - o["v0"], 0.5], n=list(w["n"]), lock=lock))


def hoist(w, o, sid, beam_len=4.5):
    """a loft door with its hoist beam, pulley and rope above"""
    door(w, o["u0"], o["u1"], o["v0"], o["v1"], arched=0.0, sid=sid, lock="none")
    uc = (o["u0"] + o["u1"]) / 2
    y = o["v1"] + 2.2
    beam("Oak", wp(w, uc, y, -w["t"] / 2), wp(w, uc, y, w["t"] / 2 + beam_len), 0.9, 1.0)
    p = wp(w, uc, y - 1.0, w["t"] / 2 + beam_len - 0.6)
    cyl("Oak", p - w["u"] * 0.3, p + w["u"] * 0.3, 0.55, sides=10)
    cyl("Props", p + w["n"] * 0.5, p + w["n"] * 0.5 - V((0, 7.0, 0)), 0.09, sides=5)


def fill(w, ops, doors=None, lights=2, bars=False, arched=0.0, lintel_key="Oak"):
    """the units in the plan's openings: casements, doors (ids and locks from `doors` keyed by (side, s)), pairs, hoist
    doors; an open bay gets an oak bressummer"""
    doors = doors or {}
    for o in ops:
        sid, lock = doors.get((o["side"], o["s"]), (None, "lockpick"))
        if o["r6"] == "window":
            window(w, o["u0"], o["u1"], o["v0"], o["v1"], lights=lights, bars=bars)
        elif o["r6"] == "door":
            door(w, o["u0"], o["u1"], o["v0"], o["v1"], arched=arched, sid=sid, lock=lock)
        elif o["r6"] == "double":
            door_pair(w, o, sid or f"{B().id}.CartDoor", lock)
        elif o["r6"] == "loft":
            hoist(w, o, sid or f"{B().id}.HoistDoor")
        elif o["r6"] == "bay":
            box(lintel_key, wp(w, (o["u0"] + o["u1"]) / 2, o["v1"] + 0.6, 0), (o["u1"] - o["u0"] + 2.4, 1.2, w["t"] + 0.2),
                wbasis(w), jitter=0.03)


# ------------------------------------------------------------------ floors
def floor(pl, k, ground="flags", key="Boards_Floor", along="x", seed=1):
    """storey k's floor over the plan's interior, minus its wells (r6 slab: top at k * 14)"""
    holes = [pl.rect(w_[:4]) for w_ in pl.wells(k)]
    x0, x1, z0, z1 = pl.rect((pl.iu0, pl.iu1, pl.iv0, pl.iv1))
    y = k * STOREY
    if k == 0 and ground == "flags":
        with quiet():
            flags(x0, x1, z0, z1, y, seed=seed, holes=holes)
        for (a0, a1, c0, c1) in _rect_minus((x0, x1, z0, z1), holes):
            B().collider(((a0 + a1) / 2, y - 0.4, (c0 + c1) / 2), (a1 - a0, 0.8, c1 - c0))
    else:
        boards(x0, x1, z0, z1, y, holes=holes, along=along, key=key, seed=seed, joists=k > 0)
    for (hx0, hx1, hz0, hz1) in holes:   # trimmer beams round each opening above the ground
        if k > 0:
            for zz in (hz0, hz1):
                beam("Oak", (hx0 - 0.4, y - 0.7, zz), (hx1 + 0.4, y - 0.7, zz), 0.7, 1.0)


def rails(pl, k, key="Oak", h=3.4):
    """balustrades round storey k's wells, open where the stair or ladder meets the floor (r6 rule: a straight flight's
    top edge marked "+" keeps the side rails 8 short of it); colliders = the r6 rail boxes"""
    y = k * STOREY
    for (u0, u1, v0, v1, *open_) in pl.wells(k):
        ends = [o[:2] for o in open_]
        trim = {o[:2] for o in open_ if o.endswith("+")}
        sv0, sv1 = v0 + (8 if "v0" in trim else 0), v1 - (8 if "v1" in trim else 0)
        su0, su1 = u0 + (8 if "u0" in trim else 0), u1 - (8 if "u1" in trim else 0)
        for edge, (a, b, c_, d) in (("v0", (su0, v0, su1, v0)), ("u1", (u1, sv0, u1, sv1)), ("v1", (su0, v1, su1, v1)),
                                    ("u0", (u0, sv0, u0, sv1))):
            if edge in ends or (abs(c_ - a) <= 0.5 and abs(d - b) <= 0.5):
                continue
            p0, p1 = pl.P(a, b, y), pl.P(c_, d, y)
            balustrade(p0, p1, h=h, key=key, spacing=0.9)
            L = (p1 - p0).length
            B().collider((p0 + p1) / 2 + V((0, 1.75, 0)), (L, 3.5, 0.5), frame(p1 - p0, YV))


def ceiling_plate(pl, key="Oak"):
    """the top storey's wall plate ring inside the walls; the room opens into the roof (tie beams across)"""
    y = pl.H + SLAB
    x0, x1, z0, z1 = pl.rect((pl.iu0, pl.iu1, pl.iv0, pl.iv1))
    for (a, b) in (((x0, z0), (x1, z0)), ((x0, z1), (x1, z1)), ((x0, z0), (x0, z1)), ((x1, z0), (x1, z1))):
        beam(key, (a[0], y - 0.5, a[1]), (b[0], y - 0.5, b[1]), 1.2, 1.0)


# ------------------------------------------------------------------ stairs and ladders
def _step(pl, cu, cv, su, sv, bot, top, dirn, open_sides, key="Boards_Stair", body="Plaster_In"):
    """one r6 step box (collider) and its visual: an oak tread with a nosing toward the foot, a riser, a plastered body
    (or the sawtooth soffit of a thin flight)"""
    c = pl.P(cu, cv, (bot + top) / 2)
    B().collider(c, (su, top - bot, sv))
    fu, fv = dirn                              # (u, v) direction the flight climbs
    nose = 0.15
    tc = pl.P(cu - fu * nose / 2, cv - fv * nose / 2, top - 0.22)
    box(key, tc, (su + (nose if fu else 0) - 0.1, 0.44, sv + (nose if fv else 0) - (0.1 if fu else 0)), jitter=0.01,
        seed=seed_of(cu, cv, top))
    rh = min(1.0, top - bot) - 0.44
    if rh > 0.05:
        rc = pl.P(cu - fu * (su / 2 - 0.12), cv - fv * (sv / 2 - 0.12), top - 0.44 - rh / 2)
        box(key, rc, (0.22 if fu else su - 0.2, rh, 0.22 if fv else sv - 0.2), jitter=0.01)
    if top - bot - 1.0 > 0.05:
        bc = pl.P(cu, cv, (bot + top - 1.0) / 2)
        # a thin step (upper flights, 2 deep) is a solid timber block, never a floating plaster lump
        # bodies of a flight touch along its climb (one continuous spine, no slots between them)
        box(key if top - bot <= 2.5 else body, bc, (su + 0.02 if fu else su - 0.2, top - bot - 1.0, sv + 0.02 if fv else sv - 0.2),
            jitter=0.0 if top - bot > 2.5 else 0.01)


def _open_sides(pl, u0, u1, v0, v1, along):
    """which long sides of a flight stand free of the walls (and get a rail)"""
    if along == "v":
        return [s for s, u in (("lo", u0), ("hi", u1)) if pl.iu0 + 0.6 < u < pl.iu1 - 0.6]
    return [s for s, v in (("lo", v0), ("hi", v1)) if pl.iv0 + 0.6 < v < pl.iv1 - 0.6]


def _stair_rail(pl, pts, key="Oak", h=3.4):
    """a handrail on newels along a flight's free side: pts = [(u, v, y)] at tread level"""
    qs = [pl.P(u, v, y) for u, v, y in pts]
    for q in (qs[0], qs[-1]):
        box(key, q + V((0, (h + 0.8) / 2, 0)), (0.8, h + 0.8, 0.8), jitter=0.02)
    for a, b in zip(qs, qs[1:]):
        beam(key, a + V((0, h, 0)), b + V((0, h, 0)), 0.5, 0.45)
        n = max(1, int((b - a).length / 1.1))
        for i in range(1, n):
            q = a.lerp(b, i / n)
            cyl(key, q, q + V((0, h - 0.2, 0)), 0.14, 0.16, sides=6)


def spandrel(pl, a, b, y0, rise, side_dir, t=0.3):
    """the closed side of a solid flight: a plastered triangle from the floor up under an oak string along the nosings.
    a, b = (u, v) of the foot and the head on the flight's free edge, side_dir = (u, v) pointing out of the flight"""
    pa, pb = pl.P(a[0], a[1], y0), pl.P(b[0], b[1], y0)
    run = (pb - pa).length
    d = (pb - pa).normalized()
    n = V((side_dir[0], 0, -side_dir[1]))
    m = Matrix((d, YV, d.cross(YV))).transposed()
    prism("Plaster_In", [(0.0, 0.0), (run, 0.0), (run, rise - 1.1)], t, pa + n * (t / 2 - 0.05) - m.col[2] * (t / 2) * 0, m)
    beam("Oak", pa + n * 0.15 + V((0, 0.4, 0)), pb + n * 0.15 + V((0, rise - 0.6, 0)), 0.45, 1.3)


def flight(pl, k, u0, v0, w, along, sign, thin=False, key="Boards_Stair", rail=True):
    """the r6 straight flight: 14 risers of 1.0 on treads of 1.6, hugging a wall"""
    dirn = (0.0, float(sign)) if along == "v" else (float(sign), 0.0)
    y0 = k * STOREY
    for i in range(14):
        top = y0 + (i + 1) * 1.0
        bot = max(y0, top - 2.0) if thin else y0
        a = (i + 0.5) * 1.6 * sign
        if along == "v":
            _step(pl, u0 + w / 2, v0 + a, w, 1.6, bot, top, dirn, (), key=key)
        else:
            _step(pl, u0 + a, v0 + w / 2, 1.6, w, bot, top, dirn, (), key=key)
    run = 14 * 1.6 * sign
    if along == "v":
        lo, hi = u0, u0 + w
        for s in _open_sides(pl, lo, hi, 0, 0, "v") if rail else ():
            u = lo + 0.3 if s == "lo" else hi - 0.3
            _stair_rail(pl, [(u, v0 + sign * 0.8, y0 + 1.0), (u, v0 + run - sign * 0.8, y0 + 14.0)])
            if not thin:
                ue = lo if s == "lo" else hi
                spandrel(pl, (ue, v0), (ue, v0 + run), y0, 14.0, (-1, 0) if s == "lo" else (1, 0))
        if thin:   # strings under a flight that is open beneath
            for u in (lo + 0.3, hi - 0.3):
                beam("Oak", pl.P(u, v0, y0 - 0.6), pl.P(u, v0 + run, y0 + 13.4), 0.45, 1.4)
    else:
        lo, hi = v0, v0 + w
        for s in _open_sides(pl, 0, 0, lo, hi, "u") if rail else ():
            v = lo + 0.3 if s == "lo" else hi - 0.3
            _stair_rail(pl, [(u0 + sign * 0.8, v, y0 + 1.0), (u0 + run - sign * 0.8, v, y0 + 14.0)])
            if not thin:
                ve = lo if s == "lo" else hi
                spandrel(pl, (u0, ve), (u0 + run, ve), y0, 14.0, (0, -1) if s == "lo" else (0, 1))
        if thin:
            for v in (lo + 0.3, hi - 0.3):
                beam("Oak", pl.P(u0, v, y0 - 0.6), pl.P(u0 + run, v, y0 + 13.4), 0.45, 1.4)


def dogleg(pl, k, u, v, kind, along="v", sign=1, side=1, key="Boards_Stair"):
    """the r6 dog-leg (7 + 7 risers, a 5-deep half landing at the wall): flight 1 runs `along` in direction `sign`
    from the open end (u, v), flight 2 returns beside it (offset `side` across)"""
    w = STAIR_W[kind]
    y = k * STOREY
    n1, rise, tread, land = 7, 1.0, 1.6, 5.0
    run = n1 * tread
    for kk in range(2):
        for i in range(n1):
            top = y + (kk * n1 + i + 1) * rise
            s = (i + 0.5) * tread if kk == 0 else run - (i + 0.5) * tread
            off = 0 if kk == 0 else side * w
            bot = y if y < 0.5 else max(y, top - 2.0)
            sg = sign if kk == 0 else -sign
            if along == "v":
                _step(pl, u + off + side * w / 2, v + sign * s, w, tread, bot, top, (0.0, float(sg)), (), key=key)
            else:
                _step(pl, u + sign * s, v + off + side * w / 2, tread, w, bot, top, (float(sg), 0.0), (), key=key)
    lt = n1 * rise if y < 0.5 else 1.5
    ly = y + n1 * rise
    if along == "v":
        cu, cv, su, sv = u + side * w, v + sign * (run + land / 2), 2 * w, land
    else:
        cu, cv, su, sv = u + sign * (run + land / 2), v + side * w, land, 2 * w
    B().collider(pl.P(cu, cv, ly - lt / 2), (su, lt, sv))
    if along == "v":
        x0, x1 = sorted((cu - su / 2, cu + su / 2))
        boards(x0, x1, pl.hd - (cv + sv / 2), pl.hd - (cv - sv / 2), ly, along="x", key="Boards_Stair", joists=False,
               seed=seed_of(u, v, k))
    else:
        boards(cu - su / 2, cu + su / 2, pl.hd - (cv + sv / 2), pl.hd - (cv - sv / 2), ly, along="z", key="Boards_Stair",
               joists=False, seed=seed_of(u, v, k))
    del B().colliders[-1]   # boards' own collider: the r6 landing box stands for it
    if lt - 0.8 > 0.05:
        box("Plaster_In", pl.P(cu, cv, ly - 0.8 - (lt - 0.8) / 2), (su - 0.2, lt - 0.8, sv - 0.2))
    elif along == "v":   # an upper landing on a bearer beam along its flight-side edge
        e = cv - sign * sv / 2
        beam("Oak", pl.P(cu - su / 2, e, ly - 1.0), pl.P(cu + su / 2, e, ly - 1.0), 0.8, 1.0)
    else:
        e = cu - sign * su / 2
        beam("Oak", pl.P(e, cv - sv / 2, ly - 1.0), pl.P(e, cv + sv / 2, ly - 1.0), 0.8, 1.0)
    # the rail down the middle between the two flights (newel at each end)
    if along == "v":
        mu = u + side * w
        _stair_rail(pl, [(mu, v + sign * 0.8, y + 1.0), (mu, v + sign * (run - 0.8), y + n1 * rise)])
    else:
        mv = v + side * w
        _stair_rail(pl, [(u + sign * 0.8, mv, y + 1.0), (u + sign * (run - 0.8), mv, y + n1 * rise)])


def ladder6(pl, k, u, v, h, key="Oak", width=2.0):
    """an r6 ladder: a vertical TrussPart in Studio squared to the building (face = the street front), climbed from
    behind; drawn as an oak ladder with its stiles carried 3.2 above the landing for the hands"""
    foot, head = pl.P(u, v, k * STOREY), pl.P(u, v, k * STOREY + h)
    B().ladders.append(dict(p0=list(foot), p1=list(head), width=width, face=[0.0, 0.0, 1.0]))
    side = V((1, 0, 0))
    for s in (-1, 1):
        beam(key, foot + side * s * width / 2 - V((0, 0.2, 0)), head + side * s * width / 2 + V((0, 3.2, 0)), 0.4, 0.5,
             up=(0, 0, 1))
    n = int(h / 1.1)
    for i in range(1, n + 1):
        q = foot + V((0, h * i / (n + 1), 0))
        cyl(key, q - side * width / 2, q + side * width / 2, 0.15, sides=6)


def stairs(pl, key="Boards_Stair"):
    """every stair, flight, ladder and cellar flight of the plan"""
    for k, it in pl.items:
        if it[0] == "stair":
            u, v, kind, along, sign, side = it[1:]
            dogleg(pl, k, u, v, kind, along, sign, side, key=key)
        elif it[0] == "flight":
            u0, v0, w, along, sign, *thin = it[1:]
            flight(pl, k, u0, v0, w, along, sign, thin=bool(thin), key=key)
        elif it[0] == "ladder":
            ladder6(pl, k, *it[1:])
        elif it[0] == "down":   # a straight public flight down from this floor along -u (into the cellar)
            u, v, drop, n, w = it[1:]
            r = drop / n
            for i in range(n):
                top = k * STOREY - (i + 1) * r
                _step(pl, u - (i + 0.5) * 1.6, v, 1.6, w, -drop, top, (-1.0, 0.0), (), key="Stone_Stair", body="Brick")


# ------------------------------------------------------------------ partitions
def partition6(pl, k, a, b, door_s=(), key="Plaster_In", post_key="Oak", h=STOREY, t=1.0):
    """an r6 internal wall (1.0 thick, 5 x 9 doorways at the listed distances): studwork with plaster panels, a framed
    open doorway (the rooms are walked through)"""
    p0, p1 = pl.P(a[0], a[1], k * STOREY), pl.P(b[0], b[1], k * STOREY)
    d = V((p1.x - p0.x, 0, p1.z - p0.z))
    L = d.length
    u = d.normalized()
    w = W(V((p0.x, 0.0, p0.z)), u, u.cross(YV), L, t)   # wall v is absolute height (y0 below already holds k * STOREY)
    y0 = k * STOREY
    holes = [(s - DOOR_INT[0] / 2, s + DOOR_INT[0] / 2, y0, y0 + DOOR_INT[1]) for s in door_s]
    plaster(w, wall_rects(L, y0, y0 + h - SLAB - 0.3, holes), key=key, depth=t - 0.2)   # stops under the floor above
    for r_ in wall_rects(L, y0, y0 + h, holes):
        B().collider(wp(w, (r_[0] + r_[1]) / 2, (r_[2] + r_[3]) / 2), (r_[1] - r_[0], r_[3] - r_[2], t), wbasis(w))
    timber(w, 0, L, y0, y0 + 0.7, depth=t + 0.1, key=post_key)              # sole
    timber(w, 0, L, y0 + h - 2.0, y0 + h - 1.3, depth=t + 0.1, key=post_key)   # head
    posts = []
    for s0, s1, _, _ in holes:
        posts += [(s0 - 0.7, s0), (s1, s1 + 0.7)]
        timber(w, s0 - 0.7, s1 + 0.7, y0 + DOOR_INT[1], y0 + DOOR_INT[1] + 0.8, depth=t + 0.1, key=post_key)
    s = 4.0
    while s < L - 2.0:
        if not any(a_ - 1.2 < s < b_ + 1.2 for a_, b_ in posts):
            posts.append((s - 0.35, s + 0.35))
        s += 4.0
    for a_, b_ in posts:
        timber(w, a_, b_, y0 + 0.7, y0 + h - 2.0, depth=t + 0.1, key=post_key, jit=0.02)
    return w


def partitions(pl, key="Plaster_In"):
    for k, it in pl.items:
        if it[0] == "wall":
            (u0, v0), (u1, v1), doors = it[1:]
            partition6(pl, k, (u0, v0), (u1, v1), doors, key=key)


# ------------------------------------------------------------------ furniture (inside the r6 FURN boxes)
FURNITURE = {}


def furniture_kind(name):
    def reg(fn):
        FURNITURE[name] = fn
        return fn
    return reg


def _facing(pl, k, u, v, su, sv, rot):
    """+z of the piece's frame (its front): away from the nearest wall or partition along its long side"""
    cands = []   # (gap, front direction in (u, v))
    if rot == 0:
        cands += [((v - sv / 2) - pl.iv0, (0, 1)), (pl.iv1 - (v + sv / 2), (0, -1))]
        for (a, b) in pl.partitions(k):
            if abs(a[1] - b[1]) < 0.1 and min(a[0], b[0]) < u < max(a[0], b[0]):
                pv = a[1]
                if pv > v:
                    cands.append((pv - 0.5 - (v + sv / 2), (0, -1)))
                else:
                    cands.append(((v - sv / 2) - pv - 0.5, (0, 1)))
    else:
        cands += [((u - su / 2) - pl.iu0, (1, 0)), (pl.iu1 - (u + su / 2), (-1, 0))]
        for (a, b) in pl.partitions(k):
            if abs(a[0] - b[0]) < 0.1 and min(a[1], b[1]) < v < max(a[1], b[1]):
                pu = a[0]
                if pu > u:
                    cands.append((pu - 0.5 - (u + su / 2), (-1, 0)))
                else:
                    cands.append(((u - su / 2) - pu - 0.5, (1, 0)))
    gap, fd = min(cands)
    if gap > 2.5:   # free-standing: face the street (rot 0) or the room's middle
        fd = (0, -1) if rot == 0 else ((1, 0) if u < 0 else (-1, 0))
        return fd, False
    return fd, True


def furn(pl, k, name, u, v, rot=0, **kw):
    """an r6 furniture piece: the FURN box as its collider, the model inside it (+z = front, x = long side)"""
    su, h, sv = FURN[name] if rot == 0 else (FURN[name][2], FURN[name][1], FURN[name][0])
    y = k * STOREY
    B().collider(pl.P(u, v, y + h / 2), (su, h, sv))
    fd, walled = _facing(pl, k, u, v, su, sv, rot)
    zf = V((fd[0], 0, -fd[1]))                 # (u, v) direction -> building space
    xa = YV.cross(zf)
    L, Dp = (su, sv) if rot == 0 else (sv, su)
    M = Matrix.Translation(pl.P(u, v, y)) @ Matrix((xa, YV, zf)).transposed().to_4x4()
    with xform(M), quiet():
        FURNITURE.get(name, _plain)(L, h, Dp, walled=walled, seed=seed_of(pl.pid, k, name, u, v), **kw)


def furnishings(pl, skip=()):
    for k, it in pl.items:
        if it[0] in ("f", "x") and it[1] not in skip:
            name, u, v, *rot = it[1:]
            furn(pl, k, name, u, v, rot[0] if rot else 0)


def _plain(L, h, Dp, **kw):
    box("Furniture", (0, h / 2, 0), (L, h, Dp), jitter=0.02)


def _legs(L, Dp, h, r=0.22, inset=0.4, key="Furniture"):
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(key, (sx * (L / 2 - inset), h / 2, sz * (Dp / 2 - inset)), (2 * r, h, 2 * r), jitter=0.02)


@furniture_kind("table")
def _table(L, h, Dp, seed=1, props=True, **kw):
    box("Furniture", (0, h - 0.18, 0), (L, 0.36, Dp), jitter=0.02, seed=seed)
    for sx in (-1, 1):   # trestle legs with feet
        box("Furniture", (sx * (L / 2 - 0.9), (h - 0.36) / 2, 0), (0.45, h - 0.36, 0.5), jitter=0.02)
        box("Furniture", (sx * (L / 2 - 0.9), 0.2, 0), (0.6, 0.4, Dp - 0.6), jitter=0.02)
    box("Furniture", (0, 0.9, 0), (L - 1.8, 0.3, 0.35))
    if props:
        r = random.Random(seed)
        with paint(r.choice((0, 3, 12))):
            cyl("Props", (L * 0.2, h, 0.3), (L * 0.2, h + 0.7, 0.3), 0.45, 0.35, sides=10)        # jug
        with paint(19):
            box("Props", (-L * 0.18, h + 0.04, -0.2), (1.3, 0.08, 0.9), frame(V((math.cos(0.3), 0, math.sin(0.3))), YV))
        cyl("Furniture", (-L * 0.3, h, 0.5), (-L * 0.3, h + 0.12, 0.5), 0.55, sides=12)          # trencher


@furniture_kind("bench")
def _bench(L, h, Dp, **kw):
    box("Furniture", (0, h - 0.15, 0), (L, 0.3, Dp - 0.2), jitter=0.02)
    for sx in (-1, 1):
        box("Furniture", (sx * (L / 2 - 0.6), (h - 0.3) / 2, 0), (0.35, h - 0.3, Dp - 0.4), jitter=0.02)


@furniture_kind("chest")
def _chest(L, h, Dp, seed=1, **kw):
    box("Furniture", (0, (h - 0.5) / 2, 0), (L - 0.1, h - 0.5, Dp - 0.1), jitter=0.02, seed=seed)
    box("Furniture", (0, h - 0.25, 0), (L, 0.5, Dp), jitter=0.02, chamfer=0.08)
    for x in (-L / 2 + 0.6, L / 2 - 0.6):
        box("Iron", (x, h / 2, Dp / 2 - 0.02), (0.3, h - 0.1, 0.1))
        box("Iron", (x, h - 0.02, 0), (0.3, 0.1, Dp - 0.05))
    box("Iron", (0, h - 0.8, Dp / 2 + 0.02), (0.6, 0.7, 0.1))


@furniture_kind("bed")
def _bed(L, h, Dp, seed=1, cover=7, **kw):
    """5 x 7.5 box bed: the head against the wall (L across, Dp along the bed: the frame turns it lengthwise)"""
    # the piece's +z is away from the wall, so the bed runs along z; L is its width
    box("Furniture", (0, 1.2, 0), (L - 0.2, 0.5, Dp - 0.3), jitter=0.02)
    box("Furniture", (0, 2.4, -Dp / 2 + 0.25), (L, 4.8, 0.5), jitter=0.02, seed=seed)       # headboard
    box("Furniture", (0, 1.3, Dp / 2 - 0.2), (L, 2.6, 0.4), jitter=0.02)                   # footboard
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("Furniture", (sx * (L / 2 - 0.25), 0.5, sz * (Dp / 2 - 0.3)), (0.45, 1.0, 0.45))
    with paint(9):
        blob("Props", (0, 1.85, 0.5), (L / 2 - 0.4, 0.45, Dp / 2 - 1.2), seg=8, rings=4, rough=0.05, seed=seed)
        blob("Props", (0, 2.05, -Dp / 2 + 1.2), (L / 2 - 0.9, 0.4, 0.65), seg=8, rings=4, rough=0.05)
    with paint(cover):
        box("Props", (0, 2.0, 1.0), (L - 0.3, 0.25, Dp / 2 - 0.2), jitter=0.04)


@furniture_kind("wardrobe")
def _wardrobe(L, h, Dp, seed=1, **kw):
    box("Furniture", (0, h / 2 - 0.2, 0), (L - 0.2, h - 0.4, Dp - 0.2), jitter=0.02, seed=seed)
    box("Furniture", (0, h - 0.2, 0), (L, 0.4, Dp), jitter=0.02, chamfer=0.08)
    box("Furniture", (0, 0.25, 0), (L, 0.5, Dp))
    for sx in (-1, 1):
        box("Door", (sx * (L / 4 - 0.05), h / 2, Dp / 2 - 0.05), (L / 2 - 0.3, h - 1.6, 0.15))
        box("Iron", (sx * 0.35, h / 2, Dp / 2 + 0.05), (0.15, 0.6, 0.1))


@furniture_kind("cabinet")
def _cabinet(L, h, Dp, seed=1, drawers=True, **kw):
    """a tall press: drawers below, shelves behind doors above"""
    box("Furniture", (0, h / 2 - 0.2, 0), (L - 0.2, h - 0.4, Dp - 0.2), jitter=0.02, seed=seed)
    box("Furniture", (0, h - 0.2, 0), (L, 0.4, Dp), jitter=0.02, chamfer=0.08)
    n = max(2, int(L / 2.0))
    for i in range(n):
        x = -L / 2 + (i + 0.5) * L / n
        for j in range(2):
            box("Door", (x, 0.9 + j * 1.3, Dp / 2 - 0.05), (L / n - 0.25, 1.1, 0.15))
            box("Iron", (x, 0.9 + j * 1.3, Dp / 2 + 0.06), (0.4, 0.12, 0.1))
    for sx in (-1, 1):
        box("Door", (sx * (L / 4), (3.4 + h - 0.6) / 2, Dp / 2 - 0.05), (L / 2 - 0.3, h - 0.6 - 3.4, 0.15))


@furniture_kind("dresser")
def _dresser(L, h, Dp, seed=1, **kw):
    """the kitchen dresser: a cupboard base, open plate rack above with plates and jugs"""
    box("Furniture", (0, 1.6, 0), (L, 3.2, Dp), jitter=0.02, seed=seed)
    for sx in (-1, 1):
        box("Door", (sx * L / 4, 1.5, Dp / 2 + 0.02), (L / 2 - 0.4, 2.4, 0.15))
    box("Furniture", (0, 3.35, 0), (L + 0.2, 0.3, Dp + 0.2))
    box("Furniture", (0, (3.5 + h) / 2, -Dp / 2 + 0.2), (L, h - 3.5, 0.3))
    for sx in (-1, 1):
        box("Furniture", (sx * (L / 2 - 0.15), (3.5 + h) / 2, -0.4), (0.3, h - 3.5, Dp - 0.8))
    r = random.Random(seed)
    for j, y in enumerate((4.6, 5.9)):
        box("Furniture", (0, y, -0.5), (L - 0.6, 0.2, Dp - 1.2))
        for i in range(int(L / 1.0)):
            x = -L / 2 + 0.7 + i * 1.0
            with paint(r.choice((1, 25, 36, 19))):
                cyl("Props", (x, y + 0.5, -0.9), (x, y + 0.5, -0.75), 0.45, sides=12)
    with paint(0):
        cyl("Props", (-L / 2 + 1.0, 3.5, 0.2), (-L / 2 + 1.0, 4.3, 0.2), 0.4, 0.3, sides=10)


@furniture_kind("shelves")
def _shelves(L, h, Dp, seed=1, goods="loaves", **kw):
    with quiet():
        lv, u_, m_ = shelves((-L / 2, 0, 0), (L / 2, 0, 0), h=h, depth=Dp - 0.2, levels=5)
    box("Furniture", (0, h / 2, -Dp / 2 + 0.1), (L, h, 0.2))
    r = random.Random(seed)
    for y in lv[1:]:
        x = -L / 2 + 0.9
        while x < L / 2 - 0.9:
            if goods == "loaves":
                with paint(r.choice((40, 29, 40, 24))):
                    blob("Props", V((x, y.y + 0.3, 0)), (0.6, 0.34, 0.5), seg=8, rings=4, seed=r.randrange(1 << 20))
                x += r.uniform(1.2, 1.7)
            else:
                jars(V((x, y.y, -0.2)), V((x + 1.6, y.y, -0.2)), n=3, seed=r.randrange(1 << 20))
                x += 2.2


@furniture_kind("counter")
@furniture_kind("counter_s")
def _counter(L, h, Dp, seed=1, **kw):
    """a shop counter: the serving side (+z) panelled, a pot-board behind, wares and the till on top"""
    with quiet():
        counter((-L / 2 + 0.15, 0, 0), (L / 2 - 0.15, 0, 0), h=h, depth=Dp - 0.3)
    r = random.Random(seed)
    with paint(19):
        box("Props", (L * 0.3, h + 0.05, 0), (1.6, 0.1, 1.1), frame(V((1, 0, 0.2)), YV))     # ledger
    box("Furniture", (-L * 0.3, h + 0.5, -0.2), (1.6, 1.0, 1.2), jitter=0.02)                # cash box
    box("Iron", (-L * 0.3, h + 1.02, -0.2), (1.7, 0.08, 0.2))
    for i in range(3):
        with paint(r.choice((40, 29))):
            blob("Props", ((i - 1) * 1.4, h + 0.35, 0.3), (0.6, 0.32, 0.48), seg=8, rings=4, seed=seed + i)


@furniture_kind("desk")
def _desk(L, h, Dp, seed=1, **kw):
    """a clerk's desk: sloped writing board, drawers, inkwell and papers"""
    box("Furniture", (0, h - 0.6, 0), (L, 0.3, Dp), jitter=0.02, seed=seed)
    for sx in (-1, 1):
        box("Furniture", (sx * (L / 2 - 0.9), (h - 0.75) / 2, 0), (1.6, h - 0.75, Dp - 0.2), jitter=0.02)
        for j in range(2):
            box("Door", (sx * (L / 2 - 0.9), 0.7 + j * 0.9, Dp / 2), (1.3, 0.7, 0.12))
    box("Furniture", (0, h - 0.2, -0.3), (L - 1.0, 0.25, Dp - 0.8), frame(V((1, 0, 0)), V((0, 1, 0.25))))
    with paint(19):
        for i in range(3):
            box("Props", (-1.0 + i * 0.9, h + 0.02, 0.2 - 0.1 * i), (0.9, 0.05, 1.2), frame(V((1, 0, 0.1 * i - 0.1)), YV))
    with paint(11):
        cyl("Props", (L / 2 - 1.0, h - 0.45, 0.6), (L / 2 - 1.0, h - 0.05, 0.6), 0.22, sides=8)


@furniture_kind("case")
def _case(L, h, Dp, seed=1, **kw):
    """a glazed display case: a cabinet base, a glass top on oak posts, wares inside"""
    box("Furniture", (0, (h - 1.6) / 2, 0), (L, h - 1.6, Dp), jitter=0.02, seed=seed)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("Furniture", (sx * (L / 2 - 0.15), h - 0.8, sz * (Dp / 2 - 0.15)), (0.3, 1.6, 0.3))
    box("Furniture", (0, h - 0.1, 0), (L, 0.2, Dp))
    B().glass.append(dict(kind="Glass", c=[0, h - 0.8, Dp / 2 - 0.1], size=[L - 0.4, 1.3, 0.06], basis=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))
    r = random.Random(seed)
    for i in range(int(L / 1.3)):
        with paint(r.choice((24, 17, 36, 45, 15))):
            blob("Props", (-L / 2 + 0.8 + i * 1.3, h - 1.45, r.uniform(-0.4, 0.4)), (0.25, 0.15, 0.25), seg=6, rings=3,
                 seed=r.randrange(1 << 20))


@furniture_kind("hearth")
def _hearth(L, h, Dp, seed=1, fire=True, **kw):
    """a hooded fireplace against the wall: stone jambs, an oak bressummer, a plastered hood up to the box top; the
    fire, its light and the pot on a crane"""
    for sx in (-1, 1):
        box("Stone_Hearth", (sx * (L / 2 - 0.7), 2.4, 0), (1.4, 4.8, Dp), jitter=0.03, chamfer=0.1, seed=seed + sx)
    beam("Oak", (-L / 2, 5.3, Dp / 2 - 0.5), (L / 2, 5.3, Dp / 2 - 0.5), 1.0, 1.0)
    box("Plaster_In", (0, (5.8 + h) / 2, -0.2), (L - 0.6, h - 5.8, Dp - 0.4), taper=0.15)
    box("Soot", (0, 2.4, -Dp / 2 + 0.2), (L - 2.8, 4.8, 0.4))
    box("Stone_Hearth", (0, 0.15, 0.2), (L, 0.3, Dp + 0.4), chamfer=0.06)
    if fire:
        for i in range(3):
            beam("Oak", (-1.2 + i * 1.1, 0.45, -0.4 + 0.3 * i), (0.9 - i * 0.5, 0.6, 0.6 - 0.4 * i), 0.4, 0.4)
        B().lights.append(dict(name="HearthFire", kind="Fire", p=[0, 1.2, 0.2], brightness=1.2, range=20, color=(255, 150, 70)))
        B().fx.append(dict(name="Hearth", kind="Fire", p=[0, 1.0, 0.2], n=[0, 0, 1]))
    beam("Iron", (L / 2 - 1.6, 0.3, -0.6), (L / 2 - 1.6, 4.4, -0.6), 0.18, 0.18)
    beam("Iron", (L / 2 - 1.6, 4.2, -0.6), (0.2, 4.2, -0.2), 0.18, 0.18)
    cyl("Iron", (0.2, 1.4, -0.2), (0.2, 2.6, -0.2), 0.7, 0.8, sides=10)


@furniture_kind("oven")
def _oven(L, h, Dp, seed=1, **kw):
    """the bread oven: a brick plinth with the dome on it, the mouth to the front, a peel on the side"""
    box("Brick_Oven", (0, 1.2, 0), (L, 2.4, Dp), jitter=0.01)
    with xform(Matrix.Translation((0, 2.4, 0))):
        dome_oven((0, 0, -0.2), r=min(L, Dp) / 2 - 0.4, yaw=0.0)
    beam("Oak", (L / 2 - 0.3, 0.2, Dp / 2 - 0.4), (L / 2 - 0.3, 5.6, Dp / 2 - 1.2), 0.25, 0.25)
    box("Oak", (L / 2 - 0.3, 5.6, Dp / 2 - 1.3), (0.12, 0.9, 1.0))
    B().lights.append(dict(name="OvenMouth", kind="Fire", p=[0, 3.2, Dp / 2 - 0.6], brightness=1.0, range=16, color=(255, 140, 60)))


@furniture_kind("flour")
def _flour(L, h, Dp, seed=1, **kw):
    """the flour bin: a lidded oak ark, a scoop and a dusting of flour"""
    box("Furniture", (0, (h - 0.4) / 2, 0), (L - 0.2, h - 0.4, Dp - 0.2), jitter=0.02, taper=0.06, seed=seed)
    box("Furniture", (0, h - 0.2, 0), (L, 0.4, Dp), jitter=0.02, chamfer=0.08)
    with paint(41):
        blob("Props", (L / 4, h + 0.05, 0.2), (1.1, 0.12, 0.7), seg=8, rings=3, rough=0.1, seed=seed)


@furniture_kind("kneading")
def _kneading(L, h, Dp, seed=1, **kw):
    """the kneading trough on its table: dough under a cloth, a scraper, flour on the board"""
    _table(L, h - 1.0, Dp, seed=seed, props=False)
    box("Furniture", (0, h - 0.5, 0), (L - 0.8, 1.0, Dp - 0.6), jitter=0.02, taper=0.08)
    with paint(9):
        blob("Props", (-L * 0.15, h + 0.1, 0), (1.6, 0.45, 1.0), seg=8, rings=4, seed=seed)
    with paint(41):
        blob("Props", (L * 0.25, h + 0.0, 0.2), (1.2, 0.1, 0.8), seg=8, rings=3, rough=0.15)


@furniture_kind("sacks")
def _sacks(L, h, Dp, seed=1, **kw):
    r = random.Random(seed)
    for i in range(int(L * Dp / 4.5)):
        x, z = r.uniform(-L / 2 + 0.9, L / 2 - 0.9), r.uniform(-Dp / 2 + 0.9, Dp / 2 - 0.9)
        sack((x, 0.0, z), yaw=r.uniform(0, 3))
    for i in range(2):
        sack((r.uniform(-L / 4, L / 4), 1.6, r.uniform(-Dp / 4, Dp / 4)), yaw=r.uniform(0, 3))


@furniture_kind("anvil")
def _anvil(L, h, Dp, seed=1, **kw):
    cyl("Oak", (0, 0, 0), (0, 1.6, 0), 0.75, 0.7, sides=10, seed=seed)
    box("Iron", (0, 1.9, 0), (1.0, 0.6, 0.7))
    box("Iron", (0, 2.45, 0), (2.0, 0.5, 0.9), taper=0.1)
    prism("Iron", [(1.0, 0.0), (1.0, 0.5), (1.6, 0.35)], 0.5, (0, 2.2, -0.25), Matrix.Identity(3))


@furniture_kind("forge")
def _forge(L, h, Dp, seed=1, **kw):
    """the smith's forge: a brick hearth with a coal bed, the hood up to the stack, the bellows on the side"""
    box("Brick", (0, 1.6, 0), (L, 3.2, Dp), jitter=0.01)
    box("Soot", (0, 3.25, 0.4), (L - 2.0, 0.15, Dp - 2.2))
    with paint(10):
        blob("Props", (0, 3.35, 0.4), (1.4, 0.2, 1.1), seg=8, rings=3, seed=seed)
    box("Brick", (0, h + 3.0, -Dp / 2 + 1.2), (L - 1.0, 6.0, 2.4), taper=0.25)
    for sx in (-1, 1):
        box("Brick", (sx * (L / 2 - 0.4), (3.2 + h) / 2, -Dp / 2 + 1.2), (0.8, h - 3.2, 2.4))
    box("Furniture", (-L / 2 - 0.0, 1.6, Dp / 2 - 1.2), (0.3, 0.3, 0.3))
    B().lights.append(dict(name="ForgeFire", kind="Fire", p=[0, 4.0, 0.4], brightness=1.6, range=22, color=(255, 120, 50)))
    B().fx.append(dict(name="Forge", kind="Fire", p=[0, 3.6, 0.4], n=[0, 1, 0]))


@furniture_kind("trough")
def _trough(L, h, Dp, **kw):
    box("Stone", (0, h / 2, 0), (L, h, Dp), jitter=0.02, chamfer=0.1)
    box("Glass", (0, h - 0.3, 0), (L - 0.8, 0.05, Dp - 0.8))


@furniture_kind("workbench")
def _workbench(L, h, Dp, seed=1, **kw):
    box("Furniture", (0, h - 0.25, 0), (L, 0.5, Dp), jitter=0.02, seed=seed)
    _legs(L, Dp, h - 0.5)
    box("Furniture", (0, 0.6, 0), (L - 0.8, 0.2, Dp - 0.6))
    box("Iron", (L / 2 - 0.6, h + 0.3, Dp / 2 - 0.3), (0.8, 0.6, 0.6))
    for i in range(4):   # tools hanging on a batten behind
        beam("Iron", (-L / 2 + 1.0 + i * 1.2, h + 2.4, -Dp / 2 + 0.2), (-L / 2 + 1.0 + i * 1.2, h + 1.0, -Dp / 2 + 0.25), 0.15, 0.15)
    box("Furniture", (0, h + 2.6, -Dp / 2 + 0.1), (L - 0.6, 0.3, 0.2))


@furniture_kind("rack")
def _rack(L, h, Dp, seed=1, hang="staves", **kw):
    """a standing rack against the wall: staves or kit (Watch), herbs (drying), bolts of cloth"""
    for sx in (-1, 1):
        box("Furniture", (sx * (L / 2 - 0.2), h / 2, 0), (0.4, h, Dp - 0.2), jitter=0.02)
    for y in (1.0, h - 0.6):
        box("Furniture", (0, y, 0), (L, 0.3, Dp - 0.4))
    r = random.Random(seed)
    for i in range(int(L / 0.9) - 1):
        x = -L / 2 + 0.9 + i * 0.9
        if hang == "herbs":
            with paint(r.choice((8, 33, 42, 39))):
                blob("Props", (x, h - 1.6, 0), (0.3, 0.8, 0.3), seg=6, rings=3, seed=i)
        else:
            beam("Oak", (x, 0.9, 0.1), (x + 0.2, h - 0.7, -0.2), 0.18, 0.18)


@furniture_kind("scale")
def _scale(L, h, Dp, seed=1, **kw):
    """the public beam scale: two oak posts and a cross-tree, the iron beam on its pivot, chained pans, weights"""
    for sx in (-1, 1):
        box("Oak", (sx * (L / 2 - 0.4), h / 2, 0), (0.8, h, 0.8), jitter=0.02)
        box("Oak", (sx * (L / 2 - 0.4), 0.3, 0), (1.6, 0.6, Dp - 0.6), jitter=0.02)
        beam("Oak", (sx * (L / 2 - 0.4), 0.6, -1.2), (sx * (L / 2 - 0.4), 2.6, 0), 0.4, 0.4)
        beam("Oak", (sx * (L / 2 - 0.4), 0.6, 1.2), (sx * (L / 2 - 0.4), 2.6, 0), 0.4, 0.4)
    box("Oak", (0, h - 0.4, 0), (L, 0.8, 0.9), jitter=0.02)
    box("Iron", (0, h - 1.6, 0), (0.3, 1.0, 0.3))
    box("Iron", (0, h - 2.2, 0), (L - 1.8, 0.3, 0.3))
    for sx in (-1, 1):
        x = sx * (L / 2 - 1.3)
        for dz in (-0.5, 0.5):
            beam("Iron", (x, h - 2.2, 0), (x, 3.2, dz), 0.06, 0.06)
        cyl("Iron", (x, 3.1, 0), (x, 3.3, 0), 1.0, sides=12)
    for i, s in enumerate((0.55, 0.45, 0.35)):
        cyl("Iron", (-L / 2 + 1.6 + i * 1.2, 0, Dp / 2 - 0.8), (-L / 2 + 1.6 + i * 1.2, s * 2, Dp / 2 - 0.8), s, sides=10)


@furniture_kind("loom")
def _loom(L, h, Dp, seed=1, **kw):
    """a floor loom: four posts, cloth and warp beams, the warp threads, a bench"""
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("Oak", (sx * (L / 2 - 0.3), h / 2, sz * (Dp / 2 - 0.3)), (0.5, h, 0.5), jitter=0.02)
        beam("Oak", (sx * (L / 2 - 0.3), h - 0.3, -Dp / 2), (sx * (L / 2 - 0.3), h - 0.3, Dp / 2), 0.45, 0.45)
    for z, y in ((-Dp / 2 + 0.6, 2.4), (Dp / 2 - 0.9, 3.0)):
        cyl("Oak", (-L / 2 + 0.6, y, z), (L / 2 - 0.6, y, z), 0.3, sides=8)
    with paint(1):
        box("Props", (0, 2.7, 0), (L - 1.6, 0.06, Dp - 1.6), frame(V((1, 0, 0)), V((0, 1, 0.12))))
    with paint(2):
        box("Props", (0, 3.0, Dp / 2 - 1.4), (L - 1.8, 0.1, 1.0))
    box("Oak", (0, 4.6, 0.2), (L - 0.8, 1.6, 0.25))   # beater
    box("Furniture", (0, 1.0, Dp / 2 - 0.4), (L - 2.0, 0.3, 0.6))


def lamp(name, p, chain=2.6):
    """a hanging lantern on a chain (the Lantern unit carries its light), p in building space at the lantern"""
    q = V(p)
    beam("Iron", q + V((0, 1.9, 0)), q + V((0, 1.9 + chain, 0)), 0.08, 0.08)
    place("Lantern", _lantern, q, Matrix.Identity(3))


def room_lamps(pl, rooms=None, brightness=0.8):
    """one hanging lantern over each designed room, 3 below its ceiling"""
    for (k, name, (u0, u1, v0, v1)) in pl.plan.get("rooms", []):
        if rooms is not None and name not in rooms:
            continue
        top = min(pl.H, (k + 1) * STOREY) if k >= 0 else -SLAB
        lamp(f"{pl.pid}.{name}", pl.P((u0 + u1) / 2, (v0 + v1) / 2, top - 4.5), chain=2.6)


# ------------------------------------------------------------------ the shell
def roof6(pl, cover, pitch=None, hip=(0.0, 0.0), gable=("plaster", "plaster"), eave=1.8, verge=1.4, seed=11, e=0.0, lean=0.0):
    """the roof over the r6 footprint (outer faces + e), ridge along the long side, from the wall plate at H + 1"""
    pitch = pitch or (50.0 if cover == "thatch" else 45.0)
    axis = "x" if pl.W >= pl.D else "z"
    return roof(-pl.hu - e, pl.hu + e, -pl.hd - e, pl.hd + e, pl.H + SLAB, pitch=pitch, axis=axis, eave=eave, verge=verge,
                cover_kind=cover, hip=hip, gable=gable, seed=seed, lean=lean)


def tie_beams(pl, n=2, key="Oak_Roof"):
    y = pl.H + SLAB + 0.5
    if pl.W >= pl.D:
        for i in range(n):
            x = -pl.hu + pl.W * (i + 1) / (n + 1)
            beam(key, (x, y, -pl.hd), (x, y, pl.hd), 0.9, 1.0)
    else:
        for i in range(n):
            z = -pl.hd + pl.D * (i + 1) / (n + 1)
            beam(key, (-pl.hu, y, z), (pl.hu, y, z), 0.9, 1.0)


def base_level(pl, w, ext=1.2):
    """the lowest ground under wall w (building space) minus ext: where the masonry starts"""
    g = B().ground
    lo = min(g(*_xz(wp(w, w["L"] * i / 10, 0, w["t"] / 2 + 0.3))) for i in range(11))
    return min(lo, 0.0) - ext


def skirting(pl, k, key="Oak", h=0.6, t=0.25):
    """a skirting board along the inner faces of storey k (it hides the floor-to-wall joint); broken at every
    opening that reaches the floor and at the stair wells' edges; visual only (0.25 proud of the wall)"""
    y = k * STOREY + h / 2
    gaps = {sd: [] for sd in ("front", "back", "left", "right")}
    for (sd, s_, kind, kk) in pl.plan["openings"]:
        if kk == k and kind in ("door", "double", "bay", "loft"):
            dw = OPENING[kind][0]
            gaps[sd].append(pl.side_point(sd, s_))
            gaps[sd][-1] = (gaps[sd][-1], dw / 2 + 0.4)
    for w_ in pl.wells(k):
        for sd in gaps:
            gaps[sd].append((((w_[0] + w_[1]) / 2, (w_[2] + w_[3]) / 2), None, w_))
    runs = (("front", (pl.iu0, pl.iv0), (pl.iu1, pl.iv0), (0, 1)), ("back", (pl.iu0, pl.iv1), (pl.iu1, pl.iv1), (0, -1)),
            ("left", (pl.iu0, pl.iv0), (pl.iu0, pl.iv1), (1, 0)), ("right", (pl.iu1, pl.iv0), (pl.iu1, pl.iv1), (-1, 0)))
    for sd, a, b, n in runs:
        along_u = a[1] == b[1]
        lo, hi = (a[0], b[0]) if along_u else (a[1], b[1])
        cuts = []
        for g in gaps[sd]:
            if len(g) == 3:   # a well touching this face
                w_ = g[2]
                if along_u and min(abs(w_[2] - a[1]), abs(w_[3] - a[1])) < 0.8:
                    cuts.append((w_[0], w_[1]))
                elif not along_u and min(abs(w_[0] - a[0]), abs(w_[1] - a[0])) < 0.8:
                    cuts.append((w_[2], w_[3]))
            else:
                (cu, cv), hw = g
                c = cu if along_u else cv
                cuts.append((c - hw, c + hw))
        segs = [(lo, hi)]
        for c0, c1 in cuts:
            segs = [(x, y_) for s0, s1 in segs for x, y_ in ((s0, min(s1, c0)), (max(s0, c1), s1)) if y_ - x > 0.4]
        for x0, x1 in segs:
            if along_u:
                c = pl.P((x0 + x1) / 2, a[1] + n[1] * t / 2, y)
                box(key, c, (x1 - x0, h, t), jitter=0.01)
            else:
                c = pl.P(a[0] + n[0] * t / 2, (x0 + x1) / 2, y)
                box(key, c, (t, h, x1 - x0), jitter=0.01)


def interior(pl, ground="flags", along="x", stair_key="Boards_Stair", lamps=True, skip=()):
    """everything inside the shell from the plan: floors, wells and rails, stairs, partitions, furniture, lanterns"""
    for k in range(pl.full):
        floor(pl, k, ground=ground, along=along, seed=seed_of(pl.pid, k))
        skirting(pl, k)
        if k > 0:
            rails(pl, k)
    if pl.wells(0):
        rails(pl, 0)
    stairs(pl, key=stair_key)
    partitions(pl)
    furnishings(pl, skip=skip)
    if lamps:
        room_lamps(pl)


# ------------------------------------------------------------------ the shell, storey by storey
SIDES = ("front", "right", "back", "left")


def storeys(pl, style, e=0.4, doors=None, seed=1, lights=2, bars=False, arched=0.0, sides=SIDES, close=(), steps=True,
            inner="Plaster_In", quoin=True, extra_ops=None, top=None, key="Stone", dkey="Ashlar", jettied=()):
    """the outer walls storey by storey: style[k] = 'rubble' | 'ashlar' | 'render' | 'brick' | 'frame' (or a function
    (side) -> style). Masonry is thickened outward by e; framing stands on the r6 line (t 1.4) between the side walls.
    The plan's openings are cut and filled (doors keyed by (side, s)); extra_ops[(side, k)] adds openings."""
    out = {}
    extra_ops = extra_ops or {}
    for k in range(pl.full):
        y0 = k * STOREY
        y1 = (top if top is not None else pl.H + SLAB) if k == pl.full - 1 else (k + 1) * STOREY + 0.6
        for side in sides:
            s_ = style(side, k) if callable(style) else (style[k] if k < len(style) else None)
            if s_ is None:
                continue
            masonry = s_ != "frame"
            walls = pl.walls(e if masonry else 0.0)
            w = walls[side]
            ops = pl.ops(side, w, k) + list(extra_ops.get((side, k), ()))
            lo = base_level(pl, w) if k == 0 else y0
            if (side, k) in jettied or (k == 0 and side in jettied):   # the storey above oversails: stop at its floor
                y1 = (k + 1) * STOREY
            if masonry:
                stone_storey(w, lo, y1, ops, style=s_, key="Brick" if s_ == "brick" else key, dkey=dkey,
                             seed=seed_of(seed, side, k), phase=k + (side in ("left", "right")),
                             quoin=(quoin, quoin) if s_ != "brick" else (False, False), inner=inner)
            else:
                trim = (WALL_T, WALL_T) if side in ("left", "right") else (0.0, 0.0)
                if k == 0:   # a framed ground storey sits on a rubble sill wall
                    stone_face("Stone", w, w["t"] / 2 - 0.05, trim[0], w["L"] - trim[1], lo, 1.6,
                               holes=[(o["u0"], o["u1"], -9, 9) for o in ops if o["v0"] < 1.0], seed=seed_of(seed, side),
                               course=(0.8, 1.1))
                    wall_colliders(w, lo, 1.6, [(o["u0"], o["u1"], -9, 9) for o in ops if o["v0"] < 1.0], trim[0],
                                   w["L"] - trim[1])
                frame_storey(w, max(y0, 1.6) if k == 0 else y0 + 0.6, y1, ops, trim=trim, rail=0.38,
                             close=(side, k) in close or side in close, braces=(side, k) not in close and side not in close)
            fill(w, [o for o in ops if o.get("r6") in ("window", "door", "double", "loft", "bay")], doors, lights=lights,
                 bars=bars if not callable(bars) else bars(side, k), arched=arched)
            if k == 0 and steps:
                for o in ops:
                    if o.get("r6") in ("door", "double") and o["v0"] < 1.0:
                        steps_out(w, (o["u0"] + o["u1"]) / 2, o["u1"] - o["u0"])
            out[(side, k)] = w
    return out


# ------------------------------------------------------------------ dressing: wall pieces, hangings, rugs
def wall_frame(pl, side, u_or_v, y, out=0.0):
    """(origin, along, inward normal) on the inner face of an outer wall at a position along it (building space)"""
    if side == "front":
        return pl.P(u_or_v, pl.iv0 + out, y), V((1, 0, 0)), V((0, 0, -1))
    if side == "back":
        return pl.P(u_or_v, pl.iv1 - out, y), V((1, 0, 0)), V((0, 0, 1))
    if side == "left":
        return pl.P(pl.iu0 + out, u_or_v, y), V((0, 0, 1)), V((1, 0, 0))
    return pl.P(pl.iu1 - out, u_or_v, y), V((0, 0, 1)), V((-1, 0, 0))


def wall_shelf(pl, k, side, at, L=5.0, y=6.4, goods="crocks", seed=1):
    """a plank shelf on two brackets against an outer wall's inner face, above head height, with its goods"""
    o, a, n = wall_frame(pl, side, at, k * STOREY + y)
    m = Matrix((a, YV, n)).transposed()
    box("Boards", o + n * 0.6, (L, 0.25, 1.2), m, jitter=0.02, seed=seed)
    for s in (-1, 1):
        prism("Oak", [(0.0, 0.0), (0.0, -1.0), (1.0, 0.0)], 0.3, o + a * s * (L / 2 - 0.5) - YV * 0.12, Matrix((n, YV, n.cross(YV))).transposed())
    r = random.Random(seed)
    x = -L / 2 + 0.6
    while x < L / 2 - 0.5:
        q = o + n * 0.6 + a * x + YV * 0.12
        if goods == "crocks":
            hh = r.uniform(0.7, 1.2)
            with paint(r.choice((0, 3, 12, 22, 30))):
                cyl("Props", q, q + YV * hh, r.uniform(0.3, 0.42), r.uniform(0.22, 0.3), sides=8)
            x += r.uniform(0.9, 1.2)
        elif goods == "books":
            hh = r.uniform(0.9, 1.3)
            with paint(r.choice((18, 20, 26, 27, 37, 28))):
                box("Props", q + YV * (hh / 2), (0.3, hh, 0.9), m)
            x += r.uniform(0.32, 0.4)
        elif goods == "bolts":   # rolled cloth
            with paint(r.choice((2, 7, 9, 14, 15, 26, 34))):
                cyl("Props", q + YV * 0.4 - n * 0.4, q + YV * 0.4 + n * 0.4, 0.38, sides=8)
            x += 0.85
        else:
            x += 1.0


def peg_rail(pl, k, side, at, L=6.0, y=6.2, items=("cloak", "basket", "pan"), seed=1):
    """a peg rail on the wall with things hung from it"""
    o, a, n = wall_frame(pl, side, at, k * STOREY + y)
    m = Matrix((a, YV, n)).transposed()
    box("Oak", o + n * 0.15, (L, 0.45, 0.3), m, jitter=0.02, seed=seed)
    r = random.Random(seed)
    for i, it in enumerate(items):
        x = -L / 2 + (i + 0.5) * L / len(items)
        q = o + n * 0.35 + a * x
        cyl("Oak", q - n * 0.2, q + n * 0.2, 0.08, sides=5)
        if it == "cloak":
            with paint(r.choice((2, 26, 27, 18))):
                blob("Props", q + n * 0.25 - YV * 1.7, (0.8, 1.6, 0.25), seg=8, rings=4, seed=seed + i)
        elif it == "basket":
            with paint(13):
                cyl("Props", q + n * 0.6 - YV * 1.3, q + n * 0.6 - YV * 0.4, 0.55, 0.7, sides=10)
        elif it == "pan":
            cyl("Iron", q + n * 0.2 - YV * 1.3, q + n * 0.35 - YV * 1.3, 0.75, sides=12)
            beam("Iron", q + n * 0.2 - YV * 0.6, q + n * 0.25, 0.1, 0.1)
        elif it == "herbs":
            with paint(r.choice((8, 33, 42, 39))):
                blob("Props", q + n * 0.25 - YV * 0.9, (0.35, 0.9, 0.3), seg=6, rings=3, seed=seed + i)
        elif it == "tools":
            beam("Iron", q + n * 0.2, q + n * 0.2 - YV * 2.2, 0.15, 0.15)


def hanging(p, kind="herbs", seed=1):
    """a bunch hung from a beam: herbs, onions, a ham, a cloth bundle (p at the beam's underside)"""
    q = V(p)
    cyl("Iron", q, q - YV * 0.7, 0.05, sides=4)
    r = random.Random(seed)
    cell = {"herbs": r.choice((8, 33, 42, 39)), "onions": 6, "ham": 40, "cloth": 9}[kind]
    with paint(cell):
        blob("Props", q - YV * 1.5, (0.45, 0.85, 0.45), seg=6, rings=4, seed=seed)


def rug(pl, k, u, v, L, D_, cell=7, yaw=0.0):
    """a woven rug flat on the floor (no collider: it is walked on)"""
    with paint(cell):
        box("Props", pl.P(u, v, k * STOREY + 0.05), (L, 0.1, D_), Matrix.Rotation(yaw, 3, "Y"))
    with paint(cell + 1 if cell < 63 else cell):
        box("Props", pl.P(u, v, k * STOREY + 0.07), (L - 1.0, 0.1, D_ - 1.0), Matrix.Rotation(yaw, 3, "Y"))


def gable_chimney(pl, side, at, w=4.0, e=0.4, out=1.2, top=None, key="Stone_Chimney", style="rubble", pots=2, seed=5, y0=None):
    """a stack built into an outer wall (inner face flush with the r6 inner face), standing `out` proud of the
    thickened wall, from below the ground to `top`"""
    t = WALL_T + e
    if side in ("left", "right"):
        s = -1 if side == "left" else 1
        x_in = s * (pl.hu - WALL_T)
        x_out = s * (pl.hu + e + out)
        z0, z1 = pl.hd - (at + w / 2), pl.hd - (at - w / 2)
        x0, x1 = sorted((x_in, x_out))
    else:
        s = 1 if side == "front" else -1
        z_in = s * (pl.hd - WALL_T)
        z_out = s * (pl.hd + e + out)
        z0, z1 = sorted((z_in, z_out))
        x0, x1 = at - w / 2, at + w / 2
    lo = y0 if y0 is not None else min(B().ground((x0 + x1) / 2, (z0 + z1) / 2), 0.0) - 1.2
    return chimney(x0, x1, z0, z1, lo, top if top is not None else pl.H + 14.0, key=key, style=style, pots=pots, seed=seed)


def slits(w, us, v0, v1, width=0.7):
    """blind air slits in a masonry face (dark recesses, no hole: the wall stays solid)"""
    for u in us:
        box("Soot", wp(w, u, (v0 + v1) / 2, w["t"] / 2 - 0.15), (width, v1 - v0, 0.4), wbasis(w))
        box("Ashlar", wp(w, u, v1 + 0.3, w["t"] / 2 + 0.05), (width + 1.0, 0.6, 0.5), wbasis(w), chamfer=0.06)
        box("Ashlar", wp(w, u, v0 - 0.3, w["t"] / 2 + 0.05), (width + 1.0, 0.6, 0.5), wbasis(w), chamfer=0.06)
