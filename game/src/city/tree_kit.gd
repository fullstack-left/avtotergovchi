class_name TreeKit
extends RefCounted
## Procedural trees (after the avtodrom's Surroundings): a crown of soft,
## overlapping jittered balls with a baked shade in the vertex colour, the
## green from the instance colour, a five-sided trunk. Every kind is a few
## crown shapes drawn as MultiMeshes per town chunk, so a chunk's trees of
## one kind cost two draws (trunks + crowns) and are culled with the chunk.
##
## Kinds, as on Navkent's streets: chinor (plane tree, broad), tut (mulberry,
## round, along the ariqs), terak (poplar, a narrow column), archa (spruce),
## meva (small fruit trees in the courtyards).

const FOLIAGE_SHADER := preload("res://assets/shaders/foliage.gdshader")
const KINDS := ["chinor", "tut", "terak", "archa", "meva"]
## Bark, and the lime wash painted on the lower metre of the trunks along
## the streets and roads (instance colour red = 1).
const TRUNK_SHADER := preload("res://assets/shaders/trunk.gdshader")
static var _trunk_mat: ShaderMaterial

static var _cache := {}


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _icosphere(subdiv: int) -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for p in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t],
			[t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		v.append(Vector3(p[0], p[1], p[2]).normalized())
	var f := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
			3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for _s in subdiv:
		var mids := {}
		var nf := []
		for i in range(0, f.size(), 3):
			var m := []
			for e in [[f[i], f[i + 1]], [f[i + 1], f[i + 2]], [f[i + 2], f[i]]]:
				var key := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
				if not mids.has(key):
					mids[key] = v.size()
					v.append(((v[e[0]] + v[e[1]]) * 0.5).normalized())
				m.append(mids[key])
			nf.append_array([f[i], m[0], m[2], f[i + 1], m[1], m[0], f[i + 2], m[2], m[1], m[0], m[1], m[2]])
		f = nf
	return [v, f]


## A crown of overlapping balls ([centre, radius, y squash]) in a unit crown
## of y -1..1, the shade baked into the vertex colour.
static func _crown(clumps: Array, subdiv: int, jitter: float, seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var ico := _icosphere(subdiv)
	var iv: Array[Vector3] = ico[0]
	var idx: Array = ico[1]
	var st := _st()
	var centroid := Vector3.ZERO
	var extent := 0.01
	for c in clumps:
		centroid += c[0]
	centroid /= clumps.size()
	for c in clumps:
		extent = maxf(extent, (c[0] - centroid).length() + float(c[1]))
	for c in clumps:
		var centre: Vector3 = c[0]
		var rad: float = c[1]
		var squash: float = c[2] if c.size() > 2 else 1.0
		var pts: Array[Vector3] = []
		for p in iv:
			var k := 1.0 + r.randf_range(-jitter, jitter)
			pts.append(centre + Vector3(p.x, p.y * squash, p.z) * rad * k)
		for i in range(0, idx.size(), 3):
			var a := pts[idx[i]]
			var b := pts[idx[i + 1]]
			var d := pts[idx[i + 2]]
			var fn := (b - a).cross(d - a)
			var out := ((a + b + d) / 3.0 - centre)
			var order := [a, d, b] if fn.dot(out) > 0.0 else [a, b, d]
			var facet := fn.normalized() * (1.0 if fn.dot(out) > 0.0 else -1.0)
			for q: Vector3 in order:
				var sn: Vector3 = (q - centre).normalized()
				var hgt := clampf((q.y + 1.0) * 0.5, 0.0, 1.0)
				var outer := clampf((q - centroid).length() / extent, 0.0, 1.0)
				var shade := clampf(0.34 + 0.36 * hgt + 0.34 * outer * outer, 0.3, 1.0)
				st.set_normal((sn * 0.97 + facet * 0.03).normalized())
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(q)
	return st.commit()


static func _conifer_crown(seed_: int, segs: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var st := _st()
	var tiers := 4
	for t in tiers:
		var f := float(t) / tiers
		var base_y := -1.0 + f * 1.55
		var height := 0.75 - f * 0.12
		var rad := (1.0 - f * 0.72) * r.randf_range(0.92, 1.08)
		var apex := Vector3(r.randf_range(-0.04, 0.04), base_y + height, r.randf_range(-0.04, 0.04))
		var rim: Array[Vector3] = []
		for s in segs:
			var ang := TAU * (s + r.randf_range(-0.15, 0.15)) / segs
			var rr := rad * r.randf_range(0.85, 1.1)
			rim.append(Vector3(cos(ang) * rr, base_y + r.randf_range(-0.05, 0.05), sin(ang) * rr))
		for s in segs:
			var a := rim[s]
			var b := rim[(s + 1) % segs]
			var n := (b - a).cross(apex - a).normalized()
			if n.dot((a + b) * 0.5 - Vector3(0, base_y, 0)) < 0.0:
				n = -n
			for q in [a, apex, b]:
				var shade := clampf(0.5 + 0.35 * (q.y + 1.0) * 0.5 + (0.2 if q == apex else 0.0), 0.35, 1.0)
				st.set_normal((n + Vector3(0, 0.35, 0)).normalized())
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(q)
			for q in [a, b, Vector3(0, base_y + 0.12, 0)]:
				st.set_normal(Vector3.DOWN)
				st.set_color(Color(0.3, 0.3, 0.3))
				st.add_vertex(q)
	return st.commit()


static func _broad(r: RandomNumberGenerator, n: int, spread: float, size: float) -> Array:
	var out := [[Vector3(0, -0.05, 0), 0.62 * size, 0.95]]
	for k in n:
		var ang := TAU * (k + r.randf_range(-0.3, 0.3)) / n
		var d := spread * r.randf_range(0.75, 1.05)
		out.append([Vector3(cos(ang) * d, r.randf_range(-0.35, 0.3), sin(ang) * d), size * r.randf_range(0.4, 0.55),
				r.randf_range(0.8, 1.0)])
	out.append([Vector3(r.randf_range(-0.15, 0.15), 0.5, r.randf_range(-0.15, 0.15)), size * 0.45, 0.9])
	return out


static func _column(r: RandomNumberGenerator) -> Array:
	var out := []
	var n := r.randi_range(4, 6)
	var bulge := r.randf_range(0.3, 0.6)
	for k in n:
		var f := float(k) / (n - 1)
		var wide := 1.0 - absf(f - bulge) * 1.2
		out.append([Vector3(r.randf_range(-0.1, 0.1), -0.8 + f * 1.6, r.randf_range(-0.1, 0.1)),
				clampf(0.26 + 0.14 * wide, 0.16, 0.42) * r.randf_range(0.92, 1.08), 1.9])
	return out


static func _trunk(top: float, bottom: float) -> CylinderMesh:
	var trunk := CylinderMesh.new()
	trunk.top_radius = top
	trunk.bottom_radius = bottom
	trunk.height = 3.0
	trunk.radial_segments = 5
	trunk.rings = 0
	if _trunk_mat == null:
		_trunk_mat = ShaderMaterial.new()
		_trunk_mat.shader = TRUNK_SHADER
	trunk.material = _trunk_mat
	return trunk


static func foliage_material(sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE_SHADER
	m.set_shader_parameter("sway", sway)
	return m


## Meshes and proportions of one kind (built once per quality level):
## {trunk, crowns: Array[ArrayMesh], greens: [Color, Color]} and the shape
## by kind in shape().
static func kit(kind: String, quality: int) -> Dictionary:
	var key := "%s:%d" % [kind, quality]
	if _cache.has(key):
		return _cache[key]
	var sub := 1 if quality >= 2 else 0
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind)
	var crowns: Array = []
	var trunk: Mesh
	var greens := [Color(0.27, 0.47, 0.13), Color(0.4, 0.56, 0.16)]
	var sway := 0.06
	match kind:
		"chinor":
			trunk = _trunk(0.16, 0.32)
			for k in 3:
				crowns.append(_crown(_broad(r, 6 + k % 2, 0.55, 1.0), sub, 0.07, 11 + k))
		"tut":
			trunk = _trunk(0.12, 0.22)
			greens = [Color(0.22, 0.4, 0.12), Color(0.33, 0.5, 0.15)]
			for k in 3:
				crowns.append(_crown(_broad(r, 5, 0.45, 1.0), sub, 0.08, 21 + k))
		"terak":
			trunk = _trunk(0.1, 0.2)
			greens = [Color(0.18, 0.36, 0.11), Color(0.28, 0.45, 0.14)]
			sway = 0.09
			for k in 3:
				crowns.append(_crown(_column(r), sub, 0.06, 51 + k))
		"archa":
			trunk = _trunk(0.09, 0.17)
			greens = [Color(0.09, 0.22, 0.12), Color(0.15, 0.3, 0.16)]
			for k in 2:
				crowns.append(_conifer_crown(31 + k, 8 if quality >= 1 else 6))
		_:
			trunk = _trunk(0.07, 0.13)
			greens = [Color(0.36, 0.54, 0.15), Color(0.5, 0.6, 0.18)]
			for k in 2:
				crowns.append(_crown(_broad(r, 4, 0.38, 1.05), sub, 0.07, 41 + k))
	if quality == 0:
		crowns = crowns.slice(0, 1)
	var fm := foliage_material(sway)
	for c in crowns:
		(c as ArrayMesh).surface_set_material(0, fm)
	var out := {"trunk": trunk, "crowns": crowns, "greens": greens}
	_cache[key] = out
	return out


## [trunk scale, crown scale, crown centre height] for a tree of size s.
static func shape(kind: String, s: float, r: RandomNumberGenerator) -> Array:
	match kind:
		"chinor":
			var spread := r.randf_range(0.9, 1.2)
			return [Vector3(1.3, 1.5, 1.3) * s, Vector3(4.2 * spread, 3.3, 4.2 * spread) * s, 7.2 * s]
		"tut":
			var spread := r.randf_range(0.85, 1.15)
			return [Vector3(1.0, 0.9, 1.0) * s, Vector3(2.6 * spread, 2.2, 2.6 * spread) * s, 4.4 * s]
		"terak":
			var hgt := 11.0 * s * r.randf_range(0.85, 1.25)
			var wid := 3.0 * s * r.randf_range(0.8, 1.15)
			return [Vector3(1.0, 1.0, 1.0) * s, Vector3(wid, hgt * 0.5, wid), 2.0 * s + hgt * 0.5]
		"archa":
			var tall := r.randf_range(0.85, 1.4)
			return [Vector3(1.0, 0.5, 1.0) * s, Vector3(1.9, 3.8 * tall, 1.9) * s, (0.9 + 3.8 * tall) * s]
		_:
			return [Vector3(0.7, 0.6, 0.7) * s, Vector3(1.8, 1.5, 1.8) * s, 3.0 * s]


## Plants `items` = {kind: Array of Vector3 (foot of the tree)} under
## `parent`, as MultiMeshes grouped by chunk (chunk_of(Vector2) -> Vector2i).
## Trees are drawn up to `range_end` metres (the fog hides the rest).
static func plant(parent: Node3D, items: Dictionary, quality: int, chunk_of: Callable, range_end: float,
		seed_: int, washed := {}) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var draws := 0
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 2 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One trunk mesh for every kind (made thicker or thinner per kind): a
	# chunk's trunks are a single draw.
	var trunks := {} # chunk -> [Transform3D]
	var trunk_mesh: Mesh = kit("tut", quality)["trunk"]
	for kind in items:
		var pts: Array = items[kind]
		if pts.is_empty():
			continue
		var k := kit(kind, quality)
		var crowns: Array = k["crowns"]
		var girth: float = {"chinor": 1.45, "tut": 1.0, "terak": 0.9, "archa": 0.77}.get(kind, 0.6)
		var crown_sets := {} # "chunk|variant" -> [[xform, colour]]
		for p: Vector3 in pts:
			var s := r.randf_range(0.8, 1.2)
			var sh := shape(kind, s, r)
			var ts: Vector3 = sh[0]
			var cs: Vector3 = sh[1]
			var lean := Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.0, 0.05))
			var cb := lean * Basis(Vector3.UP, r.randf() * TAU).scaled(cs)
			var ck: Vector2i = chunk_of.call(Vector2(p.x, p.z))
			if not trunks.has(ck):
				trunks[ck] = []
			(trunks[ck] as Array).append([Transform3D(lean * Basis().scaled(Vector3(ts.x * girth, ts.y, ts.z * girth)),
					p + Vector3(0, 1.5 * ts.y, 0)), washed.has(p)])
			var col: Color = (k["greens"][0] as Color).lerp(k["greens"][1], r.randf())
			var v := r.randi() % crowns.size()
			var key := "%d,%d|%d" % [ck.x, ck.y, v]
			if not crown_sets.has(key):
				crown_sets[key] = []
			var cpos := p + lean * Vector3(0, float(sh[2]), 0)
			(crown_sets[key] as Array).append([Transform3D(cb, cpos), col])
		for key in crown_sets:
			var list: Array = crown_sets[key]
			var v := int(String(key).get_slice("|", 1))
			var cmm := MultiMesh.new()
			cmm.transform_format = MultiMesh.TRANSFORM_3D
			cmm.use_colors = true
			cmm.mesh = crowns[v]
			cmm.instance_count = list.size()
			for i in list.size():
				cmm.set_instance_transform(i, list[i][0])
				cmm.set_instance_color(i, list[i][1])
			_add(parent, "%sCrowns_%s" % [kind, String(key).replace("|", "_").replace(",", "_")], cmm, shadow,
					range_end)
			draws += 1
	for ck in trunks:
		var list: Array = trunks[ck]
		var tmm := MultiMesh.new()
		tmm.transform_format = MultiMesh.TRANSFORM_3D
		tmm.use_colors = true
		tmm.mesh = trunk_mesh
		tmm.instance_count = list.size()
		for i in list.size():
			tmm.set_instance_transform(i, list[i][0])
			tmm.set_instance_color(i, Color.WHITE if list[i][1] else Color.BLACK)
		_add(parent, "Trunks_%d_%d" % [ck.x, ck.y], tmm, shadow, range_end * 0.7)
		draws += 1
	return draws


static func _add(parent: Node3D, node_name: String, mm: MultiMesh, shadow: GeometryInstance3D.ShadowCastingSetting,
		range_end: float) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = shadow
	mmi.visibility_range_end = range_end
	mmi.visibility_range_end_margin = 10.0
	parent.add_child(mmi)
