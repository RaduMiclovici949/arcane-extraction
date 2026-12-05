"""H02 village core site model: r5 plan + H01v2 terrain + the village-core grading (A7).

Pure Python (numpy). Used by scene.py (Blender), by site.py (site works) and by grade_export.py (the Studio terrain
layer in Config/Landscape). World studs: x east, y up, z south (r5 plan coordinates).

Grading is data, never terrain baked into meshes: target surfaces (street profiles, the market-place plane, the
square's two levels, plot pads) blend into the natural H01v2 terrain over a short falloff.
"""
import json
import math
import os

import numpy as np

# Floor levels refined to the graded site (A7: "elevation changes, sightlines"). r5 auto-fit the floors to the
# natural ground; with the street and market grades fixed, every front door sits one step above its frontage.
FLOOR = {"P07": 35.6, "P12": 38.4, "P11": 36.5, "P13": 38.3, "P09": 39.5, "P05": 40.2, "P01": 40.5, "P04": 41.5,
         "P08": 43.5, "P06": 45.5, "P02": 35.0, "P03": 33.5, "P10": 41.8}


def market_plane(x, z):
    return 40.2 + 0.045 * (x - 120) + 0.03 * (-(z + 212))


def _seg_dist(p, a, b):
    ax, az = a
    bx, bz = b
    dx, dz = bx - ax, bz - az
    L2 = dx * dx + dz * dz
    t = 0.0 if L2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / L2))
    qx, qz = ax + t * dx, az + t * dz
    return math.hypot(p[0] - qx, p[1] - qz), t


def poly_dist(p, poly):
    """signed distance: negative inside"""
    d = min(_seg_dist(p, poly[i], poly[(i + 1) % len(poly)])[0] for i in range(len(poly)))
    return -d if inside(p, poly) else d


def inside(p, poly):
    x, z = p
    c = False
    for i in range(len(poly)):
        (x1, z1), (x2, z2) = poly[i], poly[(i + 1) % len(poly)]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            c = not c
    return c


def line_station(p, pts):
    """(distance to polyline, arc length s of the closest point, total length)"""
    best, s_best, run = 1e9, 0.0, 0.0
    for a, b in zip(pts, pts[1:]):
        d, t = _seg_dist(p, a, b)
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        if d < best:
            best, s_best = d, run + t * L
        run += L
    return best, s_best, run


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


class Site:
    def __init__(self, repo):
        self.cuts = []   # (world polygon, floor_y) of built footprints
        self.repo = repo
        self.plan = json.load(open(os.path.join(repo, "docs/production/hollowmere/H02/masterplan/village_core.plan.json"), encoding="utf-8"))
        L = np.load(os.path.join(repo, "docs/production/hollowmere/H01v2/landscape.npz"), allow_pickle=True)
        self.H, self.WAT, self.MAT = L["h"], L["water"], L["mat"]
        self.E, self.C = int(L["extent"]), int(L["cell"])
        self.palette = L["palette"]
        self.streets = {s["id"]: s for s in self.plan["streets"]}
        self.square = self.plan["square"]
        self.market = next(o for o in self.plan["open"] if o["id"] == "MarketPlace")["poly"]
        self.plots = {p["id"]: p for p in self.plan["plots"]}
        self._profiles()

    # ---- natural terrain
    def natural(self, x, z):
        fx, fz = (x + self.E) / self.C, (z + self.E) / self.C
        i, j = int(math.floor(fx)), int(math.floor(fz))
        tx, tz = fx - i, fz - j
        H = self.H
        a = H[j, i] * (1 - tx) + H[j, i + 1] * tx
        b = H[j + 1, i] * (1 - tx) + H[j + 1, i + 1] * tx
        return float(a * (1 - tz) + b * tz)

    def water(self, x, z):
        i, j = int(round((x + self.E) / self.C)), int(round((z + self.E) / self.C))
        return float(self.WAT[j, i])

    # ---- grading
    def _profiles(self):
        """street profiles: smoothed natural, pinned where streets meet the square and the market place"""
        ms = self.streets["MarketStreet"]["pts"]
        self.ms_len = line_station(ms[-1], ms)[2]
        sq_up = self.square["level_upper"]
        self.ms_h = lambda s: sq_up + 0.1 + (market_plane(*ms[-1]) - sq_up - 0.1) * smooth(s / self.ms_len) ** 0.9
        self.lane_prof = {}
        for sid in ("BackLane", "OvenPassage", "EastRoad", "MillLane"):
            pts = self.streets[sid]["pts"]
            tot = line_station(pts[-1], pts)[2]
            n = max(2, int(tot / 4))
            ss = np.linspace(0, tot, n + 1)
            hs = []
            for s in ss:
                p = self._at(pts, s)
                hs.append(self.natural(*p))
            hs = np.array(hs)
            for _ in range(6):
                hs[1:-1] = 0.25 * hs[:-2] + 0.5 * hs[1:-1] + 0.25 * hs[2:]
            if sid == "OvenPassage":
                hs[0] = market_plane(*pts[0])
            self.lane_prof[sid] = (ss, hs)

    @staticmethod
    def _at(pts, s):
        run = 0.0
        for a, b in zip(pts, pts[1:]):
            L = math.hypot(b[0] - a[0], b[1] - a[1])
            if run + L >= s:
                t = (s - run) / L if L else 0
                return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            run += L
        return pts[-1]

    def targets(self, x, z):
        """[(weight, target height, material)], later entries win"""
        p = (x, z)
        out = []
        # lanes and the east road (smoothed natural profile)
        for sid in ("MillLane", "BackLane", "EastRoad", "OvenPassage"):
            st = self.streets[sid]
            d, s, _ = line_station(p, st["pts"])
            w = 1 - smooth((d - st["half"] - 0.5) / 4.0)
            if w > 0:
                ss, hs = self.lane_prof[sid]
                out.append((w, float(np.interp(s, ss, hs)), "Cobblestone" if sid in ("MillLane", "OvenPassage") else "Ground",
                            d <= st["half"] + 0.3))
        # Market Street
        st = self.streets["MarketStreet"]
        d, s, _ = line_station(p, st["pts"])
        w = 1 - smooth((d - st["half"] - 1.0) / 5.0)
        if w > 0:
            out.append((w, self.ms_h(s), "Cobblestone", d <= st["half"] + 0.3))
        # the square: upper level and the quay below the quay wall
        sd = poly_dist(p, self.square["poly"])
        w = 1 - smooth((sd + 0.5) / 5.0)
        if w > 0:
            qa, qb = self.square["quay_edge"]
            side = (qb[0] - qa[0]) * (z - qa[1]) - (qb[1] - qa[1]) * (x - qa[0])
            quay = side > 0   # west of the quay edge (river side)
            lvl = self.square["level_quay"] if quay else self.square["level_upper"] - 0.012 * (x - 56)
            out.append((w, lvl, "Cobblestone", sd < 0))
        # the market place
        md = poly_dist(p, self.market)
        w = 1 - smooth((md + 0.5) / 6.0)
        if w > 0:
            out.append((w, market_plane(x, z), "Cobblestone", md < 0))
        return out

    def height(self, x, z):
        h = self.natural(x, z)
        for w, t, _, _ in self.targets(x, z):
            h = h + (t - h) * w
        for poly, fy in self.cuts:   # building interiors: ground taken down below the floor (air-carved in Studio)
            if inside((x, z), poly):
                h = min(h, fy - 0.4)
        return h

    def surface(self, x, z):
        mat = None
        for w, _, m, core in self.targets(x, z):
            if core:
                mat = m
        return mat

    # ---- plots
    def plot(self, pid):
        p = dict(self.plots[pid])
        p["floor_y"] = FLOOR.get(pid, p["floor_y"])
        return p

    # ---- Blender terrain for the review renders
    def blender_terrain(self, bpy, col, material, S, x0=-20, x1=236, z0=-300, z1=-130, step=1.0):
        nx, nz = int((x1 - x0) / step) + 1, int((z1 - z0) / step) + 1
        hs = np.zeros((nz, nx))
        surf = {}
        for j in range(nz):
            for i in range(nx):
                x, z = x0 + i * step, z0 + j * step
                hs[j, i] = self.height(x, z)
        verts = [(x0 + i * step, -(z0 + j * step), hs[j, i]) for j in range(nz) for i in range(nx)]
        faces, fm = [], []
        mats = ["Grass", "Cobble", "Earth", "Bank"]
        for j in range(nz - 1):
            for i in range(nx - 1):
                a = j * nx + i
                faces.append((a, a + 1, a + nx + 1, a + nx))
                x, z = x0 + (i + 0.5) * step, z0 + (j + 0.5) * step
                s = self.surface(x, z)
                slope = abs(hs[j, i + 1] - hs[j, i]) + abs(hs[j + 1, i] - hs[j, i])
                fm.append(1 if s == "Cobblestone" else 2 if s == "Ground" else 3 if slope > 2.2 * step else 0)
        me = bpy.data.meshes.new("Terrain_core")
        me.from_pydata([(v[0] * S, v[1] * S, v[2] * S) for v in verts], [], faces)
        for p in me.polygons:
            p.use_smooth = True
        uvl = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                v = me.vertices[me.loops[li].vertex_index].co
                uvl.data[li].uv = (v.x / S / 6.0, v.y / S / 6.0)
        ob = bpy.data.objects.new("Terrain_core", me)
        col.objects.link(ob)
        for m in mats:
            me.materials.append(terrain_material(bpy, m))
        for p, k in zip(me.polygons, fm):
            p.material_index = k
        # context ring (natural terrain, coarse) and the river
        X0, X1, Z0, Z1, st = -260, 460, -560, 160, 8.0
        nx2, nz2 = int((X1 - X0) / st) + 1, int((Z1 - Z0) / st) + 1
        v2, f2 = [], []
        for j in range(nz2):
            for i in range(nx2):
                x, z = X0 + i * st, Z0 + j * st
                inner = x0 + 2 < x < x1 - 2 and z0 + 2 < z < z1 - 2
                v2.append((x * S, -z * S, (self.natural(x, z) - (3.0 if inner else 0.0)) * S))
        for j in range(nz2 - 1):
            for i in range(nx2 - 1):
                a = j * nx2 + i
                f2.append((a, a + 1, a + nx2 + 1, a + nx2))
        me2 = bpy.data.meshes.new("Terrain_ring")
        me2.from_pydata(v2, [], f2)
        for p in me2.polygons:
            p.use_smooth = True
        ob2 = bpy.data.objects.new("Terrain_ring", me2)
        col.objects.link(ob2)
        me2.materials.append(terrain_material(bpy, "Grass"))
        wv, wf = [], []
        for j in range(nz2):
            for i in range(nx2):
                x, z = X0 + i * st, Z0 + j * st
                w = self.water(x, z)
                wv.append((x * S, -z * S, (w if w > -500 else -60) * S))
        for j in range(nz2 - 1):
            for i in range(nx2 - 1):
                a = j * nx2 + i
                if max(wv[a][2], wv[a + 1][2], wv[a + nx2][2], wv[a + nx2 + 1][2]) > -50 * S:
                    wf.append((a, a + 1, a + nx2 + 1, a + nx2))
        me3 = bpy.data.meshes.new("Water")
        me3.from_pydata(wv, [], wf)
        ob3 = bpy.data.objects.new("Water", me3)
        col.objects.link(ob3)
        me3.materials.append(terrain_material(bpy, "Water"))
        return ob


def terrain_material(bpy, kind):
    name = "MT_" + kind
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    cols = {"Grass": ((86, 116, 58), (122, 150, 74)), "Cobble": ((104, 98, 88), (150, 142, 126)),
            "Earth": ((104, 84, 62), (138, 114, 86)), "Bank": ((110, 104, 92), (140, 132, 118)), "Water": ((50, 82, 92), (60, 96, 104))}
    a, b = cols[kind]
    lin = lambda c: tuple((v / 255) ** 2.2 for v in c) + (1.0,)
    if kind == "Water":
        bs.inputs["Base Color"].default_value = lin(a)
        bs.inputs["Roughness"].default_value = 0.05
        return m
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.9 if kind == "Grass" else 2.5
    nt.links.new(tc.outputs["UV"], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = lin(a)
    ramp.color_ramp.elements[1].color = lin(b)
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    if kind == "Cobble":   # setts: a voronoi cell pattern darkens the joints
        vo = nt.nodes.new("ShaderNodeTexVoronoi")
        vo.feature = "DISTANCE_TO_EDGE"
        vo.inputs["Scale"].default_value = 9.0
        nt.links.new(tc.outputs["UV"], vo.inputs["Vector"])
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 0.0
        mr.inputs["From Max"].default_value = 0.08
        mr.inputs["To Min"].default_value = 0.35
        mr.inputs["To Max"].default_value = 1.0
        nt.links.new(vo.outputs["Distance"], mr.inputs["Value"])
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = 1.0
        nt.links.new(ramp.outputs[0], mx.inputs[6])
        nt.links.new(mr.outputs[0], mx.inputs[7])
        nt.links.new(mx.outputs[2], bs.inputs["Base Color"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.5
        nt.links.new(mr.outputs[0], bump.inputs["Height"])
        nt.links.new(bump.outputs[0], bs.inputs["Normal"])
    else:
        nt.links.new(ramp.outputs[0], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value = 0.92
    return m
