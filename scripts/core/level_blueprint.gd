class_name LevelBlueprint
extends RefCounted
## Schema validation and small helpers for level JSON files.

const REQUIRED_KEYS := ["schema_version", "id", "bounds", "player_spawn", "enemies", "objectives", "exit_trigger"]
const KNOWN_OBJECTIVES := ["kill_all", "kill_target", "reach", "avoid_detection", "avoid_alerts"]


static func load_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


static func vec3(raw, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(raw) == TYPE_VECTOR3:
		return raw
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return fallback


static func vec2(raw, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(raw) == TYPE_VECTOR2:
		return raw
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return fallback


static func _is_number_list(raw, min_size: int) -> bool:
	if typeof(raw) != TYPE_ARRAY or raw.size() < min_size:
		return false
	for item in raw:
		if typeof(item) != TYPE_INT and typeof(item) != TYPE_FLOAT:
			return false
	return true


static func _is_polygon_points(raw) -> bool:
	if typeof(raw) != TYPE_ARRAY or raw.size() < 3:
		return false
	for point in raw:
		if not _is_number_list(point, 2):
			return false
	return true


static func validate(data: Dictionary) -> Array:
	var errors: Array = []
	if data.is_empty():
		errors.append("level data is empty or not a JSON object")
		return errors
	for key in REQUIRED_KEYS:
		if not data.has(key):
			errors.append("missing required key: %s" % key)
	if data.has("player_spawn"):
		var spawn = data["player_spawn"]
		if typeof(spawn) != TYPE_DICTIONARY or not _is_number_list(spawn.get("position"), 3):
			errors.append("player_spawn.position must be [x, y, z]")
	if data.has("bounds"):
		var bounds = data["bounds"]
		if typeof(bounds) != TYPE_DICTIONARY or not _is_number_list(bounds.get("size"), 3):
			errors.append("bounds.size must be [x, y, z]")
		elif float(bounds["size"][0]) <= 0.0 or float(bounds["size"][2]) <= 0.0:
			errors.append("bounds.size must be positive")
	if data.has("lighting"):
		var lighting = data["lighting"]
		if typeof(lighting) != TYPE_DICTIONARY:
			errors.append("lighting must be an object")
		else:
			for poly in lighting.get("shadow_polygons", []):
				if not _is_polygon_points(poly.get("points")):
					errors.append("shadow polygon %s needs at least 3 points" % str(poly.get("id", "?")))
			for zone in lighting.get("light_zones", []):
				if not _is_polygon_points(zone.get("points")):
					errors.append("light zone %s needs at least 3 points" % str(zone.get("id", "?")))
	if data.has("surfaces") and typeof(data["surfaces"]) != TYPE_ARRAY:
		errors.append("surfaces must be an array")
	if data.has("enemies"):
		if typeof(data["enemies"]) != TYPE_ARRAY:
			errors.append("enemies must be an array")
		else:
			var seen := {}
			for enemy in data["enemies"]:
				if typeof(enemy) != TYPE_DICTIONARY:
					errors.append("enemy entry must be an object")
					continue
				var eid := str(enemy.get("id", ""))
				if eid == "":
					errors.append("enemy is missing an id")
				elif seen.has(eid):
					errors.append("duplicate enemy id: %s" % eid)
				seen[eid] = true
				if not _is_number_list(enemy.get("spawn"), 3):
					errors.append("enemy %s spawn must be [x, y, z]" % eid)
				for wp in enemy.get("patrol", []):
					if typeof(wp) == TYPE_DICTIONARY:
						if not _is_number_list(wp.get("position"), 3):
							errors.append("enemy %s has an invalid waypoint" % eid)
					elif not _is_number_list(wp, 3):
						errors.append("enemy %s has an invalid waypoint" % eid)
	if data.has("pickups"):
		if typeof(data["pickups"]) != TYPE_ARRAY:
			errors.append("pickups must be an array")
		else:
			for pickup in data["pickups"]:
				if typeof(pickup) != TYPE_DICTIONARY:
					errors.append("pickup entry must be an object")
				elif str(pickup.get("weapon", "")) == "":
					errors.append("pickup is missing weapon")
				elif not _is_number_list(pickup.get("position"), 3):
					errors.append("pickup %s position must be [x, y, z]" % str(pickup.get("id", "?")))
	if data.has("objectives"):
		if typeof(data["objectives"]) != TYPE_ARRAY or data["objectives"].is_empty():
			errors.append("objectives must be a non-empty array")
		else:
			for objective in data["objectives"]:
				if typeof(objective) != TYPE_DICTIONARY:
					errors.append("objective must be an object")
					continue
				var kind := str(objective.get("type", ""))
				if not KNOWN_OBJECTIVES.has(kind):
					errors.append("objective %s has unknown type %s" % [str(objective.get("id", "?")), kind])
				if str(objective.get("id", "")) == "":
					errors.append("objective is missing an id")
	if data.has("exit_trigger"):
		var exit_data = data["exit_trigger"]
		if typeof(exit_data) != TYPE_DICTIONARY or not _is_number_list(exit_data.get("position"), 3):
			errors.append("exit_trigger.position must be [x, y, z]")
	if data.has("checkpoints"):
		if typeof(data["checkpoints"]) != TYPE_ARRAY:
			errors.append("checkpoints must be an array")
		else:
			for cp in data["checkpoints"]:
				if typeof(cp) != TYPE_DICTIONARY or not _is_number_list(cp.get("position"), 3):
					errors.append("checkpoint needs position [x, y, z]")
	return errors
