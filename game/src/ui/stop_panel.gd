class_name StopPanel
extends PanelContainer
## The roadside stop: who was stopped, what is known (the evidence, what
## the checks found), the checks the inspector can make, the charges to put
## in the protocol, and the decision. PatrolDirector fills it and judges.

signal check_requested(id: String)
signal decided(kind: String, charges: Array)
signal bribe_answered(accepted: bool)

var _title: Label
var _sub: Label
var _log: VBoxContainer
var _log_scroll: ScrollContainer
var _checks: VBoxContainer
var _charges: GridContainer
var _bribe_box: VBoxContainer
var _decide_row: HBoxContainer
var _boxes := {} # charge id -> CheckBox


func _init() -> void:
	name = "StopPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UITheme.box(Color(0.07, 0.09, 0.12, 0.96), 22, 2, UITheme.LINE, 20))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_title = UITheme.label("", 26, UITheme.TEXT, true)
	_sub = UITheme.label("", 18, UITheme.TEXT_DIM)
	hv.add_child(_title)
	hv.add_child(_sub)
	# The middle (what is known, the checks, the charges) scrolls; the
	# decision stays at the bottom whatever the screen.
	var mid_scroll := ScrollContainer.new()
	mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(mid_scroll)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 10)
	mid_scroll.add_child(mid)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	mid.add_child(body)
	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.custom_minimum_size = Vector2(0, 190)
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_log_scroll)
	_log = VBoxContainer.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.add_theme_constant_override("separation", 6)
	_log_scroll.add_child(_log)
	_checks = VBoxContainer.new()
	_checks.custom_minimum_size = Vector2(250, 0)
	_checks.add_theme_constant_override("separation", 8)
	body.add_child(_checks)
	_bribe_box = VBoxContainer.new()
	_bribe_box.visible = false
	mid.add_child(_bribe_box)
	mid.add_child(UITheme.label(Loc.t("stop.charges"), 18, UITheme.TEXT_DIM, true))
	_charges = GridContainer.new()
	_charges.columns = 2
	_charges.add_theme_constant_override("h_separation", 18)
	_charges.add_theme_constant_override("v_separation", 4)
	mid.add_child(_charges)
	_decide_row = HBoxContainer.new()
	_decide_row.add_theme_constant_override("separation", 10)
	v.add_child(_decide_row)
	for d in [["protocol", "stop.protocol", UITheme.STOP], ["warning", "stop.warning", UITheme.CAUTION],
			["release", "stop.release", UITheme.GO]]:
		var b := UITheme.button(Loc.t(str(d[1])), 21, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_color_override("font_color", d[2])
		var kind: String = d[0]
		b.pressed.connect(func() -> void: decided.emit(kind, _selected()))
		_decide_row.add_child(b)


## Four charge columns on a wide panel, two on a narrow one.
func fit(width: float) -> void:
	_charges.columns = 4 if width > 1000.0 else (3 if width > 760.0 else 2)


func open(title: String, sub: String) -> void:
	_title.text = title
	_sub.text = sub
	for c in _log.get_children():
		c.queue_free()
	_bribe_box.visible = false
	_decide_row.visible = true
	visible = true


func close() -> void:
	visible = false


func add_line(text: String, color := UITheme.TEXT) -> void:
	var l := UITheme.label(text, 19, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.add_child(l)
	await get_tree().process_frame
	if is_instance_valid(_log_scroll):
		_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


## [{id, text, enabled}]
func set_checks(list: Array) -> void:
	for c in _checks.get_children():
		c.queue_free()
	_checks.add_child(UITheme.label(Loc.t("stop.checks"), 18, UITheme.TEXT_DIM, true))
	for item in list:
		var b := UITheme.button(str(item["text"]), 18, 46)
		b.disabled = not bool(item.get("enabled", true))
		var id: String = item["id"]
		b.pressed.connect(func() -> void: check_requested.emit(id))
		_checks.add_child(b)


## [{id, text}]
func set_charges(list: Array) -> void:
	for c in _charges.get_children():
		c.queue_free()
	_boxes.clear()
	for item in list:
		var cb := CheckBox.new()
		cb.text = str(item["text"])
		cb.add_theme_font_size_override("font_size", 18)
		cb.custom_minimum_size = Vector2(0, 34)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_charges.add_child(cb)
		_boxes[str(item["id"])] = cb


func tick_charge(id: String) -> void:
	if _boxes.has(id):
		(_boxes[id] as CheckBox).button_pressed = true


func _selected() -> Array:
	var out: Array = []
	for id in _boxes:
		if (_boxes[id] as CheckBox).button_pressed:
			out.append(id)
	return out


## The driver offers money: the inspector may only accept or refuse.
func show_bribe(text: String) -> void:
	for c in _bribe_box.get_children():
		c.queue_free()
	var l := UITheme.label(text, 20, UITheme.CAUTION, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bribe_box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bribe_box.add_child(row)
	var no := UITheme.primary_button(Loc.t("stop.bribe_refuse"), 21, 58)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func() -> void:
		_bribe_box.visible = false
		_decide_row.visible = true
		bribe_answered.emit(false))
	var yes := UITheme.button(Loc.t("stop.bribe_accept"), 19, 58)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.pressed.connect(func() -> void:
		_bribe_box.visible = false
		bribe_answered.emit(true))
	row.add_child(no)
	row.add_child(yes)
	_bribe_box.visible = true
	_decide_row.visible = false
