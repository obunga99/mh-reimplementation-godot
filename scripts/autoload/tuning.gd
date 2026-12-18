extends Node
## Tuning autoload: single source of truth for numeric gameplay values.
## Loads res://config/tuning.json and exposes dotted lookups with defaults.

const TUNING_PATH := "res://config/tuning.json"

var data: Dictionary = {}
var load_error: String = ""


func _ready() -> void:
	reload()


func reload() -> void:
	load_error = ""
	if not FileAccess.file_exists(TUNING_PATH):
		load_error = "Missing %s" % TUNING_PATH
		push_error(load_error)
		data = {}
		return
	var text := FileAccess.get_file_as_string(TUNING_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		load_error = "Could not parse %s" % TUNING_PATH
		push_error(load_error)
		data = {}
		return
	data = parsed


func value(path: String, fallback = null):
	## Look up a dotted path, e.g. "player.speeds.walk".
	var parts := path.split(".")
	var node = data
	for part in parts:
		if typeof(node) != TYPE_DICTIONARY or not node.has(part):
			return fallback
		node = node[part]
	return node


func num(path: String, fallback: float = 0.0) -> float:
	return float(value(path, fallback))


func whole(path: String, fallback: int = 0) -> int:
	return int(value(path, fallback))


func flag(path: String, fallback: bool = false) -> bool:
	return bool(value(path, fallback))


func section(path: String) -> Dictionary:
	var v = value(path, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


func weapons() -> Dictionary:
	return section("weapons")


func weapon_definition(weapon_id: String) -> Dictionary:
	return section("weapons.%s" % weapon_id)
