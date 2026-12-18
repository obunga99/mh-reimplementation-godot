class_name DeathScreen
extends Control
## Lose-state screen: retry from last checkpoint (or restart scene), or quit to scene select.

signal retry_requested
signal quit_requested

var respawn_mode: String = "checkpoint"
var kills: int = 0
var elapsed_seconds: float = 0.0
var scene_label: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.012, 0.012, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640.0, 0.0)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	var title := UITheme.title("YOU DIED", 64, Color(0.92, 0.3, 0.26))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var sub := UITheme.label("Health depleted — the hunters win this round.", 20, UITheme.COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(sub)

	var info_text := "%s  ·  Time %s  ·  Kills %d" % [scene_label if scene_label != "" else "Scene", UITheme.fmt_time(elapsed_seconds), kills]
	var info := UITheme.label(info_text, 18, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(info)

	var hint_text := (
		"Retry restarts the scene from the beginning."
		if respawn_mode == "restart"
		else "Retry revives you at the last checkpoint. Eliminated hunters stay down; living hunters reset."
	)
	var hint := UITheme.label(hint_text, 17, UITheme.COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 10.0)
	col.add_child(spacer)

	var retry := UITheme.button("RESTART SCENE" if respawn_mode == "restart" else "RETRY FROM CHECKPOINT", 560.0, 58.0)
	retry.name = "RetryButton"
	retry.pressed.connect(func(): retry_requested.emit())
	col.add_child(retry)

	var quit := UITheme.button("QUIT TO SCENE SELECT", 560.0, 50.0)
	quit.name = "QuitButton"
	quit.pressed.connect(func(): quit_requested.emit())
	col.add_child(quit)

	retry.grab_focus.call_deferred()
