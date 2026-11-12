extends SceneTree
## Bakes the badge-free car meshes (Badges): run after a car model changes.
##   godot --headless --path . --script res://tests/bake_badges.gd
func _init() -> void:
	DirAccess.make_dir_recursive_absolute(Badges.CLEAN_DIR)
	var paths := {}
	for id in Car.MODELS:
		# The traffic-only vehicles come without badges (pipeline/vehicles/):
		# the heuristic would only cut into them.
		if Car.MODELS[id].get("badge_free", false):
			continue
		paths[str(Car.MODELS[id]["path"])] = true
	for path in paths:
		var root: Node = (load(path) as PackedScene).instantiate()
		var key := String(path).get_file().get_basename()
		var t := Time.get_ticks_msec()
		var meshes := Badges.bake(root)
		for name in meshes:
			var out := "%s%s__%s.res" % [Badges.CLEAN_DIR, key, name]
			ResourceSaver.save(meshes[name], out)
			print("baked ", out)
		print("%s: %d meshes in %d ms" % [key, meshes.size(), Time.get_ticks_msec() - t])
		root.free()
	quit()
