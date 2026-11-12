class_name RoadNetwork
extends RefCounted
## The town's roads as a graph (data/city/<name>.json, written by
## pipeline/city/navkent_map.py) and everything derived from it:
##   * each road's carriageway, and how far it stops short of a junction
##     (its "setback") so the kerb corners can be rounded;
##   * each junction's outline: the asphalt between the roads' ends, with
##     filleted kerb corners (a dead end gets a turning bulb);
##   * the blocks between the roads, as kerb outlines with, per vertex, the
##     sidewalk and ariq widths and the road the frontage faces;
##   * the lanes and the turn paths across the junctions that the traffic
##     drives, with the pairs of turn paths that cross each other.
## Pure data: CityBuilder turns it into meshes, TrafficSystem drives on it,
## the minimap draws it.
##
## Plane coordinates: Vector2(x, z) of the 3D world. For a direction d, the
## "ccw side" is n = Vector2(-d.y, d.x): seen from above that is the driver's
## right, so with right-hand traffic a road's forward lanes lie on its ccw side.

## Cross-sections. half = half the carriageway (lanes * lane_w);
## sidewalk = kerb to the building line; ariq = width of the open channel
## next to the kerb (0: none); radius = kerb corner radius at junctions;
## rank = priority (the higher road has the right of way).
const TYPES := {
	"avenue": {"lanes": 2, "lane_w": 3.5, "sidewalk": 5.5, "ariq": 0.8, "radius": 9.0, "center": "double",
			"speed_kmh": 60.0, "rank": 3, "frontage": "commercial", "trees": 9.0},
	"street": {"lanes": 1, "lane_w": 3.5, "sidewalk": 3.8, "ariq": 0.7, "radius": 7.0, "center": "dashed",
			"speed_kmh": 50.0, "rank": 2, "frontage": "mahalla", "trees": 11.0},
	"lane": {"lanes": 1, "lane_w": 2.75, "sidewalk": 2.0, "ariq": 0.0, "radius": 5.0, "center": "none",
			"speed_kmh": 30.0, "rank": 1, "frontage": "mahalla", "trees": 0.0},
	# Out of town (rural: no kerb, sidewalk or ariq; gravel shoulders; the
	# land beside them is RuralBuilder's). The country road: two lanes each
	# way, double solid centre line, edge lines.
	"trassa": {"lanes": 2, "lane_w": 3.6, "sidewalk": 0.0, "ariq": 0.0, "radius": 14.0, "center": "double",
			"speed_kmh": 100.0, "rank": 4, "frontage": "none", "trees": 0.0, "rural": true, "shoulder": 2.6},
	# A village street off the country road: narrow asphalt, earth shoulders.
	"qishloq": {"lanes": 1, "lane_w": 3.0, "sidewalk": 0.0, "ariq": 0.0, "radius": 8.0, "center": "none",
			"speed_kmh": 40.0, "rank": 1, "frontage": "none", "trees": 0.0, "rural": true, "shoulder": 1.2},
}
## Kerb fillet radius at a bend (a node joining two edges).
const BEND_RADIUS := 28.0
## A dead end widens into a turning bulb of this radius.
const BULB_RADIUS := 7.5
const ARC_STEP := 0.22 # rad between the points of a rounded kerb
## Two directions closer than this (rad) count as one road continuing.
const STRAIGHT_EPS := 0.06

var name := ""
## {id, p: Vector2, signal: bool, out: Array[{edge, dir, half, angle, radius}],
##  corners: Array[PackedVector2Array], poly: PackedVector2Array, rank_max}
var nodes: Array[Dictionary] = []
## {id, a, b, type, spec, name, pa, pb, dir, length, half, s_a, s_b, lanes: [fwd ids], lanes_back: [ids]}
var edges: Array[Dictionary] = []
## Blocks (and, flagged outer, the land outside the network):
## {poly: PackedVector2Array kerb line (interior on the ccw side),
##  sidewalk, ariq: PackedFloat32Array per vertex, edge: PackedInt32Array per
##  vertex (the road the segment from this vertex faces; -1 on a corner),
##  area, outer: bool}
var blocks: Array[Dictionary] = []
## {id, edge, forward, index, from_node, to_node, pts, length, speed, next: Array[int] (connectors)}
var lanes: Array[Dictionary] = []
## {id, node, from_lane, to_lane, pts, length, turn, conflicts: Array[int], speed}
var connectors: Array[Dictionary] = []
var landmarks: Array = []
var river := {}
## Bounding rects of the map's zones ("navkent", "rural", "tolzor").
var zones := {}
## The country road's data (pipeline/city/region_map.py "region"), or {}.
var region := {}
## Lane ids by LANE_CELL square (spawning, nearest_lane).
const LANE_CELL := 100.0
var _lane_grid := {}
var _rline := PackedVector2Array()
var _rcum := PackedFloat32Array()
var spawn_pos := Vector2.ZERO
var spawn_dir := Vector2.RIGHT
var bounds := Rect2()


static func load_file(path: String) -> RoadNetwork:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("city: cannot open %s" % path)
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("city: bad json %s" % path)
		return null
	var net := RoadNetwork.new()
	net._load(data)
	return net


func _load(data: Dictionary) -> void:
	name = str(data.get("name", ""))
	for n in data["nodes"]:
		var p := Vector2(float(n["p"][0]), float(n["p"][1]))
		nodes.append({"id": int(n["id"]), "p": p, "signal": bool(n.get("signal", false)), "out": [],
				"corners": [], "poly": PackedVector2Array(), "rank_max": 0})
		bounds = Rect2(p, Vector2.ZERO) if nodes.size() == 1 else bounds.expand(p)
	for e in data["edges"]:
		var spec: Dictionary = TYPES.get(str(e["type"]), TYPES["street"])
		if e.has("limit"):
			# A limit of its own (a village on the country road, the post's zone).
			spec = spec.duplicate()
			spec["speed_kmh"] = float(e["limit"])
		var a := int(e["a"])
		var b := int(e["b"])
		var pa: Vector2 = nodes[a]["p"]
		var pb: Vector2 = nodes[b]["p"]
		edges.append({"id": edges.size(), "a": a, "b": b, "type": str(e["type"]), "spec": spec,
				"name": str(e.get("name", "")), "pa": pa, "pb": pb, "dir": (pb - pa).normalized(),
				"length": pa.distance_to(pb), "half": float(spec["lanes"]) * float(spec["lane_w"]),
				"s_a": 0.0, "s_b": 0.0, "lanes": [], "lanes_back": []})
	landmarks = data.get("landmarks", [])
	river = data.get("river", {})
	region = data.get("region", {})
	for p in region.get("line", []):
		_rline.append(Vector2(float(p[0]), float(p[1])))
	for i in _rline.size():
		_rcum.append(0.0 if i == 0 else _rcum[i - 1] + _rline[i - 1].distance_to(_rline[i]))
	var zd: Dictionary = data.get("zones", {})
	for z in zd:
		var r: Array = zd[z]
		zones[z] = Rect2(Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])))
	var sp: Dictionary = data.get("spawn", {})
	if sp.has("p"):
		spawn_pos = Vector2(float(sp["p"][0]), float(sp["p"][1]))
		var h := deg_to_rad(float(sp.get("heading", 0.0)))
		spawn_dir = Vector2(cos(h), sin(h))
	for e in edges:
		for end in ["a", "b"]:
			var n: Dictionary = nodes[e[end]]
			var d: Vector2 = e["dir"] if end == "a" else -e["dir"]
			n["out"].append({"edge": e["id"], "dir": d, "half": e["half"], "angle": d.angle(),
					"radius": float(e["spec"]["radius"]), "rank": int(e["spec"]["rank"])})
			n["rank_max"] = maxi(int(n["rank_max"]), int(e["spec"]["rank"]))
	for n in nodes:
		(n["out"] as Array).sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["angle"] < y["angle"])
	for n in nodes:
		_build_junction(n)
	_build_blocks()
	_build_lanes()
	_build_connectors()
	_build_lane_grid()


# ------------------------------------------------------------------ junctions
static func _ccw(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


static func _cw(d: Vector2) -> Vector2:
	return Vector2(d.y, -d.x)


## Where the ccw side of out-road i and the cw side of out-road j (the next
## one counter-clockwise) meet, rounded: the arc's points from road i's kerb
## to road j's, and how far along each road the rounding starts.
func _corner(n: Dictionary, i: int, j: int) -> Dictionary:
	var c: Vector2 = n["p"]
	var oi: Dictionary = n["out"][i]
	var oj: Dictionary = n["out"][j]
	var di: Vector2 = oi["dir"]
	var dj: Vector2 = oj["dir"]
	var wi: float = oi["half"]
	var wj: float = oj["half"]
	var pts := PackedVector2Array()
	if i == j:
		# Dead end: a turning bulb round the node.
		var rb := maxf(BULB_RADIUS, wi + 0.5)
		var t := sqrt(rb * rb - wi * wi)
		var a0 := (_ccw(di) * wi + di * t).angle()
		var a1 := (_cw(di) * wi + di * t).angle()
		var sweep := fposmod(a1 - a0, TAU)
		var steps := maxi(6, int(sweep / ARC_STEP))
		for k in steps + 1:
			var a := a0 + sweep * k / steps
			pts.append(c + Vector2(cos(a), sin(a)) * rb)
		return {"pts": pts, "need_i": t, "need_j": t}
	var theta := fposmod(float(oj["angle"]) - float(oi["angle"]), TAU)
	if theta >= PI - STRAIGHT_EPS:
		# Straight on or the outside of a bend: round the node itself.
		var a0 := _ccw(di).angle()
		var a1 := _cw(dj).angle()
		var sweep := fposmod(a1 - a0, TAU)
		if sweep > PI:
			sweep = 0.0
		var steps := maxi(1, int(sweep / ARC_STEP))
		for k in steps + 1:
			var f := float(k) / steps
			var a := a0 + sweep * f
			pts.append(c + Vector2(cos(a), sin(a)) * lerpf(wi, wj, f))
		return {"pts": pts, "need_i": 0.0, "need_j": 0.0}
	# Inside corner: kerb lines meet at q; a fillet of radius r between them.
	var r := minf(float(oi["radius"]), float(oj["radius"]))
	if n["out"].size() == 2:
		r = BEND_RADIUS
	var p0 := c + _ccw(di) * wi
	var p1 := c + _cw(dj) * wj
	var den := di.cross(dj)
	var ti := (p1 - p0).cross(dj) / den
	var tj := (p1 - p0).cross(di) / den
	var tan_len := r / tan(theta * 0.5)
	var ai := p0 + di * (ti + tan_len)
	var bj := p1 + dj * (tj + tan_len)
	var q := p0 + di * ti
	var centre := q + (di + dj).normalized() * (r / sin(theta * 0.5))
	var s0 := (ai - centre).angle()
	var s1 := (bj - centre).angle()
	var sweep := wrapf(s1 - s0, -PI, PI)
	var steps := maxi(2, int(absf(sweep) / ARC_STEP))
	for k in steps + 1:
		var a := s0 + sweep * k / steps
		pts.append(centre + Vector2(cos(a), sin(a)) * r)
	return {"pts": pts, "need_i": ti + tan_len, "need_j": tj + tan_len}


func _build_junction(n: Dictionary) -> void:
	var outs: Array = n["out"]
	var k := outs.size()
	if k == 0:
		return
	var corners: Array = []
	var need := PackedFloat32Array()
	need.resize(k)
	for i in k:
		var j := (i + 1) % k
		var cr := _corner(n, i, j)
		corners.append(cr["pts"])
		need[i] = maxf(need[i], cr["need_i"])
		need[j] = maxf(need[j], cr["need_j"])
	n["corners"] = corners
	var c: Vector2 = n["p"]
	for i in k:
		var o: Dictionary = outs[i]
		var e: Dictionary = edges[o["edge"]]
		var s := clampf(need[i], 0.0, float(e["length"]) * 0.45)
		o["setback"] = s
		if int(e["a"]) == int(n["id"]) and o["dir"].dot(e["dir"]) > 0.0:
			e["s_a"] = s
		else:
			e["s_b"] = s
	# The junction's asphalt: each road's end line, then the corner to the next.
	var poly := PackedVector2Array()
	for i in k:
		var o: Dictionary = outs[i]
		var d: Vector2 = o["dir"]
		var s: float = o["setback"]
		poly.append(c + _cw(d) * float(o["half"]) + d * s)
		poly.append(c + _ccw(d) * float(o["half"]) + d * s)
		poly.append_array(corners[i])
	n["poly"] = MeshUtil.clean(poly, 0.03)


## Point at distance s from node n along out-road o, offset sideways (ccw +).
static func along(n: Dictionary, o: Dictionary, s: float, side: float) -> Vector2:
	return n["p"] + o["dir"] * s + _ccw(o["dir"]) * side


# ------------------------------------------------------------------ blocks
func _out_index(n: Dictionary, edge_id: int, dir: Vector2) -> int:
	var outs: Array = n["out"]
	for i in outs.size():
		if int(outs[i]["edge"]) == edge_id and (outs[i]["dir"] as Vector2).dot(dir) > 0.0:
			return i
	return -1


## Faces of the plane graph: walk each directed road keeping the face on its
## ccw side; at every node turn onto the next road clockwise. Counter-
## clockwise loops are blocks; the one clockwise loop is the land outside.
func _build_blocks() -> void:
	var used := {}
	for e in edges:
		for fwd in [true, false]:
			var key := Vector2i(int(e["id"]), 1 if fwd else 0)
			if used.has(key):
				continue
			var poly := PackedVector2Array()
			var sw := PackedFloat32Array()
			var ar := PackedFloat32Array()
			var eid := PackedInt32Array()
			var cur_e := int(e["id"])
			var cur_fwd: bool = fwd
			var rural := PackedByteArray()
			var guard := 0
			while guard < edges.size() * 2 + 10:
				guard += 1
				var k := Vector2i(cur_e, 1 if cur_fwd else 0)
				if used.has(k):
					break
				used[k] = true
				var ce: Dictionary = edges[cur_e]
				var v: Dictionary = nodes[ce["b"] if cur_fwd else ce["a"]]
				var back_dir: Vector2 = -ce["dir"] if cur_fwd else ce["dir"]
				var idx := _out_index(v, cur_e, back_dir)
				var outs: Array = v["out"]
				var m := outs.size()
				var nxt := (idx - 1 + m) % m
				# Corner `nxt` runs from out[nxt] (ccw side) to out[nxt+1] = out[idx]
				# (cw side): walked backwards here.
				var arc: PackedVector2Array = v["corners"][nxt]
				var e_in: Dictionary = edges[outs[idx]["edge"]]
				var e_out: Dictionary = edges[outs[nxt]["edge"]]
				var cnt := arc.size()
				for q in cnt:
					var f := float(q) / maxf(cnt - 1, 1)
					poly.append(arc[cnt - 1 - q])
					sw.append(lerpf(float(e_in["spec"]["sidewalk"]), float(e_out["spec"]["sidewalk"]), f))
					var corner := q > 0 and q < cnt - 1
					ar.append(0.0 if corner else float((e_in if q == 0 else e_out)["spec"]["ariq"]))
					eid.append(int(e_out["id"]) if q == cnt - 1 else (-1 if corner else int(e_in["id"])))
					# Rural: the segment from this point runs along a country
					# road (or round a corner between two): no kerb there.
					var r_in: bool = e_in["spec"].get("rural", false)
					var r_out: bool = e_out["spec"].get("rural", false)
					rural.append(1 if (r_out if q == cnt - 1 else (r_in and r_out)) else 0)
				cur_e = int(e_out["id"])
				var out_dir: Vector2 = outs[nxt]["dir"]
				cur_fwd = out_dir.dot(e_out["dir"]) > 0.0 and int(e_out["a"]) == int(v["id"])
			if poly.size() < 3:
				continue
			# Drop repeated points (a straight joint gives a zero-length arc).
			var cp := PackedVector2Array()
			var csw := PackedFloat32Array()
			var car := PackedFloat32Array()
			var ceid := PackedInt32Array()
			var crur := PackedByteArray()
			for i in poly.size():
				if cp.size() > 0 and cp[cp.size() - 1].distance_to(poly[i]) < 0.05:
					# Keep the frontage of the later point (it starts the next segment).
					ceid[ceid.size() - 1] = eid[i]
					crur[crur.size() - 1] = rural[i]
					continue
				cp.append(poly[i])
				csw.append(sw[i])
				car.append(ar[i])
				ceid.append(eid[i])
				crur.append(rural[i])
			if cp[0].distance_to(cp[cp.size() - 1]) < 0.05:
				cp.remove_at(cp.size() - 1)
				csw.remove_at(csw.size() - 1)
				car.remove_at(car.size() - 1)
				ceid.remove_at(ceid.size() - 1)
				crur.remove_at(crur.size() - 1)
			var area := MeshUtil.signed_area(cp)
			blocks.append({"poly": cp, "sidewalk": csw, "ariq": car, "edge": ceid, "rural": crur, "area": area,
					"outer": area < 0.0})


## The block (not the outer land) a point lies in, or {}.
func block_at(p: Vector2) -> Dictionary:
	for b in blocks:
		if not b["outer"] and Geometry2D.is_point_in_polygon(p, b["poly"]):
			return b
	return {}


# ------------------------------------------------------------------ lanes
func _build_lanes() -> void:
	for e in edges:
		var spec: Dictionary = e["spec"]
		var lw: float = spec["lane_w"]
		var n_l := int(spec["lanes"])
		var d: Vector2 = e["dir"]
		var nrm := _ccw(d)
		var a0: Vector2 = e["pa"] + d * float(e["s_a"])
		var b0: Vector2 = e["pb"] - d * float(e["s_b"])
		for fwd in [true, false]:
			for k in n_l:
				var off := (k + 0.5) * lw
				var pts := PackedVector2Array()
				if fwd:
					pts.append(a0 + nrm * off)
					pts.append(b0 + nrm * off)
				else:
					pts.append(b0 - nrm * off)
					pts.append(a0 - nrm * off)
				var lane := {"id": lanes.size(), "edge": e["id"], "forward": fwd, "index": k,
						"from_node": e["a"] if fwd else e["b"], "to_node": e["b"] if fwd else e["a"],
						"pts": pts, "length": pts[0].distance_to(pts[1]),
						"speed": float(spec["speed_kmh"]) / 3.6, "next": [], "count": n_l,
						"dir": d if fwd else -d}
				lanes.append(lane)
				(e["lanes"] if fwd else e["lanes_back"]).append(lane["id"])


func _build_connectors() -> void:
	var ins_of := {}
	var outs_of := {}
	for l in lanes:
		if not ins_of.has(int(l["to_node"])):
			ins_of[int(l["to_node"])] = []
		(ins_of[int(l["to_node"])] as Array).append(l)
		if not outs_of.has(int(l["from_node"])):
			outs_of[int(l["from_node"])] = []
		(outs_of[int(l["from_node"])] as Array).append(l)
	for n in nodes:
		var nid := int(n["id"])
		var ins: Array = ins_of.get(nid, [])
		var outs: Array = outs_of.get(nid, [])
		var first := connectors.size()
		var dead_end: bool = (n["out"] as Array).size() == 1
		for li in ins:
			for lo in outs:
				var same_edge := int(li["edge"]) == int(lo["edge"])
				if same_edge and not dead_end:
					continue
				var din: Vector2 = li["dir"]
				var dout: Vector2 = lo["dir"]
				var ang := atan2(din.cross(dout), din.dot(dout))
				var turn := "straight"
				if same_edge:
					turn = "uturn"
				elif ang > 0.55:
					turn = "right"
				elif ang < -0.55:
					turn = "left"
				var nin := int(li["count"])
				var nout := int(lo["count"])
				var ki := int(li["index"])
				var ko := int(lo["index"])
				var ok := false
				if (n["out"] as Array).size() == 2 and turn != "uturn":
					# A bend (even a right angle): every lane carries on, two
					# lanes into one merging.
					ok = ko == mini(ki, nout - 1) or (nin < nout and ki == nin - 1 and ko >= ki)
				else:
					match turn:
						"right": ok = ki == nin - 1 and ko == nout - 1
						"left", "uturn": ok = ki == 0 and ko == 0
						"straight": ok = ko == mini(ki, nout - 1)
				if not ok:
					continue
				var p0: Vector2 = li["pts"][li["pts"].size() - 1]
				var p1: Vector2 = lo["pts"][0]
				var h := p0.distance_to(p1) * 0.42
				if turn == "uturn":
					h = BULB_RADIUS * 1.1
				var c0 := p0 + din * h
				var c1 := p1 - dout * h
				var pts := PackedVector2Array()
				var est := p0.distance_to(c0) + c0.distance_to(c1) + c1.distance_to(p1)
				var steps := clampi(int(est / 1.5), 2, 40)
				for s in steps + 1:
					var t := float(s) / steps
					var u := 1.0 - t
					pts.append(p0 * u * u * u + c0 * 3.0 * u * u * t + c1 * 3.0 * u * t * t + p1 * t * t * t)
				var length := 0.0
				for s in range(1, pts.size()):
					length += pts[s - 1].distance_to(pts[s])
				var limit := 13.0 if turn != "straight" else float(lo["speed"])
				if turn == "uturn":
					limit = 4.0
				var cid := connectors.size()
				connectors.append({"id": cid, "node": nid, "from_lane": li["id"], "to_lane": lo["id"], "pts": pts,
						"length": length, "turn": turn, "conflicts": [], "speed": minf(limit, float(lo["speed"]))})
				(li["next"] as Array).append(cid)
		# Turn paths of this junction that cross or merge into each other.
		for i in range(first, connectors.size()):
			for j in range(i + 1, connectors.size()):
				var a: Dictionary = connectors[i]
				var b: Dictionary = connectors[j]
				if int(a["from_lane"]) == int(b["from_lane"]):
					continue # they split from one lane: one car at a time anyway
				var hit := int(a["to_lane"]) == int(b["to_lane"]) or _polylines_cross(a["pts"], b["pts"])
				if hit:
					(a["conflicts"] as Array).append(j)
					(b["conflicts"] as Array).append(i)


static func _polylines_cross(p: PackedVector2Array, q: PackedVector2Array) -> bool:
	for i in range(1, p.size()):
		for j in range(1, q.size()):
			if Geometry2D.segment_intersects_segment(p[i - 1], p[i], q[j - 1], q[j]) != null:
				return true
	return false


## Approaches into a junction (out entries) that have the right of way when
## no signal rules it: the roads of the junction's highest rank.
func has_priority(node_id: int, edge_id: int) -> bool:
	var n: Dictionary = nodes[node_id]
	return int(edges[edge_id]["spec"]["rank"]) >= int(n["rank_max"])


func _build_lane_grid() -> void:
	for l in lanes:
		var a: Vector2 = l["pts"][0]
		var b: Vector2 = l["pts"][1]
		var n := maxi(1, int(ceil(a.distance_to(b) / (LANE_CELL * 0.5))))
		var seen := {}
		for k in n + 1:
			var c := _cell(a.lerp(b, float(k) / n))
			if seen.has(c):
				continue
			seen[c] = true
			# Packed arrays are values: append to the copy, store it back.
			var ids: PackedInt32Array = _lane_grid.get(c, PackedInt32Array())
			ids.append(int(l["id"]))
			_lane_grid[c] = ids


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / LANE_CELL), floori(p.y / LANE_CELL))


## Lane ids with a part within about `r` m (whole grid cells) of p.
func lanes_near(p: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen := {}
	var c0 := _cell(p - Vector2(r, r))
	var c1 := _cell(p + Vector2(r, r))
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			for id in _lane_grid.get(Vector2i(x, y), PackedInt32Array()):
				if not seen.has(id):
					seen[id] = true
					out.append(id)
	return out


## The country road's centre line: length, point and direction at chainage s.
func region_length() -> float:
	return _rcum[_rcum.size() - 1] if _rcum.size() > 0 else 0.0


func region_point(s: float) -> Vector2:
	if _rline.size() < 2:
		return Vector2.ZERO
	s = clampf(s, 0.0, region_length())
	for i in range(1, _rline.size()):
		if _rcum[i] >= s:
			var f := (s - _rcum[i - 1]) / maxf(_rcum[i] - _rcum[i - 1], 0.001)
			return _rline[i - 1].lerp(_rline[i], f)
	return _rline[_rline.size() - 1]


func region_dir(s: float) -> Vector2:
	return (region_point(s + 15.0) - region_point(s - 15.0)).normalized()


## Chainage of the country road nearest p, and how far p is off it:
## Vector2(s, signed offset; + on the ccw side).
func region_locate(p: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	for i in range(1, _rline.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, _rline[i - 1], _rline[i])
		var d := q.distance_to(p)
		if d < absf(best.y):
			var dir := (_rline[i] - _rline[i - 1]).normalized()
			var side := signf(dir.cross(p - q)) if d > 0.001 else 1.0
			best = Vector2(_rcum[i - 1] + _rline[i - 1].distance_to(q), d * side)
	return best


func is_rural_edge(edge_id: int) -> bool:
	return bool(edges[edge_id]["spec"].get("rural", false))


## Nearest point on any lane centre line: {lane, s, dist, pos}.
func nearest_lane(p: Vector2, max_dist := 12.0) -> Dictionary:
	var best := {}
	var bd := max_dist
	for id in lanes_near(p, max_dist):
		var l: Dictionary = lanes[id]
		var a: Vector2 = l["pts"][0]
		var b: Vector2 = l["pts"][1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = {"lane": l["id"], "s": a.distance_to(q), "dist": d, "pos": q}
	return best
