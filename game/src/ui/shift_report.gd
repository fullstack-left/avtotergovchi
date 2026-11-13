class_name ShiftReport
extends CanvasLayer
## The end of a shift (docs/06 section 10, "Navbat hisoboti"): what was
## done, how the decisions were judged, the money and experience of this
## shift, the rank and how far the next one is, the new records. Shown over
## the paused patrol; PatrolDirector.end_shift fills it.
##
## sum: {reason, time, discipline, stops, protocols, warnings, released,
## correct, wrong, chases, escaped, records, rewards, pay, share, bribes,
## money, xp, xp0, rank0, rank, new_records: [[key, value]...]}

signal to_menu
signal again

var _panel: PanelContainer


func _init() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS


func open(sum: Dictionary) -> void:
	var vp := get_viewport().get_visible_rect().size
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UITheme.get_theme()
	add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.07, 0.09, 0.12, 0.97), 26, 2, UITheme.LINE, 24))
	_panel.custom_minimum_size = Vector2(minf(920.0, vp.x - 24.0), 0)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)

	# Head: the title, why the shift ended, how long, the discipline.
	var head := HBoxContainer.new()
	v.add_child(head)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	hv.add_child(UITheme.label(Loc.t("shift.title"), 32, UITheme.TEXT, true))
	var reason := str(sum.get("reason", "player"))
	hv.add_child(UITheme.label("%s  ·  %s %s" % [Loc.t("shift.reason_" + reason), Loc.t("hud.shift"),
			UITheme.clock(float(sum.get("time", 0.0)))], 18,
			UITheme.STOP if reason == "discipline" else UITheme.TEXT_DIM))
	var disc := int(sum.get("discipline", 100))
	var dl := UITheme.label("%s %d" % [Loc.t("hud.discipline"), disc], 24,
			UITheme.GO if disc >= 80 else (UITheme.CAUTION if disc >= 50 else UITheme.STOP), true)
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(dl)

	# The middle scrolls on a short screen; the buttons stay.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 12)
	scroll.add_child(mid)

	var grid := GridContainer.new()
	grid.columns = 4 if _panel.custom_minimum_size.x > 640.0 else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	mid.add_child(grid)
	var chases := str(int(sum.get("chases", 0)))
	if int(sum.get("escaped", 0)) > 0:
		chases += "  (" + Loc.t("shift.escaped", [int(sum["escaped"])]) + ")"
	for t in [["stops", str(int(sum.get("stops", 0))), UITheme.TEXT],
			["protocols", str(int(sum.get("protocols", 0))), UITheme.TEXT],
			["warnings", str(int(sum.get("warnings", 0))), UITheme.TEXT],
			["released", str(int(sum.get("released", 0))), UITheme.TEXT],
			["correct", str(int(sum.get("correct", 0))), UITheme.GO],
			["wrong", str(int(sum.get("wrong", 0))), UITheme.STOP if int(sum.get("wrong", 0)) > 0 else UITheme.TEXT],
			["chases", chases, UITheme.TEXT],
			["records", str(int(sum.get("records", 0))), UITheme.TEXT]]:
		grid.add_child(_tile(Loc.t("shift." + str(t[0])), str(t[1]), t[2]))

	# The money and the experience of the shift.
	var money := HBoxContainer.new()
	money.add_theme_constant_override("separation", 24)
	mid.add_child(money)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 2)
	money.add_child(lines)
	lines.add_child(_pair(Loc.t("shift.rewards"), _plus(int(sum.get("rewards", 0))), UITheme.TEXT))
	lines.add_child(_pair(Loc.t("shift.pay", [roundi(float(sum.get("share", 0.0)) * 100.0)]),
			_plus(int(sum.get("pay", 0))), UITheme.TEXT))
	if int(sum.get("bribes", 0)) > 0:
		lines.add_child(_pair(Loc.t("shift.bribes"), _plus(int(sum["bribes"])), UITheme.STOP))
	var tot := VBoxContainer.new()
	tot.add_theme_constant_override("separation", 0)
	money.add_child(tot)
	var tl := UITheme.label(Loc.t("shift.total", [_plus(int(sum.get("money", 0)))]), 26, UITheme.CAUTION, true)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tot.add_child(tl)
	var xl := UITheme.label(Loc.t("shift.xp", [int(sum.get("xp", 0))]), 22, UITheme.INFO, true)
	xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tot.add_child(xl)

	# The rank: the bar from this rank to the next, this shift's gain lit.
	mid.add_child(_rank_bar(sum))
	if int(sum.get("rank", 0)) > int(sum.get("rank0", 0)):
		mid.add_child(UITheme.label(Loc.t("shift.new_rank", [Loc.t(str(Profile.RANKS[int(sum["rank"])][0]))]), 21,
				UITheme.GO, true))
	for r in sum.get("new_records", []):
		var key := str(r[0])
		var val := Profile.som(int(r[1])) if key == "money" else str(int(r[1]))
		var rl := UITheme.label(Loc.t("shift.record_" + key, [val]), 19, UITheme.CAUTION, true)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mid.add_child(rl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var b_menu := UITheme.button(Loc.t("shift.to_menu"), 21, 62)
	b_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_menu.pressed.connect(func() -> void: to_menu.emit())
	row.add_child(b_menu)
	var b_again := UITheme.primary_button(Loc.t("shift.again"), 22, 62)
	b_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_again.pressed.connect(func() -> void: again.emit())
	row.add_child(b_again)

	# Never taller than the screen: the middle scrolls instead.
	_panel.custom_minimum_size.y = 0
	scroll.custom_minimum_size.y = minf(470.0, vp.y - 250.0)
	_fit.call_deferred(scroll, mid, vp.y - 250.0)
	_panel.resized.connect(func() -> void: _panel.pivot_offset = _panel.size * 0.5)
	_panel.scale = Vector2(0.94, 0.94)
	_panel.modulate.a = 0.0
	var tw := _panel.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.18)


## The middle as tall as what it holds, up to `cap` (then it scrolls).
func _fit(scroll: ScrollContainer, mid: Control, cap: float) -> void:
	scroll.custom_minimum_size.y = minf(mid.get_combined_minimum_size().y, cap)


func _tile(caption: String, value: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.05), 16, 0, UITheme.LINE, 14))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	p.add_child(tv)
	tv.add_child(UITheme.label(value, 30, color, true))
	var c := UITheme.label(caption, 16, UITheme.TEXT_DIM)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(c)
	return p


func _pair(left: String, right: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := UITheme.label(left, 19, UITheme.TEXT_DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(UITheme.label(right, 19, color, true))
	return h


static func _plus(amount: int) -> String:
	return ("+" if amount >= 0 else "") + Profile.som(amount)


func _rank_bar(sum: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var r := int(sum.get("rank", 0))
	var top := r >= Profile.RANKS.size() - 1
	var xp := Profile.xp()
	var xp0 := xp - int(sum.get("xp", 0))
	var lo := int(Profile.RANKS[r][1])
	var hi := lo if top else int(Profile.RANKS[r + 1][1])
	var name_now := Loc.t(str(Profile.RANKS[r][0]))
	var text := Loc.t("shift.rank_top", [name_now]) if top else \
			Loc.t("shift.rank", [name_now, Loc.t(str(Profile.RANKS[r + 1][0])), hi - xp])
	box.add_child(UITheme.label(text, 19, UITheme.TEXT, true))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 14)
	var f_old := 1.0 if top else clampf(float(xp0 - lo) / maxf(hi - lo, 1), 0.0, 1.0)
	var f_now := 1.0 if top else clampf(float(xp - lo) / maxf(hi - lo, 1), 0.0, 1.0)
	bar.draw.connect(func() -> void:
		var w := bar.size.x
		var h := bar.size.y
		bar.draw_style_box(UITheme.box(Color(1, 1, 1, 0.1), 7, 0, UITheme.LINE, 0), Rect2(0, 0, w, h))
		if f_now > 0.0:
			bar.draw_style_box(UITheme.box(UITheme.CAUTION, 7, 0, UITheme.LINE, 0), Rect2(0, 0, maxf(w * f_now, h), h))
		if f_old > 0.0:
			bar.draw_style_box(UITheme.box(UITheme.GO, 7, 0, UITheme.LINE, 0), Rect2(0, 0, maxf(w * f_old, h), h)))
	box.add_child(bar)
	var sub := UITheme.label(Loc.t("shift.xp_line", [xp, hi]) if not top else str(xp), 16, UITheme.TEXT_DIM)
	box.add_child(sub)
	return box
