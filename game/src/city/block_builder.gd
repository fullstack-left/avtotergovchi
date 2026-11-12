class_name BlockBuilder
extends RefCounted
## Fills one block of the town (the land inside a kerb loop) with what
## Navkent's old town has there:
##   * on an avenue frontage: two- to five-storey buildings with shops on the
##     ground floor, flat roofs behind a parapet;
##   * on a street or lane (mahalla): a continuous courtyard wall along the
##     building line with a metal gate per household and the house behind it
##     (one or two floors, a corrugated metal roof); now and then the house
##     itself stands on the street; fruit trees in the yards; the depth of a
##     big block holds more houses;
##   * a landmark block instead: the bazaar (hall, dome, stalls on a paved
##     square), a park, the school, the mosque.
## Everything goes into the facade material's SurfaceTool (vertex colour =
## colour + style, see city_facade.gdshader); solids are returned for the
## collision.

const HOUSE := 0.05
const WALL := 0.15
const GATE := 0.25
const SHOP := 0.35
const PANEL := 0.45
const ROOF := 0.55
const PLAIN := 0.65
const GLASS := 0.75
const TILE := 0.85
const FABRIC := 0.95

const LOT_Y := 0.15 # the yards are at sidewalk height (base_y, unless the caller says otherwise)
const WALL_H := 2.4
const WALL_T := 0.3

## Plaster and paint of the old town.
const PLASTER := [Color(0.86, 0.82, 0.72), Color(0.9, 0.87, 0.8), Color(0.8, 0.74, 0.62), Color(0.92, 0.9, 0.86),
		Color(0.78, 0.7, 0.58), Color(0.84, 0.8, 0.74)]
const BRICK := [Color(0.64, 0.42, 0.3), Color(0.7, 0.5, 0.36)]
const GATES := [Color(0.16, 0.36, 0.52), Color(0.18, 0.42, 0.24), Color(0.55, 0.16, 0.12), Color(0.24, 0.24, 0.26),
		Color(0.72, 0.6, 0.18), Color(0.42, 0.26, 0.5)]
const ROOFS := [Color(0.3, 0.52, 0.36), Color(0.62, 0.64, 0.66), Color(0.55, 0.2, 0.16), Color(0.24, 0.38, 0.55),
		Color(0.7, 0.71, 0.72)]
const FACADES := [Color(0.9, 0.86, 0.76), Color(0.82, 0.72, 0.6), Color(0.94, 0.92, 0.88), Color(0.76, 0.62, 0.5),
		Color(0.86, 0.8, 0.7), Color(0.7, 0.76, 0.8)]

var st: SurfaceTool # facade material (the current chunk's)
## Returns the facade SurfaceTool of the chunk a point lies in (each
## building goes into the chunk it stands in); unset: everything into `st`.
var st_for: Callable
## Ground level of the lot: sidewalk height in a block, the land's outside.
var base_y := LOT_Y
## Phones: fewer households in the depth of the blocks.
var lite := false
var rng: RandomNumberGenerator
## Collision: [footprint PackedVector2Array, top y] and thin walls [a, b, top y].
var solids: Array = []
var walls: Array = []
## Trees to plant: kind -> Array[Vector3].
var trees := {}
## Footprints placed in the current block (overlap test).
var _taken: Array[PackedVector2Array] = []


func _init(p_st: SurfaceTool, p_rng: RandomNumberGenerator) -> void:
	st = p_st
	rng = p_rng
	for k in TreeKit.KINDS:
		trees[k] = []


## Picks the chunk's SurfaceTool for what is built next at p.
func _at(p: Vector2) -> void:
	if st_for.is_valid():
		st = st_for.call(p)


static func _c(col: Color, style: float) -> Color:
	return Color(col.r, col.g, col.b, style)


func _pick(arr: Array) -> Color:
	return arr[rng.randi() % arr.size()]


# ------------------------------------------------------------------ primitives
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	MeshUtil.tri(st, a, b, c, n, 4.0, col)
	MeshUtil.tri(st, a, c, d, n, 4.0, col)


## Vertical walls round a footprint (any winding), outward normals.
func walls_round(fp: PackedVector2Array, y0: float, y1: float, col: Color) -> void:
	var ctr := Vector2.ZERO
	for p in fp:
		ctr += p
	ctr /= fp.size()
	for i in fp.size():
		var p := fp[i]
		var q := fp[(i + 1) % fp.size()]
		var d := (q - p).normalized()
		var n := Vector2(d.y, -d.x)
		if n.dot((p + q) * 0.5 - ctr) < 0.0:
			n = -n
		_quad(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y),
				Vector3(n.x, 0, n.y), col)


func flat_top(fp: PackedVector2Array, y: float, col: Color) -> void:
	MeshUtil.add_polygon(st, fp, y, 4.0, col)


## Box on a rectangle given by its centre, axis (unit, along the frontage),
## half sizes (along, across), from y0 to y1, with a flat top.
static func rect(c: Vector2, axis: Vector2, half_a: float, half_b: float) -> PackedVector2Array:
	var nrm := Vector2(-axis.y, axis.x)
	return PackedVector2Array([c - axis * half_a - nrm * half_b, c + axis * half_a - nrm * half_b,
			c + axis * half_a + nrm * half_b, c - axis * half_a + nrm * half_b])


## Gable roof over a rectangle footprint [p0 p1 p2 p3] (p0->p1 along the
## ridge), eaves at y, ridge `rise` higher, `over` metres of overhang.
func gable(fp: PackedVector2Array, y: float, rise: float, over: float, roof: Color, gable_col: Color) -> void:
	var ax := (fp[1] - fp[0]).normalized()
	var ac := (fp[3] - fp[0]).normalized()
	var a0 := fp[0] - ax * over - ac * over
	var a1 := fp[1] + ax * over - ac * over
	var b0 := fp[3] - ax * over + ac * over
	var b1 := fp[2] + ax * over + ac * over
	var m0 := (fp[0] + fp[3]) * 0.5 - ax * over
	var m1 := (fp[1] + fp[2]) * 0.5 + ax * over
	var yr := y + rise
	var ye := y - over * rise / maxf(fp[0].distance_to(fp[3]) * 0.5, 0.1)
	var A0 := Vector3(a0.x, ye, a0.y)
	var A1 := Vector3(a1.x, ye, a1.y)
	var B0 := Vector3(b0.x, ye, b0.y)
	var B1 := Vector3(b1.x, ye, b1.y)
	var M0 := Vector3(m0.x, yr, m0.y)
	var M1 := Vector3(m1.x, yr, m1.y)
	var rc := _c(roof, ROOF)
	var n1 := (A1 - A0).cross(M0 - A0).normalized()
	if n1.y < 0.0:
		n1 = -n1
	_quad(A0, A1, M1, M0, n1, rc)
	var n2 := (B1 - B0).cross(M0 - B0).normalized()
	if n2.y < 0.0:
		n2 = -n2
	_quad(B0, B1, M1, M0, n2, rc)
	# Undersides of the overhang (seen from the street), plain dark.
	var under := _c(roof.darkened(0.55), PLAIN)
	_quad(A0, A1, M1, M0, -n1, under)
	_quad(B0, B1, M1, M0, -n2, under)
	# Gable triangles on the walls' plane.
	var g := _c(gable_col, HOUSE)
	for end in [[fp[0], fp[3], -ax], [fp[1], fp[2], ax]]:
		var p: Vector2 = end[0]
		var q: Vector2 = end[1]
		var dn: Vector2 = end[2]
		var mid := (p + q) * 0.5
		MeshUtil.tri(st, Vector3(p.x, y, p.y), Vector3(q.x, y, q.y), Vector3(mid.x, yr - 0.05, mid.y),
				Vector3(dn.x, 0, dn.y), 4.0, g)


func dome(c: Vector2, y: float, r: float, col: Color, seg := 16, rings := 6) -> void:
	var tc := _c(col, TILE)
	for j in rings:
		var a0 := PI * 0.5 * j / rings
		var a1 := PI * 0.5 * (j + 1) / rings
		for i in seg:
			var b0 := TAU * i / seg
			var b1 := TAU * (i + 1) / seg
			var p := func(a: float, b: float) -> Vector3:
				return Vector3(c.x + cos(b) * cos(a) * r, y + sin(a) * r * 1.15, c.y + sin(b) * cos(a) * r)
			var v00: Vector3 = p.call(a0, b0)
			var v01: Vector3 = p.call(a0, b1)
			var v10: Vector3 = p.call(a1, b0)
			var v11: Vector3 = p.call(a1, b1)
			var n := ((v00 + v01 + v10 + v11) * 0.25 - Vector3(c.x, y, c.y)).normalized()
			MeshUtil.tri(st, v00, v01, v11, n, 4.0, tc)
			if j < rings - 1:
				MeshUtil.tri(st, v00, v11, v10, n, 4.0, tc)


func cylinder(c: Vector2, y0: float, y1: float, r0: float, r1: float, col: Color, seg := 12) -> void:
	for i in seg:
		var b0 := TAU * i / seg
		var b1 := TAU * (i + 1) / seg
		var d0 := Vector2(cos(b0), sin(b0))
		var d1 := Vector2(cos(b1), sin(b1))
		var n := Vector3(cos((b0 + b1) * 0.5), 0, sin((b0 + b1) * 0.5))
		_quad(Vector3(c.x + d0.x * r0, y0, c.y + d0.y * r0), Vector3(c.x + d1.x * r0, y0, c.y + d1.y * r0),
				Vector3(c.x + d1.x * r1, y1, c.y + d1.y * r1), Vector3(c.x + d0.x * r1, y1, c.y + d0.y * r1), n, col)


func box(fp: PackedVector2Array, y0: float, y1: float, col: Color, top: Color) -> void:
	walls_round(fp, y0, y1, col)
	flat_top(fp, y1, top)


# ------------------------------------------------------------------ placement
func _fits(fp: PackedVector2Array, lot: PackedVector2Array, outer: bool) -> bool:
	for p in fp:
		var inside := Geometry2D.is_point_in_polygon(p, lot)
		if inside == outer:
			return false
	for t in _taken:
		if not Geometry2D.intersect_polygons(fp, t).is_empty():
			return false
	return true


func _take(fp: PackedVector2Array, top: float) -> void:
	_taken.append(fp)
	solids.append([fp, top])


## A household: house behind the wall, or (on_street) the house on the line.
func _house(front_mid: Vector2, axis: Vector2, inward: Vector2, width: float, lot: PackedVector2Array,
		outer: bool, on_street: bool) -> bool:
	_at(front_mid)
	var depth := rng.randf_range(7.0, 9.5)
	var setback := 0.25 if on_street else rng.randf_range(3.5, 6.5)
	var floors := 2 if rng.randf() < 0.32 else 1
	for attempt in 3:
		var w := width * (1.0 - attempt * 0.18)
		var c := front_mid + inward * (setback + depth * 0.5)
		var fp := rect(c, axis, w * 0.5, depth * 0.5)
		# rect()'s second axis is the ccw normal of axis: make p0->p1 the front.
		if not _fits(fp, lot, outer):
			continue
		var top := base_y + floors * 3.1
		var col := _c(_pick(PLASTER) if rng.randf() < 0.8 else _pick(BRICK), HOUSE)
		walls_round(fp, base_y, top, col)
		gable(fp, top, rng.randf_range(1.0, 1.8), 0.5, _pick(ROOFS), Color(col.r, col.g, col.b))
		_take(fp, top + 1.5)
		# An ayvon (veranda) on the yard side of some houses.
		if not on_street and rng.randf() < 0.45:
			var vc := c + inward * (depth * 0.5 + 1.2)
			var vfp := rect(vc, axis, w * 0.35, 1.2)
			if _fits(vfp, lot, outer):
				for k: float in [-1.0, 1.0]:
					var pc := vc + axis * (w * 0.35 - 0.2) * k + inward * 0.9
					box(rect(pc, axis, 0.12, 0.12), base_y, base_y + 2.7, _c(Color(0.55, 0.42, 0.3), PLAIN),
							_c(Color(0.55, 0.42, 0.3), PLAIN))
				flat_top(vfp, base_y + 2.8, _c(_pick(ROOFS), ROOF))
		return true
	return false


## A shop building on an avenue frontage.
func _shop(front_mid: Vector2, axis: Vector2, inward: Vector2, width: float, lot: PackedVector2Array,
		outer: bool, corner: bool) -> bool:
	_at(front_mid)
	var depth := rng.randf_range(12.0, 16.0)
	var floors := rng.randi_range(2, 4) + (1 if corner else 0)
	for attempt in 3:
		var w := width * (1.0 - attempt * 0.15)
		var c := front_mid + inward * (0.4 + depth * 0.5)
		var fp := rect(c, axis, w * 0.5, depth * 0.5)
		if not _fits(fp, lot, outer):
			continue
		var top := base_y + 4.1 + (floors - 1) * 3.1
		var col := _pick(FACADES)
		walls_round(fp, base_y, top, _c(col, SHOP))
		flat_top(fp, top, _c(col.darkened(0.45), PLAIN))
		# Parapet: a low ring at the roof edge.
		var inner := PackedVector2Array()
		var ctr := c
		for p in fp:
			inner.append(p + (ctr - p).normalized() * 0.35)
		walls_round(fp, top, top + 0.8, _c(col.darkened(0.08), PLAIN))
		walls_round(inner, top, top + 0.8, _c(col.darkened(0.3), PLAIN))
		if rng.randf() < 0.5:
			# A roof box (stair / lift housing) and a satellite dish's mast.
			box(rect(c + axis * rng.randf_range(-w * 0.25, w * 0.25), axis, 1.8, 1.6), top, top + 2.4,
					_c(col.darkened(0.15), PLAIN), _c(col.darkened(0.45), PLAIN))
		_take(fp, top + 1.0)
		return true
	return false


## Courtyard wall from a to b along the building line, inward of it.
func wall_piece(a: Vector2, b: Vector2, inward: Vector2, col: Color, h := WALL_H) -> void:
	if a.distance_to(b) < 0.2:
		return
	_at(a)
	var fp := PackedVector2Array([a, b, b + inward * WALL_T, a + inward * WALL_T])
	walls_round(fp, base_y, base_y + h, _c(col, WALL))
	flat_top(fp, base_y + h, _c(col.darkened(0.25), PLAIN))
	walls.append([a + inward * WALL_T * 0.5, b + inward * WALL_T * 0.5, base_y + h])


func gate(a: Vector2, b: Vector2, inward: Vector2, col: Color) -> void:
	_at(a)
	var fp := PackedVector2Array([a, b, b + inward * 0.12, a + inward * 0.12])
	walls_round(fp, base_y, base_y + 2.6, _c(col, GATE))
	flat_top(fp, base_y + 2.6, _c(col.darkened(0.4), PLAIN))
	# Pillars either side.
	var axis := (b - a).normalized()
	for p in [a, b]:
		box(rect(p + inward * 0.15, axis, 0.25, 0.25), base_y, base_y + 2.9, _c(Color(0.82, 0.8, 0.76), PLAIN),
				_c(Color(0.6, 0.58, 0.55), PLAIN))
	walls.append([a, b, base_y + 2.6])


# ------------------------------------------------------------------ blocks
## Fills a block. `lot`: building line loop (interior on its ccw side; for
## the outer land the loop is clockwise and "inside" is outside it); `kinds`:
## per lot segment the frontage ("commercial", "mahalla" or "" on a corner);
## `landmark`: "" or bazaar / park / school / mosque.
func fill(lot: PackedVector2Array, kinds: Array, outer: bool, landmark: String) -> void:
	_taken.clear()
	match landmark:
		"bazaar":
			_bazaar(lot)
			return
		"park":
			_park(lot)
			return
		"school":
			_school(lot)
			return
		"mosque":
			_mosque(lot)
	var n := lot.size()
	var wall_col := _pick(PLASTER)
	for i in n:
		var a := lot[i]
		var b := lot[(i + 1) % n]
		var seg := a.distance_to(b)
		if seg < 0.05:
			continue
		var axis := (b - a) / seg
		var inward := Vector2(-axis.y, axis.x) # the lot is on the ccw side
		var kind: String = kinds[i]
		if kind == "none":
			continue # left open (the river promenade)
		if kind == "" or seg < 9.0:
			if kind != "commercial":
				wall_piece(a, b, inward, wall_col)
			continue
		# Units along this stretch of frontage.
		var cur := 0.0
		var free_from := 0.0 # where the wall still has to start
		while cur < seg - 4.0:
			var unit := rng.randf_range(14.0, 26.0) if kind == "commercial" else rng.randf_range(12.0, 19.0)
			unit = minf(unit, seg - cur)
			if unit < 8.0:
				break
			var mid := a + axis * (cur + unit * 0.5)
			if kind == "commercial":
				var corner := cur < 1.0 or cur + unit > seg - 1.0
				if not _shop(mid, axis, inward, unit - 0.6, lot, outer, corner):
					wall_piece(a + axis * cur, a + axis * (cur + unit), inward, wall_col)
			else:
				var on_street := rng.randf() < 0.22
				if on_street and _house(mid, axis, inward, unit - 1.0, lot, outer, true):
					# Walls on both sides of the street-front house.
					var hw := (unit - 1.0) * 0.5
					wall_piece(a + axis * cur, mid - axis * hw, inward, wall_col)
					wall_piece(mid + axis * hw, a + axis * (cur + unit), inward, wall_col)
				else:
					var gw := 3.2
					var gpos := rng.randf_range(1.5, unit - gw - 1.5)
					var g0 := a + axis * (cur + gpos)
					var g1 := g0 + axis * gw
					wall_piece(a + axis * cur, g0, inward, wall_col)
					gate(g0, g1, inward, _pick(GATES))
					wall_piece(g1, a + axis * (cur + unit), inward, wall_col)
					_house(mid, axis, inward, minf(unit - 2.0, rng.randf_range(9.0, 13.0)), lot, outer, false)
					if rng.randf() < 0.6:
						var yard := mid + inward * rng.randf_range(2.0, 3.0) + axis * rng.randf_range(-unit * 0.35, unit * 0.35)
						(trees["meva"] as Array).append(Vector3(yard.x, base_y, yard.y))
			cur += unit
			free_from = cur
		if free_from < seg - 0.1 and kind != "commercial":
			wall_piece(a + axis * free_from, b, inward, wall_col)
	if not outer:
		_fill_interior(lot)


## The depth of a big block: more households, and fruit trees in the yards.
func _fill_interior(lot: PackedVector2Array) -> void:
	var box2 := Rect2(lot[0], Vector2.ZERO)
	for p in lot:
		box2 = box2.expand(p)
	var step := 24.0 if lite else 17.0
	var x := box2.position.x + step * 0.5
	while x < box2.end.x:
		var z := box2.position.y + step * 0.5
		while z < box2.end.y:
			var p := Vector2(x + rng.randf_range(-3, 3), z + rng.randf_range(-3, 3))
			if Geometry2D.is_point_in_polygon(p, lot) and _clear(p, 6.0):
				# Turn the house to the nearest building line.
				var axis := _nearest_axis(lot, p)
				if rng.randf() < 0.75:
					var w := rng.randf_range(8.5, 12.0)
					var d := rng.randf_range(7.0, 9.0)
					var fp := rect(p, axis, w * 0.5, d * 0.5)
					if _fits(fp, lot, false):
						_at(p)
						var floors := 2 if rng.randf() < 0.25 else 1
						var top := base_y + floors * 3.1
						var col := _c(_pick(PLASTER), HOUSE)
						walls_round(fp, base_y, top, col)
						gable(fp, top, rng.randf_range(1.0, 1.7), 0.5, _pick(ROOFS), Color(col.r, col.g, col.b))
						_take(fp, top + 1.5)
				else:
					var kind := "meva" if rng.randf() < 0.7 else "tut"
					(trees[kind] as Array).append(Vector3(p.x, base_y, p.y))
			z += step
		x += step


func _clear(p: Vector2, r: float) -> bool:
	for t in _taken:
		if Geometry2D.is_point_in_polygon(p, t):
			return false
		for q in t:
			if q.distance_to(p) < r * 0.5:
				return false
	return true


static func _nearest_axis(lot: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2.RIGHT
	var bd := INF
	for i in lot.size():
		var a := lot[i]
		var b := lot[(i + 1) % lot.size()]
		if a.distance_to(b) < 2.0:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = (b - a).normalized()
	return best


static func _centroid(lot: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in lot:
		c += p
	return c / lot.size()


## The longest side's direction (landmarks line up with it).
static func _main_axis(lot: PackedVector2Array) -> Vector2:
	var best := Vector2.RIGHT
	var bl := 0.0
	for i in lot.size():
		var d := lot[(i + 1) % lot.size()] - lot[i]
		if d.length() > bl:
			bl = d.length()
			best = d.normalized()
	return best


# ------------------------------------------------------------------ landmarks
func _bazaar(lot: PackedVector2Array) -> void:
	var c := _centroid(lot)
	_at(c)
	var axis := _main_axis(lot)
	var across := Vector2(-axis.y, axis.x)
	# The covered hall, its dome over the entrance, and the stalls round them.
	var hall := rect(c, axis, 30.0, 13.0)
	if _fits(hall, lot, false):
		var col := Color(0.86, 0.78, 0.62)
		walls_round(hall, base_y, base_y + 8.0, _c(col, SHOP))
		gable(hall, base_y + 8.0, 3.2, 0.6, Color(0.62, 0.64, 0.66), col)
		_take(hall, base_y + 11.0)
		var dc := c - axis * 30.0
		var drum := PackedVector2Array()
		for k in 12:
			var a := TAU * k / 12.0
			drum.append(dc + Vector2(cos(a), sin(a)) * 8.0)
		walls_round(drum, base_y, base_y + 11.0, _c(Color(0.84, 0.74, 0.56), PLAIN))
		cylinder(dc, base_y + 11.0, base_y + 12.6, 8.0, 7.6, _c(Color(0.12, 0.45, 0.62), TILE), 16)
		dome(dc, base_y + 12.6, 7.6, Color(0.1, 0.55, 0.72))
		_take(drum, base_y + 21.0)
	var fabric := [Color(0.85, 0.2, 0.15), Color(0.15, 0.45, 0.75), Color(0.95, 0.75, 0.2), Color(0.2, 0.6, 0.35)]
	for row: float in [-1.0, 1.0]:
		for k in range(-6, 7):
			var p := c + axis * (k * 4.6) + across * row * 21.0
			var fp := rect(p, axis, 2.0, 1.6)
			if not _fits(fp, lot, false):
				continue
			box(fp, base_y, base_y + 1.0, _c(Color(0.5, 0.4, 0.3), PLAIN), _c(Color(0.6, 0.5, 0.35), PLAIN))
			var awning := rect(p, axis, 2.2, 1.9)
			flat_top(awning, base_y + 2.4, _c(fabric[rng.randi() % fabric.size()], FABRIC))
			for q in awning:
				var post := rect(q, axis, 0.04, 0.04)
				walls_round(post, base_y, base_y + 2.4, _c(Color(0.3, 0.3, 0.32), PLAIN))
			_take(fp, base_y + 2.4)
	for k in 10:
		var p := c + axis * rng.randf_range(-40.0, 40.0) + across * rng.randf_range(-30.0, 30.0)
		if Geometry2D.is_point_in_polygon(p, lot) and _clear(p, 5.0):
			(trees["chinor"] as Array).append(Vector3(p.x, base_y, p.y))


func _park(lot: PackedVector2Array) -> void:
	var box2 := Rect2(lot[0], Vector2.ZERO)
	for p in lot:
		box2 = box2.expand(p)
	var c := _centroid(lot)
	_at(c)
	var tries := 0
	var placed := 0
	var area := box2.get_area()
	while placed < int(area / 90.0) and tries < 900:
		tries += 1
		var p := Vector2(rng.randf_range(box2.position.x, box2.end.x), rng.randf_range(box2.position.y, box2.end.y))
		if not Geometry2D.is_point_in_polygon(p, lot):
			continue
		# Keep the cross of paths clear.
		var rel := p - c
		if absf(rel.x) < 4.0 or absf(rel.y) < 4.0:
			continue
		var kind: String = ["chinor", "chinor", "terak", "archa", "tut"][rng.randi() % 5]
		(trees[kind] as Array).append(Vector3(p.x, base_y, p.y))
		placed += 1
	# A low fence round the park.
	var n := lot.size()
	for i in n:
		var a := lot[i]
		var b := lot[(i + 1) % n]
		if a.distance_to(b) < 0.1:
			continue
		var axis := (b - a).normalized()
		wall_piece(a, b, Vector2(-axis.y, axis.x) * 0.4, Color(0.35, 0.38, 0.36), 0.9)
	# A fountain in the middle.
	cylinder(c, base_y, base_y + 0.6, 4.0, 4.0, _c(Color(0.8, 0.78, 0.74), PLAIN), 20)
	cylinder(c, base_y + 0.6, base_y + 2.2, 0.5, 0.3, _c(Color(0.8, 0.78, 0.74), PLAIN), 10)


func _school(lot: PackedVector2Array) -> void:
	var c := _centroid(lot)
	_at(c)
	var axis := _main_axis(lot)
	var across := Vector2(-axis.y, axis.x)
	var main := rect(c - across * 12.0, axis, 26.0, 7.5)
	if _fits(main, lot, false):
		var top := base_y + 3.0 * 3.0
		walls_round(main, base_y, top, _c(Color(0.93, 0.83, 0.55), PANEL))
		flat_top(main, top, _c(Color(0.42, 0.42, 0.44), PLAIN))
		walls_round(main, top, top + 0.6, _c(Color(0.9, 0.9, 0.88), PLAIN))
		_take(main, top + 0.6)
		var wing := rect(c - across * 12.0 + axis * 26.0 + across * 9.0, across, 9.0, 6.0)
		if _fits(wing, lot, false):
			walls_round(wing, base_y, base_y + 6.0, _c(Color(0.93, 0.83, 0.55), PANEL))
			flat_top(wing, base_y + 6.0, _c(Color(0.42, 0.42, 0.44), PLAIN))
			_take(wing, base_y + 6.0)
	# Sports ground: a fenced green pitch.
	var pitch := rect(c + across * 18.0, axis, 18.0, 10.0)
	if _fits(pitch, lot, false):
		flat_top(pitch, base_y + 0.02, _c(Color(0.25, 0.48, 0.2), PLAIN))
		for i in 4:
			var a := pitch[i]
			var b := pitch[(i + 1) % 4]
			var d := (b - a).normalized()
			wall_piece(a, b, Vector2(-d.y, d.x) * -0.1, Color(0.3, 0.45, 0.35), 2.4)
	_fence(lot, Color(0.2, 0.3, 0.25), 1.6)
	for k in 14:
		var p := c + axis * rng.randf_range(-45, 45) + across * rng.randf_range(-35, 35)
		if Geometry2D.is_point_in_polygon(p, lot) and _clear(p, 5.0):
			(trees["terak" if k % 3 == 0 else "chinor"] as Array).append(Vector3(p.x, base_y, p.y))


func _mosque(lot: PackedVector2Array) -> void:
	var c := _centroid(lot)
	_at(c)
	var axis := _main_axis(lot)
	var across := Vector2(-axis.y, axis.x)
	var hall := rect(c, axis, 11.0, 11.0)
	if not _fits(hall, lot, false):
		return
	var stone := Color(0.86, 0.78, 0.64)
	walls_round(hall, base_y, base_y + 9.0, _c(stone, PLAIN))
	flat_top(hall, base_y + 9.0, _c(stone.darkened(0.3), PLAIN))
	cylinder(c, base_y + 9.0, base_y + 11.5, 7.0, 7.0, _c(Color(0.12, 0.42, 0.6), TILE), 16)
	dome(c, base_y + 11.5, 7.0, Color(0.1, 0.52, 0.7))
	# The portal (peshtoq), taller than the hall, on the front.
	var portal := rect(c - across * 12.5, axis, 7.0, 1.6)
	walls_round(portal, base_y, base_y + 14.0, _c(stone, PLAIN))
	flat_top(portal, base_y + 14.0, _c(stone.darkened(0.3), PLAIN))
	var arch := rect(c - across * 14.15, axis, 3.2, 0.05)
	walls_round(arch, base_y, base_y + 9.5, _c(Color(0.08, 0.32, 0.5), TILE))
	_take(hall, base_y + 20.0)
	_take(portal, base_y + 14.0)
	# The minaret.
	var m := c + axis * 17.0 - across * 8.0
	cylinder(m, base_y, base_y + 26.0, 2.2, 1.6, _c(Color(0.8, 0.68, 0.5), PLAIN), 14)
	cylinder(m, base_y + 18.0, base_y + 21.0, 1.85, 1.75, _c(Color(0.1, 0.45, 0.62), TILE), 14)
	cylinder(m, base_y + 26.0, base_y + 28.0, 2.3, 2.3, _c(Color(0.86, 0.78, 0.64), PLAIN), 14)
	dome(m, base_y + 28.0, 1.9, Color(0.1, 0.52, 0.7), 12, 4)
	_take(rect(m, axis, 2.3, 2.3), base_y + 30.0)


func _fence(lot: PackedVector2Array, col: Color, h: float) -> void:
	for i in lot.size():
		var a := lot[i]
		var b := lot[(i + 1) % lot.size()]
		if a.distance_to(b) < 0.1:
			continue
		var axis := (b - a).normalized()
		wall_piece(a, b, Vector2(-axis.y, axis.x) * 0.3, col, h)
