class_name TrafficSystem
extends Node3D
## The town's traffic: kinematic cars driving the RoadNetwork's lanes and
## turn paths round the player.
##
## Each car follows a planned chain of segments (a lane, then a turn path
## across the junction, then the next lane...), choosing its turns at
## random. It keeps its distance (a simplified intelligent-driver model),
## slows for bends, stops at the stop line on red / yellow, and at junctions
## without signals gives way by the rules: the main road (2.1 / 2.4 signs)
## first, between equal roads the car from the right; turning left it lets
## the oncoming traffic through. Nobody enters a turn path that crosses one
## somebody is on. The player's car is respected like any other car.
##
## Cars live in a pool: they appear out of the player's sight 70-260 m away
## and are taken off the road beyond 300 m, so the town looks busy wherever
## the player drives while only ~30 cars exist. Near the camera a car is the
## game's full model (lamps, plates); further away the light single-mesh one.

const MODELS := [
	["nexia2", "res://assets/cars/lod/nexia2_npc.glb", 0.41, 0.82, 30, "sedan"],
	["cobalt_at", "res://assets/cars/lod/cobalt_npc.glb", 0.44, 0.46, 30, "sedan"],
	["gentra", "res://assets/cars/lod/gentra_npc.glb", 0.5, 0.78, 16, "sedan"],
	["onix", "res://assets/cars/lod/onix_lod.glb", 0.45, 0.8, 14, "sedan"],
	["gazelle", "res://assets/cars/lod/gazelle_lod.glb", 0.62, 0.66, 10, "furgon"],
	# The traffic-only vehicles (pipeline/vehicles/, sources in
	# assets-src/vehicles/MANBALAR.md).
	["damas", "res://assets/cars/lod/damas_npc.glb", 0.53, 0.62, 22, "mikroavtobus",
			{"vmax": 90.0, "accel": 0.8, "colours": [0, 0, 0, 0, 0, 1, 1, 3, 4, 7]}],
	["spark", "res://assets/cars/lod/spark_npc.glb", 0.33, 0.74, 20, "xetchbek"],
	["bus", "res://assets/cars/lod/bus_npc.glb", 0.53, 0.53, 3, "avtobus",
			{"vmax": 70.0, "accel": 0.55, "speeder": 0.15, "colours": [0, 0, 0, 7, 7, 1]}],
	["truck", "res://assets/cars/lod/truck_npc.glb", 0.52, 0.59, 5, "yuk_mashinasi",
			{"vmax": 80.0, "accel": 0.6, "speeder": 0.4, "colours": [0, 0, 0, 1, 4, 5, 6]}],
	["towtruck", "res://assets/cars/lod/towtruck_npc.glb", 0.52, 0.59, 2, "evakuator",
			{"vmax": 80.0, "accel": 0.6, "speeder": 0.4, "colours": [7, 7, 0]}],
	["tractor", "res://assets/cars/lod/tractor_npc.glb", 1.0, 1.0, 3, "traktor",
			{"rural": true, "vmax": 28.0, "accel": 0.45, "speeder": 0.0, "colours": [5]}],
] # [Car.MODELS id, light model, front / rear plate height, share, kind (the HUD's word), options]
## Per-vehicle driving (MODELS[i][6], all optional): vmax = top speed it
## keeps to (km/h), accel = share of the usual acceleration, speeder = share
## of the usual chance to be a speeder, rural = only on the country roads
## (RoadNetwork.is_rural_edge), colours = COLOURS indices it is painted in
## (repeat one to make it likelier).
const NO_OPTIONS := {}
## Colour words for the HUD and the radio (COLOURS order).
const COLOUR_NAMES := ["oq", "kumush", "qora", "kulrang", "to'q ko'k", "to'q qizil", "bej", "sariq", "yashil"]
## What Navkent drives in: mostly white, then silver, black, grey and a few colours.
const COLOURS := [
	[Color(0.93, 0.94, 0.95), 40], [Color(0.62, 0.64, 0.67), 14], [Color(0.04, 0.04, 0.05), 12],
	[Color(0.3, 0.31, 0.33), 10], [Color(0.1, 0.17, 0.32), 6], [Color(0.42, 0.06, 0.07), 6],
	[Color(0.74, 0.68, 0.56), 5], [Color(0.95, 0.75, 0.12), 4], [Color(0.12, 0.3, 0.18), 3]]
const LAYER_OBSTACLE := 4
const A_MAX := 1.7 # m/s² comfortable acceleration
const B_COMF := 2.6 # m/s² comfortable braking
const B_MAX := 7.5
const GAP_MIN := 2.4 # m bumper to bumper when standing
const HEADWAY := 1.3 # s
const LAT_ACC := 2.2 # m/s² through bends
const SPAWN_MIN := 70.0
const SPAWN_MAX := 260.0
const DESPAWN := 300.0
const SIGNAL_BEFORE := 30.0 # m before a turn the indicator comes on
## Stop this far before a lane's end where a crosswalk is painted (CityBuilder:
## zebra 0.6-4.6 m, stop line at 5.6 m) and where there is none.
const STOP_CROSSWALK := 6.0
const STOP_PLAIN := 1.2
const YIELD_WINDOW := 4.0 # s: a priority car closer than this in time is waited for
const DEADLOCK_S := 6.0
## Out of town the cars appear and go further away (a long straight road is
## seen far ahead).
const SPAWN_MAX_RURAL := 480.0
const DESPAWN_RURAL := 540.0
## A stopped car leaves the lane by this much (m, to the right), onto the
## shoulder out of town.
const PULL_LAT := 0.9
const PULL_LAT_RURAL := 3.0

signal car_escaped(index: int)
signal car_stopped(index: int)

var net: RoadNetwork
var signals: SignalController
var player: Car
var camera: Camera3D
var cars: Array[Dictionary] = []
var target_count := 24
## Segments: lanes first (index = lane id), then turn paths (lanes.size() + id):
## {pts, cum, len, speed, conn (bool), ref, next: Array[int], stop}
var _segs: Array[Dictionary] = []
var _n_lanes := 0
var _rng := RandomNumberGenerator.new()
var _on_seg := {} # seg -> Array of car indices (rebuilt every tick)
var _conn_busy := {} # connector id -> number of cars on it
var _meshes := {}
var _plate_mat: StandardMaterial3D
var _blink_t := 0.0
var _hlod := 70.0
var _full := true
var _colour_total := 0
var _log := false
var _log_t := 0.0
## Fixed speed cameras (CityBuilder.radars): drivers who know them slow down.
var radars: Array = []
## Somebody on foot the cars must not run over (the player out of the car).
var walker: Node3D
## People crossing the road now (PedestrianSystem): the cars stop for them.
var walkers: PackedVector2Array = []
var _plates: Array = []
var _plate_tex: Texture2D
var _plate_cols := 4
var _plate_rows := 16
var _plates_used := {}
var _model_total := 0
var _only: Array[int] = []
var _seq := 0


func setup(p_net: RoadNetwork, p_signals: SignalController, p_player: Car, p_camera: Camera3D, quality: int,
		seed_ := -1) -> void:
	name = "TrafficSystem"
	net = p_net
	signals = p_signals
	player = p_player
	camera = p_camera
	if seed_ >= 0:
		_rng.seed = seed_
	else:
		_rng.randomize()
	_log = "--traffic-log" in OS.get_cmdline_user_args()
	var mobile := Settings.is_mobile()
	target_count = [16, 26, 34][clampi(quality, 0, 2)]
	if mobile:
		target_count = [10, 14, 18][clampi(quality, 0, 2)]
	target_count = roundi(target_count * [0.6, 1.0, 1.35][clampi(int(Settings.get_value("traffic_density")), 0, 2)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--traffic="):
			target_count = int(arg.substr(10))
		elif arg.begins_with("--traffic-models="):
			# --traffic-models=damas,bus : only these (pictures of new vehicles).
			for id in arg.substr(17).split(","):
				for k in MODELS.size():
					if MODELS[k][0] == id:
						_only.append(k)
	_full = quality >= 1
	_hlod = (140.0 if quality >= 2 else 70.0) if not mobile else (55.0 if quality >= 2 else 40.0)
	for c in COLOURS:
		_colour_total += int(c[1])
	_plate_mat = StandardMaterial3D.new()
	_plate_mat.albedo_texture = Car.PLATE_TEX
	_plate_mat.roughness = 0.45
	var pj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/plates.json"))
	if pj is Dictionary:
		_plates = pj["plates"]
		_plate_cols = int(pj["cols"])
		_plate_rows = int(pj["rows"])
		_plate_tex = load("res://assets/cars/plates_atlas.png")
	for m in MODELS:
		_model_total += int(m[4])
	_build_segments()
	for i in target_count:
		var k := _pick_model()
		var ci := _colour_index()
		var opt := _options(k)
		if opt.has("colours"):
			var pal: Array = opt["colours"]
			ci = int(pal[_rng.randi() % pal.size()])
		var car := _make_car_full(MODELS[k], COLOURS[ci][0]) if _full else _make_car_light(MODELS[k], COLOURS[ci][0])
		car["model"] = k
		car["opt"] = opt
		car["colour"] = ci
		car["active"] = false
		_show(car, false)
		cars.append(car)
	# At the start (under the loading page) the cars may appear in view too.
	for i in cars.size():
		_try_spawn(i, true)


func _colour_index() -> int:
	var r := _rng.randi() % _colour_total
	for i in COLOURS.size():
		r -= int(COLOURS[i][1])
		if r < 0:
			return i
	return 0


func _options(k: int) -> Dictionary:
	var m: Array = MODELS[k]
	return m[6] if m.size() > 6 else NO_OPTIONS


func _pick_model() -> int:
	if not _only.is_empty():
		return _only[_rng.randi() % _only.size()]
	var r := _rng.randi() % _model_total
	for i in MODELS.size():
		r -= int(MODELS[i][4])
		if r < 0:
			return i
	return 0


## A number from the atlas not on the road now; shown on the car's plates.
func _assign_plate(car: Dictionary) -> void:
	if _plates.is_empty():
		car["plate"] = "00 A 001 TA"
		return
	_plates_used.erase(int(car.get("plate_i", -1)))
	var k := _rng.randi() % _plates.size()
	for _t in _plates.size():
		if not _plates_used.has(k):
			break
		k = (k + 1) % _plates.size()
	_plates_used[k] = true
	car["plate_i"] = k
	car["plate"] = str(_plates[k])
	var pm: StandardMaterial3D = car.get("plate_mat")
	if pm:
		pm.uv1_offset = Vector3(float(k % _plate_cols) / _plate_cols, float(k / _plate_cols) / _plate_rows, 0)


## The plates' material of one car (the atlas, scaled to one plate).
func _new_plate_mat() -> StandardMaterial3D:
	var pm := StandardMaterial3D.new()
	pm.albedo_texture = _plate_tex if _plate_tex else Car.PLATE_TEX
	pm.roughness = 0.42
	pm.metallic_specular = 0.6
	if _plate_tex:
		pm.uv1_scale = Vector3(1.0 / _plate_cols, 1.0 / _plate_rows, 1.0)
	return pm


# ------------------------------------------------------------------ segments
func _build_segments() -> void:
	_n_lanes = net.lanes.size()
	for l in net.lanes:
		var pts: PackedVector2Array = l["pts"]
		var e: Dictionary = net.edges[l["edge"]]
		var to_node: int = l["to_node"]
		var rural_e: bool = e["spec"].get("rural", false)
		var crosswalk: bool = (net.nodes[to_node]["out"] as Array).size() >= 3 and e["type"] != "lane"
		if rural_e and not bool(net.nodes[to_node]["signal"]):
			crosswalk = false
		var nxt: Array[int] = []
		for cid in l["next"]:
			nxt.append(_n_lanes + int(cid))
		_segs.append({"pts": pts, "cum": _cum(pts), "len": float(l["length"]), "speed": float(l["speed"]),
				"flow": float(l["flow"]),
				"conn": false, "ref": l, "next": nxt, "stop": STOP_CROSSWALK if crosswalk else STOP_PLAIN})
	for c in net.connectors:
		var pts: PackedVector2Array = c["pts"]
		var nxt: Array[int] = [int(c["to_lane"])]
		_segs.append({"pts": pts, "cum": _cum(pts), "len": float(c["length"]), "speed": float(c["speed"]),
				"flow": minf(float(c["speed"]), float(net.lanes[int(c["to_lane"])]["flow"])),
				"conn": true, "ref": c, "next": nxt, "stop": 0.0})


static func _cum(pts: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i - 1].distance_to(pts[i]))
	return cum


## Point and direction at distance s along segment i (clamped to its ends).
func _seg_point(i: int, s: float) -> Array:
	var sg: Dictionary = _segs[i]
	var pts: PackedVector2Array = sg["pts"]
	var cum: PackedFloat32Array = sg["cum"]
	s = clampf(s, 0.0, float(sg["len"]))
	var k := 1
	while k < pts.size() - 1 and cum[k] < s:
		k += 1
	var a := pts[k - 1]
	var b := pts[k]
	var seg := maxf(cum[k] - cum[k - 1], 0.0001)
	var t := clampf((s - cum[k - 1]) / seg, 0.0, 1.0)
	return [a.lerp(b, t), (b - a) / seg]


## Point at `off` metres from the car's position along its path (forward
## into the planned segments, backward into the previous one).
func _path_point(car: Dictionary, off: float) -> Vector2:
	var seg: int = car["seg"]
	var s: float = float(car["s"]) + off
	if s < 0.0:
		var prev: int = car["prev"]
		if prev >= 0:
			return _seg_point(prev, float(_segs[prev]["len"]) + s)[0]
		var p: Array = _seg_point(seg, 0.0)
		return (p[0] as Vector2) + (p[1] as Vector2) * s
	var plan: Array = car["plan"]
	var k := 0
	while s > float(_segs[seg]["len"]) and k < plan.size():
		s -= float(_segs[seg]["len"])
		seg = plan[k]
		k += 1
	var q: Array = _seg_point(seg, s)
	if s > float(_segs[seg]["len"]):
		return (q[0] as Vector2) + (q[1] as Vector2) * (s - float(_segs[seg]["len"]))
	return q[0]


## Keeps two segments planned ahead; picks the turns at random (straight on
## most often; a U-turn only where nothing else is possible).
func _plan(car: Dictionary) -> void:
	var plan: Array = car["plan"]
	var last: int = plan[plan.size() - 1] if not plan.is_empty() else int(car["seg"])
	while plan.size() < 3:
		var opts: Array[int] = _segs[last]["next"]
		if opts.is_empty():
			break
		var pick := opts[0]
		if opts.size() > 1:
			var weights := []
			var total := 0.0
			var rural_only: bool = (car.get("opt", NO_OPTIONS) as Dictionary).get("rural", false)
			for o in opts:
				var sg: Dictionary = _segs[o]
				var w := 1.0
				if sg["conn"]:
					w = {"straight": 3.0, "right": 1.4, "left": 1.0, "uturn": 0.05}.get(str(sg["ref"]["turn"]), 1.0)
				if rural_only and not _seg_rural(sg):
					w *= 0.01 # a tractor turns back rather than drive into town
				weights.append(w)
				total += w
			var r := _rng.randf() * total
			for j in opts.size():
				r -= float(weights[j])
				if r <= 0.0:
					pick = opts[j]
					break
		plan.append(pick)
		last = pick


# ------------------------------------------------------------------ spawning
func _try_spawn(i: int, initial := false) -> bool:
	var pp := _focus()
	var near := net.lanes_near(pp, SPAWN_MAX_RURAL)
	var opt: Dictionary = cars[i].get("opt", NO_OPTIONS)
	if opt.get("rural", false):
		# A tractor: the country roads only.
		var rural_lanes: Array[int] = []
		for l in near:
			if _seg_rural(_segs[l]):
				rural_lanes.append(l)
		near = rural_lanes
	if near.is_empty():
		return false
	var my_half: float = cars[i]["half_len"]
	for _attempt in 12:
		var lane_id := near[_rng.randi() % near.size()]
		var sg: Dictionary = _segs[lane_id]
		var L: float = sg["len"]
		if L < 14.0:
			continue
		var s := _rng.randf_range(4.0, L - 8.0)
		var p: Vector2 = _seg_point(lane_id, s)[0]
		var d := p.distance_to(pp)
		var rural := _seg_rural(sg)
		var lo := 25.0 if initial else SPAWN_MIN
		if d < lo or d > (SPAWN_MAX_RURAL if rural else SPAWN_MAX):
			continue
		if not initial and _in_view(p) and d < (320.0 if rural else 180.0):
			continue
		var clash := false
		for j in cars.size():
			if j != i and cars[j]["active"] and int(cars[j]["seg"]) == lane_id \
					and absf(float(cars[j]["s"]) - s) < 9.6 + my_half + float(cars[j]["half_len"]):
				clash = true
				break
		if clash:
			continue
		var car: Dictionary = cars[i]
		car["seg"] = lane_id
		car["prev"] = -1
		car["s"] = s
		car["plan"] = []
		car["v"] = minf(float(sg["speed"]) * 0.7, 9.0)
		car["wait"] = 0.0
		car["committed"] = false
		car["drive"] = _rng.randf_range(0.82, 1.06) # this driver's pace
		# Some drive too fast: the radar's work. Most of them know where the
		# cameras stand and brake for them.
		car["speeder"] = _rng.randf() < (0.22 if rural else 0.12) * float(opt.get("speeder", 1.0))
		if car["speeder"]:
			car["drive"] = _rng.randf_range(1.16, 1.5) if rural else _rng.randf_range(1.15, 1.35)
		car["radar_aware"] = _rng.randf() < 0.7
		car["mode"] = "drive"
		car["lat"] = 0.0
		car["lat_target"] = 0.0
		car["offences"] = []
		car["max_kmh"] = 0.0
		car["stop_in"] = 30.0
		_seq += 1
		car["uid"] = _seq
		_assign_plate(car)
		car["active"] = true
		_plan(car)
		_show(car, true)
		_place(car, 0.0)
		return true
	return false


func _in_view(p: Vector2) -> bool:
	if camera == null:
		return false
	var w := Vector3(p.x, 0.8, p.y)
	return camera.is_position_in_frustum(w) and camera.global_position.distance_to(w) < 340.0


## Where the cars live round: the player's car, or the player on foot.
func _focus() -> Vector2:
	var n: Node3D = walker if walker != null and walker.is_inside_tree() else player
	return Vector2(n.global_position.x, n.global_position.z)


# ------------------------------------------------------------------ driving
func _physics_process(dt: float) -> void:
	if player == null:
		return
	_blink_t += dt
	_on_seg.clear()
	_conn_busy.clear()
	for i in cars.size():
		var car: Dictionary = cars[i]
		if not car["active"]:
			continue
		var seg: int = car["seg"]
		if not _on_seg.has(seg):
			_on_seg[seg] = []
		(_on_seg[seg] as Array).append(i)
		if _segs[seg]["conn"]:
			var cid := seg - _n_lanes
			_conn_busy[cid] = int(_conn_busy.get(cid, 0)) + 1
	var pp := _focus()
	var respawned := 0
	for i in cars.size():
		var car: Dictionary = cars[i]
		if not car["active"]:
			if (car.get("opt", NO_OPTIONS) as Dictionary).get("rural", false) and (Engine.get_physics_frames() + i) % 30 != 0:
				continue # a tractor's slot: tried twice a second, outside the per-tick budget
			if respawned < 2:
				respawned += 1
				_try_spawn(i)
			continue
		var p := _path_point(car, 0.0)
		var d := p.distance_to(pp)
		var rural := _seg_rural(_segs[car["seg"]])
		var far := DESPAWN_RURAL if rural else DESPAWN
		var mode := str(car.get("mode", "drive"))
		if mode == "flee" and d > 460.0:
			# Got away.
			car_escaped.emit(i)
			_despawn(i)
			continue
		if mode == "pull" or mode == "stopped" or car.get("tracked", false):
			far = 900.0
		if d > far or (d > far - 70.0 and not _in_view(p) and mode == "drive" and not car.get("tracked", false)):
			_despawn(i)
			continue
		_drive(i, car, dt)
	if _log:
		_log_t += dt
		if _log_t > 5.0:
			_log_t = 0.0
			var n := 0
			var moving := 0
			for c in cars:
				if c["active"]:
					n += 1
					if float(c["v"]) > 1.0:
						moving += 1
			print("TRAFFIC active=%d moving=%d" % [n, moving])


func _despawn(i: int) -> void:
	var car: Dictionary = cars[i]
	car["active"] = false
	car["mode"] = "drive"
	car["tracked"] = false
	_plates_used.erase(int(car.get("plate_i", -1)))
	_show(car, false)


func _drive(i: int, car: Dictionary, dt: float) -> void:
	var seg: int = car["seg"]
	var sg: Dictionary = _segs[seg]
	var s: float = car["s"]
	var v: float = car["v"]
	var half_len: float = car["half_len"]
	var mode := str(car.get("mode", "drive"))
	# Wanted speed: the road's, this driver's pace, slower into a bend.
	# The ordinary driver keeps to the road's usual pace (below the limit);
	# a speeder goes by the limit, over it.
	var v0: float = float(sg["flow"]) * float(car["drive"])
	if car.get("speeder", false):
		v0 = float(sg["speed"]) * float(car["drive"])
	if mode == "flee":
		v0 = maxf(float(sg["speed"]) * 1.55, 16.0)
	elif car.get("speeder", false) and car.get("radar_aware", false) and _radar_ahead(car):
		v0 = minf(v0, float(sg["speed"]) * 0.97)
	# A bus, a lorry, a tractor: its own top speed (a runaway gets a little more).
	var opt: Dictionary = car.get("opt", NO_OPTIONS)
	if opt.has("vmax"):
		var top: float = float(opt["vmax"]) / 3.6
		v0 = minf(v0, top * (1.12 if mode == "flee" else clampf(float(car["drive"]), 0.85, 1.05)))
	v0 = minf(v0, _bend_speed(car))
	var gap := INF
	var lead_v := 0.0
	var dodge := 0.0
	# The car ahead on this segment and on the planned ones.
	var acc := -s
	var chain: Array = [seg] + (car["plan"] as Array)
	for k in chain.size():
		var cs: int = chain[k]
		for j in _on_seg.get(cs, []):
			if j == i:
				continue
			var other: Dictionary = cars[j]
			var ds: float = acc + float(other["s"])
			if k == 0 and float(other["s"]) <= s:
				continue
			var g: float = ds - half_len - float(other["half_len"])
			if absf(float(other.get("lat", 0.0))) > 0.6 and str(other.get("mode", "")) in ["pull", "stopped"]:
				# Pulled over: drive round it (a little to the left) instead of
				# queueing behind it.
				if g < 30.0 and g > -6.0:
					dodge = -1.4
				continue
			if g < gap:
				gap = g
				lead_v = other["v"]
		acc += float(_segs[cs]["len"])
		if acc > 90.0:
			break
	# The player's car in the corridor ahead.
	var pg := _player_gap(car)
	if pg < gap:
		gap = pg
		lead_v = player.get_forward_speed() if pg > -1.0 else 0.0
	# Somebody on foot in the way (the player out of the car).
	var wg := _walker_gap(car)
	if wg < gap:
		gap = wg
		lead_v = 0.0
	# Pulling over for the patrol: off the lane, to a stop.
	if mode == "pull" or mode == "stopped":
		var rural := _seg_rural(sg)
		car["lat_target"] = PULL_LAT_RURAL if rural else PULL_LAT
		if mode == "pull":
			var stop_in: float = car["stop_in"]
			car["stop_in"] = stop_in - v * dt
			gap = minf(gap, maxf(stop_in, 0.0))
			lead_v = 0.0
			if v < 0.2 and float(car["lat"]) > float(car["lat_target"]) - 0.15:
				car["mode"] = "stopped"
				car_stopped.emit(i)
		else:
			gap = 0.0
			lead_v = 0.0
	elif mode == "flee":
		car["committed"] = true # through every light
	else:
		car["lat_target"] = dodge
	# The stop line, when this lane ends at a junction the car may not enter yet.
	if not sg["conn"] and not (car["plan"] as Array).is_empty() and (mode == "drive" or mode == "pull"):
		var to_stop: float = float(sg["len"]) - float(sg["stop"]) - s - half_len
		if to_stop < 45.0 and not car["committed"]:
			# Asked again every tick until the car is at the line: a light that
			# changes meanwhile still stops it.
			if _may_enter(i, car, to_stop, v):
				if to_stop < 2.0:
					car["committed"] = true
					car["wait"] = 0.0
			else:
				if to_stop < gap:
					gap = to_stop
					lead_v = 0.0
				if v < 0.3:
					car["wait"] = float(car["wait"]) + dt
	# Intelligent-driver acceleration.
	# A runaway floors it.
	var a_max := A_MAX * float(opt.get("accel", 1.0)) * (2.0 if mode == "flee" else 1.0)
	var a := a_max * (1.0 - pow(v / maxf(v0, 0.5), 4.0))
	if gap < INF:
		var s_star := GAP_MIN + v * HEADWAY + v * (v - lead_v) / (2.0 * sqrt(a_max * B_COMF))
		a -= a_max * pow(maxf(s_star, 0.0) / maxf(gap, 0.05), 2.0)
	a = clampf(a, -B_MAX, a_max)
	v = maxf(v + a * dt, 0.0)
	if gap < 0.3:
		v = 0.0
	car["v"] = v
	car["max_kmh"] = maxf(float(car.get("max_kmh", 0.0)), v * 3.6)
	car["braking"] = a < -0.8 or v < 0.15
	# Sideways towards the target (pulling over, round a stopped car).
	var lat: float = car.get("lat", 0.0)
	var lt: float = car.get("lat_target", 0.0)
	var lat_rate := 0.9 * dt * clampf(v / 4.0, 0.25, 1.0)
	if mode == "stopped":
		lat_rate = 0.0
	car["lat"] = move_toward(lat, lt, lat_rate)
	_advance(car, v * dt)
	_place(car, v * dt)
	_update_lamps(car)


## Moves the car along its path, onto the next segment at the end of one.
func _advance(car: Dictionary, ds: float) -> void:
	var s: float = float(car["s"]) + ds
	var seg: int = car["seg"]
	while s > float(_segs[seg]["len"]):
		var plan: Array = car["plan"]
		if plan.is_empty():
			s = float(_segs[seg]["len"])
			break
		s -= float(_segs[seg]["len"])
		car["prev"] = seg
		seg = plan.pop_front()
		car["seg"] = seg
		if not _segs[seg]["conn"]:
			car["committed"] = false
		_plan(car)
	car["s"] = s


## The speed a bend ahead allows (lateral acceleration LAT_ACC).
func _bend_speed(car: Dictionary) -> float:
	var worst := INF
	# Fast cars look further and measure the bend over a longer chord (the
	# country road's curves are polylines with a corner every ~30 m).
	var v: float = car["v"]
	var h := clampf(v * 1.1, 2.5, 30.0)
	var reach := maxf(1.0, v / 10.0)
	for k0: float in [4.0, 9.0, 14.0, 20.0]:
		var k := k0 * reach
		var a := _path_point(car, k - h)
		var b := _path_point(car, k)
		var c := _path_point(car, k + h)
		var d0 := (b - a).normalized()
		var d1 := (c - b).normalized()
		var turn := absf(d0.angle_to(d1))
		if turn > 0.012:
			var radius := h / turn
			# Allowed now so that the car is slow enough when it gets there.
			var v_bend := sqrt(LAT_ACC * radius)
			worst = minf(worst, sqrt(v_bend * v_bend + 2.0 * B_COMF * maxf(k - 4.0, 0.0)))
	return maxf(worst, 2.5)


## A camera within 300 m ahead the driver is heading for.
func _radar_ahead(car: Dictionary) -> bool:
	if radars.is_empty():
		return false
	var p := _path_point(car, 0.0)
	var ahead := _path_point(car, 12.0) - p
	for r in radars:
		var rp: Vector2 = r["p"]
		var to := rp - p
		if to.length_squared() < 300.0 * 300.0 and to.dot(ahead) > 0.0:
			return true
	return false


## Gap (m) to the player on foot if in this car's way, else INF.
func _walker_gap(car: Dictionary) -> float:
	var pos := _path_point(car, 0.0)
	var near := PackedVector2Array()
	if walker != null and walker.is_inside_tree():
		var wp := Vector2(walker.global_position.x, walker.global_position.z)
		if pos.distance_squared_to(wp) < 40.0 * 40.0:
			near.append(wp)
	for wp in walkers:
		if pos.distance_squared_to(wp) < 30.0 * 30.0:
			near.append(wp)
	if near.is_empty():
		return INF
	var half_len: float = car["half_len"]
	var d := 0.0
	while d < 26.0:
		var q := _path_point(car, half_len + d)
		for wp in near:
			if q.distance_squared_to(wp) < 1.8 * 1.8:
				return maxf(d - 2.5, -0.5)
		d += 1.5
	return INF


## Gap (m) to the player's car if it stands in this car's way, else INF.
func _player_gap(car: Dictionary) -> float:
	var pos := _path_point(car, 0.0)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	if pos.distance_squared_to(pp) > 60.0 * 60.0:
		return INF
	var half_len: float = car["half_len"]
	var step := 2.0
	var d := 0.0
	while d < 50.0:
		var q := _path_point(car, half_len + d)
		if q.distance_squared_to(pp) < 2.2 * 2.2:
			return maxf(d - 2.3, -0.5)
		d += step
	return INF


## Whether the car, `to_stop` metres before the stop line, may go on into the
## junction: the signal, then the right of way.
func _may_enter(i: int, car: Dictionary, to_stop: float, v: float) -> bool:
	var lane: Dictionary = _segs[car["seg"]]["ref"]
	var conn_seg: int = (car["plan"] as Array)[0]
	var conn: Dictionary = _segs[conn_seg]["ref"]
	var node_id: int = lane["to_node"]
	var edge_id: int = lane["edge"]
	if signals and signals.is_signalled(node_id):
		var asp := signals.aspect(node_id, edge_id)
		var go := asp == TrafficLight.Aspect.GREEN or asp == TrafficLight.Aspect.GREEN_BLINK
		if asp == TrafficLight.Aspect.YELLOW or asp == TrafficLight.Aspect.GREEN_BLINK:
			# Too close to stop comfortably: clear the junction.
			go = to_stop < v * v / (2.0 * B_COMF * 1.3) + 1.0
			if asp == TrafficLight.Aspect.GREEN_BLINK and to_stop > 25.0:
				go = true
		if not go:
			return false
		if to_stop > 12.0:
			return true # decide again nearer the line
		return not _crossing_busy(conn, i) and (str(conn["turn"]) != "left" or not _oncoming(conn, i, lane))
	if to_stop > 14.0:
		return true
	if _crossing_busy(conn, i) or _player_in_junction(node_id):
		return false
	if float(car["wait"]) > DEADLOCK_S:
		return true
	var mine_main := net.has_priority(node_id, edge_id)
	var my_dir: Vector2 = lane["dir"]
	for cid in conn["conflicts"]:
		var other_conn: Dictionary = net.connectors[cid]
		var other_lane: Dictionary = net.lanes[other_conn["from_lane"]]
		if int(other_lane["edge"]) == edge_id:
			continue
		var their_main := net.has_priority(node_id, int(other_lane["edge"]))
		var yield_to := false
		if their_main and not mine_main:
			yield_to = true
		elif their_main == mine_main:
			var od: Vector2 = other_lane["dir"]
			# From my right: travelling across me towards my left.
			yield_to = od.dot(Vector2(-my_dir.y, my_dir.x)) < -0.5
			if str(conn["turn"]) == "left" and od.dot(my_dir) < -0.7:
				yield_to = true # turning left: the oncoming car goes first
		if yield_to and _approaching(int(other_lane["id"]), cid, i):
			return false
	return true


## Somebody is on a turn path that crosses this one.
func _crossing_busy(conn: Dictionary, _self_i: int) -> bool:
	for cid in conn["conflicts"]:
		if int(_conn_busy.get(int(cid), 0)) > 0:
			return true
	return false


## An oncoming car going straight or right that a left turn must let by.
func _oncoming(conn: Dictionary, self_i: int, lane: Dictionary) -> bool:
	var my_dir: Vector2 = lane["dir"]
	for cid in conn["conflicts"]:
		var oc: Dictionary = net.connectors[cid]
		var ol: Dictionary = net.lanes[oc["from_lane"]]
		if (ol["dir"] as Vector2).dot(my_dir) > -0.7 or str(oc["turn"]) == "left":
			continue
		if _approaching(int(ol["id"]), int(cid), self_i):
			return true
	return false


## A car on lane `lane_id` is about to take turn path `cid` within YIELD_WINDOW s.
func _approaching(lane_id: int, cid: int, self_i: int) -> bool:
	var sg: Dictionary = _segs[lane_id]
	for j in _on_seg.get(lane_id, []):
		if j == self_i:
			continue
		var other: Dictionary = cars[j]
		var plan: Array = other["plan"]
		if plan.is_empty() or int(plan[0]) != _n_lanes + cid:
			continue
		var dist: float = float(sg["len"]) - float(other["s"])
		var t := dist / maxf(float(other["v"]), 1.5)
		if t < YIELD_WINDOW or (float(other["v"]) < 0.5 and dist < 12.0):
			return true
	# The player coming down that lane counts as well.
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var end: Vector2 = (sg["pts"] as PackedVector2Array)[1]
	var start: Vector2 = (sg["pts"] as PackedVector2Array)[0]
	var q := Geometry2D.get_closest_point_to_segment(pp, start, end)
	if q.distance_to(pp) < 2.5:
		var dist := q.distance_to(end)
		if dist / maxf(player.get_speed_kmh() / 3.6, 1.5) < YIELD_WINDOW:
			return true
	return false


func _player_in_junction(node_id: int) -> bool:
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var nd: Dictionary = net.nodes[node_id]
	if (nd["p"] as Vector2).distance_to(pp) > 30.0:
		return false
	var poly: PackedVector2Array = nd["poly"]
	return poly.size() >= 3 and Geometry2D.is_point_in_polygon(pp, poly)


# ------------------------------------------------------------------ visuals
func _place(car: Dictionary, moved: float) -> void:
	var wb: float = car["wb"]
	var front := _path_point(car, wb * 0.5)
	var rear := _path_point(car, -wb * 0.5)
	var fwd := (front - rear).normalized()
	if fwd == Vector2.ZERO:
		fwd = Vector2(0, -1)
	var mid := (front + rear) * 0.5
	var lat: float = car.get("lat", 0.0)
	if lat != 0.0:
		# The driver's right (ccw side): off the lane's centre line.
		mid += Vector2(-fwd.y, fwd.x) * lat
	var yaw := atan2(-fwd.x, -fwd.y)
	var node: AnimatableBody3D = car["node"]
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0.0, mid.y))
	var ahead := (_path_point(car, wb * 0.5 + 2.0) - front).normalized()
	var steer := fwd.angle_to(ahead) * 1.4 if ahead != Vector2.ZERO else 0.0
	car["spin"] = float(car["spin"]) + moved / float(car["radius"])
	if car.has("spins"):
		for k in 4:
			var pv: Node3D = car["pivots"][k]
			var sp: Node3D = car["spins"][k]
			if pv and k < 2:
				pv.basis = Basis(Vector3.UP, -steer)
			if sp:
				# Each wheel by its own size (a tractor's big rear wheels turn slower).
				sp.rotation.x = -float(car["spin"]) * float(car["radii"][k])
	else:
		var wheels: Array = car["wheels"]
		for k in wheels.size():
			var flip := Basis(Vector3.UP, PI) if k % 2 == 1 else Basis()
			var st := Basis(Vector3.UP, -steer) if k < 2 else Basis()
			(wheels[k] as Node3D).basis = st * Basis(Vector3.RIGHT, -float(car["spin"])) * flip


## Stop lamps while braking or standing; the indicator before a turn.
func _update_lamps(car: Dictionary) -> void:
	if not car.has("lamps"):
		return
	var sig := ""
	var seg: int = car["seg"]
	var plan: Array = car["plan"]
	var turn_seg := -1
	if _segs[seg]["conn"]:
		turn_seg = seg
	elif not plan.is_empty() and float(_segs[seg]["len"]) - float(car["s"]) < SIGNAL_BEFORE:
		turn_seg = plan[0]
	if turn_seg >= 0 and _segs[turn_seg]["conn"]:
		var t := str(_segs[turn_seg]["ref"]["turn"])
		if t == "left" or t == "uturn":
			sig = "left"
		elif t == "right":
			sig = "right"
	var lit := fmod(_blink_t, 0.667) < 0.333
	var mode := str(car.get("mode", "drive"))
	if mode == "pull":
		sig = "right"
	var hazard := mode == "stopped"
	var want := {"brake": bool(car.get("braking", false)), "left": (sig == "left" or hazard) and lit,
			"right": (sig == "right" or hazard) and lit}
	var state: Dictionary = car["lamp_state"]
	for g in want:
		if state.get(g, null) == want[g]:
			continue
		state[g] = want[g]
		for entry in car["lamps"][g]:
			(entry[0] as MeshInstance3D).set_surface_override_material(0, entry[2] if want[g] else entry[1])


func _show(car: Dictionary, on: bool) -> void:
	var node: AnimatableBody3D = car["node"]
	node.visible = on
	(node.get_child(0) as CollisionShape3D).disabled = not on
	if not on:
		node.global_position = Vector3(0, -50, 0)


func _model_parts(path: String, plate_y: Array) -> Array:
	if _meshes.has(path):
		return _meshes[path]
	var root: Node = (load(path) as PackedScene).instantiate()
	var body: Mesh = null
	var wheel: Mesh = null
	var wheels := {}
	for c in root.find_children("*", "Node3D", true, false):
		var n := c as Node3D
		if n is MeshInstance3D:
			if String(n.name).begins_with("NpcWheel"):
				wheel = (n as MeshInstance3D).mesh
			else:
				body = (n as MeshInstance3D).mesh
		elif String(n.name).begins_with("Wheel_"):
			wheels[String(n.name).substr(6, 2)] = n.position
	root.free()
	var plates := []
	if body:
		var tm := TriangleMesh.new()
		tm.create_from_faces(body.get_faces())
		for k in 2:
			var side := -1.0 if k == 0 else 1.0
			var hit := tm.intersect_ray(Vector3(0, float(plate_y[k]), side * 4.0), Vector3(0, 0, -side))
			if not hit.is_empty():
				plates.append(hit["position"] + Vector3(0, 0, side * 0.01))
	# The body with its four wheels as one mesh: one draw for a car seen from
	# afar (its wheels then do not turn - not visible at that size).
	var merged: ArrayMesh = null
	if body and wheel:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s in body.get_surface_count():
			st.append_from(body, s, Transform3D.IDENTITY)
		for corner in wheels:
			var xf := Transform3D(Basis(Vector3.UP, PI) if String(corner).ends_with("R") else Basis(), wheels[corner])
			for s in wheel.get_surface_count():
				st.append_from(wheel, s, xf)
		merged = st.commit()
	var parts := [body, wheel, wheels, plates, merged]
	_meshes[path] = parts
	return parts


func _body(spec_front: float, spec_rear: float, half_w: float, height := 1.45) -> AnimatableBody3D:
	var root := AnimatableBody3D.new()
	root.name = "TrafficCar"
	root.sync_to_physics = false
	root.collision_layer = LAYER_OBSTACLE
	root.collision_mask = 0
	root.add_to_group("obstacle", true) # the player's car thumps into it (Car.obstacle_hit)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# A car's box from 0.15 m to 1.45 m; a taller vehicle's up to its roof.
	var top := maxf(height, 1.45)
	box.size = Vector3(half_w * 2.0, top - 0.15, spec_front + spec_rear)
	shape.shape = box
	shape.position = Vector3(0, (top + 0.15) * 0.5, (spec_rear - spec_front) * 0.5)
	root.add_child(shape)
	return root


## The light version only (low quality): one body mesh, four wheels.
func _make_car_light(model: Array, colour: Color) -> Dictionary:
	var spec: Dictionary = Car.MODELS[model[0]]
	var parts := _model_parts(model[1], [model[2], model[3]])
	var root := _body(spec["front"], spec["rear"], spec["half_width"], spec.get("height", 1.45))
	var paint := ShaderMaterial.new()
	paint.shader = load("res://assets/shaders/car_parked.gdshader")
	paint.set_shader_parameter("use_instance", false)
	paint.set_shader_parameter("paint_color", colour)
	var body := MeshInstance3D.new()
	body.mesh = parts[4] if parts[4] else parts[0]
	body.material_override = paint
	body.visibility_range_end = 420.0
	root.add_child(body)
	var wheels: Array = [] # merged into the body: they do not turn on this level
	var wpos: Dictionary = parts[2]
	add_child(root)
	var wb := 2.55
	if wpos.has("FL") and wpos.has("RL"):
		wb = absf((wpos["RL"] as Vector3).z - (wpos["FL"] as Vector3).z)
	return {"node": root, "wheels": wheels, "wb": wb, "radius": 0.3, "spin": 0.0, "v": 0.0,
			"half_len": (float(spec["front"]) + float(spec["rear"])) * 0.5, "seg": 0, "s": 0.0, "prev": -1, "plan": []}


## The game's own model near the camera (lamps, plates, tinted windows, no
## cabin), the light one beyond _hlod.
func _make_car_full(model: Array, colour: Color) -> Dictionary:
	var cid: String = model[0]
	var spec: Dictionary = Car.MODELS[cid]
	var root := _body(spec["front"], spec["rear"], spec["half_width"], spec.get("height", 1.45))
	var m: Node3D = (load(spec["path"]) as PackedScene).instantiate()
	m.name = "Model"
	root.add_child(m)
	for n in ["Interior", "SteeringPivot", "GaugeSpeed", "GaugeRpm", "CollisionHull"]:
		var x := m.find_child(n, true, false)
		if x:
			x.get_parent().remove_child(x)
			x.free()
	Car._apply_materials(m, colour)
	var tint := StandardMaterial3D.new()
	tint.albedo_color = Color(0.02, 0.028, 0.034)
	tint.metallic = 0.35
	tint.roughness = 0.04
	var lamps := {}
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		if mm.name.begins_with("Lamp_"):
			lamps[String(mm.name)] = mm
		for sfc in mm.mesh.get_surface_count():
			var src := mm.mesh.surface_get_material(sfc)
			if src and src.resource_name == "window":
				mm.set_surface_override_material(sfc, tint)
	Car.smooth_lamps(lamps, spec.get("smooth_lamps", []))
	var drawn := Car.headlamp_materials(lamps, m) if spec.get("lamp_shader", false) else {}
	var pm := _new_plate_mat()
	Car.add_plates(m, spec, pm)
	var groups := {"brake": [], "left": [], "right": []}
	var red := Car._emissive(Color(1.0, 0.06, 0.04), 6.0)
	var orange := Car._emissive(Color(1.0, 0.52, 0.05), 6.0)
	ShaderWarmup.register(red)
	ShaderWarmup.register(orange)
	for n in lamps:
		var mi: MeshInstance3D = lamps[n]
		var off: Material = drawn[n][0] if drawn.has(n) else mi.get_active_material(0)
		if drawn.has(n):
			for sfc in mi.mesh.get_surface_count():
				mi.set_surface_override_material(sfc, off)
		var on_turn: Material = drawn[n][1] if drawn.has(n) else orange
		if n in ["Lamp_Brake", "Lamp_Tail"]:
			groups["brake"].append([mi, off, red])
		elif n in ["Lamp_TurnFL", "Lamp_TurnRL", "Lamp_TurnSL"]:
			groups["left"].append([mi, off, on_turn])
		elif n in ["Lamp_TurnFR", "Lamp_TurnRR", "Lamp_TurnSR"]:
			groups["right"].append([mi, off, on_turn])
	for gi in m.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = _hlod
	var parts := _model_parts(model[1], [model[2], model[3]])
	# (A far model with its wheels in the body has no NpcWheel: parts[1] null.)
	if parts[0]:
		var far := ShaderMaterial.new()
		far.shader = load("res://assets/shaders/car_parked.gdshader")
		far.set_shader_parameter("use_instance", false)
		far.set_shader_parameter("paint_color", colour)
		var body := MeshInstance3D.new()
		body.name = "FarBody"
		body.mesh = parts[4] if parts[4] else parts[0]
		body.material_override = far
		body.visibility_range_begin = _hlod
		body.visibility_range_end = 420.0
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(body)
	# The shadow: the light proxy, as on the player's car.
	if spec.has("lod") and ResourceLoader.exists(spec["lod"]):
		var src := (load(spec["lod"]) as PackedScene).instantiate()
		for lm in src.find_children("*", "MeshInstance3D", true, false):
			var proxy := MeshInstance3D.new()
			proxy.mesh = (lm as MeshInstance3D).mesh
			proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			proxy.transform = Car.chain_to(lm, src)
			proxy.visibility_range_end = 60.0
			m.add_child(proxy)
		src.free()
	add_child(root)
	var pivots: Array[Node3D] = []
	var spins: Array[Node3D] = []
	for corner in ["FL", "FR", "RL", "RR"]:
		pivots.append(m.find_child("Wheel_" + corner, true, false) as Node3D)
		spins.append(m.find_child("Spin_" + corner, true, false) as Node3D)
	var wb := 2.55
	var radius := 0.29
	if pivots[0] and pivots[2]:
		wb = absf(pivots[2].position.z - pivots[0].position.z)
		radius = maxf(pivots[0].position.y, 0.25)
	# Spin of wheel k = the front wheel's angle * radii[k].
	var radii: Array[float] = []
	for pv in pivots:
		radii.append(radius / maxf(pv.position.y, 0.2) if pv else 1.0)
	return {"node": root, "pivots": pivots, "spins": spins, "wb": wb, "radius": radius, "radii": radii, "spin": 0.0,
			"v": 0.0,
			"lamps": groups, "lamp_state": {}, "half_len": (float(spec["front"]) + float(spec["rear"])) * 0.5,
			"seg": 0, "s": 0.0, "prev": -1, "plan": [], "plate_mat": pm}


# ------------------------------------------------------------------ patrol API
## What the radar, the HUD and the stop show about car i.
func info(i: int) -> Dictionary:
	var car: Dictionary = cars[i]
	var sg: Dictionary = _segs[car["seg"]]
	var lane: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
	var limit := roundi(float(lane["speed"]) * 3.6)
	var node: Node3D = car["node"]
	var spec: Dictionary = Car.MODELS[str(MODELS[int(car.get("model", 0))][0])]
	return {"plate": str(car.get("plate", "")), "kind": str(MODELS[int(car.get("model", 0))][5]),
			"model": str(MODELS[int(car.get("model", 0))][0]),
			"colour": Loc.t("col.%d" % int(car.get("colour", 0))), "kmh": float(car["v"]) * 3.6, "limit": limit,
			"pos": node.global_position, "uid": int(car.get("uid", 0)), "mode": str(car.get("mode", "drive")),
			"edge": int(lane["edge"]), "index": i,
			# The vehicle's size (m): where its driver steps out, where to stop behind it.
			"half_len": float(car["half_len"]), "half_width": float(spec["half_width"]), "rear": float(spec["rear"])}


func is_active(i: int) -> bool:
	return i >= 0 and i < cars.size() and bool(cars[i]["active"])


## The active car nearest the axis of a cone from `from` along `dir` (unit),
## within `max_dist` m and `cos_half` of the axis; -1 if none.
func target_in_cone(from: Vector3, dir: Vector3, max_dist: float, cos_half: float) -> int:
	var best := -1
	var best_c := cos_half
	for i in cars.size():
		if not cars[i]["active"]:
			continue
		var p: Vector3 = (cars[i]["node"] as Node3D).global_position + Vector3(0, 0.8, 0)
		var to := p - from
		var d := to.length()
		if d < 3.0 or d > max_dist:
			continue
		var c := to.dot(dir) / d
		# Nearer cars win a near tie (they hide the ones behind).
		c += (1.0 - d / max_dist) * 0.002
		if c > best_c:
			best_c = c
			best = i
	return best


## The car the patrol is right behind: ahead within `max_dist` m, heading
## the same way; -1 if none.
func car_ahead_of(pos: Vector3, fwd: Vector3, max_dist := 45.0) -> int:
	var best := -1
	var bd := max_dist
	var f2 := Vector2(fwd.x, fwd.z).normalized()
	for i in cars.size():
		var car: Dictionary = cars[i]
		if not car["active"] or str(car.get("mode", "drive")) == "stopped":
			continue
		var node: Node3D = car["node"]
		var to := Vector2(node.global_position.x - pos.x, node.global_position.z - pos.z)
		var along := to.dot(f2)
		if along < 3.0 or along > bd or absf(to.cross(f2)) > 4.5:
			continue
		var heading := -Vector2(node.global_transform.basis.z.x, node.global_transform.basis.z.z)
		if heading.dot(f2) < 0.6:
			continue
		bd = along
		best = i
	return best


## The patrol signals car i to stop: it pulls over to the right, or (some
## of them, more often the ones with something to hide) runs. Returns the
## mode it took.
func request_stop(i: int, chance_flee := -1.0) -> String:
	var car: Dictionary = cars[i]
	if str(car.get("mode", "drive")) in ["pull", "stopped"]:
		return str(car["mode"])
	var p := chance_flee
	if p < 0.0:
		p = 0.05 + (0.18 if car.get("speeder", false) else 0.0) + float(car.get("guilt", 0.0))
	car["tracked"] = true
	if _rng.randf() < p:
		car["mode"] = "flee"
		car["committed"] = true
		return "flee"
	var v: float = car["v"]
	car["mode"] = "pull"
	car["stop_in"] = clampf(v * v / (2.0 * 2.0) + 12.0, 14.0, 70.0)
	return "pull"


## A runaway that the patrol has kept close behind gives up and pulls over.
func give_up(i: int) -> void:
	var car: Dictionary = cars[i]
	if str(car.get("mode", "")) == "flee":
		car["mode"] = "drive"
		request_stop(i, 0.0)


## The stop is over: the car drives on (more carefully for a while).
func release(i: int) -> void:
	var car: Dictionary = cars[i]
	car["mode"] = "drive"
	car["lat_target"] = 0.0
	car["tracked"] = false
	car["speeder"] = false
	car["drive"] = minf(float(car["drive"]), 0.98)
	car["committed"] = false


## Whether a segment (a lane, or a turn path: its outgoing lane's road) is
## out of town.
func _seg_rural(sg: Dictionary) -> bool:
	var lane: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
	return net.is_rural_edge(int(lane["edge"]))
