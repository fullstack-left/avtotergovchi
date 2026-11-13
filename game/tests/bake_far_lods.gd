extends Node
## Bakes the traffic's far models (body + wheels in one mesh) with their
## distance levels (TrafficSystem._model_parts): run after a traffic model
## (assets/cars/lod/*_npc.glb etc. in TrafficSystem.MODELS) changes. A scene
## (TrafficSystem needs the autoloads):
##   godot --headless --path . res://tests/bake_far_lods.tscn


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(TrafficSystem.FAR_BAKED_DIR)
	var ts := TrafficSystem.new()
	ts.baking = true
	for m in TrafficSystem.MODELS:
		var path: String = m[1]
		var parts: Array = ts._model_parts(path, [m[2], m[3]])
		var mesh: ArrayMesh = parts[4]
		if mesh == null:
			continue
		var out: String = TrafficSystem.FAR_BAKED_DIR + path.get_file().get_basename() + ".res"
		ResourceSaver.save(mesh, out, ResourceSaver.FLAG_COMPRESS)
		print("baked ", out, " (", mesh.get_faces().size() / 3, " triangles)")
	ts.free()
	get_tree().quit()
