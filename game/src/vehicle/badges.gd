class_name Badges
extends RefCounted
## Takes the makers' marks off the car models (the game's world is
## fictional: no real brand on a car):
##   * the badge in the middle of the grille and of the boot lid: every
##     small separate piece of geometry (any material) lying wholly in the
##     middle of the car's ends;
##   * the lettering: chrome at the ends that has no mirror image on the
##     car's other side (lamp bezels and bumper trim are symmetric, names
##     are not).
## Each mesh is processed once; every instance then shares the clean mesh.

const BADGE_HALF_X := 0.17
const BADGE_MAX := 0.32 # a badge piece is smaller than this every way (m)
const END_DEPTH := 0.45

## Clean meshes are baked once (tests/bake_badges.gd) into CLEAN_DIR as
## <model file>__<mesh node>.res: the union-find below is far too slow for
## a phone at load time.
const CLEAN_DIR := "res://assets/cars/clean/"

static var _loaded := {} # path -> Mesh (or null: none baked)


## Swaps the model's meshes for their baked clean copies.
static func strip(root: Node) -> void:
	var key := root.scene_file_path.get_file().get_basename()
	if key == "":
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var path := "%s%s__%s.res" % [CLEAN_DIR, key, mi.name]
		if not _loaded.has(path):
			_loaded[path] = load(path) if ResourceLoader.exists(path) else null
		if _loaded[path] != null:
			mi.mesh = _loaded[path]


## The baking (tests/bake_badges.gd): cleans every mesh of a model, returns
## {node name: clean mesh} for the ones that changed.
static func bake(root: Node) -> Dictionary:
	var out := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not (mi.mesh is ArrayMesh) or String(mi.name).begins_with("Lamp"):
			continue
		var clean := _clean(mi.mesh as ArrayMesh)
		if clean != mi.mesh:
			out[String(mi.name)] = clean
	return out


static func _clean(mesh: ArrayMesh) -> ArrayMesh:
	# The car's length from all surfaces.
	var z_lo := INF
	var z_hi := -INF
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return mesh
		for p: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			z_lo = minf(z_lo, p.z)
			z_hi = maxf(z_hi, p.z)
	if z_hi - z_lo < 3.0:
		return mesh # not a whole car body
	var new_idx := {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			continue
		var m := mesh.surface_get_material(s)
		var chrome := m != null and m.resource_name == "chrome"
		var drop := _badge_pieces(v, idx, z_lo, z_hi)
		if chrome:
			_lettering(v, idx, z_lo, z_hi, drop)
		if drop.is_empty():
			continue
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if not drop.has(t / 3):
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		new_idx[s] = keep
	if new_idx.is_empty():
		return mesh
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		if new_idx.has(s):
			if (new_idx[s] as PackedInt32Array).is_empty():
				continue
			a[Mesh.ARRAY_INDEX] = new_idx[s]
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), a)
		var k := out.get_surface_count() - 1
		out.surface_set_material(k, mesh.surface_get_material(s))
		out.surface_set_name(k, mesh.surface_get_name(s))
	return out


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))


## Triangles of the small separate pieces in the middle of the car's ends.
static func _badge_pieces(v: PackedVector3Array, idx: PackedInt32Array, z_lo: float, z_hi: float) -> Dictionary:
	# Candidate triangles: in the middle strip of either end.
	var cand: Array[int] = []
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		if absf(c.x) < 0.4 and (c.z < z_lo + END_DEPTH or c.z > z_hi - END_DEPTH):
			cand.append(t / 3)
	if cand.is_empty():
		return {}
	# Pieces: triangles joined by shared corner positions (union-find over
	# all the surface's triangles near the ends, so a piece that runs on out
	# of the strip is not taken for a badge).
	var parent := {}
	var owner_of := {}
	for t in range(0, idx.size(), 3):
		var tri := t / 3
		var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		if not (c.z < z_lo + END_DEPTH + 0.3 or c.z > z_hi - END_DEPTH - 0.3):
			continue
		parent[tri] = tri
		for k in 3:
			var key := _key(v[idx[t + k]])
			if owner_of.has(key):
				_union(parent, tri, int(owner_of[key]))
			else:
				owner_of[key] = tri
	var lo := {}
	var hi := {}
	for tri: int in parent:
		var r := _find(parent, tri)
		for k in 3:
			var p := v[idx[tri * 3 + k]]
			lo[r] = (lo.get(r, p) as Vector3).min(p)
			hi[r] = (hi.get(r, p) as Vector3).max(p)
	var drop := {}
	for tri in cand:
		if not parent.has(tri):
			continue
		var r := _find(parent, tri)
		var a: Vector3 = lo[r]
		var b: Vector3 = hi[r]
		var size := b - a
		if size.x < BADGE_MAX and size.y < BADGE_MAX and size.z < BADGE_MAX and absf(a.x) < BADGE_HALF_X \
				and absf(b.x) < BADGE_HALF_X and a.y > 0.3 and b.y < 1.2:
			drop[tri] = true
	return drop


static func _find(parent: Dictionary, x: int) -> int:
	while int(parent[x]) != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


static func _union(parent: Dictionary, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


## Chrome at the ends with no mirror image: lettering.
static func _lettering(v: PackedVector3Array, idx: PackedInt32Array, z_lo: float, z_hi: float, drop: Dictionary) -> void:
	var cells := {}
	var cents := PackedVector3Array()
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		cents.append(c)
		cells[Vector3i(roundi(c.x * 50.0), roundi(c.y * 50.0), roundi(c.z * 50.0))] = true
	for k in cents.size():
		var c := cents[k]
		if c.z > z_lo + END_DEPTH and c.z < z_hi - END_DEPTH:
			continue
		if absf(c.x) > 0.05 and not _has_mirror(cells, c):
			drop[k] = true


static func _has_mirror(cells: Dictionary, c: Vector3) -> bool:
	var m := Vector3i(roundi(-c.x * 50.0), roundi(c.y * 50.0), roundi(c.z * 50.0))
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if cells.has(m + Vector3i(dx, dy, dz)):
					return true
	return false
