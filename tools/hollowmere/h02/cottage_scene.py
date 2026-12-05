"""Build the H02 cottage in Blender and render the review set.

exec(open(this).read(), {"H02": <tools/hollowmere/h02 dir>, "STAGE": "v001", "OUT": <render dir>, "VIEWS": None | [names],
                         "TEX": None | <texture dir>})
"""
import math
import os

import bpy
from mathutils import Matrix, Vector

LIB = os.path.join(H02, "cottage_lib.py")  # noqa: F821
FURN = os.path.join(H02, "cottage_furniture.py")  # noqa: F821
G = {"LIB": LIB, "FURN": FURN, "STAGE": STAGE}  # noqa: F821
exec(open(os.path.join(H02, "cottage.py")).read(), G)  # noqa: F821
for k in ("PAL_N", "PALETTE"):
    G[k] = G["_g"][k]
S = G["S"] if "S" in G else 0.28
S = 0.28

if bpy.context.window:  # live Blender (MCP): a scene of its own
    scene = bpy.data.scenes.get("Hollowmere_H02_Cottage") or bpy.data.scenes.new("Hollowmere_H02_Cottage")
    bpy.context.window.scene = scene
else:  # background (rebuild.py): no window, build in the startup scene
    scene = bpy.context.scene
    scene.name = "Hollowmere_H02_Cottage"

# ------------------------------------------------------------------ materials
BASE = {  # sRGB placeholders until the texture sets exist (MAT-09 Hollowmere)
    "Stone": ((150, 140, 124), 0.9), "Plaster": ((228, 214, 184), 0.95), "Oak": ((104, 72, 46), 0.75),
    "Boards": ((146, 104, 64), 0.7), "Slate": ((78, 88, 124), 0.55), "Iron": ((48, 46, 48), 0.5),
    "Furniture": ((132, 90, 56), 0.65), "Fabric": ((56, 76, 132), 0.9), "Props": ((178, 96, 64), 0.7),
    "Foliage": ((78, 118, 56), 0.85), "Door": ((112, 76, 46), 0.7), "DoorIron": ((44, 42, 44), 0.5),
    "Glass": ((190, 214, 220), 0.1), "Soot": ((60, 56, 52), 0.95), "Lead": ((112, 116, 122), 0.6),
}
TEXDIR = TEX if "TEX" in dir() else None  # noqa: F821
TEXSET = {"Furniture": "Boards", "Door": "Oak", "DoorIron": "Iron", "Foliage": "Props"}  # 8 texture sets in all


def lin(c):
    return tuple((x / 255) ** 2.2 for x in c) + (1.0,)


def palette_image():
    n, c = G["PAL_N"], 32
    img = bpy.data.images.get("T_Props_Palette") or bpy.data.images.new("T_Props_Palette", n * c, n * c)
    px = [0.0] * (n * c * n * c * 4)
    pal = G["PALETTE"]
    for i in range(n * n):
        col = lin(pal[i]) if i < len(pal) else (1, 0, 1, 1)
        cx, cy = i % n, n - 1 - i // n
        for y in range(cy * c, cy * c + c):
            for x in range(cx * c, cx * c + c):
                k = (y * n * c + x) * 4
                px[k:k + 4] = col
    img.pixels = px
    return img


def material(name):
    mat = bpy.data.materials.get("M_Cottage_" + name) or bpy.data.materials.new("M_Cottage_" + name)
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bs.outputs[0], out.inputs[0])
    col, rough = BASE[name]
    bs.inputs["Base Color"].default_value = lin(col)
    bs.inputs["Roughness"].default_value = rough
    if name in ("Iron", "DoorIron"):
        bs.inputs["Metallic"].default_value = 0.6
    if name == "Glass":
        bs.inputs["Alpha"].default_value = 0.35
        mat.surface_render_method = "BLENDED" if hasattr(mat, "surface_render_method") else None
    if name == "Props" and not (TEXDIR and os.path.exists(os.path.join(TEXDIR, "T_Props_C.png"))):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = palette_image()
        tn.interpolation = "Closest"
        nt.links.new(tn.outputs[0], bs.inputs["Base Color"])
        em = 10  # the flame cell glows a little
    tname = TEXSET.get(name, name)
    tex = TEXDIR and os.path.join(TEXDIR, f"T_{tname}_C.png")
    if tex and os.path.exists(tex):
        img = bpy.data.images.load(tex, check_existing=True)
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        nt.links.new(tn.outputs[0], bs.inputs["Base Color"])
        nrm = os.path.join(TEXDIR, f"T_{tname}_N.png")
        if os.path.exists(nrm):
            ni = bpy.data.images.load(nrm, check_existing=True)
            ni.colorspace_settings.name = "Non-Color"
            nn = nt.nodes.new("ShaderNodeTexImage")
            nn.image = ni
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(nn.outputs[0], nm.inputs["Color"])
            nt.links.new(nm.outputs[0], bs.inputs["Normal"])
        rr = os.path.join(TEXDIR, f"T_{tname}_R.png")
        if os.path.exists(rr):
            ri = bpy.data.images.load(rr, check_existing=True)
            ri.colorspace_settings.name = "Non-Color"
            rn = nt.nodes.new("ShaderNodeTexImage")
            rn.image = ri
            nt.links.new(rn.outputs[0], bs.inputs["Roughness"])
        mm = os.path.join(TEXDIR, f"T_{tname}_M.png")
        if os.path.exists(mm):
            mi = bpy.data.images.load(mm, check_existing=True)
            mi.colorspace_settings.name = "Non-Color"
            mn = nt.nodes.new("ShaderNodeTexImage")
            mn.image = mi
            nt.links.new(mn.outputs[0], bs.inputs["Metallic"])
        if tname == "Props":
            tn.interpolation = "Closest"
    return mat


MATS = {k: material(k) for k in BASE}
# no bevel on Props: the small props are already rounded, and a bevel there sextupled their triangles
# (v002-v005 were built with this, applied as a source patch at run time; now part of the recipe)
BEVELS = {"Stone": 0.12, "Oak": 0.07, "Boards": 0.03, "Furniture": 0.05, "Door": 0.04, "Plaster": 0.05, "Soot": 0.08}

# objects into this scene
col_name = "H02_Cottage"
made = G["build_objects"](MATS, BEVELS, col_name)
col = bpy.data.collections[col_name]
for c in list(scene.collection.children):
    if c.name not in (col_name, "H02_Review"):
        scene.collection.children.unlink(c)
if col.name not in scene.collection.children:
    scene.collection.children.link(col)

# review-only collection: glass, ground disc, lights
rev = bpy.data.collections.get("H02_Review") or bpy.data.collections.new("H02_Review")
if rev.name not in scene.collection.children:
    scene.collection.children.link(rev)
for ob in list(rev.objects):
    bpy.data.objects.remove(ob, do_unlink=True)


def to_b(p):
    return Vector((p[0] * S, -p[2] * S, p[1] * S))


for i, g in enumerate(G["GLASS"]):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.active_object
    for c in ob.users_collection:
        c.objects.unlink(ob)
    rev.objects.link(ob)
    ob.name = f"REV_Glass_{i}"
    m3 = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))) @ g["basis"]
    ob.matrix_world = Matrix.Translation(to_b(g["c"])) @ m3.to_4x4() @ Matrix.Diagonal((g["size"][0] * S, g["size"][1] * S, g["size"][2] * S, 1))
    ob.data.materials.append(MATS["Glass"])

bpy.ops.mesh.primitive_circle_add(vertices=64, radius=26, fill_type="NGON", location=(0, 0, -0.06))
ground = bpy.context.active_object
for c in ground.users_collection:
    c.objects.unlink(ground)
rev.objects.link(ground)
ground.name = "REV_Ground"
gm = bpy.data.materials.get("M_Rev_Ground") or bpy.data.materials.new("M_Rev_Ground")
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((86, 112, 60))
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
ground.data.materials.append(gm)


def light(name, kind, loc, energy, color=(1, 1, 1), rot=None, size=None):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if size is not None and hasattr(ld, "shadow_soft_size"):
        ld.shadow_soft_size = size
    ob = bpy.data.objects.new(name, ld)
    rev.objects.link(ob)
    ob.location = loc
    if rot:
        ob.rotation_euler = rot
    return ob


light("REV_Sun", "SUN", (0, 0, 20), 4.2, (1.0, 0.93, 0.82), rot=(math.radians(52), 0, math.radians(-38)), size=0.02)
# v006 (GS-02): warm but not orange, localized; the hall is lit by the fire and the windows, not flooded
fire = light("REV_Hearth", "POINT", tuple(to_b((-13.0, 2.0, 0))), 120, (1.0, 0.68, 0.45), size=0.2)
light("REV_Candle", "POINT", tuple(to_b((7.4, 3.6, -8.4))), 12, (1.0, 0.8, 0.6), size=0.05)
light("REV_Lantern", "POINT", tuple(to_b((5.0, 8.0, 12.2))), 22, (1.0, 0.82, 0.62), size=0.05)

world = scene.world or bpy.data.worlds.new("W_H02")
scene.world = world
wt = world.node_tree
for n in list(wt.nodes):
    if n.type not in ("BACKGROUND", "OUTPUT_WORLD"):
        wt.nodes.remove(n)
bg = next(n for n in wt.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.42, 0.58, 0.85, 1)
bg.inputs[1].default_value = 0.9
outw = next(n for n in wt.nodes if n.type == "OUTPUT_WORLD")
if outw.inputs.get("Volume") and outw.inputs["Volume"].is_linked:
    for l in list(outw.inputs["Volume"].links):
        wt.links.remove(l)

try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    pass
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
scene.render.film_transparent = False
try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
except TypeError:
    pass
if hasattr(scene.eevee, "use_shadows"):
    scene.eevee.use_shadows = True
if hasattr(scene.eevee, "use_raytracing"):
    scene.eevee.use_raytracing = True

# ------------------------------------------------------------------ cameras (studs, building space)
VIEWSET = {
    "01_front_three_quarter": ((-30, 9, 44), (-1, 9, 0), 32),
    "02_front": ((0, 7, 52), (0, 12, 0), 35),
    "03_back_three_quarter": ((34, 12, -40), (0, 10, 0), 32),
    "04_chimney_gable": ((-50, 10, -10), (-12, 12, 0), 35),
    "05_aerial": ((38, 58, 52), (0, 6, 0), 32),
    "06_lane_player_eye": ((-20, 5.4, 30), (0, 9, 8), 26),
    "10_hall_to_hearth": ((2.5, 5.2, 7.5), (-13, 4, -1), 18),
    "11_hall_to_door": ((-9.6, 5.4, -7.4), (2, 5, 9), 20),
    "12_hall_roof": ((-1, 4.0, 6.0), (-6.5, 18, -2), 16),
    "13_chamber": ((7.2, 5.2, 8.6), (11, 3, -6), 16),
    "14_door_entering": ((0, 5.4, 18), (0, 5, -4), 22),
    # v006 defect close-ups (founder review 2026-12-05): same views before and after every refinement
    "20_dormer_valley": ((9, 24, 26), (1.5, 17, 9), 30),
    "21_eave_corner": ((24, 10, 22), (15, 13, 11), 30),
    "22_hearth": ((-3.5, 5.0, 3.0), (-14, 3.2, -0.5), 20),
    "23_window_close": ((-9.5, 6.0, 19), (-8.5, 5.4, 11), 30),
    "24_right_side": ((44, 7, 8), (12, 10, 0), 28),
    "25_back": ((-6, 7, -46), (0, 11, 0), 30),
    "26_porch_dormer": ((-9, 15, 24), (-3, 12.5, 11), 30),
    "27_window_inside": ((-8.5, 5.6, 4.5), (-8.5, 5.2, 11), 30),
    "28_hall_wide": ((10.5, 6.0, 7.0), (-10, 4.5, -3), 16),
}
SILHOUETTE = ("01_front_three_quarter", "04_chimney_gable")


def cam(name, eye, at, lens):
    cd = bpy.data.cameras.get("CAM_" + name) or bpy.data.cameras.new("CAM_" + name)
    cd.lens = lens
    cd.clip_start = 0.02
    ob = bpy.data.objects.get("CAM_" + name) or bpy.data.objects.new("CAM_" + name, cd)
    if ob.name not in rev.objects:
        rev.objects.link(ob)
    e, t = to_b(eye), to_b(at)
    ob.location = e
    ob.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
    return ob


os.makedirs(OUT, exist_ok=True)  # noqa: F821
want = VIEWS if "VIEWS" in dir() and VIEWS else list(VIEWSET)  # noqa: F821
done = []
for name in want:
    eye, at, lens = VIEWSET[name]
    scene.camera = cam(name, eye, at, lens)
    scene.render.filepath = os.path.join(OUT, f"{STAGE}_{name}.png")  # noqa: F821
    bpy.ops.render.render(write_still=True)
    done.append(name)

tris = {}
dg = bpy.context.evaluated_depsgraph_get()
for key, ob in made.items():
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    tris[key] = len(me.loop_triangles)
    ev.to_mesh_clear()
print("rendered", done)
print("tris", sum(tris.values()), tris)
