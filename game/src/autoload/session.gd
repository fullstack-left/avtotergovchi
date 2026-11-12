extends Node
## What the player chose in the menu and the scene changes between the menu
## and the patrol (each behind the loading page).

enum Mode { PATROL, FREE }

const PATROL_SCENE := "res://scenes/patrol.tscn"
const MENU_SCENE := "res://scenes/main.tscn"

var mode: Mode = Mode.PATROL
## The town to load (data/city/<id>.json).
var city_id := "region"
## Where the shift starts: "navkent" (the old town), "post" (the YPX post on
## the Tolzor road), "tolzor" (the small town at its end).
var start_at := "navkent"

## Car preset forced from the command line (automated checks); "" = settings.
var car_override := ""


func _ready() -> void:
	start_at = str(Settings.get_value("start_at"))
	# Automated checks open the patrol directly:  -- --car=cobalt_at --mode=free
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = Mode.FREE if arg.substr(7) == "free" else Mode.PATROL
		elif arg.begins_with("--car="):
			car_override = arg.substr(6)
		elif arg.begins_with("--city="):
			city_id = arg.substr(7)


func start_patrol(p_mode := Mode.PATROL) -> void:
	mode = p_mode
	await Loading.cover("load.patrol")
	get_tree().change_scene_to_file(PATROL_SCENE)


func back_to_menu() -> void:
	get_tree().paused = false
	await Loading.cover("load.menu")
	get_tree().change_scene_to_file(MENU_SCENE)


func restart_drive() -> void:
	get_tree().paused = false
	await Loading.cover("load.patrol")
	get_tree().reload_current_scene()


## The patrol car's physics preset (Car.MODELS / the native presets).
func car_id() -> String:
	var cid := car_override if car_override != "" else str(Settings.get_value("car"))
	if cid == "onix" and str(Settings.get_value("onix_gearbox")) == "auto":
		return "onix_at"
	return cid


func city_path() -> String:
	return "res://data/city/%s.json" % city_id
