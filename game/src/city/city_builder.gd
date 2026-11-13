class_name CityBuilder
extends Node3D
## Builds the town from its RoadNetwork at load time: carriageways and
## junctions, road paint, kerbs, ariqs and sidewalks, the yards, every
## building (BlockBuilder), street trees, street lamps, traffic signals and
## priority signs, the river, the far town on the horizon, and the collision.
##
## Draw calls are the budget on a phone (see docs/09-texnik-reja.md), so the
## geometry is merged into one mesh per material per CHUNK x CHUNK square:
## a chunk costs about ten draws (asphalt, paint, kerb, sidewalk, water,
## yards, buildings, lamp posts, trees) and is culled as a whole.

const CHUNK := 160.0
const KERB_H := 0.15
const KERB_TOP := 0.3 # width of the kerb stone's top
const GROUND_Y := -0.04
const PAINT_Y := 0.006
const LAMP_SPACING := 34.0
const LAMP_H := 8.6
const LAMP_REACH := 1.9
const WATER_Y := -1.1
const ARIQ_WATER_Y := -0.025
const WALK_COL := Color(0.8, 0.77, 0.73)
const WATER_COL := Color(0.07, 0.12, 0.12)
const RIVER_BED := -1.8
## Physics layers (as the avtodrom's: 1 = ground the wheels ride on,
## 4 = obstacles).
const LAYER_GROUND := 1
const LAYER_OBSTACLE := 4
## The built town is cached on disk (CityCache). Bump this whenever the
## chunk geometry, the collision or the data in SIDE_KEYS could come out
## different (this file, BlockBuilder, RuralBuilder, RoadNetwork's geometry,
## MeshUtil, ProcGeo, the street props, the RNG order before _build_signals):
## an exported game invalidates its cache only by this and its version.
const CACHE_VERSION := 3 # 2: tree trunks and street props collide; 3: terrain/tree shaders, one-draw traffic lights
## What the build hands on besides the meshes (saved with them).
const SIDE_KEYS := ["lamp_heads", "radars", "people", "washed", "parked", "rural_signs", "walk_loops", "crossings",
		"trees", "props", "chunk_count", "rng_state"]
## Trunk collision (a square post this many metres each side of the foot,
## TRUNK_H high): the kinds' trunk at its foot (TreeKit.plant's girth).
const TRUNK_R := {"chinor": 0.36, "tut": 0.2, "terak": 0.18, "archa": 0.15, "meva": 0.1}
const TRUNK_H := 2.4

var net: RoadNetwork
var signals: SignalController
var quality := 1
var lite := false
## Street lamp heads for the night look: [Vector3 head, Vector2 arm direction].
var lamp_heads: Array = []
## Out of town (RuralBuilder): fixed speed cameras, people standing about.
var radars: Array = []
var people: Array = []
## Tree feet (Vector3) whose trunks are whitewashed.
var washed := {}
## Parked cars: {p: Vector2, dir: Vector2}.
var parked: Array = []
## Street props (benches, bins, planters): [name, Vector2 foot, yaw].
var props: Array = []
var _rural_signs: Array = []
## Where people walk: the middle of each block's sidewalk (closed loops),
## and the crosswalks between them {a, b (ends on the sidewalks), node, edge}.
var walk_loops: Array[PackedVector2Array] = []
var crossings: Array = []
var _rng := RandomNumberGenerator.new()
var _mat := {}
var _sts := {} # Vector2i -> {material key: SurfaceTool}
var _faces := {} # Vector2i -> PackedVector3Array (collision triangles)
var _trees := {}
var _stats := {}
var _lap_sum := 0
var _chunk_count := 0
## Load / save the built town (CityCache); off with --no-city-cache.
var use_cache := true
## "hit", "miss <reason>" (built and saved), "off" - for the log.
var cache_status := ""


func build(p_net: RoadNetwork, p_quality: int, p_lite: bool) -> void:
	net = p_net
	quality = p_quality
	lite = p_lite
	name = "CityBuilder"
	_rng.seed = 20261112
	for k in TreeKit.KINDS:
		_trees[k] = []
	var t0 := Time.get_ticks_msec()
	var times: Array[String] = [] # (an Array: the lambda appends to the same one)
	var lap := func(what: String) -> void:
		times.append("%s %d" % [what, Time.get_ticks_msec() - t0 - _lap_sum])
		_lap_sum = Time.get_ticks_msec() - t0
	_make_materials()
	_build_ground()
	lap.call("ground")
	var cached := use_cache and CityCache.enabled() and net.source_path != ""
	var slot := CityCache.slot(net.source_path, quality, lite)
	var key := CityCache.key_for(net.source_path, quality, lite) if cached else ""
	var cache: CityCache = CityCache.fetch(slot, key) if cached else null
	var meshes: Array = [] # [Vector2i chunk, material key, Mesh] in build order
	if cache:
		cache_status = "hit"
		meshes = _from_cache(cache)
		cache = null
		lap.call("cache load")
	else:
		cache_status = ("miss " + CityCache.last_reason) if cached else "off"
		_build_roads()
		_build_markings()
		lap.call("roads")
		_build_blocks()
		lap.call("blocks")
		var rural := RuralBuilder.new(self)
		rural.build()
		radars = rural.radars
		people = rural.people
		_rural_signs = rural.signs
		lap.call("rural")
		_city_cameras()
		_build_far_town()
		_trunk_collision()
		meshes = _commit_meshes()
		lap.call("meshes")
		if cached:
			var err := CityCache.store(slot, _to_cache(key, meshes))
			if err != OK:
				push_warning("city cache: not saved (error %d)" % err)
			lap.call("cache save")
	_commit(meshes)
	lap.call("commit")
	_build_signals()
	_build_signs()
	lap.call("signals+signs")
	var tree_range := 260.0 if quality >= 2 else (190.0 if quality >= 1 else 140.0)
	var tree_root := Node3D.new()
	tree_root.name = "Trees"
	add_child(tree_root)
	# Trees in cells of two chunks a side: fewer, larger MultiMeshes (draws).
	TreeKit.plant(tree_root, _trees, quality, func(p: Vector2) -> Vector2i:
		return Vector2i(floori(p.x / (CHUNK * 2.0)), floori(p.y / (CHUNK * 2.0))), tree_range, 99, washed)
	lap.call("trees")
	_build_parked()
	lap.call("parked")
	print("CITY built %s in %d ms: %d blocks, %d chunks, cache %s (ms: %s)" % [net.name, Time.get_ticks_msec() - t0,
			net.blocks.size(), _chunk_count, cache_status, ", ".join(PackedStringArray(times))])


static func chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))


func _st(p: Vector2, key: String) -> SurfaceTool:
	var ck := chunk_of(p)
	if not _sts.has(ck):
		_sts[ck] = {}
	var d: Dictionary = _sts[ck]
	if not d.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		d[key] = st
	return d[key]


func _collide(p: Vector2, tris: PackedVector3Array) -> void:
	var ck := chunk_of(p)
	# Packed arrays are values: append to the copy, store it back.
	var faces: PackedVector3Array = _faces.get(ck, PackedVector3Array())
	faces.append_array(tris)
	_faces[ck] = faces


# ------------------------------------------------------------------ materials
## The town's flat surfaces share terrain.gdshader (a mode per material: one
## shader to build on a phone's first start instead of four); "--gfx=old"
## brings back the four old shaders.
func _terrain(old_shader: String, mode: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if EnvironmentSetup.gfx_old():
		m.shader = load("res://assets/shaders/%s.gdshader" % old_shader)
	else:
		m.shader = load("res://assets/shaders/terrain.gdshader")
		m.set_shader_parameter("mode", mode)
	return m


func _ground_material(dir: String, tint: Color, normal_strength: float, macro: float) -> ShaderMaterial:
	var m := _terrain("ground", 0)
	m.set_shader_parameter("albedo_tex", load("res://assets/textures/%s/albedo.jpg" % dir))
	m.set_shader_parameter("normal_tex", load("res://assets/textures/%s/normal.jpg" % dir))
	m.set_shader_parameter("arm_tex", load("res://assets/textures/%s/arm.jpg" % dir))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("normal_strength", normal_strength)
	m.set_shader_parameter("macro_strength", macro)
	return m


func _grass_material(lush: Color, dry: Color, detail: float) -> ShaderMaterial:
	var m := _terrain("grass", 1)
	m.set_shader_parameter("albedo_tex", load("res://assets/textures/grass/albedo.jpg"))
	m.set_shader_parameter("normal_tex", load("res://assets/textures/grass/normal.jpg"))
	m.set_shader_parameter("lush", lush)
	m.set_shader_parameter("dry", dry)
	m.set_shader_parameter("detail", detail)
	return m


func _make_materials() -> void:
	_mat["asphalt"] = _ground_material("asphalt", Color(0.66, 0.67, 0.7), 0.8, 0.34)
	(_mat["asphalt"] as ShaderMaterial).set_shader_parameter("wear_patches", 1.0)
	# Kerb stones and sidewalk slabs (WALK_COL darkens these to the slabs).
	_mat["pave"] = _ground_material("concrete", Color(1.22, 1.21, 1.18), 0.55, 0.16)
	_mat["stone"] = _ground_material("concrete", Color(0.8, 0.76, 0.7), 0.7, 0.3)
	_mat["yard"] = _grass_material(Color(0.42, 0.42, 0.26), Color(0.56, 0.5, 0.36), 0.55)
	_mat["grass"] = _grass_material(Color(0.29, 0.44, 0.17), Color(0.47, 0.5, 0.26), 0.5)
	_mat["field"] = _grass_material(Color(0.4, 0.44, 0.24), Color(0.58, 0.54, 0.34), 0.45)
	var paint := _terrain("marking", 3)
	paint.set_shader_parameter("albedo_tex" if not EnvironmentSetup.gfx_old() else "wear_tex",
			load("res://assets/textures/asphalt/albedo.jpg"))
	paint.set_shader_parameter("wear", 0.3)
	_mat["paint"] = paint
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.1, 0.17, 0.16)
	water.roughness = 0.06
	water.metallic_specular = 0.9
	if not EnvironmentSetup.gfx_old():
		# The same flags as "metal" below (its colour times the white vertex
		# colour): the same generated shader, one less to build on a phone.
		water.vertex_color_use_as_albedo = true
	_mat["water"] = water
	var facade := ShaderMaterial.new()
	facade.shader = load("res://assets/shaders/city_facade.gdshader")
	facade.set_shader_parameter("night_lights", 1.0 if EnvironmentSetup.weather() == "night" else 0.0)
	facade.set_shader_parameter("v2", 0.0 if EnvironmentSetup.gfx_old() else 1.0)
	_mat["facade"] = facade
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.46, 0.48, 0.5)
	metal.roughness = 0.45
	metal.metallic = 0.55
	metal.vertex_color_use_as_albedo = true
	_mat["metal"] = metal
	var crop := _terrain("crop", 2)
	crop.set_shader_parameter("albedo_tex" if not EnvironmentSetup.gfx_old() else "noise_tex",
			load("res://assets/textures/grass/albedo.jpg"))
	_mat["crop"] = crop
	# Street furniture (assets/props, made by pipeline/props): one palette.
	var props := StandardMaterial3D.new()
	props.albedo_texture = load("res://assets/props/props_palette.png")
	props.roughness = 0.7
	_mat["props"] = props


# ------------------------------------------------------------------ ground
func _build_ground() -> void:
	var area := net.bounds.grow(900.0)
	var x0: float = float(net.river.get("x0", INF))
	var x1: float = float(net.river.get("x1", INF))
	var parts: Array[Rect2] = []
	if x0 < area.end.x:
		parts.append(Rect2(area.position, Vector2(x0 - area.position.x, area.size.y)))
		parts.append(Rect2(Vector2(x1, area.position.y), Vector2(area.end.x - x1, area.size.y)))
	else:
		parts.append(area)
	# One big ground mesh outside the chunks (always in view anyway).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in parts:
		_rect_poly(st, r, GROUND_Y)
	_add_mesh(st, "Ground", _mat["field"], false, 0.0)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = LAYER_GROUND
	body.collision_mask = 0
	add_child(body)
	for r in parts:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(r.size.x, 2.0, r.size.y)
		cs.shape = box
		cs.position = Vector3(r.get_center().x, -1.0, r.get_center().y)
		body.add_child(cs)
	if x0 < area.end.x:
		# The river: water, stone embankments, a bed to land on.
		var ws := SurfaceTool.new()
		ws.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rect_poly(ws, Rect2(Vector2(x0, area.position.y), Vector2(x1 - x0, area.size.y)), WATER_Y)
		_add_mesh(ws, "River", _mat["water"], false, 0.0)
		var es := SurfaceTool.new()
		es.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [[x0, 1.0], [x1, -1.0]]:
			var x: float = side[0]
			var n := Vector3(float(side[1]), 0, 0)
			var za := area.position.y
			var zb := area.end.y
			MeshUtil.tri(es, Vector3(x, GROUND_Y, za), Vector3(x, GROUND_Y, zb), Vector3(x, RIVER_BED, zb), n, 2.0)
			MeshUtil.tri(es, Vector3(x, GROUND_Y, za), Vector3(x, RIVER_BED, zb), Vector3(x, RIVER_BED, za), n, 2.0)
		_add_mesh(es, "Embankment", _mat["stone"], false, 0.0)
		var cs := CollisionShape3D.new()
		var bed := BoxShape3D.new()
		bed.size = Vector3(x1 - x0, 1.0, area.size.y)
		cs.shape = bed
		cs.position = Vector3((x0 + x1) * 0.5, RIVER_BED - 0.5, area.get_center().y)
		body.add_child(cs)


func _rect_poly(st: SurfaceTool, r: Rect2, y: float) -> void:
	var a := Vector3(r.position.x, y, r.position.y)
	var b := Vector3(r.end.x, y, r.position.y)
	var c := Vector3(r.end.x, y, r.end.y)
	var d := Vector3(r.position.x, y, r.end.y)
	MeshUtil.tri(st, a, b, c, Vector3.UP, 4.0)
	MeshUtil.tri(st, a, c, d, Vector3.UP, 4.0)


func _add_mesh(st: SurfaceTool, node_name: String, mat: Material, shadows: bool, range_end: float) -> MeshInstance3D:
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
		mi.visibility_range_end_margin = 20.0
	add_child(mi)
	return mi


# ------------------------------------------------------------------ roads
func _build_roads() -> void:
	for e in net.edges:
		var d: Vector2 = e["dir"]
		var n := Vector2(-d.y, d.x)
		var h: float = e["half"]
		var a: Vector2 = e["pa"] + d * float(e["s_a"])
		var b: Vector2 = e["pb"] - d * float(e["s_b"])
		if a.distance_to(b) < 0.05 or (b - a).dot(d) <= 0.0:
			continue
		var poly := PackedVector2Array([a - n * h, b - n * h, b + n * h, a + n * h])
		# Long roads in pieces, so each lies in its own chunk.
		var L := a.distance_to(b)
		var pieces := maxi(1, int(ceil(L / (CHUNK * 0.5))))
		for k in pieces:
			var p0 := a.lerp(b, float(k) / pieces)
			var p1 := a.lerp(b, float(k + 1) / pieces)
			var q := PackedVector2Array([p0 - n * h, p1 - n * h, p1 + n * h, p0 + n * h])
			MeshUtil.add_polygon(_st((p0 + p1) * 0.5, "asphalt"), q, 0.0, 4.0)
			var sh: float = e["spec"].get("shoulder", 0.0)
			if sh > 0.0:
				# Out of town: gravel shoulders a touch below the asphalt's edge.
				var col := Color(0.66, 0.6, 0.52) if e["type"] == "trassa" else Color(0.6, 0.52, 0.42)
				for sgn: float in [1.0, -1.0]:
					var o0 := n * h * sgn
					var o1 := n * (h + sh) * sgn
					var sq := PackedVector2Array([p0 + o0, p1 + o0, p1 + o1, p0 + o1])
					MeshUtil.add_polygon(_st((p0 + p1) * 0.5, "pave"), sq, -0.012, 2.0, col)
		poly.clear()
	for nd in net.nodes:
		var poly: PackedVector2Array = nd["poly"]
		if poly.size() >= 3 and absf(MeshUtil.signed_area(poly)) > 0.5:
			MeshUtil.add_polygon(_st(nd["p"], "asphalt"), poly, 0.0, 4.0)


# ------------------------------------------------------------------ paint
func _line(p: Vector2, pts: PackedVector2Array, w: float) -> void:
	MeshUtil.add_ribbon(_st(p, "paint"), pts, w, PAINT_Y, false)


func _dashed(p: Vector2, pts: PackedVector2Array, w: float, on: float, off: float) -> void:
	MeshUtil.add_dashed(_st(p, "paint"), pts, w, PAINT_Y, on, off)


func _real_junction(node_id: int) -> bool:
	return (net.nodes[node_id]["out"] as Array).size() >= 3


## Out of town, at a junction: no crosswalk, the stop line only for the
## minor road (give way).
func _rural_junction(node_id: int) -> bool:
	for o in net.nodes[node_id]["out"]:
		if net.is_rural_edge(int(o["edge"])):
			return true
	return false


func _build_markings() -> void:
	for e in net.edges:
		var spec: Dictionary = e["spec"]
		var d: Vector2 = e["dir"]
		var n := Vector2(-d.y, d.x)
		var h: float = e["half"]
		var a: Vector2 = e["pa"] + d * float(e["s_a"])
		var b: Vector2 = e["pb"] - d * float(e["s_b"])
		var L := a.distance_to(b)
		if L < 2.0 or e["type"] == "lane":
			continue
		var mid := (a + b) * 0.5
		var lw: float = spec["lane_w"]
		var xa := 0.0 # where the lines start / end (clear of the crosswalks)
		var xb := L
		var rural: bool = spec.get("rural", false)
		for end in [0, 1]:
			var nid: int = e["a"] if end == 0 else e["b"]
			if not _real_junction(nid):
				continue
			var base := a if end == 0 else b
			var into := d if end == 0 else -d # from the junction along the road
			var side := -1.0 if end == 0 else 1.0 # arriving lanes: cw side at a, ccw side at b
			if rural and bool(net.nodes[nid]["signal"]):
				# The country road into a town's lights: a stop line, no zebra.
				var sl := base + into * 5.6
				_line(sl, PackedVector2Array([sl + n * side * 0.1, sl + n * side * (h - 0.15)]), 0.4)
				if end == 0:
					xa = 6.0
				else:
					xb = L - 6.0
				continue
			if rural:
				# Out of town: no crosswalk; the minor road gives way at a
				# dashed line (1.13).
				if not net.has_priority(nid, int(e["id"])):
					var g0 := base + into * 1.2
					_dashed(g0, PackedVector2Array([g0 + n * side * 0.1, g0 + n * side * (h - 0.1)]), 0.4, 0.6, 0.4)
				if end == 0:
					xa = 1.5
				else:
					xb = L - 1.5
				continue
			# Zebra: bars along the road, 0.5 m wide, 0.5 m apart, 4 m long.
			var reach := h + KERB_TOP + float(spec["ariq"]) + 1.0
			var cm := base + into * 2.6
			crossings.append({"a": cm - n * reach, "b": cm + n * reach, "node": nid, "edge": int(e["id"])})
			var w0 := -h + 0.5
			while w0 < h - 0.4:
				var c0 := base + into * 0.6 + n * (w0 + 0.25)
				var bar := PackedVector2Array([c0, c0 + into * 4.0])
				_line(c0, bar, 0.5)
				w0 += 1.0
			# Stop line across the lanes arriving at this junction.
			var s0 := base + into * 5.6
			_line(s0, PackedVector2Array([s0 + n * side * 0.1, s0 + n * side * (h - 0.15)]), 0.4)
			if end == 0:
				xa = 6.0
			else:
				xb = L - 6.0
		if xb - xa < 3.0:
			continue
		var p0 := a + d * xa
		var p1 := a + d * xb
		# Out of town the dashes are longer apart (3 m on, 9 m off).
		var gap := 9.0 if rural else 6.0
		match str(spec["center"]):
			"double":
				_line(mid, PackedVector2Array([p0 + n * 0.12, p1 + n * 0.12]), 0.12)
				_line(mid, PackedVector2Array([p0 - n * 0.12, p1 - n * 0.12]), 0.12)
			"dashed":
				_dashed(mid, PackedVector2Array([p0, p1]), 0.12, 3.0, gap)
		var lanes := int(spec["lanes"])
		for k in range(1, lanes):
			for sgn in [1.0, -1.0]:
				_dashed(mid, PackedVector2Array([p0 + n * sgn * k * lw, p1 + n * sgn * k * lw]), 0.12, 3.0, gap)
		if lanes >= 2 or rural:
			# Edge lines: by the kerb on the avenues, at the asphalt's edge
			# out of town.
			var eo := h - (0.25 if rural else 0.3)
			for sgn in [1.0, -1.0]:
				_line(mid, PackedVector2Array([p0 + n * sgn * eo, p1 + n * sgn * eo]), 0.15 if rural else 0.12)
	# The lines carried round the bends (nodes joining two roads).
	for nd in net.nodes:
		var outs: Array = nd["out"]
		if outs.size() != 2:
			continue
		var ea: Dictionary = net.edges[outs[0]["edge"]]
		var eb: Dictionary = net.edges[outs[1]["edge"]]
		if ea["type"] != eb["type"]:
			continue
		var spec: Dictionary = ea["spec"]
		var rural: bool = spec.get("rural", false)
		var pa := RoadNetwork.along(nd, outs[0], float(outs[0]["setback"]), 0.0)
		var pb := RoadNetwork.along(nd, outs[1], float(outs[1]["setback"]), 0.0)
		var c: Vector2 = nd["p"]
		var pts := PackedVector2Array()
		for k in 9:
			var t := k / 8.0
			pts.append(pa.lerp(c, t).lerp(c.lerp(pb, t), t))
		var gap := 9.0 if rural else 6.0
		match str(spec["center"]):
			"double":
				for sgn in [1.0, -1.0]:
					_line(c, MeshUtil.offset_polyline(pts, sgn * 0.12, false), 0.12)
			"dashed":
				_dashed(c, pts, 0.12, 3.0, gap)
		var lanes := int(spec["lanes"])
		var lw: float = spec["lane_w"]
		var h: float = ea["half"]
		for k in range(1, lanes):
			for sgn in [1.0, -1.0]:
				_dashed(c, MeshUtil.offset_polyline(pts, sgn * k * lw, false), 0.12, 3.0, gap)
		if lanes >= 2 or rural:
			var eo := h - (0.25 if rural else 0.3)
			for sgn in [1.0, -1.0]:
				_line(c, MeshUtil.offset_polyline(pts, sgn * eo, false), 0.15 if rural else 0.12)
		if rural:
			# The shoulders round the bend, under the asphalt's corner.
			var sh: float = spec.get("shoulder", 0.0)
			var col := Color(0.66, 0.6, 0.52) if ea["type"] == "trassa" else Color(0.6, 0.52, 0.42)
			for sgn in [1.0, -1.0]:
				var inner := MeshUtil.offset_polyline(pts, sgn * (h - 0.2), false)
				var outer := MeshUtil.offset_polyline(pts, sgn * (h + sh), false)
				for k in range(1, pts.size()):
					var q := PackedVector2Array([inner[k - 1], inner[k], outer[k], outer[k - 1]])
					MeshUtil.add_polygon(_st(c, "pave"), q, -0.014, 2.0, col)


# ------------------------------------------------------------------ blocks
## Each vertex of a loop moved by its own distance to the loop's ccw side
## (the block's inside), mitred, the mitre limited at sharp corners.
static func offset_loop(poly: PackedVector2Array, dist: PackedFloat32Array) -> PackedVector2Array:
	var n := poly.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var prev := poly[(i - 1 + n) % n]
		var next := poly[(i + 1) % n]
		var d0 := (poly[i] - prev).normalized()
		var d1 := (next - poly[i]).normalized()
		var n0 := Vector2(-d0.y, d0.x)
		var n1 := Vector2(-d1.y, d1.x)
		var m := n0 + n1
		if m.length_squared() < 1e-6:
			m = n1
		m = m.normalized()
		out[i] = poly[i] + m * dist[i] / maxf(m.dot(n1), 0.4)
	return out


func _band(st: SurfaceTool, a: PackedVector2Array, b: PackedVector2Array, y: float, i: int, j: int,
		col := Color.WHITE) -> void:
	MeshUtil.tri(st, Vector3(a[i].x, y, a[i].y), Vector3(a[j].x, y, a[j].y), Vector3(b[j].x, y, b[j].y), Vector3.UP, 2.0,
			col)
	MeshUtil.tri(st, Vector3(a[i].x, y, a[i].y), Vector3(b[j].x, y, b[j].y), Vector3(b[i].x, y, b[i].y), Vector3.UP, 2.0,
			col)


## A vertical face between two loop points from y0 to y1, facing `nrm`.
## UVs run along the face and up it (a top-down mapping would smear the
## texture into streaks on a vertical face).
func _face(st: SurfaceTool, p: Vector2, q: Vector2, y0: float, y1: float, nrm: Vector2, col := Color.WHITE) -> void:
	var n3 := Vector3(nrm.x, 0, nrm.y)
	var along := Vector2(-nrm.y, nrm.x)
	var u0 := p.dot(along)
	var u1 := q.dot(along)
	MeshUtil.tri_uv(st, Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y),
			Vector2(u0, y0), Vector2(u1, y0), Vector2(u1, y1), n3, col)
	MeshUtil.tri_uv(st, Vector3(p.x, y0, p.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y),
			Vector2(u0, y0), Vector2(u1, y1), Vector2(u0, y1), n3, col)


func _landmark_in(poly: PackedVector2Array) -> String:
	for lm in net.landmarks:
		var p := Vector2(float(lm["p"][0]), float(lm["p"][1]))
		if Geometry2D.is_point_in_polygon(p, poly):
			return str(lm["kind"])
	return ""


func _build_blocks() -> void:
	var river_x: float = float(net.river.get("x0", INF))
	for blk in net.blocks:
		var P: PackedVector2Array = blk["poly"]
		var nv := P.size()
		if nv < 3:
			continue
		var outer: bool = blk["outer"]
		var sw: PackedFloat32Array = blk["sidewalk"]
		var ar: PackedFloat32Array = blk["ariq"]
		var tags: PackedInt32Array = blk["edge"]
		var rur: PackedByteArray = blk.get("rural", PackedByteArray())
		var d1 := PackedFloat32Array()
		var d2 := PackedFloat32Array()
		var d3 := PackedFloat32Array()
		for i in nv:
			d1.append(KERB_TOP)
			d2.append(KERB_TOP + ar[i])
			d3.append(maxf(sw[i], KERB_TOP + ar[i] + 0.9))
		var o1 := offset_loop(P, d1)
		var o2 := offset_loop(P, d2)
		var o3 := offset_loop(P, d3)
		if not outer:
			var dm := PackedFloat32Array()
			for i in nv:
				dm.append((d2[i] + d3[i]) * 0.5)
			walk_loops.append(offset_loop(P, dm))
		var landmark := "" if outer else _landmark_in(P)
		for i in nv:
			var j := (i + 1) % nv
			var p := P[i]
			var q := P[j]
			if p.distance_to(q) < 0.01:
				continue
			if rur.size() == nv and rur[i] == 1:
				continue # out of town: the shoulder is the road's (no kerb, no sidewalk)
			var seg := (q - p).normalized()
			var inward := Vector2(-seg.y, seg.x)
			var at := (p + q) * 0.5
			# Kerb, sidewalk: one material, told apart by the vertex colour.
			var kerb := _st(at, "pave")
			_face(kerb, p, q, 0.0, KERB_H, -inward)
			_band(kerb, P, o1, KERB_H, i, j)
			if ar[i] + ar[j] > 0.01:
				# The water lies just above the big ground plane (GROUND_Y), which
				# runs under the whole town and would hide anything lower.
				var wst := _st(at, "metal")
				_band(wst, o1, o2, ARIQ_WATER_Y, i, j, WATER_COL)
				_face(kerb, o1[i], o1[j], ARIQ_WATER_Y, KERB_H, inward)
				_face(kerb, o2[i], o2[j], ARIQ_WATER_Y, KERB_H, -inward)
			_band(kerb, o2, o3, KERB_H, i, j, WALK_COL)
			if outer:
				# The sidewalk's outer edge drops to the land outside.
				_face(kerb, o3[i], o3[j], GROUND_Y, KERB_H, inward)
			# Collision: the raised sidewalk and the kerb face the wheels climb.
			var tris := PackedVector3Array()
			for t in [[P[i], P[j], o3[j]], [P[i], o3[j], o3[i]]]:
				for v: Vector2 in t:
					tris.append(Vector3(v.x, KERB_H, v.y))
			tris.append_array([Vector3(p.x, 0, p.y), Vector3(q.x, 0, q.y), Vector3(q.x, KERB_H, q.y),
					Vector3(p.x, 0, p.y), Vector3(q.x, KERB_H, q.y), Vector3(p.x, KERB_H, p.y)])
			_collide(at, tris)
			# Street trees and lamps along a road's frontage.
			if tags[i] >= 0 and tags[i] == tags[j]:
				var e: Dictionary = net.edges[tags[i]]
				var by_river := outer and at.x > river_x - 60.0
				_street_trees(e, p, q, inward, (ar[i] + ar[j]) * 0.5, by_river)
				_street_lamps(e, p, q, inward)
				if not outer:
					_furnish(p, q, inward, minf(d2[i], d2[j]), minf(d3[i], d3[j]))
		# The lot behind the building line.
		var kinds: Array = []
		for i in nv:
			var j := (i + 1) % nv
			var kind := ""
			if tags[i] >= 0 and tags[i] == tags[j]:
				kind = str(net.edges[tags[i]]["spec"]["frontage"])
			if rur.size() == nv and rur[i] == 1:
				kind = "none"
			var mid := (o3[i] + o3[j]) * 0.5
			if outer and mid.x > river_x - 70.0:
				kind = "none"
			kinds.append(kind)
		var fill_st := _st(BlockBuilder._centroid(P), "facade")
		var bb := BlockBuilder.new(fill_st, _rng)
		bb.st_for = func(pt: Vector2) -> SurfaceTool: return _st(pt, "facade")
		bb.base_y = GROUND_Y if outer else KERB_H
		bb.lite = lite
		if outer:
			_outer_embankment(o3, kinds)
		bb.fill(o3, kinds, outer, landmark)
		_collect(bb)
		if not outer:
			var ground := "grass" if landmark == "park" else ("pave" if landmark == "bazaar" else "yard")
			MeshUtil.add_polygon(_st(BlockBuilder._centroid(P), ground), o3, KERB_H, 4.0 if ground != "pave" else 2.0,
					WALK_COL if ground == "pave" else Color.WHITE)
			var o3l := PackedVector2Array()
			for v in o3:
				o3l.append(v - o3[0])
			var tri_idx := Geometry2D.triangulate_polygon(o3l)
			var tris := PackedVector3Array()
			for k in tri_idx:
				tris.append(Vector3(o3[k].x, KERB_H, o3[k].y))
			_collide(BlockBuilder._centroid(P), tris)


## Benches, litter bins and planters against the buildings on the wide
## sidewalks (the edge p -> q; the sidewalk from d_in to d_out inward of
## it), out of the walkers' way (they keep within ~1.15 m of the middle)
## and clear of the corners and the zebras. Merged into the chunk's mesh:
## one draw a chunk for all of them.
func _furnish(p: Vector2, q: Vector2, inward: Vector2, d_in: float, d_out: float) -> void:
	var half := (d_out - d_in) * 0.5
	var L := p.distance_to(q)
	if half < 1.3 or L < 24.0:
		return
	var along := (q - p) / L
	var yaw := atan2(-inward.x, -inward.y) # the front (+Z) to the road
	var s := 10.0 + _rng.randf() * 25.0
	while s < L - 10.0:
		var base := p + along * s
		var clear := true
		for cr in crossings:
			if base.distance_to(cr["a"]) < 9.0 or base.distance_to(cr["b"]) < 9.0:
				clear = false
				break
		if clear:
			var r := _rng.randf()
			if half >= 1.8 and r < 0.55:
				_prop("bench", base + inward * (d_out - 0.38), yaw)
				_prop("bin", base + along * 1.35 + inward * (d_out - 0.3), yaw)
			elif half >= 1.8 and r < 0.8:
				_prop("planter", base + inward * (d_out - 0.4), yaw)
			else:
				_prop("bin", base + inward * (d_out - 0.3), yaw)
		s += 45.0 + _rng.randf() * 35.0


var _prop_meshes := {}


## One street prop (its GLB, all surfaces) into the chunk's "props" mesh.
func _prop(name: String, at: Vector2, yaw: float) -> void:
	if not _prop_meshes.has(name):
		var mesh: Mesh = null
		var ps := load("res://assets/props/%s.glb" % name) as PackedScene
		if ps:
			var root := ps.instantiate()
			var mis := root.find_children("*", "MeshInstance3D", true, false)
			if not mis.is_empty():
				mesh = (mis[0] as MeshInstance3D).mesh
			root.free()
		_prop_meshes[name] = mesh
	var m: Mesh = _prop_meshes[name]
	if m == null:
		return
	var st := _st(at, "props")
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, KERB_H, at.y))
	for sfc in m.get_surface_count():
		st.append_from(m, sfc, xf)
	# Solid for the cars and the inspector: its bounding box, turned with it.
	var bb := m.get_aabb()
	var ax3 := xf.basis * Vector3.RIGHT
	var c3 := xf * bb.get_center()
	var c := Vector2(c3.x, c3.z)
	_collide(c, _box_tris(c, Vector2(ax3.x, ax3.z), bb.size.x * 0.5, bb.size.z * 0.5, KERB_H,
			KERB_H + maxf(bb.end.y, 0.3)))
	props.append([name, c, yaw])


## Trees by the kerb: plane trees on the avenues, mulberries and poplars
## along the ariqs of the streets.
func _street_trees(e: Dictionary, p: Vector2, q: Vector2, inward: Vector2, ariq: float, by_river: bool) -> void:
	var spacing: float = e["spec"]["trees"]
	if spacing <= 0.0:
		return
	if lite:
		spacing *= 1.8
	var L := p.distance_to(q)
	var d := (q - p) / maxf(L, 0.001)
	var off := KERB_TOP + ariq + 0.55
	var s := 7.0 + _rng.randf() * spacing * 0.5
	while s < L - 7.0:
		if _rng.randf() > 0.08:
			var at := p + d * s + inward * off
			var kind := "chinor"
			if e["type"] != "avenue":
				kind = "tut" if _rng.randf() < 0.7 else "terak"
			if by_river:
				kind = "terak" if _rng.randf() < 0.5 else "chinor"
			var foot := Vector3(at.x, KERB_H, at.y)
			(_trees[kind] as Array).append(foot)
			if _rng.randf() < 0.85:
				washed[foot] = true
		s += spacing * _rng.randf_range(0.85, 1.15)


## Street lamps by the kerb (both sides of an avenue, one side of a street),
## their arms over the road.
func _street_lamps(e: Dictionary, p: Vector2, q: Vector2, inward: Vector2) -> void:
	if e["type"] == "lane":
		return
	var d := (q - p).normalized()
	if e["type"] == "street" and d.dot(e["dir"]) < 0.0:
		return
	var L := p.distance_to(q)
	var s := 12.0
	while s < L - 8.0:
		var base := p + d * s + inward * 0.5
		var st := _st(base, "metal")
		var col := Color(0.5, 0.52, 0.55)
		var xf := Transform3D.IDENTITY
		ProcGeo.cylinder(st, xf, Vector3(base.x, KERB_H, base.y), 0.11, 0.07, LAMP_H, 6, col)
		var head := base - inward * LAMP_REACH
		# The arm: a thin slab from the pole to the head; the head a flat box.
		var arm_c := (base + head) * 0.5
		_slab(st, arm_c, -inward, LAMP_REACH * 0.5, 0.05, KERB_H + LAMP_H - 0.1, KERB_H + LAMP_H, col)
		_slab(st, head, -inward, 0.38, 0.17, KERB_H + LAMP_H - 0.14, KERB_H + LAMP_H + 0.05, Color(0.3, 0.31, 0.33))
		lamp_heads.append([Vector3(head.x, KERB_H + LAMP_H - 0.16, head.y), -inward])
		_collide(base, _box_tris(base, d, 0.12, 0.12, KERB_H, KERB_H + 3.0))
		s += LAMP_SPACING


func _slab(st: SurfaceTool, c: Vector2, axis: Vector2, half_a: float, half_b: float, y0: float, y1: float, col: Color) -> void:
	var fp := BlockBuilder.rect(c, axis, half_a, half_b)
	for i in 4:
		var p := fp[i]
		var q := fp[(i + 1) % 4]
		var dd := (q - p).normalized()
		var nn := Vector2(dd.y, -dd.x)
		if nn.dot((p + q) * 0.5 - c) < 0.0:
			nn = -nn
		var n3 := Vector3(nn.x, 0, nn.y)
		MeshUtil.tri(st, Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), n3, 1.0, col)
		MeshUtil.tri(st, Vector3(p.x, y0, p.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), n3, 1.0, col)
	for t in [[0, 1, 2], [0, 2, 3]]:
		MeshUtil.tri(st, Vector3(fp[t[0]].x, y1, fp[t[0]].y), Vector3(fp[t[1]].x, y1, fp[t[1]].y),
				Vector3(fp[t[2]].x, y1, fp[t[2]].y), Vector3.UP, 1.0, col)
		MeshUtil.tri(st, Vector3(fp[t[0]].x, y0, fp[t[0]].y), Vector3(fp[t[1]].x, y0, fp[t[1]].y),
				Vector3(fp[t[2]].x, y0, fp[t[2]].y), Vector3.DOWN, 1.0, col)


## The river side of the outer land: a promenade parapet instead of houses.
func _outer_embankment(lot: PackedVector2Array, kinds: Array) -> void:
	var x0: float = float(net.river.get("x0", INF))
	if x0 == INF:
		return
	var stn := Color(0.78, 0.74, 0.68)
	for i in lot.size():
		if kinds[i] != "none":
			continue
		var a := lot[i]
		var b := lot[(i + 1) % lot.size()]
		if a.x < x0 - 60.0:
			continue
		# A parapet on the river's edge, level with this stretch.
		var pa := Vector2(x0 - 0.4, a.y)
		var pb := Vector2(x0 - 0.4, b.y)
		if pa.distance_to(pb) < 0.1:
			continue
		var st := _st((pa + pb) * 0.5, "facade")
		var bb := BlockBuilder.new(st, _rng)
		bb.st_for = func(pt: Vector2) -> SurfaceTool: return _st(pt, "facade")
		bb.base_y = GROUND_Y
		bb.wall_piece(pa, pb, Vector2(1, 0), stn, 1.0)
		_collect(bb)
		# A paved promenade from the sidewalk to the parapet.
		var quad := PackedVector2Array([a, b, Vector2(x0, b.y), Vector2(x0, a.y)])
		MeshUtil.add_polygon(_st((a + b) * 0.5, "pave"), quad, GROUND_Y + 0.02, 2.0, WALK_COL)


func _collect(bb: BlockBuilder) -> void:
	for s in bb.solids:
		var fp: PackedVector2Array = s[0]
		var top: float = s[1]
		var tris := PackedVector3Array()
		for i in fp.size():
			var p := fp[i]
			var q := fp[(i + 1) % fp.size()]
			tris.append_array([Vector3(p.x, bb.base_y, p.y), Vector3(q.x, bb.base_y, q.y), Vector3(q.x, top, q.y),
					Vector3(p.x, bb.base_y, p.y), Vector3(q.x, top, q.y), Vector3(p.x, top, p.y)])
		_collide(fp[0], tris)
	for w in bb.walls:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var top: float = w[2]
		var d := (b - a).normalized()
		_collide(a, _box_tris((a + b) * 0.5, d, a.distance_to(b) * 0.5, 0.15, bb.base_y, top))
	for k in bb.trees:
		(_trees[k] as Array).append_array(bb.trees[k])


## Every tree's trunk into the chunk collision (cars stop at it, the
## inspector walks round it), the crowns stay soft.
func _trunk_collision() -> void:
	for kind in _trees:
		var r: float = TRUNK_R.get(kind, 0.15)
		for v: Vector3 in _trees[kind]:
			var p := Vector2(v.x, v.z)
			_collide(p, _box_tris(p, Vector2.RIGHT, r, r, v.y, v.y + TRUNK_H))


func _box_tris(c: Vector2, axis: Vector2, half_a: float, half_b: float, y0: float, y1: float) -> PackedVector3Array:
	var fp := BlockBuilder.rect(c, axis, half_a, half_b)
	var tris := PackedVector3Array()
	for i in 4:
		var p := fp[i]
		var q := fp[(i + 1) % 4]
		tris.append_array([Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y),
				Vector3(p.x, y0, p.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y)])
	return tris


# ------------------------------------------------------------------ far town
## Panel blocks and poplar rows on the horizon round the old town (beyond
## the outer ring of houses, softened by the fog).
func _build_far_town() -> void:
	var town: Rect2 = net.zones.get("navkent", net.bounds)
	var inner := town.grow(110.0)
	var outer := town.grow(420.0)
	var river_x0: float = float(net.river.get("x0", INF))
	var river_x1: float = float(net.river.get("x1", INF))
	var count := 70 if lite else 140
	var placed: Array[Rect2] = []
	var tries := 0
	while placed.size() < count and tries < count * 12:
		tries += 1
		var p := Vector2(_rng.randf_range(outer.position.x, outer.end.x), _rng.randf_range(outer.position.y, outer.end.y))
		if inner.has_point(p) or (p.x > river_x0 - 30.0 and p.x < river_x1 + 30.0):
			continue
		if not net.region.is_empty() and p.x < town.position.x and absf(p.y) < 150.0:
			continue # the country road leaves the town due west here
		var horiz := _rng.randf() < 0.5
		var size := Vector2(_rng.randf_range(36.0, 70.0), _rng.randf_range(12.0, 14.0))
		if not horiz:
			size = Vector2(size.y, size.x)
		var r := Rect2(p - size * 0.5, size)
		var clash := false
		for o in placed:
			if o.grow(12.0).intersects(r):
				clash = true
				break
		if clash:
			continue
		placed.append(r)
		var floors := _rng.randi_range(4, 9)
		var top := GROUND_Y + floors * 2.8
		var st := _st(p, "facade")
		var bb := BlockBuilder.new(st, _rng)
		var fp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		var col: Color = [Color(0.86, 0.84, 0.78), Color(0.78, 0.74, 0.66), Color(0.9, 0.88, 0.84),
				Color(0.72, 0.7, 0.66)][_rng.randi() % 4]
		bb.walls_round(fp, GROUND_Y, top, BlockBuilder._c(col, BlockBuilder.PANEL))
		bb.flat_top(fp, top, BlockBuilder._c(col.darkened(0.4), BlockBuilder.PLAIN))
		if _rng.randf() < 0.5:
			for k in _rng.randi_range(3, 7):
				var tp := p + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40))
				if not inner.has_point(tp):
					(_trees["terak"] as Array).append(Vector3(tp.x, GROUND_Y, tp.y))


# ------------------------------------------------------------------ commit
## How far the town is drawn at a quality level (m); the fog closes in at
## this distance (patrol.gd sets the depth fog from it), so nothing pops.
static func draw_range(q: int, mobile: bool) -> float:
	var r: float = [380.0, 560.0, 900.0][clampi(q, 0, 2)]
	return r * (0.75 if mobile else 1.0)


## The chunks' SurfaceTools into meshes: [Vector2i chunk, material key, Mesh]
## in build order (the node order of the chunks follows it).
func _commit_meshes() -> Array:
	var out: Array = []
	_chunk_count = _sts.size()
	for ck in _sts:
		var d: Dictionary = _sts[ck]
		for key in d:
			var st: SurfaceTool = d[key]
			st.index()
			out.append([ck, key, st.commit()])
	_sts.clear()
	return out


## Everything a later build would make, for CityCache.
func _side_data() -> Dictionary:
	return {"lamp_heads": lamp_heads, "radars": radars, "people": people, "washed": washed, "parked": parked,
			"rural_signs": _rural_signs, "walk_loops": walk_loops, "crossings": crossings, "trees": _trees, "props": props,
			"chunk_count": _chunk_count, "rng_state": _rng.state}


func _to_cache(key: String, meshes: Array) -> CityCache:
	var c := CityCache.new()
	c.key = key
	var index := {}
	for m in meshes:
		var ck: Vector2i = m[0]
		if not index.has(ck):
			index[ck] = index.size()
			c.chunks.append_array([ck.x, ck.y])
		c.mesh_chunk.append(index[ck])
		c.mesh_keys.append(m[1])
		c.meshes.append(m[2])
		c.mesh_verts.append(CityCache.vertex_count(m[2]))
	for ck: Vector2i in _faces:
		c.face_chunks.append_array([ck.x, ck.y])
		c.faces.append(_faces[ck])
	c.data = _side_data()
	return c


## The cached build: side data and collision back in place, the meshes out.
func _from_cache(c: CityCache) -> Array:
	var d := c.data
	lamp_heads = d["lamp_heads"]
	radars = d["radars"]
	people = d["people"]
	washed = d["washed"]
	parked = d["parked"]
	_rural_signs = d["rural_signs"]
	walk_loops.assign(d["walk_loops"])
	crossings = d["crossings"]
	_trees = d["trees"]
	props = d["props"]
	_chunk_count = int(d["chunk_count"])
	_rng.state = int(d["rng_state"])
	_faces.clear()
	for i in c.faces.size():
		_faces[Vector2i(c.face_chunks[i * 2], c.face_chunks[i * 2 + 1])] = c.faces[i]
	var out: Array = []
	for i in c.meshes.size():
		var ci := c.mesh_chunk[i]
		out.append([Vector2i(c.chunks[ci * 2], c.chunks[ci * 2 + 1]), c.mesh_keys[i], c.meshes[i]])
	return out


func _commit(meshes: Array) -> void:
	var k := draw_range(quality, Settings.is_mobile()) / 900.0
	# The road surface too, to where the depth fog is complete (patrol.gd
	# _town_fog ends it at 0.97 x draw_range from the camera) plus a chunk's
	# half diagonal: a chunk beyond that is fog colour all over, and the
	# ground under it is as well. Unlimited, every chunk of the 11 km country
	# road in the view frustum was a draw (36 in the town, looking west).
	var ranges := {"crop": 900.0 * k, "facade": 900.0 * k, "metal": 300.0 * k, "paint": 260.0 * k, "pave": 420.0 * k, "yard": 520.0 * k, "grass": 520.0 * k,
			"asphalt": 900.0 * k + CHUNK * 0.71, "stone": 0.0, "props": 160.0 * k}
	var shadow_keys := ["facade", "metal"] if quality >= 1 else []
	# Grouped (not one node per chunk under the builder): the loading page's
	# shader warm-up shows the scene a group per frame (ShaderWarmup._parts).
	var chunks := Node3D.new()
	chunks.name = "Chunks"
	add_child(chunks)
	var bodies := Node3D.new()
	bodies.name = "Collision"
	add_child(bodies)
	var holders := {}
	for m in meshes:
		var ck: Vector2i = m[0]
		var key: String = m[1]
		var holder: Node3D = holders.get(ck)
		if holder == null:
			holder = Node3D.new()
			holder.name = "Chunk_%d_%d" % [ck.x, ck.y]
			chunks.add_child(holder)
			holders[ck] = holder
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = m[2]
		mi.material_override = _mat[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key in shadow_keys \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r: float = ranges.get(key, 0.0)
		if r > 0.0:
			# The range counts from the chunk's centre: never less than the
			# chunk's half diagonal and some, or the ground under the car
			# would vanish (phones at low quality: road paint was gone).
			r = maxf(r, CHUNK * 0.71 + 70.0)
		if r > 0.0:
			mi.visibility_range_end = r
			mi.visibility_range_end_margin = 20.0
		holder.add_child(mi)
	for ck in _faces:
		var body := StaticBody3D.new()
		body.name = "Collision_%d_%d" % [ck.x, ck.y]
		body.collision_layer = LAYER_GROUND | LAYER_OBSTACLE
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(_faces[ck])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		bodies.add_child(body)
	_faces.clear()


# ------------------------------------------------------------------ signals
func _build_signals() -> void:
	signals = SignalController.new()
	signals.setup(net, _rng)
	add_child(signals)
	var holder := Node3D.new()
	holder.name = "TrafficLights"
	add_child(holder)
	for nid in signals.junctions:
		var nd: Dictionary = net.nodes[nid]
		for o in nd["out"]:
			var d: Vector2 = o["dir"]
			var p := RoadNetwork.along(nd, o, float(o["setback"]) + 6.2, -(float(o["half"]) + 0.9))
			var light := TrafficLight.new()
			light.setup("%d_%d" % [nid, int(o["edge"])], str(nid))
			light.position = Vector3(p.x, KERB_H, p.y)
			light.basis = Basis.looking_at(-Vector3(d.x, 0, d.y))
			holder.add_child(light)
			for gi in light.find_children("*", "GeometryInstance3D", true, false):
				(gi as GeometryInstance3D).visibility_range_end = 110.0 if Settings.is_mobile() else 180.0
			signals.add_light(nid, int(o["edge"]), light)


## Priority signs at the junctions without signals: "main road" (2.1) on
## the higher roads, "give way" (2.4) on the others; nothing where all the
## roads are equal (the right-hand rule applies).
func _build_signs() -> void:
	var holder := Node3D.new()
	holder.name = "Signs"
	add_child(holder)
	for nd in net.nodes:
		var outs: Array = nd["out"]
		if outs.size() < 3 or signals.is_signalled(int(nd["id"])):
			continue
		var ranks := {}
		for o in outs:
			ranks[int(o["rank"])] = true
		if ranks.size() < 2:
			continue
		for o in outs:
			var main := net.has_priority(int(nd["id"]), int(o["edge"]))
			if main and lite:
				continue
			var code := "2.1" if main else "2.4"
			var d: Vector2 = o["dir"]
			var p := RoadNetwork.along(nd, o, float(o["setback"]) + 7.0, -(float(o["half"]) + 0.7))
			var sign := SignFactory.make(code, 2.2, 0.7, [])
			sign.position = Vector3(p.x, KERB_H, p.y)
			sign.basis = Basis.looking_at(-Vector3(d.x, 0, d.y))
			holder.add_child(sign)
			_sign_draws(sign, 70.0 if Settings.is_mobile() else 110.0)
	# The narrow streets' own limit (3.24) where one turns into them.
	for e in net.edges:
		var school: bool = e["spec"].get("school", false)
		if not e["spec"].get("signed", false) and not school:
			continue
		var d: Vector2 = e["dir"]
		var n := Vector2(-d.y, d.x)
		var side_off: float = float(e["half"]) + (float(e["spec"].get("shoulder", 0.0)) + 0.6 if e["spec"].get("rural",
				false) else KERB_TOP + 0.6)
		for end in [0, 1]:
			var nid: int = e["a"] if end == 0 else e["b"]
			var next_limit := 0
			if school:
				# A school stretch is signed where it begins: skip a node the
				# zone runs on through.
				var cont := false
				for o in net.nodes[nid]["out"]:
					if int(o["edge"]) == int(e["id"]):
						continue
					var oe: Dictionary = net.edges[int(o["edge"])]
					if oe["spec"].get("school", false):
						cont = true
					next_limit = maxi(next_limit, int(oe["spec"]["speed_kmh"]))
				if cont:
					continue
			elif (net.nodes[nid]["out"] as Array).size() < 3:
				continue
			var t := d if end == 0 else -d # the traffic turning in here
			var base: Vector2 = (e["pa"] + d * (float(e["s_a"]) + 6.0)) if end == 0 else \
					(e["pb"] - d * (float(e["s_b"]) + 6.0))
			var right := Vector2(-t.y, t.x)
			if school:
				# "Children" over the limit; for the traffic leaving the zone, the
				# limit of the road beyond.
				_rural_signs.append({"code": "1.21", "p": base + right * side_off, "t": t,
						"plates": ["3.24-%d" % int(e["spec"]["speed_kmh"])], "h": 2.0, "size": 0.7})
				if next_limit > 0 and ResourceLoader.exists("res://assets/signs/3.24-%d.png" % next_limit):
					_rural_signs.append({"code": "3.24-%d" % next_limit, "p": base - right * side_off, "t": -t,
							"plates": [], "h": 2.0, "size": 0.6})
			else:
				_rural_signs.append({"code": "3.24-%d" % int(e["spec"]["speed_kmh"]), "p": base + right * side_off,
						"t": t, "plates": [], "h": 2.0, "size": 0.6})
	# Out of town (RuralBuilder): settlement boards, limits, cameras' plates,
	# kilometre posts, the post's and the station's boards.
	for sg in _rural_signs:
		var code := str(sg["code"])
		var p: Vector2 = sg["p"]
		var t: Vector2 = sg["t"]
		var node: Node3D
		if sg.get("bare", false):
			node = Node3D.new()
			var mi := MeshInstance3D.new()
			var aspect := SignFactory._aspect(code)
			var w: float = sg["size"]
			mi.mesh = SignFactory._quad(code, w, w / aspect)
			mi.material_override = SignFactory._material_for(code)
			mi.position = Vector3(0, float(sg["h"]), 0)
			node.add_child(mi)
		else:
			node = SignFactory.make(code, float(sg["h"]), float(sg["size"]), sg["plates"])
		node.position = Vector3(p.x, GROUND_Y, p.y)
		node.basis = Basis.looking_at(Vector3(t.x, 0, t.y))
		holder.add_child(node)
		var reach := 140.0 if Settings.is_mobile() else 240.0
		if float(sg["size"]) > 1.0:
			reach *= 1.5
		_sign_draws(node, reach)


## A sign's draw range, and its shadow: only at the top level, as the trees'
## and posts' (a sign is two or three draws more in the shadow pass, and its
## thin pole's shadow is hardly seen on a phone's screen).
func _sign_draws(sign: Node3D, reach: float) -> void:
	for gi in sign.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = reach
		if quality < 2:
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Parked cars (the methane queue): the traffic's light models, standing.
func _build_parked() -> void:
	if parked.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Parked"
	add_child(holder)
	var models := ["res://assets/cars/lod/nexia2_parked.glb", "res://assets/cars/lod/cobalt_parked.glb",
			"res://assets/cars/lod/gentra_parked.glb"]
	var shader: Shader = load("res://assets/shaders/car_parked.gdshader")
	for pc in parked:
		var p: Vector2 = pc["p"]
		var d: Vector2 = pc["dir"]
		var scene: PackedScene = load(models[_rng.randi() % models.size()])
		var car := scene.instantiate() as Node3D
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.set_shader_parameter("use_instance", false)
		paint.set_shader_parameter("paint_color", TrafficSystem.COLOURS[_rng.randi() % 4][0])
		for mi in car.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = paint
			(mi as MeshInstance3D).visibility_range_end = 260.0
		car.position = Vector3(p.x, GROUND_Y + 0.04, p.y)
		car.basis = Basis(Vector3.UP, atan2(-d.x, -d.y))
		holder.add_child(car)
		var body := StaticBody3D.new()
		body.collision_layer = LAYER_OBSTACLE
		body.collision_mask = 0
		body.add_to_group("obstacle", true)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.75, 1.4, 4.4)
		cs.shape = box
		cs.position = Vector3(0, 0.75, 0)
		body.add_child(cs)
		car.add_child(body)


## Speed cameras in town too: over the two longest avenue stretches of the
## old town, both ways, with the limit and "photo-video" plates at the
## stretch's start.
func _city_cameras() -> void:
	var cand: Array = []
	for e in net.edges:
		if e["type"] == "avenue" and float(e["length"]) > 120.0:
			var mid: Vector2 = (e["pa"] + e["pb"]) * 0.5
			if net.zones.get("navkent", Rect2(mid, Vector2.ONE)).has_point(mid):
				cand.append(e)
	cand.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["length"]) > float(y["length"]))
	var used_names := {}
	for e in cand:
		if radars.size() >= 5 or used_names.has(e["name"]):
			continue
		used_names[e["name"]] = true
		var d: Vector2 = e["dir"]
		var n := Vector2(-d.y, d.x)
		var h: float = e["half"]
		var mid: Vector2 = (e["pa"] + e["pb"]) * 0.5
		var lim := int(e["spec"]["speed_kmh"])
		radars.append({"s": 0.0, "p": mid, "limit": lim, "name": str(e["name"])})
		for side: float in [1.0, -1.0]:
			var base := mid + n * side * (h + KERB_TOP + 1.2)
			var st := _st(base, "metal")
			var grey := Color(0.58, 0.6, 0.62)
			ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(base.x, KERB_H, base.y), 0.13, 0.1, 6.2, 6, grey)
			var head := base - n * side * 2.2
			_slab(st, (base + head) * 0.5, -n * side, 1.1, 0.06, 6.1, 6.22, grey)
			# Facing the traffic on this side (the ccw side's traffic runs along d).
			var trav := d * side
			_slab(st, head - trav * 0.1, d, 0.34, 0.17, 5.65, 6.02, Color(0.92, 0.92, 0.9))
			_slab(st, head - trav * 0.46, d, 0.04, 0.14, 5.7, 5.96, Color(0.08, 0.08, 0.1))
			_collide(base, _box_tris(base, d, 0.15, 0.15, KERB_H, KERB_H + 3.0))
			# The plates at the start of the stretch for this side's traffic.
			var start: Vector2 = (e["pa"] + d * (float(e["s_a"]) + 12.0)) if side > 0.0 else 					(e["pb"] - d * (float(e["s_b"]) + 12.0))
			_rural_signs.append({"code": "3.24-%d" % lim, "p": start + n * side * (h + KERB_TOP + 0.8), "t": trav,
					"plates": ["5.41"], "h": 2.2, "size": 0.7})

