extends SceneTree
## Offline: the people's skinned GLBs + the shared clips -> what the game
## draws (PeopleKit), so that no Skeleton3D runs at play time:
##   godot --headless --path . --script res://tests/bake_people.gd
## Reads  res://assets/people/people.json  (the characters, from rig_people.py)
##        res://assets/people/anims.glb + anims.json (the clips, make_anims.py)
## Writes res://assets/people/baked/
##   <id>_lod0.res, <id>_lod1.res  ArrayMesh: bind-pose vertices, CUSTOM0 =
##       the 4 bone indices (Skeleton3D order), CUSTOM1 = their weights
##   <id>_anim.res  ImageTexture RGBAH, width 3 * bones, one row per frame of
##       every clip: the skin matrix (pose * bind) of each bone as 3 texels
##       (its rows), turned to face -Z like every other person in the game
##   people.json  {clips: {name: {row, frames, loop, fps, speed}}, chars: {...}}
## Clips are applied as local bone rotations (all bodies share the rest
## orientations, see assets-src/people/CONVENTIONS.md); the Hips location
## keys are offsets, scaled by this body's hip height.
## Also usable on a raw Mixamo GLB: names lose "mixamorig:" and "_NN".

var DIR := "res://assets/people/" # --dir=res://... (a test fixture)
var OUT := "res://assets/people/baked/" # --out=res://...
const FACE := Basis(Vector3.UP, PI) # +Z (glTF) -> -Z (the game's people)

var _fail := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			DIR = arg.substr(6)
		elif arg.begins_with("--out="):
			OUT = arg.substr(6)
	var people: Variant = _json(DIR + "people.json")
	var anims_meta: Variant = _json(DIR + "anims.json")
	if not (people is Dictionary) or not (anims_meta is Dictionary):
		push_error("bake_people: people.json / anims.json missing")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var clips := _load_clips(anims_meta)
	if clips.is_empty():
		quit(1)
		return
	var out := {"clips": {}, "chars": {}, "bones": []}
	var row := 0
	for c in clips["list"]:
		var meta: Dictionary = c["meta"]
		out["clips"][c["name"]] = {"row": row, "frames": c["frames"], "loop": c["loop"], "fps": c["fps"],
				"speed": float(meta.get("speed_mps", 0.0))}
		row += int(c["frames"])
	if row > 2047:
		push_error("bake_people: %d frame rows (max 2047, the shader's packing)" % row)
		quit(1)
		return
	var chars: Dictionary = people.get("characters", people)
	for id in chars:
		var info: Dictionary = chars[id]
		var res := _bake_char(str(id), info, clips, row)
		if res.is_empty():
			_fail += 1
			continue
		out["chars"][id] = res
		out["bones"] = res["bones"]
		(out["chars"][id] as Dictionary).erase("bones")
	var f := FileAccess.open(OUT + "people.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("BAKE people: %d characters, %d clips, %d rows, %d failed" % [
			(out["chars"] as Dictionary).size(), (out["clips"] as Dictionary).size(), row, _fail])
	quit(1 if _fail > 0 else 0)


func _json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func clean(n: String) -> String:
	var s := n.get_slice(":", n.get_slice_count(":") - 1)
	if s.begins_with("mixamorig"):
		s = s.substr(9).lstrip("_")
	var re := RegEx.create_from_string("_\\d+$")
	return re.sub(s, "")


# ------------------------------------------------------------------ clips
## {list: [{name, anim, frames, loop, fps, meta}], rest: {bone: Transform3D}, hips_y}
func _load_clips(meta: Dictionary) -> Dictionary:
	var ps := load(DIR + "anims.glb") as PackedScene
	if ps == null:
		push_error("bake_people: anims.glb missing")
		return {}
	var root := ps.instantiate()
	var player := root.find_children("*", "AnimationPlayer", true, false)
	var sk := root.find_children("*", "Skeleton3D", true, false)
	if player.is_empty() or sk.is_empty():
		push_error("bake_people: anims.glb has no AnimationPlayer / Skeleton3D")
		return {}
	var ap := player[0] as AnimationPlayer
	var tsk := sk[0] as Skeleton3D
	var rest := {}
	for b in tsk.get_bone_count():
		rest[clean(tsk.get_bone_name(b))] = tsk.get_bone_rest(b)
	var global_rest := {}
	for b in tsk.get_bone_count():
		global_rest[clean(tsk.get_bone_name(b))] = tsk.get_bone_global_rest(b)
	var list: Array = []
	var clip_meta: Dictionary = meta.get("clips", meta)
	for name in clip_meta:
		var m: Dictionary = clip_meta[name]
		if not ap.has_animation(name):
			push_error("bake_people: clip %s not in anims.glb (has %s)" % [name, ap.get_animation_list()])
			_fail += 1
			continue
		var a := ap.get_animation(name)
		var fps := float(m.get("fps", 30.0))
		var loop := bool(m.get("loop", true))
		# A loop's last frame equals its first: keep 0..n-1, the shader wraps.
		var n := roundi(a.length * fps)
		var frames := n if loop else n + 1
		if m.has("frames"):
			frames = int(m["frames"]) if not loop else mini(int(m["frames"]), n)
		var tracks := {} # bone -> [rot track, pos track]
		for t in a.get_track_count():
			var bone := clean(str(a.track_get_path(t).get_subname(0)))
			if bone == "":
				continue
			if not tracks.has(bone):
				tracks[bone] = [-1, -1]
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D:
					tracks[bone][0] = t
				Animation.TYPE_POSITION_3D:
					tracks[bone][1] = t
		if frames > 255:
			push_error("bake_people: clip %s has %d frames (max 255, the shader's packing)" % [name, frames])
			_fail += 1
			continue
		list.append({"name": name, "anim": a, "frames": maxi(frames, 1), "loop": loop, "fps": fps, "meta": m,
				"tracks": tracks})
	var hips_y: float = (global_rest["Hips"] as Transform3D).origin.y if global_rest.has("Hips") else 0.9
	root.free()
	return {"list": list, "rest": rest, "global_rest": global_rest, "hips_y": hips_y}


# ------------------------------------------------------------------ one body
func _bake_char(id: String, info: Dictionary, clips: Dictionary, rows: int) -> Dictionary:
	var path := DIR + id + ".glb"
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("bake_people: %s missing" % path)
		return {}
	var root := ps.instantiate()
	get_root().add_child(root)
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		push_error("bake_people: %s has no skeleton" % id)
		root.free()
		return {}
	var sk := sks[0] as Skeleton3D
	var nb := sk.get_bone_count()
	var names: Array = []
	for b in nb:
		names.append(clean(sk.get_bone_name(b)))
	# The rest orientations must be the clips' (CONVENTIONS.md).
	var worst := 0.0
	var trest: Dictionary = clips["rest"]
	for b in nb:
		if trest.has(names[b]):
			var q1 := sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var q2 := (trest[names[b]] as Transform3D).basis.get_rotation_quaternion()
			worst = maxf(worst, rad_to_deg(q1.angle_to(q2)))
	if worst > 2.0:
		push_warning("bake_people: %s rest differs from the clips' by %.1f deg" % [id, worst])
	var hips := names.find("Hips")
	var hips_y := sk.get_bone_global_rest(hips).origin.y if hips >= 0 else float(clips["hips_y"])
	var hscale := hips_y / float(clips["hips_y"])
	# Meshes: Body / Body_lod1 (or the largest two).
	var mis: Array = root.find_children("*", "MeshInstance3D", true, false)
	mis.sort_custom(func(x: MeshInstance3D, y: MeshInstance3D) -> bool:
		return _tris(x.mesh) > _tris(y.mesh))
	var lod0: MeshInstance3D = null
	var lod1: MeshInstance3D = null
	for mi: MeshInstance3D in mis:
		if String(mi.name).to_lower().ends_with("lod1"):
			lod1 = mi
		elif lod0 == null:
			lod0 = mi
	if lod0 == null:
		push_error("bake_people: %s has no mesh" % id)
		root.free()
		return {}
	if lod1 == null:
		lod1 = lod0
	# Bind pose per skeleton bone, from the LOD0 skin.
	var bind := {}
	var albedo := ""
	var res := {}
	for pair in [[lod0, "lod0"], [lod1, "lod1"]]:
		var mi: MeshInstance3D = pair[0]
		var mesh := _convert(mi, sk, names, bind, id)
		if mesh == null:
			root.free()
			return {}
		ResourceSaver.save(mesh, OUT + "%s_%s.res" % [id, pair[1]])
		res[pair[1]] = OUT + "%s_%s.res" % [id, pair[1]]
		res["tris_" + pair[1]] = _tris(mesh)
		if albedo == "":
			var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
			if mi.get_surface_override_material(0):
				mat = mi.get_surface_override_material(0) as BaseMaterial3D
			if mat and mat.albedo_texture:
				albedo = mat.albedo_texture.resource_path
	# The animation texture.
	var img := Image.create_empty(nb * 3, rows, false, Image.FORMAT_RGBAH)
	var row := 0
	var lrest: Array = []
	for b in nb:
		lrest.append(sk.get_bone_rest(b))
	var parent: Array = []
	for b in nb:
		parent.append(sk.get_bone_parent(b))
	var tr_hips: Transform3D = trest.get("Hips", Transform3D())
	for c in clips["list"]:
		var a: Animation = c["anim"]
		var tracks: Dictionary = c["tracks"]
		for f in int(c["frames"]):
			var t := float(f) / float(c["fps"])
			var glob: Array = []
			glob.resize(nb)
			for b in nb:
				var local: Transform3D = lrest[b]
				var tr: Array = tracks.get(names[b], [-1, -1])
				if int(tr[0]) >= 0:
					local.basis = Basis(a.rotation_track_interpolate(int(tr[0]), t))
				if b == hips and int(tr[1]) >= 0:
					var p := a.position_track_interpolate(int(tr[1]), t)
					local.origin = (lrest[b] as Transform3D).origin + (p - tr_hips.origin) * hscale
				var pb: int = parent[b]
				glob[b] = local if pb < 0 else (glob[pb] as Transform3D) * local
			for b in nb:
				var m: Transform3D = Transform3D(FACE, Vector3.ZERO) * (glob[b] as Transform3D) * \
						(bind.get(b, Transform3D()) as Transform3D)
				var bs := m.basis
				img.set_pixel(b * 3 + 0, row, Color(bs.x.x, bs.y.x, bs.z.x, m.origin.x))
				img.set_pixel(b * 3 + 1, row, Color(bs.x.y, bs.y.y, bs.z.y, m.origin.y))
				img.set_pixel(b * 3 + 2, row, Color(bs.x.z, bs.y.z, bs.z.z, m.origin.z))
			row += 1
	var tex := ImageTexture.create_from_image(img)
	ResourceSaver.save(tex, OUT + id + "_anim.res")
	res["anim"] = OUT + id + "_anim.res"
	res["albedo"] = albedo
	var mask := DIR + id + "_mask.png"
	res["mask"] = mask if FileAccess.file_exists(mask) or ResourceLoader.exists(mask) else ""
	var vest := DIR + id + "_vest.jpg"
	res["vest"] = vest if ResourceLoader.exists(vest) else ""
	res["kind"] = str(info.get("kind", "man"))
	res["height"] = float(info.get("height_m", 1.75))
	res["hips_y"] = hips_y
	res["rest_error_deg"] = snappedf(worst, 0.01)
	res["bones"] = names
	res["props"] = _bake_props(id, sk, names, clips)
	print("  %-10s %-9s bones %d  tris %d / %d  hips %.3f  rest err %.2f deg  albedo %s" % [
			id, res["kind"], nb, res["tris_lod0"], res["tris_lod1"], hips_y, worst, albedo])
	root.free()
	return res


static func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var n := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		n += idx.size() / 3 if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## The skinned mesh -> plain ArrayMesh with the bones in CUSTOM0/1 (skeleton
## bone order); fills `bind` (bone -> bind pose) from its Skin.
func _convert(mi: MeshInstance3D, sk: Skeleton3D, names: Array, bind: Dictionary, id: String) -> ArrayMesh:
	var skin := mi.skin
	if skin == null:
		push_error("bake_people: %s/%s has no skin" % [id, mi.name])
		return null
	var bind_to_bone := PackedInt32Array()
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		var bn := str(skin.get_bind_name(i))
		if bn != "":
			bone = sk.find_bone(bn)
			if bone < 0:
				bone = names.find(clean(bn))
		if bone < 0:
			push_error("bake_people: %s bind %d (%s) has no bone" % [id, i, bn])
			return null
		bind_to_bone.append(bone)
		var bp := skin.get_bind_pose(i)
		if bind.has(bone) and not (bind[bone] as Transform3D).is_equal_approx(bp):
			push_warning("bake_people: %s bone %s has two bind poses" % [id, names[bone]])
		bind[bone] = bp
	# The mesh is in the skeleton's space only if it sits at the skeleton.
	var rel := sk.global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else Transform3D()
	if not rel.is_equal_approx(Transform3D()):
		push_warning("bake_people: %s mesh not at the skeleton (%s)" % [id, rel])
	var out := ArrayMesh.new()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var nv := verts.size()
		if bones.size() == 0 or nv == 0:
			push_error("bake_people: %s surface %d has no bones" % [id, s])
			return null
		var per := bones.size() / nv # 4 or 8
		var c0 := PackedFloat32Array()
		var c1 := PackedFloat32Array()
		c0.resize(nv * 4)
		c1.resize(nv * 4)
		for v in nv:
			# The 4 heaviest influences, renormalised.
			var pairs: Array = []
			for k in per:
				pairs.append([weights[v * per + k], bones[v * per + k]])
			pairs.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			var sum := 0.0
			for k in 4:
				sum += float(pairs[k][0])
			sum = maxf(sum, 1e-6)
			for k in 4:
				var bi: int = pairs[k][1]
				c0[v * 4 + k] = float(bind_to_bone[bi]) if bi < bind_to_bone.size() else 0.0
				c1[v * 4 + k] = float(pairs[k][0]) / sum
			lo = lo.min(verts[v])
			hi = hi.max(verts[v])
		arr[Mesh.ARRAY_BONES] = null
		arr[Mesh.ARRAY_WEIGHTS] = null
		arr[Mesh.ARRAY_COLOR] = null
		arr[Mesh.ARRAY_CUSTOM0] = c0
		arr[Mesh.ARRAY_CUSTOM1] = c1
		var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | \
				(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	# Arms swing out, the body turns: a box round any pose.
	out.custom_aabb = AABB(Vector3(-1.1, -0.1, -1.1), Vector3(2.2, maxf(hi.y - lo.y, 1.0) + 0.6, 2.2))
	return out


## The hand props (assets/props/props.json, kind "hand"; their vertices are
## in the template skeleton's rest space) moved onto this body's hand and
## bound wholly to that bone: {prop id: mesh path}.
func _bake_props(id: String, sk: Skeleton3D, names: Array, clips: Dictionary) -> Dictionary:
	var out := {}
	var meta: Variant = _json("res://assets/props/props.json")
	if not (meta is Dictionary):
		return out
	var props: Dictionary = (meta as Dictionary).get("props", {})
	var trest: Dictionary = clips["global_rest"]
	for pid in props:
		var pm: Dictionary = props[pid]
		if str(pm.get("kind", "")) != "hand" or str(pm.get("mesh_space", "")) != "skeleton_rest":
			continue
		var bone_name := str(pm["bone"])
		var b := names.find(bone_name)
		if b < 0 or not trest.has(bone_name):
			push_error("bake_people: prop %s: no bone %s" % [pid, bone_name])
			_fail += 1
			continue
		# Template hand -> this body's hand (same orientation, other place).
		var move: Transform3D = sk.get_bone_global_rest(b) * (trest[bone_name] as Transform3D).affine_inverse()
		var ps := load("res://assets/props/" + str(pm["file"])) as PackedScene
		if ps == null:
			push_error("bake_people: prop %s missing" % pid)
			_fail += 1
			continue
		var root := ps.instantiate()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var xf := move * _rel(mi, root)
			for sfc in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(sfc)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var order: PackedInt32Array = idx
				if order.is_empty():
					for k in vs.size():
						order.append(k)
				for k in order:
					st.set_custom(0, Color(float(b), 0, 0, 0))
					st.set_custom(1, Color(1, 0, 0, 0))
					if uv.size() > k:
						st.set_uv(uv[k])
					if ns.size() > k:
						st.set_normal((xf.basis * ns[k]).normalized())
					st.add_vertex(xf * vs[k])
		root.free()
		var mesh := st.commit()
		mesh.custom_aabb = AABB(Vector3(-1.1, -0.1, -1.1), Vector3(2.2, 2.4, 2.2))
		var path := OUT + "%s_prop_%s.res" % [id, pid]
		ResourceSaver.save(mesh, path)
		out[pid] = path
	return out


## n's transform in root's space (the tree is not running yet here).
static func _rel(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D()
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf
