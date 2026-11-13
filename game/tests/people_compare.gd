extends SceneTree
## Checks the baked skinning against Godot's own: the same body and frame,
## left through Skeleton3D, right through person_skin.gdshader; and a row of
## every baked body playing every clip. Saves a screenshot:
##   godot --path . --script res://tests/people_compare.gd -- [--dir=res://...] [--out=user://x.png]
##         [--clip=walk] [--frame=8]

var DIR := "res://assets/people/"
var BAKED := "res://assets/people/baked/"
var SHOT := "user://people_compare.png"
var CLIP := "walk"
var FRAME := 8
var _n := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			DIR = arg.substr(6)
			BAKED = DIR + "baked/"
		elif arg.begins_with("--out="):
			SHOT = arg.substr(6)
		elif arg.begins_with("--clip="):
			CLIP = arg.substr(7)
		elif arg.begins_with("--frame="):
			FRAME = int(arg.substr(8))


func _build() -> void:
	# The autoloads' screens (loading, toasts) would cover the picture.
	for n in get_root().find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in get_root().get_children():
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BAKED + "people.json"))
	var world := Node3D.new()
	get_root().add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	world.add_child(ground)
	var clips: Dictionary = data["clips"]
	var ids: Array = (data["chars"] as Dictionary).keys()
	var x := 0.0
	for id in ids:
		var c: Dictionary = data["chars"][id]
		# Godot's skinning, posed by hand with the clip's frame.
		var ps := load(DIR + id + ".glb") as PackedScene
		var ref := ps.instantiate() as Node3D
		world.add_child(ref)
		ref.position = Vector3(x - 0.45, 0, 0)
		ref.rotation.y = PI
		_pose(ref, CLIP, FRAME)
		# The shader's.
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = load(str(c["lod0"]))
		mm.instance_count = 1
		var sk := ref.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var basis := (ref.global_transform.affine_inverse() * sk.global_transform).basis
		# The bake turned the body to face -Z (FACE) in the skeleton's space.
		var face := Basis(Vector3.UP, PI)
		mm.set_instance_transform(0, Transform3D(face * basis * face, Vector3(x + 0.45, 0, 0)))
		var cl: Dictionary = clips.get(CLIP, clips.values()[0])
		var packed := float(int(cl["frames"])) * (1.0 if bool(cl["loop"]) else -1.0)
		mm.set_instance_custom_data(0, Color(float(cl["row"]), packed, float(FRAME), 0.0))
		mm.set_instance_color(0, Color(0, 0, 0, 0))
		mmi.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/person_skin.gdshader")
		mat.set_shader_parameter("anim_tex", load(str(c["anim"])))
		if str(c["albedo"]) != "":
			mat.set_shader_parameter("albedo_tex", load(str(c["albedo"])))
		mmi.material_override = mat
		world.add_child(mmi)
		# The clip's hand prop (as the game shows it).
		var pid := str(PeopleKit.PROP_OF.get(CLIP, ""))
		if pid == "tablet" and str(c.get("kind", "")) != "inspector":
			pid = ""
		if pid != "" and (c.get("props", {}) as Dictionary).has(pid):
			var pmi := MultiMeshInstance3D.new()
			var ppm := MultiMesh.new()
			ppm.transform_format = MultiMesh.TRANSFORM_3D
			ppm.use_custom_data = true
			ppm.use_colors = true
			ppm.mesh = load(str(c["props"][pid]))
			ppm.instance_count = 1
			ppm.set_instance_transform(0, mm.get_instance_transform(0))
			ppm.set_instance_custom_data(0, mm.get_instance_custom_data(0))
			ppm.set_instance_color(0, Color(0, 0, 0, 0))
			pmi.multimesh = ppm
			var pmat := ShaderMaterial.new()
			pmat.shader = mat.shader
			pmat.set_shader_parameter("anim_tex", load(str(c["anim"])))
			pmat.set_shader_parameter("albedo_tex", load("res://assets/props/props_palette.png"))
			pmi.material_override = pmat
			world.add_child(pmi)
		x += 1.6
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3((x - 1.6) * 0.5, 1.1, -(2.2 + x * 0.32))
	cam.look_at(Vector3((x - 1.6) * 0.5, 0.9, 0))
	cam.make_current()


## Poses the Skeleton3D like bake_people.gd does for (clip, frame).
func _pose(root: Node3D, clip: String, frame: int) -> void:
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ps := load(DIR + "anims.glb") as PackedScene
	var ar := ps.instantiate()
	var ap := ar.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var tsk := ar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var a := ap.get_animation(clip)
	var t := float(frame) / 30.0
	var thips := Transform3D()
	var thy := 1.0
	for b in tsk.get_bone_count():
		if _clean(tsk.get_bone_name(b)) == "Hips":
			thips = tsk.get_bone_rest(b)
			thy = tsk.get_bone_global_rest(b).origin.y
	for b in sk.get_bone_count():
		sk.set_bone_pose(b, sk.get_bone_rest(b))
	for tr in a.get_track_count():
		var bone := _clean(str(a.track_get_path(tr).get_subname(0)))
		var bi := -1
		for b in sk.get_bone_count():
			if _clean(sk.get_bone_name(b)) == bone:
				bi = b
		if bi < 0:
			continue
		if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(tr, t))
		elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D and bone == "Hips":
			var hy := sk.get_bone_global_rest(bi).origin.y
			var p := a.position_track_interpolate(tr, t)
			sk.set_bone_pose_position(bi, sk.get_bone_rest(bi).origin + (p - thips.origin) * (hy / thy))
	ar.free()


static func _clean(n: String) -> String:
	var s := n.get_slice(":", n.get_slice_count(":") - 1)
	if s.begins_with("mixamorig"):
		s = s.substr(9).lstrip("_")
	return RegEx.create_from_string("_\\d+$").sub(s, "")


func _process(_dt: float) -> bool:
	_n += 1
	if _n == 2:
		_build()
	if _n == 10:
		var img := get_root().get_texture().get_image()
		img.save_png(SHOT)
		print("SHOT ", ProjectSettings.globalize_path(SHOT))
		return true
	return false
