class_name PauseMenu
extends Control
## Pause overlay: resume, restart checkpoint/scene, settings, touch layout editor, quit.

signal resume_requested
signal restart_requested
signal settings_requested
signal touch_editor_requested
signal quit_requested

var scene_label: String = ""
var elapsed_seconds: float = 0.0
var respawn_mode: String = "checkpoint"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.035, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520.0, 0.0)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	col.add_child(UITheme.title("PAUSED", 46))
	var info := UITheme.label(
		"%s  ·  %s" % [scene_label if scene_label != "" else "Scene", UITheme.fmt_time(elapsed_seconds)],
		18, UITheme.COL_DIM
	)
	col.add_child(info)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 8.0)
	col.add_child(spacer)

	var resume := UITheme.button("RESUME", 460.0, 56.0)
	resume.name = "ResumeButton"
	resume.pressed.connect(func(): resume_requested.emit())
	col.add_child(resume)

	var restart := UITheme.button("RESTART SCENE" if respawn_mode == "restart" else "RESTART FROM CHECKPOINT", 460.0, 52.0)
	restart.name = "RestartButton"
	restart.pressed.connect(func(): restart_requested.emit())
	col.add_child(restart)

	var settings_btn := UITheme.button("SETTINGS", 460.0, 52.0)
	settings_btn.name = "SettingsButton"
	settings_btn.pressed.connect(func(): settings_requested.emit())
	col.add_child(settings_btn)

	var touch_btn := UITheme.button("TOUCH LAYOUT EDITOR", 460.0, 52.0)
	touch_btn.name = "TouchEditorButton"
	touch_btn.pressed.connect(func(): touch_editor_requested.emit())
	col.add_child(touch_btn)

	var quit := UITheme.button("QUIT TO SCENE SELECT", 460.0, 52.0)
	quit.name = "QuitButton"
	quit.pressed.connect(func(): quit_requested.emit())
	col.add_child(quit)

	resume.grab_focus.call_deferred()
