class_name PlayerWalker
extends CharacterBody3D
## The inspector on foot (out of the patrol car): walks and runs where the
## camera looks (keys W A S D / arrows, Shift to run; on a touch screen the
## stick), turns the camera with the mouse's right button or a drag.
## The body is PeopleKit's inspector (in the reflective vest); its clips
## follow the real speed: idle, walk, run (cross-faded, in step).

const WALK := 1.6
const RUN := 4.2
const ACCEL := 9.0
const GRAVITY := 9.8
const CAM_DIST := 3.6
const CAM_HEIGHT := 1.75

var stick := Vector2.ZERO # the touch stick (-1..1), set by the HUD
var run_held := false
var camera: Camera3D
var _mat: ShaderMaterial # the old PersonKit body (no baked people)
var _body: Node3D
var _actor: PersonActor
var _yaw := 0.0 # camera yaw (rad)
var _pitch := -0.22
var _drag := false
var _anim := PersonKit.IDLE


func _init() -> void:
	name = "Walker"
	collision_layer = 0
	collision_mask = 1 | 4 # the ground, buildings, walls and cars
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.75
	shape.shape = cap
	shape.position = Vector3(0, 0.875, 0)
	add_child(shape)
	var ins := PeopleKit.ids_of("inspector") if PeopleKit.available() else []
	if not ins.is_empty() and PeopleKit.kind_of(str(ins[0])) == "inspector":
		_actor = PersonActor.create(str(ins[0]), "vest")
		_actor.name = "Body"
		_body = _actor
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = PersonKit.mesh("inspector")
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		_mat = PersonKit.single(PersonKit.look(rng, "inspector"), PersonKit.IDLE)
		mi.material_override = _mat
		_body = mi
	add_child(_body)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 1500.0
	camera.top_level = true


func _ready() -> void:
	add_child(camera)


## Out of the car at `xf` (beside the driver's door), looking `yaw`.
func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	_body.rotation.y = yaw
	_yaw = yaw
	velocity = Vector3.ZERO
	_update_camera(1.0)


func activate(on: bool) -> void:
	visible = on
	set_physics_process(on)
	set_process_unhandled_input(on)
	(get_child(0) as CollisionShape3D).disabled = not on
	if on:
		camera.make_current()


## Stops and turns to someone at `p` to talk (the stop panel is open).
func talk_to(p: Vector3) -> void:
	var to := p - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		_body.rotation.y = atan2(-to.x, -to.z)
	velocity = Vector3.ZERO
	if _actor:
		_actor.play("talk_alt", 0.3)


func facing() -> Vector3:
	return -_body.global_transform.basis.z


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_RIGHT:
		_drag = mb.pressed
	var mm := event as InputEventMouseMotion
	if mm and _drag:
		look(mm.relative)


## Turns the camera by a drag of `d` pixels (the HUD's look pad too).
func look(d: Vector2) -> void:
	_yaw -= d.x * 0.006
	_pitch = clampf(_pitch - d.y * 0.004, -0.9, 0.35)


func _physics_process(dt: float) -> void:
	var input := stick
	if input.length() < 0.05:
		input = Vector2(
				Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
				Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up"))
		if Input.is_key_pressed(KEY_D):
			input.x += 1.0
		if Input.is_key_pressed(KEY_A):
			input.x -= 1.0
		if Input.is_key_pressed(KEY_S):
			input.y += 1.0
		if Input.is_key_pressed(KEY_W):
			input.y -= 1.0
	input = input.limit_length(1.0)
	var running := run_held or Input.is_key_pressed(KEY_SHIFT) or stick.length() > 0.92
	# Camera-relative: up on the stick walks where the camera looks.
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var want := (right * input.x - fwd * input.y) * (RUN if running else WALK)
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(want, ACCEL * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * dt
	move_and_slide()
	var speed := hv.length()
	if speed > 0.2:
		var target := atan2(-hv.x, -hv.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target, minf(dt * 10.0, 1.0))
	if _actor:
		_animate(speed)
	else:
		var anim := PersonKit.IDLE
		if speed > 3.0:
			anim = PersonKit.RUN
		elif speed > 0.3:
			anim = PersonKit.WALK
		if anim != _anim:
			_anim = anim
			PersonKit.set_anim(_mat, anim)
	_update_camera(dt)


## The clip at the speed the body really moves (no sliding feet): walk up
## to ~2.7 m/s, run above; a little hysteresis so it does not flicker.
func _animate(speed: float) -> void:
	var clip := _actor.clip
	if speed < 0.2:
		clip = "idle"
	elif clip == "run":
		clip = "run" if speed > 2.4 else "walk"
	else:
		clip = "run" if speed > 2.9 else "walk"
	var rate := 1.0
	if clip != "idle":
		var nat := maxf(PeopleKit.clip_speed(clip), 0.3)
		rate = clampf(speed / nat, 0.5, 1.6)
	var loco := clip != "idle" and _actor.clip != "idle"
	_actor.play(clip, 0.2 if loco else 0.28, rate, "idle", loco)


func _update_camera(dt: float) -> void:
	var target := global_position + Vector3(0, 1.45, 0)
	var back := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	var want := target + back * CAM_DIST + Vector3(0, CAM_HEIGHT - 1.45, 0) * 0.3
	# Keep the camera out of the walls.
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(target, want, 1 | 4, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			want = (hit["position"] as Vector3) + ((target - want).normalized() * 0.25)
	camera.global_position = camera.global_position.lerp(want, minf(dt * 12.0, 1.0)) if dt < 1.0 else want
	camera.look_at(target, Vector3.UP)
