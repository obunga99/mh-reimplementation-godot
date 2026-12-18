class_name ProfileStore
extends RefCounted
## JSON profile persistence: settings, campaign progress, touch layout, input bindings.
## Pure class with an injectable path so tests can use a temporary user:// file.

const PROFILE_VERSION := 1

var path: String
var data: Dictionary = {}
var _default_layout: Dictionary = {}


func _init(profile_path: String = "user://profile.json", default_touch_layout: Dictionary = {}) -> void:
	path = profile_path
	_default_layout = default_touch_layout.duplicate(true)


static func default_settings() -> Dictionary:
	return {
		"look_sensitivity": 1.0,
		"invert_x": false,
		"invert_y": false,
		"camera_lock": false,
		"gore": "full",
		"grain": 0.35,
		"scanlines": 0.22,
		"static": 0.06,
		"fx_grain": true,
		"fx_scanlines": true,
		"fx_static": true,
		"respawn_mode": "checkpoint",
		"master_volume": 1.0,
		"music_volume": 0.8,
		"sfx_volume": 1.0,
		"ambient_volume": 0.75,
		"video_volume": 0.9,
		"skip_video": true,
		"touch_mode": "auto",
		"show_fps": false,
		"debug_overlay": false,
	}


func _default_touch_layout() -> Dictionary:
	var layout := {}
	if _default_layout.is_empty():
		layout = {
			"stick": {"x": 0.11, "y": 0.76, "scale": 1.0},
			"look": {"x": 0.62, "y": 0.5, "scale": 1.0},
			"attack": {"x": 0.86, "y": 0.74, "scale": 1.0},
			"execute": {"x": 0.76, "y": 0.84, "scale": 1.0},
			"interact": {"x": 0.88, "y": 0.58, "scale": 0.95},
			"crouch": {"x": 0.7, "y": 0.64, "scale": 0.95},
			"sprint": {"x": 0.79, "y": 0.52, "scale": 0.95},
			"peek": {"x": 0.62, "y": 0.74, "scale": 0.9},
			"pause": {"x": 0.94, "y": 0.12, "scale": 0.8},
			"tap": {"x": 0.6, "y": 0.87, "scale": 0.85},
			"throw": {"x": 0.5, "y": 0.88, "scale": 0.85},
		}
	else:
		for key in _default_layout.keys():
			var raw = _default_layout[key]
			if typeof(raw) == TYPE_ARRAY and raw.size() >= 3:
				layout[key] = {"x": float(raw[0]), "y": float(raw[1]), "scale": float(raw[2])}
			elif typeof(raw) == TYPE_DICTIONARY:
				layout[key] = {
					"x": float(raw.get("x", 0.5)),
					"y": float(raw.get("y", 0.5)),
					"scale": float(raw.get("scale", 1.0)),
				}
			else:
				layout[key] = {"x": 0.5, "y": 0.5, "scale": 1.0}
	return layout


func defaults() -> Dictionary:
	return {
		"version": PROFILE_VERSION,
		"settings": default_settings(),
		"progress": {
			"unlocked": 0,
			"stars": {},
			"best_scores": {},
			"intro_seen": false,
		},
		"touch_layout": _default_touch_layout(),
		"bindings": {},
	}


func load_profile() -> Dictionary:
	var defaults_dict := defaults()
	data = defaults_dict.duplicate(true)
	if not FileAccess.file_exists(path):
		return data
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Profile at %s is not valid JSON; using defaults." % path)
		return data
	data = _merged(defaults_dict, parsed)
	# Sanitize touch entries.
	var layout: Dictionary = data.get("touch_layout", {})
	for key in layout.keys():
		var entry = layout[key]
		if typeof(entry) != TYPE_DICTIONARY:
			layout[key] = {"x": 0.5, "y": 0.5, "scale": 1.0}
		else:
			entry["x"] = clampf(float(entry.get("x", 0.5)), 0.0, 1.0)
			entry["y"] = clampf(float(entry.get("y", 0.5)), 0.0, 1.0)
			entry["scale"] = clampf(float(entry.get("scale", 1.0)), 0.5, 2.2)
	return data


static func _merged(base: Dictionary, override: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for key in override.keys():
		var val = override[key]
		if typeof(val) == TYPE_DICTIONARY and typeof(out.get(key)) == TYPE_DICTIONARY:
			out[key] = _merged(out[key], val)
		else:
			out[key] = val
	return out


func save_profile() -> bool:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write profile temp file: %s" % temp_path)
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return false
	var rename_err := dir.rename(temp_path.get_file(), path.get_file())
	if rename_err != OK:
		# Some platforms refuse to rename over an existing file; write directly.
		var direct := FileAccess.open(path, FileAccess.WRITE)
		if direct == null:
			return false
		direct.store_string(JSON.stringify(data, "  "))
		direct.close()
		DirAccess.remove_absolute(temp_path)
	return true


func get_settings() -> Dictionary:
	return data.get("settings", {})


func get_progress() -> Dictionary:
	return data.get("progress", {})


func get_touch_layout() -> Dictionary:
	return data.get("touch_layout", {})


func set_touch_control(control_id: String, x_norm: float, y_norm: float, scale: float) -> void:
	var layout: Dictionary = data.get("touch_layout", {})
	layout[control_id] = {
		"x": clampf(x_norm, 0.0, 1.0),
		"y": clampf(y_norm, 0.0, 1.0),
		"scale": clampf(scale, 0.5, 2.2),
	}
	data["touch_layout"] = layout


func reset_touch_layout() -> void:
	data["touch_layout"] = _default_touch_layout()


func record_result(scene_id: String, scene_index: int, stars: int, total_score: float) -> void:
	var progress: Dictionary = data.get("progress", {})
	progress["stars"] = progress.get("stars", {})
	var stars_map: Dictionary = progress["stars"]
	var previous := int(stars_map.get(scene_id, 0))
	if stars > previous:
		stars_map[scene_id] = stars
	var best: Dictionary = progress.get("best_scores", {})
	if total_score > float(best.get(scene_id, 0.0)):
		best[scene_id] = total_score
	progress["best_scores"] = best
	progress["unlocked"] = maxi(int(progress.get("unlocked", 0)), scene_index + 1)
	data["progress"] = progress


func get_setting(key: String, fallback = null):
	var settings: Dictionary = data.get("settings", {})
	return settings.get(key, fallback)


func set_setting(key: String, value) -> void:
	var settings: Dictionary = data.get("settings", {})
	settings[key] = value
	data["settings"] = settings
