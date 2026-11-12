class_name ConductMonitor
extends Node
## Watches the player's own driving during a shift (docs/04-geympley-tizimlari.md,
## 16-17): every shift starts with 100 discipline points; speeding or a red
## light without the beacon on, and hitting another car, cost points. With
## the beacon (special signal) on, the rules give way to the duty, as they do
## for a real patrol car - but a collision still counts.
##
## Also tells the HUD which street the car is on and its speed limit.

signal discipline_changed(value: int)
signal offence(kind: String, text: String, points: int)
signal street_changed(street_name: String, limit_kmh: int)

const SPEED_MARGIN := 10.0 # km/h over the limit before it counts
const SPEED_HOLD := 2.0 # s over the margin
const COOLDOWN := 15.0
const HIT_MIN_SPEED := 2.5 # m/s

var net: RoadNetwork
var signals: SignalController
var car: Car
var lights: PoliceLights
var discipline := 100
var street := ""
var limit_kmh := 60

var _lane := -1
var _over_t := 0.0
var _cool := {}
var _in_junction := -1
var _check_t := 0.0


func setup(p_net: RoadNetwork, p_signals: SignalController, p_car: Car, p_lights: PoliceLights) -> void:
	name = "ConductMonitor"
	net = p_net
	signals = p_signals
	car = p_car
	lights = p_lights
	car.obstacle_hit.connect(_on_hit)


func _physics_process(dt: float) -> void:
	for k in _cool.keys():
		_cool[k] = float(_cool[k]) - dt
	_check_t += dt
	if _check_t >= 0.1:
		_where(_check_t)
		_check_t = 0.0


## Lane, street and junction under the car, ten times a second.
func _where(dt: float) -> void:
	var p := Vector2(car.global_position.x, car.global_position.z)
	var f := -car.global_transform.basis.z
	var fwd := Vector2(f.x, f.z).normalized()
	var near := net.nearest_lane(p, 5.0)
	if near.is_empty() and street == "":
		# Off the lanes at the start (a lay-by, the post's bay): the road beside.
		near = net.nearest_lane(p, 25.0)
	if not near.is_empty():
		var lane: Dictionary = net.lanes[near["lane"]]
		if (lane["dir"] as Vector2).dot(fwd) > 0.5:
			_lane = int(lane["id"])
		var e: Dictionary = net.edges[lane["edge"]]
		var lim := int(e["spec"]["speed_kmh"])
		if str(e["name"]) != street or lim != limit_kmh:
			street = str(e["name"])
			limit_kmh = lim
			street_changed.emit(street, limit_kmh)
	var duty := lights != null and lights.beacon
	# Speeding.
	var kmh := car.get_speed_kmh()
	if kmh > limit_kmh + SPEED_MARGIN and not duty:
		_over_t += dt
		if _over_t > SPEED_HOLD and _ready_for("speed"):
			_punish("speed", Loc.t("hud.speeding_self", [int(kmh)]), 5)
	else:
		_over_t = 0.0
	# Entering a signalled junction.
	var inside := -1
	if _lane >= 0:
		var to_node: int = net.lanes[_lane]["to_node"]
		var nd: Dictionary = net.nodes[to_node]
		var poly: PackedVector2Array = nd["poly"]
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(p, poly):
			inside = to_node
	if inside != _in_junction:
		if inside >= 0 and signals and signals.is_signalled(inside) and not duty:
			var a := signals.aspect(inside, int(net.lanes[_lane]["edge"]))
			if a == TrafficLight.Aspect.RED or a == TrafficLight.Aspect.RED_YELLOW:
				_punish("red", Loc.t("hud.red_self"), 10)
		_in_junction = inside


func _ready_for(kind: String) -> bool:
	return float(_cool.get(kind, 0.0)) <= 0.0


## A penalty from outside the driving (a stop judged wrong, a camera).
func penalize(kind: String, text: String, points: int) -> void:
	discipline = maxi(0, discipline - points)
	offence.emit(kind, text, points)
	discipline_changed.emit(discipline)


func _punish(kind: String, text: String, points: int) -> void:
	_cool[kind] = COOLDOWN
	discipline = maxi(0, discipline - points)
	offence.emit(kind, text, points)
	discipline_changed.emit(discipline)


func _on_hit(body: Node, speed: float) -> void:
	if speed < HIT_MIN_SPEED or not _ready_for("hit"):
		return
	if body is AnimatableBody3D and String(body.name).begins_with("TrafficCar"):
		_cool["hit"] = 4.0
		discipline = maxi(0, discipline - 15)
		offence.emit("hit", Loc.t("hud.hit", [15]), 15)
		discipline_changed.emit(discipline)
