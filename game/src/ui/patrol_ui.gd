class_name PatrolUI
extends CanvasLayer
## The inspector's work on screen, over the driving HUD (PatrolHud):
##   * the radar's readout (speed, limit, number) and the bracket round the
##     car it is on;
##   * the action buttons: radar, record (Qayd), stop signal, out of / into
##     the car, talk to the driver; on foot a thumb stick;
##   * the prompt line ("V - get out"), the radio (Markaz), the stop panel;
##   * a violation the inspector has just seen (a red light, an overtake
##     over the solid line): the card with the car and the lit Qayd button.
## Keys: Y radar, X record, T stop signal, Enter out / in, E documents.

signal radar_pressed
signal record_pressed
signal stop_pressed
signal door_pressed
signal talk_pressed

const M := 14.0

var root: Control
var radar_box: PanelContainer
var radar_speed: Label
var radar_info: Label
var radar_title: Label
var bracket: Control
var b_radar: IconButton
var b_record: IconButton
var b_stop: IconButton
var b_door: IconButton
var b_talk: IconButton
var stick: VirtualStick
var b_run: IconButton
var prompt: Label
var radio_box: PanelContainer
var radio_label: Label
var stop_panel: StopPanel
var money_label: Label
var witness_box: PanelContainer
var witness_title: Label
var witness_text: Label
var witness_on := false
var on_foot := false
var touch_mode := false
var _bracket_pos := Vector2.ZERO
var _bracket_on := false
var _bracket_hot := false
var _radio_t := 0.0


func _init() -> void:
	layer = 11


func setup() -> void:
	name = "PatrolUI"
	touch_mode = Settings.screen_controls_on()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	add_child(root)

	bracket = Control.new()
	bracket.set_anchors_preset(Control.PRESET_FULL_RECT)
	bracket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bracket.draw.connect(_draw_bracket)
	root.add_child(bracket)

	radar_box = PanelContainer.new()
	radar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.03, 0.05, 0.07, 0.86), 16, 2, UITheme.LINE, 12))
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	radar_box.add_child(rv)
	radar_title = UITheme.label("RADAR", 15, UITheme.TEXT_DIM, true)
	radar_speed = UITheme.label("--", 44, UITheme.TEXT, true)
	radar_info = UITheme.label("", 17, UITheme.TEXT_DIM)
	for l in [radar_title, radar_speed, radar_info]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rv.add_child(l)
	radar_box.visible = false
	root.add_child(radar_box)

	witness_box = PanelContainer.new()
	witness_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	witness_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.06, 0.03, 0.88), 16, 2, UITheme.CAUTION, 12))
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 2)
	witness_box.add_child(wv)
	witness_title = UITheme.label("", 15, UITheme.CAUTION, true)
	witness_text = UITheme.label("", 19, UITheme.TEXT, true)
	for l in [witness_title, witness_text]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wv.add_child(l)
	witness_box.visible = false
	root.add_child(witness_box)

	money_label = UITheme.label("", 17, UITheme.CAUTION, true)
	money_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(money_label)

	radio_box = PanelContainer.new()
	radio_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radio_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.08, 0.14, 0.88), 14, 2,
			Color(0.3, 0.56, 0.96, 0.5), 12))
	radio_label = UITheme.label("", 18, UITheme.TEXT)
	radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_box.add_child(radio_label)
	radio_box.visible = false
	root.add_child(radio_box)

	prompt = UITheme.label("", 22, UITheme.TEXT, true)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	prompt.add_theme_constant_override("outline_size", 7)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(prompt)

	b_radar = _button("radar", 70, UITheme.INFO, func() -> void: radar_pressed.emit())
	b_record = _button("record", 84, UITheme.CAUTION, func() -> void: record_pressed.emit())
	b_record.icon_color = Color(1.0, 0.5, 0.45)
	b_record.visible = false
	b_stop = _button("baton", 70, UITheme.STOP, func() -> void: stop_pressed.emit())
	b_door = _button("door", 70, UITheme.GO, func() -> void: door_pressed.emit())
	b_talk = _button("docs", 76, UITheme.GO, func() -> void: talk_pressed.emit())

	stick = VirtualStick.new()
	root.add_child(stick)
	b_run = _button("right", 70, UITheme.GO, func() -> void: pass)
	b_run.pressed_down.connect(func() -> void: b_run.lit = true)
	b_run.released.connect(func() -> void: b_run.lit = false)

	stop_panel = StopPanel.new()
	root.add_child(stop_panel)
	Profile.changed.connect(_update_money)
	_update_money()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _button(icon: String, sz: int, lit: Color, cb: Callable) -> IconButton:
	var b := IconButton.new(icon, sz)
	b.lit_color = lit
	b.tapped.connect(cb)
	b.custom_minimum_size = Vector2.ZERO
	root.add_child(b)
	return b


func set_on_foot(on: bool) -> void:
	on_foot = on
	_layout()


func relayout() -> void:
	touch_mode = Settings.screen_controls_on()
	_layout()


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
	radar_box.reset_size()
	radar_box.custom_minimum_size = Vector2(210, 0)
	radar_box.position = Vector2(L + W * 0.5 - 105.0, T + 64.0)
	money_label.position = Vector2(L + 4.0, T + 64.0)
	radio_box.position = Vector2(L, T + 170.0) if touch_mode and not on_foot else Vector2(L, T + 96.0)
	radio_box.size = Vector2(minf(520.0, W * 0.5), 0)
	prompt.position = Vector2(L + W * 0.2, B - 150.0 if touch_mode or on_foot else B - 120.0)
	prompt.size = Vector2(W * 0.6, 40)
	# The action column: on the left edge, above the wheel (driving) or the
	# stick (on foot).
	var x := L
	var y := T + 150.0
	if touch_mode and not on_foot:
		# Driving on a touch screen: a row under the street box (the wheel and
		# its indicator buttons take the left side below).
		y = T + 96.0
		for b in [b_radar, b_stop, b_door]:
			_place(b, Vector2(x, y), Vector2(60, 60))
			x += 68.0
	else:
		for b in [b_radar, b_stop, b_door, b_talk]:
			_place(b, Vector2(x, y), b.base_size)
			y += b.base_size.y + 10.0
	# Record: next to the radar readout while measuring (or the card of a
	# violation just seen).
	_place(b_record, Vector2(radar_box.position.x + 222.0, T + 70.0), b_record.base_size)
	_place_witness()
	var sd := minf(220.0, vp.y * 0.34)
	_place(stick, Vector2(L + 20.0, B - sd), Vector2(sd, sd))
	_place(b_run, Vector2(R - 90.0, B - 160.0), b_run.base_size)
	stick.visible = on_foot and touch_mode
	b_run.visible = on_foot and touch_mode
	b_stop.visible = not on_foot
	b_talk.visible = on_foot
	var pw := minf(1080.0, vp.x - 2.0 * M)
	var ph := minf(640.0, vp.y - 2.0 * M)
	stop_panel.fit(pw)
	stop_panel.position = Vector2((vp.x - pw) * 0.5, (vp.y - ph) * 0.5)
	stop_panel.size = Vector2(pw, ph)


func _place(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.position = pos
	c.size = sz


func _update_money() -> void:
	money_label.text = "%s  ·  %s" % [Profile.som(Profile.money()), Profile.rank_name()]


# ------------------------------------------------------------------ radar
## The radar's reading: {} for none (searching), else the traffic info plus
## "over" (km/h above the limit) and "blocked" (a hint instead of a number).
func show_radar(on: bool, info: Dictionary) -> void:
	radar_box.visible = on
	b_radar.lit = on
	if not on:
		_set_record(false)
		_place_witness()
		return
	if info.is_empty():
		radar_speed.text = "--"
		radar_speed.add_theme_color_override("font_color", UITheme.TEXT_DIM)
		radar_info.text = Loc.t("radar.search")
		_set_record(false)
		_place_witness()
		return
	if info.has("blocked"):
		radar_speed.text = "--"
		radar_speed.add_theme_color_override("font_color", UITheme.TEXT_DIM)
		radar_info.text = str(info["blocked"])
		_set_record(false)
		_place_witness()
		return
	var kmh := roundi(float(info["kmh"]))
	var over := kmh - int(info["limit"])
	radar_speed.text = "%d" % kmh
	radar_speed.add_theme_color_override("font_color", UITheme.STOP if over > 10 else (UITheme.CAUTION if over > 0
			else UITheme.GO))
	radar_info.text = "%s  ·  %d  ·  %s %s" % [str(info["plate"]), int(info["limit"]), str(info["colour"]),
			Loc.t("kind." + str(info["kind"]))]
	_set_record(over > 10)
	_place_witness()


func _set_record(radar_over: bool) -> void:
	b_record.visible = radar_over or witness_on
	b_record.lit = witness_on


## The card of a violation just seen ({} hides it): what, which car.
func show_witness(on: bool, what := "", car_text := "") -> void:
	witness_on = on
	witness_box.visible = on
	if on:
		witness_title.text = what.to_upper()
		witness_text.text = car_text
	_set_record(false) # (the radar, when on, sets it again next frame)
	_place_witness()


## Under the radar readout when that shows, else in its place; the Qayd
## button beside it.
func _place_witness() -> void:
	if witness_box == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var safe := UITheme.safe_margins(get_viewport())
	var T := M + float(safe["top"])
	var L := M + float(safe["left"])
	var W := vp.x - 2.0 * M - float(safe["left"]) - float(safe["right"])
	witness_box.reset_size()
	witness_box.custom_minimum_size = Vector2(300, 0)
	var y := T + 64.0
	if radar_box.visible:
		y = radar_box.position.y + radar_box.size.y + 8.0
	witness_box.position = Vector2(L + W * 0.5 - witness_box.size.x * 0.5, y)
	if witness_on:
		var by := y + (witness_box.size.y - b_record.base_size.y) * 0.5
		_place(b_record, Vector2(witness_box.position.x + witness_box.size.x + 10.0, by), b_record.base_size)
	else:
		_place(b_record, Vector2(radar_box.position.x + 222.0, T + 70.0), b_record.base_size)


func set_bracket(on: bool, pos: Vector2, hot: bool) -> void:
	if on == _bracket_on and pos.distance_to(_bracket_pos) < 0.5 and hot == _bracket_hot:
		return
	_bracket_on = on
	_bracket_pos = pos
	_bracket_hot = hot
	bracket.queue_redraw()


func _draw_bracket() -> void:
	if not _bracket_on:
		return
	var s := 34.0
	var col := UITheme.STOP if _bracket_hot else Color(0.45, 0.9, 1.0)
	for k in 4:
		var q := Vector2(-1 if k % 2 == 0 else 1, -1 if k < 2 else 1)
		var corner := _bracket_pos + q * s
		bracket.draw_line(corner, corner - Vector2(q.x, 0) * 12.0, col, 3.0, true)
		bracket.draw_line(corner, corner - Vector2(0, q.y) * 12.0, col, 3.0, true)


# ------------------------------------------------------------------ talk
func set_prompt(text: String) -> void:
	if prompt.text != text:
		prompt.text = text


func radio(text: String, seconds := 7.0) -> void:
	radio_label.text = Loc.t("radio.prefix") + "  " + text
	radio_box.visible = true
	radio_box.reset_size()
	_radio_t = seconds


func _process(dt: float) -> void:
	if _radio_t > 0.0:
		_radio_t -= dt
		if _radio_t <= 0.0:
			radio_box.visible = false


func release_touch() -> void:
	if stick:
		stick.release_touch()
