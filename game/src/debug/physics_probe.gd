class_name PhysicsProbe
extends Node
## Physics checks of the patrol car (patrol.gd creates it; nothing of it
## exists without one of its flags). Arguments after "--":
##   --physics-log          a PHYS line every 0.5 s: speed, peak |v_y|, peak
##                          |ω| (and its roll/pitch part), tilt, hull
##                          penetration, wheels on the ground, wheel gap
##   --test-collide=<kinds>[,kmh...]  drives the patrol car into real things of
##                          the town at each speed (default 20, 40, 70 km/h)
##                          and prints a COLLIDE line per run, then quits.
##                          Kinds (joined with "+", or "all"): car (rear end of
##                          a standing traffic car), car_side (into its side),
##                          car_moving (rear end of one driving at 25 km/h),
##                          pole (street lamp), sign, light (traffic light),
##                          tree, bench, planter, bin, wall (a facade, over the
##                          kerb and the sidewalk), kerb (square on), kerb30
##                          (at 30 degrees).
##   --test-drive           a scripted drive on the open ground (full throttle,
##                          a full stop, a steady turn): DRIVE lines to compare
##                          the physics at other tick and frame rates
##   --test-people[=kmh]    the patrol car driven along a sidewalk (through its
##                          posts: its body does not collide in this run) at
##                          15 km/h for 30 s among the walkers: PEOPLE lines
##                          count walker-ticks inside its footprint (must be 0)
##                          and the closest a walker came to its body
##   --physics-legacy       the patrol car and the traffic hits as before the
##                          2026-11-14 fixes (before / after numbers)
##   --no-physics-interp    physics interpolation off (to compare)
##   --fps-cap=N            Engine.max_fps for the run (after the game's own
##                          frame limit), to test 30 / 45 / 60 rendered fps
## The run-up: the car is put on the road square to its target, stands
## 0.8 s, then is held at the test speed (its velocity set every tick) until
## its bumper is 1 m from the target, and rolls into it without power.

const KINDS := ["car", "car_side", "car_moving", "pole", "sign", "light", "tree", "bench", "planter", "bin", "wall",
		"kerb", "kerb30"]
const SPEEDS := [20.0, 40.0, 70.0]
const WINDOW := 3.0
const MASK := 1 | 4
const NPC_KMH := 25.0

var patrol: Node3D
var car: Car
var traffic: TrafficSystem
var city: CityBuilder
var net: RoadNetwork
var _log := false
var _queue: Array = [] # [kind, kmh]
var _state := "load"
var _t := 0.0
var _cur := {}
var _targets := {} # kind -> target (the same one at every speed)
var _results: Array[String] = []
var _hull: CollisionShape3D
var _log_t := 0.0
var _peak := {}
var _drive := false
var _drive_rec := {}
var _fps_cap := -1
var _people := -1.0 # --test-people speed (km/h), < 0 off
var _pp := {}
var _ticks := false # --physics-ticks: a TICK line every tick of a collision run
var _cam_prev := Vector3.ZERO
var _cam_d1 := Vector3.ZERO
var _cam_n := 0
var _cam_j2 := 0.0
var _cam_jmax := 0.0
## The drawn car's acceleration frame to frame (from its interpolated
## position): smooth = the real one (a few m/s²); a car stepping with the
## physics ticks at another frame rate shows spikes of hundreds.
var _car_p := [Vector3.ZERO, Vector3.ZERO]
var _car_dt := 0.0
var _car_a2 := 0.0
var _car_amax := 0.0
var _car_n := 0


func setup(p_patrol: Node3D) -> bool:
	patrol = p_patrol
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--physics-log":
			_log = true
		elif a.begins_with("--test-collide="):
			_parse_collide(a.substr(15))
		elif a == "--physics-ticks":
			_ticks = true
		elif a == "--test-drive":
			_drive = true
		elif a.begins_with("--test-people"):
			_people = float(a.get_slice("=", 1)) if "=" in a else 15.0
		elif a == "--no-physics-interp":
			# Before / after for the frame-rate check: the drawn bodies step
			# with the physics ticks.
			patrol.get_tree().physics_interpolation = false
		elif a.begins_with("--fps-cap="):
			_fps_cap = int(a.substr(10))
	if not _log and _queue.is_empty() and not _drive and _fps_cap < 0 and _people < 0.0:
		return false
	name = "PhysicsProbe"
	car = patrol.get("car")
	traffic = patrol.get("traffic")
	city = patrol.get("city")
	net = patrol.get("net")
	_hull = car.get_node_or_null("Hull") as CollisionShape3D
	if "--physics-legacy" in args:
		# Before / after: the body as it was before 2026-11-14 (no swept
		# collision, default friction, traffic cars immovable).
		car.continuous_cd = false
		car.physics_material_override = null
		if car.body_entered.is_connected(traffic.on_player_contact):
			car.body_entered.disconnect(traffic.on_player_contact)
		var peds: Node = patrol.get("peds")
		if peds:
			peds.set("keep_clear", false)
	if _log:
		car.set_meta("physics_log", true)
	process_priority = 1000
	process_physics_priority = 1000 # after the patrol's own inputs
	if _fps_cap >= 0:
		(func() -> void: Engine.max_fps = _fps_cap).call_deferred()
	_reset_peaks()
	return true


func _parse_collide(spec: String) -> void:
	var parts := spec.split(",")
	var kinds: Array = KINDS if parts[0] == "all" else Array(parts[0].split("+"))
	var speeds: Array = []
	for k in range(1, parts.size()):
		speeds.append(float(parts[k]))
	if speeds.is_empty():
		speeds = SPEEDS
	for kind in kinds:
		for v in speeds:
			_queue.append([str(kind), float(v)])


# ------------------------------------------------------------------ measuring
func _reset_peaks() -> void:
	_peak = {"vy": 0.0, "w": 0.0, "w_rp": 0.0, "tilt": 0.0, "pen": 0.0, "rise": -INF, "air": 0.0,
			"gap_min": INF, "gap_max": -INF}


func _space() -> PhysicsDirectSpaceState3D:
	return car.get_world_3d().direct_space_state


## The deepest overlap (m) of the car's hull with the town and the traffic.
func penetration() -> float:
	if _hull == null or _hull.shape == null:
		return 0.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _hull.shape
	q.transform = _hull.global_transform
	q.collision_mask = MASK
	q.exclude = [car.get_rid()]
	q.margin = 0.0
	var pts := _space().collide_shape(q, 16)
	var d := 0.0
	for k in range(0, pts.size() - 1, 2):
		d = maxf(d, ((pts[k] as Vector3) - (pts[k + 1] as Vector3)).length())
	return d


## [lowest, highest] gap (m) between a wheel's bottom and the ground under it:
## below 0 the tyre is sunk in, above 0 it floats.
func wheel_gaps() -> Vector2:
	var r := car.get_wheel_radius()
	var xf := car.global_transform
	var lo := INF
	var hi := -INF
	for i in 4:
		var c := xf * car.get_wheel_position(i)
		var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 0.3, c - Vector3.UP * (r + 0.6), 1, [car.get_rid()])
		var hit := _space().intersect_ray(q)
		if hit.is_empty():
			continue
		var g := c.y - (hit["position"] as Vector3).y - r
		lo = minf(lo, g)
		hi = maxf(hi, g)
	return Vector2(lo, hi)


func _contacts() -> int:
	var n := 0
	for i in 4:
		if car.get_wheel_contact(i):
			n += 1
	return n


func _sample(dt: float) -> void:
	var v := car.linear_velocity
	var w := car.angular_velocity
	var up := car.global_transform.basis.y.normalized()
	_peak["vy"] = maxf(float(_peak["vy"]), absf(v.y))
	_peak["w"] = maxf(float(_peak["w"]), w.length())
	_peak["w_rp"] = maxf(float(_peak["w_rp"]), (w - up * w.dot(up)).length())
	_peak["tilt"] = maxf(float(_peak["tilt"]), rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
	_peak["pen"] = maxf(float(_peak["pen"]), penetration())
	_peak["rise"] = maxf(float(_peak["rise"]), car.global_position.y)
	if _contacts() == 0:
		_peak["air"] = float(_peak["air"]) + dt
	if up.y > 0.97 and absf(v.y) < 0.3:
		var g := wheel_gaps()
		if g.x < INF:
			_peak["gap_min"] = minf(float(_peak["gap_min"]), g.x)
			_peak["gap_max"] = maxf(float(_peak["gap_max"]), g.y)


func _physics_process(dt: float) -> void:
	if car == null:
		return
	if _log:
		_sample(dt)
		_log_t += dt
		if _log_t >= 0.5:
			_log_t = 0.0
			print("PHYS t=%.1f kmh=%.1f peak_vy=%.2f peak_w=%.2f w_rp=%.2f tilt=%.1f pen=%.3f wheels=%d gap=%s y=%.2f" % [
					Engine.get_physics_frames() / float(Engine.physics_ticks_per_second),
					car.linear_velocity.length() * 3.6, _peak["vy"], _peak["w"], _peak["w_rp"], _peak["tilt"],
					_peak["pen"], _contacts(), _gap_text(), car.global_position.y])
			if _queue.is_empty() and not _drive:
				_reset_peaks()
		_pull_check()
	if Loading.is_covering():
		return
	if not _queue.is_empty() or _state != "load":
		_collide_tick(dt)
	if _drive:
		_drive_tick(dt)
	if _people >= 0.0:
		_people_tick(dt)
	elif _log:
		_walker_vs_traffic()


## --physics-log: each traffic car that has just stopped for the patrol,
## how it stands: the ground under its four wheels (all at the road's level
## = on the ground and level; one on the kerb = tilted), and the gap from its
## right side to the kerb face (or to the shoulder's edge out of town).
var _pull_seen := {}


func _pull_check() -> void:
	if traffic == null:
		return
	for c in traffic.cars:
		if not c["active"] or str(c.get("mode", "")) != "stopped":
			continue
		var uid := int(c.get("uid", 0))
		if _pull_seen.has(uid):
			continue
		_pull_seen[uid] = true
		var node: Node3D = c["node"]
		var xf := node.global_transform
		var hw: float = c.get("half_w", 0.85)
		var wb: float = c.get("wb", 2.6)
		var ys: Array[String] = []
		var lo := INF
		var hi := -INF
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var wp := xf * Vector3(corner.x * (hw - 0.12), 0.0, corner.y * wb * 0.5)
			var gy := _ground_y(Vector2(wp.x, wp.z))
			lo = minf(lo, gy)
			hi = maxf(hi, gy)
			ys.append("%.3f" % gy)
		var right := xf.basis.x.normalized()
		var from := xf.origin + Vector3.UP * 0.07
		var q := PhysicsRayQueryParameters3D.create(from, from + right * 6.0, 1, [car.get_rid()])
		var hit := _space().intersect_ray(q)
		var kerb := "none"
		if not hit.is_empty():
			kerb = "%.2f" % ((hit["position"] as Vector3).distance_to(from) - hw)
		print("PULLCHECK uid=%d y=%.3f wheels_ground=[%s] level=%s kerb_gap=%s lat=%.2f" % [uid, xf.origin.y,
				", ".join(ys), "yes" if hi - lo < 0.02 and absf(hi - xf.origin.y) < 0.03 else "NO", kerb,
				float(c.get("lat", 0.0))])


func _gap_text() -> String:
	if float(_peak["gap_min"]) == INF:
		return "-"
	return "%.3f..%.3f" % [_peak["gap_min"], _peak["gap_max"]]


func _process(delta: float) -> void:
	if not _drive or car == null or delta <= 0.0:
		return
	# Camera smoothness: the second difference of the camera's offset from
	# the car's drawn (interpolated) position, frame to frame.
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var off := cam.global_position - car.get_global_transform_interpolated().origin
	var d1 := off - _cam_prev
	if _cam_n >= 2:
		var j := (d1 - _cam_d1).length()
		_cam_j2 += j * j
		_cam_jmax = maxf(_cam_jmax, j)
	_cam_prev = off
	_cam_d1 = d1
	_cam_n += 1
	var p := car.get_global_transform_interpolated().origin
	if _car_n >= 2 and str(_drive_rec.get("phase", "")) in ["accel", "brake", "cruise", "turn"]:
		var a: Vector3 = ((p - _car_p[0]) / delta - (_car_p[0] - _car_p[1]) / _car_dt) / ((delta + _car_dt) * 0.5)
		_car_a2 += a.length_squared()
		_car_amax = maxf(_car_amax, a.length())
	_car_p[1] = _car_p[0]
	_car_p[0] = p
	_car_dt = delta
	_car_n += 1


# ------------------------------------------------------------------ collisions
func _collide_tick(dt: float) -> void:
	_t += dt
	if _ticks and _state in ["run", "after"]:
		var lv := car.linear_velocity
		print("TICK %s t=%.3f kmh=%.1f vy=%.2f w=%.2f y=%.3f wheels=%d%d%d%d pen=%.3f bodies=%d" % [_state, _t,
				Vector2(lv.x, lv.z).length() * 3.6, lv.y, car.angular_velocity.length(), car.global_position.y,
				int(car.get_wheel_contact(0)), int(car.get_wheel_contact(1)), int(car.get_wheel_contact(2)),
				int(car.get_wheel_contact(3)), penetration(), car.get_colliding_bodies().size()])
	match _state:
		"load":
			if _t < 1.0:
				return
			_next()
		"settle":
			car.throttle = 0.0
			car.brake = 1.0
			car.steering_wheel = 0.0
			if _t >= 0.8:
				_state = "run"
				_t = 0.0
				_reset_peaks()
				if _cur.has("traffic_i") and str(_cur["kind"]) == "car_moving":
					# It drives off at 25 km/h; the patrol car closes in at
					# 25 + the test speed.
					var c: Dictionary = traffic.cars[int(_cur["traffic_i"])]
					c["mode"] = "drive"
					c["v"] = NPC_KMH / 3.6
					c["speeder"] = false
					c["drive"] = (NPC_KMH / 3.6) / maxf(float(traffic._segs[int(c["seg"])]["flow"]), 1.0)
		"run":
			_run_tick(dt)
		"after":
			_after_tick(dt)


func _next() -> void:
	if _queue.is_empty():
		print("COLLIDE_SUMMARY runs=%d" % _results.size())
		for r in _results:
			print("  " + r)
		get_tree().quit()
		return
	var job: Array = _queue.pop_front()
	var kind: String = job[0]
	var tg: Dictionary = _targets.get(kind, {})
	if tg.is_empty():
		tg = _find_target(kind)
		_targets[kind] = tg
	if tg.is_empty():
		var line := "COLLIDE kind=%s kmh=%.0f no_target" % [kind, job[1]]
		print(line)
		_results.append(line)
		_t = 0.0
		_state = "load"
		return
	_cur = tg.duplicate()
	_cur["kmh"] = float(job[1])
	if kind.begins_with("car"):
		var i := _stage_traffic(int(tg["lane"]), float(tg["s"]))
		if i < 0:
			var line := "COLLIDE kind=%s kmh=%.0f no_traffic_slot" % [kind, job[1]]
			print(line)
			_results.append(line)
			_state = "load"
			_t = 0.0
			return
		_cur["traffic_i"] = i
		_cur["traffic_p0"] = (traffic.cars[i]["node"] as Node3D).global_position
	var start: Vector2 = _cur["start"]
	var n: Vector2 = _cur["n"]
	if kind == "car_moving":
		start -= n * 12.0 # it drives off when the run starts: room to catch it
		_cur["start"] = start
	var gy := _ground_y(start)
	car.teleport(Transform3D(Basis.looking_at(Vector3(n.x, 0.0, n.y)), Vector3(start.x, gy + 0.35, start.y)), true)
	car.handbrake = 0.0
	if car.is_automatic():
		car.request_gear(AvtoGear.DRIVE)
	_state = "settle"
	_t = 0.0


func _run_tick(_dt: float) -> void:
	var n: Vector2 = _cur["n"]
	var T: Vector2 = _target_point()
	var p := Vector2(car.global_position.x, car.global_position.z)
	var kind: String = _cur["kind"]
	var kerb := kind.begins_with("kerb")
	# Distance from the bumper (a kerb: the front wheels) to the target.
	var lead := (-car.get_wheel_mount(0).z) if kerb else car.body_front
	var dist := (T - p).dot(n) - lead - float(_cur["r"])
	var v: float = float(_cur["kmh"]) / 3.6
	if kind == "car_moving":
		v += NPC_KMH / 3.6
	car.steering_wheel = 0.0
	car.throttle = 0.0
	car.brake = 0.0
	if not _cur.get("released", false):
		if dist > 1.0:
			var lv := car.linear_velocity
			car.linear_velocity = Vector3(n.x * v, lv.y, n.y * v)
			car.angular_velocity = Vector3.ZERO
		else:
			_cur["released"] = true
	var hv := Vector2(car.linear_velocity.x, car.linear_velocity.z).dot(n)
	_sample(_dt)
	var hit := false
	if kerb:
		hit = dist <= 0.0
	else:
		hit = car.get_colliding_bodies().size() > 0 or penetration() > 0.005
	if hit:
		_cur["impact_kmh"] = float(_cur.get("last_v", hv)) * 3.6
		_cur["impact_p"] = p
		_cur["rebound"] = 0.0
		_state = "after"
		_t = 0.0
		_reset_peaks()
		_cur["y0"] = car.global_position.y
		return
	_cur["last_v"] = hv
	if _t > 9.0:
		_finish(true)


func _target_point() -> Vector2:
	if _cur.has("traffic_i"):
		var node: Node3D = traffic.cars[int(_cur["traffic_i"])]["node"]
		var c: Dictionary = traffic.cars[int(_cur["traffic_i"])]
		var n: Vector2 = _cur["n"]
		var p := Vector2(node.global_position.x, node.global_position.z)
		if str(_cur["kind"]) == "car_side":
			return p
		# The rear bumper of the car ahead (the node sits midway between its axles).
		return p - n * (float(c["half_len"]) - float(_cur["r"]))
	return _cur["T"]


func _after_tick(dt: float) -> void:
	var n: Vector2 = _cur["n"]
	car.steering_wheel = 0.0
	car.throttle = 0.0
	car.brake = 1.0 if _t > (0.6 if str(_cur["kind"]).begins_with("kerb") else 1.2) else 0.0
	_sample(dt)
	var hv := Vector2(car.linear_velocity.x, car.linear_velocity.z).dot(n)
	_cur["rebound"] = minf(float(_cur["rebound"]), hv)
	if _t >= WINDOW:
		_finish(false)


func _finish(no_contact: bool) -> void:
	var kind: String = _cur["kind"]
	var n: Vector2 = _cur["n"]
	var p := Vector2(car.global_position.x, car.global_position.z)
	var T := _target_point()
	var line := ""
	if no_contact:
		line = "COLLIDE kind=%s kmh=%.0f NO_CONTACT (drove through or past) past=%.1f m" % [kind, _cur["kmh"],
				(p - T).dot(n)]
	else:
		var up := car.global_transform.basis.y
		var past := (p - T).dot(n) - float(_cur["r"]) + car.body_rear
		var through := past > 0.3 and not kind.begins_with("kerb") and not kind in ["car_moving"]
		line = "COLLIDE kind=%s kmh=%.0f impact=%.1f peak_vy=%.2f peak_w=%.2f w_rp=%.2f tilt=%.1f rise=%.2f pen=%.3f air=%.2f rebound=%.1f end=%.1f through=%s flipped=%s gap=%s" % [
				kind, _cur["kmh"], _cur["impact_kmh"], _peak["vy"], _peak["w"], _peak["w_rp"], _peak["tilt"],
				float(_peak["rise"]) - float(_cur["y0"]), _peak["pen"], _peak["air"], -float(_cur["rebound"]) * 3.6,
				car.linear_velocity.length() * 3.6, "YES" if through else "no", "YES" if up.y < 0.5 else "no",
				_gap_text()]
	if _cur.has("traffic_i"):
		var i := int(_cur["traffic_i"])
		var c: Dictionary = traffic.cars[i]
		var node: Node3D = c["node"]
		var moved := node.global_position.distance_to(_cur["traffic_p0"])
		line += " npc_moved=%.2f npc_kmh=%.1f npc_mode=%s" % [moved, float(c["v"]) * 3.6, str(c["mode"])]
		traffic.release(i)
		c["tracked"] = false
		traffic._despawn(i)
	print(line)
	_results.append(line)
	car.linear_velocity = Vector3.ZERO
	_state = "load"
	_t = 0.5


# ------------------------------------------------------------------ targets
func _ground_y(p: Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 4.0, p.y), Vector3(p.x, -2.0, p.y), 1, [car.get_rid()])
	var hit := _space().intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0


## First thing a ray at height y from a to b hits: distance (INF none).
func _ray_dist(a: Vector2, b: Vector2, y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), MASK, [car.get_rid()])
	var hit := _space().intersect_ray(q)
	if hit.is_empty():
		return INF
	var hp: Vector3 = hit["position"]
	return Vector2(hp.x, hp.z).distance_to(a)


## The longest straight run-up (m, 0 = none) on the road square to the target
## T along n: the car's footprint on the carriageway at the start, nothing in
## the way to the target (up to `clear_to` past T for kerbs).
func _run_up(T: Vector2, n: Vector2, r: float, kerb := false, max_r := 16.0) -> float:
	var side := Vector2(-n.y, n.x)
	var R := max_r
	while R >= 5.0:
		var s := T - n * R
		var ok := true
		for probe: Vector2 in [s, s + n * car.body_front, s - n * car.body_rear, s + side * 0.9, s - side * 0.9]:
			if _ground_y(probe) > 0.06:
				ok = false
				break
		if ok:
			for off: float in [0.0, 0.75, -0.75]:
				var a := s + side * off
				var reach := R - r - 0.4 if not kerb else R + 2.5
				var d := _ray_dist(a, a + n * (R + 3.0), 0.55)
				if d < reach:
					ok = false
					break
		if ok:
			return R
		R -= 0.5
	return 0.0


func _near_spawn() -> Vector2:
	return Vector2(car.global_position.x, car.global_position.z)


func _town_lanes(min_len: float, outer_only: bool, min_count := 1) -> Array[int]:
	var out: Array[int] = []
	for l in net.lanes_near(_near_spawn(), 900.0):
		var ln: Dictionary = net.lanes[l]
		if net.is_rural_edge(int(ln["edge"])) or float(ln["length"]) < min_len or int(ln["count"]) < min_count:
			continue
		if outer_only and int(ln["index"]) != int(ln["count"]) - 1:
			continue
		out.append(l)
	var me := _near_spawn()
	out.sort_custom(func(a: int, b: int) -> bool:
		return _lane_mid(a).distance_to(me) < _lane_mid(b).distance_to(me))
	return out


func _lane_at(l: int, s: float) -> Array:
	var pts: PackedVector2Array = net.lanes[l]["pts"]
	var acc := 0.0
	for k in range(1, pts.size()):
		var seg := pts[k - 1].distance_to(pts[k])
		if acc + seg >= s or k == pts.size() - 1:
			var t := clampf((s - acc) / maxf(seg, 0.001), 0.0, 1.0)
			return [pts[k - 1].lerp(pts[k], t), (pts[k] - pts[k - 1]).normalized()]
		acc += seg
	return [pts[0], Vector2.RIGHT]


func _lane_mid(l: int) -> Vector2:
	return _lane_at(l, float(net.lanes[l]["length"]) * 0.5)[0]


## How straight a lane is between s0 and s1 (largest heading change, rad).
func _bend(l: int, s0: float, s1: float) -> float:
	var d0: Vector2 = _lane_at(l, s0)[1]
	var worst := 0.0
	var s := s0
	while s <= s1:
		worst = maxf(worst, absf(d0.angle_to(_lane_at(l, s)[1])))
		s += 3.0
	return worst


## The nearest lane point to p: [point, direction].
func _nearest_lane(p: Vector2) -> Array:
	var best := INF
	var out: Array = []
	for l in net.lanes_near(p, 30.0):
		var pts: PackedVector2Array = net.lanes[l]["pts"]
		for k in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[k - 1], pts[k])
			var d := q.distance_to(p)
			if d < best:
				best = d
				out = [q, (pts[k] - pts[k - 1]).normalized()]
	return out


## A point target (pole, sign, tree, prop): approached square from the road.
func _point_target(kind: String, cands: Array, r: float) -> Dictionary:
	var me := _near_spawn()
	cands.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(me) < b.distance_to(me))
	for T: Vector2 in cands.slice(0, 60):
		var nl := _nearest_lane(T)
		if nl.is_empty():
			continue
		var n := (T - (nl[0] as Vector2)).normalized()
		if n == Vector2.ZERO:
			continue
		var R := _run_up(T, n, r)
		if R >= 6.0:
			return {"kind": kind, "T": T, "n": n, "r": r, "start": T - n * R, "run": R}
	return {}


func _find_target(kind: String) -> Dictionary:
	match kind:
		"car", "car_moving":
			for l in _town_lanes(90.0, true):
				var L := float(net.lanes[l]["length"])
				var s := L * 0.55
				if _bend(l, s - 40.0, s + 5.0) > 0.05:
					continue
				var at: Array = _lane_at(l, s - 24.0)
				return {"kind": kind, "lane": l, "s": s, "n": at[1], "r": 0.0, "start": at[0], "run": 24.0}
		"car_side":
			for l in _town_lanes(60.0, true, 2):
				var L := float(net.lanes[l]["length"])
				var s := L * 0.5
				var at: Array = _lane_at(l, s)
				var d: Vector2 = at[1]
				var right := Vector2(-d.y, d.x)
				var R := _run_up(at[0], right, 0.95, false, 13.0)
				if R >= 6.0:
					return {"kind": kind, "lane": l, "s": s, "n": right, "r": 0.95,
							"start": (at[0] as Vector2) - right * R, "run": R}
		"pole":
			var c: Array = []
			for lh in city.lamp_heads:
				var h: Vector3 = lh[0]
				var dir: Vector2 = lh[1]
				c.append(Vector2(h.x, h.z) - dir * CityBuilder.LAMP_REACH)
			return _point_target(kind, c, 0.12)
		"sign", "light":
			var c: Array = []
			for n in get_tree().get_nodes_in_group("obstacle"):
				var sb := n as StaticBody3D
				if sb == null or (kind == "light") != (sb is TrafficLight):
					continue
				if kind == "sign" and not String(sb.name).begins_with("Sign_"):
					continue
				c.append(Vector2(sb.global_position.x, sb.global_position.z))
			return _point_target(kind, c, 0.1 if kind == "light" else 0.055)
		"tree":
			var c: Array = []
			for k in ["chinor", "tut", "terak"]:
				for v: Vector3 in city._trees.get(k, []):
					if absf(v.y - CityBuilder.KERB_H) < 0.01:
						c.append(Vector2(v.x, v.z))
			return _point_target(kind, c, 0.2)
		"bench", "planter", "bin":
			var c: Array = []
			for pr in city.get("props") if city.get("props") != null else []:
				if str(pr[0]) == kind:
					c.append(pr[1])
			return _point_target(kind, c, {"bench": 0.3, "planter": 0.45, "bin": 0.22}[kind])
		"wall":
			for l in _town_lanes(40.0, true):
				var at: Array = _lane_at(l, float(net.lanes[l]["length"]) * 0.5)
				var P: Vector2 = at[0]
				var d: Vector2 = at[1]
				var right := Vector2(-d.y, d.x)
				var q := PhysicsRayQueryParameters3D.create(Vector3(P.x, 1.0, P.y), Vector3(P.x + right.x * 22.0, 1.0,
						P.y + right.y * 22.0), MASK, [car.get_rid()])
				var hit := _space().intersect_ray(q)
				if hit.is_empty() or (hit["normal"] as Vector3).dot(Vector3(-right.x, 0, -right.y)) < 0.95:
					continue
				var hp: Vector3 = hit["position"]
				var T := Vector2(hp.x, hp.z)
				var dist := T.distance_to(P)
				if dist < 5.0 or dist > 16.0:
					continue
				var same := true
				for off: float in [0.8, -0.8]:
					var a := P + d * off
					if absf(_ray_dist(a, a + right * 22.0, 1.0) - dist) > 0.3:
						same = false
				if not same:
					continue
				# Run-up from the road's far side towards the facade.
				var R := dist
				while R < dist + 12.0:
					var s := T - right * (R + 0.5)
					if _ground_y(s) > 0.06 or _ground_y(s - right * car.body_rear) > 0.06:
						break
					R += 0.5
				if R - dist < 1.0 and dist < 7.0:
					continue
				return {"kind": kind, "T": T, "n": right, "r": 0.0, "start": T - right * R, "run": R}
		"kerb", "kerb30":
			for l in _town_lanes(50.0, true):
				var at: Array = _lane_at(l, float(net.lanes[l]["length"]) * 0.5)
				var P: Vector2 = at[0]
				var d: Vector2 = at[1]
				var right := Vector2(-d.y, d.x)
				var k := 0.0
				while k < 9.0 and _ground_y(P + right * k) < 0.07:
					k += 0.1
				if k >= 9.0:
					continue
				var T := P + right * (k - 0.05)
				# Square on, or at 30 degrees to the kerb line.
				var n := right if kind == "kerb" else (d * cos(deg_to_rad(30.0)) + right * sin(deg_to_rad(30.0))).normalized()
				var R := _run_up(T, n, 0.0, true, 16.0 if kind == "kerb30" else 9.0)
				if R >= 5.0:
					return {"kind": kind, "T": T, "n": n, "r": 0.0, "start": T - n * R, "run": R,
							"kerb_line": d}
	return {}


## A traffic car standing on lane l at s (tracked: never taken off the road).
func _stage_traffic(lane: int, s: float) -> int:
	var director: Node = patrol.get("director")
	var slots: Array[int] = director.call("_free_slots")
	for i in slots:
		if (traffic.cars[i].get("opt", {}) as Dictionary).get("keep_right", false):
			continue # a car, not a bus or a lorry
		if not traffic.stage_car(i, lane, s, 0.0):
			continue
		var c: Dictionary = traffic.cars[i]
		c["mode"] = "stopped"
		c["tracked"] = true
		c["lat"] = 0.0
		c["lat_target"] = 0.0
		c["v"] = 0.0
		return i
	return -1


# ------------------------------------------------------------------ the drive
## Full throttle 8 s, full brake to a stop, then 40 km/h and a 90° steering
## wheel for 4 s: DRIVE lines (speeds, distances, the turn's yaw rate).
func _drive_tick(dt: float) -> void:
	var r := _drive_rec
	if r.is_empty():
		r["phase"] = "place"
		r["t"] = 0.0
	r["t"] = float(r["t"]) + dt
	var t: float = r["t"]
	match str(r["phase"]):
		"place":
			# The open ground beyond the town (the big flat plane), heading +x.
			var p := net.bounds.position - Vector2(450.0, 450.0)
			car.teleport(Transform3D(Basis.looking_at(Vector3(1, 0, 0)), Vector3(p.x, 0.35, p.y)), true)
			if car.is_automatic():
				car.request_gear(AvtoGear.DRIVE)
			r["phase"] = "settle"
			r["t"] = 0.0
		"settle":
			car.brake = 1.0
			car.throttle = 0.0
			if t > 1.5:
				r["phase"] = "accel"
				r["t"] = 0.0
				r["x0"] = car.global_position
		"accel":
			car.brake = 0.0
			car.throttle = 1.0
			car.steering_wheel = 0.0
			for mark in [2.0, 4.0, 6.0, 8.0]:
				if t >= mark and not r.has("a%d" % int(mark)):
					r["a%d" % int(mark)] = [car.linear_velocity.length() * 3.6,
							car.global_position.distance_to(r["x0"])]
			if t >= 8.0:
				r["phase"] = "brake"
				r["t"] = 0.0
				r["xb"] = car.global_position
				r["vb"] = car.linear_velocity.length() * 3.6
		"brake":
			car.throttle = 0.0
			car.brake = 1.0
			if car.linear_velocity.length() < 0.1 or t > 10.0:
				r["brake_d"] = car.global_position.distance_to(r["xb"])
				r["brake_t"] = t
				r["phase"] = "cruise"
				r["t"] = 0.0
		"cruise":
			car.brake = 0.0
			var kmh := car.linear_velocity.length() * 3.6
			car.throttle = clampf((40.0 - kmh) * 0.08, 0.0, 1.0)
			if t > 8.0:
				r["phase"] = "turn"
				r["t"] = 0.0
				r["yaw0"] = car.global_rotation.y
		"turn":
			var kmh := car.linear_velocity.length() * 3.6
			car.throttle = clampf((40.0 - kmh) * 0.08, 0.0, 1.0)
			car.steering_wheel = 90.0
			if t > 2.0:
				r["yawrate"] = float(r.get("yawrate", 0.0)) + absf(car.angular_velocity.y) * dt
				r["lat_acc"] = float(r.get("lat_acc", 0.0)) + absf(car.angular_velocity.y) * car.linear_velocity.length() * dt
			if t > 4.0:
				r["phase"] = "done"
				var a2: Array = r["a2"]
				var a4: Array = r["a4"]
				var a6: Array = r["a6"]
				var a8: Array = r["a8"]
				print("DRIVE hz=%d fps_cap=%d accel kmh@2/4/6/8s=%.2f/%.2f/%.2f/%.2f dist@8s=%.2f brake_from=%.2f brake_d=%.2f brake_t=%.2f turn40 yawrate=%.4f lat_acc=%.3f cam_jitter_rms=%.5f cam_jitter_max=%.5f drawn_acc_rms=%.2f drawn_acc_max=%.1f frames=%d" % [
						Engine.physics_ticks_per_second, Engine.max_fps, a2[0], a4[0], a6[0], a8[0], a8[1], r["vb"],
						r["brake_d"], r["brake_t"], float(r["yawrate"]) / 2.0, float(r["lat_acc"]) / 2.0,
						sqrt(_cam_j2 / maxf(_cam_n - 2, 1)), _cam_jmax, sqrt(_car_a2 / maxf(_car_n - 2, 1)), _car_amax,
						_cam_n])
				get_tree().quit()


# ------------------------------------------------------------------ people
## --test-people: along the sidewalk loop nearest the start, held at the
## speed and turned along the loop by its velocity (no steering: the test
## is about the people, not the driving).
func _people_tick(dt: float) -> void:
	var peds: PedestrianSystem = patrol.get("peds")
	if peds == null or peds._loops.is_empty():
		return
	var r := _pp
	if r.is_empty():
		r["t"] = 0.0
		r["phase"] = "wait"
	r["t"] = float(r["t"]) + dt
	match str(r["phase"]):
		"wait":
			if float(r["t"]) < 2.0:
				return
			var me := _near_spawn()
			var best := -1
			var bd := INF
			for li in peds._loops.size():
				var L: Dictionary = peds._loops[li]
				if float(L["len"]) < 200.0:
					continue
				var q: Array = peds._loop_point(li, 0.0)
				var d := (q[0] as Vector2).distance_to(me)
				if d < bd:
					bd = d
					best = li
			if best < 0:
				print("PEOPLE no sidewalk loop")
				get_tree().quit()
				return
			r["loop"] = best
			r["s"] = 0.0
			var q: Array = peds._loop_point(best, 0.0)
			var at: Vector2 = q[0]
			var tn: Vector2 = q[1]
			car.collision_mask = 0 # through the posts and trees of the sidewalk
			car.teleport(Transform3D(Basis.looking_at(Vector3(tn.x, 0, tn.y)), Vector3(at.x, 0.5, at.y)), true)
			r["phase"] = "drive"
			r["t"] = 0.0
			r["inside"] = 0
			r["near"] = 0
			r["min"] = INF
			r["dist"] = 0.0
			r["seen"] = {}
		"drive":
			var li: int = r["loop"]
			var v := _people / 3.6
			var p := _near_spawn()
			var s := float(r["s"])
			# Follow the loop: s moves with the car (its nearest point ahead).
			var q: Array = peds._loop_point(li, s)
			while (p - (q[0] as Vector2)).dot(q[1]) > 0.0:
				s += 0.5
				q = peds._loop_point(li, s)
			r["s"] = s
			var aim: Vector2 = (peds._loop_point(li, s + 4.0) as Array)[0]
			var dir := (aim - p).normalized()
			var lv := car.linear_velocity
			car.linear_velocity = Vector3(dir.x * v, lv.y, dir.y * v)
			var f3 := -car.global_transform.basis.z
			var fwd := Vector2(f3.x, f3.z).normalized()
			car.angular_velocity = Vector3(0, clampf(-fwd.angle_to(dir) * 4.0, -2.0, 2.0), 0)
			car.throttle = 0.0
			car.brake = 0.0
			r["dist"] = float(r["dist"]) + v * dt
			# Walkers against the car's body (its footprint, no margin).
			var c := p + fwd * (car.body_front - car.body_rear) * 0.5
			var side := Vector2(-fwd.y, fwd.x)
			var hl := (car.body_front + car.body_rear) * 0.5
			var hw := car.body_half_width
			for wi in peds._walkers.size():
				var w: Dictionary = peds._walkers[wi]
				if not w["active"]:
					continue
				var rel: Vector2 = (w["pos"] as Vector2) - c
				if rel.length_squared() > 400.0:
					continue
				var ex := absf(rel.dot(side)) - hw
				var ez := absf(rel.dot(fwd)) - hl
				var clear := maxf(ex, ez) if (ex > 0.0 or ez > 0.0) else maxf(ex, ez)
				if ex > 0.0 and ez > 0.0:
					clear = Vector2(ex, ez).length()
				if clear < 3.0:
					(r["seen"] as Dictionary)[wi] = true
					r["min"] = minf(float(r["min"]), clear)
				if ex < 0.0 and ez < 0.0:
					r["inside"] = int(r["inside"]) + 1
			if int(r["t"] / 5.0) != int((float(r["t"]) - dt) / 5.0) or float(r["t"]) >= 30.0:
				print("PEOPLE t=%.0f kmh=%.0f drove=%.0f m walkers_within_3m=%d inside_ticks=%d min_clearance=%.2f m active=%d" % [
						float(r["t"]), _people, r["dist"], (r["seen"] as Dictionary).size(), r["inside"], r["min"],
						peds._walkers.filter(func(x: Dictionary) -> bool: return x["active"]).size()])
			if float(r["t"]) >= 30.0:
				get_tree().quit()


## --physics-log with the inspector on foot: he never stands inside a
## traffic car (WALKER_IN lines, with the car's speed).
func _walker_vs_traffic() -> void:
	var director: Node = patrol.get("director")
	if director == null or not director.get("on_foot") or traffic == null:
		return
	var wk: Node3D = director.get("walker")
	var wp := Vector2(wk.global_position.x, wk.global_position.z)
	for c in traffic.cars:
		if not c["active"]:
			continue
		var node: Node3D = c["node"]
		var xf := node.global_transform
		var rel := xf.affine_inverse() * wk.global_position
		var half_len: float = c["half_len"]
		if absf(rel.x) < float(c.get("half_w", 0.9)) + 0.1 and absf(rel.z) < half_len + 0.1:
			print("WALKER_IN uid=%d mode=%s kmh=%.1f at (%.1f, %.1f)" % [int(c["uid"]), str(c["mode"]),
					float(c["v"]) * 3.6, wp.x, wp.y])
