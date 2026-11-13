extends Node3D
## The patrol: builds Navkent, puts the patrol car on the street, wires the
## controls, camera, HUD and the town's traffic, and keeps the shift's
## discipline (the player's own driving is watched too).

const FPS_FLOOR := 22.0
const FPS_SETTLE := 1.5
const FPS_WINDOW := 6.0

var net: RoadNetwork
var city: CityBuilder
var car: Car
var lights: PoliceLights
var rig: CameraRig
var controls: DriverControls
var hud: PatrolHud
var traffic: TrafficSystem
var pause_menu: PauseMenu
var mirrors: MirrorViews
var conduct: ConductMonitor
var peds: PedestrianSystem
var director: PatrolDirector
var quality := 1
var _crank_t := -1.0
const CRANK_MAX_S := 2.5
var _fps_t := 0.0
var _fps_deltas: PackedFloat32Array = []
var _fps_time := 0.0


func _ready() -> void:
	# The vehicle models load on worker threads while the town is made.
	ModelPreload.start(Session.car_id())
	quality = int(Settings.get_value("quality"))
	_apply_graphics()
	Settings.changed.connect(func(_k: String) -> void: _apply_graphics())
	Loading.stage("environment")
	var sun := EnvironmentSetup.create(self, quality, EnvironmentSetup.weather())
	Loading.stage("city")
	net = RoadNetwork.load_file(Session.city_path())
	if net == null:
		return
	city = CityBuilder.new()
	city.build(net, quality, bool(Settings.get_value("lite_scenery")))
	add_child(city)
	_town_fog(CityBuilder.draw_range(quality, Settings.is_mobile()))

	Loading.stage("car")
	if not ClassDB.class_exists("AvtoVehicle"):
		push_error("native module not loaded: AvtoVehicle missing")
		return
	car = Car.new()
	car.name = "Car"
	add_child(car)
	car.configure(Session.car_id())
	lights = PoliceLights.new()
	car.add_child(lights)
	lights.mount(car)
	PoliceLights.apply_livery(car)
	Settings.changed.connect(func(k: String) -> void:
		if k == "paint" and car:
			PoliceLights.apply_livery(car))
	_spawn_car()

	controls = DriverControls.new()
	controls.name = "Controls"
	add_child(controls)
	controls.steering_lock = car.get_steering_lock()
	controls.automatic = car.is_automatic()
	_connect_controls()

	rig = CameraRig.new(car)
	rig.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(rig)
	var cam_mode := {"cockpit": CameraRig.Mode.COCKPIT, "chase": CameraRig.Mode.CHASE, "top": CameraRig.Mode.TOP}
	rig.set_mode(cam_mode.get(str(Settings.get_value("camera")), CameraRig.Mode.CHASE))

	var weather := Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(EnvironmentSetup.weather(), city.lamp_heads, car, quality)

	Loading.stage("traffic")
	traffic = TrafficSystem.new()
	add_child(traffic)
	traffic.setup(net, city.signals, car, rig.camera, quality)
	traffic.radars = city.radars
	peds = PedestrianSystem.new()
	add_child(peds)
	peds.setup(city, traffic, rig.camera, car, quality)
	ModelPreload.finish()

	Loading.stage("hud")
	hud = PatrolHud.new()
	add_child(hud)
	hud.setup(car, controls, net, lights, traffic)
	hud.pause_requested.connect(_pause)
	hud.camera_requested.connect(_cycle_camera)
	hud.look_drag.connect(func(d: Vector2, w: float) -> void: rig.drag(d, w))
	hud.look_end.connect(func() -> void: rig.drag_end())
	hud.look_zoom.connect(func(f: float) -> void: rig.zoom_by(f))
	hud.beacon_pressed.connect(toggle_beacon)
	hud.siren_pressed.connect(toggle_siren)
	# Recording a violation (Qayd) arrives with the violations (stage B1).
	hud.b_record.visible = false
	if "--no-hud" in OS.get_cmdline_user_args():
		hud.visible = false

	conduct = ConductMonitor.new()
	add_child(conduct)
	conduct.setup(net, city.signals, car, lights)
	conduct.street_changed.connect(hud.set_street)
	conduct.discipline_changed.connect(hud.set_discipline)
	conduct.offence.connect(func(_kind: String, text: String, _pts: int) -> void: hud.toast(text, UITheme.STOP))

	Loading.stage("mirrors")
	mirrors = MirrorViews.new()
	add_child(mirrors)
	mirrors.setup(car, hud.root, quality, sun, rig.camera)
	mirrors.hide_exterior_in_cockpit(rig)

	director = PatrolDirector.new()
	add_child(director)
	director.setup(self)

	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resume.connect(_resume)
	pause_menu.restart.connect(func() -> void: Session.restart_drive())
	pause_menu.quit_to_menu.connect(func() -> void: Session.back_to_menu())
	pause_menu.edit_layout.connect(func() -> void: _resume())
	pause_menu.shift_running = Session.mode == Session.Mode.PATROL
	pause_menu.end_shift.connect(func() -> void:
		_resume()
		director.end_shift("player"))
	_debug_options()
	Loading.stage("first frame")
	car.lamp_prewarm = true
	Loading.finish(func() -> void: car.lamp_prewarm = false)


## On the spawn point of the town file, engine running, in D (or first gear).
func _spawn_car() -> void:
	var p := net.spawn_pos
	var d := net.spawn_dir
	var at := Session.start_at
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--at="):
			at = arg.substr(5)
	if net.region_length() > 0.0:
		match at:
			"post":
				# In the post's bay, facing in to town (the inbound side).
				var s := 640.0
				var dd := net.region_dir(s)
				p = net.region_point(s) - Vector2(-dd.y, dd.x) * (RuralBuilder.EDGE + 2.2)
				d = -dd
			"tolzor":
				var s := net.region_length() - 900.0
				var dd := net.region_dir(s)
				p = net.region_point(s) - Vector2(-dd.y, dd.x) * 5.4
				d = -dd
			_:
				if at.begins_with("km"):
					# --at=km5.2 : on the outbound right lane at that chainage.
					var s := float(at.substr(2)) * 1000.0
					var dd := net.region_dir(s)
					p = net.region_point(s) + Vector2(-dd.y, dd.x) * 5.4
					d = dd
	var xf := Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), Vector3(p.x, 0.35, p.y))
	car.teleport(xf, true)
	car.ignition = true
	car.seatbelt = true
	# Parked at the post: on the handbrake until the player drives off.
	car.handbrake = 1.0 if at == "post" else 0.0
	if car.is_automatic():
		car.request_gear(AvtoGear.DRIVE)
	elif car.auto_clutch:
		car.request_gear(1)


## Command-line helpers for checks (after "--"):
##   --camera=<cockpit|chase|top|high>   --beacon   --open-pause
##   --drive-ahead=<s>   hold the throttle gently for s seconds (pictures in motion)
func _debug_options() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--camera="):
			var m := {"cockpit": CameraRig.Mode.COCKPIT, "chase": CameraRig.Mode.CHASE, "top": CameraRig.Mode.TOP}
			if arg.substr(9) == "high":
				_high_view()
			else:
				rig.set_mode(m.get(arg.substr(9), CameraRig.Mode.CHASE))
		elif arg == "--beacon":
			lights.beacon = true
		elif arg == "--open-pause":
			_pause.call_deferred()
		elif arg.begins_with("--drive-ahead="):
			_drive_ahead = float(arg.substr(14))
		elif arg.begins_with("--view="):
			# --view=x,y,z,tx,tz : a fixed camera (scenery pictures).
			var v := arg.substr(7).split(",")
			if v.size() >= 5:
				rig.set_process(false)
				rig.camera.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
				rig.camera.look_at(Vector3(float(v[3]), 0.0, float(v[4])))
				rig.camera.fov = 60.0
	# Physics checks (--physics-log, --test-collide=, --test-drive, --fps-cap=).
	# Guarded: a debug script that fails to load must never take the game down.
	var probe_script := load("res://src/debug/physics_probe.gd") as GDScript
	if probe_script != null and probe_script.can_instantiate():
		var probe: Node = probe_script.new()
		if probe.call("setup", self):
			add_child(probe)
		else:
			probe.free()


var _drive_ahead := 0.0


## A fixed bird's-eye camera over the town (layout checks).
func _high_view() -> void:
	rig.set_process(false)
	var c := net.bounds.get_center()
	rig.camera.global_position = Vector3(c.x - 150.0, 520.0, c.y + 620.0)
	rig.camera.look_at(Vector3(c.x, 0.0, c.y))
	rig.camera.far = 3000.0
	_no_fog()


## Depth fog that is complete where the town stops being drawn: the far
## blocks fade into the haze instead of popping in and out.
func _town_fog(range_end: float) -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null:
		return
	var env := we.environment
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = range_end * 0.35
	env.fog_depth_end = range_end * 0.97
	env.fog_depth_curve = 1.6
	env.fog_density = 1.0
	env.fog_sky_affect = 0.35


func _no_fog() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		we.environment.fog_enabled = false


func _apply_graphics() -> void:
	quality = int(Settings.get_value("quality"))
	EnvironmentSetup.apply_viewport(get_viewport(), quality)
	if not DebugShots.perf:
		Engine.max_fps = Settings.frame_limit()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = EnvironmentSetup.sun_shadows_at(quality, EnvironmentSetup.weather())


func _connect_controls() -> void:
	Settings.changed.connect(func(key: String) -> void:
		if key == "auto_clutch" and car:
			car.auto_clutch = bool(Settings.get_value("auto_clutch"))
		if key in ["auto_clutch", "left_handed", "steering_mode", "screen_controls"] and hud:
			hud.relayout())
	controls.indicator_pressed.connect(func(dir: int) -> void: car.toggle_indicator(dir))
	controls.hazard_pressed.connect(func() -> void: car.set_hazard(not car.hazard))
	controls.seatbelt_pressed.connect(func() -> void: car.seatbelt = not car.seatbelt)
	controls.headlights_pressed.connect(func() -> void: car.headlights = not car.headlights)
	controls.handbrake_pressed.connect(func() -> void: car.handbrake = 0.0 if car.handbrake > 0.5 else 1.0)
	controls.camera_pressed.connect(_cycle_camera)
	controls.pause_pressed.connect(_pause)
	controls.ignition_pressed.connect(_on_key_tap)
	controls.starter_changed.connect(_on_starter)
	controls.gear_requested.connect(func(g: int) -> void: car.request_gear(g))
	controls.gear_step.connect(func(d: int) -> void:
		var cur := car.get_selector() if car.is_automatic() else car.get_gear()
		var delta := -d if car.is_automatic() else d
		car.request_gear(AvtoGear.step(cur, delta, car.is_automatic(), car.get_forward_gear_count())))


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_F:
			toggle_beacon()
		KEY_Z:
			toggle_siren()


func toggle_beacon() -> void:
	lights.beacon = not lights.beacon
	if lights.beacon and hud:
		hud.toast(Loc.t("hud.beacon_on"), UITheme.INFO)


func toggle_siren() -> void:
	if not lights.beacon:
		lights.beacon = true
	lights.siren = not lights.siren


func _cycle_camera() -> void:
	rig.cycle()
	Settings.set_value("camera", ["cockpit", "chase", "top"][rig.mode])


func _on_key_tap() -> void:
	if car.is_engine_running():
		car.ignition = false
		car.starter = false
		_crank_t = -1.0
		return
	_on_starter(true)
	if car.starter:
		_crank_t = 0.0


func _on_starter(held: bool) -> void:
	if not held:
		car.starter = false
		return
	if car.is_engine_running():
		return
	car.ignition = true
	car.starter = true


func _process(delta: float) -> void:
	_watch_frame_rate(delta)


func _watch_frame_rate(delta: float) -> void:
	if Loading.is_covering() or get_tree().paused or bool(Settings.get_value("quality_user")):
		return
	if int(Settings.get_value("quality")) <= 0 and Settings.render_scale() <= 0.6:
		set_process(false)
		return
	_fps_t += delta
	if _fps_t < FPS_SETTLE:
		return
	_fps_deltas.append(delta)
	_fps_time += delta
	if _fps_time < FPS_WINDOW:
		return
	_fps_deltas.sort()
	var fps := 1.0 / maxf(_fps_deltas[_fps_deltas.size() >> 1], 0.001)
	_fps_deltas.clear()
	_fps_time = 0.0
	_fps_t = 0.0
	if fps >= FPS_FLOOR:
		set_process(false)
		return
	var q := int(Settings.get_value("quality"))
	print("frame rate %.1f fps at quality %d: stepping down" % [fps, q])
	if q > 0:
		Settings.set_value("quality", q - 1)
	elif Settings.is_mobile() and Settings.render_scale() > 0.6:
		Settings.set_value("render_scale", 0.6)
	else:
		set_process(false)
		return
	if hud:
		hud.show_center(Loc.t("hud.quality_lowered"), UITheme.INFO, 3.0)


func _physics_process(delta: float) -> void:
	if car == null or controls == null:
		return
	if _crank_t >= 0.0:
		_crank_t += delta
		if car.is_engine_running() or _crank_t > CRANK_MAX_S:
			car.starter = false
			_crank_t = -1.0
	controls.car_speed = car.get_forward_speed()
	if director and director.on_foot:
		# Out of the car: it stands on the handbrake, the keys walk.
		car.throttle = 0.0
		car.brake = 0.3
		car.steering_wheel = 0.0
		return
	if _drive_ahead > 0.0:
		_drive_ahead -= delta
		car.throttle = 0.35
		car.brake = 0.0
		car.steering_wheel = 0.0
		return
	car.throttle = controls.throttle
	car.brake = controls.brake
	car.clutch = controls.clutch
	car.steering_wheel = controls.steer_deg


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if pause_menu == null:
				return
			if pause_menu.visible:
				if not pause_menu.back():
					_resume()
			else:
				_pause()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if controls:
				controls.release_touch()
			if hud:
				hud.release_touch()
			# (Not in a --perf run: a desktop window losing focus would pause it.)
			if pause_menu and Settings.is_mobile() and not DebugShots.perf and DebugShots.shot_dir == "":
				_pause()


func _pause() -> void:
	if pause_menu == null or (director and director.shift_over):
		return # (the end-of-shift report has its own buttons)
	get_tree().paused = true
	# The touch-layout editor is not in this game yet: no button for it.
	pause_menu.open(false, false)


func _resume() -> void:
	get_tree().paused = false
	pause_menu.close()
