class_name PoliceLights
extends Node3D
## The patrol car's roof bar (red and blue beacons) and its siren. The bar
## is one mesh (body + both lenses); flashing swaps two shared materials per
## lens, no lights: phones pay per light, and by day a real light would not
## show anyway. At night the flash also tints a small glow quad under it.
##
##   lights.beacon = true    # flashing
##   lights.siren = true     # sound (only with the beacon on)

const FLASH_HZ := 2.6
const BAR_W := 1.12
const BAR_D := 0.26
const BAR_H := 0.12

var beacon := false:
	set(v):
		beacon = v
		if not v:
			siren = false
		_apply(true)
var siren := false:
	set(v):
		siren = v and beacon
		_update_sound()

var _red: MeshInstance3D
var _blue: MeshInstance3D
var _red_on: StandardMaterial3D
var _red_off: StandardMaterial3D
var _blue_on: StandardMaterial3D
var _blue_off: StandardMaterial3D
var _t := 0.0
var _player: AudioStreamPlayer3D
var _last_phase := -1


## Builds the bar on the roof of `car` (roof height from Car.body_height).
func mount(car: Car) -> void:
	name = "PoliceLights"
	position = Vector3(0.0, car.body_height - 0.02, 0.12)
	var body := MeshInstance3D.new()
	body.name = "Bar"
	var bm := BoxMesh.new()
	bm.size = Vector3(BAR_W, BAR_H * 0.55, BAR_D)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)
	dark.roughness = 0.4
	bm.material = dark
	body.mesh = bm
	body.position.y = BAR_H * 0.27
	add_child(body)
	_red_on = _lamp(Color(1.0, 0.06, 0.04), true)
	_red_off = _lamp(Color(0.5, 0.04, 0.03), false)
	_blue_on = _lamp(Color(0.1, 0.3, 1.0), true)
	_blue_off = _lamp(Color(0.06, 0.12, 0.45), false)
	_red = _lens(-1.0)
	_blue = _lens(1.0)
	for m in [_red_on, _red_off, _blue_on, _blue_off]:
		ShaderWarmup.register(m)
	_player = AudioStreamPlayer3D.new()
	_player.stream = AudioSynth.siren("wail")
	_player.unit_size = 18.0
	_player.max_db = 2.0
	_player.bus = "Master"
	add_child(_player)
	_apply(true)


func _lamp(col: Color, lit: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.12
	m.metallic_specular = 0.8
	if lit:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 7.0
	return m


func _lens(side: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(BAR_W * 0.46, BAR_H, BAR_D * 0.92)
	mi.mesh = bm
	mi.position = Vector3(side * BAR_W * 0.25, BAR_H * 0.7, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	if not beacon:
		return
	_t += delta
	_apply(false)


## Double flashes: red twice, blue twice.
func _apply(force: bool) -> void:
	if _red == null:
		return
	var phase := -1
	if beacon:
		var k := int(_t * FLASH_HZ * 4.0) % 8
		phase = [0, 4, 0, 4, 1, 4, 1, 4][k]
	if phase == _last_phase and not force:
		return
	_last_phase = phase
	_red.material_override = _red_on if phase == 0 else _red_off
	_blue.material_override = _blue_on if phase == 1 else _blue_off


func _update_sound() -> void:
	if _player == null:
		return
	var v := float(Settings.get_value("vol_master")) * float(Settings.get_value("vol_effects"))
	_player.volume_db = linear_to_db(maxf(0.001, v * 0.6))
	if siren and not _player.playing:
		_player.play()
	elif not siren and _player.playing:
		_player.stop()


# ------------------------------------------------------------------ livery
## Where the band and the lettering go on each model (model space, m):
## [band y0, band y1, text y0, text y1, text z0, text z1].
const LIVERY := {
	"nexia2": [0.55, 0.68, 0.72, 0.86, -0.9, 0.7],
	"cobalt_at": [0.6, 0.74, 0.79, 0.95, -0.95, 0.75],
	"gentra": [0.6, 0.74, 0.78, 0.93, -0.95, 0.75],
	"onix": [0.6, 0.74, 0.79, 0.95, -0.95, 0.75],
	"onix_at": [0.6, 0.74, 0.79, 0.95, -0.95, 0.75],
	"gazelle": [0.9, 1.08, 1.18, 1.5, -1.3, 1.6],
}


## The service's colours on a car: white paint, the blue band and the
## lettering (police_livery.gdshader over the paint), the blue plates.
static func apply_livery(car: Car) -> void:
	if car._paint == null:
		return
	car._paint.albedo_color = Car.WHITE_PAINT
	var spec := Car.spec_for(car.preset)
	var p: Array = LIVERY.get(car.preset, LIVERY["cobalt_at"])
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/police_livery.gdshader")
	m.set_shader_parameter("text_tex", load("res://assets/cars/livery_text.png"))
	m.set_shader_parameter("band_y0", p[0])
	m.set_shader_parameter("band_y1", p[1])
	m.set_shader_parameter("text_y0", p[2])
	m.set_shader_parameter("text_y1", p[3])
	m.set_shader_parameter("text_z0", p[4])
	m.set_shader_parameter("text_z1", p[5])
	m.set_shader_parameter("body_front", -float(spec.get("front", 2.2)))
	m.set_shader_parameter("body_rear", float(spec.get("rear", 2.25)))
	ShaderWarmup.register(m)
	car._paint.next_pass = m
	var plate := StandardMaterial3D.new()
	plate.albedo_texture = load("res://assets/cars/plate_police.png")
	plate.roughness = 0.42
	plate.metallic_specular = 0.6
	# The plates are quads with the sample plate's texture (Car.add_plates;
	# the second one gets an automatic name).
	for mi in car.model.find_children("*", "MeshInstance3D", true, false):
		var q := (mi as MeshInstance3D).mesh as QuadMesh
		if q == null or not (q.material is StandardMaterial3D):
			continue
		if (q.material as StandardMaterial3D).albedo_texture != Car.PLATE_TEX:
			continue
		q = q.duplicate()
		q.material = plate
		(mi as MeshInstance3D).mesh = q
