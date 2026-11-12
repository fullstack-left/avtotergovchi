extends SceneTree
## Prints the road network's derived data (no autoloads needed):
##   godot --headless --path game --script res://tests/net_report.gd


func _init() -> void:
	var net := RoadNetwork.load_file("res://data/city/navkent.json")
	print("nodes=%d edges=%d blocks=%d lanes=%d connectors=%d" % [net.nodes.size(), net.edges.size(),
			net.blocks.size(), net.lanes.size(), net.connectors.size()])
	var total := 0.0
	for b in net.blocks:
		var c := Vector2.ZERO
		for p in b["poly"]:
			c += p
		c /= (b["poly"] as PackedVector2Array).size()
		print("block area=%9.0f outer=%s pts=%d centre=(%.0f, %.0f)" % [b["area"], b["outer"],
				(b["poly"] as PackedVector2Array).size(), c.x, c.y])
		if not b["outer"]:
			total += float(b["area"])
	print("inner area total=%.0f (bounds %.0f)" % [total, net.bounds.get_area()])
	var bad := 0
	for l in net.lanes:
		if (l["next"] as Array).is_empty():
			bad += 1
			var nd: Dictionary = net.nodes[l["to_node"]]
			var turns := []
			for o in nd["out"]:
				var e: Dictionary = net.edges[o["edge"]]
				turns.append("%s(%.0f deg)" % [e["type"], rad_to_deg((l["dir"] as Vector2).angle_to(o["dir"]))])
			print("  dead lane %d edge %d %s index %d/%d at node %d %s: outs %s" % [l["id"], l["edge"],
					net.edges[l["edge"]]["type"], l["index"], l["count"], nd["id"], nd["p"], turns])
	print("lanes without a way on: %d" % bad)
	quit()
