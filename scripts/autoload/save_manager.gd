extends Node
## SaveManager autoload: wraps ProfileStore, applies settings and input bindings.

signal settings_changed
signal progress_changed
signal touch_layout_changed

const PROFILE_PATH := "user://profile.json"

var store: ProfileStore
var settings: Dictionary = {}
var progress: Dictionary = {}
var touch_layout: Dictionary = {}
var _default_events: Dictionary = {}


func _ready() -> void:
	_capture_default_input_events()
	load_profile()


func _capture_default_input_events() -> void:
	_default_events.clear()
	for action in InputMap.get_actions():
		if str(action).begins_with("ui_"):
			continue
		var copies: Array = []
		for ev in InputMap.action_get_events(action):
			copies.append(ev.duplicate())
		_default_events[action] = copies


func load_profile() -> void:
	var default_layout: Dictionary = Tuning.value("touch.default_layout", {})
	store = ProfileStore.new(PROFILE_PATH, default_layout)
	store.load_profile()
	_sync_from_store()
	apply_input_bindings()
	settings_changed.emit()
	progress_changed.emit()
	touch_layout_changed.emit()


func _sync_from_store() -> void:
	settings = store.get_settings()
	progress = store.get_progress()
	touch_layout = store.get_touch_layout()


func save() -> bool:
	var ok := store.save_profile()
	_sync_from_store()
	return ok


func setting(key: String, fallback = null):
	return settings.get(key, fallback)


func set_setting(key: String, value, persist: bool = true) -> void:
	store.set_setting(key, value)
	_sync_from_store()
	if persist:
		store.save_profile()
	settings_changed.emit()


func get_progress() -> Dictionary:
	return progress


func is_scene_unlocked(scene_index: int) -> bool:
	return scene_index <= int(progress.get("unlocked", 0))


func stars_for(scene_id: String) -> int:
	var stars_map: Dictionary = progress.get("stars", {})
	return int(stars_map.get(scene_id, 0))


func record_scene_result(scene_id: String, scene_index: int, stars: int, total_score: float) -> void:
	store.record_result(scene_id, scene_index, stars, total_score)
	store.save_profile()
	_sync_from_store()
	progress_changed.emit()


func mark_intro_seen() -> void:
	store.data["progress"]["intro_seen"] = true
	store.save_profile()
	_sync_from_store()


func intro_seen() -> bool:
	return bool(progress.get("intro_seen", false))


func get_touch_control(control_id: String) -> Dictionary:
	var layout: Dictionary = touch_layout
	if layout.has(control_id):
		return layout[control_id]
	return {"x": 0.5, "y": 0.5, "scale": 1.0}


func set_touch_control(control_id: String, x_norm: float, y_norm: float, scale: float, persist: bool = true) -> void:
	store.set_touch_control(control_id, x_norm, y_norm, scale)
	_sync_from_store()
	if persist:
		store.save_profile()
	touch_layout_changed.emit()


func reset_touch_layout(persist: bool = true) -> void:
	store.reset_touch_layout()
	_sync_from_store()
	if persist:
		store.save_profile()
	touch_layout_changed.emit()


# --- Input bindings ---------------------------------------------------------

func _binding_entry(action: String) -> Dictionary:
	var bindings: Dictionary = store.data.get("bindings", {})
	var entry = bindings.get(action, {})
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


func _make_key_event(keycode: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	return ev


func _make_joy_event(button: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	return ev


func _make_mouse_event(button: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev


func rebind_action(action: String, event: InputEvent) -> bool:
	if not InputMap.has_action(action):
		return false
	var bindings: Dictionary = store.data.get("bindings", {})
	if typeof(bindings) != TYPE_DICTIONARY:
		bindings = {}
	var entry: Dictionary = bindings.get(action, {})
	if typeof(entry) != TYPE_DICTIONARY:
		entry = {}
	if event is InputEventKey:
		var key_event := event as InputEventKey
		var code := key_event.physical_keycode
		if code == 0:
			code = key_event.keycode
		if code == 0:
			return false
		entry["key"] = code
	elif event is InputEventJoypadButton:
		entry["button"] = (event as InputEventJoypadButton).button_index
	elif event is InputEventMouseButton:
		entry["mouse"] = (event as InputEventMouseButton).button_index
	else:
		return false
	bindings[action] = entry
	store.data["bindings"] = bindings
	store.save_profile()
	_apply_binding(action, entry)
	return true


func _apply_binding(action: String, entry: Dictionary) -> void:
	var action_name := StringName(action)
	if not InputMap.has_action(action_name):
		return
	var kept: Array = []
	for ev in InputMap.action_get_events(action_name):
		if entry.has("key") and ev is InputEventKey:
			continue
		if entry.has("button") and ev is InputEventJoypadButton:
			continue
		if entry.has("mouse") and ev is InputEventMouseButton:
			continue
		kept.append(ev)
	InputMap.action_erase_events(action_name)
	for ev in kept:
		InputMap.action_add_event(action_name, ev)
	if entry.has("key"):
		InputMap.action_add_event(action_name, _make_key_event(int(entry["key"])))
	if entry.has("button"):
		InputMap.action_add_event(action_name, _make_joy_event(int(entry["button"])))
	if entry.has("mouse"):
		InputMap.action_add_event(action_name, _make_mouse_event(int(entry["mouse"])))


func apply_input_bindings() -> void:
	var bindings = store.data.get("bindings", {})
	if typeof(bindings) != TYPE_DICTIONARY:
		return
	for action in bindings.keys():
		if typeof(bindings[action]) == TYPE_DICTIONARY:
			_apply_binding(str(action), bindings[action])


func reset_bindings() -> void:
	store.data["bindings"] = {}
	for action in _default_events.keys():
		var action_name := StringName(action)
		if not InputMap.has_action(action_name):
			continue
		InputMap.action_erase_events(action_name)
		for ev in _default_events[action]:
			InputMap.action_add_event(action_name, ev.duplicate())
	store.save_profile()


func binding_text(action: String) -> String:
	## Human-readable primary key + gamepad button for UI.
	var key_text := "Unbound"
	var pad_text := "Unbound"
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and key_text == "Unbound":
			var key_event := ev as InputEventKey
			key_text = OS.get_keycode_string(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)
		elif ev is InputEventMouseButton and key_text == "Unbound":
			key_text = "Mouse %d" % (ev as InputEventMouseButton).button_index
		elif ev is InputEventJoypadButton and pad_text == "Unbound":
			pad_text = "Pad %d" % (ev as InputEventJoypadButton).button_index
	if pad_text == "Unbound":
		return key_text
	return "%s / %s" % [key_text, pad_text]
