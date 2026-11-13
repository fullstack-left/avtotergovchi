class_name PedestrianSystem
extends Node3D
## The people of the town and the villages:
##   * walkers on the sidewalks round the blocks (CityBuilder.walk_loops),
##     keeping to their right, who now and then cross at a zebra: with the
##     lights where there are lights (when the cars of that road have red),
##     elsewhere when no car is close; the cars give way to them
##     (TrafficSystem.walkers);
##   * people standing about (CityBuilder.people): at the bus stops, the
##     inspectors at the post.
## Like the traffic, the walkers are a pool round the player: they appear
## out of sight and go beyond ~170 m. The bodies are PeopleKit's real ones:
## one MultiMesh per body and level of detail; the clips are played here
## (the walk at the speed the walker really moves, so the feet do not
## slide) and cross-faded when they change.

const SIDEWALK_Y := 0.15
const SPAWN_MIN := 35.0
const SPAWN_MAX := 140.0
const DESPAWN := 175.0
const CROSS_CHANCE := 0.35
const FADE := 0.3 # s, clip cross-fade
const TURN := 7.0 # 1/s, how fast a walker turns to where it goes
const KINDS := ["man", "woman", "elder"]
## The patrol car near the walkers (_keep_clear): nobody is ever inside its
## body. Who is in its way within CAR_LOOK s of its motion steps aside at
## DODGE_SPEED (m/s); someone it reaches anyway is put just beside it (the
## car brushes past, nobody goes under it: the game is 12+). Back on their
## line at 0.8 m/s once it has passed.
const CAR_MARGIN := 0.45
const CAR_LOOK := 0.8
const DODGE_SPEED := 3.2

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
var _mm := {} # body id -> [MultiMesh LOD0, MultiMesh LOD1]
var _range := 120.0
var _lod_dist := 30.0
var _ends := {} # crossing index -> [[loop, s] at a, [loop, s] at b]
var _by_loop := {} # loop -> walker indices walking on it now (rebuilt each frame)
var _player := Vector2(INF, INF) # the inspector on foot, whom the walkers step round
var _obstacles: Array = [] # Vector2: who stands on the sidewalks (stepped round)
var _frame := 0
var _log := false # --people-log: every 2 s, how many walk and how many bump
var _log_t := 0.0
var _close_max := 0
## Walkers keep out of the patrol car (_keep_clear, _may_cross); off only
## for before / after checks (--physics-legacy).
var keep_clear := true


func setup(p_city: CityBuilder, p_traffic: TrafficSystem, p_camera: Camera3D, p_focus: Node3D, quality: int) -> void:
	name = "Pedestrians"
	city = p_city
	net = city.net
	signals = city.signals
	traffic = p_traffic
	camera = p_camera
	focus = p_focus
	_rng.randomize()
	if not PeopleKit.available():
		push_warning("PedestrianSystem: no baked people (run tests/bake_people.gd)")
		return
	PeopleKit.warm()
	var mobile := Settings.is_mobile()
	var count: int = [14, 24, 36][clampi(quality, 0, 2)]
	if mobile:
		count = [8, 12, 18][clampi(quality, 0, 2)]
	count = roundi(count * [0.5, 1.0, 1.5][clampi(int(Settings.get_value("people_density")), 0, 2)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--people="):
			count = int(arg.substr(9))
	_log = "--people-log" in OS.get_cmdline_user_args()
	_range = 120.0 if not mobile else 85.0
	_lod_dist = 32.0 if not mobile else 22.0
	_build_paths()
	var shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 1 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for id in PeopleKit.ids():
		if PeopleKit.kind_of(id) == "inspector":
			continue
		var pair: Array = []
		for lod in 2:
			var mm := PeopleKit.multimesh(id, count, lod)
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Crowd_%s_%d" % [id, lod]
			mmi.multimesh = mm
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mmi.material_override = PeopleKit.material(id, "" if lod == 0 else "far")
			mmi.cast_shadow = shadows if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			pair.append(mm)
		_mm[id] = pair
	for i in count:
		var r := _rng.randf()
		var kind: String = KINDS[0 if r < 0.45 else (1 if r < 0.83 else 2)]
		var id := PeopleKit.pick(kind, _rng)
		if id == "" or not _mm.has(id):
			continue
		var elder := kind == "elder"
		var clip := "walk_old" if elder and PeopleKit.has_clip("walk_old") else "walk"
		_walkers.append({"active": false, "id": id, "tint": PeopleKit.random_tint(_rng),
				"scale": _rng.randf_range(0.96, 1.04),
				"speed": _rng.randf_range(0.8, 1.0) if elder else _rng.randf_range(1.15, 1.5),
				"walk": clip, "lane": _rng.randf_range(0.35, 0.6), "lane_now": 0.45, "v": 0.0,
				"clip": "idle", "frame": _rng.randf() * 60.0, "prev": "", "pframe": 0.0, "fade": 0.0,
				"yaw": 0.0, "moved": 0.0})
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


## [point, unit tangent] at s along loop li.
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


## Where a walker on loop li at s going `dir` is: on its right of the middle.
func _lane_point(w: Dictionary, li: int, s: float, dir: float) -> Array:
	var pd := _loop_point(li, s)
	var t: Vector2 = (pd[1] as Vector2) * dir
	var right := Vector2(-t.y, t.x)
	return [(pd[0] as Vector2) + right * float(w.get("lane_now", w["lane"])), t]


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
		var dir := 1.0 if _rng.randf() < 0.5 else -1.0
		var lp := _lane_point(w, li, s, dir)
		var p: Vector2 = lp[0]
		var d := p.distance_to(fp)
		if d < (8.0 if initial else SPAWN_MIN) or d > SPAWN_MAX:
			continue
		if not initial and _in_view(p) and d < 90.0:
			continue
		w["active"] = true
		w["state"] = "walk"
		w["loop"] = li
		w["s"] = s
		w["dir"] = dir
		w["pos"] = p
		w["face"] = lp[1]
		w["yaw"] = _yaw_of(lp[1])
		w["wait"] = 0.0
		w["cooldown"] = 4.0
		w["clip"] = str(w["walk"])
		w["frame"] = _rng.randf() * float(PeopleKit.clip(str(w["walk"]))["frames"])
		w["fade"] = 0.0
		w["moved"] = float(w["speed"])
		w["lane_now"] = float(w["lane"])
		return


func _in_view(p: Vector2) -> bool:
	return camera != null and camera.is_position_in_frustum(Vector3(p.x, 1.0, p.y))


## The yaw that turns a person (facing -Z) to look along d.
static func _yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


func _process(dt: float) -> void:
	if focus == null or _mm.is_empty():
		return
	var fp := _focus2()
	var cam := Vector2(camera.global_position.x, camera.global_position.z) if camera else fp
	on_road.clear()
	_frame += 1
	var counts := {}
	for id in _mm:
		counts[id] = [0, 0]
	var respawned := 0
	_by_loop.clear()
	for i in _walkers.size():
		var w: Dictionary = _walkers[i]
		if w["active"] and w["state"] == "walk":
			if not _by_loop.has(w["loop"]):
				_by_loop[w["loop"]] = []
			(_by_loop[w["loop"]] as Array).append(i)
	_player = Vector2(INF, INF)
	if focus is PlayerWalker and (focus as Node3D).visible:
		_player = fp
	# Who stands in the way on the sidewalks: the inspector on foot and
	# those waiting at a zebra.
	_obstacles.clear()
	if _player.x < INF:
		_obstacles.append(_player)
	for w in _walkers:
		if w["active"] and w["state"] == "wait":
			_obstacles.append(w["pos"])
	var box := _car_box()
	for i in _walkers.size():
		var w: Dictionary = _walkers[i]
		if not w["active"]:
			if respawned < 2:
				respawned += 1
				_spawn(i)
			continue
		var p0: Vector2 = w["pos"]
		if p0.distance_to(fp) > DESPAWN:
			w["active"] = false
			continue
		# Far from the camera, every other frame is enough (twice the step).
		var far: bool = w.get("far", false)
		if not far or (_frame + i) % 2 == 0:
			var sdt := dt * 2.0 if far else dt
			_step(i, w, sdt)
			_keep_clear(w, sdt, box)
			_animate(w, (w["pos"] as Vector2).distance_to(p0) / maxf(sdt, 1e-4), sdt)
		var p: Vector2 = w["pos"]
		if w["state"] == "cross":
			on_road.append(p)
		var dist := p.distance_to(cam)
		if dist > _range:
			continue
		var lod := 0 if dist < _lod_dist else 1
		w["far"] = lod == 1
		var id: String = w["id"]
		var mm: MultiMesh = _mm[id][lod]
		var k: int = counts[id][lod]
		counts[id][lod] = k + 1
		var y := SIDEWALK_Y if w["state"] != "cross" else float(w.get("y", 0.0))
		var b := Basis(Vector3.UP, float(w["yaw"])).scaled(Vector3.ONE * float(w["scale"]))
		mm.set_instance_transform(k, Transform3D(b, Vector3(p.x, y, p.y)))
		mm.set_instance_custom_data(k, PeopleKit.custom_a(str(w["clip"]), float(w["frame"]), int(w["tint"])))
		# Far away no cross-fade: half the shader's work.
		mm.set_instance_color(k, PeopleKit.custom_b(str(w["prev"]), float(w["pframe"]), float(w["fade"])) 				if lod == 0 else Color(0, 0, 0, 0))
	for id in _mm:
		for lod in 2:
			(_mm[id][lod] as MultiMesh).visible_instance_count = counts[id][lod]
	if _log:
		_log_t += dt
		if _log_t > 2.0:
			_log_t = 0.0
			_report()
	if traffic:
		traffic.walkers = on_road


## --people-log: walkers by state, and pairs closer than 0.45 m (bumping).
func _report() -> void:
	var st := {}
	var act: Array = []
	for w in _walkers:
		if w["active"]:
			st[w["state"]] = int(st.get(w["state"], 0)) + 1
			act.append(w)
	var close := 0
	var how := {}
	for i in act.size():
		for j in range(i + 1, act.size()):
			if (act[i]["pos"] as Vector2).distance_to(act[j]["pos"]) < 0.45:
				close += 1
				var k := "%s/%s" % [act[i]["state"], act[j]["state"]]
				how[k] = int(how.get(k, 0)) + 1
	_close_max = maxi(_close_max, close)
	print("PEOPLE %s close=%d (max %d) %s" % [st, close, _close_max, how])


## The clip for what the walker does now, at the speed it really moved
## (`v` m/s this frame), and its turn towards where it goes.
func _animate(w: Dictionary, v: float, dt: float) -> void:
	# The speed, smoothed (a frame's step can be uneven).
	var sv := lerpf(float(w["moved"]), v, minf(dt * 8.0, 1.0))
	w["moved"] = sv
	var want := str(w["clip"])
	var rate := 1.0
	if sv > 0.15:
		want = str(w["walk"])
		var nat := maxf(PeopleKit.clip_speed(want), 0.3) * float(w["scale"])
		rate = clampf(sv / nat, 0.55, 1.7)
	elif w["state"] == "wait":
		if want == str(w["walk"]):
			# At the kerb: a look left and right first.
			want = "look" if PeopleKit.has_clip("look") else "idle"
	if want != str(w["clip"]):
		w["prev"] = w["clip"]
		w["pframe"] = w["frame"]
		w["fade"] = 1.0
		w["clip"] = want
		w["frame"] = 0.0 if want != str(w["walk"]) else _rng.randf_range(0.0, 2.0)
	var c := PeopleKit.clip(want)
	var frames := float(c["frames"])
	w["frame"] = fposmod(float(w["frame"]) + dt * float(c["fps"]) * rate, frames) if bool(c["loop"]) \
			else minf(float(w["frame"]) + dt * float(c["fps"]) * rate, frames - 1.0)
	if float(w["fade"]) > 0.0:
		var pc := PeopleKit.clip(str(w["prev"]))
		w["pframe"] = fposmod(float(w["pframe"]) + dt * float(pc["fps"]), float(pc["frames"]))
		w["fade"] = maxf(float(w["fade"]) - dt / FADE, 0.0)
	var face: Vector2 = w.get("face", Vector2(0, -1))
	if face.length_squared() > 0.0001:
		w["yaw"] = lerp_angle(float(w["yaw"]), _yaw_of(face), 1.0 - exp(-TURN * dt))


func _step(idx: int, w: Dictionary, dt: float) -> void:
	var state := str(w["state"])
	w["cooldown"] = maxf(float(w["cooldown"]) - dt, 0.0)
	if state == "walk":
		var li: int = w["loop"]
		var s0: float = w["s"]
		var v := _walk_speed(idx, w, dt)
		w["v"] = v
		var s1 := s0 + float(w["dir"]) * v * dt
		w["s"] = s1
		var lp := _lane_point(w, li, s1, float(w["dir"]))
		w["pos"] = lp[0]
		w["face"] = lp[1]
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
					var from: Vector2 = cr["a"] if int(c[2]) == 0 else cr["b"]
					var to: Vector2 = cr["b"] if int(c[2]) == 0 else cr["a"]
					# A place of one's own at the kerb: beside the others
					# waiting there (to the right of the zebra's middle, so
					# those coming the other way pass), a row back when full.
					var n := 0
					for o in _walkers:
						if o["active"] and str(o["state"]) == "wait" and int(o.get("cross", -1)) == int(c[1]) \
								and int(o.get("end", -1)) == int(c[2]):
							n += 1
					var dc := (to - from).normalized()
					var right := Vector2(-dc.y, dc.x)
					var off := right * (0.35 + 0.6 * float(n % 3))
					w["state"] = "wait"
					w["cross"] = int(c[1])
					w["end"] = int(c[2])
					w["from"] = from + off - dc * (0.55 * float(n / 3))
					w["to"] = to + off
					w["t"] = 0.0
					w["wait"] = 0.0
					break
				elif fposmod(cs - lo, L) <= hi - lo:
					w["cooldown"] = 3.0
	elif state == "wait":
		# Walk to the kerb at the zebra, then stand facing across it.
		var from: Vector2 = w["from"]
		var p: Vector2 = w["pos"]
		if p.distance_to(from) > 0.05:
			w["pos"] = p.move_toward(from, dt * float(w["speed"]))
			w["face"] = (from - p).normalized()
		else:
			w["wait"] = float(w["wait"]) + dt
			w["face"] = ((w["to"] as Vector2) - from).normalized()
			w["mc"] = float(w.get("mc", 0.0)) - dt
			if float(w["mc"]) <= 0.0 and _may_cross(int(w["cross"])):
				w["state"] = "cross"
			elif float(w["mc"]) <= 0.0:
				w["mc"] = 0.2
			if w["state"] == "wait" and float(w["wait"]) > 45.0:
				_back_to_loop(w, from)
	elif state == "cross":
		var from: Vector2 = w["from"]
		var to: Vector2 = w["to"]
		var L := maxf(from.distance_to(to), 0.1)
		w["t"] = minf(float(w["t"]) + float(w["speed"]) * 1.1 * dt / L, 1.0)
		var t: float = w["t"]
		w["pos"] = from.lerp(to, t)
		w["face"] = (to - from).normalized()
		# Down off the kerb and up again.
		w["y"] = SIDEWALK_Y * (1.0 - smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.92, 1.0, t)))
		if t >= 1.0:
			_back_to_loop(w, to)
	elif state == "join":
		# Off the zebra back onto the sidewalk: walk there, no jump.
		var target: Vector2 = (_lane_point(w, int(w["loop"]), float(w["s"]), float(w["dir"])) as Array)[0]
		var p: Vector2 = w["pos"]
		if p.distance_to(target) < 0.08:
			w["state"] = "walk"
		else:
			w["pos"] = p.move_toward(target, dt * float(w["speed"]))
			w["face"] = (target - p).normalized()
			w["s"] = float(w["s"]) + float(w["dir"]) * float(w["speed"]) * dt * 0.3


## How fast walker idx goes on its loop now, and where across the sidewalk:
## behind a slower one it passes on the left (or keeps behind him when
## someone comes the other way); it steps round the inspector on foot.
func _walk_speed(idx: int, w: Dictionary, dt: float) -> float:
	var li: int = w["loop"]
	var dir: float = w["dir"]
	var s0: float = w["s"]
	var L: float = _loops[li]["len"]
	var v: float = w["speed"]
	var lane: float = w["lane"]
	var target := lane
	var slower := -1.0 # the speed of a slower one just ahead
	var gap := INF
	var oncoming := false
	var hold := INF
	for j in _by_loop.get(li, []):
		if j == idx:
			continue
		var o: Dictionary = _walkers[j]
		var ahead := fposmod((float(o["s"]) - s0) * dir, L)
		if ahead > 6.0:
			continue
		if float(o["dir"]) == dir:
			if float(o["v"]) < v - 0.05 and ahead < gap and ahead < 3.5:
				gap = ahead
				slower = float(o["v"])
			# Never into the back of one in the same line, whatever the speeds.
			if ahead < 1.1 and absf(float(o["lane_now"]) - float(w["lane_now"])) < 0.45:
				hold = minf(hold, float(o["v"]) * clampf((ahead - 0.55) / 0.55, 0.0, 1.0))
		else:
			oncoming = true
	if slower >= 0.0 and gap < 2.6:
		if oncoming:
			# Nowhere to pass: keep a step behind at his pace.
			if gap < 1.3:
				v = minf(v, slower * clampf((gap - 0.6) / 0.7, 0.0, 1.0) + 0.05)
		else:
			target = lane - 0.8 # to the left of the one ahead
	v = minf(v, hold)
	# Someone standing in the way (the inspector, people at a zebra): slow
	# down near them and step round, on the side away from them.
	if not _obstacles.is_empty():
		var lp: Array = _loop_point(li, s0)
		var t: Vector2 = (lp[1] as Vector2) * dir
		var right := Vector2(-t.y, t.x)
		var me: Vector2 = w["pos"]
		var best := 2.2
		var near := Vector2.ZERO
		for ob: Vector2 in _obstacles:
			var to := ob - me
			var d := to.length()
			if d < best and d > 0.05 and to.dot(t) > -0.3:
				best = d
				near = to
		if best < 2.2:
			var side := near.dot(right)
			var away := -signf(side) if absf(side) > 0.02 else -1.0
			target = float(w["lane_now"]) + away * clampf(0.9 - absf(side), 0.0, 0.9)
			target = clampf(target, -0.9, 0.9)
			v *= clampf((best - 0.45) / 1.2, 0.2, 1.0)
	w["lane_now"] = move_toward(float(w["lane_now"]), target, dt * 0.9)
	return v


## The patrol car's footprint for _keep_clear: [middle, forward, right,
## half length, half width, velocity (Vector2)], or [] when it is far.
func _car_box() -> Array:
	var car: Car = traffic.player if traffic else null
	if car == null or not car.is_inside_tree():
		return []
	var xf := car.global_transform
	var f3 := -xf.basis.z
	var fwd := Vector2(f3.x, f3.z).normalized()
	if fwd == Vector2.ZERO:
		return []
	var c := Vector2(xf.origin.x, xf.origin.z) + fwd * (car.body_front - car.body_rear) * 0.5
	if c.distance_squared_to(_focus2()) > DESPAWN * DESPAWN and c.distance_squared_to(
			Vector2(camera.global_position.x, camera.global_position.z) if camera else c) > 10000.0:
		return []
	var v := Vector2(car.linear_velocity.x, car.linear_velocity.z)
	return [c, fwd, Vector2(-fwd.y, fwd.x), (car.body_front + car.body_rear) * 0.5, car.body_half_width, v]


## Keeps walker w out of the patrol car (see CAR_MARGIN). On its sidewalk
## line the walker's sideways step is an offset ("dodge") laid over the
## line and taken back slowly; waiting, crossing or joining it moves the
## walker itself.
func _keep_clear(w: Dictionary, dt: float, box: Array) -> void:
	if not keep_clear:
		return
	var walk := str(w["state"]) == "walk"
	var dodge: Vector2 = w.get("dodge", Vector2.ZERO)
	var p: Vector2 = (w["pos"] as Vector2) + (dodge if walk else Vector2.ZERO)
	var push := Vector2.ZERO
	if not box.is_empty():
		var c: Vector2 = box[0]
		var rel := p - c
		if rel.length_squared() < 900.0:
			var fwd: Vector2 = box[1]
			var side: Vector2 = box[2]
			var hl: float = box[3]
			var hw: float = box[4]
			var vel: Vector2 = box[5]
			var vf := vel.dot(fwd)
			var x := rel.dot(side)
			var z := rel.dot(fwd)
			var front := hl + CAR_MARGIN + maxf(vf, 0.0) * CAR_LOOK
			var back := hl + CAR_MARGIN + maxf(-vf, 0.0) * CAR_LOOK
			var wide := hw + CAR_MARGIN
			if absf(x) < wide and z < front and z > -back:
				var dir := signf(x) if absf(x) > 0.05 else 1.0
				if absf(z) < hl + 0.3 and absf(x) < hw + 0.3:
					# Reached anyway: just beside the body.
					push = side * (dir * (hw + 0.32) - x)
				elif vel.length() > 0.3:
					# In its way: a quick step aside, off its line.
					push = side * dir * minf(DODGE_SPEED * dt, wide - absf(x))
				elif absf(x) < hw + 0.3:
					# A car standing there: round it, not through it.
					push = side * dir * minf(1.2 * dt, wide - absf(x))
	if push != Vector2.ZERO:
		if walk:
			dodge += push
		else:
			w["pos"] = (w["pos"] as Vector2) + push
		w["face"] = push.normalized() if push.length() > 0.02 else w["face"]
	elif walk and dodge != Vector2.ZERO:
		dodge = dodge.move_toward(Vector2.ZERO, 0.8 * dt)
	if walk:
		w["dodge"] = dodge
		w["pos"] = (w["pos"] as Vector2) + dodge


func _back_to_loop(w: Dictionary, p: Vector2) -> void:
	var near := _nearest_on_loops(p, 8.0)
	if near.is_empty():
		w["active"] = false
		return
	w["state"] = "join"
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
		# The patrol car too (at a light it may run the red: it is the patrol).
		var pc: Car = traffic.player
		if pc != null and keep_clear:
			var pp := Vector2(pc.global_position.x, pc.global_position.z)
			var d := pp.distance_to(mid)
			var v := Vector2(pc.linear_velocity.x, pc.linear_velocity.z)
			var closing := -v.dot((mid - pp).normalized()) if d > 0.1 else 0.0
			if d < 8.0 or (d < 45.0 and closing < -2.0 and d / maxf(-closing, 0.1) < 6.0):
				return false
	return true


# ------------------------------------------------------------------ standing
## The people standing about (bus stops, the post): fixed; one MultiMesh per
## body and 60 m cell, near (LOD0) and far (LOD1) by visibility range; the
## shader plays their clip on its own.
func _place_standing() -> void:
	var per := {}
	for pp in _pair_up(city.people):
		var kind := str(pp["kind"])
		if kind == "villager":
			kind = ["man", "woman", "elder"][_rng.randi() % 3]
		var id := PeopleKit.pick(kind, _rng)
		if id == "":
			continue
		var pos: Vector3 = pp["p"]
		var key := "%s|%d|%d" % [id, floori(pos.x / 60.0), floori(pos.z / 60.0)]
		if not per.has(key):
			per[key] = []
		(per[key] as Array).append([pp, kind])
	for key in per:
		var id := String(key).get_slice("|", 0)
		var list: Array = per[key]
		var centre := Vector3.ZERO
		for e in list:
			centre += (e[0] as Dictionary)["p"]
		centre /= float(list.size())
		for lod in 2:
			var mm := PeopleKit.multimesh(id, list.size(), lod)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(key)
			for k in list.size():
				var pp: Dictionary = list[k][0]
				var kind: String = list[k][1]
				var clip := _standing_clip(str(pp["anim"]), kind, rng)
				var c := PeopleKit.clip(clip)
				var p: Vector3 = pp["p"]
				mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, float(pp["yaw"])), p - centre))
				mm.set_instance_custom_data(k, PeopleKit.custom_a(clip, rng.randf() * float(c["frames"]),
						PeopleKit.random_tint(rng) if kind != "inspector" else 0, rng.randf_range(0.9, 1.1)))
				mm.set_instance_color(k, Color(0, 0, 0, 0))
			if lod == 0:
				_standing_props(id, mm, centre, String(key))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Standing_%s_%d" % [String(key).replace("|", "_"), lod]
			mmi.multimesh = mm
			mmi.position = centre
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var vest := PeopleKit.kind_of(id) == "inspector"
			mmi.material_override = PeopleKit.material(id, "vest" if vest else "")
			if lod == 0:
				mmi.visibility_range_end = _lod_dist + 4.0
				mmi.visibility_range_end_margin = 4.0
			else:
				mmi.visibility_range_begin = _lod_dist + 4.0
				mmi.visibility_range_begin_margin = 4.0
				mmi.visibility_range_end = _range * 1.4
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)


## The props held by the standing people of one group (near only): a
## MultiMesh per prop with the same instances as their bodies.
func _standing_props(id: String, body: MultiMesh, centre: Vector3, key: String) -> void:
	var per := {} # prop -> [instance indices]
	for k in body.instance_count:
		var ca := body.get_instance_custom_data(k)
		var clip := ""
		for name in PeopleKit.PROP_OF:
			if int(PeopleKit.clip(name)["row"]) == int(ca.r) and PeopleKit.has_clip(name):
				clip = name
		var pid := PeopleKit.prop_for(id, clip)
		if pid != "":
			if not per.has(pid):
				per[pid] = []
			(per[pid] as Array).append(k)
	for pid in per:
		var list: Array = per[pid]
		var pm := MultiMesh.new()
		pm.transform_format = MultiMesh.TRANSFORM_3D
		pm.use_custom_data = true
		pm.use_colors = true
		pm.mesh = PeopleKit.prop_mesh(id, pid)
		pm.instance_count = list.size()
		for n in list.size():
			pm.set_instance_transform(n, body.get_instance_transform(list[n]))
			pm.set_instance_custom_data(n, body.get_instance_custom_data(list[n]))
			pm.set_instance_color(n, Color(0, 0, 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Props_%s_%s" % [key.replace("|", "_"), pid]
		mmi.multimesh = pm
		mmi.position = centre
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.material_override = PeopleKit.prop_material(id)
		mmi.visibility_range_end = _lod_dist + 4.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


## A copy of the standing people where now and then two who stand close
## (not the inspectors) turn to each other and talk.
func _pair_up(list: Array) -> Array:
	var out: Array = []
	for pp in list:
		out.append((pp as Dictionary).duplicate())
	var grid := {}
	for i in out.size():
		var p: Vector3 = out[i]["p"]
		var c := Vector2i(floori(p.x / 3.0), floori(p.z / 3.0))
		if not grid.has(c):
			grid[c] = []
		(grid[c] as Array).append(i)
	var used := {}
	for i in out.size():
		var a: Dictionary = out[i]
		if used.has(i) or str(a["kind"]) == "inspector" or _rng.randf() > 0.45:
			continue
		var pa: Vector3 = a["p"]
		var c := Vector2i(floori(pa.x / 3.0), floori(pa.z / 3.0))
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for j in grid.get(c + Vector2i(dx, dy), []):
					var b: Dictionary = out[j]
					var pb: Vector3 = b["p"]
					var d := Vector2(pb.x - pa.x, pb.z - pa.z)
					if j == i or used.has(i) or used.has(j) or str(b["kind"]) == "inspector" 							or d.length() < 0.7 or d.length() > 2.6:
						continue
					used[i] = true
					used[j] = true
					a["yaw"] = _yaw_of(d)
					b["yaw"] = _yaw_of(-d)
					a["anim"] = "talk"
					b["anim"] = "talk_alt"
	return out


## The clip of someone standing: the inspector's job, or waiting about.
static func _standing_clip(anim: String, kind: String, rng: RandomNumberGenerator) -> String:
	if anim in ["signal", "talk", "talk_alt"]:
		return anim if PeopleKit.has_clip(anim) else "idle"
	var opts: Array = ["idle", "idle", "look"]
	if kind == "elder":
		opts = ["idle_alt", "idle_alt", "idle"]
	elif kind != "inspector":
		opts.append("phone")
		opts.append("talk_alt")
	var c: String = opts[rng.randi() % opts.size()]
	return c if PeopleKit.has_clip(c) else "idle"
