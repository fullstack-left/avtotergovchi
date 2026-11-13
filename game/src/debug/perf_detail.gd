extends RefCounted
## "--perf-detail" (with --perf): what one traffic car costs per physics tick,
## by the functions TrafficSystem._drive calls. Each function is called
## through Object.call (no compile-time tie to its signature: the traffic
## code may change) on the live cars, many times, and timed; the cost of one
## call times the calls per tick gives the share. _drive itself runs with
## dt = 0 (no movement). Prints PERF_DETAIL lines; missing functions are
## skipped.

const REPS := 40

## [function, args builder name]; the car dictionary is passed as `car`.
const TRAFFIC_CALLS := [
	["_bend_speed", ["car"]],
	["_player_gap", ["car"]],
	["_walker_gap", ["car"]],
	["_radar_ahead", ["car"]],
	["_place", ["car", 0.0]],
	["_update_lamps", ["car"]],
	["_path_point", ["car", 6.0]],
	["_seg_rural", ["seg"]],
	["_in_view", ["p"]],
	["_drive", ["i", "car", 0.0]],
]


static func traffic(ts: Node) -> void:
	if ts == null or not ("cars" in ts):
		return
	var cars: Array = ts.get("cars")
	var active: Array[int] = []
	for i in cars.size():
		if bool((cars[i] as Dictionary).get("active", false)):
			active.append(i)
	if active.is_empty():
		print("PERF_DETAIL traffic: no active cars")
		return
	var segs: Array = ts.get("_segs") if "_segs" in ts else []
	var parts := PackedStringArray()
	for c in TRAFFIC_CALLS:
		var fn: String = c[0]
		if not ts.has_method(fn):
			continue
		var total := 0
		var n := 0
		for i in active:
			var car: Dictionary = cars[i]
			var args := []
			for a: Variant in c[1]:
				match a:
					"car":
						args.append(car)
					"i":
						args.append(i)
					"seg":
						args.append(segs[int(car["seg"])] if not segs.is_empty() else {})
					"p":
						var np := car["node"] as Node3D
						args.append(Vector2(np.global_position.x, np.global_position.z))
					_:
						args.append(a)
			var t0 := Time.get_ticks_usec()
			for r in REPS:
				ts.callv(fn, args)
			total += Time.get_ticks_usec() - t0
			n += REPS
		parts.append("%s=%.1fus" % [fn, float(total) / maxi(n, 1)])
	print("PERF_DETAIL traffic active=%d per call: %s" % [active.size(), " ".join(parts)])


## The player's car, node by node: what it draws (visible instances, by
## surface; `x` = exterior-only layer, `i` = cockpit-only layer).
static func player_car(scene: Node, cam: Camera3D) -> void:
	var car := scene.get_node_or_null("Car") if scene else null
	if car == null or cam == null:
		return
	var parts := PackedStringArray()
	var total := 0
	for n in car.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree() or (gi.layers & cam.cull_mask) == 0 \
				or gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mesh: Mesh = (gi as MeshInstance3D).mesh if gi is MeshInstance3D else null
		var surf := mesh.get_surface_count() if mesh else 1
		total += surf
		var tag := "x" if gi.layers == (1 << 17) else ("i" if gi.layers == (1 << 16) else "")
		parts.append("%s%s=%d" % [gi.name, tag, surf])
	print("PERF_CAR draws=%d %s" % [total, " ".join(parts)])
