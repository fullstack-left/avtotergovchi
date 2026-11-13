class_name ModelPreload
## The vehicle models read from disk on worker threads while the main thread
## builds (or loads) the town (docs/11-unumdorlik-rejasi.md, C4).
##
## TrafficSystem.setup makes every traffic car's full model at load: most of
## that time was ResourceLoader reading the car scenes (each GLB the first
## time, ~10-40 ms a model on a PC). Requested here at the start of the
## patrol's load, they are in the resource cache by the time the player's car
## and the traffic are made, and their plain load() calls return at once (a
## load() of a path still loading waits for that load instead of starting
## another). Making the near models only when first needed (lazily) was
## measured and dropped: see docs/11, C4.

static var _paths: PackedStringArray = []


## Starts the threaded loads: the player's car, every traffic model (near,
## shadow proxy, far, baked far LODs). --no-model-preload turns it off
## (before / after measurements).
static func start(player_car_id: String) -> void:
	if "--no-model-preload" in OS.get_cmdline_user_args():
		return
	# The headless (dummy) renderer's mesh storage is not thread-safe: loads
	# on two threads there corrupt mesh RIDs ("Attempting to initialize the
	# wrong RID"). The real renderers' storage is.
	if DisplayServer.get_name() == "headless":
		return
	var want: Array[String] = []
	if Car.MODELS.has(player_car_id):
		want.append(str(Car.MODELS[player_car_id]["path"]))
	for m: Array in TrafficSystem.MODELS:
		var spec: Dictionary = Car.MODELS.get(str(m[0]), {})
		for key in ["path", "lod"]:
			if spec.has(key):
				want.append(str(spec[key]))
		want.append(str(m[1]))
		want.append(TrafficSystem.FAR_BAKED_DIR + str(m[1]).get_file().get_basename() + ".res")
	for p in want:
		if _paths.has(p) or not ResourceLoader.exists(p) or ResourceLoader.has_cached(p):
			continue
		if ResourceLoader.load_threaded_request(p) == OK:
			_paths.append(p)


## Hands back the finished loads' tokens (the resources stay in the cache
## while the cars hold them); one still loading is left to finish on its own.
static func finish() -> void:
	var left: PackedStringArray = []
	for p in _paths:
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED or st == ResourceLoader.THREAD_LOAD_FAILED:
			ResourceLoader.load_threaded_get(p)
		elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			left.append(p)
	_paths = left
