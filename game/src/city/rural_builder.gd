class_name RuralBuilder
extends RefCounted
## The land along the country road to Tolzor (RoadNetwork.region, written by
## pipeline/city/region_map.py), built into CityBuilder's chunks:
##   * fields (cotton, wheat, rice, melons, ploughed) in strips behind the
##     roadside, with field ariqs and rows of poplars and mulberries between;
##   * the roadside: ditches, whitewashed mulberries and poplars, the power line;
##   * villages: walled households along the road and their side streets, the
##     yellow gas pipe along the walls, bus stops;
##   * canals on raised banks, bridged by the road;
##   * the YPX post at the town's edge, a methane station, the fixed speed
##     cameras, kilometre posts and the settlement / speed / camera signs.
## Gameplay data comes out too: `radars`, `people` (who stands where), `signs`.
##
## Positions along the road are chainage s (m from Navkent's west ring) and
## a signed offset from the road's centre line: + is the ccw side of the
## line's direction (the right of a driver heading out to Tolzor).

const HALF := 7.2 # the road's half width (2 lanes x 3.6)
const EDGE := 9.8 # + the shoulder
const DITCH := Vector2(11.0, 12.3)
const TREE_OFF := 14.2
const LOT_FRONT := 16.5
const LOT_DEPTH := Vector2(34.0, 48.0)
const POWER_OFF := 19.5
const FIELD_START := 22.0
const FIELD_MAX := 300.0 # beyond: the plain land (the line's inner bends are ~440 m)
const WATER_Y := -0.022
const WATER_COL := Color(0.08, 0.13, 0.12)
const GAS_YELLOW := Color(0.86, 0.68, 0.1)
const CONCRETE := Color(0.62, 0.61, 0.58)

var cb: CityBuilder
var net: RoadNetwork
var rng: RandomNumberGenerator
var line := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0
## {code, p: Vector2, t: Vector2 (direction of the traffic it addresses),
##  plates: Array, h, size}
var signs: Array = []
## Fixed speed cameras: {s, p: Vector2, limit: int, name}
var radars: Array = []
## People standing about: {p: Vector3, yaw, kind ("inspector", "villager"), anim}
var people: Array = []
## Clear stretches: [s0, s1, side (0 = both)] where no ditch, tree or lot goes.
var _busy: Array = []
var _villages: Array = []


func _init(p_cb: CityBuilder) -> void:
	cb = p_cb
	net = cb.net
	rng = cb._rng


func build() -> void:
	var reg := net.region
	if reg.is_empty():
		return
	for p in reg["line"]:
		line.append(Vector2(float(p[0]), float(p[1])))
	cum.append(0.0)
	for i in range(1, line.size()):
		cum.append(cum[i - 1] + line[i - 1].distance_to(line[i]))
	length = cum[cum.size() - 1]
	_villages = reg.get("villages", [])
	_plan()
	for f in reg.get("features", []):
		match str(f["kind"]):
			"post": _post(float(f["s"]), int(f["side"]))
			"metan": _metan(float(f["s"]), int(f["side"]))
			"canal": _canal(float(f["s"]), float(f["angle"]))
			"bus_stop": _bus_stop(float(f["s"]), int(f["side"]))
			"radar": _radar(float(f["s"]))
			"km": _km(float(f["s"]), int(f["value"]))
	for v in _villages:
		_village(v)
	_side_streets()
	_roadside()
	_power_line()
	_fields()
	_town_signs()


# ------------------------------------------------------------------ geometry
func point_at(s: float) -> Vector2:
	s = clampf(s, 0.0, length)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] < s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(cum[hi] - cum[lo], 0.001)
	return line[lo].lerp(line[hi], clampf((s - cum[lo]) / seg, 0.0, 1.0))


## The road's direction at s, smoothed over 30 m (offset curves stay smooth
## across the line's small corners).
func dir_at(s: float) -> Vector2:
	var a := point_at(maxf(s - 15.0, 0.0))
	var b := point_at(minf(s + 15.0, length))
	return (b - a).normalized()


func at(s: float, off: float) -> Vector2:
	var d := dir_at(s)
	return point_at(s) + Vector2(-d.y, d.x) * off


func limit_at(s: float) -> int:
	var lane := net.nearest_lane(point_at(s), 6.0)
	if lane.is_empty():
		return 100
	return roundi(float(net.lanes[int(lane["lane"])]["speed"]) * 3.6)


func _is_busy(s: float, side: int, pad := 0.0) -> bool:
	for b in _busy:
		if s >= float(b[0]) - pad and s <= float(b[1]) + pad and (int(b[2]) == 0 or int(b[2]) == side):
			return true
	return false


func _in_village(s: float) -> bool:
	for v in _villages:
		if s >= float(v["s0"]) and s <= float(v["s1"]):
			return true
	return false


## Stretches kept clear: where side streets join, the canals, the post, the
## methane station, the bus bays.
func _plan() -> void:
	_busy.append([0.0, 360.0, 0]) # the town's edge
	_busy.append([length - 140.0, length, 0])
	for e in net.edges:
		if e["type"] != "qishloq":
			continue
		for p: Vector2 in [e["pa"], e["pb"]]:
			var s := _s_of(p)
			if at(s, 0.0).distance_to(p) < 2.0:
				var side := 1 if (e["pb"] - e["pa"]).dot(Vector2(-dir_at(s).y, dir_at(s).x)) > 0.0 else -1
				if p == e["pb"]:
					side = -side
				_busy.append([s - 16.0, s + 16.0, side])
	for f in net.region.get("features", []):
		var s := float(f["s"])
		match str(f["kind"]):
			"post": _busy.append([s - 90.0, s + 90.0, int(f["side"])])
			"metan": _busy.append([s - 60.0, s + 60.0, int(f["side"])])
			"canal": _busy.append([s - 18.0, s + 18.0, 0])
			"bus_stop": _busy.append([s - 18.0, s + 18.0, int(f["side"])])


## Chainage of the line point nearest p.
func _s_of(p: Vector2) -> float:
	var best := 0.0
	var bd := INF
	for i in range(1, line.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = cum[i - 1] + line[i - 1].distance_to(q)
	return best


## A strip between chainages s0..s1 and offsets o0..o1 (signed) at height y
## into the chunks' `key` mesh, sampled every `step` m. UV: (along, across)
## metres / uv_scale.
func _strip(key: String, s0: float, s1: float, o0: float, o1: float, y: float, col: Color, step := 18.0,
		uv_scale := 4.0) -> void:
	var n := maxi(1, int(ceil((s1 - s0) / step)))
	for k in n:
		var sa := lerpf(s0, s1, float(k) / n)
		var sb := lerpf(s0, s1, float(k + 1) / n)
		var a0 := at(sa, o0)
		var a1 := at(sa, o1)
		var b0 := at(sb, o0)
		var b1 := at(sb, o1)
		var st := cb._st((a0 + b1) * 0.5, key)
		var ua0 := Vector2(sa, o0) / uv_scale
		var ua1 := Vector2(sa, o1) / uv_scale
		var ub0 := Vector2(sb, o0) / uv_scale
		var ub1 := Vector2(sb, o1) / uv_scale
		MeshUtil.tri_uv(st, Vector3(a0.x, y, a0.y), Vector3(b0.x, y, b0.y), Vector3(b1.x, y, b1.y), ua0, ub0, ub1,
				Vector3.UP, col)
		MeshUtil.tri_uv(st, Vector3(a0.x, y, a0.y), Vector3(b1.x, y, b1.y), Vector3(a1.x, y, a1.y), ua0, ub1, ua1,
				Vector3.UP, col)


func _water(s0: float, s1: float, o0: float, o1: float) -> void:
	_strip("metal", s0, s1, o0, o1, WATER_Y, WATER_COL)


## A box (footprint centre c, axis along its length) into the facade mesh,
## with collision.
func _box(c: Vector2, axis: Vector2, half_a: float, half_b: float, y0: float, y1: float, col: Color,
		top: Color, collide := true) -> void:
	var bb := _bb(c)
	bb.box(BlockBuilder.rect(c, axis, half_a, half_b), y0, y1, col, top)
	if collide:
		cb._collide(c, cb._box_tris(c, axis, half_a, half_b, y0, y1))


func _bb(p: Vector2) -> BlockBuilder:
	var bb := BlockBuilder.new(cb._st(p, "facade"), rng)
	bb.st_for = func(pt: Vector2) -> SurfaceTool: return cb._st(pt, "facade")
	bb.base_y = CityBuilder.GROUND_Y
	bb.lite = cb.lite
	return bb


func _tree(kind: String, p: Vector2, washed := false) -> void:
	var v := Vector3(p.x, CityBuilder.GROUND_Y, p.y)
	(cb._trees[kind] as Array).append(v)
	if washed:
		cb.washed[v] = true


## A sign at chainage s for the traffic heading `dir` (+1 out to Tolzor,
## -1 in to Navkent), on that traffic's right.
func _sign(code: String, s: float, dir: int, plates := [], h := 2.2, size := 0.7, off := EDGE + 0.9) -> void:
	var t := dir_at(s) * dir
	signs.append({"code": code, "p": at(s, off * dir), "t": t, "plates": plates, "h": h, "size": size})


# ------------------------------------------------------------------ roadside
func _roadside() -> void:
	var step := 9.0 if not cb.lite else 15.0
	for side: int in [1, -1]:
		# The ditch (zovur) along the road, broken where something joins it.
		var s := 360.0
		var run0 := -1.0
		while s < length - 140.0:
			var free := not _is_busy(s, side)
			if free and run0 < 0.0:
				run0 = s
			if (not free or s + 10.0 >= length - 140.0) and run0 >= 0.0:
				if s - run0 > 8.0:
					_water(run0, s, DITCH.x * side, DITCH.y * side)
				run0 = -1.0
			s += 10.0
		# Trees between the ditch and the fields / walls: mulberries (their
		# trunks whitewashed, as along every road in the country) and poplars.
		s = 380.0 + rng.randf() * step
		while s < length - 150.0:
			if not _is_busy(s, side, 4.0) and rng.randf() > 0.12:
				var village := _in_village(s)
				var kind := "tut" if village or rng.randf() < 0.55 else "terak"
				var off := TREE_OFF + rng.randf_range(-0.6, 0.6)
				_tree(kind, at(s, off * side), kind == "tut" and rng.randf() < 0.8)
			s += step * rng.randf_range(0.75, 1.3)


func _power_line() -> void:
	var side := -1
	var span := 50.0
	var col := Color(0.64, 0.63, 0.6)
	var wire := Color(0.12, 0.12, 0.13)
	var prev_tops: Array = []
	var s := 380.0
	while s < length - 160.0:
		var p := at(s, POWER_OFF * side)
		var d := dir_at(s)
		var st := cb._st(p, "metal")
		ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(p.x, CityBuilder.GROUND_Y, p.y), 0.16, 0.1, 9.5, 4, col)
		# Cross-arm and three insulators' wire points.
		var arm_c := Vector3(p.x, 8.9, p.y)
		var across := Vector3(-d.y, 0, d.x)
		var tops: Array = []
		for k in [-1.0, 0.0, 1.0]:
			tops.append(arm_c + across * 0.85 * k + Vector3(0, 0.35 if k == 0.0 else 0.0, 0))
		cb._slab(st, p, Vector2(-d.y, d.x), 1.0, 0.06, 8.82, 8.96, col)
		cb._collide(p, cb._box_tris(p, d, 0.16, 0.16, 0.0, 3.0))
		if prev_tops.size() == 3:
			for k in 3:
				_wire(st, prev_tops[k], tops[k], wire)
		prev_tops = tops
		s += span * rng.randf_range(0.94, 1.06)


## A sagging wire from a to b: two thin crossed ribbons (seen from any side).
func _wire(st: SurfaceTool, a: Vector3, b: Vector3, col: Color) -> void:
	var n := 6
	var sag := a.distance_to(b) * 0.018
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var w := 0.025
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var p0 := a.lerp(b, t0) - Vector3(0, sag * 4.0 * t0 * (1.0 - t0), 0)
		var p1 := a.lerp(b, t1) - Vector3(0, sag * 4.0 * t1 * (1.0 - t1), 0)
		for off: Vector3 in [side * w, Vector3(0, w, 0)]:
			var nrm := off.cross(dir).normalized()
			MeshUtil.tri(st, p0 - off, p1 - off, p1 + off, nrm, 1.0, col)
			MeshUtil.tri(st, p0 - off, p1 + off, p0 + off, nrm, 1.0, col)
			MeshUtil.tri(st, p0 - off, p1 + off, p1 - off, -nrm, 1.0, col)
			MeshUtil.tri(st, p0 - off, p0 + off, p1 + off, -nrm, 1.0, col)


func _km(s: float, value: int) -> void:
	if s > length - 150.0:
		return
	_sign("6.13-%d" % value, s, 1, [], 0.75, 0.32, EDGE + 1.4)


# ------------------------------------------------------------------ fields
func _fields() -> void:
	var tolzor: Rect2 = net.zones.get("tolzor", Rect2()).grow(90.0)
	var navkent: Rect2 = net.zones.get("navkent", Rect2()).grow(440.0)
	for side: int in [1, -1]:
		var s := 380.0
		while s < length - 160.0:
			var w := rng.randf_range(170.0, 320.0)
			var s1 := minf(s + w, length - 160.0)
			# Behind a village the fields start behind its lots.
			var start := FIELD_START
			if _in_village(s + 5.0) or _in_village(s1 - 5.0):
				start = LOT_FRONT + LOT_DEPTH.y + 6.0
			var o := start
			while o < FIELD_MAX:
				var depth := rng.randf_range(90.0, 170.0)
				var o1 := minf(o + depth, FIELD_MAX)
				var mid := at((s + s1) * 0.5, (o + o1) * 0.5 * side)
				if not tolzor.has_point(mid) and not navkent.has_point(mid):
					_field(s + 2.0, s1 - 2.0, (o + 1.5) * side, (o1 - 1.5) * side)
				o = o1
			# The boundary: a field ariq and a row of poplars or mulberries
			# (the long windbreaks of the oasis).
			var edge_s := s1
			if s1 < length - 170.0 and not navkent.has_point(at(edge_s, 150.0 * side)):
				_field_row(edge_s, start, side)
			s = s1


func _field(s0: float, s1: float, o0: float, o1: float) -> void:
	var r := rng.randf()
	var kind := 0.1
	if r < 0.4:
		kind = 0.1
	elif r < 0.62:
		kind = 0.3
	elif r < 0.72:
		kind = 0.5
	elif r < 0.84:
		kind = 0.7
	else:
		kind = 0.9
	var tint := Color(rng.randf_range(0.92, 1.06), rng.randf_range(0.92, 1.06), rng.randf_range(0.92, 1.04), kind)
	_strip("crop", s0, s1, o0, o1, CityBuilder.GROUND_Y + 0.012, tint, 25.0, 1.0)


func _field_row(s: float, start: float, side: int) -> void:
	var kind := "terak" if rng.randf() < 0.6 else "tut"
	var spacing := 4.5 if kind == "terak" else 7.0
	if cb.lite:
		spacing *= 1.8
	var d := dir_at(s)
	var nrm := Vector2(-d.y, d.x) * side
	var base := at(s, start * side)
	var L := FIELD_MAX - start
	# The ariq: a narrow strip along the boundary.
	var st := cb._st(base + nrm * L * 0.5, "metal")
	var q := PackedVector2Array([base - d * 0.4, base + d * 0.4, base + d * 0.4 + nrm * L, base - d * 0.4 + nrm * L])
	MeshUtil.add_polygon(st, q, WATER_Y, 2.0, WATER_COL)
	var o := 2.0
	while o < L - 2.0:
		if rng.randf() > 0.07:
			_tree(kind, base + nrm * o + d * 1.6)
		o += spacing * rng.randf_range(0.8, 1.2)


# ------------------------------------------------------------------ villages
func _village(v: Dictionary) -> void:
	var s0 := float(v["s0"])
	var s1 := float(v["s1"])
	for side: int in [1, -1]:
		var s := s0 + 30.0
		while s < s1 - 30.0:
			var L := rng.randf_range(60.0, 130.0)
			var e := minf(s + L, s1 - 20.0)
			# Cut the lot short at anything that must stay clear.
			var t := s
			while t < e and not _is_busy(t, side, 3.0):
				t += 4.0
			if t - s > 30.0:
				_lot_along(s, t, side)
			s = t + 10.0 if t < e else e + rng.randf_range(6.0, 10.0)
		# The households' ariq by the road and its mulberries are the roadside's.
	# A shop by the first bus stop.
	var sp := s0 + 70.0
	if not _is_busy(sp, 1, 8.0):
		var bb := _bb(at(sp, LOT_FRONT))
		var d := dir_at(sp)
		bb._shop(at(sp, LOT_FRONT - 0.2), d, Vector2(-d.y, d.x), 12.0, PackedVector2Array(), true, false)
		cb._collect(bb)


## A row of households along the road from s0 to s1 on `side`.
func _lot_along(s0: float, s1: float, side: int) -> void:
	var depth := rng.randf_range(LOT_DEPTH.x, LOT_DEPTH.y)
	var front := PackedVector2Array()
	var back := PackedVector2Array()
	var n := maxi(2, int(ceil((s1 - s0) / 12.0)))
	for k in n + 1:
		var s := lerpf(s0, s1, float(k) / n)
		front.append(at(s, LOT_FRONT * side))
		back.append(at(s, (LOT_FRONT + depth) * side))
	_lot(front, back)
	_gas_pipe(front, side)


## A lot from its front line (along the road) and back line: walls round it,
## households facing the front.
func _lot(front: PackedVector2Array, back: PackedVector2Array) -> void:
	var poly := PackedVector2Array(front)
	var kinds: Array = []
	for k in front.size() - 1:
		kinds.append("mahalla")
	kinds.append("") # side
	var rb := back.duplicate()
	rb.reverse()
	for k in rb.size():
		poly.append(rb[k])
		kinds.append("") # back and the other side
	kinds.resize(poly.size())
	for k in kinds.size():
		if kinds[k] == null:
			kinds[k] = ""
	if MeshUtil.signed_area(poly) < 0.0:
		# The lot must lie on the ccw side of its loop: reverse it (and the
		# kinds with it, each belonging to the segment from its vertex).
		var rp := PackedVector2Array()
		var rk: Array = []
		var m := poly.size()
		for k in m:
			rp.append(poly[m - 1 - k])
			rk.append(kinds[(2 * m - 2 - k) % m])
		poly = rp
		kinds = rk
	# The front segments: merge into one straight-ish run per 12 m piece is
	# fine for BlockBuilder (households are placed per segment).
	var bb := _bb(BlockBuilder._centroid(poly))
	bb.fill(poly, kinds, false, "")
	cb._collect(bb)
	MeshUtil.add_polygon(cb._st(BlockBuilder._centroid(poly), "yard"), poly, CityBuilder.GROUND_Y + 0.015, 4.0)


## The yellow gas pipe along the walls, on posts, arched up at intervals
## (where a lorry would pass under it).
func _gas_pipe(front: PackedVector2Array, side: int) -> void:
	var y := 2.25
	var pts: Array = []
	for p in front:
		pts.append(p)
	for k in range(1, pts.size()):
		var a: Vector2 = pts[k - 1]
		var b: Vector2 = pts[k]
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x) * side
		var a2 := a - n * 0.6
		var b2 := b - n * 0.6
		var st := cb._st(a2, "metal")
		var arch := k % 5 == 2
		var ya := y
		var yb := y
		if arch:
			# Up and over: a gateway arch.
			_pipe(st, Vector3(a2.x, y, a2.y), Vector3(a2.x, 4.6, a2.y))
			_pipe(st, Vector3(a2.x, 4.6, a2.y), Vector3(b2.x, 4.6, b2.y))
			_pipe(st, Vector3(b2.x, 4.6, b2.y), Vector3(b2.x, y, b2.y))
		else:
			_pipe(st, Vector3(a2.x, ya, a2.y), Vector3(b2.x, yb, b2.y))
		# A post under the pipe.
		ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(a2.x, CityBuilder.GROUND_Y, a2.y), 0.04, 0.04, y, 4,
				Color(0.4, 0.4, 0.42))


func _pipe(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.05:
		return
	var y := d / L
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	ProcGeo.cylinder(st, Transform3D(Basis(x, y, z), Vector3.ZERO), a, 0.06, 0.06, L, 5, GAS_YELLOW)


func _side_streets() -> void:
	for e in net.edges:
		if e["type"] != "qishloq":
			continue
		var d: Vector2 = e["dir"]
		var n := Vector2(-d.y, d.x)
		var L: float = e["length"]
		var a: Vector2 = e["pa"]
		var at_road := _s_of(a)
		var from := 22.0 if at(at_road, 0.0).distance_to(a) < 2.0 else 6.0
		var to := L - 14.0 if (net.nodes[e["b"]]["out"] as Array).size() == 1 else L - 4.0
		if to - from < 25.0:
			continue
		for sgn: float in [1.0, -1.0]:
			var off := 6.5
			var depth := rng.randf_range(LOT_DEPTH.x, LOT_DEPTH.y)
			var front := PackedVector2Array()
			var back := PackedVector2Array()
			var k := from
			while k <= to + 0.01:
				front.append(a + d * k + n * off * sgn)
				back.append(a + d * k + n * (off + depth) * sgn)
				k += 12.0
			if front.size() >= 2:
				_lot(front, back)
				_gas_pipe(front, int(sgn))
			# Mulberries along the street.
			var t := from + 3.0
			while t < to:
				_tree("tut", a + d * t + n * (off - 2.2) * sgn, true)
				t += rng.randf_range(8.0, 12.0)


# ------------------------------------------------------------------ canals
func _canal(s: float, angle_deg: float) -> void:
	var c := point_at(s)
	var d := dir_at(s)
	var across := Vector2(-d.y, d.x).rotated(deg_to_rad(angle_deg))
	var along := Vector2(across.y, -across.x) # the water's width direction
	var half_w := 6.0
	var reach := 420.0
	var gap := EDGE + 2.0
	for sgn: float in [1.0, -1.0]:
		# Water from the road out to `reach`, on both sides.
		var p0 := c + across * sgn * 0.0
		var p1 := c + across * sgn * reach
		var q := PackedVector2Array([p0 - along * half_w, p1 - along * half_w, p1 + along * half_w, p0 + along * half_w])
		_poly_chunked(q, "metal", WATER_Y, WATER_COL, p0, p1)
		# Raised earth banks (dambalar) either side, broken at the road.
		for bank: float in [-1.0, 1.0]:
			var b0 := c + across * sgn * (gap + 4.0) + along * bank * (half_w + 2.0)
			var b1 := c + across * sgn * reach + along * bank * (half_w + 2.0)
			_bank(b0, b1, along * bank)
			# Poplars on the banks.
			var t := gap + 8.0
			while t < reach:
				if rng.randf() > 0.1:
					_tree("terak" if rng.randf() < 0.7 else "tut",
							c + across * sgn * t + along * bank * (half_w + 4.6))
				t += rng.randf_range(5.0, 8.0) * (1.6 if cb.lite else 1.0)
	# The bridge: concrete parapets either side of the road over the water,
	# the deck's edge beams below them.
	for side: float in [1.0, -1.0]:
		var e0 := s - (half_w + 4.0)
		var e1 := s + (half_w + 4.0)
		var a := at(e0, (EDGE - 0.2) * side)
		var b := at(e1, (EDGE - 0.2) * side)
		var mid := (a + b) * 0.5
		var dd := (b - a).normalized()
		_box(mid, dd, a.distance_to(b) * 0.5, 0.22, CityBuilder.GROUND_Y, 0.95, CONCRETE.lightened(0.15),
				CONCRETE.lightened(0.25))
		# The parapet's end posts, painted black and white.
		for p: Vector2 in [a, b]:
			_box(p, dd, 0.3, 0.3, CityBuilder.GROUND_Y, 1.15, Color(0.92, 0.92, 0.9), Color(0.1, 0.1, 0.1))


func _bank(a: Vector2, b: Vector2, outward: Vector2) -> void:
	var L := a.distance_to(b)
	var d := (b - a) / maxf(L, 0.01)
	var n := maxi(1, int(ceil(L / 60.0)))
	var h := 1.3
	var top_w := 1.6
	var foot := 3.2
	var col := Color(0.62, 0.55, 0.42)
	for k in n:
		var p := a + d * L * float(k) / n
		var q := a + d * L * float(k + 1) / n
		var st := cb._st((p + q) * 0.5, "yard")
		# Inner slope (towards the water), top, outer slope.
		var rows := [[-foot * 0.5, 0.0], [-top_w * 0.5, h], [top_w * 0.5, h], [foot * 0.5, 0.0]]
		for r in 3:
			var o0: float = rows[r][0]
			var y0: float = rows[r][1]
			var o1: float = rows[r + 1][0]
			var y1: float = rows[r + 1][1]
			var pa := p + outward * o0
			var pb := p + outward * o1
			var qa := q + outward * o0
			var qb := q + outward * o1
			var nrm := Vector3(outward.x * (y0 - y1), absf(o1 - o0), outward.y * (y0 - y1)).normalized()
			MeshUtil.tri(st, Vector3(pa.x, y0 + CityBuilder.GROUND_Y, pa.y), Vector3(qa.x, y0 + CityBuilder.GROUND_Y, qa.y),
					Vector3(qb.x, y1 + CityBuilder.GROUND_Y, qb.y), nrm, 4.0, col)
			MeshUtil.tri(st, Vector3(pa.x, y0 + CityBuilder.GROUND_Y, pa.y), Vector3(qb.x, y1 + CityBuilder.GROUND_Y, qb.y),
					Vector3(pb.x, y1 + CityBuilder.GROUND_Y, pb.y), nrm, 4.0, col)
		cb._collide((p + q) * 0.5, cb._box_tris((p + q) * 0.5, d, p.distance_to(q) * 0.5, 0.9, 0.0, h))


func _poly_chunked(q: PackedVector2Array, key: String, y: float, col: Color, p0: Vector2, p1: Vector2) -> void:
	# Long thin quads in pieces so each piece lies in its chunk.
	var n := maxi(1, int(ceil(p0.distance_to(p1) / 80.0)))
	for k in n:
		var f0 := float(k) / n
		var f1 := float(k + 1) / n
		var piece := PackedVector2Array([q[0].lerp(q[1], f0), q[0].lerp(q[1], f1), q[3].lerp(q[2], f1), q[3].lerp(q[2], f0)])
		MeshUtil.add_polygon(cb._st((piece[0] + piece[2]) * 0.5, key), piece, y, 4.0, col)


# ------------------------------------------------------------------ places
## The stationary YPX post at the town's edge: a two-storey post with a glass
## upper floor, a pull-in bay for the stopped cars, barrier arms, lamps, and
## the inspectors.
func _post(s: float, side: int) -> void:
	var road_d := dir_at(s)
	var nrm := Vector2(-road_d.y, road_d.x) * side
	# The bay: asphalt beside the shoulder, 90 m long, 4.5 m wide.
	_strip("asphalt", s - 55.0, s + 55.0, EDGE * side, (EDGE + 4.5) * side, -0.004, Color(0.96, 0.96, 0.97), 18.0)
	_strip("paint", s - 50.0, s + 50.0, (EDGE + 0.05) * side, (EDGE + 0.2) * side, CityBuilder.PAINT_Y - 0.004,
			Color.WHITE, 12.0)
	# Forecourt: paving from the bay to the building.
	_strip("pave", s - 30.0, s + 30.0, (EDGE + 4.5) * side, (EDGE + 22.0) * side, CityBuilder.GROUND_Y + 0.02,
			CityBuilder.WALK_COL, 15.0)
	var c := at(s, (EDGE + 15.5) * side)
	var bb := _bb(c)
	var fp := BlockBuilder.rect(c, road_d, 6.0, 4.0)
	var white := BlockBuilder._c(Color(0.93, 0.93, 0.92), BlockBuilder.PLAIN)
	var blue := BlockBuilder._c(Color(0.13, 0.27, 0.52), BlockBuilder.PLAIN)
	bb.walls_round(fp, CityBuilder.GROUND_Y, 3.3, BlockBuilder._c(Color(0.9, 0.9, 0.88), BlockBuilder.SHOP))
	bb.walls_round(fp, 3.3, 3.75, blue)
	# The glass watch floor, wider, with a flat roof and a blue fascia.
	var up := BlockBuilder.rect(c, road_d, 5.0, 3.6)
	bb.walls_round(up, 3.75, 6.3, BlockBuilder._c(Color(0.45, 0.6, 0.66), BlockBuilder.GLASS))
	var roof := BlockBuilder.rect(c, road_d, 6.6, 4.6)
	bb.walls_round(roof, 6.3, 6.85, blue)
	bb.flat_top(roof, 6.85, white)
	bb.flat_top(fp, 3.75, white)
	cb._collect(bb)
	cb._collide(c, cb._box_tris(c, road_d, 6.0, 4.0, 0.0, 6.8))
	# The post's name board on the roof edge, facing the road.
	signs.append({"code": "ypx-post", "p": c - nrm * 4.75, "t": nrm, "plates": [], "h": 6.55, "size": 3.6,
			"bare": true})
	# Barrier arms either end of the bay (up), striped red and white.
	for k: float in [-1.0, 1.0]:
		var bp := at(s + k * 62.0, (EDGE + 1.0) * side)
		_box(bp, road_d, 0.25, 0.25, CityBuilder.GROUND_Y, 1.1, Color(0.85, 0.85, 0.83), Color(0.85, 0.15, 0.12))
		var tip := bp + Vector2(0, 0)
		var st := cb._st(bp, "metal")
		for j in 6:
			var y0 := 1.1 + j * 0.62
			ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(tip.x, y0, tip.y), 0.07, 0.07, 0.62, 5,
					Color(0.85, 0.12, 0.1) if j % 2 == 0 else Color(0.95, 0.95, 0.95))
	# Lamps over the bay.
	for k: float in [-0.5, 0.5]:
		var lp := at(s + k * 60.0, (EDGE + 5.2) * side)
		var st := cb._st(lp, "metal")
		ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(lp.x, CityBuilder.GROUND_Y, lp.y), 0.12, 0.08, 8.6, 6,
				Color(0.5, 0.52, 0.55))
		var head := lp - nrm * 1.9
		cb._slab(st, (lp + head) * 0.5, -nrm, 0.95, 0.05, 8.5, 8.6, Color(0.5, 0.52, 0.55))
		cb._slab(st, head, -nrm, 0.38, 0.17, 8.46, 8.65, Color(0.3, 0.31, 0.33))
		cb.lamp_heads.append([Vector3(head.x, 8.44, head.y), -nrm])
	# The inspectors: one by the bay with the baton, one at the door.
	people.append({"p": Vector3(at(s - 8.0, (EDGE + 2.2) * side).x, 0.0, at(s - 8.0, (EDGE + 2.2) * side).y),
			"yaw": atan2(nrm.x, nrm.y), "kind": "inspector", "anim": "signal"})
	var door := c - nrm * 4.4
	people.append({"p": Vector3(door.x, 0.0, door.y), "yaw": atan2(-nrm.x, -nrm.y), "kind": "inspector",
			"anim": "idle"})
	# Signs: 40 before the post both ways, "NAZORAT" for the inbound side, and
	# the town's boards.
	var zone: Array = net.region.get("post_zone", [s - 180.0, s + 180.0])
	_sign("3.24-40", float(zone[0]) + 5.0, 1)
	_sign("3.24-40", float(zone[1]) - 5.0, -1, ["3.17.3"])
	_sign("3.24-100", float(zone[1]) + 30.0, 1)
	_sign("3.24-70", float(zone[0]) - 30.0, -1)
	var lim := float(net.region.get("city_limit", 300.0))
	_sign("5.24-navkent", lim, 1, [], 2.0, 1.4)
	_sign("5.23-navkent", lim, -1, [], 2.0, 1.4)
	_sign("6.10-tolzor", lim + 220.0, 1, [], 2.6, 1.6)


## A methane filling station: canopy on pillars, pumps, the operator's
## building, gas tanks, the price pylon, and the queue of cars waiting.
func _metan(s: float, side: int) -> void:
	var road_d := dir_at(s)
	var nrm := Vector2(-road_d.y, road_d.x) * side
	_strip("asphalt", s - 50.0, s + 50.0, EDGE * side, (EDGE + 5.0) * side, -0.004, Color(0.96, 0.96, 0.97), 15.0)
	_strip("pave", s - 46.0, s + 46.0, (EDGE + 5.0) * side, (EDGE + 34.0) * side, CityBuilder.GROUND_Y + 0.02,
			Color(0.74, 0.72, 0.69), 15.0)
	var cc := at(s, (EDGE + 15.0) * side)
	var bb := _bb(cc)
	var white := BlockBuilder._c(Color(0.94, 0.94, 0.93), BlockBuilder.PLAIN)
	var green := BlockBuilder._c(Color(0.1, 0.48, 0.32), BlockBuilder.PLAIN)
	# Canopy: a slab on six pillars.
	var canopy := BlockBuilder.rect(cc, road_d, 14.0, 7.0)
	bb.walls_round(canopy, 5.4, 6.3, green)
	bb.flat_top(canopy, 6.3, white)
	# Its underside.
	var under := canopy.duplicate()
	under.reverse()
	bb.flat_top(under, 5.4, white)
	for i in 3:
		for j in 2:
			var pc := cc + road_d * (-10.0 + i * 10.0) + nrm * (-4.0 + j * 8.0)
			bb.box(BlockBuilder.rect(pc, road_d, 0.25, 0.25), CityBuilder.GROUND_Y, 5.4, white, white)
			cb._collide(pc, cb._box_tris(pc, road_d, 0.25, 0.25, 0.0, 5.4))
	# Pumps on islands.
	for i in 3:
		var pc := cc + road_d * (-10.0 + i * 10.0)
		bb.box(BlockBuilder.rect(pc, road_d, 2.2, 0.6), CityBuilder.GROUND_Y, 0.2, white, white)
		bb.box(BlockBuilder.rect(pc, road_d, 0.45, 0.3), 0.2, 1.9, green, white)
		cb._collide(pc, cb._box_tris(pc, road_d, 2.2, 0.6, 0.0, 1.9))
	# The operator's building and the gas tanks behind.
	var hc := at(s + 6.0, (EDGE + 29.0) * side)
	bb.walls_round(BlockBuilder.rect(hc, road_d, 6.0, 3.5), CityBuilder.GROUND_Y, 3.4,
			BlockBuilder._c(Color(0.92, 0.9, 0.86), BlockBuilder.SHOP))
	bb.flat_top(BlockBuilder.rect(hc, road_d, 6.4, 3.9), 3.5, green)
	cb._collide(hc, cb._box_tris(hc, road_d, 6.0, 3.5, 0.0, 3.4))
	for k in 2:
		var tc := at(s - 22.0 + k * 4.0, (EDGE + 30.0) * side)
		var st := cb._st(tc, "metal")
		var axis := Vector3(nrm.x, 0, nrm.y)
		ProcGeo.cylinder(st, Transform3D(Basis(axis.cross(Vector3.UP).normalized(), axis, Vector3.UP), Vector3.ZERO),
				Vector3(tc.x, 1.2, tc.y) - axis * 4.0, 1.0, 1.0, 8.0, 10, Color(0.93, 0.93, 0.92))
		cb._collide(tc, cb._box_tris(tc, nrm, 4.0, 1.0, 0.0, 2.2))
	cb._collect(bb)
	# The price pylon by the road.
	signs.append({"code": "metan-board", "p": at(s - 44.0, (EDGE + 3.0) * side), "t": -road_d * side,
			"plates": [], "h": 4.2, "size": 2.4, "pylon": true})
	# Cars queueing for gas (static, parked models).
	cb.parked.append({"p": at(s - 30.0, (EDGE + 8.0) * side), "dir": road_d * float(-side)})
	cb.parked.append({"p": at(s - 24.5, (EDGE + 8.0) * side), "dir": road_d * float(-side)})
	cb.parked.append({"p": at(s - 10.0, (EDGE + 12.6) * side), "dir": road_d * float(-side)})
	cb.parked.append({"p": at(s + 0.0, (EDGE + 17.4) * side), "dir": road_d * float(-side)})
	cb.lamp_heads.append([Vector3(cc.x, 5.3, cc.y), nrm])


func _bus_stop(s: float, side: int) -> void:
	var road_d := dir_at(s)
	var nrm := Vector2(-road_d.y, road_d.x) * side
	# The bus bay.
	_strip("asphalt", s - 15.0, s + 15.0, EDGE * side, (EDGE + 3.0) * side, -0.004, Color(0.96, 0.96, 0.97), 10.0)
	var c := at(s, (EDGE + 4.6) * side)
	var bb := _bb(c)
	var tile := BlockBuilder._c([Color(0.16, 0.42, 0.62), Color(0.12, 0.5, 0.48), Color(0.62, 0.22, 0.18)][
			rng.randi() % 3], BlockBuilder.TILE)
	var white := BlockBuilder._c(Color(0.9, 0.89, 0.86), BlockBuilder.PLAIN)
	# Back wall (mosaic tiles), two side walls, a roof slab, a bench.
	var back := c + nrm * 1.1
	bb.box(BlockBuilder.rect(back, road_d, 3.2, 0.12), CityBuilder.GROUND_Y, 2.6, tile, white)
	for k: float in [-1.0, 1.0]:
		bb.box(BlockBuilder.rect(c + road_d * 3.1 * k + nrm * 0.3, nrm, 0.85, 0.1), CityBuilder.GROUND_Y, 2.6, tile,
				white)
	bb.box(BlockBuilder.rect(c + nrm * 0.1, road_d, 3.6, 1.5), 2.6, 2.8, white, white)
	bb.box(BlockBuilder.rect(c + nrm * 0.6, road_d, 2.4, 0.25), 0.4, 0.48, white, white)
	cb._collect(bb)
	cb._collide(back, cb._box_tris(back, road_d, 3.2, 0.12, 0.0, 2.6))
	# Somebody waiting.
	var n := rng.randi_range(0, 3)
	for k in n:
		var pp := c + road_d * rng.randf_range(-2.4, 2.4) - nrm * rng.randf_range(-0.2, 0.9)
		people.append({"p": Vector3(pp.x, 0.0, pp.y), "yaw": atan2(-nrm.x, -nrm.y) + rng.randf_range(-0.6, 0.6),
				"kind": "villager", "anim": "idle"})
	_sign("5.16.1", s - 12.0, side, [], 2.2, 0.6, EDGE + 3.4)


## A fixed speed camera: on both sides of the road a pole with an arm over
## the shoulder and the camera facing the oncoming traffic; the limit and
## "photo-video control" plates 250 m before it, each way.
func _radar(s: float) -> void:
	var lim := limit_at(s)
	radars.append({"s": s, "p": point_at(s), "limit": lim, "name": "%.1f-km" % (s / 1000.0)})
	for dir: int in [1, -1]:
		var road_d := dir_at(s)
		var nrm := Vector2(-road_d.y, road_d.x) * dir
		var base := at(s, (EDGE + 1.2) * dir)
		var st := cb._st(base, "metal")
		var grey := Color(0.58, 0.6, 0.62)
		ProcGeo.cylinder(st, Transform3D.IDENTITY, Vector3(base.x, CityBuilder.GROUND_Y, base.y), 0.13, 0.1, 6.2, 6, grey)
		var head := base - nrm * 1.6
		cb._slab(st, (base + head) * 0.5, -nrm, 0.85, 0.06, 6.0, 6.12, grey)
		# The camera housing, looking back along the road at the cars coming.
		var cam := head - road_d * dir * 0.1
		cb._slab(st, cam, road_d, 0.34, 0.17, 5.55, 5.92, Color(0.92, 0.92, 0.9))
		cb._slab(st, cam - road_d * dir * 0.36, road_d, 0.04, 0.14, 5.6, 5.86, Color(0.08, 0.08, 0.1))
		# A solar panel on top of the pole.
		cb._slab(st, base, road_d, 0.5, 0.35, 6.3, 6.36, Color(0.12, 0.16, 0.26))
		cb._collide(base, cb._box_tris(base, road_d, 0.15, 0.15, 0.0, 3.0))
		_sign("3.24-%d" % lim, s - 250.0 * dir, dir, ["8.23"])


# ------------------------------------------------------------------ signs
func _town_signs() -> void:
	for v in _villages:
		var key := str(v["key"])
		var s0 := float(v["s0"])
		var s1 := float(v["s1"])
		_sign("5.23-" + key, s0, 1, [], 2.0, 1.4)
		_sign("5.24-" + key, s1, 1, [], 2.0, 1.4)
		_sign("5.23-" + key, s1, -1, [], 2.0, 1.4)
		_sign("5.24-" + key, s0, -1, [], 2.0, 1.4)
	var town: Dictionary = net.region.get("town", {})
	if not town.is_empty():
		_sign("5.23-tolzor", length - 230.0, 1, [], 2.0, 1.4)
		_sign("5.24-tolzor", length - 230.0, -1, [], 2.0, 1.4)
		_sign("6.10-navkent", length - 420.0, -1, [], 2.6, 1.6)
