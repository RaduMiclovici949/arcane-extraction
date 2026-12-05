"""Render the H01 v2 review views in Blender (after blender_preview2.py).
    exec(open(path).read(), {"NPZ": ..., "SCENE": ..., "OUT": dir, "VIEWS": {name: ((x, z), eye_h, (tx, tz), target_h, lens)}})
"""
import os

import bpy
import numpy as np
from mathutils import Vector

sc = bpy.data.scenes[globals().get("SCENE", "Hollowmere_H01v2")]
d = np.load(globals()["NPZ"])
h = d["h"]
E, C = float(d["extent"]), float(d["cell"])


def g(x, z):
    return float(h[int(round((z + E) / C)), int(round((x + E) / C))])


def B(x, y, z):
    return Vector((x * 0.28, -z * 0.28, y * 0.28))


cam = sc.camera
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
for name, (e, eh, t, th, lens) in globals()["VIEWS"].items():
    eye, tgt = B(e[0], g(*e) + eh, e[1]), B(t[0], g(*t) + th, t[1])
    cam.location = eye
    cam.rotation_euler = (tgt - eye).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    sc.render.filepath = os.path.join(globals()["OUT"], name + ".png")
    bpy.ops.render.render(write_still=True, scene=sc.name)
print("rendered", list(globals()["VIEWS"]))
