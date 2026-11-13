class_name PatrolDirector
extends Node
## The inspector's work on a shift (docs/04: patrol, stop, chase):
##   * the radar: aim the camera at a car (R), it reads its speed; over the
##     limit by more than TOLERANCE the reading can be recorded (X, "Qayd"),
##     which is the evidence for the protocol. Measuring needs the patrol car
##     standing still unless the better radar is bought (Profile "radar2");
##   * the fixed cameras on the road record the cars that pass too fast and
##     the radio (Markaz) calls them out; they record the patrol car too;
##   * the stop: behind a car with the beacon on, T signals it to stop; it
##     pulls over - or runs, and is chased until it gives up;
##   * out of the car (V), up to the stopped car, E: the documents, the
##     checks, the decision (StopPanel), judged on the evidence: pay and
##     experience for a correct protocol, discipline lost for a charge with
##     no evidence (docs/05: no punishment without evidence);
##   * a red light run or an overtake over the solid line (TrafficSystem's
##     violators) that happens in the inspector's view and reach: the card
##     and the lit Qayd (X) record it as the evidence ("eye"); a road camera
##     near it records it by itself ("camera") and Markaz calls it out;
##   * the shift: SHIFT_S long (or ended from the pause menu, or by
##     discipline 0), then ShiftReport with what this shift did (Profile
##     snapshot at its start), the pay, the rank, the new records.

const RADAR_RANGE := 320.0
const RADAR_RANGE_2 := 620.0
const RADAR_CONE := 0.9965 # cos(4.8 deg)
const TOLERANCE := 10 # km/h above the limit before a reading is an offence
const STOP_REACH := 45.0
const DOOR_REACH := 3.2
const TALK_REACH := 4.5
const CAMERA_TRIGGER := 7.0
const DISPATCH_GAP := 30.0
const GIVE_UP_S := 7.0
## How far the inspector tells a violation by eye (m; at night 0.7 of it):
## in town a junction, out of town the open road.
const SEE_RANGE := 170.0
const SEE_RANGE_ROAD := 340.0
const WITNESS_S := 8.0 # s the Qayd stays offered after it
## A road camera (city.radars) records a violation this close to it (m).
const CAMERA_SEE := {"red": 70.0, "overtake": 220.0}
## The shift (game time). The pay is the rank's (Profile.shift_pay) for a
## whole shift, its share for a shorter one, half when discipline ran out
## (docs/04 section 17).
const SHIFT_S := 1200.0
const BRIBE := 300000

var patrol: Node3D
var car: Car
var lights: PoliceLights
var traffic: TrafficSystem
var peds: PedestrianSystem
var hud: PatrolHud
var ui: PatrolUI
var rig: CameraRig
var net: RoadNetwork
var city: CityBuilder
var conduct: ConductMonitor
var walker: PlayerWalker
var on_foot := false
var radar_on := false
var _rng := RandomNumberGenerator.new()
var _target := -1
var _stop_i := -1
var _stop_uid := -1
var _close_t := 0.0
var _was_chase := false
var _driver: Node3D # PersonActor (or the old PersonKit mesh)
var _found := {} # charge id -> evidence text
var _panel_open := false
var _bribe_done := false
var _dispatch_t := 0.0
var _cam_hits := {} # "uid|radar" -> true
var _self_cam := {} # radar index -> inside
var _night := false
var _tick := 0.0
## The violation just seen: {i, uid, kind, t, plate, where}.
var _witness := {}
## Profile at the shift's start (money, xp, rank, stats) and the shift.
var _shift0 := {}
var _shift_t := 0.0
var _bribe_money := 0
var _ending_told := false
var shift_over := false
var report: ShiftReport


func setup(p_patrol: Node3D) -> void:
	name = "PatrolDirector"
	patrol = p_patrol
	car = patrol.car
	lights = patrol.lights
	traffic = patrol.traffic
	peds = patrol.peds
	hud = patrol.hud
	rig = patrol.rig
	net = patrol.net
	city = patrol.city
	conduct = patrol.conduct
	_rng.randomize()
	_night = EnvironmentSetup.weather() == "night"
	ui = PatrolUI.new()
	patrol.add_child(ui)
	ui.setup()
	ui.radar_pressed.connect(toggle_radar)
	ui.record_pressed.connect(record)
	ui.stop_pressed.connect(signal_stop)
	ui.door_pressed.connect(door)
	ui.talk_pressed.connect(talk)
	ui.stick.moved.connect(func(v: Vector2) -> void: walker.stick = v)
	ui.b_run.pressed_down.connect(func() -> void: walker.run_held = true)
	ui.b_run.released.connect(func() -> void: walker.run_held = false)
	ui.stop_panel.check_requested.connect(_check)
	ui.stop_panel.decided.connect(_decide)
	ui.stop_panel.bribe_answered.connect(_bribe)
	hud.record_pressed.connect(record)
	hud.b_record.visible = false
	traffic.car_escaped.connect(_on_escaped)
	traffic.car_stopped.connect(_on_stopped)
	walker = PlayerWalker.new()
	patrol.add_child(walker)
	walker.activate(false)
	hud.look_drag.connect(func(d: Vector2, _w: float) -> void:
		if on_foot:
			walker.look(d * 1.6))
	Profile.stat("shifts")
	_shift0 = {"money": Profile.money(), "xp": Profile.xp(), "rank": Profile.rank_index(),
			"stats": (Profile.data["stats"] as Dictionary).duplicate()}
	traffic.violation.connect(_on_violation)
	conduct.discipline_changed.connect(func(v: int) -> void:
		if v <= 0:
			end_shift.call_deferred("discipline"))
	if "--no-hud" in OS.get_cmdline_user_args():
		ui.visible = false
	_test_setup()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	# (R is reverse, V the camera, G drive: DriverControls'.)
	match k.keycode:
		KEY_Y:
			toggle_radar()
		KEY_X:
			record()
		KEY_T:
			signal_stop()
		KEY_ENTER, KEY_KP_ENTER:
			door()
		KEY_E:
			if on_foot:
				talk()


# ------------------------------------------------------------------ radar
func toggle_radar() -> void:
	radar_on = not radar_on
	if not radar_on:
		_target = -1
		ui.set_bracket(false, Vector2.ZERO, false)
	ui.show_radar(radar_on, {})


func _active_camera() -> Camera3D:
	return walker.camera if on_foot else rig.camera


func _update_radar() -> void:
	var cam := _active_camera()
	var range_m := RADAR_RANGE_2 if Profile.has_tool("radar2") else RADAR_RANGE
	if _night:
		range_m *= 0.8
	var fwd := -cam.global_transform.basis.z
	_target = traffic.target_in_cone(cam.global_position, fwd, range_m, RADAR_CONE)
	if _target < 0:
		ui.show_radar(true, {})
		ui.set_bracket(false, Vector2.ZERO, false)
		return
	var info := traffic.info(_target)
	if not on_foot and absf(car.get_speed_kmh()) > 5.0 and not Profile.has_tool("radar2"):
		info = {"blocked": Loc.t("radar.stand")}
	ui.show_radar(true, info)
	var p: Vector3 = traffic.info(_target)["pos"] + Vector3(0, 0.9, 0)
	if cam.is_position_behind(p):
		ui.set_bracket(false, Vector2.ZERO, false)
	else:
		var over := not info.has("blocked") and float(info["kmh"]) - float(info["limit"]) > TOLERANCE
		ui.set_bracket(true, cam.unproject_position(p), over)


## Records the violation just seen, or else the radar's reading of the
## target (the evidence of speeding).
func record() -> void:
	if not _witness.is_empty() and _record_witness():
		return
	if not radar_on or _target < 0 or not traffic.is_active(_target):
		return
	if not on_foot and absf(car.get_speed_kmh()) > 5.0 and not Profile.has_tool("radar2"):
		hud.toast(Loc.t("radar.stand"), UITheme.CAUTION)
		return
	var info := traffic.info(_target)
	var kmh := roundi(float(info["kmh"]))
	var lim := int(info["limit"])
	if kmh - lim <= TOLERANCE:
		hud.toast(Loc.t("radar.within", [kmh, lim]), UITheme.INFO)
		return
	var c: Dictionary = traffic.cars[_target]
	for o in c["offences"]:
		if str(o["src"]) == "radar":
			hud.toast(Loc.t("radar.already"), UITheme.INFO)
			return
	(c["offences"] as Array).append({"kind": "speed", "kmh": kmh, "limit": lim, "src": "radar"})
	c["tracked"] = true
	Profile.stat("radar")
	hud.toast(Loc.t("radar.recorded", [str(info["plate"]), kmh, lim]), UITheme.CAUTION)


# ------------------------------------------------------------------ cameras
func _watch_cameras() -> void:
	if city.radars.is_empty():
		return
	var pp := Vector2(car.global_position.x, car.global_position.z)
	for ri in city.radars.size():
		var rd: Dictionary = city.radars[ri]
		var rp: Vector2 = rd["p"]
		var lim: int = rd["limit"]
		# The patrol car itself.
		var inside := pp.distance_to(rp) < CAMERA_TRIGGER + 4.0
		if inside and not _self_cam.get(ri, false):
			var kmh := absf(car.get_speed_kmh())
			if kmh > lim + TOLERANCE and not lights.beacon:
				conduct.penalize("camera", Loc.t("hud.camera_self", [roundi(kmh), lim]), 8)
		_self_cam[ri] = inside
		for i in traffic.cars.size():
			var c: Dictionary = traffic.cars[i]
			if not c["active"]:
				continue
			var cp: Vector3 = (c["node"] as Node3D).global_position
			if Vector2(cp.x, cp.z).distance_squared_to(rp) > CAMERA_TRIGGER * CAMERA_TRIGGER + 40.0:
				continue
			var key := "%d|%d" % [int(c["uid"]), ri]
			if _cam_hits.has(key):
				continue
			_cam_hits[key] = true
			var kmh := float(c["v"]) * 3.6
			if kmh <= lim + TOLERANCE:
				continue
			(c["offences"] as Array).append({"kind": "speed", "kmh": roundi(kmh), "limit": lim, "src": "camera",
					"where": str(rd["name"])})
			c["tracked"] = true
			if _dispatch_t <= 0.0:
				_dispatch_t = DISPATCH_GAP
				var info := traffic.info(i)
				var fwd := -(c["node"] as Node3D).global_transform.basis.z
				var s := float(rd["s"])
				var to_tolzor := Vector2(fwd.x, fwd.z).dot(net.region_dir(s)) > 0.0
				ui.radio(Loc.t("radio.camera", [str(rd["name"]), str(info["colour"]), Loc.t("kind." + str(info["kind"])),
						str(info["plate"]), roundi(kmh), lim, Loc.t("radio.to_tolzor" if to_tolzor else "radio.to_navkent")]))


# ------------------------------------------------------------------ seen
## A traffic car broke a rule (TrafficSystem.violation): a road camera near
## it records it; the inspector who sees it may record it (Qayd).
func _on_violation(i: int, kind: String) -> void:
	if shift_over or not traffic.is_active(i):
		return
	var c: Dictionary = traffic.cars[i]
	var info := traffic.info(i)
	var p: Vector3 = info["pos"]
	var where := str(net.edges[int(info["edge"])]["name"])
	if Loc.language == "uz_latn":
		where = Loc.uz_typography(where)
	for rd in city.radars:
		if (rd["p"] as Vector2).distance_to(Vector2(p.x, p.z)) < float(CAMERA_SEE.get(kind, 0.0)):
			(c["offences"] as Array).append({"kind": kind, "src": "camera", "where": str(rd["name"])})
			c["tracked"] = true
			if _dispatch_t <= 0.0:
				_dispatch_t = DISPATCH_GAP
				ui.radio(Loc.t("radio.camera_" + kind, [str(rd["name"]), str(info["colour"]),
						Loc.t("kind." + str(info["kind"])), str(info["plate"])]))
			break
	if not _can_see(p, kind, -(c["node"] as Node3D).global_transform.basis.z):
		if _test_mode != "":
			var cam := _active_camera()
			print("TEST not seen %s uid=%d: %.0f m, in view %s" % [kind, int(c["uid"]),
					cam.global_position.distance_to(p), str(cam.is_position_in_frustum(p + Vector3(0, 0.9, 0)))])
		return
	_witness = {"i": i, "uid": int(c["uid"]), "kind": kind, "t": WITNESS_S, "plate": str(info["plate"]),
			"where": where}
	ui.show_witness(true, Loc.t("viol." + kind), "%s  ·  %s %s" % [str(info["plate"]), str(info["colour"]),
			Loc.t("kind." + str(info["kind"]))])
	if _test_mode != "" and _test_pick < 0:
		print("TEST seen %s uid=%d %s at %.0f m" % [kind, int(c["uid"]), str(info["plate"]),
				p.distance_to(_active_camera().global_position)])
		_test_record_t = 3.0


## In the active camera's view, near enough, and nothing (a building)
## between: three sight lines (the car's middle, front and back at roof
## height), one clear is enough - a pole or a tree trunk hides no car.
func _can_see(p: Vector3, kind: String, fwd := Vector3.ZERO) -> bool:
	var cam := _active_camera()
	var at := p + Vector3(0, 0.9, 0)
	var reach := SEE_RANGE_ROAD if kind == "overtake" else SEE_RANGE
	if _night:
		reach *= 0.7
	if cam.global_position.distance_to(at) > reach or not cam.is_position_in_frustum(at):
		return false
	var space := patrol.get_world_3d().direct_space_state
	for off: float in [0.0, 1.6, -1.6]:
		var to := at + fwd * off + Vector3(0, 0.4 if off != 0.0 else 0.0, 0)
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, to, 1)
		if car is CollisionObject3D:
			q.exclude = [(car as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(to) < 3.0:
			return true
	return false


## Qayd of what was seen: the evidence for the protocol (weak by eye alone,
## strong with the body camera - docs/04 "Qayd etish").
func _record_witness() -> bool:
	var i := int(_witness["i"])
	if not traffic.is_active(i) or int(traffic.cars[i]["uid"]) != int(_witness["uid"]):
		_clear_witness()
		return false
	var c: Dictionary = traffic.cars[i]
	var kind := str(_witness["kind"])
	for o in c["offences"]:
		if str(o["kind"]) == kind and str(o["src"]) == "eye":
			hud.toast(Loc.t("radar.already"), UITheme.INFO)
			_clear_witness()
			return true
	(c["offences"] as Array).append({"kind": kind, "src": "eye", "where": str(_witness["where"]),
			"bodycam": Profile.has_tool("bodycam")})
	c["tracked"] = true
	Profile.stat("recorded")
	hud.toast(Loc.t("qayd.recorded", [str(_witness["plate"]), Loc.t("viol." + kind)]), UITheme.CAUTION)
	if _test_mode != "" and _test_pick < 0:
		_test_pick = i
	_clear_witness()
	return true


func _clear_witness() -> void:
	_witness = {}
	ui.show_witness(false)


## Whether the inspector's own Qayd of `kind` is on car c (the points of the
## protocol need it; a camera's record carries none - resolution 296).
static func _inspector_saw(c: Dictionary, kind: String) -> bool:
	for o in c["offences"]:
		if str(o["kind"]) == kind and str(o["src"]) == "eye":
			return true
	return false


# ------------------------------------------------------------------ stop
## The stop signal (baton out of the window, the loudspeaker): the car right
## ahead pulls over - or runs.
func signal_stop() -> void:
	if on_foot:
		return
	if _stop_i >= 0 and traffic.is_active(_stop_i):
		hud.toast(Loc.t("stop.busy"), UITheme.INFO)
		return
	if not lights.beacon:
		lights.beacon = true
	var i := traffic.car_ahead_of(car.global_position, -car.global_transform.basis.z, STOP_REACH)
	if i < 0:
		hud.toast(Loc.t("stop.nobody"), UITheme.INFO)
		return
	var c: Dictionary = traffic.cars[i]
	if not c.has("facts"):
		c["facts"] = DriverFacts.roll(_rng, _night)
	c["guilt"] = DriverFacts.guilt(c["facts"])
	var r := traffic.request_stop(i)
	_stop_i = i
	_stop_uid = int(c["uid"])
	_close_t = 0.0
	Profile.stat("stops")
	if r == "flee":
		_was_chase = true
		Profile.stat("chases")
		lights.siren = true
		hud.show_center(Loc.t("chase.flee"), UITheme.STOP, 3.0)
		ui.radio(Loc.t("radio.chase", [str(traffic.info(i)["plate"])]))
	else:
		_was_chase = false
		hud.toast(Loc.t("stop.pulling", [str(traffic.info(i)["plate"])]), UITheme.INFO)


func _stop_car() -> Dictionary:
	if _stop_i < 0 or not traffic.is_active(_stop_i) or int(traffic.cars[_stop_i]["uid"]) != _stop_uid:
		return {}
	return traffic.cars[_stop_i]


func _on_escaped(i: int) -> void:
	if i == _stop_i:
		hud.show_center(Loc.t("chase.lost"), UITheme.STOP, 3.0)
		Profile.stat("escaped")
		_end_stop()


func _on_stopped(i: int) -> void:
	if i == _stop_i:
		hud.toast(Loc.t("stop.stopped"), UITheme.GO)
		if _was_chase:
			var r := Profile.reward("chase")
			hud.toast(Loc.t("reward", [Profile.som(r[0]), r[1]]), UITheme.CAUTION)
			_was_chase = false


func _update_stop(dt: float) -> void:
	var c := _stop_car()
	if c.is_empty():
		if _stop_i >= 0:
			_end_stop()
		return
	var cp: Vector3 = (c["node"] as Node3D).global_position
	var mode := str(c["mode"])
	if mode == "flee":
		var d := cp.distance_to(car.global_position)
		ui.set_prompt(Loc.t("chase.distance", [roundi(d)]))
		if d < 30.0 and lights.siren:
			_close_t += dt
			if _close_t > GIVE_UP_S:
				traffic.give_up(_stop_i)
				hud.toast(Loc.t("chase.gave_up"), UITheme.GO)
		else:
			_close_t = maxf(_close_t - dt * 0.5, 0.0)
		return
	if mode != "stopped":
		return
	if on_foot:
		if _driver == null:
			_spawn_driver(c)
		# The driver turns to the inspector who comes up.
		var to := walker.global_position - _driver.global_position
		if Vector2(to.x, to.z).length() < 9.0:
			var yaw := atan2(-to.x, -to.z)
			_driver.rotation.y = lerp_angle(_driver.rotation.y, yaw, 1.0 - exp(-4.0 * dt))
		var d := walker.global_position.distance_to(cp)
		if not _panel_open and d < TALK_REACH:
			ui.set_prompt(Loc.t("prompt.talk"))
			ui.b_talk.lit = true
		else:
			ui.b_talk.lit = false
	else:
		var d := car.global_position.distance_to(cp)
		if d < 40.0 and absf(car.get_speed_kmh()) < 3.0:
			ui.set_prompt(Loc.t("prompt.exit"))


## The driver steps out and waits beside the car (the side away from the road).
func _spawn_driver(c: Dictionary) -> void:
	var node: Node3D = c["node"]
	var f: Dictionary = c["facts"]
	var kind := "woman" if f["woman"] else ("elder" if int(f["born"]) < 1966 else "man")
	if PeopleKit.available():
		var a := PersonActor.create(PeopleKit.pick(kind, _rng), "", PeopleKit.random_tint(_rng))
		# Waiting by the car: now and then on the phone.
		a.play("phone" if _rng.randf() < 0.3 else "idle", 0.0)
		_driver = a
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = PersonKit.mesh(kind)
		mi.material_override = PersonKit.single(PersonKit.look(_rng, "woman" if f["woman"] else "man"),
				PersonKit.IDLE, _rng.randf())
		_driver = mi
	patrol.add_child(_driver)
	# Beside the vehicle, half a metre off its side, by the rear door (a
	# car) or by the cab (a bus, a lorry: their front is far from the rear).
	var size := traffic.info(_stop_i) if _stop_i >= 0 and traffic.is_active(_stop_i) else {}
	var hw := float(size.get("half_width", 0.85))
	var hl := float(size.get("half_len", 2.2))
	var at := node.global_transform * Vector3(hw + 0.5, 0.0, 1.9 if hl < 2.8 else -hl + 1.6)
	# On whatever is under the feet: the road, or the kerb and sidewalk.
	var hit := patrol.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.5, 1))
	if not hit.is_empty():
		at.y = (hit["position"] as Vector3).y
	_driver.global_transform = Transform3D(node.global_transform.basis.rotated(Vector3.UP, PI * 0.75), at)


func _end_stop() -> void:
	if _driver:
		_driver.queue_free()
		_driver = null
	if _stop_i >= 0 and traffic.is_active(_stop_i) and int(traffic.cars[_stop_i]["uid"]) == _stop_uid:
		traffic.release(_stop_i)
	_stop_i = -1
	_stop_uid = -1
	_panel_open = false
	_bribe_done = false
	_found.clear()
	ui.stop_panel.close()
	ui.b_talk.lit = false
	if on_foot:
		walker.set_physics_process(true)


# ------------------------------------------------------------------ out / in
func door() -> void:
	if _panel_open:
		return
	if on_foot:
		if walker.global_position.distance_to(car.global_position) > DOOR_REACH + 1.0:
			hud.toast(Loc.t("foot.far"), UITheme.INFO)
			return
		_set_on_foot(false)
	else:
		if absf(car.get_speed_kmh()) > 3.0:
			hud.toast(Loc.t("foot.stop_first"), UITheme.CAUTION)
			return
		_set_on_foot(true)


func _set_on_foot(on: bool) -> void:
	on_foot = on
	if on:
		car.handbrake = 1.0
		var xf := car.global_transform
		var f := -xf.basis.z
		var yaw := atan2(-f.x, -f.z)
		walker.place(xf * Vector3(-1.45, 0.05, -0.3), yaw)
		walker.activate(true)
		traffic.walker = walker
		if peds:
			peds.focus = walker
		hud.minimap.focus = walker
	else:
		walker.activate(false)
		rig.camera.make_current()
		car.handbrake = 0.0
		traffic.walker = null
		if peds:
			peds.focus = car
		hud.minimap.focus = null
	patrol.controls.view_only = on
	patrol.controls.release_touch()
	hud.set_on_foot(on)
	ui.set_on_foot(on)


# ------------------------------------------------------------------ talk
func talk() -> void:
	var c := _stop_car()
	if c.is_empty() or str(c["mode"]) != "stopped" or not on_foot:
		return
	var cp: Vector3 = (c["node"] as Node3D).global_position
	if walker.global_position.distance_to(cp) > TALK_REACH:
		hud.toast(Loc.t("foot.far"), UITheme.INFO)
		return
	_panel_open = true
	walker.stick = Vector2.ZERO
	walker.set_physics_process(false)
	if _driver:
		walker.talk_to(_driver.global_position)
	if _driver is PersonActor:
		(_driver as PersonActor).play("talk", 0.35)
	elif _driver:
		PersonKit.set_anim((_driver as MeshInstance3D).material_override, PersonKit.TALK)
	var info := traffic.info(_stop_i)
	var f: Dictionary = c["facts"]
	var p := ui.stop_panel
	p.open("%s  ·  %s %s" % [str(info["plate"]), str(info["colour"]), Loc.t("kind." + str(info["kind"]))],
			Loc.t("stop.driver", [str(f["name"]), int(f["born"])]))
	_found.clear()
	for o in c["offences"]:
		var ok_kind := str(o["kind"])
		if ok_kind == "speed":
			_found["speed"] = true
			if str(o["src"]) == "radar":
				p.add_line(Loc.t("ev.radar", [int(o["kmh"]), int(o["limit"])]), UITheme.CAUTION)
			else:
				p.add_line(Loc.t("ev.camera", [str(o.get("where", "")), int(o["kmh"]), int(o["limit"])]), UITheme.CAUTION)
		elif ok_kind == "red" or ok_kind == "overtake":
			_found[ok_kind] = true
			if str(o["src"]) == "eye":
				p.add_line(Loc.t("ev.%s_eye" % ok_kind, [str(o.get("where", ""))]), UITheme.CAUTION)
				if o.get("bodycam", false):
					p.add_line(Loc.t("ev.bodycam"), UITheme.GO)
				else:
					p.add_line(Loc.t("ev.%s_weak" % ok_kind), UITheme.TEXT_DIM)
			else:
				p.add_line(Loc.t("ev.%s_camera" % ok_kind, [str(o.get("where", ""))]), UITheme.CAUTION)
	if f["belt_off"]:
		_found["belt"] = true
		p.add_line(Loc.t("ev.belt"), UITheme.CAUTION)
	if _found.is_empty():
		p.add_line(Loc.t("ev.none"), UITheme.TEXT_DIM)
	var checks: Array = [{"id": "docs", "text": Loc.t("check.docs")},
			{"id": "base", "text": Loc.t("check.base"), "enabled": Profile.has_tool("planshet")},
			{"id": "alko", "text": Loc.t("check.alko") if Profile.has_tool("alko") else Loc.t("check.alko_none"),
					"enabled": Profile.has_tool("alko")},
			{"id": "smell", "text": Loc.t("check.smell")}]
	if Profile.has_tool("taumetr"):
		checks.append({"id": "tint", "text": Loc.t("check.tint")})
	p.set_checks(checks)
	var charges: Array = []
	for id in DriverFacts.CHARGES:
		charges.append({"id": id, "text": Loc.t(str(DriverFacts.CHARGES[id][1]))})
	p.set_charges(charges)


func _check(id: String) -> void:
	var c := _stop_car()
	if c.is_empty():
		return
	var f: Dictionary = c["facts"]
	var p := ui.stop_panel
	match id:
		"docs":
			if _driver is PersonActor:
				# Hands the papers over, then goes on talking.
				(_driver as PersonActor).play("give", 0.3, 1.0, "talk")
			if f["license_ok"]:
				p.add_line(Loc.t("res.license_ok", [str(f.get("category", "B"))]), UITheme.GO)
			else:
				_found["license"] = true
				p.add_line(Loc.t("res.license_bad", [str(f["license_until"])]), UITheme.STOP)
			if f["insurance_ok"]:
				p.add_line(Loc.t("res.insurance_ok"), UITheme.GO)
			else:
				_found["insurance"] = true
				p.add_line(Loc.t("res.insurance_bad"), UITheme.STOP)
			if f["registration_ok"]:
				p.add_line(Loc.t("res.reg_ok"), UITheme.GO)
			else:
				_found["registration"] = true
				p.add_line(Loc.t("res.reg_bad"), UITheme.STOP)
			_maybe_bribe(f)
		"base":
			if f["wanted"]:
				_found["wanted"] = true
				p.add_line(Loc.t("res.wanted"), UITheme.STOP)
				ui.radio(Loc.t("radio.wanted", [str(traffic.info(_stop_i)["plate"])]))
			else:
				p.add_line(Loc.t("res.base_ok"), UITheme.GO)
			if int(f["unpaid"]) > 0:
				p.add_line(Loc.t("res.unpaid", [int(f["unpaid"])]), UITheme.TEXT_DIM)
			p.add_line(Loc.t("res.points", [_pts(float(f["points"]))]),
					UITheme.CAUTION if float(f["points"]) >= DriverFacts.POINTS_WARN else UITheme.TEXT_DIM)
		"alko":
			if f["drunk"]:
				_found["drunk"] = true
				p.add_line(Loc.t("res.drunk", [snappedf(_rng.randf_range(0.4, 1.4), 0.01)]), UITheme.STOP)
				_maybe_bribe(f)
			else:
				p.add_line(Loc.t("res.sober"), UITheme.GO)
		"smell":
			# A hint, not evidence: the protocol needs the alcotester's reading.
			if f["drunk"] and _rng.randf() < 0.75:
				p.add_line(Loc.t("res.smell"), UITheme.CAUTION)
			else:
				p.add_line(Loc.t("res.no_smell"), UITheme.TEXT_DIM)
		"tint":
			if f["tint"]:
				_found["tint"] = true
				p.add_line(Loc.t("res.tint_bad", [_rng.randi_range(12, 40)]), UITheme.STOP)
			else:
				p.add_line(Loc.t("res.tint_ok"), UITheme.GO)


func _maybe_bribe(f: Dictionary) -> void:
	if _bribe_done or not f["bribe"]:
		return
	var serious := false
	for id in _found:
		if str(DriverFacts.CHARGES[id][0]) != "light":
			serious = true
	if not serious:
		return
	_bribe_done = true
	ui.stop_panel.show_bribe(Loc.t("bribe.offer", [Profile.som(BRIBE)]))


func _bribe(accepted: bool) -> void:
	if accepted:
		Profile.add_money(BRIBE)
		_bribe_money += BRIBE
		Profile.adjust("honesty", -20)
		Profile.adjust("suspicion", 25)
		Profile.stat("bribes_taken")
		Profile.stat("decisions_bad")
		hud.toast(Loc.t("bribe.taken"), UITheme.STOP)
		_end_stop()
	else:
		Profile.adjust("honesty", 5)
		Profile.stat("bribes_refused")
		ui.stop_panel.add_line(Loc.t("bribe.refused"), UITheme.GO)


## The decision, judged on what was found: each charge with evidence pays
## (docs/05), each without costs discipline and trust.
func _decide(kind: String, charges: Array) -> void:
	var c := _stop_car()
	if c.is_empty():
		_end_stop()
		return
	var serious: Array = []
	for id in _found:
		if str(DriverFacts.CHARGES[id][0]) != "light":
			serious.append(id)
	var paid := 0
	var gained := 0
	var ok := true # the decision as a whole (the shift's correct / wrong)
	match kind:
		"protocol":
			if charges.is_empty():
				hud.toast(Loc.t("stop.pick"), UITheme.CAUTION)
				return
			var f: Dictionary = c["facts"]
			var added := 0.0
			for id in charges:
				if _found.has(id):
					var r := Profile.reward(str(DriverFacts.CHARGES[id][0]))
					paid += int(r[0])
					gained += int(r[1])
					var ap := DriverFacts.points_for(str(id), _radar_over(c))
					if str(id) in ["red", "overtake"] and not _inspector_saw(c, str(id)):
						ap = ["", 0.0]
					if float(ap[1]) > 0.0:
						added += float(ap[1])
						hud.toast(Loc.t("points.article", [str(ap[0]), _pts(float(ap[1]))]), UITheme.INFO)
				else:
					conduct.penalize("unfounded", Loc.t("stop.unfounded", [Loc.t(str(DriverFacts.CHARGES[id][1]))]), 15)
					Profile.adjust("trust", -5)
					Profile.stat("wrong")
					ok = false
			if added > 0.0:
				var total := float(f["points"]) + added
				f["points"] = total
				if total > DriverFacts.POINTS_COURT:
					hud.toast(Loc.t("points.court", [_pts(total)]), UITheme.STOP)
				elif total >= DriverFacts.POINTS_WARN:
					hud.toast(Loc.t("points.warn", [_pts(total)]), UITheme.CAUTION)
			for id in serious:
				if not id in charges:
					conduct.penalize("missed", Loc.t("stop.missed", [Loc.t(str(DriverFacts.CHARGES[id][1]))]), 5)
					ok = false
			Profile.stat("protocols")
		"warning":
			if not serious.is_empty():
				conduct.penalize("missed", Loc.t("stop.too_soft"), 5)
				ok = false
			elif not _found.is_empty():
				var r := Profile.reward("warning")
				paid += int(r[0])
				gained += int(r[1])
				Profile.adjust("trust", 2)
			Profile.stat("warnings")
		"release":
			if not serious.is_empty():
				conduct.penalize("missed", Loc.t("stop.too_soft"), 5)
				ok = false
			elif _found.is_empty():
				Profile.adjust("trust", 1)
			Profile.stat("released")
	Profile.stat("decisions_ok" if ok else "decisions_bad")
	if paid > 0 or gained > 0:
		hud.toast(Loc.t("reward", [Profile.som(paid), gained]), UITheme.CAUTION)
	_end_stop()


## How much over the limit the inspector's own radar reading was (camera
## readings carry no points).
func _radar_over(c: Dictionary) -> int:
	var over := 0
	for o in c["offences"]:
		if str(o["kind"]) == "speed" and str(o["src"]) == "radar":
			over = maxi(over, int(o["kmh"]) - int(o["limit"]))
	return over


static func _pts(v: float) -> String:
	return ("%.1f" % v).replace(".", ",").trim_suffix(",0")


# ------------------------------------------------------------------ frame
func _process(dt: float) -> void:
	if car == null:
		return
	_dispatch_t = maxf(_dispatch_t - dt, 0.0)
	ui.set_prompt("")
	_shift_clock(dt)
	if not _witness.is_empty():
		_witness["t"] = float(_witness["t"]) - dt
		if float(_witness["t"]) <= 0.0 or not traffic.is_active(int(_witness["i"])):
			_clear_witness()
		else:
			ui.set_prompt(Loc.t("prompt.record"))
	if radar_on:
		_update_radar()
	if not on_foot and _stop_i < 0 and lights.beacon:
		var ahead := traffic.car_ahead_of(car.global_position, -car.global_transform.basis.z, STOP_REACH)
		ui.b_stop.lit = ahead >= 0
		if ahead >= 0:
			ui.set_prompt(Loc.t("prompt.stop"))
	else:
		ui.b_stop.lit = false
	_update_stop(dt)
	if on_foot:
		ui.b_door.lit = walker.global_position.distance_to(car.global_position) < DOOR_REACH + 1.0
	else:
		ui.b_door.lit = absf(car.get_speed_kmh()) < 3.0
	_tick += dt
	if _tick > 0.1:
		_tick = 0.0
		_watch_cameras()


# ------------------------------------------------------------------ shift
## The shift's clock (patrol mode only; free driving has no shift).
func _shift_clock(dt: float) -> void:
	if shift_over or Session.mode != Session.Mode.PATROL:
		return
	_shift_t += dt
	if _test_end_at > 0.0:
		# --test-shift-end=S: after S s (and after the test's own stop, if any).
		var busy := _test_mode != "" and "--test-decide" in OS.get_cmdline_user_args() and _test_step < 5
		if _shift_t > _test_end_at and not busy and _stop_i < 0:
			end_shift("time")
		return
	if not _ending_told and _shift_t > SHIFT_S - 60.0:
		_ending_told = true
		hud.toast(Loc.t("shift.one_minute"), UITheme.INFO)
	# The time is up: once the stop in hand is over.
	if _shift_t >= SHIFT_S and _stop_i < 0:
		end_shift("time")


## Ends the shift ("time"; "player" from the pause menu; "discipline" at
## 0): pays it, keeps the records, shows the report over the paused patrol.
func end_shift(reason := "player") -> void:
	if shift_over:
		return
	shift_over = true
	_clear_witness()
	if _stop_i >= 0:
		_end_stop()
	var share := clampf(_shift_t / SHIFT_S, 0.0, 1.0)
	var pay := roundi(Profile.shift_pay() * share * (0.5 if reason == "discipline" else 1.0) / 1000.0) * 1000
	if pay > 0:
		Profile.add_money(pay)
	var st: Dictionary = Profile.data["stats"]
	var s0: Dictionary = _shift0["stats"]
	var sum := {"reason": reason, "time": _shift_t, "discipline": conduct.discipline, "pay": pay, "share": share,
			"bribes": _bribe_money, "money": Profile.money() - int(_shift0["money"]),
			"xp": Profile.xp() - int(_shift0["xp"]), "rank0": int(_shift0["rank"]), "rank": Profile.rank_index()}
	for k in ["stops", "protocols", "warnings", "released", "chases", "escaped"]:
		sum[k] = int(st.get(k, 0)) - int(s0.get(k, 0))
	sum["correct"] = int(st.get("decisions_ok", 0)) - int(s0.get("decisions_ok", 0))
	sum["wrong"] = int(st.get("decisions_bad", 0)) - int(s0.get("decisions_bad", 0))
	sum["records"] = int(st.get("radar", 0)) - int(s0.get("radar", 0)) \
			+ int(st.get("recorded", 0)) - int(s0.get("recorded", 0))
	sum["rewards"] = int(sum["money"]) - pay - _bribe_money
	# The bests are of honest work: the bribe money does not count.
	var recs: Array = []
	for r in [["money", int(sum["money"]) - _bribe_money], ["xp", int(sum["xp"])],
			["protocols", int(sum["protocols"])], ["correct", int(sum["correct"])]]:
		if Profile.best(str(r[0]), int(r[1])):
			recs.append(r)
	sum["new_records"] = recs
	if _test_end_at > 0.0:
		print("TEST shift end ", sum)
	if radar_on:
		toggle_radar()
	ui.set_prompt("")
	report = ShiftReport.new()
	patrol.add_child(report)
	report.open(sum)
	report.to_menu.connect(func() -> void: Session.back_to_menu())
	report.again.connect(func() -> void: Session.restart_drive())
	get_tree().paused = true


# ------------------------------------------------------------------ checks
## --test-stop: stops the nearest car by itself, walks up to it and opens
## the documents (for screenshots of the whole stop without hands).
## --test-redlight: every driver runs red lights; the inspector stands on
## foot at the town's nearest signalled junction; the first runner seen is
## recorded, then stopped as --test-stop does (its panel shows the charge).
## --test-overtake: on the country road (with --at=kmX), a slow car and a
## fast one behind it come the other way; the fast one overtakes over the
## double solid line; recorded and stopped the same way.
## --test-decide: the stop's protocol is written with what was found.
## --test-shift-end[=S]: the shift ends after S s (4 by default).
var _test_t := -1.0
var _test_step := 0
var _test_mode := ""
var _test_pick := -1
var _test_record_t := -1.0
var _test_end_at := -1.0
var _stage_t := 0.0
var _staged := false


func _ready() -> void:
	if "--radar" in OS.get_cmdline_user_args():
		toggle_radar.call_deferred()
	if "--test-stop" in OS.get_cmdline_user_args() or "--test-flee" in OS.get_cmdline_user_args():
		_test_t = 0.0


func _test_setup() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test-redlight" in args:
		_test_mode = "redlight"
		traffic.red_share = 1.0
	elif "--test-overtake" in args:
		_test_mode = "overtake"
		traffic.overtake_share = 1.0
	for a in args:
		if a.begins_with("--test-shift-end"):
			_test_end_at = float(a.get_slice("=", 1)) if "=" in a else 4.0


func _test_violations(dt: float) -> void:
	if not _staged:
		if Loading.is_covering():
			return
		_stage_t += dt
		if _stage_t < 2.0:
			return
		_staged = _stage_redlight() if _test_mode == "redlight" else _stage_overtake()
		if not _staged:
			_stage_t = 1.0 # again in a second
		return
	if _test_record_t > 0.0:
		_test_record_t -= dt
		if _test_record_t <= 0.0:
			record()
			if _test_pick >= 0:
				print("TEST recorded uid=%d" % int(traffic.cars[_test_pick]["uid"]))
				if on_foot:
					_set_on_foot(false)
				_test_t = 0.0
				_test_step = 0


## The inspector on foot on the corner of the signalled junction nearest
## the patrol car, looking into it.
func _stage_redlight() -> bool:
	var cp := Vector2(car.global_position.x, car.global_position.z)
	var best := -1
	var bd := INF
	for nid in city.signals.junctions:
		var nd: Dictionary = net.nodes[nid]
		if net.is_rural_edge(int((nd["out"] as Array)[0]["edge"])):
			continue
		var d := (nd["p"] as Vector2).distance_to(cp)
		if d < bd:
			bd = d
			best = int(nid)
	if best < 0:
		return false
	for l in net.lanes:
		if int(l["to_node"]) != best:
			continue
		var pts: PackedVector2Array = l["pts"]
		var e := pts[pts.size() - 1]
		var d := (e - pts[pts.size() - 2]).normalized()
		var spec: Dictionary = net.edges[int(l["edge"])]["spec"]
		var across := int(l["count"]) - 1 - int(l["index"])
		var off := float(spec["lane_w"]) * (0.5 + across) + float(spec.get("ariq", 0.0)) + 1.6
		var spot := e - d * 12.0 + Vector2(-d.y, d.x) * off
		var look := (net.nodes[best]["p"] as Vector2) - spot
		# The patrol car out of the lanes (it starts in one), parked on the
		# sidewalk behind the inspector: else the traffic queues behind it.
		var park := spot - d * 9.0
		car.teleport(Transform3D(Basis.looking_at(Vector3(d.x, 0.0, d.y)), Vector3(park.x, 0.6, park.y)), true)
		_set_on_foot(true)
		# (PlayerWalker: its camera looks along (-sin yaw, -cos yaw).)
		walker.place(Vector3(spot.x, 0.4, spot.y), atan2(-look.x, -look.y))
		print("TEST redlight: junction %d, on foot at (%.0f, %.0f)" % [best, spot.x, spot.y])
		return true
	return false


## A slow car and an overtaker behind it, 200-350 m ahead on the other side
## of the country road, coming this way.
func _stage_overtake() -> bool:
	car.handbrake = 1.0
	var f3 := -_active_camera().global_transform.basis.z # (where the picture looks)
	var f := Vector2(f3.x, f3.z).normalized()
	var cp := Vector2(car.global_position.x, car.global_position.z)
	var q := net.region_locate(cp)
	var dir := 1.0 if net.region_dir(q.x).dot(f) > 0.0 else -1.0
	print("TEST overtake: at km %.2f looking %s the chainage, junctions at %s" % [q.x / 1000.0,
			"up" if dir > 0.0 else "down", str(traffic.road_junctions())])
	for dist: float in [150.0, 170.0, 190.0, 210.0, 240.0, 270.0]:
		var s := q.x + dir * dist
		var d2 := net.region_dir(s)
		var pt := net.region_point(s) + Vector2(-d2.y, d2.x) * (-dir * 1.8)
		var r := traffic.inner_lane_at(pt, -d2 * dir)
		if r.is_empty():
			continue
		var lane := int(r[0])
		var L := float(net.lanes[lane]["length"])
		if L < 40.0:
			continue
		var lead_s := clampf(float(r[1]), 34.0, L - 4.0)
		var slots := _free_slots()
		if slots.size() < 2:
			return false
		if not traffic.stage_car(slots[0], lane, lead_s, 14.0) or not traffic.stage_car(slots[1], lane, lead_s - 30.0, 15.0):
			return false
		var a: Dictionary = traffic.cars[slots[0]]
		a["drive"] = 0.5
		a["speeder"] = false
		a["overtaker"] = false
		a["tracked"] = true
		var b: Dictionary = traffic.cars[slots[1]]
		b["speeder"] = true
		b["drive"] = 1.4
		b["overtaker"] = true
		b["ot_cool"] = 0.0
		b["tracked"] = true
		print("TEST overtake staged: lane %d (%.0f m), slow uid=%d, overtaker uid=%d, %.0f m ahead" % [lane, L,
				int(a["uid"]), int(b["uid"]), dist])
		return true
	return false


## Two traffic slots for staged cars: idle ones first, else the furthest;
## the second (the overtaker) a car, not a bus or a lorry.
func _free_slots() -> Array[int]:
	var order: Array[int] = []
	for i in traffic.cars.size():
		var c: Dictionary = traffic.cars[i]
		if c["active"] and (str(c["mode"]) != "drive" or c.get("tracked", false)):
			continue
		order.append(i)
	var cp := car.global_position
	order.sort_custom(func(x: int, y: int) -> bool:
		var cx: Dictionary = traffic.cars[x]
		var cy: Dictionary = traffic.cars[y]
		var dx := INF if not cx["active"] else (cx["node"] as Node3D).global_position.distance_to(cp)
		var dy := INF if not cy["active"] else (cy["node"] as Node3D).global_position.distance_to(cp)
		return dx > dy)
	var out: Array[int] = []
	for i in order:
		var big: bool = (traffic.cars[i].get("opt", {}) as Dictionary).get("keep_right", false)
		if out.size() == 0 or not big:
			out.append(i)
		if out.size() == 2:
			break
	return out


func _physics_process(dt: float) -> void:
	if _test_mode != "":
		_test_violations(dt)
	if _test_t < 0.0:
		if "--test-flee" in OS.get_cmdline_user_args() and _stop_i >= 0 and traffic.is_active(_stop_i):
			var c: Dictionary = traffic.cars[_stop_i]
			if Engine.get_physics_frames() % 60 == 0:
				print("TEST flee mode=%s v=%.1f d=%.0f" % [c["mode"], float(c["v"]) * 3.6,
						(c["node"] as Node3D).global_position.distance_to(car.global_position)])
		return
	_test_t += dt
	match _test_step:
		0:
			if _test_t < 3.0:
				return
			var best := -1
			if _test_pick >= 0:
				best = _test_pick if traffic.is_active(_test_pick) else -1
			else:
				var bd := 180.0
				for i in traffic.cars.size():
					if traffic.cars[i]["active"]:
						var d := (traffic.cars[i]["node"] as Node3D).global_position.distance_to(car.global_position)
						if d < bd and d > 20.0:
							bd = d
							best = i
			if best < 0:
				return
			var c: Dictionary = traffic.cars[best]
			c["facts"] = DriverFacts.roll(_rng, _night)
			if _test_pick < 0:
				c["facts"]["belt_off"] = true
				c["facts"]["insurance_ok"] = false
				(c["offences"] as Array).append({"kind": "speed", "kmh": 84, "limit": 60, "src": "radar"})
			var flee := "--test-flee" in OS.get_cmdline_user_args()
			Profile.stat("stops")
			print("TEST stop -> ", traffic.request_stop(best, 1.0 if flee else 0.0))
			if flee:
				_test_t = -1.0
				lights.siren = true
			_stop_i = best
			_stop_uid = int(c["uid"])
			lights.beacon = true
			_test_step = 1
		1:
			var c := _stop_car()
			if c.is_empty():
				_test_step = 0
				return
			if str(c["mode"]) != "stopped":
				return
			var node: Node3D = c["node"]
			var xf := node.global_transform
			car.handbrake = 0.0
			car.teleport(Transform3D(xf.basis, xf * Vector3(0.3, 0.35, 11.0)), true)
			_test_t = 0.0
			_test_step = 2
		2:
			if _test_t < 1.5:
				return
			_set_on_foot(true)
			var node: Node3D = _stop_car()["node"]
			walker.place(node.global_transform * Vector3(-1.6, 0.05, 0.6), node.global_rotation.y + PI * 0.5)
			_test_t = 0.0
			_test_step = 3
		3:
			if _test_t < 2.0:
				return
			talk()
			_check("docs")
			_check("smell")
			_test_t = 0.0
			_test_step = 4
		4:
			# --test-decide: the found charges ticked, then the protocol.
			if "--test-decide" in OS.get_cmdline_user_args() and _panel_open:
				if _test_t > 2.0:
					for id in _found:
						ui.stop_panel.tick_charge(str(id))
				if _test_t > 4.5:
					print("TEST decide protocol ", _found.keys())
					_decide("protocol", _found.keys())
					_test_step = 5
				return
			# --test-orbit: the camera circles the inspector and the driver
			# (pictures of the people at a stop).
			if not "--test-orbit" in OS.get_cmdline_user_args() or _driver == null:
				return
			var mid := (walker.global_position + _driver.global_position) * 0.5
			var a := _test_t * 0.45
			walker.camera.global_position = mid + Vector3(cos(a) * 4.2, 1.5, sin(a) * 4.2)
			walker.camera.look_at(mid + Vector3(0, 0.95, 0), Vector3.UP)
