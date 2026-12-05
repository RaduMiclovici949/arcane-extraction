"""Build the Hollowmere H01 landscape preview in Blender from terrain_<opt>.npz.

Same data as the plan and the Roblox terrain. Run inside Blender:
    exec(open(path).read(), {"NPZ": ".../terrain_A.npz", "SCENE": "Hollowmere_H01_A"})
Roblox -> Blender: x -> X, z (south) -> -Y, y -> Z; 1 stud = 0.28 m.
"""

import bpy
import numpy as np

STUD = 0.28
PALETTE = [
    (0.30, 0.45, 0.14),  # Grass
    (0.22, 0.36, 0.11),  # LeafyGrass
    (0.42, 0.29, 0.16),  # Ground
    (0.48, 0.45, 0.40),  # Cobblestone
    (0.38, 0.36, 0.33),  # Rock
    (0.10, 0.10, 0.11),  # Basalt
    (0.27, 0.29, 0.31),  # Slate
    (0.75, 0.66, 0.45),  # Sand
    (0.25, 0.19, 0.12),  # Mud
    (0.72, 0.69, 0.60),  # Limestone
]

npz = globals().get("NPZ")
scene_name = globals().get("SCENE", "Hollowmere_H01")
d = np.load(npz)
h, water, mat = d["h"], d["water"], d["mat"]
extent, cell = float(d["extent"]), float(d["cell"])
n = h.shape[0]

scene = bpy.data.scenes.get(scene_name) or bpy.data.scenes.new(scene_name)
for ob in list(scene.collection.objects):
    bpy.data.objects.remove(ob, do_unlink=True)


def grid_mesh(name, heights, mask=None):
    xs = np.linspace(-extent, extent, n)
    gx, gz = np.meshgrid(xs, xs)
    verts = np.stack([gx * STUD, -gz * STUD, heights * STUD], -1).reshape(-1, 3)
    idx = np.arange(n * n).reshape(n, n)
    a, b, c, e = idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]
    quads = np.stack([a, e, c, b], -1).reshape(-1, 4)
    if mask is not None:
        m = mask[:-1, :-1] | mask[:-1, 1:] | mask[1:, 1:] | mask[1:, :-1]
        quads = quads[m.reshape(-1)]
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    me.loops.add(quads.size)
    me.loops.foreach_set("vertex_index", quads.astype(np.int32).ravel())
    me.polygons.add(len(quads))
    me.polygons.foreach_set("loop_start", (np.arange(len(quads)) * 4).astype(np.int32))
    me.polygons.foreach_set("loop_total", np.full(len(quads), 4, np.int32))
    me.update()
    me.validate()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob, me, quads


# terrain with per-vertex material colors (corner domain)
ground, me, quads = grid_mesh("Terrain", h)
col = np.array(PALETTE, np.float32)[mat.reshape(-1)]
loop_cols = np.concatenate([col[quads.reshape(-1)], np.ones((quads.size, 1), np.float32)], 1)
attr = me.color_attributes.new("Mat", "FLOAT_COLOR", "CORNER")
attr.data.foreach_set("color", loop_cols.ravel())
for p in me.polygons:
    p.use_smooth = True

mt = bpy.data.materials.get("H01_Terrain") or bpy.data.materials.new("H01_Terrain")
nt = mt.node_tree
bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
vc = next((nd for nd in nt.nodes if nd.type == "VERTEX_COLOR"), None) or nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Mat"
nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.9
me.materials.append(mt)

# water: flat-ish surface following the water map
wet = water > -900
wh = np.where(wet, water, h - 2)
wob, wme, _ = grid_mesh("Water", wh, wet)
wm = bpy.data.materials.get("H01_Water") or bpy.data.materials.new("H01_Water")
wb = next(nd for nd in wm.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
wb.inputs["Base Color"].default_value = (0.10, 0.28, 0.36, 1)
wb.inputs["Roughness"].default_value = 0.08
wb.inputs["Alpha"].default_value = 0.82
wme.materials.append(wm)

# sun + sky
sun_data = bpy.data.lights.new("H01_Sun", "SUN")
sun_data.energy = 4.0
sun_data.angle = 0.05
sun = bpy.data.objects.new("H01_Sun", sun_data)
sun.rotation_euler = (0.95, 0.0, 2.35)
scene.collection.objects.link(sun)
world = bpy.data.worlds.get("H01_World") or bpy.data.worlds.new("H01_World")
bg = next(nd for nd in world.node_tree.nodes if nd.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.42, 0.58, 0.82, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world

cam_data = bpy.data.cameras.new("H01_Cam")
cam_data.lens = 30
cam = bpy.data.objects.new("H01_Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    pass
print("built", scene.name, len(me.polygons), "terrain faces", len(wme.polygons), "water faces")
