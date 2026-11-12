extends Node
## Loads every script under res://src and res://tests with the autoloads up
## (run as a scene); parse and compile errors go to the log. Prints
## "CHECKED n scripts, k failed" and exits 1 if any failed.
##   godot --headless --path game res://tests/check_scripts.tscn


func _ready() -> void:
	var bad := 0
	var n := 0
	for path in _scripts("res://src") + _scripts("res://tests"):
		n += 1
		var s: Script = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		if s == null or not s.can_instantiate():
			print("FAILED ", path)
			bad += 1
	print("CHECKED %d scripts, %d failed" % [n, bad])
	get_tree().quit(1 if bad else 0)


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_scripts(dir.path_join(sub)))
	return out
