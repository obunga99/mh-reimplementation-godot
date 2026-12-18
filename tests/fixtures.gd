class_name TestFixtures
extends RefCounted
## Shared fixture loaders for headless tests.

static var _tuning_cache: Dictionary = {}


static func tuning() -> Dictionary:
	if not _tuning_cache.is_empty():
		return _tuning_cache
	var text := FileAccess.get_file_as_string("res://config/tuning.json")
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TestFixtures: could not parse tuning.json")
		return {}
	_tuning_cache = parsed
	return _tuning_cache


static func sample_level() -> Dictionary:
	return LevelBlueprint.load_json_file("res://content/levels/sample_cannery.json")


static func campaign() -> Dictionary:
	return LevelBlueprint.load_json_file("res://content/campaign.json")
