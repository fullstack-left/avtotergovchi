# Review renders of the clips on the skinned template body (Blender, headless):
#   blender -b --python-exit-code 1 --python pipeline/people/review_anims.py [-- --clips walk,run --n 12]
# Needs assets-src/people/work/anims/anims_work.blend from make_anims.py.
# Per clip: assets-src/people/review/anims/<clip>.png = a contact sheet, top
# row side view (from the person's left), bottom row front view. For the
# locomotion clips the ground stripes move backwards at the clip's natural
# speed, so a planted foot must stay still relative to them.
import bpy, json, math, os, re, sys
import numpy as np
from mathutils import Vector, Matrix, Quaternion

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
WORK = os.path.join(ROOT, "assets-src", "people", "work", "anims")
OUT = os.path.join(ROOT, "assets-src", "people", "review", "anims")
TEMPLATE = os.path.join(ROOT, "assets-src", "people", "source", "police_man_rigged.glb")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TW, TH = 200, 320


def arg(name, default=None):
	return ARGS[ARGS.index(name) + 1] if name in ARGS else default


def clean(n):
	return re.sub(r"_\d+$", "", n.split(":")[-1])


def setup():
	bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "anims_work.blend"))
	sk = bpy.data.objects["Skeleton"]
	report = json.load(open(os.path.join(WORK, "report_last.json")))
	pre = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=TEMPLATE)
	new = [o for o in bpy.data.objects if o not in pre]
	arm = next(o for o in new if o.type == "ARMATURE")
	for o in new:
		if o.type == "MESH" and not len(o.vertex_groups):
			o.hide_render = True
	hips = next(b for b in arm.data.bones if clean(b.name) == "Hips")
	hw = arm.matrix_world @ hips.head_local
	sk.location = (hw.x, hw.y, 0.0)   # skeleton = template - (hips x, y, 0)
	names = {b.name for b in sk.data.bones}
	# the template is driven exactly like a game body: same local rotations,
	# Hips location as the same world offset from rest
	pairs = []
	for pb in arm.pose.bones:
		n = clean(pb.name)
		if n in names:
			pb.rotation_mode = "QUATERNION"
			pairs.append((pb, sk.pose.bones[n]))
	global PAIRS, ARM, SK
	PAIRS, ARM, SK = pairs, arm, sk
	sc = bpy.context.scene
	# props: a baton for the inspector's signal, a phone
	hand = next(pb for pb in arm.pose.bones if clean(pb.name) == "RightHand")
	bpy.ops.mesh.primitive_cylinder_add(radius=0.012, depth=0.46, vertices=12)
	baton = bpy.context.object
	bpy.ops.mesh.primitive_cube_add(size=1.0)
	phone = bpy.context.object
	phone.scale = (0.012, 0.07, 0.14)
	bpy.context.view_layer.update()
	hm = arm.matrix_world @ hand.matrix
	R = hm.to_3x3().normalized()
	for o, loc, rot, size in ((baton, (0.0, 0.28, 0.02), math.pi / 2, (1, 1, 1)),
			(phone, (0.0, 0.10, 0.03), 0.0, (0.07, 0.14, 0.012))):
		o.parent = arm
		o.parent_type = "BONE"
		o.parent_bone = hand.name
		o.matrix_world = Matrix.Translation(hm.to_translation() + R @ Vector(loc)) 			@ (R @ Matrix.Rotation(rot, 3, "X")).to_4x4() @ Matrix.Diagonal((*size, 1.0))
	# ground + stripes
	bpy.ops.mesh.primitive_plane_add(size=6.0, location=(0, 0, -0.0117))
	ground = bpy.context.object
	stripes = []
	for i in range(28):
		bpy.ops.mesh.primitive_cube_add(size=1.0)
		s = bpy.context.object
		s.scale = (1.2, 0.03, 0.002)
		stripes.append(s)
	for o, col in [(ground, (0.80, 0.80, 0.76, 1)), (baton, (0.95, 0.95, 0.95, 1)), (phone, (0.05, 0.05, 0.05, 1))] + 			[(s, (0.30, 0.30, 0.30, 1)) for s in stripes]:
		m = bpy.data.materials.new("m_" + o.name)
		m.diffuse_color = col
		o.data.materials.append(m)
	try:
		sc.render.engine = "BLENDER_WORKBENCH"
	except TypeError:
		sc.render.engine = "BLENDER_EEVEE"
	sh = sc.display.shading
	sh.light = "STUDIO"
	sh.color_type = "TEXTURE"
	sh.show_shadows = True
	sh.show_cavity = True
	sh.show_object_outline = True
	sc.world = sc.world or bpy.data.worlds.new("W")
	sc.world.color = (0.93, 0.94, 0.96)
	sc.render.resolution_x, sc.render.resolution_y = TW, TH
	sc.render.film_transparent = False
	sc.render.image_settings.file_format = "PNG"
	cam_d = bpy.data.cameras.new("cam")
	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 2.15
	cam = bpy.data.objects.new("cam", cam_d)
	sc.collection.objects.link(cam)
	sc.camera = cam
	return sk, arm, report, stripes, baton, phone, cam


def drive():
	"""Retarget through world-space joint rotations: the template's bone rolls
	differ from skeleton.blend's (same bone directions), so its local
	quaternions are not the skeleton's ones. G = posed @ rest^-1 (world)."""
	A = SK.matrix_world.to_3x3()
	G = {}
	for pb, src in PAIRS:
		G[src.name] = (A @ src.matrix.to_3x3() @ src.bone.matrix_local.to_3x3().inverted() @ A.inverted()).to_quaternion()
	AW = ARM.matrix_world.to_3x3().normalized()
	for pb, src in PAIRS:
		par = clean(pb.parent.name) if pb.parent else None
		Gp = G.get(par, Quaternion()) if par else Quaternion()
		Rt = (AW @ pb.bone.matrix_local.to_3x3()).to_quaternion()
		pb.rotation_quaternion = Rt.inverted() @ Gp.inverted() @ G[src.name] @ Rt
		if src.name == "Hips":
			d = A @ (src.head - src.bone.head_local)
			m = (ARM.matrix_world @ pb.bone.matrix_local).to_3x3()
			pb.location = m.inverted() @ d
	bpy.context.view_layer.update()


def main():
	sk, arm, report, stripes, baton, phone, cam = setup()
	sc = bpy.context.scene
	os.makedirs(OUT, exist_ok=True)
	only = arg("--clips")
	only = set(only.split(",")) if only else None
	ntile = int(arg("--n", "12"))
	for name, ent in report.items():
		if name.startswith("_") or (only and name not in only):
			continue
		act = bpy.data.actions[name]
		sk.animation_data.action = act
		if sk.animation_data.action_slot is None and act.slots:
			sk.animation_data.action_slot = act.slots[0]
		n = ent["frame_range"][1]
		v = ent.get("speed_mps", 0.0)
		baton.hide_render = name != "signal"
		phone.hide_render = name != "phone"
		frames = [round(i * n / ntile) for i in range(ntile)] if ent["loop"] else \
			[round(i * n / (ntile - 1)) for i in range(ntile)]
		rows = []
		for view in ("side", "front"):
			tiles = []
			for f in frames:
				sc.frame_set(f)
				drive()
				t = f / 30.0
				for i, s in enumerate(stripes):
					s.location = (0.0, ((i * 0.25 + v * t) % 7.0) - 3.5, -0.0107)
				if view == "side":
					cam.location = (4.0, 0.0, 1.55)
					cam.rotation_euler = (math.radians(81.0), 0.0, math.pi / 2)
				else:
					cam.location = (0.0, -4.0, 1.55)
					cam.rotation_euler = (math.radians(81.0), 0.0, 0.0)
				fp = os.path.join(WORK, "tile.png")
				sc.render.filepath = fp
				bpy.ops.render.render(write_still=True)
				img = bpy.data.images.load(fp, check_existing=False)
				a = np.array(img.pixels[:], dtype=np.float32).reshape(TH, TW, 4)
				bpy.data.images.remove(img)
				a[:, -1, :3] = 0.6
				tiles.append(a)
			rows.append(np.concatenate(tiles, axis=1))
		sheet = np.concatenate(rows[::-1], axis=0)  # images are bottom-up: side row on top
		H, W = sheet.shape[:2]
		out = bpy.data.images.new(name + "_sheet", W, H, alpha=True)
		out.pixels = sheet.ravel()
		out.filepath_raw = os.path.join(OUT, name + ".png")
		out.file_format = "PNG"
		out.save()
		bpy.data.images.remove(out)
		print("wrote", os.path.join(OUT, name + ".png"), "frames", frames)


main()
