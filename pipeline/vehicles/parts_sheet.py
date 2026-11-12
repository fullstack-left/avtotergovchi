"""
Blender (headless): renders every mesh object of a source vehicle on its own
(the whole vehicle framed, from the front-left and the rear-right three
quarters), to tell which object is the body, the glass, a lamp, a badge...

    blender -b --python-exit-code 1 --python pipeline/vehicles/parts_sheet.py -- <src.glb|.blend> <out_dir> [min_tris]

Writes <out_dir>/<object>.png; pipeline/vehicles/contact_sheet.py lays them out.
"""
import os
import re
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
MIN_TRIS = int(argv[2]) if len(argv) > 2 else 1
os.makedirs(OUT, exist_ok=True)
if SRC.lower().endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=SRC)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene
meshes = [o for o in scene.objects if o.type == "MESH" and o.visible_get() and len(o.data.polygons) >= MIN_TRIS]
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
c = (mn + mx) * 0.5
size = max(mx - mn)
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x = 360
scene.render.resolution_y = 240
cam_data = bpy.data.cameras.new("sheet")
cam_data.type = "ORTHO"
cam_data.ortho_scale = size * 1.1
cam_data.clip_end = size * 10
cam = bpy.data.objects.new("sheet", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
for o in scene.objects:
    if o.type == "LIGHT":
        o.hide_render = True
dirs = [Vector((1, 1, 0.7)).normalized(), Vector((-1, -1, 0.7)).normalized()]
for o in meshes:
    for other in meshes:
        other.hide_render = other is not o
    for k, d in enumerate(dirs):
        cam.location = c + d * size * 3
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        safe = re.sub(r"[^A-Za-z0-9_.-]", "_", o.name)
        scene.render.filepath = os.path.join(OUT, f"{safe}__{k}.png")
        bpy.ops.render.render(write_still=True)
print("PARTS", len(meshes))
