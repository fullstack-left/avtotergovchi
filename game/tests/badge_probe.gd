extends SceneTree
func _init() -> void:
	var root: Node = (load("res://assets/cars/cobalt/cobalt.glb") as PackedScene).instantiate()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name != "BodyOuter" and mi.name != "Body":
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nm: String = m.resource_name if m else "-"
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var bins := {}
			for t in range(0, idx.size(), 3):
				var c: Vector3 = (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				if c.z < 1.85 or absf(c.x) > 0.25:
					continue
				var key := "%s z%+.1f x%+.1f y%.1f" % ["R" if c.z > 0 else "F", snappedf(c.z, 0.05), snappedf(c.x, 0.1), snappedf(c.y, 0.05)]
				bins[key] = int(bins.get(key, 0)) + 1
			var keys := bins.keys()
			keys.sort()
			print(mi.name, " ", nm, " tex=", (m as BaseMaterial3D).albedo_texture != null if m is BaseMaterial3D else "?")
			for k in keys:
				if int(bins[k]) > 0:
					print("   ", k, " ", bins[k])
	root.free()
	quit()
