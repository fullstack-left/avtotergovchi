"""
Blender (headless): a traffic vehicle for the game from a downloaded model.

    blender -b --python-exit-code 1 --python pipeline/vehicles/build_vehicle.py -- <id> [--no-render]

The recipe of each vehicle (source file, how it is turned, what each source
object / material becomes, triangle budgets, plate heights) is in
pipeline/vehicles/vehicle_specs.py. The result follows the conventions of the
avtodrom's car builds (avtodrom/pipeline/blender/build_*.py), so the vehicle
drops into the game's code paths (Car.MODELS, TrafficSystem):

  * front +Y in Blender (-Z in Godot), driver's side -X, metres; origin midway
    between the front and the rearmost axle, the tyres on z = 0;
  * one "Body" mesh with the game's semantic materials by name (paint - the
    traffic colour, window - the tint, trim_black, chrome, metal, rubber, rim,
    lamp_glass, lamp_white, lamp_red, lamp_orange, mirror...) or a kept,
    renamed textured material (<= 1024 px);
  * wheels: an empty Wheel_FL/FR/RL/RR at each wheel centre with the wheel
    mesh Spin_XX under it (origin at the centre);
  * lamps as their own single-material meshes: Lamp_Head, Lamp_Tail,
    Lamp_Brake, Lamp_Reverse, Lamp_TurnFL/FR/RL/RR/SL/SR;
  * no interior: the traffic's windows are a dark tint.

Writes game/assets/cars/<id>/<id>.glb, assets-src/vehicles/work/<id>.json
(the numbers for Car.MODELS: front, rear, half_width, height, plates, wheels)
and preview renders in assets-src/vehicles/review/<id>/.
"""
import json
import math
import os
import re
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import vehicle_specs  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
VID = argv[0]
RENDER = "--no-render" not in argv
CFG = vehicle_specs.VEHICLES[VID]
OUT_GLB = os.path.join(ROOT, "game", "assets", "cars", VID, VID + ".glb")
OUT_JSON = os.path.join(ROOT, "assets-src", "vehicles", "work", VID + ".json")
REVIEW = os.path.join(ROOT, "assets-src", "vehicles", "review", VID)
for d in (os.path.dirname(OUT_GLB), os.path.dirname(OUT_JSON), REVIEW):
    os.makedirs(d, exist_ok=True)

# Colours of the semantic materials (previews and the far model's look; the
# game puts its own PBR set on them by name, Car._apply_materials).
SEM_COLOUR = {
    "paint": (0.93, 0.94, 0.95, 1), "trim_black": (0.035, 0.035, 0.038, 1), "rim": (0.78, 0.79, 0.8, 1),
    "rubber": (0.045, 0.045, 0.048, 1), "metal": (0.6, 0.61, 0.62, 1), "chrome": (0.86, 0.87, 0.88, 1),
    "window": (0.03, 0.05, 0.06, 1), "lamp_glass": (0.8, 0.82, 0.86, 1), "lamp_white": (0.82, 0.84, 0.86, 1),
    "lamp_red": (0.42, 0.03, 0.03, 1), "lamp_orange": (0.75, 0.33, 0.02, 1), "mirror": (0.5, 0.52, 0.55, 1),
    "plate": (0.92, 0.93, 0.94, 1), "headlamp": (0.09, 0.095, 0.1, 1), "brake_disc": (0.42, 0.4, 0.38, 1),
}
TURN_NAMES = ("TurnF", "TurnS", "TurnR", "TurnAuto")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection
src_path = os.path.join(ROOT, CFG["src"])
bpy.ops.import_scene.gltf(filepath=src_path)
# Texture fixes (cfg "texture_fix": {source material: function in
# vehicle_specs}): the maker's marks painted over, recolouring.
for mname, fn in CFG.get("texture_fix", {}).items():
    import numpy as np
    m = bpy.data.materials[mname]
    for nd in m.node_tree.nodes:
        if nd.type == "TEX_IMAGE" and nd.image and nd.image.colorspace_settings.name == "sRGB":
            im = nd.image
            w, h = im.size
            px = np.empty(w * h * 4, dtype=np.float32)
            im.pixels.foreach_get(px)
            arr = px.reshape(h, w, 4)[::-1].copy()
            getattr(vehicle_specs, fn)(arr)
            im.pixels.foreach_set(arr[::-1].ravel())
            im.update()
            im.pack()
            im.save(filepath=os.path.join(REVIEW, f"texture_{im.name}.png"))
            print("TEXTURE fixed", mname, im.name, w, h)
# The game's material names ("chrome", "mirror"...) are kept free for ours.
for m in list(bpy.data.materials):
    m.name = "src_" + m.name


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


# ---------------------------------------------------------------- flatten
# Every visible mesh baked into world space, as a plain object with its own
# mesh data; the hierarchy and empties go.
flat = []
for o in list(scene.objects):
    if o.type != "MESH" or not o.visible_get() or len(o.data.polygons) == 0:
        continue
    me = o.data.copy()
    me.transform(o.matrix_world)
    n = bpy.data.objects.new("src:" + o.name, me)
    coll.objects.link(n)
    flat.append(n)
for o in list(scene.objects):
    if not o.name.startswith("src:"):
        bpy.data.objects.remove(o, do_unlink=True)
for o in flat:
    o.name = o.name[4:]
print(f"SOURCE {src_path}: {sum(tri_count(o) for o in flat)} tris in {len(flat)} objects")


def mat_name(o, poly):
    mats = o.data.materials
    m = mats[poly.material_index] if poly.material_index < len(mats) else None
    return m.name.removeprefix("src_") if m else ""


RULES = CFG["rules"]


def role_of(o, poly, c, use_where):
    mn = mat_name(o, poly)
    for r in RULES:
        if "obj" in r and not re.search(r["obj"], o.name):
            continue
        if "mat" in r and not re.search(r["mat"], mn):
            continue
        if "where" in r:
            if not use_where:
                return None # decided after the vehicle is placed
            if not r["where"](c):
                continue
        return r["role"]
    return CFG.get("default", "trim_black")


def keep_faces(o, keep, name):
    """New object with the faces of `o` whose index is in `keep`."""
    me = o.data.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    dead = [f for f in bm.faces if f.index not in keep]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(me)
    bm.free()
    n = bpy.data.objects.new(name, me)
    coll.objects.link(n)
    return n


# ---------------------------------------------------------------- place
rot = Matrix.Rotation(math.radians(CFG.get("rot", 0.0)), 4, "Z")
pre = Matrix.Scale(CFG.get("scale", 1.0), 4) @ rot
for o in flat:
    o.data.transform(pre)
# The wheels (rules without a position test that name a wheel role).
wheel_pts = []
for o in flat:
    for p in o.data.polygons:
        r = role_of(o, p, None, False)
        if r and r.startswith("wheel"):
            wheel_pts.extend(o.data.vertices[v].co.copy() for v in p.vertices)
assert wheel_pts, "no wheel geometry found"
lo = Vector((min(p.x for p in wheel_pts), min(p.y for p in wheel_pts), min(p.z for p in wheel_pts)))
hi = Vector((max(p.x for p in wheel_pts), max(p.y for p in wheel_pts), max(p.z for p in wheel_pts)))
mid = (lo + hi) * 0.5


def quadrant(p, centre):
    return ("F" if p.y > centre.y else "R") + ("L" if p.x < centre.x else "R")


def wheel_boxes(pts, centre):
    boxes = {}
    for p in pts:
        k = quadrant(p, centre)
        a, b = boxes.get(k, (p.copy(), p.copy()))
        boxes[k] = (Vector(map(min, a, p)), Vector(map(max, b, p)))
    return boxes


boxes = wheel_boxes(wheel_pts, mid)
assert len(boxes) == 4, f"wheel quadrants: {sorted(boxes)}"
y_front = (boxes["FL"][0].y + boxes["FL"][1].y + boxes["FR"][0].y + boxes["FR"][1].y) / 4
y_rear = (boxes["RL"][0].y + boxes["RL"][1].y + boxes["RR"][0].y + boxes["RR"][1].y) / 4
s = 1.0
if "wheelbase" in CFG:
    s = CFG["wheelbase"] / (y_front - y_rear)
place = Matrix.Scale(s, 4) @ Matrix.Translation(Vector((-mid.x, -(y_front + y_rear) / 2, -lo.z)))
for o in flat:
    o.data.transform(place)
wheel_pts = [place @ p for p in wheel_pts]
boxes = wheel_boxes(wheel_pts, Vector((0, 0, 0)))
WHEELS = {}
for k, (a, b) in boxes.items():
    # The centre from the tyre's full height (the bbox may hold a hub that
    # sticks out sideways); radius = half the height.
    c = (a + b) * 0.5
    WHEELS[k] = {"centre": c, "radius": (b.z - a.z) * 0.5, "x": (a.x, b.x)}
print("SCALE", round(s, 4), "WHEELS", {k: (tuple(round(v, 3) for v in w["centre"]), round(w["radius"], 3))
                                       for k, w in WHEELS.items()})


def in_wheel(c):
    for k, w in WHEELS.items():
        wc = w["centre"]
        if w["x"][0] - 0.02 <= c.x <= w["x"][1] + 0.02 and (Vector((0, c.y, c.z)) - Vector((0, wc.y, wc.z))).length \
                < w["radius"] * CFG.get("wheel_capture", 0.0):
            return k
    return None


# ---------------------------------------------------------------- sort the faces
all_pts = [v.co for o in flat for v in o.data.vertices]
Y_MAX = max(p.y for p in all_pts)
Y_MIN = min(p.y for p in all_pts)
parts = {} # role -> [objects]
for o in flat:
    groups = {}
    for p in o.data.polygons:
        c = p.center
        r = role_of(o, p, c, True)
        if r != "drop" and not r.startswith(("wheel:", "lamp:")) and in_wheel(c):
            r = "wheel:" + CFG.get("wheel_capture_mat", "rim")
        if r.startswith("lamp:"):
            _, kind, sem_name = r.split(":")
            if kind == "TurnAuto":
                kind = "TurnF" if c.y > Y_MAX - CFG.get("turn_end", 0.7) else (
                    "TurnR" if c.y < Y_MIN + CFG.get("turn_end", 0.7) else "TurnS")
            if kind.startswith("Turn"):
                kind += "L" if c.x < 0 else "R"
            r = f"lamp:{kind}:{sem_name}"
        groups.setdefault(r, set()).add(p.index)
    for r, faces in groups.items():
        if r == "drop":
            continue
        parts.setdefault(r, []).append(keep_faces(o, faces, f"{o.name}|{r}"))
    bpy.data.objects.remove(o, do_unlink=True)

# Added geometry (cfg "add_boxes": [(role, (x0, y0, z0), (x1, y1, z1)), ...],
# final metres): e.g. a tow truck's deck on a lorry's chassis.
for k, (r, a, b) in enumerate(CFG.get("add_boxes", [])):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    lo_v, hi_v = Vector(a), Vector(b)
    for v in bm.verts:
        v.co = Vector((lo_v.x if v.co.x < 0 else hi_v.x, lo_v.y if v.co.y < 0 else hi_v.y,
                       lo_v.z if v.co.z < 0 else hi_v.z))
    me = bpy.data.meshes.new(f"box{k}")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(f"box{k}|{r}", me)
    coll.objects.link(o)
    parts.setdefault(r, []).append(o)

# ---------------------------------------------------------------- materials
sem = {}


def sem_mat(name):
    if name not in sem:
        m = bpy.data.materials.new(name)
        m.diffuse_color = SEM_COLOUR.get(name, (0.5, 0.5, 0.5, 1))
        sem[name] = m
    return sem[name]


def set_single(o, mat):
    me = o.data
    me.materials.clear()
    me.materials.append(mat)
    for p in me.polygons:
        p.material_index = 0


def keep_material(o, new_name):
    """Keeps the source's (textured) material under a game name; its images
    are scaled down to 1024 px at most."""
    m = o.data.materials[0] if o.data.materials else None
    if m is None:
        set_single(o, sem_mat("trim_black"))
        return
    if not m.name.startswith("keep_"):
        m.name = "keep_" + new_name
        if m.use_nodes:
            # Only the colour map goes to the game (no normal / roughness maps).
            nt = m.node_tree
            for nd in nt.nodes:
                if nd.type == "BSDF_PRINCIPLED":
                    for inp in nd.inputs:
                        if inp.name not in ("Base Color", "Alpha"):
                            for link in list(inp.links):
                                nt.links.remove(link)
            for nd in list(nt.nodes):
                if nd.type == "TEX_IMAGE" and not any(l.to_socket.name in ("Base Color", "Alpha", "Color", "Fac")
                                                     for out in nd.outputs for l in out.links):
                    nt.nodes.remove(nd)
            for nd in m.node_tree.nodes:
                if nd.type == "TEX_IMAGE" and nd.image and max(nd.image.size) > 1024:
                    w, h = nd.image.size
                    k = 1024 / max(w, h)
                    nd.image.scale(max(1, int(w * k)), max(1, int(h * k)))
    set_single(o, m)


for r, objs in parts.items():
    kind = r.split(":")
    for o in objs:
        if "keep" in kind:
            keep_material(o, kind[-1])
        else:
            set_single(o, sem_mat(kind[-1]))


# ---------------------------------------------------------------- simplify
def drop_specks(o, min_size):
    """Removes loose pieces smaller than min_size every way (bolts, clips)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    dead = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        piece = []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            piece.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        pts = [v.co for g in piece for v in g.verts]
        size = Vector((max(p.x for p in pts) - min(p.x for p in pts), max(p.y for p in pts) - min(p.y for p in pts),
                       max(p.z for p in pts) - min(p.z for p in pts)))
        if max(size) < min_size:
            dead.extend(piece)
    if dead:
        bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def clean(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    # Flat areas made of many triangles: one polygon (no visible change).
    if CFG.get("dissolve_deg", 0.6) > 0:
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(CFG.get("dissolve_deg", 0.6)), verts=bm.verts,
                                 edges=bm.edges, delimit={"MATERIAL", "SEAM", "UV"})
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()


def decimate(o, ratio):
    if ratio >= 0.999 or tri_count(o) < 24:
        return
    activate(o)
    mod = o.modifiers.new("dec", "DECIMATE")
    mod.ratio = max(ratio, 0.01)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def budget_group(objs, budget):
    for o in objs:
        clean(o)
    n = sum(tri_count(o) for o in objs)
    for _ in range(4):
        # Small pieces barely shrink: the big ones take up the rest.
        now = sum(tri_count(o) for o in objs)
        if now <= budget * 1.03:
            break
        small = sum(tri_count(o) for o in objs if tri_count(o) < 24)
        ratio = max(budget - small, budget * 0.3) / max(now - small, 1)
        for o in objs:
            decimate(o, ratio)
    return n, sum(tri_count(o) for o in objs)


# Remeshing (cfg "remesh": {role: voxel size}): a source body that collapse
# decimation tears apart (a dense triangle soup) is first rebuilt as one
# even surface, which then decimates cleanly (as build_npc.py does).
for r, voxel in CFG.get("remesh", {}).items():
    objs = parts.get(r, [])
    if not objs:
        continue
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    n0 = tri_count(o)
    # The panels are open single skins: given a thickness first, or the
    # voxels find no inside and drop them.
    sol = o.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = voxel * 2.2
    sol.offset = 1.0
    bpy.ops.object.modifier_apply(modifier=sol.name)
    mod = o.modifiers.new("remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel
    mod.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    set_single(o, sem_mat(r.split(":")[-1]))
    parts[r] = [o]
    print(f"REMESH {r}: {n0} -> {tri_count(o)} tris")

body_objs = [o for r, objs in parts.items() if not r.startswith(("wheel:", "lamp:")) for o in objs]
lamp_objs = [o for r, objs in parts.items() if r.startswith("lamp:") for o in objs]
for o in body_objs:
    drop_specks(o, CFG.get("min_piece", 0.025))
budgets = CFG["budget"]
n0, n1 = budget_group(body_objs, budgets["body"])
print(f"BODY {n0} -> {n1}")
n0, n1 = budget_group(lamp_objs, budgets.get("lamps", 1500))
print(f"LAMPS {n0} -> {n1}")


def join(objs, name):
    alive = []
    for o in objs:
        if o is None:
            continue
        if len(o.data.polygons):
            alive.append(o)
        else:
            bpy.data.objects.remove(o, do_unlink=True)
    objs = alive
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    res.name = name
    res.data.name = name
    activate(res)
    bpy.ops.object.material_slot_remove_unused()
    return res


def smooth(o, deg):
    activate(o)
    if o.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(deg))


body = join(body_objs, "Body")
smooth(body, CFG.get("smooth_deg", 35))
if CFG.get("weighted_normals"):
    # Remeshed panels: the face-weighted normals keep the big flat panels
    # flat (the voxel surface's small bevels no longer bend their shading
    # into blotches); exported as custom normals.
    activate(body)
    wn = body.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)


def lamp_piece(name, centre, w, h, depth, shape):
    """A lamp lens facing along Y (front +Y / rear -Y): a thin box, or a
    disc (12 sides) for a round lamp."""
    bm = bmesh.new()
    if shape == "round":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.5, radius2=0.5, depth=1.0)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    else:
        bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(w, depth, h), verts=bm.verts)
    bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    coll.objects.link(o)
    return o


# Lamps added on a surface (cfg "surface_lamps": [(role, end, x, z, w, h,
# shape)], end +1 front / -1 rear): for a model whose lamps are only painted
# in its texture (the tractor). A ray along the car from that end finds the
# surface at (x, z); the lens stands 1.5 cm proud of it.
if CFG.get("surface_lamps"):
    bvh0 = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    reach = max(abs(v.co.y) for v in body.data.vertices) + 1.0
    for k, (r, end, x, z, w, h, shape) in enumerate(CFG["surface_lamps"]):
        hit, _, _, _ = bvh0.ray_cast(Vector((x, end * reach, z)), Vector((0, -end, 0)), reach * 2.0)
        if hit is None:
            print("LAMPS miss", r, end, x, z)
            continue
        lp = lamp_piece(f"slamp{k}", Vector((x, hit.y + end * 0.005, z)), w, h, 0.03, shape)
        _, kind, sem_name = r.split(":")
        set_single(lp, sem_mat(sem_name))
        parts.setdefault(r, []).append(lp)

# Lamps: one mesh (one material) per lamp.
lamps = {}
for r, objs in parts.items():
    if r.startswith("lamp:"):
        lamps.setdefault(r.split(":")[1], []).extend(objs)
lamp_nodes = []
for kind, objs in lamps.items():
    lm = join(objs, "Lamp_" + kind)
    if lm:
        # A lens whose faces point into the car is culled from outside (the
        # Damas's front-left indicator showed the black trim behind it, pale
        # beside the orange right one): turned to face out, away from the
        # car's vertical axis.
        bm = bmesh.new()
        bm.from_mesh(lm.data)
        area = max(sum(f.calc_area() for f in bm.faces), 1e-9)
        c = sum((f.calc_center_median() * f.calc_area() for f in bm.faces), Vector()) / area
        n = sum((f.normal * f.calc_area() for f in bm.faces), Vector())
        # (Only an open lens: a closed lamp body's normals sum to about zero.)
        if n.length > 0.3 * area and n.dot(Vector((c.x, c.y, 0.0))) < 0.0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            bm.to_mesh(lm.data)
            print(f"LAMPS {lm.name}: faces turned outward")
        bm.free()
        smooth(lm, 40)
        lamp_nodes.append(lm)

# Wheels: per corner, the pieces in that quadrant; origin at the centre.
def lathed_tyre(name, radius, x0, x1, inner):
    """A clean tyre (the sources' treaded ones fall apart when decimated):
    a rounded ring about the X axis from x0 to x1."""
    w = x1 - x0
    rr = min(0.035, w * 0.2, radius * 0.12)
    r_in = radius * inner
    prof = [(r_in, x0 + 0.01), (radius - rr, x0), (radius - rr * 0.3, x0 + rr * 0.3), (radius, x0 + rr),
            (radius, x1 - rr), (radius - rr * 0.3, x1 - rr * 0.3), (radius - rr, x1), (r_in, x1 - 0.01)]
    seg = 28
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rings.append([bm.verts.new((x, r * math.cos(a), r * math.sin(a))) for r, x in prof])
    for i in range(seg):
        r0, r1 = rings[i], rings[(i + 1) % seg]
        for j in range(len(prof) - 1):
            bm.faces.new((r0[j], r1[j], r1[j + 1], r0[j + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sem_mat("rubber"))
    o = bpy.data.objects.new(name, me)
    coll.objects.link(o)
    return o


wheel_objs = [o for r, objs in parts.items() if r.startswith("wheel:") for o in objs]
per_corner = {k: [] for k in WHEELS}
tyre_x = {}
TYRE = CFG.get("tyre")
for o in wheel_objs:
    for k in WHEELS:
        faces = {p.index for p in o.data.polygons if quadrant(p.center, Vector((0, 0, 0))) == k}
        if not faces:
            continue
        piece = keep_faces(o, faces, f"{o.name}|{k}")
        if TYRE and piece.data.materials[0].name == "rubber":
            xs = [v.co.x for v in piece.data.vertices]
            a, b = tyre_x.get(k, (min(xs), max(xs)))
            tyre_x[k] = (min(a, min(xs)), max(b, max(xs)))
            bpy.data.objects.remove(piece, do_unlink=True)
            continue
        per_corner[k].append(piece)
    bpy.data.objects.remove(o, do_unlink=True)
wheel_nodes = []
for k, objs in per_corner.items():
    n0, n1 = budget_group(objs, budgets.get("wheel", 700))
    c = WHEELS[k]["centre"]
    if TYRE and k in tyre_x:
        t = lathed_tyre(f"tyre|{k}", WHEELS[k]["radius"], tyre_x[k][0], tyre_x[k][1], TYRE.get("inner", 0.64))
        t.data.transform(Matrix.Translation(Vector((0, c.y, c.z))))
        objs.append(t)
    spin = join(objs, "Spin_" + k)
    spin.data.transform(Matrix.Translation(-c))
    smooth(spin, 40)
    empty = bpy.data.objects.new("Wheel_" + k, None)
    coll.objects.link(empty)
    empty.location = c
    spin.parent = empty
    spin.matrix_parent_inverse = Matrix.Identity(4)
    spin.matrix_basis = Matrix.Identity(4)
    wheel_nodes.append(empty)
    print(f"WHEEL {k}: {n0} -> {n1} tris (+ tyre), {tri_count(spin)} in all")

for o in list(scene.objects):
    if o.type == "MESH" and not (o.name in ("Body",) or o.name.startswith(("Lamp_", "Spin_"))):
        print("STRAY", o.name, tri_count(o))
        bpy.data.objects.remove(o, do_unlink=True)
meshes = [o for o in scene.objects if o.type == "MESH"]
total = sum(tri_count(o) for o in meshes)
print(f"TOTAL {total} tris, materials {sorted({m.name for o in meshes for m in o.data.materials})}")

# ---------------------------------------------------------------- numbers
pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
paint_pts = [body.matrix_world @ body.data.vertices[v].co for p in body.data.polygons
             if body.data.materials[p.material_index].name == "paint" and p.center.z < 0.9 for v in p.vertices]
if not paint_pts:
    paint_pts = pts
front = max(p.y for p in pts)
rear = -min(p.y for p in pts)
half_w = max(abs(p.x) for p in paint_pts)
height = max(p.z for p in pts)
bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())


def godot(v):
    return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]


plates = []
for end, pl in zip((1, -1), CFG["plates"]):
    if pl is None:
        continue
    z, x = pl
    origin = Vector((x, end * (front + 1.0), z))
    hit, normal, _, _ = bvh.ray_cast(origin, Vector((0, -end, 0)), 5.0)
    if hit is None:
        print("PLATE miss", end, z)
        continue
    n = normal.normalized()
    if n.y * end < 0:
        n = -n
    # Only the tilt up/down is kept (a plate stands square across the car).
    n = Vector((0.0, n.y, n.z)).normalized()
    plates.append([godot(hit), [0.0, round(n.z, 3), round(-n.y, 3)]])
info = {"id": VID, "front": round(front, 3), "rear": round(rear, 3), "half_width": round(half_w, 3),
        "height": round(height, 3), "plates": plates, "tris": total,
        "wheels": {k: {"centre": godot(w["centre"]), "radius": round(w["radius"], 3)} for k, w in WHEELS.items()},
        "wheelbase": round(WHEELS["FL"]["centre"].y - WHEELS["RL"]["centre"].y, 3)}
with open(OUT_JSON, "w", encoding="utf-8", newline="\n") as f:
    json.dump(info, f, indent=1)
print("SPEC", json.dumps(info))

# ---------------------------------------------------------------- export
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", export_apply=True, export_yup=True,
                          export_normals=True, export_tangents=False, export_materials="EXPORT",
                          export_image_format="JPEG", export_jpeg_quality=88, export_animations=False, export_extras=False)
print("WROTE", OUT_GLB)

# ---------------------------------------------------------------- previews
if RENDER:
    for pl in plates:
        c = Vector((pl[0][0], -pl[0][2], pl[0][1]))
        n = Vector((pl[1][0], -pl[1][2], pl[1][1]))
        bpy.ops.mesh.primitive_plane_add(size=1.0)
        q = bpy.context.active_object
        q.scale = (0.52, 0.112, 1.0)
        q.rotation_euler = n.to_track_quat("Z", "Y").to_euler()
        q.location = c + n * 0.005
        pm = bpy.data.materials.new("preview_plate")
        pm.diffuse_color = (0.2, 0.5, 1.0, 1.0)
        q.data.materials.append(pm)
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 600
    cam_data = bpy.data.cameras.new("rev")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("rev", cam_data)
    coll.objects.link(cam)
    scene.camera = cam
    size = max(front + rear, half_w * 2, height)
    centre = Vector((0, (front - rear) / 2, height / 2))
    cam_data.ortho_scale = size * 1.12
    cam_data.clip_end = size * 10
    for name, d in {"front": Vector((0, 1, 0.05)), "rear": Vector((0, -1, 0.05)), "left": Vector((-1, 0, 0)),
                    "q34_front": Vector((-1, 1.2, 0.7)), "q34_rear": Vector((1, -1.2, 0.7))}.items():
        cam.location = centre + d.normalized() * size * 3
        cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(REVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)
    print("REVIEW", REVIEW)
