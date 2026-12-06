"""H02 village core: Blender scene (materials, building objects, instanced units, terrain, review renders).

blender -b --factory-startup --python-exit-code 1 -P tools/hollowmere/h02/village/scene.py -- <repo> <out_dir> <tex_dir>
        [--only P04,P06] [--views name,name] [--no-terrain] [--blend] [--samples N] [--r6]

--r6 (A10 step 6): the detailed architecture on the approved r6 spatial layout. Plots, plans, grading, sockets and air
come from tools/hollowmere/spatial/r6_blockout.py (and its layout_r6.json); the building scripts, site and underground
are tools/hollowmere/h02/village/r6/ (b_<plot>.py, site.py, under.py, views.py, terrain_r6.py), built with the same kit
plus r6/r6arch.py. The v002 scripts in this folder stay as they are.

Blender metres; Blender (X, Y, Z) = world studs (x, -z, y) * 0.28. Buildings are built in building space by
b_<plot>.py with the kit, then placed by their plot transform (r5 plan: centre, yaw, floor_y).
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
REPO, OUT, TEX = args[0], args[1], args[2]


def opt(name, default=None):
    return args[args.index(name) + 1] if name in args else default


ONLY = opt("--only")
ONLY = ONLY.split(",") if ONLY else None
VIEWS_SEL = opt("--views")
VIEWS_SEL = VIEWS_SEL.split(",") if VIEWS_SEL else None
os.makedirs(OUT, exist_ok=True)
HERE = os.path.join(REPO, "tools", "hollowmere", "h02", "village")
S = 0.28
R6 = "--r6" in args
BDIR = os.path.join(HERE, "r6") if R6 else HERE   # building / site / under / views scripts

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
scene = bpy.context.scene

# ------------------------------------------------------------------ site data
SITE = {}
exec(open(os.path.join(HERE, "site_data.py"), encoding="utf-8").read(), SITE)
site = SITE["Site"](REPO)

# ------------------------------------------------------------------ kit
K = {"__name__": "kit"}
exec(compile(open(os.path.join(HERE, "kit.py"), encoding="utf-8").read(), "kit.py", "exec"), K)
REVISION = site.plan["revision"]
if R6:   # the r6 plan module and the architecture layer over the kit
    import functools
    import importlib.util
    _spec = importlib.util.spec_from_file_location("r6_blockout", os.path.join(REPO, "tools/hollowmere/spatial/r6_blockout.py"))
    R6M = importlib.util.module_from_spec(_spec)
    _spec.loader.exec_module(R6M)
    REVISION = "r6"
    R6M_height = functools.lru_cache(maxsize=None)(lambda x, z: float(R6M.height(x, z)))
    r6height = lambda x, z: R6M_height(round(x * 2) / 2, round(z * 2) / 2)   # half-stud cache (plinths ask often)
    R6LAY = json.load(open(os.path.join(REPO, "docs/production/hollowmere/H02/spatial/r6/layout_r6.json"), encoding="utf-8"))
    K["R6M"] = R6M
    exec(compile(open(os.path.join(BDIR, "r6arch.py"), encoding="utf-8").read(), "r6arch.py", "exec"), K)


def r6_plot(pid):
    """an r6 plot in the v002 plot shape: centre, yaw (building +x = r6 u, +z = r6 front), floor level, size"""
    p = R6M.OVEN if pid == "OVEN" else R6M.PLOTS[pid]
    fx, fz = p["f"]
    L = math.hypot(fx, fz)
    fx, fz = fx / L, fz / L
    yaw = math.atan2(-fx, fz)
    c = p["c"]
    corners = [(c[0] + fz * x + fx * z, c[1] - fx * x + fz * z) for x, z in
               ((-p["W"] / 2, -p["D"] / 2), (p["W"] / 2, -p["D"] / 2), (p["W"] / 2, p["D"] / 2), (-p["W"] / 2, p["D"] / 2))]
    return dict(id=pid, label=p["label"], centre=[float(c[0]), float(c[1])], yaw=yaw, floor_y=p["fy"], w=p["W"], d=p["D"],
                n=p["n"], building=corners, r6=True)


def lin(c):
    return tuple((x / 255) ** 2.2 for x in c) + (1.0,)


# ------------------------------------------------------------------ materials
FAMILY_TEX = {"Furniture": "Boards", "Door": "Oak", "DoorIron": "Iron", "Foliage": "Props"}
BASE = {"Stone": (150, 140, 124), "Plaster": (228, 214, 184), "Oak": (104, 72, 46), "Boards": (146, 104, 64),
        "Slate": (78, 88, 124), "Iron": (48, 46, 48), "Furniture": (132, 90, 56), "Fabric": (56, 76, 132),
        "Props": (178, 96, 64), "Door": (112, 76, 46), "Glass": (190, 214, 220), "Soot": (60, 56, 52),
        "Lead": (112, 116, 122), "Tile": (150, 80, 56), "Thatch": (150, 120, 80), "Brick": (150, 76, 54),
        "Ashlar": (190, 178, 152), "Flag": (136, 128, 116)}
MATS = {}


def material(fam, tint=None):
    name = f"M_{fam}" + (f"_{'_'.join(str(c) for c in tint)}" if tint else "")
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = lin(BASE.get(fam, (128, 128, 128)))
    bs.inputs["Roughness"].default_value = 0.85
    tname = FAMILY_TEX.get(fam, fam)
    cpath = os.path.join(TEX, f"T_{tname}_C.png")
    if fam == "Glass":
        bs.inputs["Base Color"].default_value = lin((150, 176, 186))
        bs.inputs["Roughness"].default_value = 0.08
        bs.inputs["Alpha"].default_value = 0.45
    elif os.path.exists(cpath):
        img = bpy.data.images.load(cpath, check_existing=True)
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        if tname == "Props":
            tn.interpolation = "Closest"
        out = tn.outputs[0]
        if tint:
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            mx.blend_type = "MULTIPLY"
            mx.inputs["Factor"].default_value = 1.0
            nt.links.new(out, mx.inputs[6])
            mx.inputs[7].default_value = (*[(c / 255) ** 2.2 for c in tint], 1)
            out = mx.outputs[2]
        nt.links.new(out, bs.inputs["Base Color"])
        for suf, sock, cs in (("N", None, "Non-Color"), ("R", "Roughness", "Non-Color"), ("M", "Metallic", "Non-Color")):
            p = os.path.join(TEX, f"T_{tname}_{suf}.png")
            if not os.path.exists(p):
                continue
            im = bpy.data.images.load(p, check_existing=True)
            im.colorspace_settings.name = cs
            n = nt.nodes.new("ShaderNodeTexImage")
            n.image = im
            if suf == "N":
                nm = nt.nodes.new("ShaderNodeNormalMap")
                nt.links.new(n.outputs[0], nm.inputs["Color"])
                nt.links.new(nm.outputs[0], bs.inputs["Normal"])
            else:
                nt.links.new(n.outputs[0], bs.inputs[sock])
    MATS[name] = m
    return m


BEVELS = {"Oak": 0.07, "Boards": 0.03, "Furniture": 0.05, "Door": 0.04, "Plaster": 0.05}
if opt("--bevel") is not None:   # budget runs: bevel only the listed families
    BEVELS = {k: v for k, v in BEVELS.items() if k in opt("--bevel").split(",")}


def collection(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    (parent or scene.collection).children.link(c) if c.name not in (parent or scene.collection).children else None
    return c


def mesh_from_acc(name, A):
    me = bpy.data.meshes.new(name)
    me.from_pydata(A.v, [], A.f)
    uvl = me.uv_layers.new(name="UVMap")
    for poly, fuv in zip(me.polygons, A.uv):
        for k, idx in enumerate(poly.loop_indices):
            uvl.data[idx].uv = fuv[k]
    me.validate(clean_customdata=False)
    for p in me.polygons:
        p.use_smooth = True
    return me


def add_mods(ob, fam):
    bw = BEVELS.get(fam)
    if bw:
        m = ob.modifiers.new("Bevel", "BEVEL")
        m.width = bw * S
        m.segments = 1
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(30)
        m.harden_normals = True
        m.miter_outer = "MITER_ARC"
        m.use_clamp_overlap = True
    wn = ob.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
    wn.weight = 50
    wn.keep_sharp = True
    wn.mode = "FACE_AREA"


def build_target(tname, col, tint):
    made = []
    for key, A in K["ACCS"].get(tname, {}).items():
        if not A.f:
            continue
        fam = key.split("_")[0]
        nm = f"SM_{tname}_{key}"
        ob = bpy.data.objects.new(nm, mesh_from_acc(nm, A))
        col.objects.link(ob)
        t = tint.get("Plaster_In" if key.startswith("Plaster_In") else fam) if tint else None
        if key.endswith("_Core"):   # mortar bed behind coursed stone: darker, so the joints read
            t = (172, 164, 150)
        ob.data.materials.append(material(fam, t))
        ob["fam"] = fam
        add_mods(ob, fam)
        made.append(ob)
    return made


def W2B(p):
    return Vector((p[0] * S, -p[2] * S, p[1] * S))


C_AX = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))   # studs (x, y, z) -> blender axes (x, -z, y)


def placement(c, yaw, floor_y):
    u = Vector((math.cos(yaw), 0, math.sin(yaw)))
    n = Vector((-math.sin(yaw), 0, math.cos(yaw)))
    R = Matrix((u, Vector((0, 1, 0)), n)).transposed()     # building -> world (studs)
    Rb = C_AX @ R @ C_AX.inverted()
    return Matrix.Translation(W2B((c[0], floor_y, c[1]))) @ Rb.to_4x4(), R


# ------------------------------------------------------------------ buildings
KITCOL = collection("KIT_units")
BCOL = collection("Buildings")
REV = collection("Review")
built = {}
stats = {}
SITE_ANCHORS = {"P01": "GDE.Site.H.D01.1", "P04": "GDE.Site.H.D01.2", "P08": "GDE.Site.H.D01.3", "P06": "GDE.Site.H.D01.4",
                "P05": "GDE.Site.H.D01.5"}   # D01.6 = U01 (under.py)
order = list(R6M.PLOTS) if R6 else [p["id"] for p in site.plan["plots"]]
for pid in order:
    path = os.path.join(BDIR, f"b_{pid}.py")
    if not os.path.exists(path) or (ONLY and pid not in ONLY):
        continue
    plot = r6_plot(pid) if R6 else site.plot(pid)
    b = K["Bld"](pid, plot["label"])
    Mw, R = placement(plot["centre"], plot["yaw"], plot["floor_y"])
    Rinv = R.inverted()
    hfun = r6height if R6 else site.height

    def ground(x, z, plot=plot, R=R, hfun=hfun):
        w = R @ Vector((x, 0, z))
        return hfun(plot["centre"][0] + w.x, plot["centre"][1] + w.z) - plot["floor_y"]

    b.ground = ground
    if R6:   # the r6 sockets (validated on the blockout) in building space; a script may move one by re-placing its id
        org = Vector((plot["centre"][0], plot["floor_y"], plot["centre"][1]))
        for s_ in R6LAY["targets"].get(pid, {}).get("sockets", []):
            b.sockets.append(dict(s_, p=list(Rinv @ (Vector(s_["p"]) - org)), n=list(Rinv @ Vector(s_["n"]))))
    K["CUR"][0] = b
    ns = dict(K)
    ns.update(PLOT=plot, b=b, SITE=site)
    with K["target"](pid):
        exec(compile(open(path, encoding="utf-8").read(), f"b_{pid}.py", "exec"), ns)
    if pid in SITE_ANCHORS and not R6:   # the 0.47 GDE.Site anchor frame (r6: carried in layout_r6.json) (DistrictQuestService props): at the street door
        sid = SITE_ANCHORS[pid]
        b.socket(sid, (0.0, 0.0, plot["d"] / 2 + 1.5), "site_anchor", n=(0, 0, 1))
        b.socket(sid + ".entry", (0.0, 0.0, plot["d"] / 2 + 0.5), "site_entry", n=(0, 0, 1))
    tint = ns.get("TINT", {})
    col = collection(f"B_{pid}", BCOL)
    root = bpy.data.objects.new(f"ROOT_{pid}", None)
    col.objects.link(root)
    root.matrix_world = Mw
    for ob in build_target(pid, col, tint):
        ob.parent = root
    built[pid] = dict(b=b, root=root, col=col, tint=tint, plot=plot, M=Mw, R=R, carves=ns.get("CARVES", []))

# units: built once (hidden), then linked copies per placement
unit_objs = {}
for uname, u in K["UNITS"].items():
    obs = build_target("KIT_" + uname, KITCOL, None)
    unit_objs[uname] = obs
KITCOL.hide_render = True
for pid, rec in built.items():
    for i, inst in enumerate(rec["b"].inst):
        m = Matrix(inst["m"])
        mb = C_AX.to_4x4() @ m @ C_AX.inverted().to_4x4()
        mb = Matrix.Translation(mb.translation * S) @ mb.to_3x3().to_4x4()
        for src in unit_objs[inst["unit"]]:
            ob = bpy.data.objects.new(f"{src.name}@{pid}_{i}", src.data)
            rec["col"].objects.link(ob)
            ob.parent = rec["root"]
            ob.matrix_parent_inverse = Matrix.Identity(4)
            ob.matrix_basis = mb
            add_mods(ob, src["fam"])
    # review glass
    gm = material("Glass")
    for gi, g in enumerate(rec["b"].glass):
        me = bpy.data.meshes.new(f"REV_Glass_{pid}_{gi}")
        hx, hy, hz = [s * S / 2 for s in g["size"]]
        vs = [tuple(C_AX @ Vector((x, y, z))) for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)]
        me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
        ob = bpy.data.objects.new(me.name, me)
        REV.objects.link(ob)
        me.materials.append(gm)
        basis = Matrix([g["basis"][0], g["basis"][1], g["basis"][2]]).transposed()
        mb = C_AX @ basis @ C_AX.inverted()
        ob.matrix_world = rec["M"] @ Matrix.Translation(W2B(g["c"])) @ mb.to_4x4()

# ------------------------------------------------------------------ terrain + site
for pid, rec in ([] if R6 else built.items()):
    site.cuts.append(([tuple(q) for q in rec["plot"]["building"]], rec["plot"]["floor_y"]))
    for x0, x1, z0, z1, y in rec["carves"]:   # basements below the floor: the same cut, deeper (air volumes in Studio)
        P = lambda x, z, rec=rec: tuple((rec["R"] @ Vector((x, 0, z))).xz + Vector(rec["plot"]["centre"]))
        site.cuts.append(([P(x0, z0), P(x1, z0), P(x1, z1), P(x0, z1)], rec["plot"]["floor_y"] + y))
if "--no-terrain" not in args and R6:
    exec(compile(open(os.path.join(BDIR, "terrain_r6.py"), encoding="utf-8").read(), "terrain_r6.py", "exec"))
elif "--no-terrain" not in args:
    site.blender_terrain(bpy, collection("Terrain"), material, S)
for TNAME, MOD in (("SITE", "site.py"), ("UNDER", "under.py")):
    SITEMOD = os.path.join(BDIR, MOD)
    if not os.path.exists(SITEMOD) or ("--no-site" in args and TNAME == "SITE") or ("--no-under" in args and TNAME == "UNDER"):
        continue
    sb = K["Bld"](TNAME, MOD)
    sb.ground = (lambda x, z: r6height(x, z)) if R6 else (lambda x, z: site.height(x, z))
    if R6:
        sb.sockets = [dict(s_) for s_ in R6LAY["targets"].get(TNAME, {}).get("sockets", [])]
    K["CUR"][0] = sb
    ns = dict(K)
    ns.update(b=sb, SITE=site)
    with K["target"](TNAME):
        exec(compile(open(SITEMOD, encoding="utf-8").read(), MOD, "exec"), ns)
    col = collection(TNAME.title())
    for ob in build_target(TNAME, col, ns.get("TINT", {})):
        pass
    for i, inst in enumerate(sb.inst):
        m = Matrix(inst["m"])
        mb = C_AX.to_4x4() @ m @ C_AX.inverted().to_4x4()
        mb = Matrix.Translation(mb.translation * S) @ mb.to_3x3().to_4x4()
        for src in unit_objs.get(inst["unit"]) or build_target("KIT_" + inst["unit"], KITCOL, None):
            ob = bpy.data.objects.new(f"{src.name}@{TNAME}_{i}", src.data)
            col.objects.link(ob)
            ob.matrix_world = mb
    built[TNAME] = dict(b=sb)

# ------------------------------------------------------------------ stats
dg = bpy.context.evaluated_depsgraph_get()
for c in [BCOL, KITCOL] + [bpy.data.collections[n] for n in ("Site", "Under") if n in bpy.data.collections]:
    for ob in c.all_objects:
        if ob.type != "MESH" or "@" in ob.name:
            continue
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        stats[ob.name] = len(me.loop_triangles)
        ev.to_mesh_clear()
json.dump(stats, open(os.path.join(OUT, "tris.json"), "w"), indent=1)
by = {}
for k, v in stats.items():
    t = k.split("_")[1] if not k.startswith("SM_KIT") else "KIT"
    by[t] = by.get(t, 0) + v
print("TRIS", json.dumps(by), "total", sum(by.values()), "max mesh", max(stats.items(), key=lambda kv: kv[1]) if stats else None)

# ------------------------------------------------------------------ light + render
sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 4.2
sun.angle = math.radians(1.2)
sun.color = (1.0, 0.95, 0.86)
so = bpy.data.objects.new("Sun", sun)
so.rotation_euler = (math.radians(52), math.radians(4), math.radians(-38))
scene.collection.objects.link(so)
w = bpy.data.worlds.new("W")
scene.world = w
bg = w.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.55, 0.68, 0.86, 1)
bg.inputs[1].default_value = 0.9
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    pass
if hasattr(scene.eevee, "use_shadows"):
    scene.eevee.use_shadows = True
if hasattr(scene.eevee, "use_raytracing"):
    scene.eevee.use_raytracing = True
scene.eevee.taa_render_samples = int(opt("--samples", "48"))
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
except TypeError:
    scene.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.clip_start = 0.05
cam.data.clip_end = 2000
VIEWS = {}
exec(open(os.path.join(BDIR, "views.py"), encoding="utf-8").read(), {"VIEWS": VIEWS, "site": site, "built": built,
                                                                     "R6M": R6M if R6 else None})
for name, v in VIEWS.items():
    if VIEWS_SEL and name not in VIEWS_SEL:
        continue
    eye, at, fov = v[:3]
    if len(v) > 3 and isinstance(v[3], str) and v[3] in built:   # building-local view: (eye, at) in building space
        M = built[v[3]]["M"]
        e, a = M @ W2B(eye), M @ W2B(at)
    else:
        e, a = W2B(eye), W2B(at)
    cam.location = e
    cam.rotation_euler = (a - e).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov)
    vo = v[4] if len(v) > 4 else (v[3] if len(v) > 3 and isinstance(v[3], dict) else {})
    hidden = []
    for cname in vo.get("hide", ()):   # section views: hide the terrain (and anything else named)
        c = bpy.data.collections.get(cname)
        if c is not None and not c.hide_render:
            c.hide_render = True
            hidden.append(c)
    dark = None
    if vo.get("dark"):   # underground views: no sun, no sky (gaps in the section read as soil, not daylight)
        dark = (sun.energy, bg.inputs[1].default_value)
        sun.energy, bg.inputs[1].default_value = 0.0, 0.0
    lamp = None
    if vo.get("lamp"):   # underground views: a lantern carried at the eye
        ld = bpy.data.lights.new("Lamp", "POINT")
        ld.energy = vo["lamp"]
        ld.color = (1.0, 0.8, 0.55)
        ld.shadow_soft_size = 0.3
        lamp = bpy.data.objects.new("Lamp", ld)
        lamp.location = e + (a - e).normalized() * 0.6
        scene.collection.objects.link(lamp)
    scene.render.filepath = os.path.join(OUT, f"vc_{name}.png")
    bpy.ops.render.render(write_still=True)
    for c in hidden:
        c.hide_render = False
    if dark is not None:
        sun.energy, bg.inputs[1].default_value = dark
    if lamp is not None:
        bpy.data.objects.remove(lamp)
if "--blend" in args:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "village_core.blend"))
json.dump({pid: dict(sockets=r["b"].sockets, doors=r["b"].doors, lights=r["b"].lights, glass=len(r["b"].glass),
                     inst=len(r["b"].inst)) for pid, r in built.items()}, open(os.path.join(OUT, "layout_preview.json"), "w"),
          default=list, indent=1)
if opt("--export", ""):
    exec(compile(open(os.path.join(HERE, "village_export.py"), encoding="utf-8").read(), "village_export.py", "exec"))
print("SCENE_DONE", OUT)
