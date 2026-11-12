"""
Blender (headless): what a source vehicle is made of, plus four preview
renders (front, side, rear, three-quarter) to check axes, scale and logos.

    blender -b --python-exit-code 1 --python pipeline/vehicles/inspect_src.py -- <src.glb|src.blend> <out_dir> [--no-render]

Prints every mesh object (triangles, materials, world bounds) and the
material list with their image textures.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
RENDER = "--no-render" not in argv
os.makedirs(OUT, exist_ok=True)

if SRC.lower().endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=SRC)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def wbounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


meshes = [o for o in scene.objects if o.type == "MESH" and o.visible_get()]
total = 0
for o in sorted(meshes, key=lambda o: o.name):
    mn, mx = wbounds([o])
    n = tris(o)
    total += n
    mats = [s.material.name if s.material else "-" for s in o.material_slots]
    print(f"OBJ {o.name:40s} tris={n:7d} parent={o.parent.name if o.parent else '-':20s} "
          f"min=({mn.x:.3f},{mn.y:.3f},{mn.z:.3f}) max=({mx.x:.3f},{mx.y:.3f},{mx.z:.3f}) mats={mats}")
for o in scene.objects:
    if o.type != "MESH":
        print(f"NODE {o.type} {o.name} parent={o.parent.name if o.parent else '-'} loc={tuple(round(v, 3) for v in o.matrix_world.translation)}")
for m in bpy.data.materials:
    imgs = []
    if m.use_nodes and m.node_tree:
        for nd in m.node_tree.nodes:
            if nd.type == "TEX_IMAGE" and nd.image:
                imgs.append(f"{nd.image.name}:{nd.image.size[0]}x{nd.image.size[1]}")
    col = tuple(round(c, 2) for c in m.diffuse_color)
    print(f"MAT {m.name:30s} users={m.users} col={col} imgs={imgs}")
mn, mx = wbounds(meshes)
print(f"TOTAL tris={total} objects={len(meshes)} bounds min={tuple(round(v, 3) for v in mn)} max={tuple(round(v, 3) for v in mx)} "
      f"size={tuple(round(v, 3) for v in (mx - mn))}")

if RENDER:
    for o in scene.objects:
        if o.type in ("CAMERA", "LIGHT"):
            o.hide_render = True
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_cavity = False
    scene.render.resolution_x = 900
    scene.render.resolution_y = 600
    scene.render.film_transparent = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    cam_data = bpy.data.cameras.new("insp")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("insp", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    c = (mn + mx) * 0.5
    size = (mx - mn)
    cam_data.ortho_scale = max(size.x, size.y, size.z) * 1.15
    dist = max(size) * 3.0
    views = {"front_plusY": Vector((0, 1, 0)), "side_minusX": Vector((-1, 0, 0)), "rear_minusY": Vector((0, -1, 0)),
             "q34": Vector((-1, 1, 0.6)).normalized(), "top": Vector((0, 0.0001, 1)).normalized()}
    for name, d in views.items():
        cam.location = c + d * dist
        direction = c - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        cam_data.clip_end = dist * 4
        scene.render.filepath = os.path.join(OUT, name + ".png")
        bpy.ops.render.render(write_still=True)
    print("RENDERED", OUT)
