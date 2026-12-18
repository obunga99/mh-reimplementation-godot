extends Node
## GameSession autoload: campaign manifest, scene selection, and current level data.

const CAMPAIGN_PATH := "res://content/campaign.json"

var campaign: Array = []
var current_index: int = 0
var current_entry: Dictionary = {}
var current_level: Dictionary = {}


func _ready() -> void:
	load_campaign()


func load_campaign() -> void:
	campaign.clear()
	if not FileAccess.file_exists(CAMPAIGN_PATH):
		push_error("Campaign file missing: %s" % CAMPAIGN_PATH)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("scenes")) != TYPE_ARRAY:
		push_error("Campaign file invalid: %s" % CAMPAIGN_PATH)
		return
	for i in parsed["scenes"].size():
		var entry = parsed["scenes"][i]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if not entry.has("scene_index"):
			entry["scene_index"] = i
		campaign.append(entry)


func scene_count() -> int:
	return campaign.size()


func main_scene_count() -> int:
	return int(Tuning.value("campaign.main_scenes", 20))


func bonus_scene_count() -> int:
	return int(Tuning.value("campaign.bonus_scenes", 4))


func get_entry(index: int) -> Dictionary:
	if index < 0 or index >= campaign.size():
		return {}
	return campaign[index]


func is_unlocked(index: int) -> bool:
	if index <= 0:
		return true
	return SaveManager.is_scene_unlocked(index)


func load_level_for_entry(entry: Dictionary) -> Dictionary:
	var level: Dictionary = {}
	var generated := false
	var has_level_file := entry.has("level") and str(entry.get("level")) != ""
	if has_level_file:
		level = AssetProvider.load_level(str(entry["level"]))
	if level.is_empty() and entry.has("generator"):
		level = LevelGenerator.build(entry, Tuning.data)
		generated = true
	if level.is_empty():
		# Never crash on a missing or broken campaign asset: build a deterministic fallback.
		push_warning("GameSession: falling back to a generated level for scene %s." % str(entry.get("id", "?")))
		var fallback_entry := entry.duplicate(true)
		fallback_entry["generator"] = entry.get("generator", {
			"seed": 4242 + int(entry.get("scene_index", 0)) * 13,
			"size": 38.0,
			"enemies": 3,
			"par_seconds": 180.0,
		})
		level = LevelGenerator.build(fallback_entry, Tuning.data)
		generated = true
	level["id"] = str(level.get("id", entry.get("id", "scene_%d" % int(entry.get("scene_index", 0)))))
	level["name"] = str(level.get("name", entry.get("name", level["id"])))
	level["scene_index"] = int(entry.get("scene_index", level.get("scene_index", 0)))
	level["par_seconds"] = float(entry.get("par_seconds", level.get("par_seconds", Tuning.num("scoring.speed_par_seconds", 180.0))))
	level["campaign_id"] = str(entry.get("id", level["id"]))
	if not level.has("generated") and generated:
		level["generated"] = true
	var errors := LevelBlueprint.validate(level)
	if not errors.is_empty():
		push_warning("Level validation warnings for %s: %s" % [str(level["id"]), "; ".join(errors)])
	return level


func prepare_scene(index: int) -> Dictionary:
	current_index = clampi(index, 0, maxi(campaign.size() - 1, 0))
	if campaign.is_empty():
		current_entry = {}
		current_level = {}
		return {}
	current_entry = campaign[current_index]
	current_level = load_level_for_entry(current_entry)
	return current_level


func entry_id(index: int) -> String:
	var entry := get_entry(index)
	return str(entry.get("id", "scene_%d" % index))


func next_index() -> int:
	return mini(current_index + 1, campaign.size() - 1)


func has_next() -> bool:
	return current_index + 1 < campaign.size()
