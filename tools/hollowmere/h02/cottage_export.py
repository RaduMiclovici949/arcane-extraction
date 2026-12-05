"""Export the built H02 cottage (run in Blender after cottage_scene.py, same session).

exec(open(this).read(), {"G": <cottage.py globals from the scene run>, "OUT_GLB": path, "OUT_JSON": path})
- GLB: the H02_Cottage collection only (meshes, modifiers applied, normals + tangents, textures embedded),
  glTF +Y up, metres (building studs x 0.28): Studio scales the model by 1 / 0.28 after import.
- JSON (building space, studs): mesh list + triangle counts, glass panes, lights, loot sockets, colliders.
"""
import json
import math

import bpy

S = 0.28
col = bpy.data.collections["H02_Cottage"]
# clean, stable names (they become the MeshPart names in Studio)
for ob in list(col.objects):
    want = ob.data.name.split(".")[0]
    if ob.name != want:
        other = bpy.data.objects.get(want)
        if other and other is not ob:
            other.name = want + "_superseded"
        ob.name = want
# triangulate for tangents (keeps the bevel / weighted-normal shading)
tri_mods = []
for ob in col.objects:
    m = ob.modifiers.new("ExportTriangulate", "TRIANGULATE")
    m.keep_custom_normals = True
    tri_mods.append((ob, m.name))
lc = next(c for c in bpy.context.view_layer.layer_collection.children if c.collection == col)
bpy.context.view_layer.active_layer_collection = lc
res = bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,  # noqa: F821
    export_format="GLB",
    use_selection=False,
    use_active_collection=True,
    use_active_scene=True,
    export_apply=True,
    export_yup=True,
    export_normals=True,
    export_tangents=True,
    export_texcoords=True,
    export_materials="EXPORT",
    export_image_format="AUTO",
    export_cameras=False,
    export_lights=False,
    export_extras=False,
)
for ob, mn in tri_mods:
    ob.modifiers.remove(ob.modifiers[mn])
dg = bpy.context.evaluated_depsgraph_get()
meshes = {}
for ob in col.objects:
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    meshes[ob.name] = len(me.loop_triangles)
    ev.to_mesh_clear()


def v3(p):
    return [round(float(p[0]), 3), round(float(p[1]), 3), round(float(p[2]), 3)]


g = G  # noqa: F821
HX, HZ, WPL, RIDGE, PITCH = g["HX"], g["HZ"], g["WPL"], g["RIDGE"], g["PITCH"]


def boxc(x0, x1, y0, y1, z0, z1, name):
    return dict(name=name, c=[(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2], size=[x1 - x0, y1 - y0, z1 - z0], rx=0.0)


cols = [
    boxc(-HX, HX, -0.6, 0.0, -HZ, HZ, "Floor"),
    boxc(-HX - 0.3, -3.0, -3.0, WPL[1], HZ - 1.4, HZ + 0.35, "WallFrontW"),
    boxc(3.0, HX + 0.3, -3.0, WPL[1], HZ - 1.4, HZ + 0.35, "WallFrontE"),
    boxc(-3.0, 3.0, 9.0, WPL[1], HZ - 1.4, HZ + 0.35, "DoorHead"),
    boxc(-4.0, 4.0, WPL[1], 16.8, HZ - 1.4, HZ + 0.2, "DormerWall"),
    boxc(-HX - 0.3, HX + 0.3, -3.0, WPL[1], -HZ - 0.35, -HZ + 1.4, "WallBack"),
    boxc(-HX - 0.35, -HX + 1.4, -3.0, WPL[1], -HZ, HZ, "WallWest"),
    # east wall split around the climbable bed-chamber window (z 2.2..5.8, y 3.0..7.4): the Window part
    # itself is the barrier there, so the prompt's sight ray reaches it from outside
    boxc(HX - 1.4, HX + 0.35, -3.0, WPL[1], -HZ, 2.2, "WallEastS"),
    boxc(HX - 1.4, HX + 0.35, -3.0, WPL[1], 5.8, HZ, "WallEastN"),
    boxc(HX - 1.4, HX + 0.35, -3.0, 3.0, 2.2, 5.8, "WallEastSill"),
    boxc(HX - 1.4, HX + 0.35, 7.4, WPL[1], 2.2, 5.8, "WallEastHead"),
    boxc(-0.0 - 3.8, 3.8, -0.8, -0.3, HZ + 0.3, HZ + 2.3, "DoorStep"),
    boxc(5.6, 6.4, 0.0, WPL[1], -HZ + 1.2, 3.0, "PartitionS"),
    boxc(5.6, 6.4, 0.0, WPL[1], 7.5, HZ - 1.2, "PartitionN"),
    boxc(5.6, 6.4, 8.0, WPL[1], 3.0, 7.5, "PartitionHead"),
    boxc(-13.8, -11.4, 4.6, 16.0, -4.0, 4.0, "ChimneyBreast"),
    boxc(-17.0, -11.4, 0.0, 4.6, -4.0, 4.0, "Firebox"),
    boxc(-18.4, -15.0, -3.0, 10.6, -3.5, 3.5, "StackLow"),
    boxc(-17.6, -15.0, 10.6, 28.4, -2.8, 2.8, "StackHigh"),
    # furniture that blocks movement
    boxc(-10.7, -5.3, 0.0, 7.8, -HZ + 1.2, -7.7, "Dresser"),
    boxc(-6.5, -0.3, 0.0, 2.75, 1.6, 4.4, "Table"),
    boxc(-6.1, -0.9, 0.0, 1.65, 0.05, 1.05, "BenchBack"),
    boxc(-6.1, -0.9, 0.0, 1.65, 4.95, 5.95, "BenchFront"),
    boxc(-10.3, -7.7, 0.0, 3.0, 3.4, 6.0, "Armchair"),
    boxc(-4.5, 0.5, 0.0, 3.15, -HZ + 1.2, -7.8, "Worktable"),
    boxc(1.4, 3.4, 0.0, 3.0, -9.5, -7.5, "Barrel"),
    boxc(8.4, 13.6, 0.0, 2.8, -HZ + 1.2, -2.8, "Bed"),
    boxc(9.3, 12.7, 0.0, 2.1, -2.4, -0.4, "Chest"),
    boxc(12.2, 13.8, 0.0, 3.0, 7.1, 9.5, "Washstand"),
    boxc(12.05, 14.35, -0.6, 3.3, -14.05, -11.75, "WaterButt"),
    boxc(-11.0, -3.5, -0.6, 3.45, -13.3, -11.6, "LogStack"),
    # v006 elevations: lean-to posts at the back, garden bench by the right gable
    boxc(-11.95, -11.25, -0.6, 6.0, -14.65, -13.95, "LeanToPostW"),
    boxc(-4.55, -3.85, -0.6, 6.0, -14.65, -13.95, "LeanToPostE"),
    boxc(HX + 0.7, HX + 2.5, -0.6, 2.7, -5.7, -1.3, "Bench"),
]
# roof slabs: top surface ~0.5 above the rafter plane (slates)
for zs, name in ((1, "RoofFront"), (-1, "RoofBack")):
    L = (g["EAVE_Z"]) / math.cos(PITCH)
    zc = zs * g["EAVE_Z"] / 2
    yc = (WPL[1] + (HZ - g["EAVE_Z"]) * math.tan(PITCH) + RIDGE) / 2
    cols.append(dict(name=name, c=[0.0, yc, zc], size=[2 * HX + 2.0, 1.0, L], rx=zs * PITCH))
cols.append(dict(name="Dormer", c=[0.0, 17.5, 9.0], size=[9.2, 5.0, 5.6], rx=0.0))

data = dict(
    asset="Cottage", version=STAGE, scale_m_per_stud=S,  # noqa: F821
    pivot="floor centre, door faces +Z (building space)",
    meshes=meshes, tris_total=sum(meshes.values()),
    glass=[dict(kind=x["kind"], c=v3(x["c"]), size=v3(x["size"]),
                right=v3(x["basis"].col[0]), up=v3(x["basis"].col[1]), back=v3(x["basis"].col[2])) for x in g["GLASS"]],
    lights=[dict(name=l["name"], c=v3(l["p"]), color=list(l["color"]), brightness=l["brightness"], range=l["range"],
                 flicker=bool(l.get("flicker"))) for l in g["LIGHTS"]],
    sockets={k: dict(at=v3(v["at"]), visual=v["visual"]) for k, v in g["SOCKETS"].items()},
    fx=[dict(name=x["name"], kind=x["kind"], c=v3(x["p"]), n=v3(x["n"])) for x in g["FX"]],
    colliders=[dict(name=c["name"], c=[round(x, 3) for x in c["c"]], size=[round(x, 3) for x in c["size"]], rx=round(c["rx"], 5))
               for c in cols],
    door=dict(mesh="SM_Cottage_Door", fittings="SM_Cottage_DoorIron", hinge=[-3.0, 0.0, HZ - 0.5], swing_deg=-100),
)
with open(OUT_JSON, "w", encoding="utf-8") as f:  # noqa: F821
    json.dump(data, f, indent=1)
print(res, "tris", data["tris_total"], "meshes", len(meshes), "max", max(meshes.values()))
