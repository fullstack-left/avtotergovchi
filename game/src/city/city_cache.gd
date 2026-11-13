class_name CityCache
extends Resource
## The built town on disk (docs/11-unumdorlik-rejasi.md, C3): CityBuilder's
## chunk meshes, collision faces and the data that comes out of the build
## (lamp heads, radars, people, trees, crosswalks...), saved after the first
## build to user://city_cache/<city>_q<quality>[_lite].res and loaded instead
## of building.
##
## The key (`key_for`) is the hash of the city's JSON, the quality, the lite
## flag, CityBuilder.CACHE_VERSION, the engine and the game's version; in an
## editor build also of the builder scripts and the street props, so a code
## change never loads a stale town while developing. An exported game knows
## only CACHE_VERSION and its version: bump CACHE_VERSION whenever the
## geometry or the saved data could come out different.
##
## A cut-off write never loads: the manifest (<slot>.json: key, size, md5)
## is removed first, the resource is written to a temporary file, checked
## and renamed, and only then the manifest is written (temporary + rename).
## On load the manifest's key, the file's size and md5 and the resource's
## own contents are checked; anything wrong is a miss (rebuild, overwrite).

const DIR := "user://city_cache"
## Files whose content shapes the geometry, hashed into the key in editor
## builds (an exported game compiles its scripts, so it can't read them).
const DEV_INPUTS := ["res://src/city/city_builder.gd", "res://src/city/block_builder.gd",
		"res://src/city/rural_builder.gd", "res://src/city/road_network.gd", "res://src/city/city_cache.gd",
		"res://src/util/mesh_util.gd", "res://src/util/proc_geo.gd"]
const PROPS_DIR := "res://assets/props"

## Why the last fetch missed (for the log): "", "none", "stale", "size",
## "md5", "load", "invalid".
static var last_reason := ""
## What the last key was made of (saved in the manifest: a stale miss logs
## what changed).
static var last_inputs: PackedStringArray = []

@export var key := ""
## Chunk coordinates (x, y pairs) in build order.
@export var chunks := PackedInt32Array()
## Per mesh: its chunk (index into `chunks`) and material key.
@export var mesh_chunk := PackedInt32Array()
@export var mesh_keys := PackedStringArray()
@export var meshes: Array[Mesh] = []
## Per mesh: its vertex count (0 for an empty one), checked on load.
@export var mesh_verts := PackedInt32Array()
## Collision: chunk coordinates (x, y pairs) and the triangles of each.
@export var face_chunks := PackedInt32Array()
@export var faces: Array[PackedVector3Array] = []
## Everything else the build produced (CityBuilder._side_data).
@export var data := {}


static func enabled() -> bool:
	# The browser keeps user:// in IndexedDB and may not read meshes back.
	return not OS.has_feature("web") and not "--no-city-cache" in OS.get_cmdline_user_args()


static func key_for(source: String, quality: int, lite: bool) -> String:
	var parts := PackedStringArray([str(CityBuilder.CACHE_VERSION), str(Engine.get_version_info().get("string", "")),
			str(ProjectSettings.get_setting("application/config/version", "")), "q%d" % quality,
			"lite" if lite else "full", source, FileAccess.get_md5(source)])
	if OS.has_feature("editor"):
		for f: String in DEV_INPUTS:
			parts.append(f.get_file() + ":" + FileAccess.get_md5(f))
		var d := DirAccess.open(PROPS_DIR)
		if d:
			var files := d.get_files()
			files.sort()
			for f in files:
				if f.ends_with(".glb") or f.ends_with(".glb.import") or f.ends_with(".png"):
					parts.append(f + ":" + FileAccess.get_md5(PROPS_DIR.path_join(f)))
	last_inputs = parts
	return "|".join(parts).md5_text()


## The file name for a city at a quality: each level its own (a phone that
## switches levels, or two runs side by side, do not overwrite each other).
## At most 3 levels x lite, ~7 MB each.
static func slot(source: String, quality: int, lite: bool) -> String:
	return "%s_q%d%s" % [source.get_file().get_basename(), quality, "_lite" if lite else ""]


## The cached town for `key`, or null (a miss; `last_reason` says why).
static func fetch(id: String, p_key: String) -> CityCache:
	last_reason = ""
	var man_path := DIR.path_join(id + ".json")
	var res_path := DIR.path_join(id + ".res")
	if not FileAccess.file_exists(man_path) or not FileAccess.file_exists(res_path):
		last_reason = "none"
		return null
	var man: Variant = JSON.parse_string(FileAccess.get_file_as_string(man_path))
	if typeof(man) != TYPE_DICTIONARY or str(man.get("key", "")) != p_key:
		last_reason = "stale"
		if typeof(man) == TYPE_DICTIONARY and man.has("inputs"):
			var was: Array = man["inputs"]
			var changed := PackedStringArray()
			for x in last_inputs:
				if not was.has(x):
					changed.append(x)
			print("CITY cache stale, changed: %s" % ", ".join(changed))
		return null
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null or f.get_length() != int(man.get("size", -1)):
		last_reason = "size"
		return null
	f.close()
	if FileAccess.get_md5(res_path) != str(man.get("md5", "")):
		last_reason = "md5"
		return null
	var c := ResourceLoader.load(res_path, "", ResourceLoader.CACHE_MODE_IGNORE) as CityCache
	if c == null:
		last_reason = "load"
		return null
	if c.key != p_key or not c._valid():
		last_reason = "invalid"
		return null
	return c


## Writes the town to the slot; returns OK or the first error. Never leaves
## a manifest that points at an incomplete file.
static func store(id: String, c: CityCache) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(DIR)
	if err != OK:
		return err
	var man_path := DIR.path_join(id + ".json")
	var res_path := DIR.path_join(id + ".res")
	var res_tmp := DIR.path_join(id + ".tmp.res")
	var man_tmp := DIR.path_join(id + ".tmp.json")
	_remove(man_path)
	_remove(res_tmp)
	err = ResourceSaver.save(c, res_tmp, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		_remove(res_tmp)
		return err
	var f := FileAccess.open(res_tmp, FileAccess.READ)
	if f == null:
		return FileAccess.get_open_error()
	var size := f.get_length()
	f.close()
	var md5 := FileAccess.get_md5(res_tmp)
	_remove(res_path)
	err = DirAccess.rename_absolute(res_tmp, res_path)
	if err != OK:
		_remove(res_tmp)
		return err
	var mf := FileAccess.open(man_tmp, FileAccess.WRITE)
	if mf == null:
		return FileAccess.get_open_error()
	mf.store_string(JSON.stringify({"key": c.key, "size": size, "md5": md5, "version": CityBuilder.CACHE_VERSION,
			"inputs": last_inputs}))
	mf.close()
	return DirAccess.rename_absolute(man_tmp, man_path)


static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func vertex_count(m: Mesh) -> int:
	return m.surface_get_array_len(0) if m.get_surface_count() > 0 else 0


## The resource holds what a complete save holds.
func _valid() -> bool:
	var nc := chunks.size() / 2
	if chunks.size() % 2 != 0 or nc == 0 or meshes.is_empty():
		return false
	if mesh_chunk.size() != meshes.size() or mesh_keys.size() != meshes.size() or mesh_verts.size() != meshes.size():
		return false
	for i in meshes.size():
		if meshes[i] == null or vertex_count(meshes[i]) != mesh_verts[i]:
			return false
		if mesh_chunk[i] < 0 or mesh_chunk[i] >= nc:
			return false
	if face_chunks.size() != faces.size() * 2:
		return false
	for tris in faces:
		if tris.size() % 3 != 0:
			return false
	for k in CityBuilder.SIDE_KEYS:
		if not data.has(k):
			return false
	return true
