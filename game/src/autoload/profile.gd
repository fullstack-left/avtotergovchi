extends Node
## The player's career between sessions (user://profile.json): money (so'm),
## coins (tanga), experience and rank, the tools bought, the record of the
## shifts. Numbers are docs/05-iqtisod-va-rivojlanish.md's (that table is
## the source; change them there first).

signal changed

## The save. Automated checks (--test-..., --bg, --shots, --perf) keep their own,
## so they never touch the player's career.
var PATH := "user://profile.json"
## [name key, experience needed, shift pay (so'm)] - docs/05 section 4.
const RANKS := [
	["rank.0", 0, 200000], ["rank.1", 1500, 300000], ["rank.2", 5000, 400000], ["rank.3", 12000, 550000],
	["rank.4", 25000, 700000], ["rank.5", 45000, 900000], ["rank.6", 80000, 1200000]]
## Tools (docs/05 section 3.1): price in so'm, the rank that unlocks it.
## The radar is on the belt from the start in this build (in the story it
## is the M2.1 gift); "radar2" measures on the move and further.
const TOOLS := {
	"planshet": {"price": 0, "rank": 0, "icon": "docs"},
	"radar": {"price": 0, "rank": 0, "icon": "radar"},
	"fonar": {"price": 400000, "rank": 1, "icon": "lights"},
	"alko": {"price": 1200000, "rank": 1, "icon": "warn"},
	"taumetr": {"price": 1500000, "rank": 1, "icon": "info"},
	"radar2": {"price": 2500000, "rank": 1, "icon": "radar"},
	"bodycam": {"price": 3000000, "rank": 2, "icon": "record"},
}
## Rewards per decision (docs/05 section 2): [so'm, experience].
const REWARD := {
	"light": [15000, 20], "medium": [30000, 35], "heavy": [60000, 60], "hidden": [40000, 40],
	"warning": [5000, 15], "help": [20000, 30], "chase": [250000, 200],
}

var data := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test-") or arg == "--bg" or arg.begins_with("--shots") or arg == "--perf":
			PATH = "user://profile_test.json"
	_load()


func _defaults() -> Dictionary:
	return {"money": 0, "coins": 0, "xp": 0, "tools": ["planshet", "radar"], "honesty": 50, "trust": 50,
			"suspicion": 0, "stats": {"shifts": 0, "stops": 0, "protocols": 0, "warnings": 0, "released": 0,
			"wrong": 0, "bribes_refused": 0, "bribes_taken": 0, "chases": 0, "escaped": 0, "radar": 0,
			"recorded": 0, "decisions_ok": 0, "decisions_bad": 0},
			# Bests of one shift (the end-of-shift report's "new record").
			"records": {}}


func _load() -> void:
	data = _defaults()
	# The save, or the copy kept before it (a save cut off by the phone
	# killing the game must not cost the career).
	var parsed: Variant = null
	for path in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(path):
			var text := FileAccess.get_file_as_string(path)
			if text.strip_edges().begins_with("{"):
				parsed = JSON.parse_string(text)
				if parsed is Dictionary:
					break
	if parsed is Dictionary:
		for k in parsed:
			data[k] = parsed[k]
		var st: Dictionary = _defaults()["stats"]
		for k in st:
			if not (data["stats"] as Dictionary).has(k):
				data["stats"][k] = 0


## Written whole to a new file first, then put in place, the last good one
## kept as .bak: a save cut off half way never leaves a broken profile.
func save() -> void:
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var file := PATH.get_file()
	if dir.file_exists(file):
		if FileAccess.get_file_as_string(PATH).strip_edges().begins_with("{"):
			dir.remove(file + ".bak")
			dir.rename(file, file + ".bak")
		else:
			dir.remove(file)
	dir.rename(file + ".tmp", file)


func money() -> int:
	return int(data["money"])


func coins() -> int:
	return int(data["coins"])


func xp() -> int:
	return int(data["xp"])


func rank_index() -> int:
	var r := 0
	for i in RANKS.size():
		if xp() >= int(RANKS[i][1]):
			r = i
	return r


func rank_name() -> String:
	return Loc.t(str(RANKS[rank_index()][0]))


## Experience still needed for the next rank (0 at the top).
func xp_to_next() -> int:
	var r := rank_index()
	if r >= RANKS.size() - 1:
		return 0
	return int(RANKS[r + 1][1]) - xp()


func shift_pay() -> int:
	return int(RANKS[rank_index()][2])


func has_tool(id: String) -> bool:
	return id in (data["tools"] as Array)


func can_buy(id: String) -> bool:
	var t: Dictionary = TOOLS.get(id, {})
	return not t.is_empty() and not has_tool(id) and money() >= int(t["price"]) and rank_index() >= int(t["rank"])


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	data["money"] = money() - int(TOOLS[id]["price"])
	(data["tools"] as Array).append(id)
	save()
	changed.emit()
	return true


## Pays a decision's reward (REWARD key) or an amount; returns [so'm, xp].
func reward(kind: String, factor := 1.0) -> Array:
	var r: Array = REWARD.get(kind, [0, 0])
	var m := roundi(float(r[0]) * factor)
	var x := roundi(float(r[1]) * factor)
	var before := rank_index()
	data["money"] = money() + m
	data["xp"] = xp() + x
	if rank_index() > before:
		data["coins"] = coins() + 5
	save()
	changed.emit()
	return [m, x]


func add_money(amount: int) -> void:
	data["money"] = maxi(money() + amount, 0)
	save()
	changed.emit()


func stat(key: String, add := 1) -> void:
	var st: Dictionary = data["stats"]
	st[key] = int(st.get(key, 0)) + add
	save()


## A shift's value for a record (Profile "records"): true when it beats the
## best so far (and is kept as the new one).
func best(key: String, value: int) -> bool:
	if not (data.get("records") is Dictionary):
		data["records"] = {}
	var r: Dictionary = data["records"]
	if value <= 0 or value <= int(r.get(key, 0)):
		return false
	r[key] = value
	save()
	return true


func adjust(key: String, delta: int) -> void:
	data[key] = clampi(int(data.get(key, 50)) + delta, 0, 100)
	save()
	changed.emit()


static func som(amount: int) -> String:
	## 1250000 -> "1 250 000 so'm"
	var s := str(absi(amount))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if amount < 0 else "") + s + out + " so‘m"
