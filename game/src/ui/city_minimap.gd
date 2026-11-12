class_name CityMinimap
extends Control
## The patrol car's map: the streets round the car, turned so that the car
## always points up, with the traffic signals' junctions, the other cars and
## the car itself. Drawn as vectors every frame (a hundred lines: cheap).

const RANGE := 170.0 # metres from the centre to the edge of the map

var net: RoadNetwork
var car: Car
var traffic: TrafficSystem
var _round := true


func setup(p_net: RoadNetwork, p_car: Car, p_traffic: TrafficSystem) -> void:
	net = p_net
	car = p_car
	traffic = p_traffic
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if net == null or car == null:
		return
	var sz := size
	var c := sz * 0.5
	var r := minf(sz.x, sz.y) * 0.5
	draw_circle(c, r, Color(0.05, 0.07, 0.1, 0.82))
	var scale := r / RANGE
	var p := Vector2(car.global_position.x, car.global_position.z)
	var f := -car.global_transform.basis.z
	var heading := atan2(f.z, f.x)
	# World -> map: centred on the car, the car's heading up.
	var rot := -PI * 0.5 - heading
	var to_map := func(w: Vector2) -> Vector2:
		return c + (w - p).rotated(rot) * scale
	for e in net.edges:
		var a: Vector2 = to_map.call(e["pa"])
		var b: Vector2 = to_map.call(e["pb"])
		if a.distance_to(c) > r * 1.6 and b.distance_to(c) > r * 1.6 and Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) > r:
			continue
		var w := maxf(2.0, float(e["half"]) * 2.0 * scale)
		var col := Color(0.42, 0.46, 0.52) if e["type"] == "avenue" else Color(0.3, 0.34, 0.4)
		draw_line(a, b, col, w, true)
	if traffic:
		for tc in traffic.cars:
			if not tc["active"]:
				continue
			var n: Node3D = tc["node"]
			var q: Vector2 = to_map.call(Vector2(n.global_position.x, n.global_position.z))
			if q.distance_to(c) < r - 3.0:
				draw_circle(q, 2.6, Color(0.85, 0.88, 0.92, 0.9))
	if traffic and traffic.signals:
		for nid in traffic.signals.junctions:
			var q: Vector2 = to_map.call(net.nodes[nid]["p"])
			if q.distance_to(c) < r - 4.0:
				draw_circle(q, 3.2, UITheme.CAUTION)
	# The car: an arrow pointing up.
	var s := 8.0
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 1.3), c + Vector2(s, s), c + Vector2(0, s * 0.45),
			c + Vector2(-s, s)]), UITheme.INFO.lightened(0.2))
	draw_arc(c, r - 1.0, 0, TAU, 64, Color(1, 1, 1, 0.18), 2.0, true)
	# North marker on the rim.
	var north := (Vector2(0, -1)).rotated(rot)
	draw_string(UITheme.bold(), c + north * (r - 12.0) + Vector2(-5, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color(1, 1, 1, 0.7))
