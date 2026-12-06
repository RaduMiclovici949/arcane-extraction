# r6 review cameras (exec'd by scene.py --r6): name -> (eye, at, fov[, plot id for building-local coordinates][, opts])
# Building space: x = r6 u, +z = the street front, y up from the ground floor. Interior eyes stand where the
# third-person camera sits (about 10 over the floor, a few studs behind the avatar) or at eye height (5).
G = lambda x, z, dy: (x, float(R6M.height(x, z)) + dy, z)
IN = {"lamp": 260}
VIEWS.update({
    # ---- P04 Bakery (30 x 44, the market gable) and its oven house in the yard (the oven house sits 49 behind)
    "P04_market": ((-34.0, 16.0, 62.0), (0.0, 18.0, 4.0), 48, "P04"),
    "P04_front": ((10.0, 7.0, 40.0), (-2.0, 11.0, 18.0), 60, "P04"),
    "P04_west": ((-52.0, 22.0, -10.0), (-10.0, 14.0, -6.0), 50, "P04"),
    "P04_yard": ((-12.0, 22.0, -26.0), (4.0, 8.0, -46.0), 58, "P04"),
    "P04_shop": ((10.0, 10.0, 18.0), (-6.0, 3.0, 4.0), 78, "P04", IN),
    "P04_shop_eye": ((-8.0, 5.0, 16.0), (6.0, 4.0, 2.0), 74, "P04", IN),
    "P04_bakehouse": ((10.0, 10.0, -4.0), (-6.0, 3.0, -16.0), 78, "P04", IN),
    "P04_stair": ((0.0, 10.0, -14.0), (-10.0, 9.0, 0.0), 78, "P04", IN),
    "P04_agnes": ((8.0, 24.0, 18.0), (-8.0, 15.0, 8.0), 78, "P04", IN),
    "P04_store": ((8.0, 24.0, -6.0), (-6.0, 15.0, -16.0), 78, "P04", IN),
    "P04_oven_in": ((-6.0, 14.0, -41.0), (8.0, 6.0, -55.0), 78, "P04", IN),
    "P04_garret": ((6.0, 24.0, -42.0), (-8.0, 18.0, -54.0), 80, "P04", IN),
    # ---- the village core as one place (world studs)
    "core_aerial": ((60.0, 170.0, -90.0), (180.0, 40.0, -250.0), 50),
    "core_aerial_e": ((340.0, 150.0, -150.0), (180.0, 40.0, -260.0), 50),
    "market_walk": (G(214.0, -262.0, 8.0), G(190.0, -276.0, 12.0), 64),
})
# ---- one street-side 3/4 exterior and one ground-floor interior per plot (building space)
for _pid, _p in R6M.PLOTS.items():
    _W, _D = _p["W"], _p["D"]
    _r = max(_W, _D)
    _others = {"hide": ["B_" + q for q in R6M.PLOTS if q != _pid]}   # the building alone on its graded plot
    _hy = 14.0 * _p["n"]   # frame the whole height, roof included
    VIEWS.setdefault(_pid + "_ext", ((-0.9 * _W - 8.0, 14.0 + 0.6 * _hy, _D / 2 + 1.5 * _r + _hy * 0.5), (0.0, 0.55 * _hy + 4.0, 0.0), 52, _pid, _others))
    VIEWS.setdefault(_pid + "_back", ((0.9 * _W + 8.0, 14.0 + 0.6 * _hy, -_D / 2 - 1.5 * _r - _hy * 0.5), (0.0, 0.55 * _hy + 4.0, 0.0), 52, _pid, _others))
    VIEWS.setdefault(_pid + "_in", ((_W / 2 - 4.0, 9.5, _D / 2 - 4.0), (-_W / 4, 3.0, -_D / 4), 80, _pid, IN))
    VIEWS.setdefault(_pid + "_up", ((_W / 2 - 4.0, 23.5, _D / 2 - 4.0), (-_W / 4, 17.0, -_D / 4), 80, _pid, IN))
# ---- the site (world studs): the square, the market terrace and its steps, the yards
VIEWS.update({
    "sq_well": (G(96.0, -214.0, 12.0), G(64.0, -190.0, 4.0), 60),
    "sq_hatch": (G(96.0, -176.0, 10.0), G(80.0, -198.0, 0.0), 60),
    "mk_steps": (G(252.0, -186.0, 9.0), G(232.0, -202.0, 6.0), 64),
    "mk_stalls": (G(194.0, -266.0, 10.0), G(182.0, -240.0, 2.0), 64),
    "mk_belvedere": (G(250.0, -214.0, 7.0), G(236.0, -180.0, 0.0), 62),
    "townhall_arch": (G(250.0, -224.0, 8.0), G(266.0, -238.0, 12.0), 64),
    "yard_bakery": (G(176.0, -318.0, 14.0), G(198.0, -330.0, 2.0), 66),
    "yard_linen": (G(238.0, -314.0, 14.0), G(222.0, -340.0, 4.0), 66),
    "herb_court": (G(300.0, -270.0, 16.0), G(284.0, -290.0, 2.0), 64),
    "mayor_garden": (G(106.0, -100.0, 14.0), G(80.0, -116.0, 2.0), 64),
})
# ---- underground (world studs; the lantern carried at the eye)
UG = {"lamp": 320, "dark": True, "hide": ["Review", "Terrain", "Site"]}
VIEWS.update({
    "u02_west": ((70.0, 16.0, -196.0), (110.0, 8.0, -204.0), 74, UG),
    "u02_shaft": ((92.0, 12.0, -192.0), (80.0, 26.0, -200.0), 80, UG),
    "u02_door": ((176.0, 18.0, -206.0), (158.0, 12.0, -212.0), 74, UG),
    "u01_work": ((216.0, 33.0, -238.0), (196.0, 27.0, -256.0), 80, UG),
    "u01_flight": ((196.0, 34.0, -244.0), (222.0, 34.0, -250.0), 80, UG),
    "u01_storage": ((214.0, 33.0, -216.0), (198.0, 26.0, -228.0), 80, UG),
    "u01_retreat": ((185.0, 33.0, -230.0), (170.0, 28.0, -219.0), 80, UG),
    "u01_exit": ((166.0, 30.0, -222.0), (160.0, 16.0, -230.0), 80, UG),
    "outfall": ((-14.0, 12.0, -194.0), (-18.0, 10.0, -212.0), 80, UG),
})
VIEWS.update({
    "u02_under_u01": ((214.0, 14.0, -206.0), (190.0, 18.0, -214.0), 78, UG),
    "u02_shaft_up": ((80.0, 9.0, -205.0), (80.0, 34.0, -199.0), 84, UG),
    "u01_branch": ((186.0, 33.0, -240.0), (170.0, 27.0, -252.0), 80, UG),
})
VIEWS.update({
    "u01_arch": ((183.0, 31.0, -227.0), (169.0, 29.0, -219.5), 76, UG),
    "u01_sealed": ((186.0, 31.0, -244.0), (168.0, 29.0, -252.0), 78, UG),
})
