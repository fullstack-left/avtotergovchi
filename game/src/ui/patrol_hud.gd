class_name PatrolHud
extends CanvasLayer
## What the inspector sees over the road: the street and its speed limit,
## the shift clock and discipline, notices, the speed strip, the town map,
## and (phones, browsers) the touch controls: wheel or steering buttons,
## pedals, the gear selector, indicators, and the patrol's own buttons -
## beacon, siren and "record" (Qayd). The touch layout follows the
## avtodrom's (wheel bottom-left, pedals bottom-right, mirrored for the
## left-handed).

signal pause_requested
signal camera_requested
signal look_drag(delta: Vector2, width: float)
signal look_end
signal look_zoom(factor: float)
signal beacon_pressed
signal siren_pressed
signal record_pressed

const M := 14.0 # screen margin

var car: Car
var controls: DriverControls
var net: RoadNetwork
var lights: PoliceLights
var traffic: TrafficSystem
var root: Control
var touch_mode := false
var look_pad: LookPad
var cluster: GaugeCluster
var minimap: CityMinimap
var wheel: SteeringWheelWidget
var btn_steer_left: IconButton
var btn_steer_right: IconButton
var gas: Pedal
var brake_pedal: Pedal
var gears: GearSelector
var b_ind_left: IconButton
var b_ind_right: IconButton
var b_hazard: IconButton
var b_beacon: IconButton
var b_siren: IconButton
var b_record: IconButton
var b_camera: IconButton
var b_map: IconButton
var b_pause: IconButton
var street_box: PanelContainer
var street_label: Label
var limit_sign: Control
var status_box: PanelContainer
var shift_label: Label
var discipline_label: Label
var toasts: VBoxContainer
var center_msg: Label
var _limit := 0
var _center_t := 0.0
var _shift_t := 0.0
var _map_on := true
var _steer_dir := 0
## Out of the car: the driving controls hide.
var on_foot := false


func _init() -> void:
	layer = 10


func setup(p_car: Car, p_controls: DriverControls, p_net: RoadNetwork, p_lights: PoliceLights,
		p_traffic: TrafficSystem) -> void:
	name = "PatrolHud"
	car = p_car
	controls = p_controls
	net = p_net
	lights = p_lights
	traffic = p_traffic
	touch_mode = Settings.screen_controls_on()
	_build()
	get_viewport().size_changed.connect(_layout)
	Loc.language_changed.connect(_relabel)
	_relabel()
	_layout()


func _build() -> void:
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	add_child(root)

	look_pad = LookPad.new()
	look_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	look_pad.dragged.connect(func(d: Vector2) -> void: look_drag.emit(d, root.size.x))
	look_pad.released.connect(func() -> void: look_end.emit())
	look_pad.zoomed.connect(func(f: float) -> void: look_zoom.emit(f))
	root.add_child(look_pad)

	# Top-left: the street and its limit.
	street_box = PanelContainer.new()
	street_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	street_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.07, 0.1, 0.72), 14, 0, UITheme.LINE, 12))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 12)
	street_box.add_child(sh)
	limit_sign = Control.new()
	limit_sign.custom_minimum_size = Vector2(44, 44)
	limit_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	limit_sign.draw.connect(_draw_limit)
	sh.add_child(limit_sign)
	street_label = UITheme.label("", 20, UITheme.TEXT, true)
	street_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sh.add_child(street_label)
	root.add_child(street_box)

	# Top-centre: shift clock and discipline.
	status_box = PanelContainer.new()
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.07, 0.1, 0.72), 22, 0, UITheme.LINE, 10))
	var st := HBoxContainer.new()
	st.add_theme_constant_override("separation", 18)
	status_box.add_child(st)
	shift_label = UITheme.label("", 19, UITheme.TEXT_DIM, true)
	discipline_label = UITheme.label("", 19, UITheme.GO, true)
	st.add_child(shift_label)
	st.add_child(discipline_label)
	root.add_child(status_box)

	toasts = VBoxContainer.new()
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 6)
	root.add_child(toasts)

	center_msg = UITheme.label("", 36, UITheme.CAUTION, true)
	center_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	center_msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	center_msg.add_theme_constant_override("outline_size", 8)
	center_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_msg.visible = false
	root.add_child(center_msg)

	cluster = GaugeCluster.new()
	cluster.car = car
	root.add_child(cluster)

	minimap = CityMinimap.new()
	minimap.setup(net, car, traffic)
	root.add_child(minimap)
	_build_touch()


func _build_touch() -> void:
	wheel = SteeringWheelWidget.new()
	wheel.lock_deg = car.get_steering_lock()
	wheel.steered.connect(func(d: float) -> void:
		controls.touch_steer_deg = d
		controls.touch_steer_active = true)
	root.add_child(wheel)
	btn_steer_left = IconButton.new("left", 110)
	btn_steer_right = IconButton.new("right", 110)
	btn_steer_left.pressed_down.connect(func() -> void: _steer_dir = -1)
	btn_steer_left.released.connect(func() -> void: _steer_dir = 0)
	btn_steer_right.pressed_down.connect(func() -> void: _steer_dir = 1)
	btn_steer_right.released.connect(func() -> void: _steer_dir = 0)
	gas = Pedal.new("", UITheme.GO, 1.35, 0.12)
	gas.changed.connect(func(v: float) -> void: controls.touch_throttle = v)
	brake_pedal = Pedal.new("", UITheme.STOP, 1.1, 0.3)
	brake_pedal.changed.connect(func(v: float) -> void: controls.touch_brake = v)
	root.add_child(gas)
	root.add_child(brake_pedal)
	gears = GearSelector.new()
	gears.automatic = car.is_automatic()
	gears.gear_requested.connect(func(g: int) -> void: controls.gear_requested.emit(g))
	root.add_child(gears)
	look_pad.hold_check = func() -> bool:
		return wheel.is_held() or gas.is_held() or brake_pedal.is_held() or gears.is_held() or _steer_dir != 0

	b_ind_left = IconButton.new("left", 72)
	b_ind_left.lit_color = UITheme.INDICATOR
	b_ind_left.tapped.connect(func() -> void: controls.indicator_pressed.emit(Car.Indicator.LEFT))
	b_ind_right = IconButton.new("right", 72)
	b_ind_right.lit_color = UITheme.INDICATOR
	b_ind_right.tapped.connect(func() -> void: controls.indicator_pressed.emit(Car.Indicator.RIGHT))
	b_hazard = IconButton.new("hazard", 60)
	b_hazard.lit_color = UITheme.STOP
	b_hazard.icon_color = Color(1.0, 0.45, 0.45)
	b_hazard.tapped.connect(func() -> void: controls.hazard_pressed.emit())
	b_beacon = IconButton.new("beacon", 70)
	b_beacon.lit_color = UITheme.INFO
	b_beacon.tapped.connect(func() -> void: beacon_pressed.emit())
	b_siren = IconButton.new("siren", 70)
	b_siren.lit_color = UITheme.STOP
	b_siren.tapped.connect(func() -> void: siren_pressed.emit())
	b_record = IconButton.new("record", 84)
	b_record.lit_color = UITheme.CAUTION
	b_record.icon_color = Color(1.0, 0.5, 0.45)
	b_record.tapped.connect(func() -> void: record_pressed.emit())
	b_camera = IconButton.new("camera", 58)
	b_camera.tapped.connect(func() -> void: camera_requested.emit())
	b_map = IconButton.new("map", 58)
	b_map.tapped.connect(func() -> void:
		_map_on = not _map_on
		_layout())
	b_pause = IconButton.new("pause", 58)
	b_pause.tapped.connect(func() -> void: pause_requested.emit())
	for b in [b_ind_left, b_ind_right, b_hazard, b_beacon, b_siren, b_record, b_camera, b_map, b_pause,
			btn_steer_left, btn_steer_right]:
		b.custom_minimum_size = Vector2.ZERO
		root.add_child(b)


func release_touch() -> void:
	_steer_dir = 0
	for c in [gas, brake_pedal, wheel, gears, btn_steer_left, btn_steer_right, b_ind_left, b_ind_right, b_hazard,
			b_beacon, b_siren, b_record, b_camera, b_map, b_pause]:
		if c and c.has_method("release_touch"):
			c.release_touch()


func set_on_foot(on: bool) -> void:
	on_foot = on
	release_touch()
	_layout()


func relayout() -> void:
	touch_mode = Settings.screen_controls_on()
	_layout()


func _place(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.position = pos
	c.size = sz


func _layout() -> void:
	if root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var safe := UITheme.safe_margins(get_viewport())
	var L := M + float(safe["left"])
	var R := vp.x - M - float(safe["right"])
	var T := M + float(safe["top"])
	var B := vp.y - M - float(safe["bottom"])
	var W := R - L
	var steer_mode := str(Settings.get_value("steering_mode"))
	var left_handed := bool(Settings.get_value("left_handed"))
	var on := touch_mode

	# Top row, right: pause, camera, map.
	var bx := R - 58.0
	for b in [b_pause, b_camera, b_map]:
		_place(b, Vector2(bx, T), b.base_size)
		bx -= 66.0
	street_box.reset_size()
	street_box.position = Vector2(L, T)
	status_box.reset_size()
	status_box.position = Vector2(L + W * 0.5 - status_box.size.x * 0.5, T)
	var toast_w := minf(460.0, W * 0.38)
	toasts.position = Vector2(L + W * 0.5 - toast_w * 0.5, T + 56)
	toasts.size = Vector2(toast_w, 200)
	center_msg.position = Vector2(L + W * 0.15, vp.y * 0.26)
	center_msg.size = Vector2(W * 0.7, 60)

	# Pedals and the gear selector on the right.
	var gas_sz := Vector2(116, 226)
	var brake_sz := Vector2(136, 176)
	var gear_sz := Vector2(84, 190) if car.is_automatic() else Vector2(150, 150)
	var gas_pos := Vector2(R - gas_sz.x, B - gas_sz.y)
	var brake_pos := Vector2(gas_pos.x - 12 - brake_sz.x, B - brake_sz.y)
	var gear_pos := Vector2(brake_pos.x + brake_sz.x - gear_sz.x, brake_pos.y - 12 - gear_sz.y)
	# Patrol buttons: a column above the gas pedal (record the biggest).
	var col_x := gas_pos.x + gas_sz.x * 0.5
	var rec_y := gas_pos.y - 12.0 - 84.0
	var siren_y := rec_y - 10.0 - 70.0
	var beacon_y := siren_y - 10.0 - 70.0
	var ws := clampf(float(Settings.get_value("wheel_scale")), 0.7, 1.35)
	var shift := Vector2(clampf(float(Settings.get_value("wheel_shift_x")), 0.0, 0.2) * W,
			clampf(float(Settings.get_value("wheel_shift_y")), 0.0, 0.2) * (B - T))
	var wheel_d := minf(250.0, vp.y * 0.36) * ws
	var wheel_y := maxf(B - wheel_d - shift.y, T + 140.0 + 80.0 * ws)
	var wheel_pos := Vector2(L + shift.x, wheel_y)
	if left_handed:
		var mirror := func(p: Vector2, s: Vector2) -> Vector2: return Vector2(L + R - p.x - s.x, p.y)
		gas_pos = mirror.call(gas_pos, gas_sz)
		brake_pos = mirror.call(brake_pos, brake_sz)
		gear_pos = mirror.call(gear_pos, gear_sz)
		col_x = L + R - col_x
		wheel_pos = Vector2(R - shift.x - wheel_d, wheel_y)
	_place(gas, gas_pos, gas_sz)
	_place(brake_pedal, brake_pos, brake_sz)
	_place(gears, gear_pos, gear_sz)
	_place(b_record, Vector2(col_x - 42.0, rec_y), Vector2(84, 84))
	_place(b_siren, Vector2(col_x - 35.0, siren_y), Vector2(70, 70))
	_place(b_beacon, Vector2(col_x - 35.0, beacon_y), Vector2(70, 70))
	_place(wheel, wheel_pos, Vector2(wheel_d, wheel_d))
	var steer_y := B - shift.y - 112.0 * ws
	_place(btn_steer_left, Vector2(wheel_pos.x, steer_y), Vector2(110, 110) * ws)
	_place(btn_steer_right, Vector2(wheel_pos.x + 126.0 * ws, steer_y), Vector2(110, 110) * ws)
	var ind_y := wheel_pos.y - 80.0 * ws
	var ind_sz := b_ind_left.base_size * ws
	var haz_sz := b_hazard.base_size * ws
	_place(b_ind_left, Vector2(wheel_pos.x, ind_y), ind_sz)
	_place(b_hazard, Vector2(wheel_pos.x + (wheel_d - haz_sz.x) * 0.5, ind_y + (ind_sz.y - haz_sz.y) * 0.5), haz_sz)
	_place(b_ind_right, Vector2(wheel_pos.x + wheel_d - ind_sz.x, ind_y), ind_sz)

	wheel.visible = on and steer_mode == "wheel"
	btn_steer_left.visible = on and steer_mode == "buttons"
	btn_steer_right.visible = btn_steer_left.visible
	for c in [gas, brake_pedal, gears, b_ind_left, b_ind_right, b_hazard]:
		c.visible = on
	# Keyboard players have F / G / R; the patrol buttons stay for the mouse too.
	if not on:
		_place(b_record, Vector2(R - 84.0, B - 84.0 - GaugeCluster.H - 10.0), Vector2(84, 84))
		_place(b_siren, Vector2(R - 84.0 - 80.0, B - 70.0 - GaugeCluster.H - 14.0), Vector2(70, 70))
		_place(b_beacon, Vector2(R - 84.0 - 160.0, B - 70.0 - GaugeCluster.H - 14.0), Vector2(70, 70))

	if on_foot:
		for c in [wheel, btn_steer_left, btn_steer_right, gas, brake_pedal, gears, b_ind_left, b_ind_right, b_hazard,
				b_beacon, b_siren, b_record]:
			c.visible = false
	# Speed strip: bottom centre, between the wheel and the pedals.
	var cw := GaugeCluster.W
	var cx := L + W * 0.5
	if on:
		var left_edge := wheel_pos.x + wheel_d if not left_handed else brake_pos.x + brake_sz.x
		var right_edge := brake_pos.x if not left_handed else wheel_pos.x
		cx = (left_edge + right_edge) * 0.5
	_place(cluster, Vector2(cx - cw * 0.5, B - GaugeCluster.H), Vector2(cw, GaugeCluster.H))
	cluster.visible = not on_foot

	# Map: top-right under the buttons; on phones it stops above the patrol column.
	minimap.visible = _map_on and bool(Settings.get_value("minimap"))
	var mm := 190.0 if on else 230.0
	var map_top := T + 70.0
	if on and not left_handed:
		mm = clampf(minf(mm, beacon_y - 12.0 - map_top), 120.0, mm)
	_place(minimap, Vector2(R - mm, map_top), Vector2(mm, mm))


func _relabel() -> void:
	gas.caption = Loc.t("hud.gas") if Loc.t("hud.gas") != "hud.gas" else ""
	brake_pedal.caption = Loc.t("hud.brake") if Loc.t("hud.brake") != "hud.brake" else ""
	_update_status(100)


# ------------------------------------------------------------------ updates
func set_street(street: String, limit_kmh: int) -> void:
	street_label.text = Loc.uz_typography(street) if Loc.language == "uz_latn" else street
	_limit = limit_kmh
	limit_sign.queue_redraw()
	_layout()


func _draw_limit() -> void:
	if _limit <= 0:
		return
	var s := limit_sign.size
	var c := s * 0.5
	var r := minf(s.x, s.y) * 0.5
	limit_sign.draw_circle(c, r, Color(0.86, 0.1, 0.1))
	limit_sign.draw_circle(c, r * 0.78, Color(0.97, 0.97, 0.97))
	var txt := str(_limit)
	var f := UITheme.bold()
	var fs := 19 if _limit < 100 else 15
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	limit_sign.draw_string(f, Vector2(c.x - w * 0.5, c.y + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.05, 0.05, 0.05))


func _update_status(discipline: int) -> void:
	discipline_label.text = "%s %d" % [Loc.t("hud.discipline"), discipline]
	discipline_label.add_theme_color_override("font_color",
			UITheme.GO if discipline >= 80 else (UITheme.CAUTION if discipline >= 50 else UITheme.STOP))


func set_discipline(v: int) -> void:
	_update_status(v)
	status_box.reset_size()


func toast(text: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.06, 0.07, 0.09, 0.88), 14, 2, color, 10))
	var l := UITheme.label(text, 18, UITheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	toasts.add_child(p)
	toasts.move_child(p, 0)
	while toasts.get_child_count() > 3:
		toasts.get_child(toasts.get_child_count() - 1).queue_free()
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


func show_center(text: String, color: Color, seconds: float) -> void:
	center_msg.text = text
	center_msg.add_theme_color_override("font_color", color)
	center_msg.visible = true
	_center_t = seconds


func _process(delta: float) -> void:
	if car == null:
		return
	_shift_t += delta
	shift_label.text = "%s %d:%02d" % [Loc.t("hud.shift"), int(_shift_t) / 60, int(_shift_t) % 60]
	if _center_t > 0.0:
		_center_t -= delta
		if _center_t <= 0.0:
			center_msg.visible = false
	if _steer_dir != 0:
		var rate := 360.0 * float(Settings.get_value("steering_sensitivity"))
		controls.touch_steer_deg = clampf(controls.touch_steer_deg + _steer_dir * rate * delta,
				-car.get_steering_lock(), car.get_steering_lock())
		controls.touch_steer_active = true
	elif btn_steer_left.visible:
		if bool(Settings.get_value("steering_autocenter")):
			var back := maxf(absf(controls.touch_steer_deg) * 6.0, 360.0)
			controls.touch_steer_deg = move_toward(controls.touch_steer_deg, 0.0, back * delta)
		controls.touch_steer_active = true
	wheel.sensitivity = float(Settings.get_value("steering_sensitivity"))
	wheel.autocenter = bool(Settings.get_value("steering_autocenter"))
	if not wheel.driving or not wheel.visible:
		wheel.set_angle(car.steering_wheel)
	gas.show_level(car.throttle)
	brake_pedal.show_level(car.brake)
	b_ind_left.lit = car.left_lit()
	b_ind_right.lit = car.right_lit()
	b_hazard.lit = car.hazard
	b_beacon.lit = lights != null and lights.beacon
	b_siren.lit = lights != null and lights.siren
	gears.automatic = car.is_automatic()
	gears.set_current(car.get_selector() if car.is_automatic() else car.get_gear())
	if not Settings.is_mobile():
		b_beacon.key_held = Input.is_key_pressed(KEY_F)
		b_siren.key_held = Input.is_key_pressed(KEY_G)
		b_record.key_held = Input.is_key_pressed(KEY_R)
