"""r6 terrain for the review renders (exec'd by scene.py --r6, scene globals): never exported.

The village window is sampled on the same 4-stud grid Studio grades (R6M.height / R6M.material, the
HollowmereBlockoutR6 layer), drawn at 2 studs (bilinear) so cut edges stay tight; every building footprint is
lowered under its floor (and under the Jeweler's undercroft), as the Studio air volumes carve the voxels. Outside the
window: the natural H01 ground at 8 studs, and the river.
"""
TM = SITE["terrain_material"]
KIND = {"Grass": "Grass", "LeafyGrass": "Grass", "Ground": "Earth", "Mud": "Earth", "Sand": "Earth", "Sandstone": "Earth",
        "Cobblestone": "Cobble", "Rock": "Bank", "Basalt": "Bank", "Limestone": "Bank", "Slate": "Bank", "Asphalt": "Cobble",
        "Snow": "Grass"}
X0, X1, Z0, Z1 = R6M.X0, R6M.X1, R6M.Z0, R6M.Z1
nx4, nz4 = (X1 - X0) // 4 + 1, (Z1 - Z0) // 4 + 1
H4 = np.zeros((nz4, nx4))
M4 = [[None] * nx4 for _ in range(nz4)]
for j in range(nz4):
    for i in range(nx4):
        x, z = X0 + 4 * i, Z0 + 4 * j
        H4[j, i] = r6height(x, z)
        m = R6M.material(x + 2, z + 2)
        M4[j][i] = KIND.get(R6M.MATERIALS[m - 1], "Grass") if m > 0 else "Grass"


def cut_of(x, z):
    """the lowest level the terrain may show at (x, z): under a building's floor (inset 0.8 from the outer face)"""
    lo = None
    for pid in list(R6M.PLOTS) + ["OVEN"]:
        p = R6M.OVEN if pid == "OVEN" else R6M.PLOTS[pid]
        F = R6M.Frame(p)
        d = np.array([x, 0.0, z]) - F.c
        u, v = float(d @ F.a), p["D"] / 2 - float(d @ F.f)
        if abs(u) < p["W"] / 2 - 0.8 and 0.8 < v < p["D"] - 0.8:
            y = p["fy"] - 1.6
            uc = R6M.plan_of(pid).get("undercroft")
            if uc and uc["rect"][0] <= u <= uc["rect"][1] and uc["rect"][2] <= v <= uc["rect"][3]:
                y = p["fy"] - R6M.SLAB - uc["depth"] - 1.6
            lo = y if lo is None else min(lo, y)
    return lo


nx, nz = (X1 - X0) // 2 + 1, (Z1 - Z0) // 2 + 1
verts, faces, fm = [], [], []
for j in range(nz):
    for i in range(nx):
        x, z = X0 + 2 * i, Z0 + 2 * j
        fi, fj = min(i / 2, nx4 - 1.0001), min(j / 2, nz4 - 1.0001)
        i0, j0 = int(fi), int(fj)
        tx, tz = fi - i0, fj - j0
        h = (H4[j0, i0] * (1 - tx) * (1 - tz) + H4[j0, i0 + 1] * tx * (1 - tz) + H4[j0 + 1, i0] * (1 - tx) * tz
             + H4[j0 + 1, i0 + 1] * tx * tz)
        c = cut_of(x, z)
        if c is not None:
            h = min(h, c)
        verts.append((x * S, -z * S, h * S))
mats = sorted({m for row in M4 for m in row})


def in_below(x, z):
    """inside a cellar flight's shaft (P01 "below"): the terrain opens there (Studio carves it)"""
    for pid in R6M.PLOTS:
        for (b0, b1, c0, c1, depth) in R6M.plan_of(pid).get("below", ()):
            p = R6M.PLOTS[pid]
            F = R6M.Frame(p)
            d = np.array([x, 0.0, z]) - F.c
            u, v = float(d @ F.a), p["D"] / 2 - float(d @ F.f)
            if b0 - 1 <= u <= b1 + 1 and c0 - 1 <= v <= c1 + 1:
                return True
    return False


for j in range(nz - 1):
    for i in range(nx - 1):
        a = j * nx + i
        if in_below(X0 + 2 * i + 1, Z0 + 2 * j + 1):
            continue
        faces.append((a, a + 1, a + nx + 1, a + nx))
        fm.append(mats.index(M4[min(j // 2, nz4 - 1)][min(i // 2, nx4 - 1)]))
me = bpy.data.meshes.new("Terrain_r6")
me.from_pydata(verts, [], faces)
uvl = me.uv_layers.new(name="UVMap")
for poly in me.polygons:
    for idx in poly.loop_indices:
        co = me.vertices[me.loops[idx].vertex_index].co
        uvl.data[idx].uv = (co.x / 4.0, co.y / 4.0)
for p in me.polygons:
    p.use_smooth = True
for m in mats:
    me.materials.append(TM(bpy, m))
for p, k in zip(me.polygons, fm):
    p.material_index = k
TCOL = collection("Terrain")
ob = bpy.data.objects.new("Terrain_r6", me)
TCOL.objects.link(ob)
# context ring (natural ground) and the river
RX0, RX1, RZ0, RZ1, st = -260, 460, -560, 160, 8.0
nx2, nz2 = int((RX1 - RX0) / st) + 1, int((RZ1 - RZ0) / st) + 1
v2, f2, wv, wf = [], [], [], []
for j in range(nz2):
    for i in range(nx2):
        x, z = RX0 + i * st, RZ0 + j * st
        v2.append((x * S, -z * S, site.natural(x, z) * S))
        w_ = site.water(x, z)
        wv.append((x * S, -z * S, (w_ if w_ > -500 else -60) * S))
for j in range(nz2 - 1):
    for i in range(nx2 - 1):
        a = j * nx2 + i
        x, z = RX0 + i * st, RZ0 + j * st
        if not (X0 <= x and x + st <= X1 and Z0 <= z and z + st <= Z1):   # the graded window draws itself
            f2.append((a, a + 1, a + nx2 + 1, a + nx2))
        if max(wv[a][2], wv[a + 1][2], wv[a + nx2][2], wv[a + nx2 + 1][2]) > -50 * S:
            wf.append((a, a + 1, a + nx2 + 1, a + nx2))
for name, vs, fs, kind in (("Terrain_ring", v2, f2, "Grass"), ("Water", wv, wf, "Water")):
    m_ = bpy.data.meshes.new(name)
    m_.from_pydata(vs, [], fs)
    if kind != "Water":
        for p in m_.polygons:
            p.use_smooth = True
    o_ = bpy.data.objects.new(name, m_)
    TCOL.objects.link(o_)
    m_.materials.append(TM(bpy, kind))
print("TERRAIN_R6", len(verts), "verts", mats)
