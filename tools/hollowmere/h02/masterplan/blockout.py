"""H02 masterplan blockout renders: plan massing on the H01v2 terrain (aerial + street level). Review aid only:
massing communicates footprint, height, roof form and annexes per typology; it is not the architecture.

blender -b --factory-startup --python-exit-code 1 -P tools/hollowmere/h02/masterplan/blockout.py -- <repo> <plan.json> <out_dir>
Blender units = studs; Blender (X, Y, Z) = world (x, -z, y).
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
repo, plan_path, out = args[0], args[1], args[2]
os.makedirs(out, exist_ok=True)
L = np.load(os.path.join(repo, "docs/production/hollowmere/H01v2/landscape.npz"), allow_pickle=True)
H, WAT = L["h"], L["water"]
EXT, CELL = int(L["extent"]), int(L["cell"])
plan = json.load(open(plan_path, encoding="utf-8"))
X0, Z0, X1, Z1 = -40, -300, 200, -120

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)


def mat(name, rgb, rough=0.85):
    m = bpy.data.materials.new(name)
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*[c / 255 for c in rgb], 1)
    b.inputs["Roughness"].default_value = rough
    return m


def hgt(x, z):
    fx, fz = (x + EXT) / CELL, (z + EXT) / CELL
    i, j = int(math.floor(fx)), int(math.floor(fz))
    tx, tz = fx - i, fz - j
    a = H[j, i] * (1 - tx) + H[j, i + 1] * tx
    b = H[j + 1, i] * (1 - tx) + H[j + 1, i + 1] * tx
    return float(a * (1 - tz) + b * tz)


def W(x, y, z):
    return Vector((x, -z, y))


def mesh_obj(name, verts, faces, m):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(m)
    bpy.context.collection.objects.link(o)
    return o


# ---- terrain (2-stud grid) with street / square paving painted by vertex material index
M = dict(grass=mat("Grass", (112, 142, 74)), cobble=mat("Cobble", (150, 138, 118)), earth=mat("Earth", (128, 104, 76)),
         water=mat("Water", (70, 120, 130), 0.1), plaster=mat("Plaster", (222, 212, 190)), stone=mat("Stone", (150, 146, 138)),
         slate=mat("Slate", (78, 84, 98)), timber=mat("Timber", (92, 72, 56)), tile=mat("RoofTile", (150, 84, 64)),
         thatch=mat("Thatch", (176, 150, 96)), brick=mat("Brick", (156, 92, 72)), hedge=mat("Hedge", (70, 98, 58)),
         lead=mat("Lead", (110, 114, 120), 0.5))
STEP = 2.0
xs = np.arange(X0, X1 + 0.1, STEP)
zs = np.arange(Z0, Z1 + 0.1, STEP)


def street_d(p, st):
    best = 1e9
    P = st["pts"]
    for i in range(len(P) - 1):
        a, b = np.array(P[i]), np.array(P[i + 1])
        t = np.clip(np.dot(np.array(p) - a, b - a) / max(np.dot(b - a, b - a), 1e-9), 0, 1)
        best = min(best, float(np.linalg.norm(np.array(p) - (a + t * (b - a)))))
    return best


def inside(p, poly):
    x, z = p
    c = False
    for i in range(len(poly)):
        (x1, z1), (x2, z2) = poly[i], poly[(i + 1) % len(poly)]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            c = not c
    return c


sq = plan["square"]
verts, faces, mats = [], [], []
idx = {}
for j, z in enumerate(zs):
    for i, x in enumerate(xs):
        y = hgt(x, z)
        if inside((x, z), sq["poly"]):  # the square: quay at its level west of the quay edge, upper square graded
            (qa, qb) = sq["quay_edge"]
            y = sq["level_quay"] if x < qa[0] + (qb[0] - qa[0]) * (z - qa[1]) / (qb[1] - qa[1]) else max(sq["level_upper"], min(y, 35.0))
        idx[(i, j)] = len(verts)
        verts.append(W(x, y, z))
for j in range(len(zs) - 1):
    for i in range(len(xs) - 1):
        faces.append((idx[(i, j)], idx[(i + 1, j)], idx[(i + 1, j + 1)], idx[(i, j + 1)]))
        cx, cz = xs[i] + STEP / 2, zs[j] + STEP / 2
        k = 0
        if any(inside((cx, cz), o["poly"]) for o in plan.get("open", [sq])):
            k = 1
        else:
            for st in plan["streets"]:
                if street_d((cx, cz), st) < st["half"]:
                    k = 2 if "earth" in st["kind"] else 1
        mats.append(k)
ter = mesh_obj("Terrain", verts, faces, M["grass"])
ter.data.materials.append(M["cobble"])
ter.data.materials.append(M["earth"])
for f, k in zip(ter.data.polygons, mats):
    f.material_index = k
# water plane (H01v2 water level per cell)
wv, wf = [], []
for j in range(len(zs) - 1):
    for i in range(len(xs) - 1):
        x, z = xs[i], zs[j]
        wl = WAT[int(round((z + EXT) / CELL)), int(round((x + EXT) / CELL))]
        if wl > -900:
            n = len(wv)
            wv += [W(x, wl, z), W(x + STEP, wl, z), W(x + STEP, wl, z + STEP), W(x, wl, z + STEP)]
            wf.append((n, n + 1, n + 2, n + 3))
mesh_obj("Water", wv, wf, M["water"])


# ---- massing primitives
def box(name, c, size, yaw, m, y0):
    """c = (x, z) centre, size = (w along frontage, h, d), yaw = plan yaw; y0 = base level."""
    w, h, d = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((w, d, h)), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(m)
    o.matrix_world = Matrix.Translation(W(c[0], y0 + h / 2, c[1])) @ Matrix.Rotation(-yaw, 4, "Z")
    bpy.context.collection.objects.link(o)
    return o


def gable(name, c, w, d, yaw, y0, pitch_deg, m, ridge_along_front=True, over=1.2, hip=False):
    """Gable (or hipped) roof prism over a w x d box top at y0."""
    a, b = (w + 2 * over, d + 2 * over) if ridge_along_front else (d + 2 * over, w + 2 * over)
    rise = (b / 2) * math.tan(math.radians(pitch_deg))
    hw = a / 2 - (b / 2 if hip else 0)
    v = [(-a / 2, -b / 2, 0), (a / 2, -b / 2, 0), (a / 2, b / 2, 0), (-a / 2, b / 2, 0), (-hw, 0, rise), (hw, 0, rise)]
    f = [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4), (3, 2, 1, 0)]
    o = mesh_obj(name, [Vector(p) for p in v], f, m)
    rot = -yaw + (0 if ridge_along_front else math.pi / 2)
    o.matrix_world = Matrix.Translation(W(c[0], y0, c[1])) @ Matrix.Rotation(rot, 4, "Z")
    return o


def local(c, yaw, u, n):
    """offset in plot space: u along the frontage, n out of the door."""
    return (c[0] + math.cos(yaw) * u - math.sin(yaw) * n, c[1] + math.sin(yaw) * u + math.cos(yaw) * n)


STOREY = 9.0
for p in plan["plots"]:
    c, yaw, w, d = p["centre"], p["yaw"], p["w"], p["d"]
    y0 = p["floor_y"]
    fl = p["floors"]
    pid = p["id"]
    plinth = box(f"{pid}_plinth", c, (w + 0.6, 2.0 + p["fill_studs"], d + 0.6), yaw, M["stone"], y0 - 2.0 - p["fill_studs"] + 0.6)
    if pid == "P01":  # Weighhouse island: vaulted stone arcade all round a core, timber-framed hall above, hipped
        # slate roof with a lantern, balcony over the stalls (east). w runs along the door face (west front).
        for side_n in (-1, 1):  # front and back arcades
            for k in range(5):
                u = -w / 2 + 1 + k * (w - 2) / 4
                box(f"{pid}_pier{side_n}{k}", local(c, yaw, u, side_n * (d / 2 - 0.7)), (1.4, 8, 1.4), yaw, M["stone"], y0)
        for side_u in (-1, 1):  # the long flanks
            for k in range(1, 6):
                n = -d / 2 + 0.7 + k * (d - 1.4) / 6
                box(f"{pid}_pierL{side_u}{k}", local(c, yaw, side_u * (w / 2 - 0.7), n), (1.4, 8, 1.4), yaw, M["stone"], y0)
        box(f"{pid}_core", c, (w - 8, 8, d - 10), yaw, M["stone"], y0)
        box(f"{pid}_vault", c, (w, 1.2, d), yaw, M["stone"], y0 + 7.4)
        box(f"{pid}_hall", c, (w - 1, 8, d - 1), yaw, M["plaster"], y0 + 8.6)
        gable(f"{pid}_roof", c, w - 1, d - 1, yaw, y0 + 16.6, 48, M["slate"], ridge_along_front=False, hip=True)
        box(f"{pid}_lantern", c, (3.4, 5, 3.4), yaw, M["timber"], y0 + 16.6 + (w / 2) * math.tan(math.radians(48)) - 2.5)
        box(f"{pid}_balcony", local(c, yaw, 0, -d / 2 - 1.2), (8, 0.6, 2.4), yaw, M["timber"], y0 + 9)
    elif pid == "P02":  # Mayor's House: symmetric stone house, hipped roof, two chimneys, walled garden behind
        box(f"{pid}_body", c, (w, 2 * STOREY, d), yaw, M["stone"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 18, 40, M["slate"], hip=True)
        for u in (-w / 2 + 2.5, w / 2 - 2.5):
            box(f"{pid}_chim{u:.0f}", local(c, yaw, u, -2), (2, 9, 2), yaw, M["stone"], y0 + 18)
        for (u, n, ww, dd) in ((0, -d / 2 - 9, w + 2, 0.8), (-w / 2 - 1, -d / 2 - 4.5, 0.8, 9), (w / 2 + 1, -d / 2 - 4.5, 0.8, 9)):
            box(f"{pid}_wall{u:.0f}{n:.0f}", local(c, yaw, u, n), (ww, 3, dd), yaw, M["stone"], y0 - 1.5)
    elif pid == "P03":  # Watch Post: squat stone lock-up, lean-to slate, lamp post
        box(f"{pid}_body", c, (w, 8, d), yaw, M["stone"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 8, 30, M["slate"])
    elif pid == "P04":  # Bakery: crooked jettied house + domed oven house projecting into the yard
        box(f"{pid}_ground", c, (w, STOREY, d), yaw, M["plaster"], y0)
        up = box(f"{pid}_upper", local(c, yaw, 0, 1.0), (w + 0.6, STOREY - 1, d + 1.5), yaw + 0.03, M["plaster"], y0 + STOREY)
        gable(f"{pid}_roof", local(c, yaw, 0, 1.0), w + 0.6, d + 1.5, yaw + 0.03, y0 + 2 * STOREY - 1, 55, M["tile"], ridge_along_front=False)
        oc = local(c, yaw, -2, -d / 2 - 4)
        box(f"{pid}_ovenhouse", oc, (8, 6, 7), yaw, M["brick"], y0)
        box(f"{pid}_flue", local(c, yaw, -2, -d / 2 - 5), (2, 14, 2), yaw, M["brick"], y0 + 6)
    elif pid == "P05":  # Jeweler: tall narrow stone/timber townhouse, external stair to the first-floor booth
        box(f"{pid}_ground", c, (w, STOREY, d), yaw, M["stone"], y0)
        box(f"{pid}_upper", c, (w, 2 * STOREY, d), yaw, M["plaster"], y0 + STOREY)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 3 * STOREY, 58, M["slate"], ridge_along_front=False)
        box(f"{pid}_stair", local(c, yaw, w / 2 + 1.2, 1), (2.4, STOREY, 7), yaw, M["timber"], y0)
        box(f"{pid}_booth", local(c, yaw, 0, d / 2 + 0.8), (w - 3, 5, 1.8), yaw, M["timber"], y0 + STOREY + 1)
    elif pid == "P06":  # Apothecary: shop with a walled herb courtyard behind and a drying shed
        box(f"{pid}_body", c, (w, 2 * STOREY - 2, d), yaw, M["plaster"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 2 * STOREY - 2, 48, M["thatch"])
        for (u, n, ww, dd) in ((0, -d / 2 - 10, w, 0.8), (-w / 2, -d / 2 - 5, 0.8, 10), (w / 2, -d / 2 - 5, 0.8, 10)):
            box(f"{pid}_cw{u:.0f}{n:.0f}", local(c, yaw, u, n), (ww, 3.5, dd), yaw, M["stone"], y0 - 0.5)
        box(f"{pid}_beds", local(c, yaw, -1, -d / 2 - 5), (w - 5, 1.2, 6), yaw, M["hedge"], y0)
        box(f"{pid}_shed", local(c, yaw, w / 2 - 2.5, -d / 2 - 8), (4, 5, 3), yaw, M["timber"], y0)
    elif pid == "P07":  # Smithy: low stone workshop + open timber forge shelter onto the yard, big chimney
        box(f"{pid}_body", c, (w, 8, d), yaw, M["stone"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 8, 35, M["slate"])
        box(f"{pid}_chim", local(c, yaw, -w / 2 + 2, -2), (3, 14, 3), yaw, M["stone"], y0 + 8)
        box(f"{pid}_shelter", local(c, yaw, -w / 2 - 4, 0), (7, 0.6, d - 2), yaw, M["slate"], y0 + 7)
        for n in (-d / 2 + 2, d / 2 - 2):
            box(f"{pid}_post{n:.0f}", local(c, yaw, -w / 2 - 7, n), (0.8, 7, 0.8), yaw, M["timber"], y0)
    elif pid == "P08":  # Linen Loft: tall three-storey house, jetty, gabled hoist loft to the street
        box(f"{pid}_ground", c, (w, STOREY, d), yaw, M["stone"], y0)
        box(f"{pid}_upper", local(c, yaw, 0, 0.8), (w, 2 * STOREY - 2, d + 1.6), yaw, M["plaster"], y0 + STOREY)
        gable(f"{pid}_roof", local(c, yaw, 0, 0.8), w, d + 1.6, yaw, y0 + 3 * STOREY - 2, 55, M["slate"], ridge_along_front=False)
        box(f"{pid}_hoist", local(c, yaw, 0, d / 2 + 3), (0.8, 0.8, 3), yaw, M["timber"], y0 + 3 * STOREY - 1)
    elif pid == "P09":  # Scalehand Cottage: the H02 cottage typology (one and a half storeys, dormer, stone chimney)
        box(f"{pid}_body", c, (w, 9, d), yaw, M["plaster"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 9, 50, M["slate"])
        box(f"{pid}_chim", local(c, yaw, -w / 2 - 1, 0), (2.6, 22, 5), yaw, M["stone"], y0)
        box(f"{pid}_dormer", local(c, yaw, 0, d / 2 - 1), (5, 5, 4), yaw, M["timber"], y0 + 9)
    elif pid in ("P11", "P12"):  # narrow townhouses: stone ground storey, plastered jetty above, gable to the street
        box(f"{pid}_ground", c, (w, STOREY, d), yaw, M["stone"], y0)
        box(f"{pid}_upper", local(c, yaw, 0, 0.6), (w, STOREY - 1, d + 1.2), yaw, M["plaster"], y0 + STOREY)
        gable(f"{pid}_roof", local(c, yaw, 0, 0.6), w, d + 1.2, yaw, y0 + 2 * STOREY - 1, 52,
              M["slate"] if pid == "P12" else M["tile"], ridge_along_front=pid == "P12")
        box(f"{pid}_chim", local(c, yaw, w / 2 - 1.5, -d / 4), (2, 22, 2), yaw, M["stone"], y0)
    elif pid == "P13":  # bakery granary: blind stone walls, steep roof, hoist beam to the street
        box(f"{pid}_body", c, (w, 2 * STOREY - 2, d), yaw, M["stone"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 2 * STOREY - 2, 56, M["tile"], ridge_along_front=False)
        box(f"{pid}_hoist", local(c, yaw, 0, d / 2 + 1.5), (0.8, 0.8, 3), yaw, M["timber"], y0 + 2 * STOREY - 3)
    elif pid == "P10":  # Town Hall: long stone hall + the Clock Stair tower (D02.5) on the street axis
        box(f"{pid}_body", c, (w, 2 * STOREY, d), yaw, M["stone"], y0)
        gable(f"{pid}_roof", c, w, d, yaw, y0 + 18, 45, M["slate"])
        t = local(c, yaw, 0, d / 2 - 3)
        box(f"{pid}_tower", t, (6, 34, 6), yaw, M["stone"], y0)
        gable(f"{pid}_spire", t, 6, 6, yaw, y0 + 34, 68, M["slate"], over=0.4, hip=True)
    if p.get("base") == "undercroft":  # a lower storey at the back where the ground falls away
        box(f"{pid}_undercroft", local(c, yaw, 0, -d / 4), (w, STOREY, d / 2), yaw, M["stone"], y0 - STOREY)
    if p.get("base") == "podium":  # a stone terrace with steps down to the open space in front of the door
        box(f"{pid}_podium", c, (w + 8, 2.0 + p["fill_studs"], d + 8), yaw, M["stone"], y0 - 2.0 - p["fill_studs"])
        box(f"{pid}_steps", local(c, yaw, 0, d / 2 + 6), (w - 6, 1.2, 4), yaw, M["stone"], y0 - 1.2)
# marks: well, noticeboard, stalls
for mk in plan["marks"]:
    x, z = mk["at"]
    y = hgt(x, z)
    if inside((x, z), sq["poly"]):
        y = max(sq["level_upper"], min(y, 35.0))
    lab = mk["label"]
    if lab == "well":
        box("well", (x, z), (3.4, 2.4, 3.4), 0, M["stone"], y)
        box("well_roof", (x, z), (4.4, 0.6, 4.4), 0.4, M["slate"], y + 5)
        for k, (dx, dz) in enumerate(((-1.4, 0), (1.4, 0))):
            box(f"well_post{k}", (x + dx, z + dz), (0.4, 2.8, 0.4), 0, M["timber"], y + 2.4)
    elif lab.startswith("market stalls"):
        for r, dz in enumerate((-7, 0, 7)):  # three loose rows of awnings on posts, not a grid
            for k in range(3):  # between the Weighhouse arcade (x 128) and the Town Hall steps (x 148)
                sx, sz = x - 5 + k * 5.5 + (r % 2) * 1.5, z + dz + (k - 1) * 0.6
                yy = hgt(sx, sz)
                box(f"stall{r}{k}", (sx, sz), (4.4, 0.4, 3.2), 0.08 * (k - r), M["tile"] if (r + k) % 2 else M["plaster"], yy + 4)
                box(f"stallc{r}{k}", (sx, sz), (3.8, 1.0, 1.4), 0.08 * (k - r), M["timber"], yy)
# the existing Village Bridge (H01v2) for context
box("bridge", (13, -186.5), (42, 1.5, 9), math.radians(-6), M["stone"], 31.0)

# ---- lighting + cameras
sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 4.5
so = bpy.data.objects.new("Sun", sun)
so.rotation_euler = (math.radians(50), 0, math.radians(-35))
bpy.context.collection.objects.link(so)
w = bpy.data.worlds.new("W")
bpy.context.scene.world = w
w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.72, 0.85, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
sc = bpy.context.scene
try:
    sc.render.engine = "BLENDER_EEVEE"
except TypeError:
    pass
sc.render.resolution_x, sc.render.resolution_y = 1600, 1000
sc.view_settings.view_transform = "Standard"
VIEWS = {
    "aerial_sw": ((-50, 150, -90), (105, 38, -212), 42),
    "aerial_ne": ((230, 150, -320), (95, 38, -205), 42),
    "street_bridge": ((14, 37.5, -186), (70, 38, -203), 68),
    "street_square_to_market": ((47, 39.5, -201), (112, 46, -212), 64),
    "market_nw_corner": ((99, 45, -226), (160, 47, -212), 66),
    "market_townhall_steps": ((156, 51, -212), (100, 42, -212), 64),
    "market_ne_to_bakery": ((152, 46.5, -227), (104, 45, -222), 66),
    "belvedere": ((150, 44.5, -191), (104, 43, -218), 64),
}
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
bpy.context.collection.objects.link(cam)
sc.camera = cam
for name, (eye, at, fov) in VIEWS.items():
    e, a = W(*eye), W(*at)
    cam.location = e
    cam.rotation_euler = (a - e).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov)
    if name == "plan_top":
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 150
    else:
        cam.data.type = "PERSP"
    sc.render.filepath = os.path.join(out, f"mp_{name}.png")
    bpy.ops.render.render(write_still=True)
print("BLOCKOUT_DONE", out)
