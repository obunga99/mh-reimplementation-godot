class_name SettingsScreen
extends Control
## Settings menu: audio, camera, gameplay, TV post-FX toggles/intensities,
## control rebinding (keyboard/mouse/gamepad) and asset reload.

signal back_requested

const REBIND_ACTIONS := [
	"move_forward", "move_back", "move_left", "move_right",
	"sprint", "crouch", "interact", "attack", "execute", "peek",
	"first_person", "camera_lock", "wall_tap", "throw_item",
	"pause", "skip", "debug_toggle",
]
const ACTION_LABELS := {
	"move_forward": "Move forward",
	"move_back": "Move back",
	"move_left": "Strafe left",
	"move_right": "Strafe right",
	"sprint": "Sprint",
	"crouch": "Crouch",
	"interact": "Interact / pick up / drag",
	"attack": "Melee attack",
	"execute": "Hold to execute",
	"peek": "Peek corners",
	"first_person": "First-person toggle",
	"camera_lock": "Camera lock toggle",
	"wall_tap": "Wall tap",
	"throw_item": "Throw lure",
	"pause": "Pause",
	"skip": "Skip video / cutscene",
	"debug_toggle": "Debug overlay",
}

var _tabs: TabContainer = null
var _capture_action: String = ""
var _capture_button: Button = null
var _capture_hint: Label = null
var _binding_buttons: Dictionary = {}
var _asset_info: Label = null
var _fx_sliders: Dictionary = {}
var _tab_margin: MarginContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.make_backdrop(self, 1.0)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 22)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# Header.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	var title := UITheme.title("SETTINGS", 38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_capture_hint = UITheme.label("", 17, UITheme.COL_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	_capture_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_capture_hint)
	var back := UITheme.button("BACK", 140.0, 48.0)
	back.name = "BackButton"
	back.pressed.connect(_on_back_pressed)
	header.add_child(back)

	_tabs = TabContainer.new()
	_tabs.name = "SettingsTabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.add_theme_font_size_override("font_size", 19)
	root.add_child(_tabs)

	_build_audio_tab()
	_build_camera_tab()
	_build_gameplay_tab()
	_build_fx_tab()
	_build_controls_tab()
	_build_assets_tab()

	var footer := UITheme.label(
		"All changes are saved immediately to the profile.  Controls: click a binding, then press a key, mouse button or gamepad button (Esc cancels).",
		15, UITheme.COL_DIM
	)
	root.add_child(footer)
	_sync_fx_sliders()


# --- Tab scaffolding ---------------------------------------------------------

func _add_tab(tab_title: String) -> VBoxContainer:
	_tab_margin = MarginContainer.new()
	_tab_margin.name = tab_title
	_tab_margin.add_theme_constant_override("margin_left", 20)
	_tab_margin.add_theme_constant_override("margin_right", 20)
	_tab_margin.add_theme_constant_override("margin_top", 16)
	_tab_margin.add_theme_constant_override("margin_bottom", 16)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_margin.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	scroll.add_child(box)
	_tabs.add_child(_tab_margin)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, tab_title)
	return box


func _slider_row(parent: Control, label_text: String, key: String, minv: float, maxv: float, step: float = 0.01, as_percent: bool = false) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var lbl := UITheme.label(label_text, 20)
	lbl.custom_minimum_size = Vector2(280.0, 0.0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.name = "Slider_%s" % key
	slider.min_value = minv
	slider.max_value = maxv
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(280.0, 32.0)
	slider.value = float(SaveManager.setting(key, minv))
	row.add_child(slider)
	var value_lbl := UITheme.label(_fmt(snappedf(slider.value, step), as_percent), 18, UITheme.COL_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	value_lbl.custom_minimum_size = Vector2(84.0, 0.0)
	row.add_child(value_lbl)
	slider.value_changed.connect(func(v: float):
		var snapped := snappedf(v, step)
		value_lbl.text = _fmt(snapped, as_percent)
		SaveManager.set_setting(key, snapped)
	)
	return slider


func _fmt(v: float, as_percent: bool) -> String:
	if as_percent:
		return "%d%%" % int(round(v * 100.0))
	return "%.2f" % v


func _check_row(parent: Control, label_text: String, key: String) -> CheckButton:
	var cb := CheckButton.new()
	cb.name = "Check_%s" % key
	cb.text = label_text
	cb.button_pressed = bool(SaveManager.setting(key, false))
	cb.toggled.connect(func(pressed: bool):
		SaveManager.set_setting(key, pressed)
	)
	parent.add_child(cb)
	return cb


func _option_row(parent: Control, label_text: String, key: String, values: Array, captions: Array) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var lbl := UITheme.label(label_text, 20)
	lbl.custom_minimum_size = Vector2(280.0, 0.0)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.name = "Option_%s" % key
	opt.custom_minimum_size = Vector2(280.0, 44.0)
	for i in captions.size():
		opt.add_item(str(captions[i]), i)
	var current = str(SaveManager.setting(key, values[0]))
	var idx := values.find(current)
	opt.selected = idx if idx >= 0 else 0
	opt.item_selected.connect(func(selected: int):
		if selected >= 0 and selected < values.size():
			SaveManager.set_setting(key, values[selected])
	)
	row.add_child(opt)
	return opt


func _note(parent: Control, text: String) -> void:
	var lbl := UITheme.label(text, 16, UITheme.COL_DIM)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(lbl)


# --- Tabs ---------------------------------------------------------------------

func _build_audio_tab() -> void:
	var box := _add_tab("Audio")
	_note(box, "Mixer levels. Master scales everything; music, ambient, SFX and video each have their own bus.")
	_slider_row(box, "Master volume", "master_volume", 0.0, 1.0, 0.01, true)
	_slider_row(box, "Music volume", "music_volume", 0.0, 1.0, 0.01, true)
	_slider_row(box, "Ambient volume", "ambient_volume", 0.0, 1.0, 0.01, true)
	_slider_row(box, "SFX volume", "sfx_volume", 0.0, 1.0, 0.01, true)
	_slider_row(box, "Video volume", "video_volume", 0.0, 1.0, 0.01, true)


func _build_camera_tab() -> void:
	var box := _add_tab("Camera")
	_note(box, "The camera auto-follows behind the player. Lock it to keep your own angle; V switches to first-person; Q peeks around corners.")
	_slider_row(box, "Look sensitivity", "look_sensitivity", 0.2, 3.0, 0.05, false)
	_check_row(box, "Invert X axis", "invert_x")
	_check_row(box, "Invert Y axis", "invert_y")
	_check_row(box, "Lock camera angle (no auto-align)", "camera_lock")


func _build_gameplay_tab() -> void:
	var box := _add_tab("Gameplay")
	_option_row(box, "On death, respawn at", "respawn_mode", ["checkpoint", "restart"], ["Last checkpoint", "Scene start"])
	_option_row(box, "Gore intensity", "gore", ["full", "reduced", "off"], ["Full", "Reduced", "Off (fade to black)"])
	_option_row(box, "Touch controls", "touch_mode", ["auto", "on", "off"], ["Auto (touch devices)", "Always on", "Off"])
	_check_row(box, "Allow skipping videos", "skip_video")
	_check_row(box, "Show FPS counter", "show_fps")
	_check_row(box, "Debug overlay at scene start (F3 toggles)", "debug_overlay")


func _build_fx_tab() -> void:
	var box := _add_tab("TV Effects")
	_note(box, "Camcorder post-processing. Each effect has its own switch and intensity slider; all are cosmetic and never affect stealth.")
	_check_row(box, "Film grain", "fx_grain")
	_fx_sliders["grain"] = _slider_row(box, "Grain intensity", "grain", 0.0, 1.0, 0.01, false)
	_check_row(box, "Scanlines", "fx_scanlines")
	_fx_sliders["scanlines"] = _slider_row(box, "Scanline intensity", "scanlines", 0.0, 1.0, 0.01, false)
	_check_row(box, "Static bursts / tearing", "fx_static")
	_fx_sliders["static"] = _slider_row(box, "Static intensity", "static", 0.0, 1.0, 0.01, false)
	for key in ["fx_grain", "fx_scanlines", "fx_static"]:
		var cb := box.find_child("Check_%s" % key, true, false) as CheckButton
		if cb != null:
			cb.toggled.connect(func(_pressed: bool): _sync_fx_sliders())


func _sync_fx_sliders() -> void:
	if _fx_sliders.has("grain") and _fx_sliders["grain"] != null:
		(_fx_sliders["grain"] as HSlider).editable = bool(SaveManager.setting("fx_grain", true))
	if _fx_sliders.has("scanlines") and _fx_sliders["scanlines"] != null:
		(_fx_sliders["scanlines"] as HSlider).editable = bool(SaveManager.setting("fx_scanlines", true))
	if _fx_sliders.has("static") and _fx_sliders["static"] != null:
		(_fx_sliders["static"] as HSlider).editable = bool(SaveManager.setting("fx_static", true))


func _build_controls_tab() -> void:
	var box := _add_tab("Controls")
	_note(box, "Click a binding, then press the new key, mouse button or gamepad button. Each action keeps its built-in gamepad direction/stick entries.")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	_binding_buttons.clear()
	for action in REBIND_ACTIONS:
		var lbl := UITheme.label(str(ACTION_LABELS.get(action, action)), 19)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(lbl)
		var btn := UITheme.button(SaveManager.binding_text(action), 260.0, 42.0)
		btn.name = "Bind_%s" % action
		btn.add_theme_font_size_override("font_size", 17)
		btn.pressed.connect(_begin_capture.bind(action, btn))
		grid.add_child(btn)
		_binding_buttons[action] = btn
	var reset := UITheme.button("RESET BINDINGS TO DEFAULTS", 360.0, 46.0)
	reset.name = "ResetBindingsButton"
	reset.pressed.connect(func():
		SaveManager.reset_bindings()
		_refresh_bindings()
	)
	box.add_child(reset)


func _build_assets_tab() -> void:
	var box := _add_tab("Assets")
	_asset_info = UITheme.label("", 19)
	_asset_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_asset_info.custom_minimum_size = Vector2(820.0, 0.0)
	box.add_child(_asset_info)
	var reload := UITheme.button("RELOAD ASSETS & MANIFEST", 360.0, 48.0)
	reload.name = "ReloadAssetsButton"
	reload.pressed.connect(func():
		AssetProvider.reload()
		_refresh_asset_info()
	)
	box.add_child(reload)
	_note(box, "The game reads your files from the platform Manhunt folder through manifest.json (logical ID -> relative file). Missing files fall back to built-in placeholders with a warning. Nothing from that folder is bundled or copied into the game.")
	_refresh_asset_info()


func _refresh_asset_info() -> void:
	if _asset_info == null:
		return
	var notice := AssetProvider.get_notice()
	var lines: Array = [
		"Provider: %s" % AssetProvider.provider_name(),
		"Manhunt folder: %s" % GamePaths.manhunt_root(),
		"Manifest: %s" % GamePaths.manifest_path(),
	]
	if notice != "":
		lines.append("Status: %s" % notice)
	else:
		lines.append("Status: manifest loaded.")
	_asset_info.text = "\n".join(lines)


# --- Rebinding capture -------------------------------------------------------

func _begin_capture(action: String, button: Button) -> void:
	if _capture_action != "":
		_refresh_bindings()
	_capture_action = action
	_capture_button = button
	_capture_hint.text = "Press a key, mouse button or gamepad button for '%s' (Esc cancels)" % action
	_refresh_bindings()


func _end_capture() -> void:
	_capture_action = ""
	_capture_button = null
	_capture_hint.text = ""
	_refresh_bindings()


func _refresh_bindings() -> void:
	for action in _binding_buttons.keys():
		var btn: Button = _binding_buttons[action]
		if btn == null or not is_instance_valid(btn):
			continue
		btn.text = "Press a button..." if action == _capture_action else SaveManager.binding_text(action)


func _input(event: InputEvent) -> void:
	if _capture_action == "":
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
			_end_capture()
			get_viewport().set_input_as_handled()
			return
		if SaveManager.rebind_action(_capture_action, key_event):
			AudioDirector.play_2d("audio/ui/click", -8.0)
			_end_capture()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if SaveManager.rebind_action(_capture_action, mb):
			AudioDirector.play_2d("audio/ui/click", -8.0)
			_end_capture()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if not jb.pressed:
			return
		if SaveManager.rebind_action(_capture_action, jb):
			AudioDirector.play_2d("audio/ui/click", -8.0)
			_end_capture()
		get_viewport().set_input_as_handled()


func _on_back_pressed() -> void:
	if _capture_action != "":
		_end_capture()
	AudioDirector.play_2d("audio/ui/click", -10.0)
	back_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _capture_action != "":
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()
