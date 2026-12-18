class_name StorageGateScreen
extends Control
## Android storage gate: explains how to grant "All files access" (MANAGE_EXTERNAL_STORAGE)
## so the game can read /storage/emulated/0/Manhunt, with settings / re-check / continue buttons.

signal recheck_requested
signal continue_requested

var _status: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.make_backdrop(self, 1.0)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780.0, 0.0)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	col.add_child(UITheme.label("STORAGE ACCESS NEEDED", 18, UITheme.COL_ACCENT))
	col.add_child(UITheme.title("Allow access to your Manhunt folder", 38))

	var body := UITheme.label(
		"Android 11 and newer require \"All files access\" (MANAGE_EXTERNAL_STORAGE) for this game to read your own files in:\n\n%s\n\nHow to enable it:\n1. Tap OPEN SETTINGS below.\n2. Find \"Manhunt\" in the list and turn \"Allow access to manage all files\" ON.\n3. Return to the game — it checks access automatically, or tap RE-CHECK.\n\nYou can keep playing with built-in placeholders if you prefer." % GamePaths.manhunt_root(),
		19, UITheme.COL_TEXT
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)

	_status = UITheme.label("", 17, UITheme.COL_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	col.add_child(spacer)

	var open := UITheme.button("OPEN SETTINGS", 720.0, 58.0)
	open.name = "OpenSettingsButton"
	open.pressed.connect(_on_open_settings)
	col.add_child(open)
	var primary := HBoxContainer.new()
	primary.add_theme_constant_override("separation", 12)
	col.add_child(primary)
	var recheck := UITheme.button("RE-CHECK ACCESS", 354.0, 52.0)
	recheck.name = "RecheckButton"
	recheck.pressed.connect(func(): recheck_requested.emit())
	primary.add_child(recheck)
	var cont := UITheme.button("CONTINUE WITH PLACEHOLDERS", 354.0, 52.0)
	cont.name = "ContinueButton"
	cont.pressed.connect(func(): continue_requested.emit())
	primary.add_child(cont)

	open.grab_focus.call_deferred()


func _on_open_settings() -> void:
	var launched := false
	if GamePaths.has_method("open_app_settings"):
		launched = bool(GamePaths.open_app_settings())
	if not launched and GamePaths.has_method("open_app_details_settings"):
		launched = bool(GamePaths.open_app_details_settings())
	if _status != null:
		if launched:
			_status.text = "Settings opened. Enable \"Allow access to manage all files\" for Manhunt, then come back."
		else:
			_status.text = "Could not open Settings automatically. Open Android Settings > Apps > Manhunt > Permissions and allow file access, then tap RE-CHECK."
