"""Run inside Blender: blender --background asset.blend --python blender_measure.py -- output.json."""
import json
from pathlib import Path
import sys
import bpy

depsgraph = bpy.context.evaluated_depsgraph_get()
rows = []
for obj in sorted(bpy.context.scene.objects, key=lambda value: value.name):
    if obj.type != "MESH":
        continue
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    try:
        mesh.calc_loop_triangles()
        rows.append({"name": obj.name, "evaluatedTriangles": len(mesh.loop_triangles),
                     "dimensionsMeters": [round(x * bpy.context.scene.unit_settings.scale_length, 6)
                                          for x in evaluated.dimensions],
                     "worldMatrix": [list(row) for row in evaluated.matrix_world],
                     "materialSlots": [slot.name for slot in obj.material_slots]})
    finally:
        evaluated.to_mesh_clear()
output = Path(sys.argv[sys.argv.index("--") + 1])
output.write_text(json.dumps(rows, indent=2), encoding="utf-8")
