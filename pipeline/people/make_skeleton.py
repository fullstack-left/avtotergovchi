# The one skeleton every person in the game is bound to (Blender, headless):
#   blender -b --python-exit-code 1 --python pipeline/people/make_skeleton.py
# Takes the Mixamo rig of assets-src/people/source/police_man_rigged.glb,
# keeps the 22 body bones (fingers and end bones go), names them without
# the "mixamorig:" prefix and Sketchfab's "_NN" suffix, bakes the object
# transforms (metres, Z up, facing -Y in Blender = +Z in glTF / Godot) and
# writes assets-src/people/skeleton.blend and skeleton.json.
#
# Characters (rig_people.py) copy these bones' rest ORIENTATIONS exactly and
# only move the heads to fit their body; the clips (make_anims.py) are
# authored on this skeleton. That is what lets one set of clips play on
# every body without retargeting.
import bpy, json, os, re, sys
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets-src", "people", "source", "police_man_rigged.glb")
OUT_BLEND = os.path.join(ROOT, "assets-src", "people", "skeleton.blend")
OUT_JSON = os.path.join(ROOT, "assets-src", "people", "skeleton.json")

BONES = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
PARENT = {"Hips": None, "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
	"LeftShoulder": "Spine2", "LeftArm": "LeftShoulder", "LeftForeArm": "LeftArm", "LeftHand": "LeftForeArm",
	"RightShoulder": "Spine2", "RightArm": "RightShoulder", "RightForeArm": "RightArm", "RightHand": "RightForeArm",
	"LeftUpLeg": "Hips", "LeftLeg": "LeftUpLeg", "LeftFoot": "LeftLeg", "LeftToeBase": "LeftFoot",
	"RightUpLeg": "Hips", "RightLeg": "RightUpLeg", "RightFoot": "RightLeg", "RightToeBase": "RightFoot"}


def clean(name):
	n = name.split(":")[-1]
	return re.sub(r"_\d+$", "", n)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
# World-space rest heads / tails / rolls of the bones we keep.
mw = arm.matrix_world.copy()
rest = {}
for b in arm.data.bones:
	n = clean(b.name)
	if n in BONES:
		rest[n] = (mw @ b.head_local, mw @ b.tail_local, (mw.to_3x3() @ b.z_axis).normalized())
missing = [b for b in BONES if b not in rest]
if missing:
	print("missing bones:", missing)
	sys.exit(1)

# A clean armature built from those world-space values (object at identity).
bpy.ops.wm.read_factory_settings(use_empty=True)
data = bpy.data.armatures.new("Skeleton")
obj = bpy.data.objects.new("Skeleton", data)
bpy.context.scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
bpy.ops.object.mode_set(mode="EDIT")
eb = {}
for n in BONES:
	h, t, z = rest[n]
	e = data.edit_bones.new(n)
	e.head = h
	e.tail = t
	e.align_roll(z)
	eb[n] = e
for n in BONES:
	if PARENT[n]:
		eb[n].parent = eb[PARENT[n]]
		eb[n].use_connect = False
# Feet on the ground: the lowest toe/foot head sits at z = toe height in the
# source; shift so that the sole (estimated as foot head z - ankle height of
# the source mesh) is at 0 is the rig step's job. Here: centre x/y on hips.
off = Vector((eb["Hips"].head.x, eb["Hips"].head.y, 0.0))
for e in data.edit_bones:
	e.head -= off
	e.tail -= off
out = {"bones": BONES, "parent": PARENT, "rest": {}}
for n in BONES:
	e = eb[n]
	out["rest"][n] = {"head": list(e.head), "tail": list(e.tail), "roll": e.roll,
		"x_axis": list(e.x_axis), "y_axis": list(e.y_axis), "z_axis": list(e.z_axis)}
bpy.ops.object.mode_set(mode="OBJECT")
la, ra = out["rest"]["LeftArm"], out["rest"]["RightArm"]
print("hips z %.3f  head z %.3f  left arm dir %s  facing check: LeftArm x=%.3f" % (
	out["rest"]["Hips"]["head"][2], out["rest"]["Head"]["head"][2],
	[round(v, 2) for v in la["y_axis"]], la["head"][0]))
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
with open(OUT_JSON, "w", newline="\n") as f:
	json.dump(out, f, indent=1)
print("wrote", OUT_BLEND)
