"""Export the village core (exec'd at the end of scene.py when `--export <stem>` is given; same session).

- GLB `<stem>.glb`: Buildings + Site + Under (never the terrain, the review glass or the hidden KIT sources); modifiers
  baked into the mesh data first so every placed KIT unit still shares one mesh (glTF instancing); no tangents,
  JPEG textures; glTF +Y up in metres = world studs x 0.28. Two 1-stud anchor cubes at known world points let Studio
  recover the import transform (the importer recentres and turns the model).
- JSON `<stem>.layout.json` (world studs): per target the colliders (centre, size, basis), sockets, lights, fx, glass
  panes and doors, plus triangle counts and the anchors.
"""
import json
import os

import bpy
from mathutils import Matrix, Vector

STEM = opt("--export")  # noqa: F821  (scene.py globals)
ANCHORS = {"ANCHOR_A": (100.0, 0.0, -200.0), "ANCHOR_B": (140.0, 0.0, -200.0)}

# ---- bake modifiers: KIT sources first (their instances follow the shared mesh), then everything exported
dg = bpy.context.evaluated_depsgraph_get()
users = {}
for ob in bpy.data.objects:
    if ob.type == "MESH":
        users.setdefault(ob.data.name, []).append(ob)
baked = 0
for ob in list(bpy.data.objects):
    if ob.type != "MESH" or not ob.modifiers or "@" in ob.name:
        continue
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    me.name = ob.data.name + "_x"
    for u in users.get(ob.data.name, [ob]):
        u.data = me
        u.modifiers.clear()
    baked += 1

# ---- the export collections: one GLB per group (`--groups P01,P04|P03,SITE,UNDER`; default: everything in one)
GROUPS = [g.split(",") for g in opt("--groups", "").split("|")] if opt("--groups") else [None]  # noqa: F821
files = []
if "--no-glb" in args:  # noqa: F821  (layout-only run: the meshes are already exported and uploaded)
    GROUPS = []
for gi, grp in enumerate(GROUPS):
    EX = bpy.data.collections.new(f"VillageCore_Export_{gi}")
    scene.collection.children.link(EX)  # noqa: F821
    names = ["Buildings", "Site", "Under"] if grp is None else         [("Site" if t == "SITE" else "Under" if t == "UNDER" else f"B_{t}") for t in grp]
    for name in names:
        c = bpy.data.collections.get(name)
        if c is not None:
            EX.children.link(c)
    for name, p in ANCHORS.items():
        me = bpy.data.meshes.new(name)
        h = 0.5 * S  # noqa: F821
        vs = [(x, y, z) for x in (-h, h) for y in (-h, h) for z in (-h, h)]
        me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
        me.materials.append(material("Iron"))  # noqa: F821
        ob = bpy.data.objects.new(name, me)
        ob.location = W2B(p)  # noqa: F821
        EX.objects.link(ob)
    lc = next(c for c in bpy.context.view_layer.layer_collection.children if c.collection == EX)
    bpy.context.view_layer.active_layer_collection = lc
    path = STEM + (f"_{chr(65 + gi)}" if grp is not None else "") + ".glb"
    res = bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=False,
        use_active_collection=True,
        use_active_collection_with_nested=True,
        use_active_scene=True,
        export_apply=False,
        export_yup=True,
        export_normals=True,
        export_tangents=False,
        export_texcoords=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=82,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
    )
    files.append(dict(file=os.path.basename(path), targets=grp or "all", bytes=os.path.getsize(path)))
    print("EXPORT", res, path, os.path.getsize(path), "bytes; baked", baked)
    scene.collection.children.unlink(EX)  # noqa: F821


# ---- layout (world studs)
def to_world(rec):
    plot = rec.get("plot")
    if not plot:
        return Matrix.Identity(3), Vector((0, 0, 0))
    yaw = plot["yaw"]
    import math
    R = Matrix(((math.cos(yaw), 0, -math.sin(yaw)), (0, 1, 0), (math.sin(yaw), 0, math.cos(yaw))))
    return R, Vector((plot["centre"][0], plot["floor_y"], plot["centre"][1]))


def rnd(v, k=3):
    return [round(float(x), k) for x in v]


out = dict(revision=globals().get("REVISION") or site.plan["revision"], anchors=ANCHORS, files=files, tris=stats, targets={})  # noqa: F821
for pid, rec in built.items():  # noqa: F821
    b = rec["b"]
    R, t = to_world(rec)
    P = lambda p: rnd(R @ Vector(p) + t)
    N = lambda n: rnd(R @ Vector(n), 4)
    plot = rec.get("plot")
    air = [dict(c=P(a["c"]), size=rnd(a["size"]), basis=[N(x) for x in a["basis"]]) for a in getattr(b, "air", [])]
    if plot and not plot.get("r6"):   # the building's interior above the floor (r6: none here; Studio carves the
                                      # validated blockout volumes, Config/SpatialBlockout), and its basements (CARVES), are cut out of the terrain
        hw, hd = plot["w"] / 2, plot["d"] / 2
        air.append(dict(c=P((0.0, 15.0 - 0.3, 0.0)), size=[plot["w"] - 0.6, 30.0, plot["d"] - 0.6], basis=[N(x) for x in Matrix.Identity(3).col]))
        for x0, x1, z0, z1, y in rec.get("carves", []):
            air.append(dict(c=P(((x0 + x1) / 2, y / 2 - 0.5, (z0 + z1) / 2)), size=[x1 - x0, -y + 1.0, z1 - z0],
                            basis=[N(x) for x in Matrix.Identity(3).col]))
    out["targets"][pid] = dict(
        label=b.label,
        floor_y=plot["floor_y"] if plot else None,
        colliders=[dict(c=P(c["c"]), size=rnd(c["size"]), basis=[N(x) for x in c["basis"]]) for c in b.colliders],
        sockets=[dict(s, p=P(s["p"]), n=N(s["n"])) for s in b.sockets],
        lights=[dict(l, p=P(l["p"])) for l in b.lights],
        fx=[dict(f, p=P(f["p"]), n=N(f.get("n", (0, 1, 0)))) for f in b.fx],
        doors=[dict(d, c=P(d["c"]), n=N(d["n"])) for d in b.doors],
        ladders=[dict(p0=P(l["p0"]), p1=P(l["p1"]), width=l["width"], **({"face": N(l["face"])} if l.get("face") else {}))
                 for l in getattr(b, "ladders", [])],
        glass=[dict(g, c=P(g["c"]), basis=[N(x) for x in g["basis"]]) for g in b.glass],
        air=air,
    )
json.dump(out, open(STEM + ".layout.json", "w", encoding="utf-8"), indent=1, default=list)
print("LAYOUT", STEM + ".layout.json", {k: len(v["colliders"]) for k, v in out["targets"].items()})
