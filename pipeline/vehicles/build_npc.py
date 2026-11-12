"""
Blender (headless): the far, one-surface version of a traffic vehicle
(TrafficSystem: the light model beyond the full one's range).

    blender -b --python-exit-code 1 --python pipeline/vehicles/build_npc.py -- <game car.glb> <out.glb> [tris] [voxel] [--npc] [--wheels-in-body]

Copied from the avtodrom (pipeline/blender/build_parked_car.py, which made
game/assets/cars/lod/*_npc.glb and *_parked.glb) with two additions:
  * --wheels-in-body: the wheels stay in the body surface and no NpcWheel is
    written (a tractor's front and rear wheels differ in size; the game's far
    model then shows them still);
  * a material the LOOK table does not know (a kept textured one, "keep_*")
    takes its own base colour, or the mean colour of its image.

Decimating the game model part by part (build_car_lod.py) crumples it: the
body is many thin open shells, and collapsing them to a few percent tears
them into shards. Here the car is first rebuilt as one closed, even surface
(voxel remesh of everything outside the cabin), which then decimates cleanly
and symmetrically. The look of the original is carried over as vertex
colours taken from the nearest original face:
    rgb = surface colour, alpha = kind (1 paint, 0.5 glass, 0 anything else)
so the whole car is one surface with one material (car_parked.gdshader,
which tints the paint per instance).

--npc: the "other participants" cars that drive round the avtodrom
(src/game/traffic_cars.gd). The body is built without the wheels, and the
file also carries one wheel mesh ("NpcWheel", the left front wheel, centred
on its axle) and four empties Wheel_FL/FR/RL/RR at the wheel centres, so the
wheels can turn.
"""
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
NPC = "--npc" in argv
WHEELS_IN_BODY = "--wheels-in-body" in argv
# --no-remesh: a boxy model (a bus) decimates cleanly as it is; the voxels
# would close its flush windows into the body.
NO_REMESH = "--no-remesh" in argv
argv = [a for a in argv if not a.startswith("--")]
SRC, OUT = argv[0], argv[1]
BUDGET = int(argv[2]) if len(argv) > 2 else 2400
VOXEL = float(argv[3]) if len(argv) > 3 else 0.035 # m
WHEEL_BUDGET = 900

DROP = ("Interior", "SteeringWheel", "CollisionHull", "Gauge", "MirrorGlass")
# (colour, kind) per source material; anything else is dark trim.
LOOK = {
    "paint": ((1.0, 1.0, 1.0), 1.0),
    "window": ((0.05, 0.07, 0.09), 0.5),
    "lamp_glass": ((0.8, 0.82, 0.85), 0.5),
    "mirror": ((0.05, 0.07, 0.09), 0.5),
    "chrome": ((0.7, 0.72, 0.74), 0.0),
    "metal": ((0.55, 0.56, 0.58), 0.0),
    "rim": ((0.62, 0.63, 0.65), 0.0),
    "brake_disc": ((0.35, 0.35, 0.36), 0.0),
    "plate": ((0.85, 0.86, 0.86), 0.0),
    "lamp_red": ((0.55, 0.04, 0.03), 0.5),
    "lamp_orange": ((0.85, 0.4, 0.05), 0.5),
    "rubber": ((0.05, 0.05, 0.05), 0.0),
    "lamp_white": ((0.8, 0.82, 0.85), 0.5),
    "trim_black": ((0.05, 0.05, 0.055), 0.0),
}


def own_look(mat):
    """(colour, kind) of a material the table does not know: the mean of its
    image (sRGB pixels -> linear), else its base colour."""
    import numpy as np
    if mat is None:
        return DARK
    if mat.use_nodes:
        for nd in mat.node_tree.nodes:
            if nd.type == "TEX_IMAGE" and nd.image and nd.image.size[0] > 0:
                px = np.empty(nd.image.size[0] * nd.image.size[1] * 4, dtype=np.float32)
                nd.image.pixels.foreach_get(px)
                rgb = px.reshape(-1, 4)[:, :3].mean(axis=0)
                if nd.image.colorspace_settings.name == "sRGB":
                    rgb = rgb ** 2.2
                return (tuple(float(v) for v in rgb), 0.0)
            if nd.type == "BSDF_PRINCIPLED":
                c = nd.inputs["Base Color"].default_value
                return ((c[0], c[1], c[2]), 0.0)
    c = mat.diffuse_color
    return ((c[0], c[1], c[2]), 0.0)
DARK = ((0.07, 0.07, 0.075), 0.0)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene

for o in list(scene.objects):
    if o.type == "MESH" and o.name.startswith(DROP):
        bpy.data.objects.remove(o, do_unlink=True)
wheel_centres = {}
for o in scene.objects:
    if o.name.startswith("Wheel_") and o.type != "MESH":
        wheel_centres[o.name[:8]] = o.matrix_world.translation.copy()
meshes = [o for o in scene.objects if o.type == "MESH"]
for o in meshes:
    mw = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mw
for o in list(scene.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
wheel_parts = []
if NPC and not WHEELS_IN_BODY:
    wheel_parts = [o for o in meshes if o.name.startswith(("Spin_", "Hub_"))]
    meshes = [o for o in meshes if o not in wheel_parts]


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def join_with_look(objs, name):
    """Joins `objs` into one mesh whose face-corner colour carries the look."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    out = bpy.context.view_layer.objects.active
    out.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    c = out.data.color_attributes.new("Look", "FLOAT_COLOR", "CORNER")
    names = [m.name.split(".")[0] if m else "" for m in out.data.materials]
    looks = [LOOK[n] if n in LOOK else own_look(m) for n, m in zip(names, out.data.materials)]
    # A textured material: the colour under each face (its UV centre).
    texels = [None if n in LOOK else image_of(m) for n, m in zip(names, out.data.materials)]
    uv = out.data.uv_layers.active
    for poly in out.data.polygons:
        mi = poly.material_index
        rgb, kind = looks[mi] if mi < len(looks) else DARK
        if mi < len(texels) and texels[mi] is not None and uv is not None:
            arr = texels[mi]
            h, w = arr.shape[:2]
            u = sum(uv.data[li].uv[0] for li in poly.loop_indices) / poly.loop_total
            v = sum(uv.data[li].uv[1] for li in poly.loop_indices) / poly.loop_total
            px = arr[int((v % 1.0) * (h - 1)), int((u % 1.0) * (w - 1))]
            rgb = tuple(float(x) ** 2.2 for x in px[:3])
        for li in poly.loop_indices:
            c.data[li].color = (rgb[0], rgb[1], rgb[2], kind)
    return out


_images = {}


def image_of(mat):
    """The material's colour image as an (h, w, 4) array (rows bottom-up, as
    Blender keeps them and as UV v runs), or None."""
    import numpy as np
    if mat is None or not mat.use_nodes:
        return None
    for nd in mat.node_tree.nodes:
        if nd.type == "TEX_IMAGE" and nd.image and nd.image.size[0] > 0:
            im = nd.image
            if im.name not in _images:
                px = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
                im.pixels.foreach_get(px)
                _images[im.name] = px.reshape(im.size[1], im.size[0], 4)
            return _images[im.name]
    return None


# 1. One reference mesh with the look baked into a face-corner colour.
ref = join_with_look(meshes, "Ref")
before = tris(ref)

# 2. A closed, even copy of the whole car, decimated symmetrically.
car = ref.copy()
car.data = ref.data.copy()
car.name = "CarParked"
scene.collection.objects.link(car)
only(car)
# The models' panels are open single skins (the build's remesh thickened
# some, not all): a thickness first, or the voxels lose them.
if not NO_REMESH:
    sol = car.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = VOXEL * 1.5
    sol.offset = -1.0
    bpy.ops.object.modifier_apply(modifier=sol.name)
    rm = car.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = VOXEL
    rm.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rm.name)
dims = car.dimensions
sym_axis = "X" if dims.x < dims.y else "Y"
dec = car.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, BUDGET / max(1, tris(car)))
dec.use_collapse_triangulate = True
dec.use_symmetry = True
dec.symmetry_axis = sym_axis
bpy.ops.object.modifier_apply(modifier=dec.name)

# 3. Colours back from the nearest original face.
for a in list(car.data.color_attributes):
    car.data.color_attributes.remove(a)
car.data.color_attributes.new("Look", "FLOAT_COLOR", "CORNER")
dt = car.modifiers.new("look", "DATA_TRANSFER")
dt.object = ref
dt.use_loop_data = True
dt.data_types_loops = {"COLOR_CORNER"}
dt.loop_mapping = "POLYINTERP_NEAREST"
bpy.ops.object.modifier_apply(modifier=dt.name)
bpy.ops.object.shade_smooth_by_angle(angle=0.7)
bpy.data.objects.remove(ref, do_unlink=True)

car.data.materials.clear()
car.data.materials.append(bpy.data.materials.new("car_parked"))
print(f"PARKED {SRC}: {before} -> {tris(car)} tris")

if NPC and WHEELS_IN_BODY:
    for key, pos in wheel_centres.items():
        e = bpy.data.objects.new(key, None)
        e.location = pos
        scene.collection.objects.link(e)
    print(f"NPC wheels in the body, centres {sorted(wheel_centres)}")
elif NPC:
    # One wheel (the front left), moved to the origin; the game places four
    # copies at the empties and mirrors the right-hand ones.
    fl = [o for o in wheel_parts if o.name.endswith("_FL")]
    others = [o.name for o in wheel_parts if o not in fl]
    wheel = join_with_look(fl, "NpcWheel")
    centre = wheel_centres.get("Wheel_FL")
    if centre is None:
        centre = sum((v.co for v in wheel.data.vertices), wheel.data.vertices[0].co * 0) / len(wheel.data.vertices)
    for v in wheel.data.vertices:
        v.co -= centre
    only(wheel)
    dec = wheel.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, WHEEL_BUDGET / max(1, tris(wheel)))
    dec.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=dec.name)
    bpy.ops.object.shade_smooth_by_angle(angle=0.6)
    wheel.data.materials.clear()
    wheel.data.materials.append(car.data.materials[0])
    for name in others:
        if name in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
    for key, pos in wheel_centres.items():
        e = bpy.data.objects.new(key, None)
        e.location = pos
        scene.collection.objects.link(e)
    print(f"NPC wheel: {tris(wheel)} tris, centres {sorted(wheel_centres)}")

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True,
                          export_normals=True, export_tangents=False, export_materials="EXPORT",
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_animations=False)
