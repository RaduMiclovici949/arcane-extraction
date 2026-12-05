"""Hollowmere H01 v2 in Blender, from landscape.npz (tools/hollowmere/hollow.py).

Same data and the same placeholder shapes as the Studio build (Util/LandscapeBuilder):
terrain with material colours, water, trees, massing. Run inside Blender:
    exec(open(path).read(), {"NPZ": ".../landscape.npz", "SCENE": "Hollowmere_H01v2"})
Roblox (x, y, z) -> Blender (x, -z, y) * STUD.
"""

import bpy
import numpy as np

STUD = 0.28
npz = globals().get("NPZ")
scene_name = globals().get("SCENE", "Hollowmere_H01v2")
d = np.load(npz)
h, water, mat = d["h"], d["water"], d["mat"]
extent, cell = float(d["extent"]), float(d["cell"])
pal = (d["palette"] / 255.0) ** 2.2  # sRGB -> linear
colors = (d["colors"] / 255.0) ** 2.2
n = h.shape[0]

scene = bpy.data.scenes.get(scene_name) or bpy.data.scenes.new(scene_name)
for ob in list(scene.collection.objects):
    bpy.data.objects.remove(ob, do_unlink=True)


def to_b(p):
    p = np.asarray(p, np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1) * STUD


def mesh_from(name, verts, faces, cols=None, mat_name=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    sizes = np.array([len(f) for f in faces]) if isinstance(faces, list) else np.full(len(faces), faces.shape[1])
    flat = np.concatenate(faces) if isinstance(faces, list) else faces.ravel()
    me.loops.add(len(flat))
    me.loops.foreach_set("vertex_index", flat.astype(np.int32))
    me.polygons.add(len(sizes))
    me.polygons.foreach_set("loop_start", np.concatenate([[0], np.cumsum(sizes)[:-1]]).astype(np.int32))
    me.polygons.foreach_set("loop_total", sizes.astype(np.int32))
    me.update()
    me.validate()
    if cols is not None:
        a = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        lc = np.concatenate([cols[flat], np.ones((len(flat), 1), np.float32)], 1)
        a.data.foreach_set("color", lc.astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.full(len(sizes), smooth))
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    m = bpy.data.materials.get(mat_name or "H01v2_VCol") or bpy.data.materials.new(mat_name or "H01v2_VCol")
    nt = m.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    vc = next((nd for nd in nt.nodes if nd.type == "VERTEX_COLOR"), None) or nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    me.materials.append(m)
    return ob


# terrain (vertex colours from the material map, with a little per-vertex value noise)
g = np.linspace(-extent, extent, n)
gx, gz = np.meshgrid(g, g)
V = to_b(np.stack([gx, h, gz], -1)).reshape(-1, 3)
idx = np.arange(n * n).reshape(n, n)
F = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4)
rng = np.random.default_rng(1)
C = pal[mat.reshape(-1)] * rng.uniform(0.93, 1.05, (n * n, 1))
mesh_from("Terrain", V, F, C.astype(np.float32))

# water surface
wet = water > -900
wh = np.where(wet, water, h - 3)
Vw = to_b(np.stack([gx, wh, gz], -1)).reshape(-1, 3)
m = wet[:-1, :-1] | wet[1:, :-1] | wet[1:, 1:] | wet[:-1, 1:]
wo = mesh_from("Water", Vw, F[m.reshape(-1)], None, "H01v2_Water")
wm = bpy.data.materials["H01v2_Water"]
wb = next(nd for nd in wm.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
for l in list(wm.node_tree.links):
    if l.to_node == wb and l.to_socket.name == "Base Color":
        wm.node_tree.links.remove(l)
wb.inputs["Base Color"].default_value = (0.09, 0.26, 0.29, 1)
wb.inputs["Roughness"].default_value = 0.05
wb.inputs["Alpha"].default_value = 0.85


# primitives in Roblox local space (studs)
def sphere(r, seg=10, rings=6):
    vs = [(0, r, 0)]
    for i in range(1, rings):
        t = np.pi * i / rings
        for j in range(seg):
            p = 2 * np.pi * j / seg
            vs.append((r * np.sin(t) * np.cos(p), r * np.cos(t), r * np.sin(t) * np.sin(p)))
    vs.append((0, -r, 0))
    fs = [[0, 1 + (j + 1) % seg, 1 + j] for j in range(seg)]
    for i in range(rings - 2):
        for j in range(seg):
            a, b = 1 + i * seg + j, 1 + i * seg + (j + 1) % seg
            fs.append([a, b, b + seg, a + seg])
    last = len(vs) - 1
    fs += [[last, 1 + (rings - 2) * seg + j, 1 + (rings - 2) * seg + (j + 1) % seg] for j in range(seg)]
    return np.array(vs, float), fs


def cylinder_x(length, radius, seg=10):  # Roblox cylinders run along local X
    vs = []
    for x in (-length / 2, length / 2):
        for j in range(seg):
            p = 2 * np.pi * j / seg
            vs.append((x, radius * np.cos(p), radius * np.sin(p)))
    fs = [[j, (j + 1) % seg, seg + (j + 1) % seg, seg + j] for j in range(seg)]
    fs += [list(range(seg))[::-1], list(range(seg, 2 * seg))]
    return np.array(vs, float), fs


def box(sx, sy, sz):
    vs = np.array([(x, y, z) for x in (-sx / 2, sx / 2) for y in (-sy / 2, sy / 2) for z in (-sz / 2, sz / 2)], float)
    fs = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
    return vs, fs


def wedge(sx, sy, sz):  # high edge at +Z (Roblox WedgePart)
    vs = np.array([(-sx / 2, -sy / 2, -sz / 2), (sx / 2, -sy / 2, -sz / 2), (sx / 2, -sy / 2, sz / 2), (-sx / 2, -sy / 2, sz / 2),
                   (-sx / 2, sy / 2, sz / 2), (sx / 2, sy / 2, sz / 2)], float)
    fs = [[0, 3, 2, 1], [3, 4, 5, 2], [0, 1, 5, 4], [0, 4, 3], [1, 2, 5]]
    return vs, fs


def rot(yaw, tilt=0.0):
    c, s = np.cos(yaw), np.sin(yaw)
    Ry = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    c2, s2 = np.cos(tilt), np.sin(tilt)
    Rz = np.array([[c2, -s2, 0], [s2, c2, 0], [0, 0, 1]])
    return Ry @ Rz


class Batch:
    def __init__(self):
        self.V, self.F, self.C, self.off = [], [], [], 0

    def add(self, vs, fs, R, t, col):
        w = vs @ R.T + np.asarray(t, float)
        self.V.append(w)
        self.F += [[i + self.off for i in f] for f in fs]
        self.C.append(np.tile(col, (len(vs), 1)))
        self.off += len(vs)

    def build(self, name, smooth=True):
        V = to_b(np.vstack(self.V))
        return mesh_from(name, V, self.F, np.vstack(self.C).astype(np.float32), smooth=smooth)


def ground(x, z):
    i = np.clip((z + extent) / cell, 0, n - 1.001)
    j = np.clip((x + extent) / cell, 0, n - 1.001)
    i0, j0 = int(i), int(j)
    fi, fj = i - i0, j - j0
    return (h[i0, j0] * (1 - fi) * (1 - fj) + h[i0, j0 + 1] * (1 - fi) * fj + h[i0 + 1, j0] * fi * (1 - fj)
            + h[i0 + 1, j0 + 1] * fi * fj)


# trees: same shapes as LandscapeBuilder.trees
LEAF = {0: [(0.33, 0.47, 0.23), (0.27, 0.42, 0.21), (0.38, 0.52, 0.25)], 1: [(0.16, 0.29, 0.18), (0.2, 0.33, 0.2)],
        2: [(0.69, 0.56, 0.82)], 3: [(0.18, 0.3, 0.17), (0.22, 0.33, 0.2)], 4: [(0.12, 0.2, 0.13)],
        5: [(0.28, 0.42, 0.2), (0.32, 0.46, 0.22)]}
BARK = np.array([0.36, 0.27, 0.19]) ** 2.2
sph, sphf = sphere(1.0, 9, 5)
trees = Batch()
for x, z, s, k in d["trees"]:
    k = int(k)
    y = ground(x, z) - 0.6
    r = np.random.default_rng(int(abs(x) * 7 + abs(z) * 13))
    leaf = (np.array(LEAF[k][r.integers(len(LEAF[k]))]) * r.uniform(0.9, 1.08)) ** 2.2
    yaw = r.uniform(0, 6.28)
    R = rot(yaw)
    if k in (1, 4):
        th = 4.0 * s
        v, f = cylinder_x(th, 0.7 * s, 6)
        trees.add(v, f, rot(0, np.pi / 2), (x, y + th / 2, z), BARK)
        narrow = 0.6 if k == 4 else 1.0
        for i, (rad, hh) in enumerate([(5.4, 5.0), (4.3, 4.6), (3.1, 4.2), (1.8, 3.6)]):
            v, f = cylinder_x(hh * s, rad * s * narrow, 8)
            trees.add(v, f, rot(yaw, np.pi / 2), (x, y + th + (i * 4.0 + hh / 2) * s, z), leaf * (1 + 0.05 * i))
    elif k == 5:
        for dx, dz2, rr in [(-1.6, 0.4, 3.2), (1.7, -0.3, 2.9)]:
            o = R @ np.array([dx * s, 0, dz2 * s])
            trees.add(sph * rr * s, sphf, np.eye(3), (x + o[0], y + 2.6 * s, z + o[2]), leaf)
    else:
        th = 6.5 * s
        v, f = cylinder_x(th, 0.9 * s, 6)
        trees.add(v, f, rot(0, np.pi / 2), (x, y + th / 2, z), BARK)
        for dx, dy, dz2, rr, tone in [(0, 4.5, 0, 6.0, 1.0), (3.6, 3.0, 1.6, 4.5, 0.92), (-3.1, 3.4, -2.0, 4.8, 1.05), (0.6, 7.6, -0.6, 4.0, 1.1)]:
            o = R @ np.array([dx * s, 0, dz2 * s])
            trees.add(sph * rr * s, sphf, np.eye(3), (x + o[0], y + th + dy * s, z + o[2]), np.clip(leaf * tone, 0, 1))
trees.build("Trees")

# massing blocks
blocks = Batch()
for shape, b in zip(d["block_shape"], d["blocks"]):
    x, y, z, sx, sy, sz, yaw, col, tilt, solid = b
    c = colors[int(col)]
    R = rot(yaw, tilt)
    if shape == "B":
        v, f = box(sx, sy, sz)
    elif shape == "W":
        v, f = wedge(sx, sy, sz)
    elif shape == "C":
        v, f = cylinder_x(sx, sy / 2, 14)
    else:
        v, f = sph * (sx / 2), sphf
    blocks.add(v, f, R, (x, y, z), c)
blocks.build("Massing", smooth=False)

# light, sky, haze
sun_data = bpy.data.lights.get("H01v2_Sun") or bpy.data.lights.new("H01v2_Sun", "SUN")
sun_data.energy = 4.2
sun_data.angle = 0.03
sun_data.color = (1.0, 0.93, 0.82)
sun = bpy.data.objects.new("H01v2_Sun", sun_data)
sun.rotation_euler = (np.radians(52), 0.0, np.radians(140))
scene.collection.objects.link(sun)
world = bpy.data.worlds.get("H01v2_World") or bpy.data.worlds.new("H01v2_World")
wnt = world.node_tree
bg = next(nd for nd in wnt.nodes if nd.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.25, 0.45, 0.85, 1)
bg.inputs["Strength"].default_value = 1.0
# no world volume: Blender 5.3 EEVEE renders it black here; haze is Studio's Atmosphere
out = next(nd for nd in wnt.nodes if nd.type == "OUTPUT_WORLD")
for link in list(wnt.links):
    if link.to_node == out and link.to_socket.name == "Volume":
        wnt.links.remove(link)
scene.world = world
cam_data = bpy.data.cameras.get("H01v2_Cam") or bpy.data.cameras.new("H01v2_Cam")
cam_data.lens = 24
cam_data.clip_end = 2000
cam = bpy.data.objects.new("H01v2_Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    pass
try:
    scene.view_settings.view_transform = "AgX"
except TypeError:
    pass
print("built", scene.name, len(d["trees"]), "trees", len(d["blocks"]), "blocks")
