class_name MainMenu
extends Control
## The start screen: the game's name over a night-blue backdrop with the
## beacons' glow, and the way in: patrol (where to start), free drive, the
## tools, the service record, settings, quit.

var _cards: VBoxContainer
var _settings: SettingsPanel
var _career: CareerPanel
var _where: VBoxContainer
var _status: Label
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	draw.connect(_draw_backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(440, 0)
	center.add_child(v)
	var title := UITheme.label(Loc.t("app.title").to_upper(), 54, UITheme.TEXT, true)
	title.add_theme_font_override("font", load("res://assets/fonts/Montserrat-ExtraBold.ttf"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var tag := UITheme.label(Loc.t("app.tagline"), 20, Color(0.78, 0.84, 0.95))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tag)
	_status = UITheme.label("", 18, UITheme.CAUTION, true)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)
	_update_status()
	Profile.changed.connect(_update_status)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 10)
	v.add_child(_cards)
	var patrol := _card(Loc.t("menu.patrol"), "beacon", UITheme.CAUTION, true)
	# The start places open in place of the other cards (a phone's height).
	patrol.pressed.connect(func() -> void:
		_where.visible = not _where.visible
		for c in _cards.get_children():
			if c != patrol and c != _where:
				(c as Control).visible = not _where.visible)
	# Where the shift starts: the old town, the post on the Tolzor road, Tolzor.
	_where = VBoxContainer.new()
	_where.add_theme_constant_override("separation", 6)
	_where.visible = false
	_cards.add_child(_where)
	for w in [["navkent", "where.navkent", "home"], ["post", "where.post", "flag"], ["tolzor", "where.tolzor", "map"]]:
		var b := MenuCard.new(Loc.t(str(w[1])), str(w[2]), UITheme.CAUTION)
		b.custom_minimum_size = Vector2(0, 58)
		var at: String = w[0]
		b.pressed.connect(func() -> void:
			Session.start_at = at
			Settings.set_value("start_at", at)
			Session.start_patrol(Session.Mode.PATROL))
		_where.add_child(b)
	var free := _card(Loc.t("menu.free"), "wheel", UITheme.INFO)
	free.pressed.connect(func() -> void:
		Session.start_at = str(Settings.get_value("start_at"))
		Session.start_patrol(Session.Mode.FREE))
	var shop := _card(Loc.t("menu.shop"), "radar", UITheme.GO)
	shop.pressed.connect(func() -> void: _open_career("shop"))
	var record := _card(Loc.t("menu.profile"), "docs", UITheme.GO)
	record.pressed.connect(func() -> void: _open_career("profile"))
	var settings := _card(Loc.t("menu.settings"), "gear", UITheme.TEXT_DIM)
	settings.pressed.connect(_open_settings)
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		var quit := _card(Loc.t("menu.quit"), "exit", UITheme.STOP)
		quit.pressed.connect(func() -> void: get_tree().quit())
	var ver := UITheme.label(Loc.t("menu.version", [ProjectSettings.get_setting("application/config/version")]),
			15, UITheme.TEXT_FAINT)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ver)
	if Loading.safe_mode_notice != "":
		var warn := UITheme.label(Loc.t(Loading.safe_mode_notice), 16, UITheme.CAUTION)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(warn)
	Loading.finish()
	# Checks: "-- --start=patrol" goes straight to the patrol.
	for arg in OS.get_cmdline_user_args():
		if arg == "--start=patrol":
			Session.start_patrol.call_deferred(Session.Mode.PATROL)
		elif arg == "--start=free":
			Session.start_patrol.call_deferred(Session.Mode.FREE)
		elif arg == "--menu-page=settings":
			_open_settings.call_deferred()


func _card(text: String, icon: String, accent: Color, primary := false) -> MenuCard:
	var b := MenuCard.new(text, icon, accent, primary)
	b.custom_minimum_size = Vector2(0, 66)
	_cards.add_child(b)
	return b


func _update_status() -> void:
	_status.text = "%s  ·  %s" % [Profile.rank_name(), Profile.som(Profile.money())]


func _open_career(page: String) -> void:
	_career = CareerPanel.new(page)
	_career.closed.connect(func() -> void:
		_career.queue_free()
		_career = null)
	add_child(_career)


func _open_settings() -> void:
	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void:
		_settings.queue_free()
		_settings = null)
	add_child(_settings)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _settings:
		_settings.queue_free()
		_settings = null
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _career:
		_career.queue_free()
		_career = null


func _draw_backdrop() -> void:
	var sz := size
	var bands := 28
	for i in bands:
		var y0 := sz.y * i / bands
		draw_rect(Rect2(0, y0, sz.x, sz.y / bands + 1.0),
				Color(0.07, 0.12, 0.24).lerp(Color(0.02, 0.03, 0.07), float(i) / (bands - 1)))
	# Beacon glow sweeping across the bottom: red on the left, blue on the right.
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	for k in 16:
		draw_circle(Vector2(sz.x * 0.2, sz.y * 1.05), sz.y * (0.1 + k * 0.05), Color(0.9, 0.12, 0.12, 0.012 * pulse))
		draw_circle(Vector2(sz.x * 0.8, sz.y * 1.05), sz.y * (0.1 + k * 0.05), Color(0.15, 0.35, 1.0, 0.012 * (1.0 - pulse)))
	# A road vanishing to the horizon.
	var hz := sz.y * 0.62
	draw_colored_polygon(PackedVector2Array([Vector2(sz.x * 0.5 - 6, hz), Vector2(sz.x * 0.5 + 6, hz),
			Vector2(sz.x * 0.86, sz.y), Vector2(sz.x * 0.14, sz.y)]), Color(0.1, 0.12, 0.16))
	var dash := fmod(_t * 0.6, 1.0)
	for k in 6:
		var t0 := pow((k + dash) / 6.0, 2.0)
		var t1 := pow((k + dash + 0.45) / 6.0, 2.0)
		var y0 := lerpf(hz, sz.y, t0)
		var y1 := lerpf(hz, sz.y, minf(t1, 1.0))
		var w0 := lerpf(1.0, 10.0, t0)
		var w1 := lerpf(1.0, 10.0, minf(t1, 1.0))
		draw_colored_polygon(PackedVector2Array([Vector2(sz.x * 0.5 - w0, y0), Vector2(sz.x * 0.5 + w0, y0),
				Vector2(sz.x * 0.5 + w1, y1), Vector2(sz.x * 0.5 - w1, y1)]), Color(0.98, 0.72, 0.16, 0.8))
