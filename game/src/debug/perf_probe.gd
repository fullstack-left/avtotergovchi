class_name PerfProbe
extends Node
## The "--perf" measurement (DebugShots creates it; nothing of it exists
## without the flag): every 2 s and as a summary at exit, the frame rate
## (average, 1 % low), the CPU split per game system, the render thread's CPU
## and the GPU time of the main viewport, draws (scene / shadow pass / UI),
## primitives, objects and memory.
##
## The per-system split: each measured system's nodes are moved to their own
## process (and physics) priority slot, between two marker nodes that read
## Time.get_ticks_usec(); the difference is that system's script time this
## frame. Only under --perf: the slots change the order the systems run in
## (all after the unmeasured nodes), which a measuring run can live with.

const BASE_PRIORITY := 100000
const WINDOW := 2.0
const SETTLE := 1.0 # s after the loading page goes before frames count

## Systems: name -> global script class names (or the patrol root, "patrol").
const SYSTEMS := [
	["traffic", ["TrafficSystem"]],
	["people", ["PedestrianSystem", "PersonActor", "PlayerWalker"]],
	["director", ["PatrolDirector"]],
	["conduct", ["ConductMonitor"]],
	["car", ["Car", "PoliceLights", "HeadlampInsides"]],
	["controls", ["DriverControls"]],
	["camera", ["CameraRig", "MirrorViews"]],
	["signals", ["SignalController", "TrafficLight"]],
	["weather", ["Weather"]],
	["hud", ["PatrolHud", "PatrolUI", "CityMinimap"]],
	["patrol", ["patrol"]],
]


class Mark extends Node:
	var probe: PerfProbe
	var slot := 0
	var end := false

	func _process(_d: float) -> void:
		probe._mark(slot, end, false)

	func _physics_process(_d: float) -> void:
		probe._mark(slot, end, true)


class Timeline extends Node:
	var probe: PerfProbe

	func _process(_d: float) -> void:
		probe._last_proc_wall = float(Time.get_ticks_usec() - probe._proc_start)


var _t0 := [] # per slot, [process start, physics start]
var _proc_us: PackedFloat64Array = [] # this window, per slot
var _phys_us: PackedFloat64Array = []
var _tot_proc_us: PackedFloat64Array = [] # the whole run, per slot
var _tot_phys_us: PackedFloat64Array = []
var _nodes_in: PackedInt32Array = []
var _scene: Node
var _vp_rid: RID

var _win_t := 0.0
var _win_frames := 0
var _win_ms: PackedFloat32Array = []
var _win := {} # monitor sums this window
var _all_ms: PackedFloat32Array = []
var _all := {} # monitor sums the whole run
var _all_n := 0
## A frame longer than this (ms) is reported (PERF2_HITCH); --hitch-ms=N.
var HITCH_MS := 40.0
var _max := {}
var _counting_since := -1.0
var _t := 0.0
var _phys_ticks := 0
var _all_phys_ticks := 0
# The frame's timeline (main thread): the physics ticks (scripts + the
# physics server's step, where the C++ car model runs), the idle process
# (scripts), the rest (rendering, waiting for the GPU, the OS).
var _phys_start := -1
var _proc_start := 0
var _prev_frame_us := 0
var _last_phys_wall := 0.0
var _last_proc_wall := 0.0
var _end_mark: Node


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hitch-ms="):
			HITCH_MS = float(arg.substr(11))
	name = "PerfProbe"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -BASE_PRIORITY # first in the frame
	process_physics_priority = -BASE_PRIORITY # first in every tick
	for s in SYSTEMS.size():
		_t0.append([0, 0])
	_proc_us.resize(SYSTEMS.size())
	_phys_us.resize(SYSTEMS.size())
	_tot_proc_us.resize(SYSTEMS.size())
	_tot_phys_us.resize(SYSTEMS.size())
	_nodes_in.resize(SYSTEMS.size())
	for s in SYSTEMS.size():
		for end in [false, true]:
			var m := Mark.new()
			m.probe = self
			m.slot = s
			m.end = end
			m.name = "Mark_%s_%s" % [SYSTEMS[s][0], "end" if end else "begin"]
			m.process_mode = Node.PROCESS_MODE_ALWAYS
			m.process_priority = BASE_PRIORITY + s * 3 + (2 if end else 0)
			m.process_physics_priority = m.process_priority
			add_child(m)
	_end_mark = Timeline.new()
	_end_mark.probe = self
	_end_mark.name = "Mark_frame_end"
	_end_mark.process_mode = Node.PROCESS_MODE_ALWAYS
	_end_mark.process_priority = BASE_PRIORITY * 2
	add_child(_end_mark)
	_vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	get_tree().node_added.connect(_on_node_added)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--perf-window="):
			# A phone-sized window on a computer (Settings maximises otherwise).
			var wh := arg.substr(14).split("x")
			if wh.size() == 2 and DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	print("PERF_SETUP renderer=%s gpu='%s' window=%s physics_hz=%d args=%s" % [
			RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(),
			DisplayServer.window_get_size(), Engine.physics_ticks_per_second, " ".join(OS.get_cmdline_user_args())])


func _physics_process(_d: float) -> void:
	_phys_ticks += 1
	if _phys_start < 0:
		_phys_start = Time.get_ticks_usec()


func _mark(slot: int, end: bool, physics: bool) -> void:
	var now := Time.get_ticks_usec()
	var k := 1 if physics else 0
	if not end:
		_t0[slot][k] = now
		return
	var dt := float(now - int(_t0[slot][k]))
	if physics:
		_phys_us[slot] += dt
	else:
		_proc_us[slot] += dt


## A node added later (the walker, a person at a stop, a HUD panel): into
## the slot of its own class or of the nearest measured ancestor.
func _on_node_added(n: Node) -> void:
	if _scene == null or not is_instance_valid(_scene) or not _scene.is_ancestor_of(n):
		return
	var a := n
	var slot := -1
	while a != null and a != _scene:
		slot = _slot_of(a)
		if slot >= 0:
			break
		a = a.get_parent()
	if slot < 0 or SYSTEMS[slot][0] == "patrol" and a != n:
		return
	n.process_priority = BASE_PRIORITY + slot * 3 + 1
	n.process_physics_priority = BASE_PRIORITY + slot * 3 + 1
	_nodes_in[slot] += 1


## Puts the scene's systems into their slots (once per scene; later nodes
## arrive through _on_node_added).
func _scan() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	_scene = scene
	var counts := PackedInt32Array()
	counts.resize(SYSTEMS.size())
	_assign(scene, -1, counts)
	_nodes_in = counts


func _assign(n: Node, inherited: int, counts: PackedInt32Array) -> void:
	var slot := inherited
	var own := _slot_of(n)
	if own >= 0:
		slot = own
	if slot >= 0 and n.process_priority != BASE_PRIORITY + slot * 3 + 1:
		n.process_priority = BASE_PRIORITY + slot * 3 + 1
		n.process_physics_priority = BASE_PRIORITY + slot * 3 + 1
	if slot >= 0:
		counts[slot] += 1
	for c in n.get_children():
		# The patrol root's children are systems of their own (or "other").
		_assign(c, slot if slot >= 0 and SYSTEMS[slot][0] != "patrol" else -1, counts)


func _slot_of(n: Node) -> int:
	var cls := ""
	var scr := n.get_script() as Script
	if scr:
		cls = scr.get_global_name()
	if n == _scene and String(n.name).to_lower() == "patrol":
		cls = "patrol"
	if cls == "":
		return -1
	for s in SYSTEMS.size():
		if cls in SYSTEMS[s][1]:
			return s
	return -1


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	_last_phys_wall = float(now - _phys_start) if _phys_start >= 0 else 0.0
	_phys_start = -1
	var proc_wall := _last_proc_wall # the previous frame's
	_proc_start = now
	var prev_us := _prev_frame_us
	_prev_frame_us = now
	_t += delta
	if get_tree().current_scene != _scene:
		_scan()
	var covering: bool = Loading.is_covering() if is_instance_valid(Loading) else false
	if covering or get_tree().paused:
		_counting_since = -1.0
		_reset_window()
		return
	if _counting_since < 0.0:
		_counting_since = _t
		_reset_window()
		return
	if _t - _counting_since < SETTLE:
		_reset_window()
		return
	# The real time since the last frame (delta is smoothed by the engine's
	# timer sync and hides a long frame).
	var ms := float(now - prev_us) / 1000.0 if prev_us > 0 else delta * 1000.0
	_win_ms.append(ms)
	_all_ms.append(ms)
	_win_frames += 1
	var sample := _sample()
	if ms > HITCH_MS:
		print("PERF2_HITCH t=%.2f frame=%.1fms physics_wall=%.1fms process_wall(prev)=%.1fms render_cpu=%.1fms gpu=%.1fms" % [
				_t, ms, _last_phys_wall / 1000.0, proc_wall / 1000.0, sample["render_cpu"], sample["render_gpu"]])
		var who := PackedStringArray()
		for s in SYSTEMS.size():
			if _phys_us[s] > 1000.0 or _proc_us[s] > 1000.0:
				who.append("%s physics=%.1fms process(prev)=%.1fms" % [SYSTEMS[s][0], _phys_us[s] / 1000.0,
						_proc_us[s] / 1000.0])
		if not who.is_empty():
			print("PERF2_HITCH   by system: %s" % ", ".join(who))
	sample["phys_wall"] = _last_phys_wall / 1000.0
	sample["proc_wall"] = proc_wall / 1000.0
	for k in sample:
		_win[k] = float(_win.get(k, 0.0)) + float(sample[k])
		_all[k] = float(_all.get(k, 0.0)) + float(sample[k])
		_max[k] = maxf(float(_max.get(k, -INF)), float(sample[k]))
	_all_n += 1
	# The systems' time is read here for the previous frame's work.
	for s in SYSTEMS.size():
		_tot_proc_us[s] += _proc_us[s]
		_tot_phys_us[s] += _phys_us[s]
	_all_phys_ticks += _phys_ticks
	_win_t += delta
	if _win_t >= WINDOW:
		_print_window()
		_reset_window()
	else:
		_win_keep_systems()


var _win_proc: PackedFloat64Array = []
var _win_phys: PackedFloat64Array = []
var _win_ticks := 0


func _win_keep_systems() -> void:
	if _win_proc.size() != SYSTEMS.size():
		_win_proc.resize(SYSTEMS.size())
		_win_phys.resize(SYSTEMS.size())
	for s in SYSTEMS.size():
		_win_proc[s] += _proc_us[s]
		_win_phys[s] += _phys_us[s]
		_proc_us[s] = 0.0
		_phys_us[s] = 0.0
	_win_ticks += _phys_ticks
	_phys_ticks = 0


func _reset_window() -> void:
	_win_t = 0.0
	_win_frames = 0
	_win_ms.clear()
	_win.clear()
	_win_proc.resize(SYSTEMS.size())
	_win_phys.resize(SYSTEMS.size())
	_win_proc.fill(0.0)
	_win_phys.fill(0.0)
	_win_ticks = 0
	_proc_us.fill(0.0)
	_phys_us.fill(0.0)
	_phys_ticks = 0


func _sample() -> Dictionary:
	var rs := RenderingServer
	var vp := _vp_rid
	return {
		"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"render_cpu": rs.viewport_get_measured_render_time_cpu(vp) + rs.get_frame_setup_time_cpu(),
		"render_gpu": rs.viewport_get_measured_render_time_gpu(vp),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objs": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"vis_draws": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"vis_prims": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_prims": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_objs": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		"ui_draws": rs.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	}


static func _low_1(ms: PackedFloat32Array) -> Array:
	## [average ms, 1 % low fps (mean of the slowest 1 % of frames), p99 ms, worst ms]
	if ms.is_empty():
		return [0.0, 0.0, 0.0, 0.0]
	var s := ms.duplicate()
	s.sort()
	var total := 0.0
	for v in s:
		total += v
	var n1 := maxi(1, s.size() / 100)
	var worst := 0.0
	for i in n1:
		worst += s[s.size() - 1 - i]
	worst /= n1
	return [total / s.size(), 1000.0 / maxf(worst, 0.001), s[mini(int(s.size() * 0.99), s.size() - 1)], s[-1]]


## Script time per system: idle process in ms per frame, physics in ms per
## physics tick (comparable between an uncapped desktop run and a phone at
## 60 fps / 60 ticks).
func _systems_line(proc: PackedFloat64Array, phys: PackedFloat64Array, frames: int, ticks: int) -> String:
	var parts := PackedStringArray()
	var sum := 0.0
	for s in SYSTEMS.size():
		if _nodes_in[s] == 0:
			continue
		var p := proc[s] / 1000.0 / maxi(frames, 1)
		var f := phys[s] / 1000.0 / maxi(ticks, 1)
		sum += p + f
		parts.append("%s=%.3f+%.3f" % [SYSTEMS[s][0], p, f])
	return "scripts ms (process/frame + physics/tick) %s sum=%.3f" % [" ".join(parts), sum]


## The frame's main-thread timeline: physics per tick (scripts, then the
## server step with Jolt and the C++ car), idle process per frame (measured
## scripts, the rest), and what is left of the frame (render submission,
## waiting on the GPU, the OS).
func _timeline_line(sums: Dictionary, proc: PackedFloat64Array, phys: PackedFloat64Array, frames: int,
		ticks: int, frame_ms: float) -> String:
	var f := float(maxi(frames, 1))
	var tk := float(maxi(ticks, 1))
	var phys_scripts := 0.0
	var proc_scripts := 0.0
	for s in SYSTEMS.size():
		phys_scripts += phys[s] / 1000.0
		proc_scripts += proc[s] / 1000.0
	var phys_wall: float = sums["phys_wall"]
	var proc_wall: float = sums["proc_wall"]
	return "timeline ticks/frame=%.2f physics/tick=%.3f (scripts %.3f, server+car %.3f) process/frame=%.3f (measured %.3f, other %.3f) rest/frame=%.3f | main thread at 60fps/60Hz ~ %.2f ms + render" % [
			tk / f, phys_wall / tk, phys_scripts / tk, (phys_wall - phys_scripts) / tk, proc_wall / f,
			proc_scripts / f, (proc_wall - proc_scripts) / f, frame_ms - phys_wall / f - proc_wall / f,
			phys_wall / tk + proc_wall / f]


func _print_window() -> void:
	_win_keep_systems()
	var f := maxi(_win_frames, 1)
	var l := _low_1(_win_ms)
	print("PERF2 t=%5.1f fps=%5.1f low1=%5.1f frame=%5.2fms p99=%5.2fms | render_cpu=%5.2f gpu=%5.2f (monitors max/s: process=%5.2f physics=%5.2f) | draws=%d (scene %d shadow %d ui %d) prims=%dk (shadow %dk) objs=%d shadow_objs=%d | mem=%.0fMB vram=%.0fMB nodes=%d" % [
			_t, 1000.0 / maxf(l[0], 0.001), l[1], l[0], l[2],
			_win["render_cpu"] / f, _win["render_gpu"] / f, _win["process"] / f, _win["physics"] / f,
			roundi(_win["draws"] / f), roundi(_win["vis_draws"] / f), roundi(_win["shadow_draws"] / f),
			roundi(_win["ui_draws"] / f), roundi(_win["prims"] / f / 1000.0), roundi(_win["shadow_prims"] / f / 1000.0),
			roundi(_win["objs"] / f), roundi(_win["shadow_objs"] / f),
			_win["mem"] / f, _win["vram"] / f, roundi(_win["nodes"] / f)])
	print("PERF_SYS t=%5.1f %s" % [_t, _systems_line(_win_proc, _win_phys, f, _win_ticks)])
	print("PERF_TL t=%5.1f %s" % [_t, _timeline_line(_win, _win_proc, _win_phys, f, _win_ticks, l[0])])


func summary() -> void:
	if _all_n == 0:
		print("PERF2_SUMMARY no frames counted")
		return
	var n := float(_all_n)
	var l := _low_1(_all_ms)
	var vp := get_viewport()
	print("PERF2_SUMMARY frames=%d fps=%.1f low1=%.1f frame=%.2fms p99=%.2fms worst=%.2fms | window=%s 3d_scale=%.2f msaa=%d" % [
			_all_n, 1000.0 / maxf(l[0], 0.001), l[1], l[0], l[2], l[3], DisplayServer.window_get_size(),
			vp.scaling_3d_scale, vp.msaa_3d])
	print("PERF2_SUMMARY render_cpu=%.2fms gpu=%.2fms (max gpu %.2f)" % [_all["render_cpu"] / n,
			_all["render_gpu"] / n, _max["render_gpu"]])
	print("PERF2_SUMMARY draws=%d (max %d) scene=%d shadow=%d ui=%d prims=%dk (max %dk) shadow_prims=%dk objs=%d shadow_objs=%d" % [
			roundi(_all["draws"] / n), roundi(_max["draws"]), roundi(_all["vis_draws"] / n),
			roundi(_all["shadow_draws"] / n), roundi(_all["ui_draws"] / n), roundi(_all["prims"] / n / 1000.0),
			roundi(_max["prims"] / 1000.0), roundi(_all["shadow_prims"] / n / 1000.0), roundi(_all["objs"] / n),
			roundi(_all["shadow_objs"] / n)])
	print("PERF2_SUMMARY mem=%.0fMB (max %.0f) vram=%.0fMB nodes=%d" % [_all["mem"] / n, _max["mem"],
			_all["vram"] / n, roundi(_all["nodes"] / n)])
	print("PERF2_SUMMARY %s" % _systems_line(_tot_proc_us, _tot_phys_us, _all_n, _all_phys_ticks))
	print("PERF2_SUMMARY %s" % _timeline_line(_all, _tot_proc_us, _tot_phys_us, _all_n, _all_phys_ticks, l[0]))
	var parts := PackedStringArray()
	for s in SYSTEMS.size():
		parts.append("%s=%d" % [SYSTEMS[s][0], _nodes_in[s]])
	print("PERF2_SUMMARY nodes_per_system %s" % " ".join(parts))
	_draw_estimate()
	if "--perf-detail" in OS.get_cmdline_user_args() and get_tree().current_scene:
		var pd := load("res://src/debug/perf_detail.gd") as GDScript
		pd.traffic(get_tree().current_scene.get_node_or_null("TrafficSystem"))
		pd.player_car(get_tree().current_scene, get_viewport().get_camera_3d())


## What the main camera draws now, by group: the instances that are visible,
## inside their visibility range and in the view frustum (an estimate of
## the scene pass, a surface = a draw), and the shadow casters within the
## sun's shadow distance (the shadow pass).
func _draw_estimate() -> void:
	var cam := get_viewport().get_camera_3d()
	var scene := get_tree().current_scene
	if cam == null or scene == null:
		return
	var planes := cam.get_frustum()
	var eye := cam.global_position
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	var shadow_d := sun.directional_shadow_max_distance if sun and sun.shadow_enabled else -1.0
	var groups := {}
	var tot := [0, 0, 0, 0]
	for n in scene.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree() or (gi.layers & cam.cull_mask) == 0:
			continue
		var mesh: Mesh = null
		var count := 1
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			var mm := (gi as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		if count == 0:
			continue
		var aabb := gi.global_transform * gi.get_aabb()
		var d := eye.distance_to(aabb.get_center())
		var in_range := (gi.visibility_range_end <= 0.0 or d < gi.visibility_range_end + gi.visibility_range_end_margin) 				and d >= gi.visibility_range_begin - gi.visibility_range_begin_margin
		if not in_range:
			continue
		var surf := mesh.get_surface_count() if mesh else 1
		var in_view := _aabb_in_frustum(aabb, planes)
		var casts := gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and shadow_d > 0.0 				and d < shadow_d + aabb.size.length() * 0.5
		var key := _group_of(gi, scene)
		var e: Array = groups.get(key, [0, 0, 0, 0])
		if in_view and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			e[0] += surf
			e[1] += (_mesh_tris(mesh) * count) if mesh else 0
		if casts:
			e[2] += surf
			e[3] += (_mesh_tris(mesh) * count) if mesh else 0
		groups[key] = e
	var keys := groups.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return groups[a][0] + groups[a][2] > groups[b][0] + groups[b][2])
	for k in keys:
		for i in 4:
			tot[i] += groups[k][i]
	print("PERF_DRAWS estimate (now, camera %s): scene %d draws %dk tris, shadow casters %d draws %dk tris (shadow distance %.0f m)" % [
			eye.snapped(Vector3.ONE), tot[0], tot[1] / 1000, tot[2], tot[3] / 1000, shadow_d])
	for k in keys.slice(0, 22):
		var e: Array = groups[k]
		if e[0] + e[2] == 0:
			continue
		print("PERF_DRAW %-26s scene=%4d tris=%6dk  shadow=%4d tris=%5dk" % [k, e[0], e[1] / 1000, e[2], e[3] / 1000])


var _tri_cache := {}


func _mesh_tris(mesh: Mesh) -> int:
	if _tri_cache.has(mesh):
		return _tri_cache[mesh]
	var n := 0
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in am.get_surface_count():
			var arrays := am.surface_get_arrays(s)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			n += (idx as PackedInt32Array).size() / 3 if idx != null and (idx as PackedInt32Array).size() > 0 					else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	elif mesh:
		n = mesh.get_faces().size() / 3
	_tri_cache[mesh] = n
	return n


static func _aabb_in_frustum(b: AABB, planes: Array[Plane]) -> bool:
	for pl in planes:
		# The AABB corner furthest along the plane's normal (outside = positive side).
		var p := b.position
		if pl.normal.x < 0.0:
			p.x += b.size.x
		if pl.normal.y < 0.0:
			p.y += b.size.y
		if pl.normal.z < 0.0:
			p.z += b.size.z
		if pl.is_point_over(p):
			return false
	return true


## A readable group for an instance: the town's chunk material, trees,
## lights, signs, the traffic (near model / far body / shadow proxy), the
## people, the player's car.
static func _group_of(gi: GeometryInstance3D, scene: Node) -> String:
	var path := String(scene.get_path_to(gi))
	var parts := path.split("/")
	var top := parts[0] if parts.size() > 0 else "?"
	if top.begins_with("CityBuilder") and parts.size() > 1:
		var sub := parts[1]
		if sub == "Chunks":
			return "chunk:" + String(gi.name)
		if sub.begins_with("TrafficLight") or sub == "TrafficLights":
			return "city:traffic_lights"
		return "city:" + RegEx.create_from_string("[0-9_@-]+$").sub(sub, "")
	if top == "TrafficSystem":
		if gi.name == &"FarBody":
			return "traffic:far_body"
		if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			return "traffic:shadow_proxy"
		if String(gi.name).begins_with("Lamp"):
			return "traffic:lamps"
		if gi.get_parent() and String(gi.get_parent().name).begins_with("Spin"):
			return "traffic:wheels"
		return "traffic:near_model"
	if top == "Pedestrians":
		return "people:" + ("standing" if String(gi.name).begins_with("Standing") else "crowd")
	if top == "Car":
		return "player_car"
	return RegEx.create_from_string("[0-9_@-]+$").sub(top, "")

