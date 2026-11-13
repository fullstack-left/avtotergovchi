class_name PersonActor
extends MultiMeshInstance3D
## One person close to the camera (the player on foot, a stopped driver):
## a one-instance MultiMesh of a PeopleKit body that plays its clips with a
## cross-fade. Faces -Z like every person in the game.

signal finished(clip: String) ## a one-shot clip reached its end

var id := ""
var clip := ""
var rate := 1.0 ## playback speed (1 = as authored)
var tint := 0
var _frame := 0.0
var _prev := ""
var _prev_frame := 0.0
var _prev_rate := 1.0
var _fade := 0.0 ## 1 -> 0: how much of the previous clip still shows
var _fade_speed := 4.0
var _done := false
var _then := "" ## the clip to go on with after a one-shot
var _prop: MultiMeshInstance3D ## what the hand holds (baton, phone...)
var _prop_id := ""


static func create(p_id: String, variant := "", p_tint := 0) -> PersonActor:
	var a := PersonActor.new()
	a.id = p_id
	a.tint = p_tint
	a.multimesh = PeopleKit.multimesh(p_id, 1, 0)
	a.material_override = PeopleKit.material(p_id, variant)
	a.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	a.multimesh.set_instance_transform(0, Transform3D())
	a.play("idle", 0.0)
	return a


## Plays `name` (looping or not, as the clip is), fading from the current
## clip in `fade` s. A one-shot goes on with `then` (default idle) at its end.
## `sync`: start at the same point of the cycle as the clip now (walk <-> run,
## both start at the left heel strike).
func play(name: String, fade := 0.25, p_rate := 1.0, then := "idle", sync := false) -> void:
	if not PeopleKit.has_clip(name):
		name = "idle"
	_then = then
	if name == clip and not _done:
		rate = p_rate
		return
	if clip != "" and fade > 0.0:
		_prev = clip
		_prev_frame = _frame
		_prev_rate = rate
		_fade = 1.0
		_fade_speed = 1.0 / fade
	else:
		_fade = 0.0
	var phase := 0.0
	if sync and clip != "":
		phase = _frame / maxf(float(PeopleKit.clip(clip)["frames"]), 1.0)
	rate = p_rate
	clip = name
	_frame = phase * float(PeopleKit.clip(name)["frames"])
	_done = false
	_push()


func is_playing_once() -> bool:
	return not bool(PeopleKit.clip(clip)["loop"]) and not _done


func _process(dt: float) -> void:
	if clip == "":
		return
	var c := PeopleKit.clip(clip)
	var frames := float(c["frames"])
	_frame += dt * float(c["fps"]) * rate
	if bool(c["loop"]):
		_frame = fposmod(_frame, frames)
	elif _frame >= frames - 1.0 and not _done:
		_frame = frames - 1.0
		_done = true
		var was := clip
		finished.emit(was)
		if _then != "" and clip == was:
			play(_then, 0.3)
	if _fade > 0.0:
		var pc := PeopleKit.clip(_prev)
		_prev_frame += dt * float(pc["fps"]) * _prev_rate
		if bool(pc["loop"]):
			_prev_frame = fposmod(_prev_frame, float(pc["frames"]))
		else:
			_prev_frame = minf(_prev_frame, float(pc["frames"]) - 1.0)
		_fade = maxf(_fade - dt * _fade_speed, 0.0)
	_push()


func _push() -> void:
	var mm := multimesh
	var ca := PeopleKit.custom_a(clip, _frame, tint)
	# Clip B is the one fading out: its weight is what is left of it.
	var cb := PeopleKit.custom_b(_prev, _prev_frame, _fade) if _fade > 0.0 else Color(0, 0, 0, 0)
	mm.set_instance_custom_data(0, ca)
	mm.set_instance_color(0, cb)
	# The prop of this clip, moved by the same hand.
	var pid := PeopleKit.prop_for(id, clip) if id != "" else ""
	if pid != _prop_id:
		_prop_id = pid
		if _prop == null and pid != "":
			_prop = MultiMeshInstance3D.new()
			_prop.name = "Prop"
			_prop.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_prop.material_override = PeopleKit.prop_material(id)
			add_child(_prop)
		if pid != "":
			var pm := MultiMesh.new()
			pm.transform_format = MultiMesh.TRANSFORM_3D
			pm.use_custom_data = true
			pm.use_colors = true
			pm.mesh = PeopleKit.prop_mesh(id, pid)
			pm.instance_count = 1
			pm.set_instance_transform(0, Transform3D())
			_prop.multimesh = pm
		if _prop:
			_prop.visible = pid != ""
	if _prop and _prop.visible:
		_prop.multimesh.set_instance_custom_data(0, ca)
		_prop.multimesh.set_instance_color(0, cb)
