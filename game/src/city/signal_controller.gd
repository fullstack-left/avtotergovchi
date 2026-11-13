class_name SignalController
extends Node
## Runs every signalised junction of the town. The roads into a junction
## fall into two phases by direction (one axis, then the crossing one); each
## phase goes green, blinking green, yellow, red, and red + yellow before its
## next green, as the signals here do. Junctions start at different points
## of their cycle (no green wave across the whole town).
##
## The traffic asks may_enter() / aspect(); the lamps on the poles follow.

const GREEN_S := 16.0
const BLINK_S := 3.0
const YELLOW_S := 3.0
const ALL_RED_S := 1.0
const RED_YELLOW_S := 1.5

## node id -> {phases: {edge id: 0 | 1}, offset: float, lights: {edge id: [TrafficLight]}, aspects: {edge id: Aspect}}
var junctions := {}
var _t := 0.0
var _since := INF
const STEP_S := 0.05


func setup(net: RoadNetwork, rng: RandomNumberGenerator) -> void:
	name = "SignalController"
	for n in net.nodes:
		if not n["signal"] or (n["out"] as Array).size() < 3:
			continue
		var outs: Array = n["out"]
		var ref: Vector2 = outs[0]["dir"]
		var phases := {}
		for o in outs:
			var d: Vector2 = o["dir"]
			phases[int(o["edge"])] = 0 if absf(ref.cross(d)) < 0.5 else 1
		junctions[int(n["id"])] = {"phases": phases, "offset": rng.randf() * cycle(), "lights": {}, "aspects": {}}
		for e in phases:
			junctions[int(n["id"])]["lights"][e] = []
			junctions[int(n["id"])]["aspects"][e] = TrafficLight.Aspect.RED


static func cycle() -> float:
	return 2.0 * (GREEN_S + BLINK_S + YELLOW_S + ALL_RED_S + RED_YELLOW_S)


func add_light(node_id: int, edge_id: int, light: TrafficLight) -> void:
	if junctions.has(node_id):
		(junctions[node_id]["lights"][edge_id] as Array).append(light)


func is_signalled(node_id: int) -> bool:
	return junctions.has(node_id)


## The aspect shown to traffic arriving at node_id along edge_id.
func aspect(node_id: int, edge_id: int) -> TrafficLight.Aspect:
	var j: Dictionary = junctions.get(node_id, {})
	if j.is_empty():
		return TrafficLight.Aspect.OFF
	return j["aspects"].get(edge_id, TrafficLight.Aspect.RED)


## Whether a driver may go on into the junction (green, blinking green).
func may_enter(node_id: int, edge_id: int) -> bool:
	var a := aspect(node_id, edge_id)
	return a == TrafficLight.Aspect.OFF or a == TrafficLight.Aspect.GREEN or a == TrafficLight.Aspect.GREEN_BLINK


## Seconds since the light shown along edge_id turned red (INF when it is
## not red, and in the red + yellow before the next green as well as in red).
## TrafficSystem's red-light runners only go in during the first moments.
func red_age(node_id: int, edge_id: int) -> float:
	var j: Dictionary = junctions.get(node_id, {})
	if j.is_empty() or not (j["phases"] as Dictionary).has(edge_id):
		return INF
	var local := fposmod(_t + float(j["offset"]) - int(j["phases"][edge_id]) * cycle() * 0.5, cycle())
	var red_from := GREEN_S + BLINK_S + YELLOW_S
	return local - red_from if local >= red_from else INF


## The aspect of phase 0 or 1 at time t of a junction's cycle. Phase 1 runs
## half a cycle behind phase 0; between their greens both are red for
## ALL_RED_S, then the next one shows red + yellow.
func phase_aspect(t: float, phase: int) -> TrafficLight.Aspect:
	var half := cycle() * 0.5
	var local := fposmod(t - phase * half, cycle())
	if local < GREEN_S:
		return TrafficLight.Aspect.GREEN
	local -= GREEN_S
	if local < BLINK_S:
		return TrafficLight.Aspect.GREEN_BLINK
	local -= BLINK_S
	if local < YELLOW_S:
		return TrafficLight.Aspect.YELLOW
	# Red from here on; the last RED_YELLOW_S before the next green: red + yellow.
	if fposmod(t - phase * half, cycle()) > cycle() - RED_YELLOW_S:
		return TrafficLight.Aspect.RED_YELLOW
	return TrafficLight.Aspect.RED


func _process(delta: float) -> void:
	_t += delta
	# The aspects change on whole steps of the cycle (seconds): looked at 20
	# times a second, not every frame (a light turns at most 0.05 s late).
	_since += delta
	if _since < STEP_S:
		return
	_since = 0.0
	for nid in junctions:
		var j: Dictionary = junctions[nid]
		var t: float = _t + float(j["offset"])
		for e in j["phases"]:
			var a := phase_aspect(t, int(j["phases"][e]))
			if j["aspects"][e] == a:
				continue
			j["aspects"][e] = a
			for light: TrafficLight in j["lights"][e]:
				light.set_aspect(a)
