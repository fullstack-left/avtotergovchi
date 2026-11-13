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
			{"vmax": 70.0, "accel": 0.55, "speeder": 0.15, "keep_right": true, "bus_stops": true,
			"colours": [0, 0, 0, 7, 7, 1]}],
	["truck", "res://assets/cars/lod/truck_npc.glb", 0.52, 0.59, 5, "yuk_mashinasi",
			{"vmax": 80.0, "accel": 0.6, "speeder": 0.4, "keep_right": true, "colours": [0, 0, 0, 1, 4, 5, 6]}],
	["towtruck", "res://assets/cars/lod/towtruck_npc.glb", 0.52, 0.59, 2, "evakuator",
			{"vmax": 80.0, "accel": 0.6, "speeder": 0.4, "keep_right": true, "colours": [7, 7, 0]}],
	["tractor", "res://assets/cars/lod/tractor_npc.glb", 1.0, 1.0, 3, "traktor",
			{"rural": true, "vmax": 28.0, "accel": 0.45, "speeder": 0.0, "keep_right": true, "colours": [5]}],
] # [Car.MODELS id, light model, front / rear plate height, share, kind (the HUD's word), options]
## Per-vehicle driving (MODELS[i][6], all optional): vmax = top speed it
## keeps to (km/h), accel = share of the usual acceleration, speeder = share
## of the usual chance to be a speeder, rural = only on the country roads
## (RoadNetwork.is_rural_edge), colours = COLOURS indices it is painted in
## (repeat one to make it likelier), keep_right = a slow or big vehicle that
## keeps to the outer lane of a road with two lanes each way (the faster
## cars then go by on the inner one), bus_stops = a bus that calls at the
## country road's stops (RuralBuilder._bus_stop).
## Speeds out of town by the speed table in the user's sources
## (videodarslar/manbalar/tezliklar.pdf p. 7): buses 80, lorries over 3.5 t
## 80, farm machines 30 km/h; the vmax values stay under those.
const NO_OPTIONS := {}
const BEACON_SHADER := preload("res://assets/shaders/car_beacon.gdshader")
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
## A car stopped by the patrol stands at the kerb (its side 5 cm off it,
## _kerb_lat); out of town this far (m) right of the outer lane's centre,
## on the shoulder.
const PULL_LAT_RURAL := 3.0
## Bus stops (country road): the bay's middle from the road's centre line
## (RuralBuilder: bay EDGE..EDGE + 3 m), where the bus looks for a stop
## ahead (m), how long it stands (s), and how long it waits for a gap in the
## lane before it pulls out anyway (s, nobody close behind).
const BAY_OFF := RuralBuilder.EDGE + 1.5
const BUS_LOOK := 160.0
const BUS_DWELL := Vector2(8.0, 20.0)
const BUS_MERGE_MAX := 25.0
## Sideways speed (m/s) and the most the body turns towards it (as dlat/ds).
const LAT_SPEED := 0.9
const LAT_SPEED_BUS := 1.5
const SLOPE_MAX := 0.22
## Ticks between two measurements of the bend ahead (_bend_speed).
const BEND_TICKS := 4
## Beyond this distance (m) from the player a car out of the camera's view
## is driven every second tick.
const HALF_RATE_FROM := 150.0
## The lamp groups of a near model, in _update_lamps' bit order.
const LAMP_GROUPS := ["brake", "left", "right"]
## The player's car hitting a traffic car (on_player_contact): the cars are
## kinematic (infinite mass to the physics), so the momentum is shared here
## by these masses (kg), with a little bounce (HIT_BOUNCE); the hit car skids
## to a stop (HIT_DECEL m/s², its sideways shove and turn too) and stands
## with its hazards on for HIT_STAND s before it drives on.
const MASS := {"bus": 11000.0, "truck": 7000.0, "towtruck": 7000.0, "tractor": 4500.0, "gazelle": 2800.0,
		"damas": 1000.0, "spark": 950.0}
const MASS_CAR := 1250.0
const HIT_BOUNCE := 0.15
const HIT_DECEL := 7.0
const HIT_STAND := 6.0
const HIT_LAT_MAX := 1.6
const HIT_DECEL_LAT := 8.0 # sliding sideways on its tyres

signal car_escaped(index: int)
signal car_stopped(index: int)
## A driver broke a rule just now ("red": into a junction on red;
## "overtake": over the double solid centre line). PatrolDirector decides
## whether the inspector or a camera saw it.
signal violation(index: int, kind: String)

## Violators (docs/04 section 4), see the "violators" section below. Shares
## of the drivers; most of them never meet the chance (a light turning
## yellow just ahead, a slow car ahead on the open road), so a violation
## near the player is occasional. --test-redlight / --test-overtake set 1.
const RED_RUNNER_SHARE := 0.12
## A runner goes in only this long after its light turned red: the crossing
## road still stands then (ALL_RED_S + RED_YELLOW_S = 2.5 s before its green).
const RED_RUN_WINDOW := 1.5
const OVERTAKER_SHARE := 0.45 # of the speeders
## Overtaking: the oncoming lane empty this far ahead (m) to start; the next
## junction at least this far (m); something coming closer than OT_ABORT_S
## seconds of closing - back in; one driver at most every OT_COOL s.
const OT_CLEAR := 420.0
const OT_ROOM := 400.0
const OT_ABORT_S := 3.0
const OT_COOL := 45.0
const OT_MAX_S := 24.0
const OT_LAT_SPEED := 1.8
const OT_SPEED_MIN := 25.0 # m/s: only where the limit is 90+ km/h (not in the villages, not at the post)
var red_share := RED_RUNNER_SHARE
var overtake_share := OVERTAKER_SHARE
var _ot_active: Array[int] = []
var _region_ready := false
var _rl := PackedVector2Array() # the country road's centre line (chainage)
var _rc := PackedFloat32Array()
var _ot_junctions := PackedFloat32Array() # chainages of the junctions on it
var _seg_trassa := PackedByteArray()
var _player_ch := -1.0
var _viol_count := {"red": 0, "overtake": 0, "abort": 0}

var net: RoadNetwork
var signals: SignalController
var player: Car
var camera: Camera3D
var cars: Array[Dictionary] = []
var target_count := 24
## Segments: lanes first (index = lane id), then turn paths (lanes.size() + id):
## {pts, cum, len, speed, conn (bool), ref, next: Array[int], stop}
var _segs: Array[Dictionary] = []
## The same segments' geometry in typed arrays (the hot path reads these:
## no Dictionary lookups, no Array per point).
var _seg_pts: Array[PackedVector2Array] = []
var _seg_cum: Array[PackedFloat32Array] = []
var _seg_len := PackedFloat32Array()
var _seg_conn := PackedByteArray()
var _seg_rural_b := PackedByteArray()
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
## Head and tail lamps lit (the evening, night and rain looks, as
## Weather.setup lights the player's).
var lamps_on := false
## The country road's bus stops: {id, p: bay middle, dir: the traffic's way}.
var _bus_stops: Array[Dictionary] = []
var _lamp_mats := {}
## The far models with their distance levels (tests/bake_far_lods.gd sets
## `baking` and saves _model_parts(...)[4] here).
const FAR_BAKED_DIR := "res://assets/cars/lod/baked/"
var baking := false
## Time spent merging the near models at load (printed with --perf).
var merge_us := 0
## The camera's position this tick (_place: is the near model shown).
var _cam_p := Vector3.ZERO


func setup(p_net: RoadNetwork, p_signals: SignalController, p_player: Car, p_camera: Camera3D, quality: int,
		seed_ := -1) -> void:
	name = "TrafficSystem"
	net = p_net
	signals = p_signals
	player = p_player
	if player != null and not player.body_entered.is_connected(on_player_contact):
		player.body_entered.connect(on_player_contact)
	camera = p_camera
	if seed_ >= 0:
		_rng.seed = seed_
	else:
		_rng.randomize()
	_log = "--traffic-log" in OS.get_cmdline_user_args()
	lamps_on = EnvironmentSetup.weather() != "day"
	_find_bus_stops()
	var mobile := Settings.is_mobile()
	target_count = [16, 26, 34][clampi(quality, 0, 2)]
	if mobile:
		target_count = [10, 14, 18][clampi(quality, 0, 2)]
	target_count = roundi(target_count * [0.6, 1.0, 1.35][clampi(int(Settings.get_value("traffic_density")), 0, 2)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--traffic="):
			target_count = int(arg.substr(10))
		elif arg.begins_with("--traffic-seed="):
			# The same traffic every run (before / after comparisons).
			_rng.seed = int(arg.substr(15))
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
		car["half_w"] = float(Car.MODELS[MODELS[k][0]]["half_width"])
		car["colour"] = ci
		car["active"] = false
		_show(car, false)
		cars.append(car)
	if "--perf" in OS.get_cmdline_user_args():
		print("TRAFFIC merged %d near models in %.1f ms" % [cars.size(), merge_us / 1000.0])
	# At the start (under the loading page) the cars may appear in view too.
	for i in cars.size():
		_try_spawn(i, true)


## The bus stops of the country road (its "bus_stop" features: chainage and
## side, +1 = the ccw side, which is the right of the traffic going up the
## chainage).
func _find_bus_stops() -> void:
	_bus_stops.clear()
	if net.region.is_empty():
		return
	for f in net.region.get("features", []):
		if str(f["kind"]) != "bus_stop":
			continue
		var s := float(f["s"])
		var side := float(f["side"])
		var d := net.region_dir(s)
		_bus_stops.append({"id": _bus_stops.size(), "p": net.region_point(s) + Vector2(-d.y, d.x) * side * BAY_OFF,
				"dir": d * side})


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
	for sg in _segs:
		_seg_pts.append(sg["pts"])
		_seg_cum.append(sg["cum"])
		_seg_len.append(float(sg["len"]))
		_seg_conn.append(1 if sg["conn"] else 0)
		_seg_rural_b.append(1 if _seg_rural(sg) else 0)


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


## Point at distance s along segment i; past either end it goes on along
## the end piece's direction (as _seg_point's point + direction * overshoot).
func _seg_xy(i: int, s: float) -> Vector2:
	var pts := _seg_pts[i]
	var cum := _seg_cum[i]
	var n := pts.size()
	var k := 1
	while k < n - 1 and cum[k] < s:
		k += 1
	var a := pts[k - 1]
	var b := pts[k]
	var seg := maxf(cum[k] - cum[k - 1], 0.0001)
	var t := (s - cum[k - 1]) / seg
	if t < 0.0 and k == 1:
		return a + (b - a) * t
	if t > 1.0 and k == n - 1:
		return a + (b - a) * t
	return a.lerp(b, clampf(t, 0.0, 1.0))


## Point at `off` metres from the car's position along its path (forward
## into the planned segments, backward into the previous one).
func _path_point(car: Dictionary, off: float) -> Vector2:
	var seg: int = car["seg"]
	var s: float = float(car["s"]) + off
	if s < 0.0:
		var prev: int = car["prev"]
		if prev >= 0:
			return _seg_xy(prev, maxf(_seg_len[prev] + s, 0.0))
		return _seg_xy(seg, s)
	var plan: Array = car["plan"]
	var k := 0
	var n := plan.size()
	while s > _seg_len[seg] and k < n:
		s -= _seg_len[seg]
		seg = plan[k]
		k += 1
	return _seg_xy(seg, s)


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
		if opt.get("keep_right", false) and int(sg["ref"]["index"]) < int(sg["ref"]["count"]) - 1 				and _rng.randf() < 0.9:
			continue # a bus, a lorry, a tractor: the outer lane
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
		car["slope"] = 0.0
		car["still"] = 0.0
		car["merge_left"] = false
		car["bus"] = {}
		car["bus_last"] = -1
		car["bus_scan"] = _rng.randf() * 0.5
		car["bend_n"] = 0 # the bend ahead measured on the first tick
		car["hit_t"] = 0.0
		car["yaw_off"] = 0.0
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
	if camera != null:
		_cam_p = camera.global_position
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
		if _seg_conn[seg] == 1:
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
		var rural := _seg_rural_b[int(car["seg"])] == 1
		var far := DESPAWN_RURAL if rural else DESPAWN
		var mode := str(car.get("mode", "drive"))
		if mode == "flee" and d > 460.0:
			# Got away.
			car_escaped.emit(i)
			_despawn(i)
			continue
		var tracked: bool = car.get("tracked", false)
		if mode == "pull" or mode == "stopped" or tracked:
			far = 900.0
		var unseen := d > HALF_RATE_FROM and not _in_view(p)
		if d > far or (d > far - 70.0 and unseen and mode == "drive" and not tracked):
			_despawn(i)
			continue
		# Far off and out of sight: driven every second tick with the time of
		# both (nobody sees the steps; the time a car is owed is kept, so it
		# keeps its pace exactly).
		var step := dt + float(car.get("owed", 0.0))
		if unseen and mode == "drive" and not tracked and (Engine.get_physics_frames() + i) % 2 == 1:
			car["owed"] = step
			continue
		car["owed"] = 0.0
		_drive(i, car, step)
	if _log:
		_log_t += dt
		if _log_t > 5.0:
			_log_t = 0.0
			var n := 0
			var moving := 0
			var stuck := 0 # standing over 40 s in "drive" (a long red is ~30 s)
			var longest := 0.0
			var bus_at := 0
			for c in cars:
				if c["active"]:
					n += 1
					if float(c["v"]) > 1.0:
						moving += 1
					var still := float(c.get("still", 0.0)) if str(c.get("mode", "drive")) == "drive" else 0.0
					if still > 40.0:
						stuck += 1
					longest = maxf(longest, still)
					if not (c.get("bus", NO_OPTIONS) as Dictionary).is_empty():
						bus_at += 1
			print("TRAFFIC active=%d moving=%d stuck40=%d longest_still=%.0f at_bus_stop=%d" % [n, moving,
					stuck, longest, bus_at])
			_log_violators()


func _despawn(i: int) -> void:
	var car: Dictionary = cars[i]
	car["active"] = false
	car["mode"] = "drive"
	car["tracked"] = false
	_plates_used.erase(int(car.get("plate_i", -1)))
	_show(car, false)


func _drive(i: int, car: Dictionary, dt: float) -> void:
	if float(car.get("hit_t", 0.0)) > 0.0:
		_drive_hit(car, dt)
		return
	var seg: int = car["seg"]
	var sg: Dictionary = _segs[seg]
	var s: float = car["s"]
	var v: float = car["v"]
	var half_len: float = car["half_len"]
	var my_hw: float = car.get("half_w", 0.9)
	var mode := str(car.get("mode", "drive"))
	if int(car.get("viol_uid", -1)) != int(car.get("uid", 0)):
		_roll_violator(car)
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
	# The bend ahead, measured again every BEND_TICKS ticks (it changes
	# slowly; at 60 Hz the car is at most 1/15 s late into a bend).
	var bend_n := int(car.get("bend_n", 0)) - 1
	if bend_n <= 0:
		car["v_bend"] = _bend_speed(car)
		bend_n = BEND_TICKS
	car["bend_n"] = bend_n
	v0 = minf(v0, float(car["v_bend"]))
	var gap := INF
	var lead_v := 0.0
	var dodge := 0.0
	# The car ahead on this segment and on the planned ones. A fast car
	# looks far enough to slow down smoothly for a slow one (a tractor seen
	# only 90 m ahead at 100 km/h made it brake hard).
	var acc := -s
	var look := maxf(90.0, v * 7.0)
	var my_lat: float = car.get("lat", 0.0)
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
			var olat := absf(float(other.get("lat", 0.0)) - my_lat)
			if olat > float(other.get("half_w", 0.9)) + my_hw + 0.3:
				continue # beside the lane (a bus in its bay, a car on the shoulder)
			if olat > 0.6 and _standing(other):
				# Pulled over: drive round it (a little to the left) instead of
				# queueing behind it.
				if g < 30.0 and g > -6.0:
					dodge = -1.4
				continue
			if g < gap:
				gap = g
				lead_v = other["v"]
		acc += _seg_len[cs]
		if acc > look:
			break
	# Somebody from a lane beside moving over into this one (a car pulling
	# over to the kerb across it, or standing there).
	if not sg["conn"]:
		var lane: Dictionary = sg["ref"]
		var e: Dictionary = net.edges[int(lane["edge"])]
		var lw: float = e["spec"]["lane_w"]
		var k_me := int(lane["index"])
		for l2 in (e["lanes"] if lane["forward"] else e["lanes_back"]):
			if int(l2) == seg:
				continue
			for j in _on_seg.get(int(l2), []):
				var other: Dictionary = cars[j]
				var olat2: float = other.get("lat", 0.0)
				if absf(olat2) < 0.3:
					continue
				var rel := float(int(net.lanes[int(l2)]["index"]) - k_me) * lw + olat2 - my_lat
				if absf(rel) > float(other.get("half_w", 0.9)) + my_hw + 0.3:
					continue
				var g: float = float(other["s"]) - s - half_len - float(other["half_len"])
				if g < -1.0:
					continue
				if absf(rel) > 0.6 and _standing(other):
					if g < 30.0:
						dodge = -1.4 if rel > 0.0 else 1.4
					continue
				if g < gap:
					gap = g
					lead_v = other["v"]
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
	# An overtaker coming at it in its own lane (set by that car's scan).
	if Engine.get_physics_frames() - int(car.get("ot_block_f", -100)) < 20 and mode != "stopped":
		var bg := float(car["ot_block"])
		if bg < gap:
			gap = bg
			lead_v = 0.0
	var lat_speed := LAT_SPEED
	var a_boost := 1.0
	# Pulling over for the patrol: over to the kerb (on a road with two lanes
	# each way first into the outer lane, when nobody comes up it close
	# behind), to a stop there.
	if mode == "pull" or mode == "stopped":
		var kerb := _kerb_lat(car)
		var target := kerb.x
		var holding := false # still waiting for the outer lane to clear
		if mode == "stopped":
			target = my_lat
		elif kerb.y > 0.5:
			var lane_state := str(car.get("pull_lane", "wait"))
			car["pull_t"] = float(car.get("pull_t", 0.0)) + dt
			if lane_state == "wait":
				if _right_lanes_clear(car):
					lane_state = "go"
				elif float(car["pull_t"]) > 12.0:
					lane_state = "stay" # a busy road: at the edge of its own lane
				car["pull_lane"] = lane_state
			holding = lane_state == "wait"
			if lane_state != "go":
				target = kerb.z
			elif my_lat < target - 1.0:
				car["stop_in"] = maxf(float(car["stop_in"]), 12.0) # room to get over
		car["lat_target"] = target
		if mode == "pull":
			var stop_in: float = car["stop_in"]
			car["stop_in"] = stop_in - v * dt
			gap = minf(gap, maxf(stop_in, 0.0))
			lead_v = 0.0
			if holding:
				car["stop_in"] = maxf(float(car["stop_in"]), 10.0)
			if v < 0.2 and float(car["lat"]) > float(car["lat_target"]) - 0.06:
				car["mode"] = "stopped"
				if _log:
					var ln: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
					print("PULL stopped uid=%d lane %d of %d lat=%.2f kerb=%.2f (%s)" % [int(car.get("uid", 0)),
							int(ln["index"]), int(ln["count"]), float(car["lat"]), kerb.x, str(car.get("pull_lane", ""))])
				car_stopped.emit(i)
		else:
			gap = 0.0
			lead_v = 0.0
	elif mode == "flee":
		car["lat_target"] = dodge
		car["committed"] = true # through every light
	else:
		car["lat_target"] = dodge
		if str(car.get("ot", "")) != "" or (car.get("overtaker", false) and dodge == 0.0 and _on_trassa(seg)):
			var r := _overtake(i, car, sg, s, v, v0, gap, lead_v, dt)
			if not r.is_empty():
				v0 = r["v0"]
				gap = r["gap"]
				lead_v = r["lead_v"]
				lat_speed = OT_LAT_SPEED
				a_boost = r["boost"]
		if opt.get("bus_stops", false) and not _bus_stops.is_empty():
			var bg := _bus_stop(car, dt)
			if bg < gap:
				gap = bg
				lead_v = 0.0
			if not (car["bus"] as Dictionary).is_empty():
				lat_speed = LAT_SPEED_BUS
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
					_entered(i, car)
			else:
				if to_stop < gap:
					gap = to_stop
					lead_v = 0.0
				if v < 0.3:
					car["wait"] = float(car["wait"]) + dt
	# Intelligent-driver acceleration.
	# A runaway floors it.
	var a_max := A_MAX * float(opt.get("accel", 1.0)) * (2.0 if mode == "flee" else a_boost)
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
	car["still"] = float(car.get("still", 0.0)) + dt if v < 0.3 else 0.0
	# Sideways towards the target (pulling over, round a stopped car); the
	# body turns a little towards where it is going sideways.
	var lt: float = car.get("lat_target", 0.0)
	var lat_rate := lat_speed * dt * clampf(v / 4.0, 0.25, 1.0)
	if mode == "stopped":
		lat_rate = 0.0
	var new_lat := move_toward(my_lat, lt, lat_rate)
	car["lat"] = new_lat
	var slope := 0.0
	if v > 0.3:
		slope = clampf((new_lat - my_lat) / (v * dt), -SLOPE_MAX, SLOPE_MAX)
	car["slope"] = lerpf(float(car.get("slope", 0.0)), slope, minf(dt * 5.0, 1.0))
	if car.get("merge_left", false) and absf(new_lat) < 0.2:
		car["merge_left"] = false
	var yo := float(car.get("yaw_off", 0.0))
	if yo != 0.0:
		# Straightening out after a hit, as it drives on.
		car["yaw_off"] = move_toward(yo, 0.0, (0.05 + v * 0.12) * dt)
	_advance(car, v * dt)
	_place(car, v * dt)
	_update_lamps(car)


## Pulling over: x = the sideways offset (m) from the car's lane centre to
## where it stops (at the kerb; out of town on the shoulder), y = lanes it
## crosses to get there, z = the furthest it goes inside its own lane.
func _kerb_lat(car: Dictionary) -> Vector3:
	var sg: Dictionary = _segs[car["seg"]]
	var lane: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
	var spec: Dictionary = net.edges[int(lane["edge"])]["spec"]
	var lw: float = spec["lane_w"]
	var across := int(lane["count"]) - 1 - int(lane["index"])
	var hw: float = car.get("half_w", 0.85)
	var own := maxf(lw * 0.5 - hw - 0.1, 0.3)
	if spec.get("rural", false):
		return Vector3(across * lw + PULL_LAT_RURAL, across, own)
	return Vector3(across * lw + maxf(lw * 0.5 - hw - 0.05, 0.3), across, own)


## Nobody on the lanes to the right of car's (same road, same way) close
## beside it or coming up within a few seconds.
func _right_lanes_clear(car: Dictionary) -> bool:
	var sg: Dictionary = _segs[car["seg"]]
	if sg["conn"]:
		return false # not across a junction: once on the next lane
	var lane: Dictionary = sg["ref"]
	var e: Dictionary = net.edges[int(lane["edge"])]
	var s: float = car["s"]
	for l2 in (e["lanes"] if lane["forward"] else e["lanes_back"]):
		if int(net.lanes[int(l2)]["index"]) <= int(lane["index"]):
			continue
		for j in _on_seg.get(int(l2), []):
			var o: Dictionary = cars[j]
			var ds: float = float(o["s"]) - s
			if ds > -(12.0 + float(o["v"]) * 2.5) and ds < 12.0:
				return false
	return true


## A bus calling at the country road's stops: finds the next stop on its
## side ahead, pulls into the bay and stands there with the right indicator,
## then signals left and pulls out when the lane behind is clear. Returns
## the gap to where it stops (INF: none); sets the sideways target.
## car["bus"]: {phase: "in" | "wait" | "out" | "merge", stop, p, lat, t}
func _bus_stop(car: Dictionary, dt: float) -> float:
	var b: Dictionary = car["bus"]
	var pos := _path_point(car, 0.0)
	var fwd := (_path_point(car, 2.0) - pos).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	if b.is_empty():
		car["bus_scan"] = float(car.get("bus_scan", 0.0)) - dt
		if float(car["bus_scan"]) > 0.0:
			return INF
		car["bus_scan"] = 0.5
		var sg: Dictionary = _segs[car["seg"]]
		# Only from the outer lane of the country road.
		if sg["conn"] or not _seg_rural(sg) or int(sg["ref"]["index"]) != int(sg["ref"]["count"]) - 1:
			return INF
		for st in _bus_stops:
			if int(st["id"]) == int(car.get("bus_last", -1)) or (st["dir"] as Vector2).dot(fwd) < 0.85:
				continue
			var to: Vector2 = (st["p"] as Vector2) - pos
			var ahead := to.dot(fwd)
			var side := to.dot(right)
			if ahead > 25.0 and ahead < BUS_LOOK and side > 3.0 and side < 9.0:
				if _stop_taken(int(st["id"])):
					break # another bus is calling there: on to the next stop
				b.merge({"phase": "in", "stop": int(st["id"]), "p": st["p"], "lat": side, "t": 0.0})
				_bus_log(car, "in", "%.0f m ahead, %.1f m right" % [ahead, side])
				break
		return INF
	var along := ((b["p"] as Vector2) - pos).dot(fwd)
	b["t"] = float(b["t"]) + dt
	match str(b["phase"]):
		"in":
			# Into the bay over the last ~60 m, the middle of the bus 2 m past
			# the shelter (its front door by the people waiting).
			var k := clampf((65.0 - along) / 50.0, 0.0, 1.0)
			car["lat_target"] = float(b["lat"]) * k * k * (3.0 - 2.0 * k)
			var to_stop := along + 2.0
			if to_stop < -6.0 or float(b["t"]) > 60.0:
				b["phase"] = "out" # overshot or held up: on its way
				b["t"] = 0.0
				return INF
			if float(car["v"]) < 0.2 and to_stop < 3.0 and float(car["lat"]) > float(b["lat"]) - 0.3:
				b["phase"] = "wait"
				b["t"] = 0.0
				b["dwell"] = _rng.randf_range(BUS_DWELL.x, BUS_DWELL.y)
				_bus_log(car, "wait", "%.0f s" % float(b["dwell"]))
				return 0.0
			return maxf(to_stop, 0.0) + GAP_MIN
		"wait":
			car["lat_target"] = float(b["lat"])
			if float(b["t"]) >= float(b.get("dwell", 10.0)):
				b["phase"] = "out"
				b["t"] = 0.0
			return 0.0
		"out":
			# Left indicator on; out when nobody comes up the lane behind (or,
			# after BUS_MERGE_MAX s of a busy road, when nobody is close).
			car["lat_target"] = car["lat"]
			var near := _lane_behind(car, pos, fwd)
			if near > 45.0 or (float(b["t"]) > BUS_MERGE_MAX and near > 12.0):
				b["phase"] = "merge"
				_bus_log(car, "out", "after %.0f s, behind %s m" % [float(b["t"]),
						"-" if near == INF else str(roundi(near))])
				b["t"] = 0.0
				return INF
			return 0.0
		"merge":
			car["lat_target"] = 0.0
			if absf(float(car["lat"])) < 0.15 or float(b["t"]) > 30.0:
				car["bus_last"] = int(b["stop"])
				_bus_log(car, "merged", "")
				car["bus"] = {}
	return INF


## Another bus is pulling into stop `id`, standing at it or pulling out.
func _stop_taken(id: int) -> bool:
	for c in cars:
		if c["active"]:
			var b: Dictionary = c.get("bus", NO_OPTIONS)
			if not b.is_empty() and int(b["stop"]) == id and str(b["phase"]) != "merge":
				return true
	return false


## Distance (m) to the nearest car (or the patrol) coming up this lane
## behind, less 3 s of its speed; INF if none within 120 m.
func _lane_behind(car: Dictionary, pos: Vector2, fwd: Vector2) -> float:
	var best := INF
	var segs: Array = [int(car["seg"])]
	if int(car.get("prev", -1)) >= 0:
		segs.append(int(car["prev"]))
	for sgi in segs:
		for j in _on_seg.get(sgi, []):
			var o: Dictionary = cars[j]
			if is_same(o, car) or absf(float(o.get("lat", 0.0))) > 2.0:
				continue
			var back := (pos - _path_point(o, 0.0)).dot(fwd)
			if back < -2.0 or back > 120.0:
				continue
			best = minf(best, back - float(o["v"]) * 3.0)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var to := pos - pp
	var back_p := to.dot(fwd)
	if back_p > -2.0 and back_p < 120.0 and absf(to.dot(Vector2(-fwd.y, fwd.x))) < 3.0:
		best = minf(best, back_p - maxf(player.get_forward_speed(), 0.0) * 3.0)
	return best


func _bus_log(car: Dictionary, what: String, more: String) -> void:
	if _log:
		var b: Dictionary = car["bus"]
		print("BUS uid=%d stop=%d %s %s" % [int(car.get("uid", 0)), int(b.get("stop", -1)), what, more])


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
	var lat: float = car.get("lat", 0.0)
	var d := 0.0
	var prev := _path_point(car, half_len - 1.5)
	while d < 26.0:
		var q := _path_point(car, half_len + d)
		if lat != 0.0:
			# Off its lane's line (pulling over, round a stopped car).
			var t := (q - prev).normalized()
			prev = q
			q += Vector2(-t.y, t.x) * lat
		for wp in near:
			if q.distance_squared_to(wp) < 1.8 * 1.8:
				return maxf(d - 2.5, -0.5)
		d += 1.5
	return INF


## Gap (m) to the player's car if it stands in this car's way, else INF.
## The player's whole footprint counts, not only its centre: a car standing
## across the lane, or at an angle with only a corner in it, is seen too.
func _player_gap(car: Dictionary) -> float:
	var pos := _path_point(car, 0.0)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	if pos.distance_squared_to(pp) > 60.0 * 60.0:
		return INF
	var f3 := -player.global_transform.basis.z
	var fwd := Vector2(f3.x, f3.z).normalized()
	if fwd == Vector2.ZERO:
		fwd = Vector2(0, -1)
	var side := Vector2(-fwd.y, fwd.x)
	var mid := pp + fwd * (player.body_front - player.body_rear) * 0.5
	var hl := (player.body_front + player.body_rear) * 0.5 + 0.3
	var hw := player.body_half_width + 0.3
	var my_hw: float = car.get("half_w", 0.9)
	var lat: float = car.get("lat", 0.0)
	var half_len: float = car["half_len"]
	var d := 0.0
	var prev := _path_point(car, half_len - 1.0)
	while d < 50.0:
		var q := _path_point(car, half_len + d)
		var t := (q - prev).normalized()
		prev = q
		if t == Vector2.ZERO:
			t = fwd
		var across := Vector2(-t.y, t.x)
		q += across * lat
		# This car's front edge here (a segment across the path, my_hw each
		# side) against the player's footprint (a box): their separating
		# distance along the player's axes.
		var rel := q - mid
		var ex := absf(rel.dot(side)) - hw - my_hw * absf(across.dot(side))
		var ez := absf(rel.dot(fwd)) - hl - my_hw * absf(across.dot(fwd))
		if ex < 0.0 and ez < 0.0:
			return maxf(d - 2.3, -0.5)
		d += 1.0 if d < 20.0 else 2.0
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
		if not go and car.get("red_runner", false):
			go = _runs_light(car, asp, node_id, edge_id, to_stop, v)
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
	# Moving sideways (into a bay, onto the shoulder, back): the body turns
	# that way a little.
	var slope: float = car.get("slope", 0.0)
	var head := fwd
	if absf(slope) > 0.002:
		head = (fwd + Vector2(-fwd.y, fwd.x) * slope).normalized()
	var yaw := atan2(-head.x, -head.y) + float(car.get("yaw_off", 0.0))
	var node: AnimatableBody3D = car["node"]
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0.0, mid.y))
	car["spin"] = float(car["spin"]) + moved / float(car["radius"])
	# The near model (its wheels, lamps) is hidden beyond _hlod: nothing to
	# turn or light there (a margin for the instances' own centres).
	var near := true
	if camera != null:
		var d2 := Vector2(mid.x - _cam_p.x, mid.y - _cam_p.z).length_squared()
		near = d2 < (_hlod + 8.0) * (_hlod + 8.0)
	car["near"] = near
	if not near:
		return
	var ahead := (_path_point(car, wb * 0.5 + 2.0) - front).normalized()
	var steer := fwd.angle_to(ahead) * 1.4 if ahead != Vector2.ZERO else 0.0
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


## Stop lamps while braking or standing; the indicator before a turn at a
## junction (not on a bend of the road), pulling over (right), back into the
## lane after a stop (left), a bus at its stop (right, then left to pull
## out); hazards while stopped by the patrol. Entries: [mesh, off, on,
## off at night (the tail lamp's dim red, else the off one)].
func _update_lamps(car: Dictionary) -> void:
	if not car.has("lamps") or not car.get("near", true):
		return # (beyond _hlod the lamps are hidden: set when the car comes near)
	var sig := 0 # 1 left, 2 right
	var seg: int = car["seg"]
	var plan: Array = car["plan"]
	var turn_seg := -1
	if _seg_conn[seg] == 1:
		turn_seg = seg
	elif not plan.is_empty() and _seg_len[seg] - float(car["s"]) < SIGNAL_BEFORE:
		turn_seg = plan[0]
	if turn_seg >= 0 and _seg_conn[turn_seg] == 1:
		var cref: Dictionary = _segs[turn_seg]["ref"]
		var t := str(cref["turn"])
		if (net.nodes[int(cref["node"])]["out"] as Array).size() >= 3 or t == "uturn":
			if t == "left" or t == "uturn":
				sig = 1
			elif t == "right":
				sig = 2
	var lit := fmod(_blink_t, 0.667) < 0.333
	var mode := str(car.get("mode", "drive"))
	if mode == "pull":
		sig = 2
	elif car.get("merge_left", false):
		sig = 1
	var bus: Dictionary = car.get("bus", NO_OPTIONS)
	if not bus.is_empty():
		sig = 2 if str(bus["phase"]) in ["in", "wait"] else 1
	var hazard := mode == "stopped" or float(car.get("hit_t", 0.0)) > 0.0
	# Bits: brake, left, right.
	var bits := (1 if car.get("braking", false) else 0) | (2 if (sig == 1 or hazard) and lit else 0) \
			| (4 if (sig == 2 or hazard) and lit else 0)
	var old := int(car.get("lamp_bits", -1))
	if bits == old:
		return
	car["lamp_bits"] = bits
	var groups: Dictionary = car["lamps"]
	for g in 3:
		var on := (bits >> g) & 1 == 1
		if old >= 0 and ((old >> g) & 1 == 1) == on:
			continue
		for entry in groups[LAMP_GROUPS[g]]:
			var m: Material = entry[2] if on else (entry[3] if lamps_on else entry[1])
			(entry[0] as MeshInstance3D).set_surface_override_material(0, m)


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
		st.index()
		merged = st.commit()
		# Simplified levels for the distance (the importer's own LODs are
		# lost in the merge): baked by tests/bake_far_lods.gd (~5 ms a model
		# here, several times that on a phone), else made now.
		var baked := FAR_BAKED_DIR + path.get_file().get_basename() + ".res"
		if not baking and ResourceLoader.exists(baked):
			merged = load(baked)
		else:
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, merged.surface_get_arrays(0))
			im.generate_lods(60.0, 25.0, [])
			merged = im.get_mesh()
	# The look's weights in UV (pipeline/vehicles/build_npc.py) or only in
	# the colour's alpha (the older far models).
	var look_uv: bool = body != null and (body.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
	var parts := [body, wheel, wheels, plates, merged, look_uv]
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
	paint.set_shader_parameter("look_uv", parts[5])
	paint.set_shader_parameter("lamps", _lamp_k() if lamps_on else 0.0)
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
	var red := _lamp_mat("brake")
	var orange := _lamp_mat("turn")
	for n in lamps:
		var mi: MeshInstance3D = lamps[n]
		var off: Material = drawn[n][0] if drawn.has(n) else mi.get_active_material(0)
		if drawn.has(n):
			for sfc in mi.mesh.get_surface_count():
				mi.set_surface_override_material(sfc, off)
		var on_turn: Material = drawn[n][1] if drawn.has(n) else orange
		if n == "Lamp_Tail":
			groups["brake"].append([mi, off, red, _lamp_mat("tail")])
		elif n == "Lamp_Brake":
			groups["brake"].append([mi, off, red, off])
		elif n in ["Lamp_TurnFL", "Lamp_TurnRL", "Lamp_TurnSL"]:
			groups["left"].append([mi, off, on_turn, off])
		elif n in ["Lamp_TurnFR", "Lamp_TurnRR", "Lamp_TurnSR"]:
			groups["right"].append([mi, off, on_turn, off])
		elif n == "Lamp_Head" and lamps_on:
			# Headlamps: on for the whole drive in the evening, night and rain.
			var head_on: Material = drawn[n][1] if drawn.has(n) else _lamp_mat("head")
			for sfc in mi.mesh.get_surface_count():
				mi.set_surface_override_material(sfc, head_on)
		elif n == "Lamp_Beacon":
			# The tow truck's amber roof beacon: always turning (a shader, no light).
			var bm := ShaderMaterial.new()
			bm.shader = BEACON_SHADER
			bm.set_shader_parameter("centre", mi.get_aabb().get_center())
			bm.set_shader_parameter("phase", _rng.randf() * TAU)
			bm.set_shader_parameter("energy", _lamp_k() * 9.0)
			mi.set_surface_override_material(0, bm)
			ShaderWarmup.register(bm)
	# Fewer draws: the body's parts as one mesh, each wheel as one surface
	# (CarMerge; the meshes shared by every car of this model), and the
	# lamps that always light together as one.
	var t_m := Time.get_ticks_usec()
	Car.merge_parts(m, "traffic:" + cid)
	_merge_lamps(groups, m, cid)
	merge_us += Time.get_ticks_usec() - t_m
	for gi in m.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = _hlod
	var parts := _model_parts(model[1], [model[2], model[3]])
	# (A far model with its wheels in the body has no NpcWheel: parts[1] null.)
	if parts[0]:
		var far := ShaderMaterial.new()
		far.shader = load("res://assets/shaders/car_parked.gdshader")
		far.set_shader_parameter("use_instance", false)
		far.set_shader_parameter("look_uv", parts[5])
		far.set_shader_parameter("lamps", _lamp_k() if lamps_on else 0.0)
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
			"lamps": groups, "half_len": (float(spec["front"]) + float(spec["rear"])) * 0.5,
			"seg": 0, "s": 0.0, "prev": -1, "plan": [], "plate_mat": pm}


## The lamps of one group (_update_lamps) with the same off / on / night
## materials always look alike: one mesh for them (e.g. the three left
## indicators of a Nexia).
func _merge_lamps(groups: Dictionary, model: Node3D, cid: String) -> void:
	if CarMerge.off():
		return
	for g in groups:
		var buckets := {}
		var order: Array = []
		for entry: Array in groups[g]:
			var mi: MeshInstance3D = entry[0]
			if mi.mesh.get_surface_count() != 1 or mi.material_override != null:
				order.append([entry])
				continue
			var k := "%d,%d,%d" % [(entry[1] as Material).get_instance_id(), (entry[2] as Material).get_instance_id(),
					(entry[3] as Material).get_instance_id()]
			if not buckets.has(k):
				buckets[k] = []
				order.append(buckets[k])
			(buckets[k] as Array).append(entry)
		var out: Array = []
		for b: Array in order:
			if b.size() < 2:
				out.append_array(b)
				continue
			var nodes: Array = []
			for e: Array in b:
				nodes.append(e[0])
			var mi := CarMerge.combine(nodes, model, "Lamp_%s%d" % [g, out.size()], "lamps:" + cid)
			mi.set_surface_override_material(0, b[0][1])
			out.append([mi, b[0][1], b[0][2], b[0][3]])
		groups[g] = out


## The lamps' lit materials, shared by all the cars. Energies as the
## player's car has them (Car._make_lamp_materials): OpenGL keeps the full
## value and the tone mapper turns a strong red or amber pale, so there the
## colours are purer and the energies about a third.
func _lamp_mat(kind: String) -> StandardMaterial3D:
	if _lamp_mats.has(kind):
		return _lamp_mats[kind]
	var k := _lamp_k()
	var gl := k < 1.0
	var red := Color(1.0, 0.012, 0.008) if gl else Color(1.0, 0.06, 0.04)
	var orange := Color(1.0, 0.42, 0.02) if gl else Color(1.0, 0.52, 0.05)
	var m: StandardMaterial3D
	match kind:
		"brake": m = Car._emissive(red, 7.0 * k)
		"tail": m = Car._emissive(red, 2.2 * maxf(k, 0.6))
		"turn": m = Car._emissive(orange, 6.0 * k)
		_: m = Car._emissive(Color(1.0, 0.97, 0.9), 5.0 * maxf(k, 0.5))
	ShaderWarmup.register(m)
	_lamp_mats[kind] = m
	return m


static func _lamp_k() -> float:
	return 0.36 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0


# ------------------------------------------------------------------ violators
## Who of the drivers breaks a rule when the chance comes (each life of a car).
func _roll_violator(car: Dictionary) -> void:
	car["viol_uid"] = int(car.get("uid", 0))
	car["red_runner"] = _rng.randf() < red_share
	var big: bool = (car.get("opt", NO_OPTIONS) as Dictionary).get("keep_right", false)
	car["overtaker"] = not big and (car.get("speeder", false) or overtake_share >= 1.0) \
			and _rng.randf() < overtake_share
	car["run_node"] = -1
	car["ot"] = ""
	car["ot_cool"] = 0.0
	car["ch"] = -1.0


## A red-light runner at a light that is not green: it keeps going into the
## yellow when the line is within four seconds, and still goes in during the
## first RED_RUN_WINDOW s of red - never when the player stands in the
## junction (the turn paths are checked after this, as for anybody).
func _runs_light(car: Dictionary, asp: TrafficLight.Aspect, node_id: int, edge_id: int, to_stop: float,
		v: float) -> bool:
	if asp == TrafficLight.Aspect.YELLOW or asp == TrafficLight.Aspect.GREEN_BLINK:
		if v > 7.0 and to_stop < v * 4.0:
			car["run_node"] = node_id
			return true
		return false
	if asp != TrafficLight.Aspect.RED or int(car.get("run_node", -1)) != node_id:
		return false
	# (Held up behind someone who stopped: it stops too.)
	if signals.red_age(node_id, edge_id) > RED_RUN_WINDOW or _player_in_junction(node_id) or v < 5.0:
		car["run_node"] = -1
		return false
	return true


## The car has crossed its stop line into the junction.
func _entered(i: int, car: Dictionary) -> void:
	var lane: Dictionary = _segs[car["seg"]]["ref"]
	var node_id := int(lane["to_node"])
	car["run_node"] = -1
	if signals and signals.is_signalled(node_id) \
			and signals.aspect(node_id, int(lane["edge"])) == TrafficLight.Aspect.RED:
		if _log:
			print("VIOL red uid=%d %s node=%d %.1f s after red, %.0f km/h" % [int(car["uid"]), str(car["plate"]),
					node_id, signals.red_age(node_id, int(lane["edge"])), float(car["v"]) * 3.6])
		_violated(i, car, "red")


func _violated(i: int, car: Dictionary, kind: String) -> void:
	_viol_count[kind] = int(_viol_count.get(kind, 0)) + 1
	car["last_violation"] = kind
	violation.emit(i, kind)


## The country road's centre line and its junctions (the overtakers keep
## to its chainage: its edges are short pieces between bends).
func _region_init() -> void:
	_region_ready = true
	_seg_trassa.resize(_segs.size())
	_seg_trassa.fill(0)
	for k in _segs.size():
		var sg: Dictionary = _segs[k]
		var lane: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
		var on := str(net.edges[int(lane["edge"])]["type"]) == "trassa"
		if sg["conn"]:
			on = on and str(net.edges[int(net.lanes[int(sg["ref"]["from_lane"])]["edge"])]["type"]) == "trassa"
		_seg_trassa[k] = 1 if on else 0
	if net.region.is_empty():
		return
	for p in net.region.get("line", []):
		_rl.append(Vector2(float(p[0]), float(p[1])))
	for k in _rl.size():
		_rc.append(0.0 if k == 0 else _rc[k - 1] + _rl[k - 1].distance_to(_rl[k]))
	var js: Array[float] = []
	for n in net.nodes:
		if (n["out"] as Array).size() < 3 and not n["signal"]:
			continue
		for o in n["out"]:
			if str(net.edges[int(o["edge"])]["type"]) == "trassa":
				var q := _locate(n["p"], -1.0)
				if absf(q.y) < 30.0:
					js.append(q.x)
				break
	js.sort()
	_ot_junctions = PackedFloat32Array(js)


func _on_trassa(seg: int) -> bool:
	if not _region_ready:
		_region_init()
	return _seg_trassa[seg] == 1 and _rl.size() >= 2


## Chainage along the country road and the signed offset from its centre
## line (+: the ccw side, where the traffic going up the chainage drives),
## searched near `hint` (m) when one is given.
func _locate(p: Vector2, hint: float) -> Vector2:
	var k0 := 1
	var k1 := _rl.size() - 1
	if hint >= 0.0:
		k0 = maxi(_rc.bsearch(hint - 70.0), 1)
		k1 = mini(_rc.bsearch(hint + 70.0) + 1, _rl.size() - 1)
	var best := Vector2(0.0, INF)
	for k in range(k0, k1 + 1):
		var a := _rl[k - 1]
		var b := _rl[k]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < absf(best.y):
			var side := signf((b - a).cross(p - q)) if d > 0.001 else 1.0
			best = Vector2(_rc[k - 1] + a.distance_to(q), d * side)
	if hint >= 0.0 and absf(best.y) > 25.0:
		return _locate(p, -1.0)
	return best


func _car_ch(car: Dictionary) -> Vector2:
	var n3: Vector3 = (car["node"] as Node3D).global_position
	var q := _locate(Vector2(n3.x, n3.z), float(car.get("ch", -1.0)))
	car["ch"] = q.x
	return q


## Metres to the next junction on the country road (or its end) going `dir`.
func _ot_room(ch: float, dir: float) -> float:
	var room := (_rc[_rc.size() - 1] - ch) if dir > 0.0 else ch
	for jc in _ot_junctions:
		var a := (jc - ch) * dir
		if a > -10.0 and a < room:
			room = maxf(a, 0.0)
	return room


## No other overtaker within 900 m (two at once could meet head on).
func _ot_alone(i: int, car: Dictionary) -> bool:
	var p: Vector3 = (car["node"] as Node3D).global_position
	for k in range(_ot_active.size() - 1, -1, -1):
		var j := _ot_active[k]
		if j == i:
			continue
		if not cars[j]["active"] or str(cars[j].get("ot", "")) == "":
			_ot_active.remove_at(k)
			continue
		if (cars[j]["node"] as Node3D).global_position.distance_to(p) < 900.0:
			return false
	return true


## The oncoming lane next to car's (where an overtaker drives): [metres to
## the nearest car or the player in it ahead (INF: none), their speed].
## With `block` the oncoming car found is told to brake for the overtaker.
func _ot_scan(i: int, me: Vector2, dir: float, lw: float, reach: float, block: bool) -> Array:
	var centre := -dir * lw * 0.5
	var best := INF
	var best_v := 0.0
	var best_j := -1
	var my_p: Vector3 = (cars[i]["node"] as Node3D).global_position
	var r2 := (reach + 40.0) * (reach + 40.0)
	for j in cars.size():
		if j == i:
			continue
		var o: Dictionary = cars[j]
		if not o["active"] or _seg_trassa[int(o["seg"])] == 0:
			continue
		if (o["node"] as Node3D).global_position.distance_squared_to(my_p) > r2:
			continue
		var q := _car_ch(o)
		var ahead := (q.x - me.x) * dir
		if ahead < -8.0 or ahead > reach or ahead >= best:
			continue
		if absf(q.y - centre) > lw * 0.5 + float(o.get("half_w", 0.9)) + 0.2:
			continue
		best = ahead
		best_v = float(o["v"])
		best_j = j
	var pp := player.global_position
	if pp.distance_squared_to(my_p) < r2:
		var q := _locate(Vector2(pp.x, pp.z), _player_ch)
		_player_ch = q.x
		var ahead := (q.x - me.x) * dir
		if ahead > -8.0 and ahead < minf(reach, best) and absf(q.y - centre) < lw * 0.5 + 1.1:
			best = ahead
			best_v = absf(player.get_forward_speed())
			best_j = -1
	if block and best_j >= 0 and best < 300.0:
		cars[best_j]["ot_block"] = maxf(best - 7.0, 0.0)
		cars[best_j]["ot_block_f"] = Engine.get_physics_frames()
	return [best, best_v]


## The nearest cars in car's own lane (they keep to its centre): [gap to the
## one ahead, its index, gap to the one behind, its index]; a negative gap
## is a car beside.
func _own_lane(i: int, car: Dictionary) -> Array:
	var seg: int = car["seg"]
	var s: float = car["s"]
	var hl: float = car["half_len"]
	var ahead := INF
	var ai := -1
	var behind := INF
	var bi := -1
	var acc := -s
	var chain: Array = [seg] + (car["plan"] as Array)
	for k in chain.size():
		var cs: int = chain[k]
		for j in _on_seg.get(cs, []):
			if j == i:
				continue
			var o: Dictionary = cars[j]
			if absf(float(o.get("lat", 0.0))) > 1.5:
				continue
			var ds: float = acc + float(o["s"])
			var g: float = absf(ds) - hl - float(o["half_len"])
			if ds >= 0.0:
				if g < ahead:
					ahead = g
					ai = j
			elif g < behind:
				behind = g
				bi = j
		acc += _seg_len[cs]
		if acc > 70.0:
			break
	var prev: int = car["prev"]
	if prev >= 0:
		for j in _on_seg.get(prev, []):
			var o: Dictionary = cars[j]
			if j == i or absf(float(o.get("lat", 0.0))) > 1.5:
				continue
			var g: float = s + _seg_len[prev] - float(o["s"]) - hl - float(o["half_len"])
			if g < behind:
				behind = g
				bi = j
	return [ahead, ai, behind, bi]


## Overtaking over the double solid line, out of town. car["ot"]:
##   "" - in the inner lane behind a slower car: looks (every 0.7 s) whether
##        the oncoming lane is empty OT_CLEAR m ahead and no junction is near;
##   "out" - over the line (the violation, once the body is across), faster,
##        back in once the car it passed is 7 m behind and its lane is free;
##   "abort" - something coming: back in where there is room, else drops
##        back behind the car beside and brakes for what comes;
##   "back" - into its own lane again.
## Returns {} when it changes nothing, else the speed, gap and lead speed for
## the driving model and the acceleration factor.
func _overtake(i: int, car: Dictionary, sg: Dictionary, s: float, v: float, v0: float, gap: float,
		lead_v: float, dt: float) -> Dictionary:
	var ot := str(car.get("ot", ""))
	if ot == "":
		car["ot_cool"] = maxf(float(car.get("ot_cool", 0.0)) - dt, 0.0)
		if float(car["ot_cool"]) > 0.0 or sg["conn"] or int(sg["ref"]["index"]) != 0 \
				or float(sg["speed"]) < OT_SPEED_MIN:
			return {}
		if gap > 45.0 or gap < 3.0 or v < 11.0 or lead_v < 5.0 or lead_v > v0 - 3.5:
			return {}
		car["ot_scan"] = float(car.get("ot_scan", 0.0)) - dt
		if float(car["ot_scan"]) > 0.0:
			return {}
		car["ot_scan"] = 0.7
		if not _ot_alone(i, car):
			return {}
		var me := _car_ch(car)
		if absf(me.y) < 0.8 or absf(me.y) > 3.2:
			return {} # not in the inner lane of the country road
		var dir := signf(me.y)
		if _ot_room(me.x, dir) < OT_ROOM:
			return {}
		var lw: float = net.edges[int(sg["ref"]["edge"])]["spec"]["lane_w"]
		var sc := _ot_scan(i, me, dir, lw, OT_CLEAR, false)
		if float(sc[0]) < OT_CLEAR:
			return {}
		var own := _own_lane(i, car)
		car["ot"] = "out"
		car["ot_t"] = 0.0
		car["ot_dir"] = dir
		car["ot_lw"] = lw
		car["ot_told"] = false
		car["ot_vmin"] = lead_v + 8.0
		car["ot_lead"] = int(cars[int(own[1])]["uid"]) if int(own[1]) >= 0 else -1
		car["ot_d"] = INF
		car["ot_n"] = 0
		_ot_active.append(i)
		if _log:
			print("OVERTAKE start uid=%d %s at km %.2f, %.0f km/h behind %.0f km/h" % [int(car["uid"]),
					str(car["plate"]), me.x / 1000.0, v * 3.6, lead_v * 3.6])
		ot = "out"
	var res := {"v0": v0, "gap": gap, "lead_v": lead_v, "boost": 1.0}
	var lw := float(car["ot_lw"])
	var my_lat := float(car.get("lat", 0.0))
	car["ot_t"] = float(car["ot_t"]) + dt
	# The oncoming lane ahead, five times a second.
	car["ot_n"] = int(car["ot_n"]) - 1
	if int(car["ot_n"]) <= 0:
		car["ot_n"] = 12
		var me := _car_ch(car)
		var sc := _ot_scan(i, me, float(car["ot_dir"]), lw, 420.0, ot != "back")
		car["ot_d"] = sc[0]
		car["ot_ov"] = sc[1]
		car["ot_room"] = _ot_room(me.x, float(car["ot_dir"]))
	var d := float(car["ot_d"])
	var closing := v + float(car.get("ot_ov", 0.0))
	var own := _own_lane(i, car)
	var lead_ahead := int(own[1]) >= 0 and int(cars[int(own[1])]["uid"]) == int(car["ot_lead"]) \
			and float(own[0]) > -1.0
	match ot:
		"out":
			car["lat_target"] = -lw
			res["v0"] = maxf(v0, float(car["ot_vmin"]))
			res["boost"] = 1.5
			if not car["ot_told"] and my_lat < -1.2:
				car["ot_told"] = true
				_violated(i, car, "overtake")
			if d / maxf(closing, 1.0) < OT_ABORT_S or float(car.get("ot_room", INF)) < 120.0 \
					or float(car["ot_t"]) > OT_MAX_S:
				car["ot"] = "abort"
				_viol_count["abort"] = int(_viol_count["abort"]) + 1
				if _log:
					print("OVERTAKE abort uid=%d: oncoming %.0f m, room %.0f m, %.0f s" % [int(car["uid"]), d,
							float(car.get("ot_room", INF)), float(car["ot_t"])])
			elif not lead_ahead and float(own[2]) > 7.0 and float(own[0]) > 22.0 and my_lat < -lw + 0.5:
				car["ot"] = "back"
		"abort":
			if float(own[2]) > 0.8 and float(own[0]) > 6.0:
				car["ot"] = "back" # room in the lane (just past it: cut in)
			else:
				car["lat_target"] = -lw
				if float(own[0]) <= 6.0 and int(own[1]) >= 0:
					# Beside the car ahead (or too close to it): drop back behind it.
					res["v0"] = minf(v0, maxf(float(cars[int(own[1])]["v"]) - 4.0, 1.0))
				elif int(own[3]) >= 0:
					# Mostly past the one behind: get clear of it.
					res["v0"] = maxf(v0, float(cars[int(own[3])]["v"]) + 4.0)
					res["boost"] = 1.5
			if d < INF:
				res["gap"] = minf(gap, d - 7.0)
				res["lead_v"] = 0.0
		"back":
			car["lat_target"] = 0.0
			if absf(my_lat) < 0.05:
				_end_overtake(i, car)
				car["ot_cool"] = OT_COOL
				if _log:
					print("OVERTAKE done uid=%d in %.1f s" % [int(car["uid"]), float(car["ot_t"])])
	return res


func _end_overtake(i: int, car: Dictionary) -> void:
	car["ot"] = ""
	_ot_active.erase(i)


## --traffic-log: the violators and the checks that they break nothing:
## cars standing over 20 s on a turn path (stuck in a junction) and cars
## whose bodies overlap (a crash the kinematic cars would drive through).
func _log_violators() -> void:
	var jam := 0
	var act: Array[int] = []
	for k in cars.size():
		var c: Dictionary = cars[k]
		if not c["active"]:
			continue
		act.append(k)
		if _seg_conn[int(c["seg"])] == 1 and float(c.get("still", 0.0)) > 20.0:
			jam += 1
			var n3: Vector3 = (c["node"] as Node3D).global_position
			var own := _own_lane(k, c)
			print("JUNCTION_STUCK uid=%d mode=%s still=%.0f s red_runner=%s last=%s at (%.0f, %.0f): player gap %.1f, walker gap %.1f, ahead %.1f" % [
					int(c["uid"]), str(c["mode"]), float(c["still"]), str(c.get("red_runner", false)),
					str(c.get("last_violation", "")), n3.x, n3.z, _player_gap(c), _walker_gap(c), float(own[0])])
	var overlaps := 0
	for ia in act.size():
		var a: Dictionary = cars[act[ia]]
		var xa: Transform3D = (a["node"] as Node3D).global_transform
		for ib in range(ia + 1, act.size()):
			var b: Dictionary = cars[act[ib]]
			var pb: Vector3 = (b["node"] as Node3D).global_position
			if xa.origin.distance_squared_to(pb) > 144.0:
				continue
			var rel := xa.affine_inverse() * pb
			if absf(rel.x) < float(a.get("half_w", 0.9)) + float(b.get("half_w", 0.9)) - 0.25 \
					and absf(rel.z) < float(a["half_len"]) + float(b["half_len"]) - 0.4:
				overlaps += 1
				print("OVERLAP uid=%d (%s, ot=%s) uid=%d (%s, ot=%s) at (%.0f, %.0f): %s | %s" % [int(a["uid"]),
						str(a["mode"]), str(a.get("ot", "")), int(b["uid"]), str(b["mode"]), str(b.get("ot", "")), pb.x,
						pb.z, _where(a), _where(b)])
	print("VIOLATORS red=%d overtakes=%d aborted=%d overtaking_now=%d junction_stuck20=%d overlaps=%d" % [
			int(_viol_count["red"]), int(_viol_count["overtake"]), int(_viol_count["abort"]), _ot_active.size(),
			jam, overlaps])


# ------------------------------------------------------------------ hits
## A car that stands for the others to drive round: pulled over, stopped,
## or just hit by the player.
func _standing(c: Dictionary) -> bool:
	return str(c.get("mode", "")) in ["pull", "stopped"] or float(c.get("hit_t", 0.0)) > 0.0


func _mass_of(c: Dictionary) -> float:
	return float(MASS.get(str(MODELS[int(c.get("model", 0))][0]), MASS_CAR))


## The player's car touched a body: if it is one of the traffic cars, the
## two share their momentum (along the car's lane and across it, a little
## bounce), the traffic car skids to a stop off its line and stands, and the
## player's car gets its share back (the physics had stopped it against an
## immovable kinematic body).
func on_player_contact(body: Node) -> void:
	var idx := -1
	for k in cars.size():
		if cars[k]["active"] and cars[k]["node"] == body:
			idx = k
			break
	if idx < 0:
		return
	var c: Dictionary = cars[idx]
	var now := Engine.get_physics_frames()
	if now - int(c.get("hit_f", -100)) < 12:
		return
	c["hit_f"] = now
	var node: Node3D = c["node"]
	var f3 := -node.global_transform.basis.z
	var fwd := Vector3(f3.x, 0.0, f3.z).normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x) # the driver's right (+lat)
	var vp: Vector3 = player.pre_contact_velocity
	var vn := fwd * float(c["v"])
	var rel := vp - vn
	rel.y = 0.0
	if rel.length() < 0.4:
		# A touch: it stops (rather than shove the player on).
		c["v"] = minf(float(c["v"]), maxf(vp.dot(fwd), 0.0))
		return
	var mp := player.mass
	var mn := _mass_of(c)
	# Along its lane it rolls on (never backwards); across it slides only as
	# far as it can stop within HIT_LAT_MAX of its line.
	var lat: float = c.get("lat", 0.0)
	var along := _share(vp.dot(fwd), float(c["v"]), mp, mn, 0.0, 40.0)
	var across := _share(vp.dot(right), 0.0, mp, mn, -sqrt(2.0 * HIT_DECEL_LAT * maxf(HIT_LAT_MAX + lat, 0.0)),
			sqrt(2.0 * HIT_DECEL_LAT * maxf(HIT_LAT_MAX - lat, 0.0)))
	var p_along := along.x
	var p_across := across.x
	var n_across := across.y
	c["v"] = along.y
	c["hit_lat_v"] = n_across
	# Hit off its middle: it turns a little (the push's lever, capped).
	var arm := (player.global_position - node.global_position).dot(fwd)
	c["hit_yaw_v"] = clampf(-n_across * arm / maxf(float(c["half_len"]) * float(c["half_len"]), 1.0), -0.8, 0.8)
	c["hit_t"] = float(c["v"]) / HIT_DECEL + absf(n_across) / HIT_DECEL_LAT + HIT_STAND
	c["hits"] = int(c.get("hits", 0)) + 1
	var pv := player.linear_velocity
	var vy := pv.y
	pv = fwd * p_along + right * p_across
	pv.y = minf(vy, 0.5)
	player.linear_velocity = pv
	if _log or player.has_meta("physics_log"):
		print("HIT uid=%d %s closing=%.1f km/h: car %.1f -> %.1f km/h, %.2f m/s sideways; player %.1f -> %.1f km/h" % [
				int(c.get("uid", 0)), str(MODELS[int(c["model"])][0]), rel.length() * 3.6,
				vn.length() * 3.6, float(c["v"]) * 3.6, n_across, vp.length() * 3.6, pv.length() * 3.6])


## One axis of a hit: the player's and the traffic car's speeds after it
## (x, y), from theirs before (vp, vn), their masses, and the range the
## traffic car's speed can take [lo, hi]. Shared like a crash (all but
## HIT_BOUNCE of the closing speed is lost); where the traffic car cannot
## take its share the rest crumples: the player's car ends up moving with it.
static func _share(vp: float, vn: float, mp: float, mn: float, lo: float, hi: float) -> Vector2:
	var rel := vp - vn
	var vc := (mp * vp + mn * vn) / (mp + mn)
	var vn2 := vc + HIT_BOUNCE * mp / (mp + mn) * rel
	var vp2 := vc - HIT_BOUNCE * mn / (mp + mn) * rel
	if vn2 > hi or vn2 < lo:
		vn2 = clampf(vn2, lo, hi)
		vp2 = vn2 - HIT_BOUNCE * 0.3 * rel
	return Vector2(vp2, vn2)


## A hit car: skids to a stop, the shove and the turn die out, it stands
## (hazards), then drives on back into its lane.
func _drive_hit(car: Dictionary, dt: float) -> void:
	var t := float(car["hit_t"]) - dt
	car["hit_t"] = t
	var v := move_toward(float(car["v"]), 0.0, HIT_DECEL * dt)
	var lv := float(car.get("hit_lat_v", 0.0))
	car["lat"] = clampf(float(car.get("lat", 0.0)) + lv * dt, -HIT_LAT_MAX, HIT_LAT_MAX)
	car["hit_lat_v"] = move_toward(lv, 0.0, HIT_DECEL_LAT * dt)
	var yv := float(car.get("hit_yaw_v", 0.0))
	car["yaw_off"] = clampf(float(car.get("yaw_off", 0.0)) + yv * dt, -0.5, 0.5)
	car["hit_yaw_v"] = move_toward(yv, 0.0, 2.5 * dt)
	car["v"] = v
	car["braking"] = true
	car["slope"] = 0.0
	car["still"] = 0.0
	if t <= 0.0:
		car["hit_t"] = 0.0
		var mode := str(car.get("mode", "drive"))
		if mode == "drive":
			car["lat_target"] = 0.0
			car["merge_left"] = absf(float(car["lat"])) > 0.3
		elif mode == "stopped":
			car["lat_target"] = car["lat"]
	_advance(car, v * dt)
	_place(car, v * dt)
	_update_lamps(car)


## A car's place for the log: its segment (a lane, or a turn path and its
## turn), s, speed, sideways offset, the segments it plans.
func _where(c: Dictionary) -> String:
	var seg := int(c["seg"])
	var what := "lane %d" % seg
	if _seg_conn[seg] == 1:
		what = "turn %d (%s, node %d)" % [seg - _n_lanes, str(_segs[seg]["ref"]["turn"]), int(_segs[seg]["ref"]["node"])]
	return "%s s=%.1f/%.1f v=%.1f lat=%.2f plan=%s %s" % [what, float(c["s"]), _seg_len[seg], float(c["v"]),
			float(c.get("lat", 0.0)), str(c["plan"]), str(MODELS[int(c["model"])][0])]


## Checks (--test-overtake): puts car slot i on segment seg at s, driving v.
func stage_car(i: int, seg: int, s: float, v: float) -> bool:
	if cars[i]["active"]:
		_despawn(i)
	if not _try_spawn(i, true):
		return false
	var car: Dictionary = cars[i]
	car["seg"] = seg
	car["prev"] = -1
	car["s"] = s
	car["plan"] = []
	car["v"] = v
	car["committed"] = false
	car["lat"] = 0.0
	car["lat_target"] = 0.0
	_plan(car)
	_roll_violator(car)
	_place(car, 0.0)
	return true


## The inner lane of the country road through p going `dir` (unit): [lane
## id, distance along it], or [] if there is none.
func inner_lane_at(p: Vector2, dir: Vector2) -> Array:
	for l in net.lanes_near(p, 30.0):
		var lane: Dictionary = net.lanes[l]
		if int(lane["index"]) != 0 or str(net.edges[int(lane["edge"])]["type"]) != "trassa":
			continue
		if (lane["dir"] as Vector2).dot(dir) < 0.6:
			continue
		var pts: PackedVector2Array = lane["pts"]
		var acc := 0.0
		for k in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[k - 1], pts[k])
			if q.distance_to(p) < 6.0:
				return [l, acc + pts[k - 1].distance_to(q)]
			acc += pts[k - 1].distance_to(pts[k])
	return []


## The country road's junction chainages (checks print them).
func road_junctions() -> PackedFloat32Array:
	if not _region_ready:
		_region_init()
	return _ot_junctions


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
	# The driver's licence category goes with the vehicle (the documents).
	if car.get("facts") is Dictionary:
		(car["facts"] as Dictionary)["category"] = DriverFacts.category_for(str(MODELS[int(car.get("model", 0))][5]))
	car["pull_lane"] = "wait"
	car["pull_t"] = 0.0
	car["bus"] = {} # (a bus at its stop: the patrol comes first)
	car["merge_left"] = false
	_end_overtake(i, car)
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
	car["red_runner"] = false
	car["overtaker"] = false
	car["drive"] = minf(float(car["drive"]), 0.98)
	car["committed"] = false
	car["merge_left"] = true # back into the lane: left indicator


## Whether a segment (a lane, or a turn path: its outgoing lane's road) is
## out of town.
func _seg_rural(sg: Dictionary) -> bool:
	var lane: Dictionary = sg["ref"] if not sg["conn"] else net.lanes[int(sg["ref"]["to_lane"])]
	return net.is_rural_edge(int(lane["edge"]))
