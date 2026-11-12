class_name VirtualStick
extends Control
## A thumb stick for walking on a touch screen: `value` is -1..1 on both
## axes (up is -y); pushed to the rim, the inspector runs.

signal moved(value: Vector2)

var value := Vector2.ZERO
var _touch := -1
var _centre := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t:
		if t.pressed and _touch < 0:
			_touch = t.index
			_set_from(t.position)
		elif not t.pressed and t.index == _touch:
			release_touch()
		accept_event()
		return
	var d := event as InputEventScreenDrag
	if d and d.index == _touch:
		_set_from(d.position)
		accept_event()
		return
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_touch = 99
			_set_from(mb.position)
		else:
			release_touch()
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm and _touch == 99:
		_set_from(mm.position)


func _set_from(p: Vector2) -> void:
	var r := size.x * 0.5
	var v := (p - size * 0.5) / (r * 0.8)
	value = v.limit_length(1.0)
	moved.emit(value)
	queue_redraw()


func release_touch() -> void:
	_touch = -1
	value = Vector2.ZERO
	moved.emit(value)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5
	draw_circle(c, r, Color(0.05, 0.07, 0.1, 0.45))
	draw_arc(c, r - 2.0, 0.0, TAU, 48, Color(1, 1, 1, 0.25), 3.0, true)
	draw_circle(c + value * r * 0.8, r * 0.36, Color(0.95, 0.96, 0.97, 0.75 if _touch >= 0 else 0.5))
