extends SceneTree
## Lists a model's mesh nodes and their surface materials:
##   godot --headless --path . --script res://tests/list_model.gd -- res://assets/cars/cobalt/cobalt.glb
func _init() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var root: Node = (load(path) as PackedScene).instantiate()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var mats := []
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			mats.append(m.resource_name if m else "-")
		print(mi.name, " ", mi.mesh.get_faces().size() / 3, " ", mats)
	root.free()
	quit()
