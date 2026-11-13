class_name PeopleKit
## The real people (assets/people, baked by tests/bake_people.gd): their
## meshes, materials and clips. Every body is drawn by person_skin.gdshader
## from a MultiMesh (a crowd of one body, or one PersonActor), with the clip
## data per instance - see the shader for the packing.

const BAKED := "res://assets/people/baked/people.json"
const SHADER := preload("res://assets/shaders/person_skin.gdshader")
const TINTS := 8 # 0 = as the texture is, 1..7 = the shader's palettes (half-float packing)

static var _data := {}
static var _loaded := false
static var _meshes := {}
static var _mats := {}
static var _prop_mats := {}
## What is held in the hand while a clip plays (assets/props; the tablet is
## the inspector's).
const PROP_OF := {"signal": "baton", "phone": "phone", "give": "papers", "talk_alt": "tablet"}


static func available() -> bool:
	_load()
	return not (_data.get("chars", {}) as Dictionary).is_empty()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(BAKED) and not FileAccess.file_exists(BAKED):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BAKED))
	if d is Dictionary:
		_data = d


static func ids() -> Array:
	_load()
	return (_data.get("chars", {}) as Dictionary).keys()


## The bodies of a kind ("man", "woman", "elder", "young", "inspector");
## "man" also takes the young men.
static func ids_of(kind: String) -> Array:
	var out: Array = []
	for id in ids():
		var k := str(_data["chars"][id]["kind"])
		if k == kind or (kind == "man" and k == "young"):
			out.append(id)
	if out.is_empty() and kind != "man":
		return ids_of("man")
	return out


static func pick(kind: String, rng: RandomNumberGenerator) -> String:
	var list := ids_of(kind)
	return str(list[rng.randi() % list.size()]) if not list.is_empty() else ""


static func kind_of(id: String) -> String:
	_load()
	return str(_data.get("chars", {}).get(id, {}).get("kind", "man"))


static func height(id: String) -> float:
	_load()
	return float(_data.get("chars", {}).get(id, {}).get("height", 1.75))


static func mesh(id: String, lod := 0) -> Mesh:
	var key := "%s_%d" % [id, lod]
	if not _meshes.has(key):
		_load()
		var c: Dictionary = _data["chars"][id]
		_meshes[key] = load(str(c["lod1" if lod > 0 else "lod0"]))
	return _meshes[key]


## The shared material of a body; variant "vest" = the inspector's
## reflective vest (when that body has the texture).
static func material(id: String, variant := "") -> ShaderMaterial:
	var key := id + "|" + variant
	if _mats.has(key):
		return _mats[key]
	_load()
	var c: Dictionary = _data["chars"][id]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("anim_tex", load(str(c["anim"])))
	var albedo := str(c["albedo"])
	if variant == "vest" and str(c.get("vest", "")) != "":
		albedo = str(c["vest"])
	if albedo != "":
		m.set_shader_parameter("albedo_tex", load(albedo))
	if variant == "far":
		m.set_shader_parameter("max_bones", 2) # far away two bones are plenty
	var mask := str(c.get("mask", ""))
	if mask != "" and ResourceLoader.exists(mask):
		m.set_shader_parameter("mask_tex", load(mask))
		m.set_shader_parameter("use_mask", true)
	_mats[key] = m
	ShaderWarmup.register(m)
	return m


static func has_clip(name: String) -> bool:
	_load()
	return (_data.get("clips", {}) as Dictionary).has(name)


## {row, frames, loop, fps, speed}
static func clip(name: String) -> Dictionary:
	_load()
	var clips: Dictionary = _data.get("clips", {})
	if clips.has(name):
		return clips[name]
	return clips.get("idle", {"row": 0, "frames": 1, "loop": true, "fps": 30.0, "speed": 0.0})


## The natural speed (m/s) of a locomotion clip at body height 1.75 m.
static func clip_speed(name: String) -> float:
	return float(clip(name).get("speed", 0.0))


## INSTANCE_CUSTOM for clip `name` at `frame` (rate 0: the script plays it;
## rate > 0: the shader plays it on its own at `rate` x real time).
static func custom_a(name: String, frame: float, tint: int, rate := 0.0) -> Color:
	var c := clip(name)
	var packed := float(int(c["frames"]) + 256 * clampi(tint, 0, TINTS - 1))
	return Color(float(c["row"]), packed if bool(c["loop"]) else -packed, frame, rate * float(c["fps"]))


## The instance colour: clip `name` at `frame` faded in by `weight`.
static func custom_b(name: String, frame: float, weight: float) -> Color:
	if weight <= 0.001:
		return Color(0, 0, 0, 0)
	var c := clip(name)
	var frames := float(int(c["frames"]))
	return Color(float(c["row"]), frames if bool(c["loop"]) else -frames, frame, weight)


## A MultiMesh for `count` people of one body (custom data and colours on).
static func multimesh(id: String, count: int, lod := 0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = mesh(id, lod)
	mm.instance_count = count
	return mm


static func random_tint(rng: RandomNumberGenerator) -> int:
	return 1 + rng.randi() % (TINTS - 1)


## The prop body `id` holds while playing `clip` ("" = none).
static func prop_for(id: String, clip: String) -> String:
	var pid: String = PROP_OF.get(clip, "")
	if pid == "" or (pid == "tablet" and kind_of(id) != "inspector"):
		return ""
	_load()
	return pid if (_data["chars"][id].get("props", {}) as Dictionary).has(pid) else ""


static func prop_mesh(id: String, pid: String) -> Mesh:
	var key := id + "|prop|" + pid
	if not _meshes.has(key):
		_load()
		_meshes[key] = load(str(_data["chars"][id]["props"][pid]))
	return _meshes[key]


## The props' material for body `id`: its animation, the props' palette.
static func prop_material(id: String) -> ShaderMaterial:
	if _prop_mats.has(id):
		return _prop_mats[id]
	_load()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("anim_tex", load(str(_data["chars"][id]["anim"])))
	m.set_shader_parameter("albedo_tex", load("res://assets/props/props_palette.png"))
	m.set_shader_parameter("roughness", 0.55)
	_prop_mats[id] = m
	ShaderWarmup.register(m)
	return m


## Loads every body, prop and material now (while the game loads), so the
## first stop or the first walker does not load or compile mid-game.
static func warm() -> void:
	for id in ids():
		mesh(id, 0)
		mesh(id, 1)
		material(id)
		material(id, "far")
		if kind_of(id) == "inspector":
			material(id, "vest")
		prop_material(id)
		for pid in (_data["chars"][id].get("props", {}) as Dictionary):
			prop_mesh(id, pid)
