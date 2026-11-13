extends Node
## The cached town must be the built town (CityCache, docs/11 C3). Builds the
## city without the cache, then with it until it loads from the cache, and
## compares every node under the builders: names, types, transforms, the
## mesh arrays read back from the renderer, MultiMesh buffers, collision
## faces, and the data handed on (lamp heads, radars, people, crosswalks...).
## Also checks that a damaged cache file is refused. Runs headless (the
## dummy renderer keeps the mesh arrays):
##   godot --headless --path game res://tests/city_cache_check.tscn [-- --quality=1 --touch]
## Prints "CITY_CACHE_CHECK ok" or the first differences, exits 0 / 1.


var _verts := 0


func _ready() -> void:
	await get_tree().process_frame
	var quality := int(Settings.get_value("quality"))
	var lite := bool(Settings.get_value("lite_scenery"))
	var fresh := _build(false, quality, lite)
	var a := _signature(fresh)
	print("CITY_CACHE_CHECK read back %d vertices" % _verts)
	if _verts == 0:
		print("CITY_CACHE_CHECK FAIL: the renderer gave no mesh arrays back")
		get_tree().quit(1)
		return
	var cached: CityBuilder = null
	for i in 2:
		cached = _build(true, quality, lite)
		print("CITY_CACHE_CHECK build %d: %s" % [i + 1, cached.cache_status])
		if cached.cache_status == "hit":
			break
		cached.free()
		cached = null
	var bad := 0
	if cached == null:
		print("CITY_CACHE_CHECK FAIL: the second build did not load from the cache")
		bad += 1
	else:
		var b := _signature(cached)
		bad += _compare(a, b)
		cached.free()
	fresh.free()
	bad += _damaged_is_refused(quality, lite)
	print("CITY_CACHE_CHECK %s" % ("ok" if bad == 0 else "FAILED (%d)" % bad))
	get_tree().quit(1 if bad else 0)


func _build(use_cache: bool, quality: int, lite: bool) -> CityBuilder:
	var net := RoadNetwork.load_file(Session.city_path())
	var cb := CityBuilder.new()
	cb.use_cache = use_cache
	cb.build(net, quality, lite)
	return cb


## path -> description, for every node under the builder, plus the data.
func _signature(cb: CityBuilder) -> Dictionary:
	var out := {}
	_walk(cb, "", out)
	for k in ["lamp_heads", "radars", "people", "washed", "parked", "walk_loops", "crossings"]:
		out["data:" + k] = var_to_bytes(cb.get(k)).hex_encode().md5_text()
	out["data:rural_signs"] = var_to_bytes(cb._rural_signs).hex_encode().md5_text()
	out["data:trees"] = var_to_bytes(cb._trees).hex_encode().md5_text()
	out["data:rng"] = str(cb._rng.state)
	return out


## Generated names (@CollisionShape3D@12) count up across builds: those
## nodes go by their class and place among their siblings.
func _walk(n: Node, path: String, out: Dictionary) -> void:
	var desc := n.get_class()
	if n is Node3D:
		desc += " " + var_to_str((n as Node3D).transform)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		desc += " cast=%d range=%s mat=%s" % [mi.cast_shadow, mi.visibility_range_end,
				mi.material_override.get_class() if mi.material_override else "-"]
		desc += " mesh=" + _mesh_sig(mi.mesh)
	elif n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		desc += " mm=%d:%s" % [mm.instance_count, var_to_bytes(mm.buffer).hex_encode().md5_text()]
	elif n is CollisionShape3D:
		var sh := (n as CollisionShape3D).shape
		if sh is ConcavePolygonShape3D:
			desc += " faces=" + var_to_bytes((sh as ConcavePolygonShape3D).get_faces()).hex_encode().md5_text()
		elif sh:
			desc += " " + var_to_str(sh.get("size"))
	out[path] = desc
	for c in n.get_children():
		var nm := String(c.name)
		if nm.begins_with("@"):
			nm = "%s#%d" % [c.get_class(), c.get_index()]
		_walk(c, path + "/" + nm, out)


func _mesh_sig(m: Mesh) -> String:
	if m == null:
		return "-"
	var parts := PackedStringArray()
	for s in m.get_surface_count():
		var arrays := m.surface_get_arrays(s)
		_verts += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		parts.append(var_to_bytes(arrays).hex_encode().md5_text())
	return "%d[%s]" % [m.get_surface_count(), ",".join(parts)]


func _compare(a: Dictionary, b: Dictionary) -> int:
	var bad := 0
	for k in a:
		if not b.has(k):
			bad += 1
			if bad <= 10:
				print("CITY_CACHE_CHECK missing in cached: ", k)
		elif a[k] != b[k]:
			bad += 1
			if bad <= 10:
				print("CITY_CACHE_CHECK differs: %s\n  built:  %s\n  cached: %s" % [k, a[k], b[k]])
	for k in b:
		if not a.has(k):
			bad += 1
			if bad <= 10:
				print("CITY_CACHE_CHECK extra in cached: ", k)
	print("CITY_CACHE_CHECK compared %d nodes and data, %d differ" % [a.size(), bad])
	return bad


## A cache file cut short or overwritten must be refused (a rebuild), and
## the rebuild must write a good one again.
func _damaged_is_refused(quality: int, lite: bool) -> int:
	var path := CityCache.DIR.path_join(CityCache.slot(Session.city_path(), quality, lite) + ".res")
	var bad := 0
	for how in ["truncate", "flip"]:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			print("CITY_CACHE_CHECK FAIL: no cache file at ", path)
			return 1
		var bytes := f.get_buffer(f.get_length())
		f.close()
		if how == "truncate":
			bytes = bytes.slice(0, bytes.size() / 2)
		else:
			bytes[bytes.size() / 2] = bytes[bytes.size() / 2] ^ 0xff
		var w := FileAccess.open(path, FileAccess.WRITE)
		w.store_buffer(bytes)
		w.close()
		var cb := _build(true, quality, lite)
		var ok := cb.cache_status.begins_with("miss")
		print("CITY_CACHE_CHECK damaged (%s): %s" % [how, cb.cache_status])
		cb.free()
		if not ok:
			bad += 1
		var again := _build(true, quality, lite)
		if again.cache_status != "hit":
			print("CITY_CACHE_CHECK FAIL: after the rebuild: ", again.cache_status)
			bad += 1
		again.free()
	return bad
