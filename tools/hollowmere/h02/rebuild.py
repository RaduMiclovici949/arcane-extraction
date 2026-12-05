"""Rebuild the H02 cottage from source, headless: textures, Blender scene, GLB + layout JSON, .blend.

blender -b --factory-startup --python-exit-code 1 -P tools/hollowmere/h02/rebuild.py -- <repo> <out_dir> [stage] [export_dir]

out_dir receives the .blend and textures/; export_dir (default out_dir) receives the GLB + layout JSON
(production: export_dir = art/export, the approved upload folder).

Proves the art does not depend on an open Blender/Studio session or untracked files: every input is in the repo
(scripts + generated textures). Pinned: Blender 5.3, numpy, Pillow. Verified 2026-12-05: two runs in separate
processes give identical layout JSON and GLB JSON chunk, bit-identical positions, indices, normals and images;
UVs/tangents differ by float noise only (<= 2.4e-7 / 1.5e-3, Blender's threaded evaluation).
The uploaded Roblox asset (Config/ArtAssets) is the runtime source; Util/ArtAssembly rebuilds it in any place.
"""
import os
import subprocess
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
repo, out = args[0], args[1]
stage = args[2] if len(args) > 2 else "rebuild"
export = args[3] if len(args) > 3 else out
os.makedirs(export, exist_ok=True)
H02 = os.path.join(repo, "tools", "hollowmere", "h02")
TEX = os.path.join(out, "textures")
os.makedirs(out, exist_ok=True)
# textures: numpy + Pillow outside Blender's Python (deterministic: seeded, band-limited noise)
subprocess.run([os.environ.get("HOLLOWMERE_PYTHON", "python"), "-I", "-X", "utf8", os.path.join(H02, "textures.py"), TEX],
               check=True)
src = open(os.path.join(H02, "cottage_scene.py"), encoding="utf-8").read()
src = src[: src.index("os.makedirs(OUT, exist_ok=True)")]  # the scene only; review renders are separate
ns = {"H02": H02, "STAGE": stage, "OUT": out, "VIEWS": None, "TEX": TEX}
exec(compile(src, "cottage_scene.py", "exec"), ns)
exp = open(os.path.join(H02, "cottage_export.py"), encoding="utf-8").read()
exec(compile(exp, "cottage_export.py", "exec"), {
    "G": ns["G"], "STAGE": stage,
    "OUT_GLB": os.path.join(export, f"H02_Cottage_{stage}.glb"),
    "OUT_JSON": os.path.join(export, f"H02_Cottage_{stage}.layout.json"),
})
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, f"H02_Cottage_{stage}.blend"))
print("REBUILD_DONE", out)
