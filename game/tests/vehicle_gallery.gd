extends Node3D
## The traffic vehicles side by side, built the way the traffic builds them
## (TrafficSystem._make_car_full: game materials, plates from the atlas,
## lamps), on a plain ground in daylight; screenshots from around them.
##   godot --path . --windowed --resolution 1600x900 res://tests/vehicle_gallery.tscn -- --out=<dir> [--ids=damas,bus] [--far] [--lit] [--night] [--near=0.6]
## --far: the far, one-surface models instead (what is seen beyond ~70 m).
## --lit: stop lamps and the left indicators lit.
## --night: the night look, head and tail lamps on (as the traffic has them
## in the evening, night and rain).
## --near=k: the camera k times as far as usual (closer for k < 1).

var _out := ""
var _ids: Array = []
var _far := false
var _lit := false
var _night := false
var _near := 1.0
var _cam: Camera3D
var _shots: Array = [] # [position, target, name]
var _k := -1
var _wait := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--ids="):
			_ids = Array(arg.substr(6).split(","))
		elif arg == "--far":
			_far = true
		elif arg == "--lit":
			_lit = true
		elif arg == "--night":
			_night = true
		elif arg.begins_with("--near="):
			_near = float(arg.substr(7))
	if _ids.is_empty():
		for m in TrafficSystem.MODELS:
			_ids.append(m[0])
	DirAccess.make_dir_recursive_absolute(_out)
	EnvironmentSetup.create(self, 2, "night" if _night else "day")
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.32, 0.33)
	gm.roughness = 0.9
	ground.material_override = gm
	add_child(ground)
	var ts := TrafficSystem.new()
	add_child(ts)
	ts._hlod = 1.0 if _far else 500.0
	ts.lamps_on = _night
	var pj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/plates.json"))
	if pj is Dictionary:
		ts._plates = pj["plates"]
		ts._plate_cols = int(pj["cols"])
		ts._plate_rows = int(pj["rows"])
		ts._plate_tex = load("res://assets/cars/plates_atlas.png")
	var x := 0.0
	var colours := [0, 4, 5, 7, 1, 6, 2, 8]
	for n in _ids.size():
		var k := -1
		for i in TrafficSystem.MODELS.size():
			if TrafficSystem.MODELS[i][0] == _ids[n]:
				k = i
		if k < 0:
			push_error("no traffic model " + str(_ids[n]))
			continue
		var opt: Dictionary = ts._options(k)
		var ci: int = int(opt["colours"][0]) if opt.has("colours") else colours[n % colours.size()]
		var car: Dictionary = ts._make_car_full(TrafficSystem.MODELS[k], TrafficSystem.COLOURS[ci][0])
		ts._assign_plate(car)
		var spec: Dictionary = Car.MODELS[_ids[n]]
		var hw: float = spec["half_width"]
		x += hw + 4.0
		var node: Node3D = car["node"]
		# Facing -Z (forward), side by side along +X.
		node.global_transform = Transform3D(Basis(), Vector3(x, 0.0, 0.0))
		for g in ["brake", "left"]:
			for entry in car["lamps"][g]:
				# Lit, or the night's dim tail (entry[3], TrafficSystem._update_lamps).
				var m: Material = entry[2] if _lit else (entry[3] if _night else entry[1])
				(entry[0] as MeshInstance3D).set_surface_override_material(0, m)
		var h: float = spec.get("height", 1.5)
		var L: float = float(spec["front"]) + float(spec["rear"])
		var d := (maxf(L, 4.0) * 0.85 + 1.2) * _near
		var c := Vector3(x, h * 0.45, (float(spec["rear"]) - float(spec["front"])) * 0.5)
		var tag := str(_ids[n])
		_shots.append([c + Vector3(-d * 0.55, h * 0.5 + 0.6, -d * 0.75), c, tag + "_front34"])
		_shots.append([c + Vector3(d * 0.55, h * 0.5 + 0.6, d * 0.75), c, tag + "_rear34"])
		_shots.append([c + Vector3(-d * 1.0, 0.3, 0.0), c, tag + "_side"])
		_shots.append([c + Vector3(0.0, h * 0.2 + 0.3, -(float(spec["front"]) + (2.2 + h) * _near)), c, tag + "_front"])
		_shots.append([c + Vector3(0.0, h * 0.2 + 0.3, float(spec["rear"]) + (2.2 + h) * _near), c, tag + "_rear"])
		x += hw + 4.0
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_cam.current = true
	Loading.finish()
	_wait = 150 # the loading page fades, the shaders compile


func _process(_dt: float) -> void:
	_wait -= 1
	if _wait > 0:
		return
	if _k >= 0:
		get_viewport().get_texture().get_image().save_png(_out.path_join("%s.png" % _shots[_k][2]))
	_k += 1
	if _k >= _shots.size():
		print("GALLERY %d shots in %s" % [_shots.size(), _out])
		get_tree().quit()
		return
	_cam.global_position = _shots[_k][0]
	_cam.look_at(_shots[_k][1])
	_wait = 4
