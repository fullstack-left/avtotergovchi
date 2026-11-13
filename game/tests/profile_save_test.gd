extends SceneTree
## Profile saves survive a cut-off write: save twice, break the file as an
## interrupted write would (zeros), load again -> the last good one (.bak).
##   godot --headless --path . --script res://tests/profile_save_test.gd

func _initialize() -> void:
	var prof: Node = get_root().get_node_or_null("Profile")
	if prof == null:
		prof = load("res://src/autoload/profile.gd").new()
	prof.data["money"] = 111
	prof.save()
	prof.data["money"] = 222
	prof.save()
	var f := FileAccess.open("user://profile.json", FileAccess.WRITE)
	f.store_buffer(PackedByteArray([0, 0, 0, 0]))
	f.close()
	prof.call("_load")
	var ok: bool = int(prof.data["money"]) == 111
	print("PROFILE save test: money after broken save = %d -> %s" % [int(prof.data["money"]), "OK" if ok else "FAIL"])
	prof.data["money"] = 0
	prof.save()
	quit(0 if ok else 1)
