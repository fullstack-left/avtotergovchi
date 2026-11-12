class_name PedestrianSystem
extends Node3D
## The people of the town and the villages:
##   * walkers on the sidewalks round the blocks (CityBuilder.walk_loops),
##     who now and then cross at a zebra: with the lights where there are
##     lights (when the cars of that road have red), elsewhere when no car
##     is close; the cars give way to them (TrafficSystem.walkers);
##   * people standing about (CityBuilder.people): at the bus stops, the
##     inspectors at the post.
## Like the traffic, the walkers are a pool round the player: they appear
## out of sight and go beyond ~170 m. All of them are one MultiMesh per
## body kind (PersonKit): three draws for the crowd.

const SIDEWALK_Y := 0.15
const SPAWN_MIN := 35.0
const SPAWN_MAX := 140.0
const DESPAWN := 175.0
const CROSS_CHANCE := 0.35
const KINDS := ["man", "woman", "elder"]

var city: CityBuilder
var net: RoadNetwork
var signals: SignalController
var traffic: TrafficSystem
var camera: Camera3D
var focus: Node3D
## Positions (Vector2) of the people on the road now: the cars stop for them.
var on_road: PackedVector2Array = []
var _rng := RandomNumberGenerator.new()
var _loops: Array = [] # {pts, cum, len}
var _loop_grid := {} # Vector2i (100 m) -> Array of loop indices
var _cross_at: Array = [] # per loop: Array of [s, crossing index, end (0 a, 1 b)]
var _walkers: Array = []
var _mm := {} # kind -> MultiMesh
var _range := 120.0
var _ends := {} # crossing index -> [[loop, s] at a, [loop, s] at b]


func setup(p_city: CityBuilder, p_traffic: TrafficSystem, p_camera: Camera3D, p_focus: Node3D, quality: int) -> void:
	name = "Pedestrians"
	city = p_city
	net = city.net
	signals = city.signals
	traffic = p_traffic
	camera = p_camera
	focus = p_focus
	_rng.randomize()
	var mobile := Settings.is_mobile()
	var count: int = [14, 24, 36][clampi(quality, 0, 2)]
	if mobile:
		count = [8, 12, 18][clampi(quality, 0, 2)]
	count = roundi(count * [0.5, 1.0, 1.5][clampi(int(Settings.get_value("people_density")), 0, 2)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--people="):
			count = int(arg.substr(9))
	_range = 120.0 if not mobile else 85.0
	_build_paths()
	for kind in KINDS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = PersonKit.mesh(kind)
		mm.instance_count = count
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Crowd_" + kind
		mmi.multimesh = mm
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.material_override = PersonKit.crowd_material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 1 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm[kind] = mm
	for i in count:
		var kind: String = KINDS[0 if _rng.randf() < 0.45 else (1 if _rng.randf() < 0.75 else 2)]
		var child := kind != "elder" and _rng.randf() < 0.12
		_walkers.append({"active": false, "kind": kind, "look": PersonKit.look(_rng, kind), "phase": _rng.randf(),
				"scale": _rng.randf_range(0.66, 0.74) if child else _rng.randf_range(0.94, 1.06),
				"speed": _rng.randf_range(1.15, 1.5) * (0.8 if kind == "elder" else 1.0)})
	_place_standing()
	for i in _walkers.size():
		_spawn(i, true)


func _build_paths() -> void:
	for pts: PackedVector2Array in city.walk_loops:
		if pts.size() < 3:
			continue
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size() + 1):
			cum.append(cum[i - 1] + pts[i - 1].distance_to(pts[i % pts.size()]))
		var li := _loops.size()
		_loops.append({"pts": pts, "cum": cum, "len": cum[cum.size() - 1]})
		_cross_at.append([])
		var seen := {}
		for p in pts:
			var c := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
			if not seen.has(c):
				seen[c] = true
				if not _loop_grid.has(c):
					_loop_grid[c] = []
				(_loop_grid[c] as Array).append(li)
	# Each crosswalk's ends onto the nearest sidewalk loops.
	for ci in city.crossings.size():
		var cr: Dictionary = city.crossings[ci]
		var ends: Array = []
		for k in 2:
			var p: Vector2 = cr["a"] if k == 0 else cr["b"]
			var near := _nearest_on_loops(p, 6.0)
			ends.append(near)
			if not near.is_empty():
				(_cross_at[int(near[0])] as Array).append([float(near[1]), ci, k])
		_ends[ci] = ends


## [loop, s] of the loop point nearest p within max_d, or [].
func _nearest_on_loops(p: Vector2, max_d: float) -> Array:
	var best: Array = []
	var bd := max_d
	var c := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for li in _loop_grid.get(c + Vector2i(dx, dy), []):
				var L: Dictionary = _loops[li]
				var pts: PackedVector2Array = L["pts"]
				var cum: PackedFloat32Array = L["cum"]
				for i in pts.size():
					var a := pts[i]
					var b := pts[(i + 1) % pts.size()]
					var q := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := q.distance_to(p)
					if d < bd:
						bd = d
						best = [li, cum[i] + a.distance_to(q)]
	return best


func _loop_point(li: int, s: float) -> Array:
	var L: Dictionary = _loops[li]
	var pts: PackedVector2Array = L["pts"]
	var cum: PackedFloat32Array = L["cum"]
	s = fposmod(s, float(L["len"]))
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var a := pts[lo % pts.size()]
	var b := pts[(lo + 1) % pts.size()]
	var seg := maxf(cum[lo + 1] - cum[lo], 0.001)
	return [a.lerp(b, (s - cum[lo]) / seg), (b - a) / seg]


# ------------------------------------------------------------------ pool
func _focus2() -> Vector2:
	return Vector2(focus.global_position.x, focus.global_position.z)


func _spawn(i: int, initial := false) -> void:
	var w: Dictionary = _walkers[i]
	var fp := _focus2()
	var cands: Array = []
	var c := Vector2i(floori(fp.x / 100.0), floori(fp.y / 100.0))
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			cands.append_array(_loop_grid.get(c + Vector2i(dx, dy), []))
	if cands.is_empty():
		return
	for _t in 8:
		var li: int = cands[_rng.randi() % cands.size()]
		var s := _rng.randf() * float(_loops[li]["len"])
		var p: Vector2 = _loop_point(li, s)[0]
		var d := p.distance_to(fp)
		if d < (8.0 if initial else SPAWN_MIN) or d > SPAWN_MAX:
			continue
		if not initial and _in_view(p) and d < 90.0:
			continue
		w["active"] = true
		w["state"] = "walk"
		w["loop"] = li
		w["s"] = s
		w["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
		w["pos"] = p
		w["wait"] = 0.0
		w["cooldown"] = 4.0
		return


func _in_view(p: Vector2) -> bool:
	return camera != null and camera.is_position_in_frustum(Vector3(p.x, 1.0, p.y))


func _process(dt: float) -> void:
	if focus == null:
		return
	var fp := _focus2()
	on_road.clear()
	var counts := {}
	for k in KINDS:
		counts[k] = 0
	var respawned := 0
	for i in _walkers.size():
		var w: Dictionary = _walkers[i]
		if not w["active"]:
			if respawned < 2:
				respawned += 1
				_spawn(i)
			continue
		var p: Vector2 = w["pos"]
		if p.distance_to(fp) > DESPAWN:
			w["active"] = false
			continue
		_step(w, dt)
		p = w["pos"]
		if p.distance_to(fp) > _range:
			continue
		var mm: MultiMesh = _mm[w["kind"]]
		var k: int = counts[w["kind"]]
		counts[w["kind"]] = k + 1
		var d: Vector2 = w.get("face", Vector2(0, -1))
		var y := SIDEWALK_Y if str(w["state"]) != "cross" else float(w.get("y", 0.0))
		var b := Basis(Vector3.UP, atan2(-d.x, -d.y)).scaled(Vector3.ONE * float(w["scale"]))
		mm.set_instance_transform(k, Transform3D(b, Vector3(p.x, y, p.y)))
		var anim := PersonKit.IDLE if str(w["state"]) == "wait" else PersonKit.WALK
		mm.set_instance_custom_data(k, Color(w["look"].x, w["look"].y, w["phase"], anim))
		if str(w["state"]) == "cross":
			on_road.append(p)
	for kind in KINDS:
		(_mm[kind] as MultiMesh).visible_instance_count = counts[kind]
	if traffic:
		traffic.walkers = on_road


func _step(w: Dictionary, dt: float) -> void:
	var state := str(w["state"])
	w["cooldown"] = maxf(float(w["cooldown"]) - dt, 0.0)
	if state == "walk":
		var li: int = w["loop"]
		var s0: float = w["s"]
		var s1 := s0 + float(w["dir"]) * float(w["speed"]) * dt
		w["s"] = s1
		var pd: Array = _loop_point(li, s1)
		w["pos"] = pd[0]
		w["face"] = (pd[1] as Vector2) * float(w["dir"])
		if float(w["cooldown"]) <= 0.0:
			for c in _cross_at[li]:
				var cs: float = c[0]
				var L: float = _loops[li]["len"]
				var lo := minf(s0, s1)
				var hi := maxf(s0, s1)
				if (fposmod(cs - lo, L) <= hi - lo) and _rng.randf() < CROSS_CHANCE:
					var ends: Array = _ends[int(c[1])]
					var other: Array = ends[1 - int(c[2])]
					if other.is_empty():
						continue
					var cr: Dictionary = city.crossings[int(c[1])]
					w["state"] = "wait"
					w["cross"] = int(c[1])
					w["from"] = cr["a"] if int(c[2]) == 0 else cr["b"]
					w["to"] = cr["b"] if int(c[2]) == 0 else cr["a"]
					w["t"] = 0.0
					w["wait"] = 0.0
					w["face"] = ((w["to"] as Vector2) - (w["from"] as Vector2)).normalized()
					break
				elif fposmod(cs - lo, L) <= hi - lo:
					w["cooldown"] = 3.0
	elif state == "wait":
		w["wait"] = float(w["wait"]) + dt
		var from: Vector2 = w["from"]
		w["pos"] = (w["pos"] as Vector2).move_toward(from, dt * 1.2)
		if _may_cross(int(w["cross"])):
			w["state"] = "cross"
		elif float(w["wait"]) > 45.0:
			_back_to_loop(w, from)
	elif state == "cross":
		var from: Vector2 = w["from"]
		var to: Vector2 = w["to"]
		var L := maxf(from.distance_to(to), 0.1)
		w["t"] = minf(float(w["t"]) + float(w["speed"]) * 1.1 * dt / L, 1.0)
		var t: float = w["t"]
		w["pos"] = from.lerp(to, t)
		# Down off the kerb and up again.
		w["y"] = SIDEWALK_Y * (1.0 - smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.92, 1.0, t)))
		if t >= 1.0:
			_back_to_loop(w, to)


func _back_to_loop(w: Dictionary, p: Vector2) -> void:
	var near := _nearest_on_loops(p, 8.0)
	if near.is_empty():
		w["active"] = false
		return
	w["state"] = "walk"
	w["loop"] = near[0]
	w["s"] = near[1]
	w["cooldown"] = 8.0
	w["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0


## The cars on that road have red (with lights), or none is close (without).
func _may_cross(ci: int) -> bool:
	var cr: Dictionary = city.crossings[ci]
	var nid: int = cr["node"]
	var eid: int = cr["edge"]
	if signals and signals.is_signalled(nid):
		var asp := signals.aspect(nid, eid)
		if asp != TrafficLight.Aspect.RED:
			return false
		# And the side road is not just turning in.
	var mid := ((cr["a"] as Vector2) + (cr["b"] as Vector2)) * 0.5
	if traffic:
		for i in traffic.cars.size():
			var car: Dictionary = traffic.cars[i]
			if not car["active"]:
				continue
			var cp: Vector3 = (car["node"] as Node3D).global_position
			var d := Vector2(cp.x, cp.z).distance_to(mid)
			if d < 9.0 or (d < 30.0 and float(car["v"]) > 2.0 and not signals.is_signalled(nid)):
				return false
	return true


# ------------------------------------------------------------------ standing
## The people standing about (bus stops, the post): fixed, a MultiMesh per kind.
func _place_standing() -> void:
	# Grouped by kind and by 300 m cell (each group is culled by distance).
	var per := {}
	for pp in city.people:
		var kind := str(pp["kind"])
		if kind == "villager":
			kind = ["man", "woman", "elder"][_rng.randi() % 3]
		var pos: Vector3 = pp["p"]
		var key := "%s|%d|%d" % [kind, floori(pos.x / 300.0), floori(pos.z / 300.0)]
		if not per.has(key):
			per[key] = []
		(per[key] as Array).append(pp)
	for key in per:
		var kind := String(key).get_slice("|", 0)
		var list: Array = per[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = PersonKit.mesh(kind)
		mm.instance_count = list.size()
		for k in list.size():
			var pp: Dictionary = list[k]
			var anim: int = {"idle": PersonKit.IDLE, "signal": PersonKit.SIGNAL, "talk": PersonKit.TALK}.get(
					str(pp["anim"]), PersonKit.IDLE)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, float(pp["yaw"])), pp["p"]))
			var lk := PersonKit.look(_rng, kind)
			mm.set_instance_custom_data(k, Color(lk.x, lk.y, _rng.randf(), anim))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Standing_" + String(key).replace("|", "_")
		mmi.multimesh = mm
		mmi.material_override = PersonKit.crowd_material()
		mmi.visibility_range_end = _range * 1.4
		add_child(mmi)
