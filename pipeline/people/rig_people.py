# Builds the game's people: one GLB per character bound to the shared
# skeleton (assets-src/people/skeleton.blend), per assets-src/people/CONVENTIONS.md.
#
#   blender -b --python-exit-code 1 --python pipeline/people/rig_people.py -- [ids...] [--no-render]
#
# Per character: load + clean the source, decimate to the LOD0 budget, bake
# all materials into one atlas, fit the skeleton (rigged sources: their own
# joints; unrigged: cross-section measurements), re-pose limbs so their
# directions equal the template's T-pose, rebuild the armature with the
# template's exact bone orientations (only heads / lengths change), weight
# (source weights or bone heat), LOD1, export, then verify + review renders.
# Idempotent: everything is rebuilt from the read-only files in
# assets-src/people/source.
import bpy, bmesh, os, sys, json, math, time
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import peoplelib as L
import peoplefit as F

SK = json.load(open(os.path.join(L.PEOPLE_SRC, "skeleton.json")))
BONES = SK["bones"]
PARENT = SK["parent"]
BI = {b: i for i, b in enumerate(BONES)}
LOD0_MAX, LOD1_MAX = 9000, 2200
TEX_MAX = 1024
SIDES = (("Left", 1), ("Right", -1))
# main child joint of every bone (tail target when a rig follows a body)
CHILD = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop"}
for s, _ in SIDES:
	CHILD.update({s + "Shoulder": s + "Arm", s + "Arm": s + "ForeArm", s + "ForeArm": s + "Hand", s + "Hand": s + "HandTip",
		s + "UpLeg": s + "Leg", s + "Leg": s + "Foot", s + "Foot": s + "ToeBase", s + "ToeBase": s + "ToeTip"})
# Bones whose direction is re-posed to the template's (arms to its T-pose,
# legs to its stance). Torso, neck, head and collar bones keep the body's
# own posture; feet keep their world orientation (flat on the ground).
ALIGN = [s + b for s, _ in SIDES for b in ("Arm", "ForeArm", "Hand", "UpLeg", "Leg")]
KEEP_WORLD = [s + "Foot" for s, _ in SIDES] + [s + "ToeBase" for s, _ in SIDES]

# Where the template joints sit in the inspector body (calibrate_template.py):
# height fraction of the hat-less body height, torso-depth fraction at that
# height, x as a multiple of the chest half width (at 0.71 of the height).
TMPL_HB = 1.7026
FIT = {
	"Hips": (0.5444, 0.556), "Spine": (0.6022, 0.561), "Spine1": (0.6698, 0.622),
	"Spine2": (0.7470, 0.586), "Neck": (0.8338, 0.632), "Head": (0.8728, 0.704),
	"Shoulder": (0.8216, 0.625, 0.3711), "Arm": (0.7971, 0.598, 1.1153),
	"UpLeg": 0.5121, "Leg": 0.2821, "Foot": 0.0573, "foot_back": 0.032,
	"toe_frac": 0.739, "ankle_frac": 0.213, "toe_x": 0.0136, "toe_z": 0.0134, "fore": 0.3446, "hand": 0.7015,
}

CHARS = {
	"inspector": dict(kind="inspector", src="police_man_rigged.glb", load="inspector", tex="bake", mask=True,
		masks={"shirt": "R", "trousers": "G", "cap": "B"}),
	"elder": dict(kind="elder", src="hendrik_the_engineer_who_became_a_sheep_herder.glb", load="elder", height=1.72,
		tex="keep", hat=0.03),
	"young": dict(kind="young", src="character_with_clothes.glb", load="young", height=1.755, tex="bake", mask=True, proxy=True,
		hide=(["Skin_MAT"], ["Shirt_MAT", "Jeans_MAT", "shoes_MAT"]),
		masks={"Shirt_MAT": "R", "Jeans_MAT": "G"}),
	"man2": dict(kind="man", src="characters__extras.glb", load="extras", node="Character_Male_33_Character_Male_33_0",
		height=1.76, rotz=-90, tex="keep"),
	"woman2": dict(kind="woman", src="characters__extras.glb", load="extras", node="Character_36_Female_Character_36_Female_0",
		height=1.66, rotz=-90, tex="keep"),
	# Not shipped (see MANBALAR.md): both are frozen mid-action poses whose
	# hands touch / are merged into the body, so no rest T-pose can be made
	# without tearing the surface. Kept here so the decision is recorded.
	"woman": dict(kind="woman", src="realistic_women.glb", load="single", height=1.70, tex="keep",
		skip="walking pose with the right hand inside the coat pocket and the bag fused to the left hand"),
	"man": dict(kind="man", src="ben.glb", load="single", height=1.78, tex="s2a",
		skip="photo scan in a salute / hand-on-hip pose; both hands are fused to the forehead and the hip"),
}
ORDER = [k for k in CHARS if not CHARS[k].get("skip")]


def log(*a):
	print("[people]", *a, flush=True)


# ---------------------------------------------------------------- basics
def sel(objs, active=None):
	for o in bpy.data.objects:
		try:
			o.select_set(False)
		except RuntimeError:
			pass
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = active or objs[0]


def mode(m):
	if bpy.context.object and bpy.context.object.mode != m:
		bpy.ops.object.mode_set(mode=m)


def V3(a):
	return Vector((float(a[0]), float(a[1]), float(a[2])))


def bake_world_shape(o):
	"""Replace the mesh by its evaluated world-space shape (armature at rest),
	unparented, identity transform, no modifiers, no custom normals."""
	co = L.mesh_coords(o, evaluated=True)
	if o.data.users > 1:
		o.data = o.data.copy()
	o.parent = None
	o.matrix_world = Matrix()
	for m in list(o.modifiers):
		o.modifiers.remove(m)
	o.data.vertices.foreach_set("co", co.ravel().astype(np.float32))
	o.data.update()
	sel([o])
	try:
		bpy.ops.mesh.customdata_custom_splitnormals_clear()
	except Exception:
		pass


def join(objs, name):
	sel(objs, objs[0])
	if len(objs) > 1:
		bpy.ops.object.join()
	o = bpy.context.view_layer.objects.active
	o.name = name
	o.data.name = name
	return o


def merge_by_distance(o, dist=0.0002):
	bm = bmesh.new()
	bm.from_mesh(o.data)
	n0 = len(bm.verts)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
	bm.to_mesh(o.data)
	bm.free()
	o.data.update()
	return n0 - len(o.data.vertices)


def transform(o, M):
	o.data.transform(M)
	o.data.update()


def decimate_to(o, target, sym=False):
	for _ in range(8):
		t = L.tris(o)
		if t <= target:
			break
		m = o.modifiers.new("dec", "DECIMATE")
		m.decimate_type = "COLLAPSE"
		m.ratio = max(0.0005, target / t * 0.985)
		m.use_collapse_triangulate = True
		if sym:
			m.use_symmetry = True
			m.symmetry_axis = "X"
		sel([o])
		bpy.ops.object.modifier_apply(modifier=m.name)
	sel([o])
	mode("EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.quads_convert_to_tris()
	mode("OBJECT")
	o.data.validate(clean_customdata=False)
	return L.tris(o)


def remove_hidden(o, inner, covers, maxd=0.03):
	"""Delete faces of the `inner` materials (skin) that lie under the
	`covers` materials (clothes): every corner behind the nearest cloth
	surface and closer than maxd. Stops skin poking through sleeves."""
	from mathutils.bvhtree import BVHTree
	me = o.data
	idx = {i for i, m in enumerate(me.materials) if m and any(m.name.startswith(c) for c in covers)}
	inn = {i for i, m in enumerate(me.materials) if m and any(m.name.startswith(c) for c in inner)}
	bm = bmesh.new()
	bm.from_mesh(me)
	bm.faces.ensure_lookup_table()
	cov = bmesh.new()
	cov.from_mesh(me)
	bmesh.ops.delete(cov, geom=[f for f in cov.faces if f.material_index not in idx], context="FACES")
	tree = BVHTree.FromBMesh(cov)
	hidden = {}
	for v in bm.verts:
		if not any(f.material_index in inn for f in v.link_faces):
			continue
		loc, nrm, _, d = tree.find_nearest(v.co, maxd)
		hidden[v.index] = loc is not None and (v.co - loc).dot(nrm) < 0
	kill = [f for f in bm.faces if f.material_index in inn and all(hidden.get(v.index, False) for v in f.verts)]
	bmesh.ops.delete(bm, geom=kill, context="FACES")
	bm.to_mesh(me)
	bm.free()
	cov.free()
	me.update()
	log("removed %d hidden %s faces under %s" % (len(kill), inner, covers))


def dup(o, name):
	n = o.copy()
	n.data = o.data.copy()
	n.name = name
	n.data.name = name
	bpy.context.scene.collection.objects.link(n)
	for m in list(n.modifiers):
		n.modifiers.remove(m)
	n.parent = None
	return n


# ---------------------------------------------------------------- template
def load_template():
	path = os.path.join(L.PEOPLE_SRC, "skeleton.blend")
	with bpy.data.libraries.load(path, link=False) as (src, dst):
		dst.objects = ["Skeleton"]
	t = dst.objects[0]
	t.name = "_template"
	t.data.name = "_template"
	bpy.context.scene.collection.objects.link(t)
	t.hide_render = True
	return t


def tmpl_dir(t, b):
	return (t.data.bones[b].matrix_local.to_3x3() @ Vector((0, 1, 0))).normalized()


# ---------------------------------------------------------------- images
def img_np(img):
	w, h = img.size
	a = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(a)
	return a.reshape(h, w, 4)


def np_img(arr, name):
	h, w = arr.shape[:2]
	img = bpy.data.images.new(name, w, h, alpha=False)
	img.pixels.foreach_set(np.ascontiguousarray(arr, dtype=np.float32).ravel())
	img.pack()
	return img


def box_blur(a, r):
	"""Separable box blur (edge-clamped) of a 2D array."""
	if r <= 0:
		return a
	k = 2 * r + 1
	for ax in (0, 1):
		p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in range(2)], mode="edge")
		c = np.cumsum(p, axis=ax, dtype=np.float64)
		c = np.concatenate([np.zeros_like(c.take([0], axis=ax)), c], axis=ax)
		a = (c.take(range(k, c.shape[ax]), axis=ax) - c.take(range(0, c.shape[ax] - k), axis=ax)) / k
	return a.astype(np.float32)


def uv_median_lum(o, px):
	"""Median luminance of the texture under the object's UV loops (its own
	cloth colour, not the rest of the shared atlas)."""
	uv = np.empty(len(o.data.loops) * 2, np.float32)
	o.data.uv_layers.active.data.foreach_get("uv", uv)
	uv = uv.reshape(-1, 2) % 1.0
	h, w = px.shape[:2]
	s = px[(uv[:, 1] * (h - 1)).astype(int), (uv[:, 0] * (w - 1)).astype(int), :3]
	return float(np.median(s @ np.array([0.299, 0.587, 0.114], np.float32)))


def recolor_cloth(px, tint, dark=0.0, lo=0.72, hi=1.2, med=None):
	"""Plain-cloth recolour: keeps only the soft fold shading of the source,
	paints out prints, badges, emblems and lettering (saturated or bright
	outliers) and applies the tint. px: (h, w, 4) sRGB floats."""
	rgb = px[..., :3]
	Lm = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
	sat = rgb.max(-1) - rgb.min(-1)
	if med is None:
		med = np.median(Lm[sat < 0.12]) if (sat < 0.12).any() else np.median(Lm)
	out = (sat > 0.12) | (Lm > med * 1.7 + 0.04) | (Lm < med * dark)
	# grow the outlier mask a little so badge rims go too
	out = box_blur(out.astype(np.float32), 3) > 0.02
	w = (~out).astype(np.float32)
	# normalised blur, widening until every hole is covered by real cloth
	Lf = np.full_like(Lm, med)
	done = np.zeros(Lm.shape, bool)
	for r in (10, 24, 60, 140):
		bw = box_blur(w, r)
		ok = (bw > 0.15) & ~done
		Lf[ok] = (box_blur(Lm * w, r) / np.maximum(bw, 1e-6))[ok]
		done |= ok
	Lf = np.where(out, Lf, 0.5 * Lf + 0.5 * box_blur(Lm, 2))
	det = np.clip(Lf / max(med, 1e-3), lo, hi)
	res = px.copy()
	res[..., :3] = np.asarray(tint, np.float32) * det[..., None]
	return res


# ---------------------------------------------------------------- loaders
def clean_bone(n):
	import re
	return re.sub(r"_\d+$", "", n.split(":")[-1])


def group_map(arm):
	"""source vertex-group name -> kept bone (itself or nearest kept ancestor)."""
	mp = {}
	for b in arm.data.bones:
		x = b
		while x is not None and clean_bone(x.name) not in BI:
			x = x.parent
		if x is not None:
			mp[b.name] = clean_bone(x.name)
	return mp


def merge_groups(o, mp):
	me = o.data
	names = {g.index: g.name for g in o.vertex_groups}
	acc = np.zeros((len(me.vertices), len(BONES)), np.float32)
	lost = 0.0
	for v in me.vertices:
		for g in v.groups:
			t = mp.get(names[g.group])
			if t is None:
				lost += g.weight
				continue
			acc[v.index, BI[t]] += g.weight
	o.vertex_groups.clear()
	for b in BONES:
		vg = o.vertex_groups.new(name=b)
		idx = np.nonzero(acc[:, BI[b]] > 1e-4)[0]
		for i in idx.tolist():
			vg.add([i], float(acc[i, BI[b]]), "REPLACE")
	log("merged source groups into %d bones (unmapped weight %.2f)" % (len(BONES), lost))


def import_rigged(path, arm_pick, mesh_pick, use_pose=False):
	"""Import a skinned source. use_pose: take the shape and joints from the
	armature's current pose (a source whose stored rest/bind pose is not the
	T-pose it is shown in), else from its rest pose."""
	objs = L.import_glb(path)
	arm = next(o for o in objs if o.type == "ARMATURE" and arm_pick(o))
	arm.data.pose_position = "POSE" if use_pose else "REST"
	if use_pose:
		bpy.context.scene.frame_set(bpy.context.scene.frame_start)
	for o in objs:
		if o.type == "ARMATURE" and not use_pose:
			o.animation_data_clear()
	bpy.context.view_layer.update()
	meshes = [o for o in objs if o.type == "MESH" and o.parent == arm and mesh_pick(o)]
	J = {}
	for b in arm.data.bones:
		n = clean_bone(b.name)
		if n in BI:
			J[n] = arm.matrix_world @ (arm.pose.bones[b.name].head if use_pose else b.head_local)
	mp = group_map(arm)
	for o in meshes:
		bake_world_shape(o)
	return objs, arm, meshes, J, mp


def remove_others(keep):
	for o in list(bpy.data.objects):
		if o not in keep and o.name != "_template":
			bpy.data.objects.remove(o, do_unlink=True)


def load_inspector(cfg):
	objs, arm, meshes, J, mp = import_rigged(os.path.join(L.SOURCE, cfg["src"]), lambda o: True,
		lambda o: not o.name.startswith("Ico"))
	# Parts (see review/ and work/parts_police_*): 85 cap, 87 trousers+belt,
	# 89 shirt, 91 head/hands/skin, 93 eyes, 95 eyebrows/lashes, 97 shoes.
	role = {"Object_85": "cap", "Object_87": "trousers", "Object_89": "shirt", "Object_97": "shoes"}
	src_img = None
	for o in meshes:
		r = role.get(o.name)
		if r is None:
			continue
		mat = o.data.materials[0]
		tex = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
		src_img = tex.image
		px = img_np(src_img)
		# YPX summer look: light grey-blue shirt, dark navy trousers and
		# cap, black shoes. Badges, emblems, lettering, patches painted out.
		tint = {"shirt": (0.62, 0.69, 0.78), "trousers": (0.10, 0.12, 0.21), "cap": (0.10, 0.12, 0.21),
			"shoes": (0.05, 0.05, 0.055)}[r]
		new = recolor_cloth(px, tint, dark=0.6 if r == "shirt" else 0.0, lo=0.65 if r == "shirt" else 0.6, hi=1.18, med=uv_median_lum(o, px))
		m2 = mat.copy()
		m2.name = r
		t2 = next(n for n in m2.node_tree.nodes if n.type == "TEX_IMAGE")
		t2.image = np_img(new, "insp_" + r)
		o.data.materials[0] = m2
	body = join(meshes, "src_body")
	remove_others([body])
	merge_groups(body, mp)
	hips = J["Hips"].copy()
	sole = L.mesh_coords(body)[:, 2].min()
	M = Matrix.Translation((-hips.x, -hips.y, -sole))
	transform(body, M)
	J = {k: M @ v for k, v in J.items()}
	return body, J


def load_elder(cfg):
	path = os.path.join(L.SOURCE, cfg["src"])
	# GLTF_created_0 is the T-pose copy; the two others are animated copies.
	# Its children: 24 body, 20/22 eyes, 25 hair cards (alpha), 27/29 teeth, 31 tongue.
	objs, arm, meshes, J, mp = import_rigged(path, lambda o: o.name == "GLTF_created_0",
		lambda o: o.name in ("Object_24", "Object_20", "Object_22"), use_pose=True)
	body_mat = next(o for o in meshes if o.name == "Object_24").data.materials[0]
	for o in meshes:
		if o.name != "Object_24":
			# eyes: same packed atlas as the body (Image_0 has the eye patches);
			# the .001 material only adds an alpha cornea layer.
			o.data.materials[0] = body_mat
	body = join(meshes, "src_body")
	remove_others([body])
	merge_groups(body, mp)
	return body, J


def load_young(cfg):
	objs = L.import_glb(os.path.join(L.SOURCE, cfg["src"]))
	meshes = [o for o in objs if o.type == "MESH"]
	for o in meshes:
		bake_world_shape(o)
	body = join(meshes, "src_body")
	remove_others([body])
	return body, None


def load_extras(cfg):
	objs = L.import_glb(os.path.join(L.SOURCE, cfg["src"]))
	o = next(x for x in objs if x.name == cfg["node"])
	bake_world_shape(o)
	body = join([o], "src_body")
	remove_others([body])
	return body, None


def load_single(cfg):
	objs = L.import_glb(os.path.join(L.SOURCE, cfg["src"]))
	meshes = [o for o in objs if o.type == "MESH"]
	for o in meshes:
		bake_world_shape(o)
	body = join(meshes, "src_body")
	remove_others([body])
	return body, None


def normalise(body, J, cfg):
	"""Rotate to face -Y, scale to the target height, soles to z = 0, centre x/y."""
	co = L.mesh_coords(body)
	R = Matrix.Rotation(math.radians(cfg.get("rotz", 0)), 4, "Z")
	co = co @ np.array(R)[:3, :3].T
	h = co[:, 2].max() - co[:, 2].min()
	s = cfg["height"] / h if cfg.get("height") else 1.0
	c = Vector(((co[:, 0].max() + co[:, 0].min()) / 2, (co[:, 1].max() + co[:, 1].min()) / 2, co[:, 2].min()))
	if J is not None:
		hp = R @ J["Hips"]
		c.x, c.y = hp.x, hp.y
	M = Matrix.Scale(s, 4) @ Matrix.Translation(-c) @ R
	transform(body, M)
	if J is not None:
		J = {k: M @ v for k, v in J.items()}
	log("normalised: scale %.4f height %.3f" % (s, h * s))
	return J


# ---------------------------------------------------------------- texture
def base_color_socket(mat):
	nt = mat.node_tree
	bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
	if bsdf is None:
		return None, (0.6, 0.6, 0.6, 1)
	inp = bsdf.inputs["Base Color"]
	if inp.is_linked:
		return inp.links[0].from_socket, None
	return None, tuple(inp.default_value)


def first_image(mat):
	sock, _ = base_color_socket(mat)
	seen, stack = set(), [sock.node] if sock else []
	while stack:
		n = stack.pop()
		if n in seen:
			continue
		seen.add(n)
		if n.type == "TEX_IMAGE" and n.image:
			return n
		for i in n.inputs:
			for l in i.links:
				stack.append(l.from_node)
	return None


def setup_cycles_bake():
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	sc.cycles.device = "CPU"
	sc.cycles.samples = 1
	sc.render.bake.margin = 6
	sc.render.bake.use_clear = True


def emission_override(mat, src_uv, color=None, vest=None):
	"""Turn the material into an emission of its base colour (or a fixed
	colour) so an EMIT bake copies the diffuse colour with no lighting."""
	nt = mat.node_tree
	out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
	em = nt.nodes.new("ShaderNodeEmission")
	if color is not None:
		em.inputs["Color"].default_value = color
	else:
		sock, const = base_color_socket(mat)
		if sock is not None:
			nt.links.new(sock, em.inputs["Color"])
		else:
			em.inputs["Color"].default_value = const
		if src_uv:
			for n in list(nt.nodes):
				if n.type == "TEX_IMAGE" and not n.inputs["Vector"].is_linked:
					uvn = nt.nodes.new("ShaderNodeUVMap")
					uvn.uv_map = src_uv
					nt.links.new(uvn.outputs["UV"], n.inputs["Vector"])
		if vest is not None:
			vest(nt, em)
	nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def add_bake_target(mat, img):
	nt = mat.node_tree
	n = nt.nodes.new("ShaderNodeTexImage")
	n.image = img
	n.name = "_bake_target"
	for x in nt.nodes:
		x.select = False
	n.select = True
	nt.nodes.active = n


def bake_emit(obj, img, uv_name, high=None):
	setup_cycles_bake()
	if high is None:
		sel([obj])
		bpy.ops.object.bake(type="EMIT", uv_layer=uv_name, margin=6, use_clear=True)
	else:
		sel([high, obj], obj)
		bpy.ops.object.bake(type="EMIT", uv_layer=uv_name, margin=6, use_clear=True, use_selected_to_active=True,
			cage_extrusion=0.015, max_ray_distance=0.04)


def pack_atlas_uv(o, src_uv, smart=False):
	me = o.data
	me.uv_layers.active = me.uv_layers[src_uv]
	at = me.uv_layers.new(name="atlas")
	me.uv_layers.active = at
	sel([o])
	bpy.context.scene.tool_settings.use_uv_select_sync = True
	mode("EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	if smart:
		bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0)
	bpy.ops.uv.select_all(action="SELECT")
	bpy.ops.uv.average_islands_scale()
	bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
	mode("OBJECT")
	me.uv_layers[src_uv].active_render = True
	return "atlas"


def finish_material(o, cid, img, uv_keep):
	me = o.data
	for name in [u.name for u in me.uv_layers if u.name != uv_keep]:
		me.uv_layers.remove(me.uv_layers[name])
	me.uv_layers[0].name = "UVMap"
	mat = bpy.data.materials.new(cid)
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Roughness"].default_value = 0.85
	bsdf.inputs["Metallic"].default_value = 0.0
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	me.materials.clear()
	me.materials.append(mat)
	np_mi = np.zeros(len(me.polygons), dtype=np.int32)
	me.polygons.foreach_set("material_index", np_mi)
	return mat


def shrink_image(img, cid):
	w, h = img.size
	f = min(1.0, TEX_MAX / max(w, h))
	n = img.copy()
	n.name = cid + "_basecolor"
	if f < 1:
		n.scale(int(w * f), int(h * f))
	n.pack()
	return n


def texture_keep(low, cid):
	mats = [m for m in low.data.materials if m]
	assert len(set(mats)) == 1, "keep mode needs one material, got %s" % [m.name for m in mats]
	tex = first_image(mats[0])
	uv = low.data.uv_layers.active.name
	if tex is not None and tex.inputs["Vector"].is_linked:
		uvn = tex.inputs["Vector"].links[0].from_node
		if uvn.type == "UVMAP" and uvn.uv_map:
			uv = uvn.uv_map
	else:
		uv = next((u.name for u in low.data.uv_layers if u.active_render), uv)
	img = shrink_image(tex.image, cid)
	finish_material(low, cid, img, uv)
	return img


def texture_bake(low, cid, cfg, high=None):
	me = low.data
	if high is None:
		src_uv = next((u.name for u in me.uv_layers if u.active_render), me.uv_layers[0].name)
		me.uv_layers[src_uv].name = "src"
		uv = pack_atlas_uv(low, "src")
	else:
		uv = pack_atlas_uv(low, me.uv_layers[0].name, smart=True)
	img = bpy.data.images.new(cid + "_basecolor", TEX_MAX, TEX_MAX, alpha=False)
	srcobj = high if high is not None else low
	for m in [m for m in srcobj.data.materials if m]:
		emission_override(m, None if high is not None else "src")
	if high is not None:
		dummy = bpy.data.materials.new("_bake_dummy")
		me.materials.clear()
		me.materials.append(dummy)
		add_bake_target(dummy, img)
	else:
		for m in [m for m in me.materials if m]:
			add_bake_target(m, img)
	t0 = time.time()
	bake_emit(low, img, uv, high)
	log("baked %s atlas %dpx in %.1fs" % (cid, TEX_MAX, time.time() - t0))
	img.pack()
	extra = {}
	if cfg.get("mask") and high is None:
		extra["mask"] = bake_mask(low, cid, cfg, uv)
	if cid == "inspector":
		extra["vest"] = bake_vest(low, cid, uv)
	mark_role_vertices(low, cfg, "G", "trousers")
	finish_material(low, cid, img, uv)
	return img, extra


def mark_role_vertices(o, cfg, ch, attr):
	"""Point attribute = 1 on vertices of faces whose material has mask role ch
	(kept through decimation-free steps, re-posing and weighting)."""
	roles = _material_roles(o, cfg)
	mids = {i for i, m in enumerate(o.data.materials) if m and roles.get(m.name) == ch}
	if not mids:
		return
	val = np.zeros(len(o.data.vertices), np.float32)
	for p in o.data.polygons:
		if p.material_index in mids:
			val[list(p.vertices)] = 1
	a = o.data.attributes.new(attr, "FLOAT", "POINT")
	a.data.foreach_set("value", val)


def lock_leg_sides(o, J):
	"""Below the hips a vertex on the +X side may only follow the left leg
	(and -X the right): legs that touch (baggy trousers, fused in the voxel
	proxy) otherwise drag fins of cloth across. The wrong side's weight is
	moved to the mirrored bone."""
	co = L.mesh_coords(o)
	W = weights_np(o)
	zc = J["Hips"][2] - 0.04
	low_ = co[:, 2] < zc
	n = 0
	for src, dst, m in (("Right", "Left", low_ & (co[:, 0] > 0)), ("Left", "Right", low_ & (co[:, 0] < 0))):
		for b in ("UpLeg", "Leg", "Foot", "ToeBase"):
			w = W[m, BI[src + b]]
			n += int((w > 0.001).sum())
			W[m, BI[dst + b]] += w
			W[m, BI[src + b]] = 0
	set_weights(o, W)
	log("leg side lock: %d cross-leg weights moved" % n)


def hems_follow_shin(o):
	"""Trouser hems hang over the shoe: give their foot / toe weight to the
	shin so the cloth does not flap out when the foot rotates."""
	a = o.data.attributes.get("trousers")
	if a is None:
		return
	m = np.empty(len(o.data.vertices), np.float32)
	a.data.foreach_get("value", m)
	W = weights_np(o)
	sel_ = m > 0.5
	for s_, _ in SIDES:
		for b in ("Foot", "ToeBase"):
			W[sel_, BI[s_ + "Leg"]] += W[sel_, BI[s_ + b]]
			W[sel_, BI[s_ + b]] = 0
	set_weights(o, W)
	log("trouser hems: foot weights moved to shin on %d vertices" % int(sel_.sum()))


def _material_roles(o, cfg):
	roles = {}
	for m in o.data.materials:
		if not m:
			continue
		for key, ch in cfg.get("masks", {}).items():
			if m.name == key or m.name.startswith(key):
				roles[m.name] = ch
	return roles


def bake_mask(low, cid, cfg, uv):
	"""R = top garment, G = trousers / skirt, B = headwear; black = keep."""
	img = bpy.data.images.new(cid + "_mask", 256, 256, alpha=False)
	roles = _material_roles(low, cfg)
	col = {"R": (1, 0, 0, 1), "G": (0, 1, 0, 1), "B": (0, 0, 1, 1)}
	for m in [m for m in low.data.materials if m]:
		nt = m.node_tree
		em = next(n for n in nt.nodes if n.type == "EMISSION")
		for l in list(em.inputs["Color"].links):
			nt.links.remove(l)
		em.inputs["Color"].default_value = col.get(roles.get(m.name), (0, 0, 0, 1))
		nt.nodes.active = nt.nodes["_bake_target"]
		nt.nodes["_bake_target"].image = img
	bake_emit(low, img, uv)
	img.pack()
	log("mask roles", roles)
	return img


def bake_vest(low, cid, uv):
	"""Second inspector texture: the shirt's torso as a fluorescent lime-yellow
	vest with two silver-grey reflective bands (world-space heights in the
	rest T-pose; sleeves stay shirt)."""
	img = bpy.data.images.new(cid + "_vest", TEX_MAX, TEX_MAX, alpha=False)
	for m in [m for m in low.data.materials if m]:
		nt = m.node_tree
		em = next(n for n in nt.nodes if n.type == "EMISSION")
		for l in list(em.inputs["Color"].links):
			nt.links.remove(l)
		# restore the base colour link
		sock, const = base_color_socket(m)
		if sock is not None:
			nt.links.new(sock, em.inputs["Color"])
		else:
			em.inputs["Color"].default_value = const
		if m.name.startswith("shirt"):
			geo = nt.nodes.new("ShaderNodeNewGeometry")
			sep = nt.nodes.new("ShaderNodeSeparateXYZ")
			nt.links.new(geo.outputs["Position"], sep.inputs[0])

			def mth(op, a, b=None, clamp=False):
				n = nt.nodes.new("ShaderNodeMath")
				n.operation = op
				n.use_clamp = clamp
				for k, v in enumerate((a, b)):
					if v is None:
						continue
					if isinstance(v, (int, float)):
						n.inputs[k].default_value = v
					else:
						nt.links.new(v, n.inputs[k])
				return n.outputs[0]
			ax = mth("ABSOLUTE", sep.outputs["X"])
			torso = mth("MULTIPLY", mth("LESS_THAN", ax, 0.215), mth("GREATER_THAN", sep.outputs["Z"], 0.93))
			z = sep.outputs["Z"]
			b1 = mth("LESS_THAN", mth("ABSOLUTE", mth("SUBTRACT", z, 1.065)), 0.026)
			b2 = mth("LESS_THAN", mth("ABSOLUTE", mth("SUBTRACT", z, 1.245)), 0.026)
			band = mth("MAXIMUM", b1, b2)
			# fold shading from the recoloured shirt (its green channel / tint)
			srgb = nt.nodes.new("ShaderNodeSeparateColor")
			nt.links.new(sock, srgb.inputs[0])
			shade = mth("MINIMUM", mth("MAXIMUM", mth("DIVIDE", srgb.outputs[1], 0.42), 0.8), 1.12)
			lime = nt.nodes.new("ShaderNodeMix")
			lime.data_type = "RGBA"
			lime.inputs[0].default_value = 0
			nt.links.new(band, lime.inputs[0])
			lime.inputs[6].default_value = (0.62, 0.86, 0.04, 1)
			lime.inputs[7].default_value = (0.55, 0.57, 0.6, 1)
			shaded = nt.nodes.new("ShaderNodeMix")
			shaded.data_type = "RGBA"
			shaded.blend_type = "MULTIPLY"
			shaded.inputs[0].default_value = 1
			nt.links.new(lime.outputs[2], shaded.inputs[6])
			comb = nt.nodes.new("ShaderNodeCombineColor")
			for k in range(3):
				nt.links.new(shade, comb.inputs[k])
			nt.links.new(comb.outputs[0], shaded.inputs[7])
			mix = nt.nodes.new("ShaderNodeMix")
			mix.data_type = "RGBA"
			nt.links.new(torso, mix.inputs[0])
			nt.links.new(sock, mix.inputs[6])
			nt.links.new(shaded.outputs[2], mix.inputs[7])
			nt.links.new(mix.outputs[2], em.inputs["Color"])
		nt.nodes.active = nt.nodes["_bake_target"]
		nt.nodes["_bake_target"].image = img
	bake_emit(low, img, uv)
	img.pack()
	return img


# ---------------------------------------------------------------- fitting
def fit_auto(md, cfg):
	"""First joint guess from the template proportions, refined on the body's
	own cross-sections. Returns joint heads + HeadTop/HandTip/ToeTip."""
	V = md.V
	H = V[:, 2].max()
	Hb = H - cfg.get("hat", 0.0)
	s = Hb / TMPL_HB
	Z = np.array([0, 0, 1.0])
	J = {}
	for b in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"):
		zf, yf = FIT[b]
		z = zf * Hb
		y = F.depth_at(md, z, yf)
		J[b] = np.array([0.0, 0.0 if y is None else y, z])
	chest = F.torso_halfwidth(md, 0.71 * Hb)
	for side, sg in SIDES:
		for b in ("Shoulder", "Arm"):
			zf, yf, xr = FIT[b]
			z = zf * Hb
			y = F.depth_at(md, z, yf)
			J[side + b] = np.array([sg * xr * chest, 0.0 if y is None else y, z])
		thigh, _ = F.slice_centre(md, np.array([sg * 0.085 * s, J["Hips"][1], 0.45 * Hb]), Z, side=sg)
		J[side + "UpLeg"] = np.array([thigh[0], thigh[1], FIT["UpLeg"] * Hb])
		knee, _ = F.slice_centre(md, np.array([thigh[0], thigh[1], FIT["Leg"] * Hb]), Z, side=sg)
		J[side + "Leg"] = knee
		# ankle from the flat foot on the ground (trouser hems hide it):
		# template ankle is 21% of the foot length in front of the heel
		foot = V[(V[:, 2] < 0.05 * s) & (V[:, 0] * sg > 0)]
		heel, toe = foot[:, 1].max(), foot[:, 1].min()
		xm = (foot[:, 0].max() + foot[:, 0].min()) / 2
		J[side + "Foot"] = np.array([xm, heel - FIT["ankle_frac"] * (heel - toe), FIT["Foot"] * Hb])
		J[side + "ToeBase"] = np.array([xm + sg * FIT["toe_x"] * s, heel - FIT["toe_frac"] * (heel - toe), FIT["toe_z"] * s])
		J[side + "ToeTip"] = np.array([xm + sg * FIT["toe_x"] * s, toe, FIT["toe_z"] * s])
		sh = J[side + "Arm"]
		try:
			tip = F.limb_tip(V, sg, sh, 0.40 * Hb, xmin=1.25 * chest)
		except ValueError:
			tip = sh + np.array([sg * 0.12, 0, -0.69]) * s  # arms hanging: hints set the real joints
		J[side + "HandTip"] = tip
		ln = np.linalg.norm(tip - sh)
		d = (tip - sh) / ln
		for b, f in (("ForeArm", FIT["fore"]), ("Hand", FIT["hand"])):
			p, _ = F.slice_centre(md, sh + d * f * ln, d, r=0.07 * s)
			J[side + b] = p
	J["HeadTop"] = np.array([0.0, J["Head"][1], H])
	log("fit: " + " ".join("%s(%.3f,%.3f,%.3f)" % (k, *v) for k, v in J.items()))
	return J


def apply_hints(md, J, hints):
	"""Per-character overrides: joint -> (x, y, z) or ((x, y, z), axis) to
	re-centre on the cross-section perpendicular to axis."""
	for k, v in hints.items():
		if isinstance(v[0], (list, tuple)):
			p, ax = np.array(v[0], float), np.array(v[1], float)
			J[k], _ = F.slice_centre(md, p, ax, r=v[2] if len(v) > 2 else 0.08)
		else:
			J[k] = np.array(v, float)
	return J


def make_rig(name, J, tmpl, follow_body=True):
	"""Armature with the 22 bones. follow_body: tails at the child joints (the
	body's actual limb directions); else template orientations."""
	data = bpy.data.armatures.new(name)
	ob = bpy.data.objects.new(name, data)
	bpy.context.scene.collection.objects.link(ob)
	sel([ob])
	mode("EDIT")
	eb = {}
	for b in BONES:
		e = data.edit_bones.new(b)
		h = V3(J[b])
		t = V3(J[CHILD[b]])
		if (t - h).length < 0.02:
			t = h + tmpl_dir(tmpl, b) * 0.05
		e.head, e.tail = h, t
		e.align_roll(tmpl.data.bones[b].matrix_local.to_3x3() @ Vector((0, 0, 1)))
		eb[b] = e
	for b in BONES:
		if PARENT[b]:
			eb[b].parent = eb[PARENT[b]]
	mode("OBJECT")
	return ob


HEAT_SCALE = 10.0


def heat_np(mesh, arm):
	"""Bone-heat weights as an array. Run on x10 copies of mesh and rig: at
	metre scale the heat solver often fails to factorise (tiny triangles),
	scaled up it is stable."""
	S = Matrix.Scale(HEAT_SCALE, 4)
	m2 = dup(mesh, "_heat_mesh")
	for vg in list(m2.vertex_groups):
		m2.vertex_groups.remove(vg)
	m2.data.transform(S)
	a2 = arm.copy()
	a2.data = arm.data.copy()
	bpy.context.scene.collection.objects.link(a2)
	a2.matrix_world = S
	sel([a2])
	bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
	sel([m2, a2], a2)
	bpy.ops.object.parent_set(type="ARMATURE_AUTO")
	W = weights_np(m2)
	bpy.data.objects.remove(m2, do_unlink=True)
	bpy.data.objects.remove(a2, do_unlink=True)
	return W


def heat_weights(mesh, arm, proxy=False):
	"""Bone-heat weights. Tried on the mesh itself; if heat fails for part
	of it (layered clothes, open seams), computed on a watertight voxel
	proxy of the body and transferred (nearest face, interpolated)."""
	W = heat_np(mesh, arm) if not proxy else np.zeros((1, 1))
	frac = float((W.sum(1) > 1e-4).mean())
	if not proxy:
		log("bone heat on mesh: %.1f%% vertices weighted" % (frac * 100))
	if frac > 0.995 and not proxy:
		set_weights(mesh, W)
		return "bone heat"
	# voxel size: the first that fuses the clothing layers into one main
	# shell (>= 85% of the vertices); thin layers can fall apart otherwise
	for vox in (0.012, 0.015, 0.0135, 0.018, 0.01):
		px = dup(mesh, "_proxy")
		for vg in list(px.vertex_groups):
			px.vertex_groups.remove(vg)
		m = px.modifiers.new("vr", "REMESH")
		m.mode = "VOXEL"
		m.voxel_size = vox
		m.adaptivity = 0.0
		sel([px])
		bpy.ops.object.modifier_apply(modifier=m.name)
		mode("EDIT")
		bpy.ops.mesh.select_all(action="SELECT")
		bpy.ops.mesh.separate(type="LOOSE")
		mode("OBJECT")
		parts = sorted([o for o in bpy.context.scene.objects if o.name.startswith("_proxy")], key=lambda o: -len(o.data.vertices))
		total = sum(len(o.data.vertices) for o in parts)
		main = len(parts[0].data.vertices) / total
		log("voxel proxy %.4f m: %d shells, main %.0f%%" % (vox, len(parts), main * 100))
		for o in parts[1:]:
			bpy.data.objects.remove(o, do_unlink=True)
		px = parts[0]
		if main >= 0.85:
			break
		bpy.data.objects.remove(px, do_unlink=True)
	else:
		raise RuntimeError("no voxel size gives a single body shell")
	decimate_to(px, 40000)
	Wp = heat_np(px, arm)
	pfrac = float((Wp.sum(1) > 1e-4).mean())
	log("bone heat on voxel proxy (%d tris): %.1f%% weighted" % (L.tris(px), pfrac * 100))
	set_weights(px, Wp)
	fill_unweighted(px)
	for vg in list(mesh.vertex_groups):
		mesh.vertex_groups.remove(vg)
	for b in BONES:
		mesh.vertex_groups.new(name=b)
	dt = mesh.modifiers.new("dt", "DATA_TRANSFER")
	dt.object = px
	dt.use_vert_data = True
	dt.data_types_verts = {"VGROUP_WEIGHTS"}
	dt.vert_mapping = "POLYINTERP_NEAREST"
	dt.layers_vgroup_select_src = "ALL"
	dt.layers_vgroup_select_dst = "NAME"
	sel([mesh])
	bpy.ops.object.modifier_move_to_index(modifier=dt.name, index=0)
	bpy.ops.object.modifier_apply(modifier=dt.name)
	bpy.data.objects.remove(px, do_unlink=True)
	return "bone heat on voxel proxy + transfer"


END_CHAIN = {"HeadTop": ("Head", "Neck"), "LeftHandTip": ("LeftHand", "LeftForeArm"),
	"RightHandTip": ("RightHand", "RightForeArm"), "LeftToeTip": ("LeftToeBase", "LeftFoot", "LeftLeg"),
	"RightToeTip": ("RightToeBase", "RightFoot", "RightLeg")}


def weights_sane(mesh, arm, J):
	"""The vertices nearest each limb end must follow that limb (catches a
	weighting that bound a hand to the hips or a foot to the other leg)."""
	W = weights_np(mesh)
	co = L.mesh_coords(mesh)
	bad = []
	for k, chain in END_CHAIN.items():
		d = np.linalg.norm(co - np.asarray(J[k]), axis=1)
		near = np.argsort(d)[:15]
		dom = [BONES[i] for i in W[near].argmax(1)]
		share = np.mean([b in chain for b in dom])
		if share < 0.8:
			bad.append("%s->%s" % (k, max(set(dom), key=dom.count)))
	return bad


def bind(mesh, arm, auto=True, proxy=False, J=None):
	"""Parent with an Armature modifier; auto: bone-heat weights (proxy: on
	a voxel copy, so loose clothing layers follow the limb under them)."""
	method = "source weights"
	if auto:
		method = heat_weights(mesh, arm, proxy)
		bad = weights_sane(mesh, arm, J) if J is not None else []
		if bad and proxy:
			log("proxy weights failed the limb-end check %s; using bone heat on the mesh" % bad)
			method = heat_weights(mesh, arm, False)
			bad = weights_sane(mesh, arm, J)
		if bad:
			raise RuntimeError("weights failed the limb-end check: %s" % bad)
	if not any(m.type == "ARMATURE" for m in mesh.modifiers):
		m = mesh.modifiers.new("Armature", "ARMATURE")
	mesh.parent = arm
	mesh.matrix_parent_inverse = Matrix()
	for m in mesh.modifiers:
		if m.type == "ARMATURE":
			m.object = arm
	fill_unweighted(mesh)
	return method


def weights_np(o):
	me = o.data
	W = np.zeros((len(me.vertices), len(BONES)), np.float32)
	names = {g.index: g.name for g in o.vertex_groups}
	for v in me.vertices:
		for g in v.groups:
			b = names.get(g.group)
			if b in BI:
				W[v.index, BI[b]] = g.weight
	return W


def set_weights(o, W):
	for vg in list(o.vertex_groups):
		o.vertex_groups.remove(vg)
	for b in BONES:
		vg = o.vertex_groups.new(name=b)
		col = W[:, BI[b]]
		for i in np.nonzero(col > 0)[0].tolist():
			vg.add([i], float(col[i]), "REPLACE")


def fill_unweighted(o):
	W = weights_np(o)
	tot = W.sum(1)
	bad = np.nonzero(tot < 1e-4)[0]
	if len(bad) == 0:
		return 0
	co = L.mesh_coords(o, world=True)
	good = np.nonzero(tot >= 1e-4)[0]
	kd = KDTree(len(good))
	for k, i in enumerate(good.tolist()):
		kd.insert(V3(co[i]), k)
	kd.balance()
	for i in bad.tolist():
		_, k, _ = kd.find(V3(co[i]))
		W[i] = W[good[k]]
	set_weights(o, W)
	log("filled %d unweighted vertices from neighbours" % len(bad))
	return len(bad)


def clean_weights(o, limit=4, smooth=0):
	W = weights_np(o)
	if smooth:
		W = smooth_weights(o, W, smooth)
	W[W < 0.01] = 0
	# keep the strongest `limit` influences, renormalise
	if W.shape[1] > limit:
		idx = np.argsort(-W, axis=1)[:, limit:]
		np.put_along_axis(W, idx, 0, axis=1)
	tot = W.sum(1, keepdims=True)
	W = np.where(tot > 0, W / np.maximum(tot, 1e-9), W)
	set_weights(o, W)
	return W


def smooth_weights(o, W, iters, factor=0.5):
	me = o.data
	e = np.empty(len(me.edges) * 2, np.int64)
	me.edges.foreach_get("vertices", e)
	e = e.reshape(-1, 2)
	n = len(me.vertices)
	for _ in range(iters):
		acc = np.zeros_like(W)
		cnt = np.zeros(n, np.float32)
		np.add.at(acc, e[:, 0], W[e[:, 1]])
		np.add.at(acc, e[:, 1], W[e[:, 0]])
		np.add.at(cnt, e[:, 0], 1)
		np.add.at(cnt, e[:, 1], 1)
		avg = acc / np.maximum(cnt, 1)[:, None]
		W = np.where(cnt[:, None] > 0, (1 - factor) * W + factor * avg, W)
	return W


def pose_matrices(arm, ops, hips_offset=None):
	"""ops: bone -> (world axis, degrees) applied in the parent's posed frame,
	or ("dir", target world direction), or ("keep",) = keep the rest world
	orientation. Returns armature-space posed matrices for all bones."""
	posed = {}
	bones = arm.data.bones
	for b in BONES:
		rest = bones[b].matrix_local
		p = PARENT[b]
		Pd = posed[p] @ bones[p].matrix_local.inverted() if p else Matrix()
		M = Pd @ rest
		op = ops.get(b)
		h = M.translation.copy()
		if op is not None:
			if op[0] == "dir":
				cur = (M.to_3x3() @ Vector((0, 1, 0))).normalized()
				q = cur.rotation_difference(V3(op[1]).normalized())
			elif op[0] == "keep":
				q = (rest.to_3x3() @ M.to_3x3().inverted()).to_quaternion()
			else:
				ax = Pd.to_quaternion() @ V3(op[0])
				q = Quaternion(ax, math.radians(op[1]))
			M = Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ M
		if b == "Hips" and hips_offset is not None:
			M = Matrix.Translation(hips_offset) @ M
		posed[b] = M
	return posed


def set_pose(arm, posed):
	bones = arm.data.bones
	for b in BONES:
		pb = arm.pose.bones[b]
		R = bones[b].matrix_local
		p = PARENT[b]
		if p:
			B = R.inverted() @ bones[p].matrix_local @ posed[p].inverted() @ posed[b]
		else:
			B = R.inverted() @ posed[b]
		pb.rotation_mode = "QUATERNION"
		pb.matrix_basis = B
	bpy.context.view_layer.update()


def clear_pose(arm):
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix()
	bpy.context.view_layer.update()


def repose(mesh, rig, tmpl, J, align=ALIGN, extra_ops=None):
	"""Rotate the listed bones so their directions equal the template's,
	apply the deformation to the mesh, return the moved joints."""
	ops = {b: ("dir", tmpl_dir(tmpl, b)) for b in align}
	for b in KEEP_WORLD:
		ops[b] = ("keep",)
	if extra_ops:
		ops.update(extra_ops)
	posed = pose_matrices(rig, ops)
	set_pose(rig, posed)
	mod = next(m for m in mesh.modifiers if m.type == "ARMATURE")
	sel([mesh])
	bpy.ops.object.modifier_apply(modifier=mod.name)
	mw = mesh.matrix_world.copy()
	mesh.parent = None
	mesh.matrix_world = mw
	J2 = {}
	for b in BONES:
		J2[b] = np.array(posed[b].translation)
		# end points follow their bone
	for b, t in CHILD.items():
		if t not in BI:
			Mb = posed[b] @ rig.data.bones[b].matrix_local.inverted()
			J2[t] = np.array(Mb @ V3(J[t]))
	angs = {b: math.degrees(tmpl_dir(tmpl, b).angle(V3(J[CHILD[b]]) - V3(J[b]))) for b in align}
	# check on the deformed mesh itself: vertices near each new hand tip must exist
	co = L.mesh_coords(mesh)
	for k in ("LeftHandTip", "RightHandTip"):
		d = np.linalg.norm(co - J2[k], axis=1).min()
		if d > 0.05:
			raise RuntimeError("re-pose failed: no mesh near %s (%.3f m)" % (k, d))
	log("re-posed (deg): " + ", ".join("%s %.1f" % (k, v) for k, v in angs.items()))
	return J2


def final_skeleton(tmpl, J):
	"""Copy of the template armature; only heads move (and lengths)."""
	data = tmpl.data.copy()
	data.name = "Skeleton"
	ob = bpy.data.objects.new("Skeleton", data)
	bpy.context.scene.collection.objects.link(ob)
	sel([ob])
	mode("EDIT")
	for b in BONES:
		e = data.edit_bones[b]
		M = e.matrix.copy()
		M.translation = V3(J[b])
		e.matrix = M
		ln = float(np.linalg.norm(np.array(J[CHILD[b]]) - np.array(J[b])))
		if b.endswith("Hand"):
			ln *= 0.8
		e.length = max(ln, 0.03)
	mode("OBJECT")
	return ob


def orientation_error(arm, tmpl):
	worst, wb = 0.0, None
	for b in BONES:
		a = arm.data.bones[b].matrix_local.to_3x3().to_quaternion()
		t = tmpl.data.bones[b].matrix_local.to_3x3().to_quaternion()
		d = math.degrees(a.rotation_difference(t).angle)
		d = min(d, 360 - d)
		if d > worst:
			worst, wb = d, b
	return worst, wb


# ---------------------------------------------------------------- review
POSES = {
	"rest": {},
	"armsdown": {"LeftArm": ((0, 1, 0), 75), "RightArm": ((0, 1, 0), -75)},
	"walk": {"LeftArm": ((0, 1, 0), 75), "RightArm": ((0, 1, 0), -75),
		"LeftUpLeg": ((1, 0, 0), -30), "LeftLeg": ((1, 0, 0), 12), "LeftFoot": ((1, 0, 0), 10),
		"RightUpLeg": ((1, 0, 0), 20), "RightLeg": ((1, 0, 0), 35), "RightFoot": ((1, 0, 0), -15)},
	"squat": {"LeftArm": ((0, 1, 0), 75), "RightArm": ((0, 1, 0), -75), "Spine": ((1, 0, 0), -12),
		"LeftUpLeg": ((1, 0, 0), -60), "LeftLeg": ((1, 0, 0), 100), "LeftFoot": ((1, 0, 0), -40),
		"RightUpLeg": ((1, 0, 0), -60), "RightLeg": ((1, 0, 0), 100), "RightFoot": ((1, 0, 0), -40)},
	"point": {"LeftArm": ((0, 1, 0), 75), "RightArm": ("dir", (-0.25, -0.75, 0.62))},
	"head45": {"LeftArm": ((0, 1, 0), 75), "RightArm": ((0, 1, 0), -75), "Head": ((0, 0, 1), 45)},
}
REVIEW_BBOX = (Vector((-0.95, -0.75, -0.03)), Vector((0.95, 0.75, 1.92)))


def review(cid, arm, body, poses=POSES):
	paths = []
	for pname, ops in poses.items():
		posed = pose_matrices(arm, ops)
		set_pose(arm, posed)
		zmin = L.world_bbox([body])[0].z
		if pname in ("squat", "walk"):
			posed = pose_matrices(arm, ops, hips_offset=Vector((0, 0, -zmin)))
			set_pose(arm, posed)
			zmin2 = L.world_bbox([body])[0].z
			log("pose %s: ground offset %.3f -> sole %.4f" % (pname, -zmin, zmin2))
		else:
			log("pose %s: sole z %.4f" % (pname, zmin))
		paths += L.render_views([body], os.path.join(L.REVIEW, "%s_%s" % (cid, pname)), views=("front", "side"),
			res=(300, 300), bbox=REVIEW_BBOX)
	clear_pose(arm)
	return paths


def joint_markers(J, r=0.016):
	objs = []
	mat = bpy.data.materials.new("_marker")
	mat.diffuse_color = (1, 0.1, 0.1, 1)
	for k, p in J.items():
		bpy.ops.mesh.primitive_ico_sphere_add(radius=r, subdivisions=1, location=V3(p))
		o = bpy.context.active_object
		o.name = "_mk_" + k
		o.data.materials.append(mat)
		o.show_in_front = True
		objs.append(o)
	return objs


def fit_render(cid, tag, body, J):
	"""Joints drawn over a see-through body (front + side) to check the fit."""
	mk = joint_markers(J)
	sc = bpy.context.scene
	paths = []
	old_alpha = None
	sc.display.shading.show_xray = True
	sc.display.shading.xray_alpha = 0.55
	paths = L.render_views([body], os.path.join(L.WORK, "fit_%s_%s" % (cid, tag)), views=("front", "side"),
		res=(640, 640), bbox=REVIEW_BBOX, extra=mk)
	sc.display.shading.show_xray = False
	for o in mk:
		bpy.data.objects.remove(o, do_unlink=True)
	return paths


# ---------------------------------------------------------------- build
def stats_weights(o):
	W = weights_np(o)
	nz = (W > 0).sum(1)
	return int(nz.max()), float(np.abs(W.sum(1) - 1).max())


def export(cid, arm, lod0, lod1):
	os.makedirs(L.GAME_OUT, exist_ok=True)
	path = os.path.join(L.GAME_OUT, cid + ".glb")
	for o in (lod0, lod1):
		o.parent = arm
		o.matrix_parent_inverse = Matrix()
		mods = [m for m in o.modifiers if m.type == "ARMATURE"]
		if not mods:
			m = o.modifiers.new("Armature", "ARMATURE")
			m.object = arm
		for m in mods:
			m.object = arm
	arm.animation_data_clear()
	clear_pose(arm)
	sel([arm, lod0, lod1], arm)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
		export_skins=True, export_morph=False, export_image_format="JPEG", export_jpeg_quality=88, export_yup=True,
		export_apply=False, export_extras=False, export_cameras=False, export_lights=False, export_texcoords=True,
		export_normals=True, export_tangents=False, export_all_influences=False, export_def_bones=False)
	log("exported", path, "%.0f KB" % (os.path.getsize(path) / 1024))
	return path


def save_image(img, path, fmt, quality=88):
	"""Raw pixel save (no view transform)."""
	img.filepath_raw = path
	img.file_format = fmt
	try:
		img.save(filepath=path, quality=quality)
	except TypeError:
		img.save()


def save_jpeg(img, path, quality=88):
	save_image(img, path, "JPEG", quality)


def save_png(img, path):
	save_image(img, path, "PNG")


def build(cid, do_render=True):
	cfg = CHARS[cid]
	t0 = time.time()
	log("=" * 20, cid)
	L.reset()
	tmpl = load_template()
	body, J = {"inspector": load_inspector, "elder": load_elder, "young": load_young, "extras": load_extras,
		"single": load_single}[cfg["load"]](cfg)
	if cfg["load"] != "inspector":
		J = normalise(body, J, cfg)
	n = merge_by_distance(body)
	log("source: %d tris, merged %d verts" % (L.tris(body), n))
	if cfg.get("hide"):
		remove_hidden(body, *cfg["hide"])
	rigged = J is not None
	# ---- LOD0 geometry
	high = None
	if cfg["tex"] == "s2a":
		high = body
		low = dup(body, "Body")
	else:
		low = body
		low.name = low.data.name = "Body"
	t = decimate_to(low, LOD0_MAX - 60, sym=False)
	log("LOD0 %d tris" % t)
	# ---- texture (in the source pose)
	extra = {}
	if cfg["tex"] == "keep":
		img = texture_keep(low, cid)
	else:
		img, extra = texture_bake(low, cid, cfg, high)
	if high is not None:
		bpy.data.objects.remove(high, do_unlink=True)
	low.data.shade_smooth()
	# ---- fit + re-pose
	md = F.meshdata_from_objects([low])
	if rigged:
		Jf = {k: np.array(v) for k, v in J.items()}
		auto = fit_auto(md, cfg)
		for k in ("HeadTop", "LeftHandTip", "RightHandTip", "LeftToeTip", "RightToeTip"):
			Jf[k] = auto[k]
	else:
		Jf = fit_auto(md, cfg)
		Jf = apply_hints(md, Jf, cfg.get("hints", {}))
	paths = fit_render(cid, "src", low, Jf) if do_render else []
	rig = make_rig("FitRig", Jf, tmpl)
	bind(low, rig, auto=not rigged, proxy=cfg.get("proxy", False), J=Jf)
	if cid == "inspector":
		J2 = {k: v for k, v in Jf.items()}
		clear_pose(rig)
		mod = next(m for m in low.modifiers if m.type == "ARMATURE")
		low.modifiers.remove(mod)
		low.parent = None
	else:
		J2 = repose(low, rig, tmpl, Jf, extra_ops=cfg.get("repose_ops"))
	bpy.data.objects.remove(rig, do_unlink=True)
	# re-centre: hips over x = y = 0, soles at z = 0
	co = L.mesh_coords(low)
	off = Vector((-J2["Hips"][0], -J2["Hips"][1], -co[:, 2].min()))
	transform(low, Matrix.Translation(off))
	J2 = {k: np.array(V3(v) + off) for k, v in J2.items()}
	# ---- final skeleton + weights
	arm = final_skeleton(tmpl, J2)
	err, eb = orientation_error(arm, tmpl)
	if not rigged:
		method = bind(low, arm, auto=True, proxy=cfg.get("proxy", False), J=J2)
		lock_leg_sides(low, J2)
		hems_follow_shin(low)
		W = clean_weights(low, smooth=1)
	else:
		method = "source skin weights (merged to 22 bones)"
		low.parent = arm
		m = low.modifiers.new("Armature", "ARMATURE")
		m.object = arm
		W = clean_weights(low, smooth=0)
	if do_render:
		paths += fit_render(cid, "final", low, J2)
	# ---- LOD1
	lod1 = dup(low, "Body_lod1")
	t1 = decimate_to(lod1, min(LOD1_MAX - 40, int(L.tris(low) * 0.6)))
	clean_weights(lod1)
	lod1.parent = arm
	m = lod1.modifiers.new("Armature", "ARMATURE")
	m.object = arm
	mx0, nerr0 = stats_weights(low)
	mx1, nerr1 = stats_weights(lod1)
	co = L.mesh_coords(low)
	height = co[:, 2].max() - co[:, 2].min()
	info = dict(id=cid, kind=cfg["kind"], tris0=L.tris(low), tris1=L.tris(lod1), height=round(height, 3),
		hips_z=round(float(J2["Hips"][2]), 4), orient_err_deg=round(err, 4), orient_err_bone=eb,
		max_w0=mx0, max_w1=mx1, norm_err=round(max(nerr0, nerr1), 5), tex=list(img.size),
		sole=round(float(co[:, 2].min()), 4), mask=bool(extra.get("mask")), weights=method)
	log("STATS", json.dumps(info))
	# ---- export
	glb = export(cid, arm, low, lod1)
	if extra.get("mask"):
		save_png(extra["mask"], os.path.join(L.GAME_OUT, cid + "_mask.png"))
	if extra.get("vest"):
		save_jpeg(extra["vest"], os.path.join(L.GAME_OUT, cid + "_vest.jpg"))
		save_png(extra["vest"], os.path.join(L.WORK, cid + "_vest_preview.png"))
	# ---- review renders
	if do_render:
		lod1.hide_render = True
		rp = review(cid, arm, low)
		lod1.hide_render = False
		low.hide_render = True
		rp += L.render_views([lod1], os.path.join(L.REVIEW, "%s_lod1" % cid), views=("front",), res=(300, 300),
			bbox=REVIEW_BBOX)
		low.hide_render = False
		L.contact_sheet(rp, os.path.join(L.REVIEW, "%s_sheet.png" % cid), 6)
		L.contact_sheet(paths, os.path.join(L.WORK, "fit_%s_sheet.png" % cid), 2)
		info["review"] = rp
	bpy.data.objects.remove(tmpl, do_unlink=True)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(L.WORK, "people_%s.blend" % cid), compress=True)
	log("%s done in %.0fs" % (cid, time.time() - t0))
	return info


# ---------------------------------------------------------------- verify
def verify(ids):
	"""Re-import every exported GLB next to the template exported the same
	way and compare bone rest rotations, counts, materials, influences."""
	L.reset()
	tmpl = load_template()
	tpath = os.path.join(L.WORK, "_template_skeleton.glb")
	sel([tmpl])
	bpy.ops.export_scene.gltf(filepath=tpath, export_format="GLB", use_selection=True, export_animations=False)
	res = {}
	for cid in ids:
		path = os.path.join(L.GAME_OUT, cid + ".glb")
		if not os.path.exists(path):
			continue
		L.reset()
		t_objs = L.import_glb(tpath)
		ta = next(o for o in t_objs if o.type == "ARMATURE")
		objs = L.import_glb(path)
		arm = next(o for o in objs if o.type == "ARMATURE")
		worst = 0.0
		for b in BONES:
			q1 = (arm.matrix_world @ arm.data.bones[b].matrix_local).to_quaternion()
			q2 = (ta.matrix_world @ ta.data.bones[b].matrix_local).to_quaternion()
			worst = max(worst, math.degrees(q1.rotation_difference(q2).angle))
		# (the importer adds an "Icosphere" bone-shape helper; not in the file)
		meshes = {o.name: o for o in objs if o.type == "MESH" and not o.name.startswith("Icosphere")}
		mats = sorted({m.name for o in meshes.values() for m in o.data.materials if m})
		imgs = [(i.name, tuple(i.size)) for i in bpy.data.images if i.size[0]]
		mxw = 0
		for o in meshes.values():
			for v in o.data.vertices:
				mxw = max(mxw, sum(1 for g in v.groups if g.weight > 0))
		res[cid] = dict(bones=len(arm.data.bones), arm=arm.name, meshes={k: L.tris(o) for k, o in meshes.items()},
			materials=mats, images=imgs, max_influences=mxw, rot_err_deg=round(worst, 4),
			actions=len(bpy.data.actions), size_kb=round(os.path.getsize(path) / 1024))
		log("VERIFY", cid, json.dumps(res[cid]))
	return res


def write_people_json(infos):
	path = os.path.join(L.GAME_OUT, "people.json")
	data = {}
	if os.path.exists(path):
		data = json.load(open(path))
	for cid, info in infos.items():
		cfg = CHARS[cid]
		meta = source_meta(cfg["src"])
		data[cid] = {"kind": cfg["kind"], "height_m": info["height"], "hips_z": info["hips_z"],
			"file": cid + ".glb", "mask": (cid + "_mask.png") if info.get("mask") else None,
			"source": "assets-src/people/source/" + cfg["src"] + (("#" + cfg["node"]) if cfg.get("node") else ""),
			"author": meta.get("author"), "licence": meta.get("license"), "url": meta.get("source"),
			"title": meta.get("title")}
		if cid == "inspector":
			data[cid]["vest_texture"] = "inspector_vest.jpg"
	for k in [k for k in data if CHARS.get(k, {}).get("skip")]:
		del data[k]
	order = [k for k in ORDER if k in data] + [k for k in data if k not in ORDER]
	with open(path, "w", newline="\n") as f:
		json.dump({k: data[k] for k in order}, f, indent=1, ensure_ascii=False)
		f.write("\n")
	log("wrote", path)


def source_meta(fn):
	import struct
	with open(os.path.join(L.SOURCE, fn), "rb") as f:
		f.read(12)
		ln, _ = struct.unpack("<II", f.read(8))
		js = json.loads(f.read(ln))
	return js.get("asset", {}).get("extras", {})


def gltf_json(path):
	import struct
	with open(path, "rb") as f:
		f.read(12)
		ln, _ = struct.unpack("<II", f.read(8))
		return json.loads(f.read(ln))


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	do_render = "--no-render" not in argv
	ids = [a for a in argv if not a.startswith("--")] or ORDER
	for cid in ids:
		if CHARS[cid].get("skip"):
			log("skipping %s: %s" % (cid, CHARS[cid]["skip"]))
	ids = [c for c in ids if not CHARS[c].get("skip")]
	infos = {}
	for cid in ids:
		infos[cid] = build(cid, do_render)
	ver = verify(ids)
	write_people_json(infos)
	print("\n%-9s %6s %6s %6s %6s %8s %5s %5s %8s %s" % ("id", "tris0", "tris1", "height", "hipsZ", "orient", "maxW", "tex",
		"glb-rot", "weights"))
	for cid, i in infos.items():
		v = ver.get(cid, {})
		js = gltf_json(os.path.join(L.GAME_OUT, cid + ".glb"))
		alpha = sorted({m.get("alphaMode", "OPAQUE") for m in js.get("materials", [])})
		print("%-9s %6d %6d %6.3f %6.3f %8.4f %5d %5d %8s %s | joints %d, anims %d, alpha %s, img %s" % (cid, i["tris0"],
			i["tris1"], i["height"], i["hips_z"], i["orient_err_deg"], max(i["max_w0"], i["max_w1"]), i["tex"][0],
			v.get("rot_err_deg"), i["weights"], len(js["skins"][0]["joints"]), len(js.get("animations", [])), alpha,
			[im.get("mimeType") for im in js.get("images", [])]))
	if do_render:
		allp = []
		for cid in ORDER:
			for pn in POSES:
				for v in ("front", "side"):
					p = os.path.join(L.REVIEW, "%s_%s_%s.png" % (cid, pn, v))
					if os.path.exists(p):
						allp.append(p)
		L.contact_sheet(allp, os.path.join(L.REVIEW, "all.png"), 12)


if __name__ == "__main__":
	main()
