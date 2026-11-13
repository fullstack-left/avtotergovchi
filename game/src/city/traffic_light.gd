class_name TrafficLight
extends StaticBody3D
## One three-aspect traffic signal on a pole: a rounded dark housing with
## round lenses under visors, on a yellow contrast board with a black rim.
## The lamp face (local +Z) looks at the traffic it controls. State is set by
## TrafficController.
##
## Built once by CourseBuilder (setup()) and saved into the baked course
## scene; on load, _ready() re-links the lamp meshes by name. A course baked
## with the older box-shaped model is upgraded in _ready().
## Pole, housing, visors, board and the three lenses are one mesh with vertex
## colours, shared by every light, drawn with traffic_light.gdshader: one
## draw call per light (it was four: the body and a lens each). Each lit
## combination of the lenses is a material of that one shader, shared too.

enum Aspect { OFF, RED, RED_YELLOW, GREEN, GREEN_BLINK, YELLOW }

const HOUSING_COLOR := Color(0.075, 0.08, 0.085)
const LAMP_COLORS := [Color(1.0, 0.12, 0.08), Color(1.0, 0.7, 0.05), Color(0.1, 1.0, 0.45)]
const POLE_H := 2.6
const HEAD_Y := POLE_H + 0.45 # centre of the housing
const LAMP_STEP := 0.3
const LENS_R := 0.1
const LEGACY_NODES := ["Pole", "Housing", "Board"]

@export var light_id := ""
@export var group := ""
var aspect: Aspect = Aspect.OFF
var _body: MeshInstance3D
var _blink_t := 0.0
var _blink_lit := true

const SHADER := preload("res://assets/shaders/traffic_light.gdshader")

static var _body_mesh: ArrayMesh
## Lit lenses (bit 0 red, 1 yellow, 2 green) -> material.
static var _mats := {}


func setup(p_id: String, p_group: String) -> void:
	light_id = p_id
	group = p_group
	name = "TrafficLight_" + p_id
	collision_layer = SignFactory.OBSTACLE_LAYER
	collision_mask = 0
	add_to_group("obstacle", true)
	_build()


func _ready() -> void:
	if get_node_or_null("Body") == null or get_node_or_null("Lamp0") != null:
		_upgrade_legacy()
	_body = get_node_or_null("Body") as MeshInstance3D
	_make_materials()
	set_aspect(aspect if aspect != Aspect.OFF else Aspect.RED)


## Swaps the box-shaped model of an older baked course for the current one
## (the collision shape stays).
func _upgrade_legacy() -> void:
	for n in LEGACY_NODES + ["Body", "Lamp0", "Lamp1", "Lamp2"]:
		var old := get_node_or_null(n)
		if old:
			remove_child(old)
			old.free()
	_build_visuals()


func _build() -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.1
	cyl.height = POLE_H + 0.9
	shape.shape = cyl
	shape.position = Vector3(0, (POLE_H + 0.9) * 0.5, 0)
	add_child(shape)
	_build_visuals()


func _build_visuals() -> void:
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _get_body_mesh()
	add_child(_body)


static func _get_body_mesh() -> ArrayMesh:
	if _body_mesh:
		return _body_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var id := Transform3D.IDENTITY
	var pole_col := Color(0.52, 0.54, 0.56)
	# Pole with a base flange and a clamp under the head.
	ProcGeo.cylinder(st, id, Vector3.ZERO, 0.13, 0.12, 0.06, 16, pole_col.darkened(0.2))
	ProcGeo.cylinder(st, id, Vector3.ZERO, 0.058, 0.05, HEAD_Y - 0.5, 14, pole_col, false)
	ProcGeo.cylinder(st, id, Vector3(0, HEAD_Y - 0.62, 0), 0.07, 0.07, 0.1, 14, pole_col.darkened(0.3))
	# Contrast board: black rim behind a yellow face, rounded corners.
	var c := Vector3(0, HEAD_Y, 0)
	ProcGeo.rounded_slab(st, id, c, 0.66, 1.26, 0.16, -0.15, -0.128, 6, Color(0.05, 0.05, 0.05))
	ProcGeo.rounded_slab(st, id, c, 0.6, 1.2, 0.13, -0.128, -0.118, 6, Color(0.96, 0.78, 0.06), false)
	# Housing: a dark rounded box, fully round at the top and bottom.
	ProcGeo.rounded_slab(st, id, c, 0.34, 0.98, 0.16, -0.118, 0.11, 8, HOUSING_COLOR)
	for i in 3:
		var lc := Vector3(0, HEAD_Y + LAMP_STEP - i * LAMP_STEP, 0.0)
		# Glossy black bezel and a visor over each lens.
		ProcGeo.ring(st, id, lc + Vector3(0, 0, 0.1115), LENS_R - 0.004, LENS_R + 0.022, 24, Color(0.02, 0.02, 0.02))
		ProcGeo.visor(st, id, lc + Vector3(0, 0, 0.11), LENS_R + 0.012, 0.008, 0.17, -0.25, PI + 0.25, 14,
				HOUSING_COLOR, Color(0.01, 0.01, 0.01))
		_add_lens(st, Vector3(0, HEAD_Y + LAMP_STEP - i * LAMP_STEP, 0.112), i + 1)
	st.index()
	_body_mesh = st.commit()
	return _body_mesh


## Slightly domed round lens, facing +z, flat back at `at`; UV.x = `lamp`
## (1 red, 2 yellow, 3 green) tells the shader which lamp it is.
static func _add_lens(st: SurfaceTool, at: Vector3, lamp: int) -> void:
	var uv := PackedVector2Array([Vector2(lamp, 0), Vector2(lamp, 0), Vector2(lamp, 0)])
	var seg := 24
	var rings := 3
	var dome := 0.025
	for j in rings:
		var r0 := LENS_R * float(j) / rings
		var r1 := LENS_R * float(j + 1) / rings
		var z0 := dome * (1.0 - pow(float(j) / rings, 2.0))
		var z1 := dome * (1.0 - pow(float(j + 1) / rings, 2.0))
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var d0 := Vector3(cos(a0), sin(a0), 0)
			var d1 := Vector3(cos(a1), sin(a1), 0)
			var n := func(d: Vector3, r: float) -> Vector3:
				return (Vector3(0, 0, 1) + d * (2.0 * dome * r / (LENS_R * LENS_R)) * 1.5).normalized()
			var p00 := at + d0 * r0 + Vector3(0, 0, z0)
			var p01 := at + d1 * r0 + Vector3(0, 0, z0)
			var p10 := at + d0 * r1 + Vector3(0, 0, z1)
			var p11 := at + d1 * r1 + Vector3(0, 0, z1)
			if j > 0:
				ProcGeo.tri(st, p00, p11, p01, n.call(d0, r0), n.call(d1, r1), n.call(d1, r0), Color.WHITE, uv)
			ProcGeo.tri(st, p00, p10, p11, n.call(d0, r0), n.call(d0, r1), n.call(d1, r1), Color.WHITE, uv)


## The lit combinations a light shows (none, red, red+yellow, yellow, green).
static func _make_materials() -> void:
	if not _mats.is_empty():
		return
	for bits in [0, 1, 3, 2, 4]:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("lit", Vector3(bits & 1, (bits >> 1) & 1, (bits >> 2) & 1))
		m.set_shader_parameter("red", LAMP_COLORS[0])
		m.set_shader_parameter("yellow", LAMP_COLORS[1])
		m.set_shader_parameter("green", LAMP_COLORS[2])
		_mats[bits] = m
	# One shader for every aspect: the body (in the scene) builds it with
	# the rest of the warm-up, so the first green needs nothing new.
	ShaderWarmup.register(_mats[0])


func set_aspect(a: Aspect) -> void:
	aspect = a
	_blink_t = 0.0
	_blink_lit = true
	_refresh(true)
	# Only a blinking green has anything to do per frame (36 lights in the
	# town each ran _process every frame for nothing).
	set_process(a == Aspect.GREEN_BLINK)


func _refresh(blink_on: bool) -> void:
	if _body == null or _mats.is_empty():
		return
	var red := aspect == Aspect.RED or aspect == Aspect.RED_YELLOW
	var yellow := aspect == Aspect.YELLOW or aspect == Aspect.RED_YELLOW
	var green := aspect == Aspect.GREEN or (aspect == Aspect.GREEN_BLINK and blink_on)
	_body.material_override = _mats[int(red) | (int(yellow) << 1) | (int(green) << 2)]


func _process(delta: float) -> void:
	if aspect != Aspect.GREEN_BLINK:
		set_process(false)
		return
	_blink_t += delta
	var lit := fmod(_blink_t, 1.0) < 0.5
	if lit != _blink_lit:
		_blink_lit = lit
		_refresh(lit)


## True when a driver may enter the junction (green or blinking green).
func is_go() -> bool:
	return aspect == Aspect.GREEN or aspect == Aspect.GREEN_BLINK


func is_stop() -> bool:
	return aspect == Aspect.RED or aspect == Aspect.RED_YELLOW or aspect == Aspect.YELLOW
