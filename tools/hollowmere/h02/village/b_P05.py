"""P05 Jeweler (GDE.Site.H.D01.5 Market Coin Repair Booth): Edmund Gilt (H.N06), work below, home on floor 2.

Identity: the tall, narrow, best-secured house on the market. Coursed ashlar on heavy quoins for three storeys, barred
windows, crow-stepped coped side gables under a steep slate roof; on floor 1 a timber oriel (the coin-repair booth and
lookout) juts over the market, reached by an external oak stair up the east flank. The plot falls south, so the
strongroom undercroft shows as a blind, slit-lit basement at the back; it is reached only from inside (trapdoor + ladder).
Building space: x -6..6, z -7.5..7.5 (+z = the market, north). Floor 0 = world 40.2. Floors 0 / 13 / 25; plate 36.
"""
TINT = {"Plaster": (226, 220, 204), "Plaster_In": (236, 230, 216)}
b = B()
SW = rect_walls(-6.0, 6.0, -7.5, 7.5, t=1.8)
PL = 36.0
CARVES = [(-5.0, 5.0, -6.5, 6.5, -9.0)]   # the undercroft below the floor (terrain taken out)

# ---- the ashlar tower-house: three storeys, the undercroft below
fo = [dict(u0=1.6, u1=5.0, v0=0.0, v1=9.0, kind="door"), dict(u0=7.0, u1=10.4, v0=3.2, v1=7.8),
      dict(u0=7.2, u1=10.2, v0=27.6, v1=32.4)]
stone_storey(SW["front"], -10.0, PL, fo, style="ashlar", key="Ashlar", seed=51)
door(SW["front"], 1.6, 5.0, 0.0, 9.0, sid="P05.ShopDoor", arched=1.0)
window(SW["front"], 7.0, 10.4, 3.2, 7.8, lights=2, bars=True)
grille(SW["front"], 7.0, 10.4, 3.2, 7.8, d=0.6)
window(SW["front"], 7.2, 10.2, 27.6, 32.4, lights=2)
steps_out(SW["front"], 3.3, 4.2)
lo = [dict(u0=0.2, u1=3.6, v0=13.0, v1=21.8, kind="door"), dict(u0=9.0, u1=11.4, v0=16.0, v1=20.4), dict(u0=6.0, u1=8.4, v0=27.6, v1=32.0)]
stone_storey(SW["left"], -10.0, PL, lo, style="ashlar", key="Ashlar", seed=52, phase=1)
door(SW["left"], 0.2, 3.6, 13.0, 21.8, sid="P05.BoothDoor", arched=0.0)
window(SW["left"], 9.0, 11.4, 16.0, 20.4, lights=1, bars=True)
window(SW["left"], 6.0, 8.4, 27.6, 32.0, lights=1)
ro = [dict(u0=5.4, u1=7.8, v0=4.0, v1=7.6), dict(u0=5.4, u1=7.8, v0=16.0, v1=20.4), dict(u0=10.0, u1=12.4, v0=27.6, v1=32.0)]
stone_storey(SW["right"], -10.0, PL, ro, style="ashlar", key="Ashlar", seed=53, phase=1)
for o in ro:
    window(SW["right"], o["u0"], o["u1"], o["v0"], o["v1"], lights=1, bars=o["v0"] < 20)
bo = [dict(u0=5.6, u1=6.4, v0=-6.8, v1=-3.4), dict(u0=3.4, u1=8.6, v0=15.6, v1=20.6), dict(u0=4.6, u1=7.4, v0=27.6, v1=32.0)]
stone_storey(SW["back"], -10.0, PL, bo, style="ashlar", key="Ashlar", seed=54)
grille(SW["back"], 5.6, 6.4, -6.8, -3.4, d=0.4, spacing=0.4)                       # the strongroom's slit
window(SW["back"], 3.4, 8.6, 15.6, 20.6, lights=3, bars=True)
window(SW["back"], 4.6, 7.4, 27.6, 32.0, lights=1)
for w in SW.values():
    string_course(w, 12.4)
    string_course(w, 24.4)
b.socket("P05.Undercroft.Slit", tuple(wp(SW["back"], 6.0, -5.0, 1.2)), "window_entry", n=(0, 0, -1), lock="breach")

# ---- ground floor: the shop (jewel case, counter, lockboxes), back room with the trapdoor
flags(-4.2, 4.2, -5.7, 5.7, 0.0, seed=55, holes=[(-3.6, -1.0, -5.4, -3.0)])
counter((-3.8, 0.0, 1.0), (1.6, 0.0, 1.0), h=4.0, depth=1.8)
place("JewelCase", lambda: (box("Furniture", (0, 1.8, 0), (4.2, 3.6, 2.2), jitter=0.02),
                            box("Glass", (0, 3.9, 0), (3.8, 0.6, 1.9)), box("Furniture", (0, 4.25, 0), (4.4, 0.12, 2.4))),
      (2.0, 0.0, 4.2), Matrix.Rotation(-math.pi / 2, 3, "Y"))
b.socket("H.LegacySocket.068", (2.0, 0.0, 4.2), "JewelCase", n=(0, 0, 1))
b.socket("H.N06.work", (-1.2, 0.0, -0.4), "npc", n=(0, 0, 1))
for k, x in enumerate((-3.0, 0.0, 3.0)):
    place("Lockbox", lambda: (box("Furniture", (0, 0.9, 0), (2.2, 1.8, 1.5), jitter=0.02), box("Iron", (0, 1.85, 0), (2.3, 0.2, 1.6)),
                              box("Iron", (-0.7, 0.9, 0.78), (0.25, 1.8, 0.06)), box("Iron", (0.7, 0.9, 0.78), (0.25, 1.8, 0.06)),
                              box("Iron", (0, 1.2, 0.8), (0.5, 0.6, 0.1))),
          (x, 0.0 if k != 1 else 0.0, -5.0), Matrix.Rotation(0.0, 3, "Y"))
    b.socket(("H.LegacySocket.065", "H.LegacySocket.066", "H.LegacySocket.067")[k], (x, 0.0, -5.0), "Lockbox", n=(0, 0, 1))
partition((-4.2, -2.6), (4.2, -2.6), 0.0, 12.2, doors=((5.0, 7.6),))
box("Door", (-2.3, 0.15, -4.2), (2.4, 0.2, 2.2), jitter=0.01)          # the trapdoor, propped
ladder((-2.3, -9.0, -4.8), (-2.3, 0.6, -3.6), width=1.6)
b.socket("P05.Trapdoor", (-2.3, 0.0, -4.2), "underground_entry", restricted=True)
hole1 = stair(3.0, 5.4, 0.0, 13.0, (0, -1), width=2.4, tread=0.85, ceiling=13.0)
boards(-5.1, 5.1, -6.6, 6.6, 13.0, holes=[hole1], along="x", seed=56)

# ---- the undercroft: the ladder (and the breach slit in the back wall) land in the antechamber under the back room;
#      the strongroom proper lies under the shop behind an iron-bound, breach-locked door: barrel vault, the strongbox
flags(-4.2, 4.2, -5.7, 5.7, -9.0, seed=57)
for x in (-4.2, 4.2):
    box("Ashlar_Core", (x * 1.0, -4.6, -0.2), (0.4, 9.2, 0.4))
wv = W((-4.2, 0, -0.2), (1, 0, 0), (0, 0, 1), 8.4, 1.8)
stone_storey(wv, -9.0, 0.0, [dict(u0=3.0, u1=5.6, v0=-9.0, v1=-2.6, kind="door")], style="ashlar", key="Ashlar", quoin=(False, False),
             seed=58)
door(wv, 3.0, 5.6, -9.0, -2.6, sid="P05.StrongroomDoor", arched=0.0, lock="breach")
n = 10
for i in range(n):   # barrel vault (along z) from the side walls
    a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
    p0 = (-4.2 * math.cos(a0), -4.6 + 2.4 * math.sin(a0))
    p1 = (-4.2 * math.cos(a1), -4.6 + 2.4 * math.sin(a1))
    mid = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
    ln = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
    box("Ashlar", (mid[0], mid[1] + 0.3, 2.75), (ln + 0.05, 0.6, 5.9), Matrix.Rotation(ang, 3, "Z"), jitter=0.01, chamfer=0.06)
place("Strongbox", lambda: (box("Iron", (0, 1.3, 0), (3.6, 2.6, 2.2), jitter=0.01), box("Iron", (0, 2.7, 0), (3.8, 0.3, 2.4)),
                            box("Furniture", (0, 1.3, 1.12), (3.0, 1.6, 0.06))),
      (1.0, -9.0, 4.4), Matrix.Rotation(math.pi, 3, "Y"))
b.socket("P05.Strongbox", (1.0, -9.0, 4.4), "container", restricted=True)

# ---- floor 1: the coin-repair booth (front, in the oriel) and the bench room
for k, (x, z) in enumerate(((-3.4, 4.6), (3.6, -1.0), (-3.6, -5.0), (0.4, -5.4))):
    crate((x, 13.0, z), yaw=k * 0.5)
    b.socket(("GDE.Socket.H.D01.05", "GDE.Socket.H.D01.11", "GDE.Socket.H.D01.17", "GDE.Socket.H.D01.23")[k], (x, 13.0, z), "route cache")
table((-0.6, 13.0, 2.0), L=5.0, Wd=2.4, h=3.4)
jars((-2.6, 16.4, 2.0), (1.4, 16.4, 2.0), n=4, seed=51, cells=(17, 4, 24))
b.socket("H.N06.booth", (-0.6, 13.0, 6.4), "npc", n=(0, 0, 1))
hole2 = stair(-2.4, -5.4, 13.0, 25.0, (0, 1), width=2.4, tread=0.9, ceiling=25.0)
boards(-5.1, 5.1, -6.6, 6.6, 25.0, holes=[hole2], along="x", seed=59)
# the oriel: an oak box on brackets over the market (front, centred on u 6), glazed on three sides, lead pent roof
fw = SW["front"]
OU, OW, OP = 6.0, 6.4, 2.6
for uu in (OU - OW / 2 + 0.4, OU, OU + OW / 2 - 0.4):
    prism("Oak", [(0.0, 0.0), (0.0, 0.6), (OP, 0.6), (OP, 0.0)] + [(OP - OP * (1 - math.cos(t)), -2.8 * math.sin(t)) for t in (0.5, 1.0, 1.4)],
          0.7, wp(fw, uu, 13.6, fw["t"] / 2), Matrix((fw["n"], YV, fw["n"].cross(YV))).transposed())
box("Oak", wp(fw, OU, 14.0, fw["t"] / 2 + OP / 2), (OW + 0.6, 0.8, OP + 0.2), wbasis(fw), jitter=0.02)
for uu in (OU - OW / 2, OU + OW / 2):
    beam("Oak", wp(fw, uu, 14.0, fw["t"] / 2 + OP), wp(fw, uu, 22.4, fw["t"] / 2 + OP), 0.6, 0.6)
ow = W(wp(fw, OU - OW / 2, 0, fw["t"] / 2 + OP - 0.3), fw["u"], fw["n"], OW, 0.6)
ow["o"] = V((ow["o"].x, 0.0, ow["o"].z))
plaster(ow, [(0.3, OW - 0.3, 14.4, 15.6)], key="Oak")
window(ow, 0.4, OW - 0.4, 15.6, 21.6, lights=4, d=0.0)
for s in (-1, 1):
    sw_ = W(wp(fw, OU + s * OW / 2, 0, fw["t"] / 2 + (0 if s > 0 else OP)), fw["n"] * s, fw["u"] * s, OP, 0.6)
    sw_["o"] = V((sw_["o"].x, 0.0, sw_["o"].z))
    plaster(sw_, [(0.0, OP, 14.4, 15.6)], key="Oak")
    window(sw_, 0.3, OP - 0.3, 15.6, 21.6, lights=1, d=0.0)
box("Lead", wp(fw, OU, 23.2, fw["t"] / 2 + OP / 2 - 0.1), (OW + 1.0, 0.25, OP + 1.4), wbasis(fw) @ Matrix.Rotation(-0.4, 3, "X"))
box("Oak", wp(fw, OU, 22.5, fw["t"] / 2 + OP / 2), (OW + 0.6, 0.6, OP + 0.2), wbasis(fw))
b.socket("P05.Lookout", tuple(wp(fw, OU, 13.0 + 1.0, fw["t"] / 2 + 1.0)), "vantage", n=(0, 0, 1))

# ---- the external stair up the east flank (building -x) to the booth door
gx = -8.4
y0 = b.ground(gx, 7.0)
hole_x = stair(gx, 7.4, y0, 13.0, (0, -1), width=2.8, tread=0.9, rail=True)
landing_z0 = 7.4 - 0.9 * round(13.0 - y0)
box("Boards_Deck", (gx + 0.4, 12.8, (landing_z0 - 7.5) / 2), (3.8, 0.4, abs(landing_z0 + 7.5)), jitter=0.02)
B().collider((gx + 0.4, 12.6, (landing_z0 - 7.5) / 2), (3.8, 0.8, abs(landing_z0 + 7.5)))
for z in (landing_z0, -7.2, 1.0):
    beam("Oak", (gx - 1.2, b.ground(gx - 1.2, z) - 0.6, z), (gx - 1.2, 12.6, z), 0.8, 0.8)
balustrade((gx - 1.2, 13.0, landing_z0), (gx - 1.2, 13.0, -7.2))

# ---- floor 2: Edmund's rooms
# free floor: x -1.2..4.2 (the stairwell takes the west third), z -5.7..5.7; the stair head lands at the front-west
# corner, so a 2-stud landing stays clear there; the bed runs along the east side, a small table by the hearth
place("Bed", bed_unit, (1.8, 25.0, -1.6), Matrix.Identity(3))
table((2.0, 25.0, 4.6), L=2.4, Wd=1.8, h=3.0)
b.socket("H.N06.home", (0.2, 25.0, 3.0), "npc_home", n=(1, 0, 0))
b.socket("H.N06.bed", (1.8, 25.0, -1.6), "npc_rest")
hearth(SW["right"], 4.0, width=3.4, height=3.8, depth=1.4)

# ---- roof: steep slate, ridge parallel to the market; crow-stepped coped side gables; chimney on the west gable
R = roof(-6.0, 6.0, -7.5, 7.5, PL, pitch=56, axis="x", eave=1.4, verge=0.0, cover_kind="slate", gable=("ashlar", "ashlar"),
         seed=60, barge=False)
tp = math.tan(math.radians(56))
for xs in (-6.0, 6.0):
    k = 0
    while True:
        za, zb = 7.5 - k * 1.5, 7.5 - (k + 1) * 1.5
        if zb < -0.2:
            break
        for sg in (1, -1):
            y_lo = PL + (7.5 - za) * tp - 0.8
            y_hi = PL + (7.5 - zb) * tp + 0.6
            box("Ashlar", (xs - math.copysign(0.9, xs) * 0.0, (y_lo + y_hi) / 2, sg * (za + zb) / 2), (2.0, y_hi - y_lo, 1.5),
                jitter=0.01, chamfer=0.08, seed=seed_of(xs, k, sg))
            box("Ashlar", (xs, y_hi + 0.2, sg * (za + zb) / 2), (2.4, 0.4, 1.8), jitter=0.01, chamfer=0.06)
        k += 1
    box("Ashlar", (xs, PL + 7.5 * tp + 1.0, 0.0), (2.0, 2.4, 2.0), chamfer=0.1)
chimney(4.6, 7.2, -1.4, 1.4, 0.0, PL + 7.5 * tp + 3.0, key="Ashlar", style="ashlar", pots=2, seed=61)
