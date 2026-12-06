"""P05 Jeweler on r6 (GDE.Site.H.D01.5 Market Coin Repair Booth): Edmund Gilt (H.N06), works below, lives at the top.

Identity (v002, kept): the tall, narrow, best-secured house on the market: coursed ashlar for three storeys, barred
windows, crow-stepped coped gables under a steep slate roof; on floor 1 a timber oriel (the coin-repair booth and
lookout) juts over the market; the strongroom undercroft shows only as a barred slit at the back and is reached from
inside (trapdoor + ladder).
r6 (A10): 28 x 36 x 3 storeys; the ridge runs back from the market, so the crow-stepped gable faces the market; the
undercroft (13 deep) under the whole plan with the strongroom at the front and the antechamber behind.
"""
TINT = {"Plaster": (226, 220, 204), "Plaster_In": (236, 230, 216)}
b = B()
pl = Plan("P05")
E = 0.6
SW = pl.walls(E)
DOORS = {("front", 14): ("P05.Door", "lockpick"), ("back", 6): ("P05.BackDoor", "lockpick")}
UC = pl.plan["undercroft"]
FLOOR_U = -SLAB - UC["depth"]          # the undercroft floor (-14)


def op_at(side, w, s, v0, v1, width):
    u, v = pl.side_point(side, s)
    q = pl.P(u, v)
    sk = (V((q.x, 0, q.z)) - V((w["o"].x, 0, w["o"].z))).dot(w["u"])
    return dict(u0=sk - width / 2, u1=sk + width / 2, v0=v0, v1=v1, kind="win", r6="window", k=-1, s=s, side=side)


SLIT = op_at("back", SW["back"], (UC["slit"][0] + UC["slit"][1]) / 2, UC["slit"][2], UC["slit"][3], UC["slit"][1] - UC["slit"][0])
# ---- the undercroft walls (rubble, blind but for the slit), then three ashlar storeys on top
for side in SIDES:
    w = SW[side]
    ops = [SLIT] if side == "back" else []
    stone_storey(w, FLOOR_U - 1.6, 0.0, ops, style="rubble", seed=seed_of(50, side), phase=1)
    if ops:
        window(w, SLIT["u0"], SLIT["u1"], SLIT["v0"], SLIT["v1"], lights=1, bars=True)
    for k in range(pl.full):
        y1 = pl.H + SLAB if k == pl.full - 1 else (k + 1) * STOREY + 0.6
        ops = pl.ops(side, w, k)
        stone_storey(w, 0.0 if k == 0 else k * STOREY, y1, ops, style="ashlar", seed=seed_of(51, side, k), phase=k)
        fill(w, ops, DOORS, lights=2, bars=True)
        if k == 0:
            for o in ops:
                if o["r6"] == "door":
                    steps_out(w, (o["u0"] + o["u1"]) / 2, 8.0)
    for y in (STOREY + 0.2, 2 * STOREY + 0.2):
        string_course(w, y)
flags(pl.iu0, pl.iu1, pl.hd - pl.iv1, pl.hd - pl.iv0, FLOOR_U, seed=52)
B().collider((0.0, FLOOR_U - 0.4, pl.hd - (pl.iv0 + pl.iv1) / 2), (pl.iu1 - pl.iu0, 0.8, pl.iv1 - pl.iv0))
# ---- the oriel booth over the market, round the floor-1 front window (the lookout)
fw = SW["front"]
ow_ = next(o for o in pl.ops("front", fw, 1) if o["r6"] == "window")
OU, OW, OP = (ow_["u0"] + ow_["u1"]) / 2, 8.4, 2.8
Y0 = STOREY + 0.4
for uu in (OU - OW / 2 + 0.4, OU, OU + OW / 2 - 0.4):
    prism("Oak", [(0.0, 0.0), (0.0, 0.6), (OP, 0.6), (OP, 0.0)] + [(OP - OP * (1 - math.cos(t)), -3.0 * math.sin(t)) for t in (0.5, 1.0, 1.4)],
          0.7, wp(fw, uu, Y0, fw["t"] / 2), Matrix((fw["n"], YV, fw["n"].cross(YV))).transposed())
box("Oak", wp(fw, OU, Y0 + 0.4, fw["t"] / 2 + OP / 2), (OW + 0.6, 0.8, OP + 0.2), wbasis(fw), jitter=0.02)
for uu in (OU - OW / 2, OU + OW / 2):
    beam("Oak", wp(fw, uu, Y0 + 0.4, fw["t"] / 2 + OP), wp(fw, uu, Y0 + 9.6, fw["t"] / 2 + OP), 0.6, 0.6)
ow = W(wp(fw, OU - OW / 2, 0, fw["t"] / 2 + OP - 0.3), fw["u"], fw["n"], OW, 0.6)
ow["o"] = V((ow["o"].x, 0.0, ow["o"].z))
plaster(ow, [(0.3, OW - 0.3, Y0 + 0.8, Y0 + 2.4)], key="Oak")
window(ow, 0.4, OW - 0.4, Y0 + 2.4, Y0 + 9.0, lights=4, d=0.0)
for s in (-1, 1):
    sw_ = W(wp(fw, OU + s * OW / 2, 0, fw["t"] / 2 + (0 if s > 0 else OP)), fw["n"] * s, fw["u"] * s, OP, 0.6)
    sw_["o"] = V((sw_["o"].x, 0.0, sw_["o"].z))
    plaster(sw_, [(0.0, OP, Y0 + 0.8, Y0 + 2.4)], key="Oak")
    window(sw_, 0.3, OP - 0.3, Y0 + 2.4, Y0 + 9.0, lights=1, d=0.0)
box("Lead", wp(fw, OU, Y0 + 10.6, fw["t"] / 2 + OP / 2 - 0.1), (OW + 1.0, 0.25, OP + 1.4), wbasis(fw) @ Matrix.Rotation(-0.4, 3, "X"))
box("Oak", wp(fw, OU, Y0 + 9.9, fw["t"] / 2 + OP / 2), (OW + 0.6, 0.6, OP + 0.2), wbasis(fw))
# ---- the steep slate roof between crow-stepped coped gables (front to the market, back to the court)
PL = pl.H + SLAB
HS = pl.hu + E
roof(-HS, HS, -pl.hd - E, pl.hd + E, PL, pitch=56, axis="z", eave=1.4, verge=0.0, cover_kind="slate",
     gable=("ashlar", "ashlar"), seed=60, barge=False)
tp = math.tan(math.radians(56))
STEP = 2.2
for zs in (-(pl.hd + E - 1.0), pl.hd + E - 1.0):
    k = 0
    while True:
        xa, xb = HS - k * STEP, HS - (k + 1) * STEP
        if xb < -0.2:
            break
        for sg in (1, -1):
            y_lo = PL + (HS - xa) * tp - 0.8
            y_hi = PL + (HS - xb) * tp + 0.6
            box("Ashlar", (sg * (xa + xb) / 2, (y_lo + y_hi) / 2, zs), (STEP, y_hi - y_lo, 2.0), jitter=0.01, chamfer=0.08,
                seed=seed_of(zs, k, sg))
            box("Ashlar", (sg * (xa + xb) / 2, y_hi + 0.2, zs), (STEP + 0.4, 0.4, 2.4), jitter=0.01, chamfer=0.06)
        k += 1
    box("Ashlar", (0.0, PL + HS * tp + 1.2, zs), (2.4, 2.8, 2.4), chamfer=0.1)
gable_chimney(pl, "left", 26.0, w=4.0, e=E, out=1.0, top=PL + 12.0, style="ashlar", key="Ashlar", seed=61, y0=FLOOR_U - 1.6)
tie_beams(pl, n=3)
# ---- inside: the shop, the booth, Edmund's room, the strongroom
interior(pl, ground="flags", along="z")
wall_shelf(pl, 0, "left", 26.0, L=5.0, goods="crocks", seed=53)
wall_shelf(pl, 1, "left", 14.0, L=5.0, goods="books", seed=54)
peg_rail(pl, 2, "back", -6.0, L=5.0, items=("cloak", "cloak", "basket"), seed=55)
rug(pl, 2, 2.0, 9.0, 8.0, 6.0, cell=26)
rug(pl, 0, 0.0, 10.0, 8.0, 5.0, cell=45)
for i, u in enumerate((-8.0, -3.0, 3.0, 8.0)):   # iron straps across the strongroom ceiling
    beam("Iron", pl.P(u, 1.6, -SLAB - 0.3), pl.P(u, 13.2, -SLAB - 0.3), 0.3, 0.3)
