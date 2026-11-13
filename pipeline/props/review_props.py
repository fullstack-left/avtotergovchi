"""Review renders of the props (Blender, headless):

    blender -b --python-exit-code 1 --python pipeline/props/review_props.py [-- --only baton,cone]

-> assets-src/props/review/<id>.png and all.png (contact sheet).
Needs game/assets/props/*.glb (make_props.py) and the people work file
assets-src/people/work/anims/anims_work.blend (pipeline/people/make_anims.py).

Hand props: the skinned template body plays the clip that uses the prop; the
prop follows the hand bone exactly as the game skins it (pose @ rest^-1).
Rows: whole body 3/4, then three close-ups of the hand (front, outside, top).
Other props: front / side / 3-4 / top views of the prop alone + the template
body (1.75 m, idle) for scale.
"""
import json
import math
import os
import re
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
WORK = os.path.join(ROOT, "assets-src", "people", "work", "anims")
TEMPLATE = os.path.join(ROOT, "assets-src", "people", "source", "police_man_rigged.glb")
PROPS = os.path.join(ROOT, "game", "assets", "props")
OUT = os.path.join(ROOT, "assets-src", "props", "review")
TMP = os.path.join(OUT, "_tile.png")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
T = 240   # tile px

CLIP = {"baton": "signal", "phone": "phone", "papers": "give", "tablet": "talk_alt", "radar_gun": "signal"}


def clean(n):
	return re.sub(r"_\d+$", "", n.split(":")[-1])


def setup():
	bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "anims_work.blend"))
	sk = bpy.data.objects["Skeleton"]
	pre = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=TEMPLATE)
	new = [o for o in bpy.data.objects if o not in pre]
	arm = next(o for o in new if o.type == "ARMATURE")
	body = []
	for o in new:
		if o.type == "MESH":
			if not len(o.vertex_groups):
				o.hide_render = True
			else:
				body.append(o)
	hips = next(b for b in arm.data.bones if clean(b.name) == "Hips")
	hw = arm.matrix_world @ hips.head_local
	sk.location = (hw.x, hw.y, 0.0)
	names = {b.name for b in sk.data.bones}
	pairs = []
	for pb in arm.pose.bones:
		n = clean(pb.name)
		if n in names:
			pb.rotation_mode = "QUATERNION"
			pairs.append((pb, sk.pose.bones[n]))
	sc = bpy.context.scene
	for o in list(sc.objects):
		if o.type in ("LIGHT", "CAMERA") or (o.type == "MESH" and o not in body):
			o.hide_render = True
	bpy.ops.mesh.primitive_plane_add(size=8.0, location=(0, 0, -0.0117))
	ground = bpy.context.object
	m = bpy.data.materials.new("ground")
	m.diffuse_color = (0.55, 0.56, 0.55, 1)
	ground.data.materials.append(m)
	sc.render.engine = "BLENDER_WORKBENCH"
	sh = sc.display.shading
	sh.light = "STUDIO"
	sh.color_type = "TEXTURE"
	sh.show_shadows = True
	sh.show_cavity = True
	sh.show_object_outline = True
	sh.show_backface_culling = True
	sc.world = sc.world or bpy.data.worlds.new("W")
	sc.world.color = (0.80, 0.84, 0.90)
	sc.render.film_transparent = False
	sc.render.image_settings.file_format = "PNG"
	sc.view_settings.view_transform = "Standard"
	cd = bpy.data.cameras.new("cam")
	cd.type = "ORTHO"
	cam = bpy.data.objects.new("cam", cd)
	sc.collection.objects.link(cam)
	sc.camera = cam
	return dict(sk=sk, arm=arm, pairs=pairs, cam=cam, ground=ground, body=body)


def drive(S):
	"""As pipeline/people/review_anims.py: world-space joint rotations onto the template."""
	SK, ARM = S["sk"], S["arm"]
	A = SK.matrix_world.to_3x3()
	G = {}
	for pb, src in S["pairs"]:
		G[src.name] = (A @ src.matrix.to_3x3() @ src.bone.matrix_local.to_3x3().inverted() @ A.inverted()).to_quaternion()
	AW = ARM.matrix_world.to_3x3().normalized()
	for pb, src in S["pairs"]:
		par = clean(pb.parent.name) if pb.parent else None
		Gp = G.get(par, Quaternion()) if par else Quaternion()
		Rt = (AW @ pb.bone.matrix_local.to_3x3()).to_quaternion()
		pb.rotation_quaternion = Rt.inverted() @ Gp.inverted() @ G[src.name] @ Rt
		if src.name == "Hips":
			d = A @ (src.head - src.bone.head_local)
			m = (ARM.matrix_world @ pb.bone.matrix_local).to_3x3()
			pb.location = m.inverted() @ d
	bpy.context.view_layer.update()


def set_clip(S, name):
	sk = S["sk"]
	act = bpy.data.actions[name]
	sk.animation_data.action = act
	if sk.animation_data.action_slot is None and act.slots:
		sk.animation_data.action_slot = act.slots[0]
	return act


def load(pid):
	pre = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(PROPS, pid + ".glb"))
	obs = [o for o in bpy.data.objects if o not in pre]
	ob = next(o for o in obs if o.type == "MESH")
	ob.parent = None
	ob.matrix_world = Matrix.Identity(4)
	return ob


def label_obj(S):
	if "label" not in S:
		cu = bpy.data.curves.new("label", "FONT")
		ob = bpy.data.objects.new("label", cu)
		bpy.context.scene.collection.objects.link(ob)
		m = bpy.data.materials.new("label")
		m.diffuse_color = (0.0, 0.0, 0.0, 1.0)
		cu.materials.append(m)
		ob.parent = S["cam"]
		S["label"] = ob
	return S["label"]


def shoot(S, loc, target, scale, w=T, h=T, label=None):
	sc = bpy.context.scene
	cam = S["cam"]
	lb = label_obj(S)
	lb.hide_render = not label
	if label:
		lb.data.body = label
		lb.data.size = scale * 0.075
		lb.location = (-0.47 * scale, -0.47 * scale, -1.0)
		lb.rotation_euler = (0, 0, 0)
	cam.data.ortho_scale = scale
	cam.location = loc
	cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
	cam.data.clip_start, cam.data.clip_end = 0.01, 50.0
	sc.render.resolution_x, sc.render.resolution_y = w, h
	sc.render.filepath = TMP
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(TMP, check_existing=False)
	a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
	bpy.data.images.remove(img)
	a[:, -1, :3] = 0.35
	a[0, :, :3] = 0.35
	return a


def save(sheet, path):
	H, W = sheet.shape[:2]
	out = bpy.data.images.new(os.path.basename(path), W, H, alpha=True)
	out.pixels = sheet.ravel()
	out.filepath_raw = path
	out.file_format = "PNG"
	out.save()
	bpy.data.images.remove(out)
	print("wrote", path)


def view_dir(az_deg, el_deg):
	"""Unit vector from the target to the camera; az 0 = in front (-Y), 90 = from +X."""
	a, e = math.radians(az_deg), math.radians(el_deg)
	return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def _hand_verts(o, side):
	"""Vertex indices of `o` on the hand, fingers or forearm of `side` (the prop may
	touch / sink into its own hand; the rest of the body must stay clear)."""
	gi = {g.index for g in o.vertex_groups if clean(g.name).startswith((side + "Hand", side + "ForeArm"))}
	out = set()
	for v in o.data.vertices:
		if sum(g.weight for g in v.groups if g.group in gi) > 0.3:
			out.add(v.index)
	return out


def body_bvh(S, skip_hand=None):
	"""BVH of the posed body; skip_hand = 'Right' / 'Left' leaves that hand out."""
	dg = bpy.context.evaluated_depsgraph_get()
	verts, polys = [], []
	for o in S["body"]:
		skip = set()
		if skip_hand:
			key = (o.name, skip_hand)
			if key not in S.setdefault("hand_verts", {}):
				S["hand_verts"][key] = _hand_verts(o, skip_hand)
			skip = S["hand_verts"][key]
		e = o.evaluated_get(dg)
		me = e.to_mesh()
		b = len(verts)
		verts += [o.matrix_world @ v.co for v in me.vertices]
		polys += [[b + i for i in p.vertices] for p in me.polygons if not skip or not any(i in skip for i in p.vertices)]
		e.to_mesh_clear()
	return BVHTree.FromPolygons(verts, polys)


def contact(S, ob, side):
	"""(max depth of the prop inside the body, its own holding hand left out;
	min gap prop -> body incl. that hand), metres, sampled at the prop's
	vertices and face centres."""
	mw = ob.matrix_world
	pts = [mw @ v.co for v in ob.data.vertices]
	pts += [mw @ p.center for p in ob.data.polygons]
	depth, gap = 0.0, 9.0
	bvh = body_bvh(S, side)
	for p in pts:
		loc, nrm, _, d = bvh.find_nearest(p)
		if loc is not None and (p - loc).dot(nrm) < 0 and d < 0.1:   # deeper = the open wrist cut, not a hit
			depth = max(depth, d)
	bvh = body_bvh(S)
	for p in pts:
		loc, nrm, _, d = bvh.find_nearest(p)
		if loc is None:
			continue
		gap = 0.0 if (p - loc).dot(nrm) < 0 else min(gap, d)
	return depth, gap


CHECKS = {}


def hand_review(S, pid, info, n=8):
	ob = load(pid)
	clip = CLIP[pid]
	act = set_clip(S, clip)
	f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
	frames = [round(f0 + i * (f1 - f0) / n) for i in range(n)]
	pb = S["sk"].pose.bones[info["bone"]]
	own = info.get("mesh_space") == "own"
	G = Matrix([info["grip"][i] for i in range(4)])
	out_side = -1 if info["bone"].startswith("Right") else 1
	rows = [[], [], [], []]
	for f in frames:
		bpy.context.scene.frame_set(f)
		drive(S)
		H = S["sk"].matrix_world @ pb.matrix
		ob.matrix_world = H @ G if own else H @ pb.bone.matrix_local.inverted()
		hand = H.translation.copy()
		dp, gp = contact(S, ob, info["bone"][:-4])
		CHECKS.setdefault(pid, []).append({"frame": f, "inside_m": round(dp, 4), "gap_m": round(gp, 4)})
		print("CHECK %s %s f%d inside %.4f gap %.4f" % (pid, clip, f, dp, gp))
		rows[0].append(shoot(S, Vector((0, 0, 0.95)) + 6 * view_dir(-35 * out_side, 8), (0, 0, 0.95), 2.2))
		c = ob.matrix_world @ Vector(info.get("_centre", (0, 0, 0))) if own else \
			sum((ob.matrix_world @ Vector(v.co) for v in ob.data.vertices), Vector()) / len(ob.data.vertices)
		c = (c + hand) / 2
		rows[1].append(shoot(S, c + 3 * view_dir(0, 10), c, 0.55))
		rows[2].append(shoot(S, c + 3 * view_dir(90 * out_side, 5), c, 0.55))
		rows[3].append(shoot(S, c + 3 * view_dir(-150 * out_side, 35), c, 0.55))
	sheet = np.concatenate([np.concatenate(r, axis=1) for r in rows][::-1], axis=0)
	save(sheet, os.path.join(OUT, pid + ("_hand" if own else "") + ".png"))
	tile = rows[1][len(frames) // 2]
	ob.hide_render = True
	return tile


def static_review(S, pid, info, with_body=True):
	ob = load(pid)
	lo = np.array([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
	hi = np.array([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
	c = Vector(((lo + hi) / 2).tolist())
	size = float(np.max(hi - lo))
	sc = size * 1.35 + 0.02
	tiles = []
	for az, el in ((0, 4), (90, 4), (-35, 22), (30, 70)):
		tiles.append(shoot(S, c + 6 * view_dir(az, el), c, sc))
	cover = shoot(S, c + 6 * view_dir(-35, 22), c, sc, label=pid)
	if not with_body:
		save(np.concatenate(tiles, axis=1), os.path.join(OUT, pid + "_views.png"))
		ob.hide_render = True
		return cover
	# with the template body for scale: prop next to the person's left
	set_clip(S, "idle")
	bpy.context.scene.frame_set(0)
	drive(S)
	for o in S["body"]:
		o.hide_render = False
	off = Vector((0.45 + max(0.3, (hi[0] - lo[0]) / 2) - c.x, 0.15 - c.y, 0))
	ob.location = off
	bpy.context.view_layer.update()
	mid = Vector((off.x / 2 + 0.1, 0, 0.95))
	tiles.append(shoot(S, mid + 6 * view_dir(-25, 8), mid, max(2.3, (off.x + hi[0] - lo[0]) * 1.3)))
	for o in S["body"]:
		o.hide_render = True
	ob.location = (0, 0, 0)
	bpy.context.view_layer.update()
	sheet = np.concatenate(tiles, axis=1)
	save(sheet, os.path.join(OUT, pid + ".png"))
	ob.hide_render = True
	return cover


def main():
	only = None
	if "--only" in ARGS:
		only = set(ARGS[ARGS.index("--only") + 1].split(","))
	db = json.load(open(os.path.join(PROPS, "props.json")))["props"]
	os.makedirs(OUT, exist_ok=True)
	S = setup()
	tiles = []
	for pid, info in db.items():
		if only and pid not in only:
			continue
		if info["kind"] == "hand":
			for o in S["body"]:
				o.hide_render = True
			tiles.append(static_review(S, pid, info, with_body=False))
			for o in S["body"]:
				o.hide_render = False
			tiles.append(hand_review(S, pid, info))
		else:
			for o in S["body"]:
				o.hide_render = True
			tiles.append(static_review(S, pid, info))
			if pid in CLIP:
				for o in S["body"]:
					o.hide_render = False
				tiles.append(hand_review(S, pid, info))
		for o in S["body"]:
			o.hide_render = False
	if not only:
		cols = 6
		while len(tiles) % cols:
			tiles.append(np.ones_like(tiles[0]))
		grid = [np.concatenate(tiles[i:i + cols], axis=1) for i in range(0, len(tiles), cols)]
		save(np.concatenate(grid[::-1], axis=0), os.path.join(OUT, "all.png"))
	if os.path.exists(TMP):
		os.remove(TMP)
	if CHECKS:
		path = os.path.join(OUT, "hand_checks.json")
		old = json.load(open(path)) if os.path.exists(path) else {}
		old.update(CHECKS)
		with open(path, "w", newline=chr(10)) as f:
			json.dump(old, f, indent=1)
			f.write(chr(10))


if __name__ == "__main__":
	main()
