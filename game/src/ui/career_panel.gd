class_name CareerPanel
extends Control
## Menu pages of the career (Profile): the tool shop ("shop") and the
## service record ("profile"), over a dimmed menu.

signal closed

var page := "shop"
var _list: VBoxContainer
var _head: Label


func _init(p_page := "shop") -> void:
	page = p_page


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.07, 0.09, 0.12, 0.98), 24, 2, UITheme.LINE, 24))
	var vp := get_viewport_rect().size
	panel.custom_minimum_size = Vector2(minf(820.0, vp.x - 24.0), minf(620.0, vp.y - 24.0))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_head = UITheme.label(Loc.t("shop.title" if page == "shop" else "profile.title"), 30, UITheme.TEXT, true)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_head)
	var close := UITheme.button("✕", 24, 56)
	close.custom_minimum_size.x = 64
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)
	var money := UITheme.label("", 19, UITheme.CAUTION, true)
	money.name = "Money"
	v.add_child(money)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_fill()
	Profile.changed.connect(_fill)


func _fill() -> void:
	(find_child("Money", true, false) as Label).text = Loc.t("profile.money", [Profile.som(Profile.money()),
			Profile.coins()]) + "   ·   " + Loc.t("profile.rank", [Profile.rank_name()])
	for c in _list.get_children():
		c.queue_free()
	if page == "shop":
		_fill_shop()
	else:
		_fill_profile()


func _row(icon: String, title: String, sub: String, right: Control) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.045), 16, 0, UITheme.LINE, 16))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(48, 48)
	ic.draw.connect(func() -> void: Icons.draw(ic, icon, Vector2(24, 24), 18.0, UITheme.TEXT))
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label(title, 21, UITheme.TEXT, true))
	var s := UITheme.label(sub, 16, UITheme.TEXT_DIM)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(s)
	h.add_child(tv)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	_list.add_child(p)


func _fill_shop() -> void:
	for id in Profile.TOOLS:
		var t: Dictionary = Profile.TOOLS[id]
		var price := int(t["price"])
		var right: Control
		if Profile.has_tool(id):
			right = UITheme.label(Loc.t("shop.owned"), 19, UITheme.GO, true)
		elif Profile.rank_index() < int(t["rank"]):
			right = UITheme.label(Loc.t("shop.locked", [Loc.t(str(Profile.RANKS[int(t["rank"])][0]))]), 17,
					UITheme.TEXT_FAINT)
		else:
			var b := UITheme.button("%s  ·  %s" % [Loc.t("shop.buy"), Profile.som(price)], 18, 54)
			b.disabled = not Profile.can_buy(id)
			var tool_id: String = id
			b.pressed.connect(func() -> void: Profile.buy(tool_id))
			right = b
		_row(str(t["icon"]), Loc.t("tool." + id), Loc.t("tool." + id + ".d"), right)


func _fill_profile() -> void:
	var st: Dictionary = Profile.data["stats"]
	var lines := [
		Loc.t("profile.rank", [Profile.rank_name()]),
		Loc.t("profile.xp", [Profile.xp(), Profile.xp_to_next()]),
		Loc.t("profile.honesty", [int(Profile.data["honesty"]), int(Profile.data["trust"])]),
		Loc.t("profile.stats", [int(st["shifts"]), int(st["stops"]), int(st["protocols"]), int(st["warnings"]),
				int(st["wrong"]), int(st["chases"]), int(st["escaped"]), int(st["bribes_refused"])]),
	]
	for l in lines:
		var lab := UITheme.label(str(l), 20, UITheme.TEXT)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(lab)
	# The ranks ladder.
	for i in Profile.RANKS.size():
		var r: Array = Profile.RANKS[i]
		var here := i == Profile.rank_index()
		var lab := UITheme.label("%s  —  %d  ·  %s" % [Loc.t(str(r[0])), int(r[1]), Profile.som(int(r[2]))], 18,
				UITheme.CAUTION if here else UITheme.TEXT_DIM, here)
		_list.add_child(lab)
