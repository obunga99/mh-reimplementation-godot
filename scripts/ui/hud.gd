class_name GameHud
extends CanvasLayer
## In-game HUD: radar (lower-left), hidden/exposed indicator, objective text (top),
## interaction prompt, weapon label, execution reticle, letterbox cutscene bars, toasts.
## No minimap and no health bar.

var world: GameWorld = null

var radar: RadarWidget = null
var visibility_icon: VisibilityIcon = null
var reticle: ExecutionReticle = null
var objectives_panel: PanelContainer = null
var objectives_label: RichTextLabel = null
var prompt_label: Label = null
var weapon_label: Label = null
var toast_label: Label = null
var cutscene_caption: Label = null
var bar_top: ColorRect = null
var bar_bottom: ColorRect = null

var _toast_time: float = 0.0
var _bar_height: float = 0.0
var _cutscene_tier: int = 0
var _cutscene_target: String = ""
var _objective_resize_frames: int = 0
var _bound_world: GameWorld = null


func _ready() -> void:
	layer = 5
	visible = false

	var root := Control.new()
	root.name = "HudRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- Top-left objectives ------------------------------------------------
	objectives_panel = PanelContainer.new()
	objectives_panel.name = "ObjectivesPanel"
	objectives_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.03, 0.04, 0.055, 0.72)
	panel_style.border_color = Color(0.45, 0.5, 0.56, 0.5)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_top = 10.0
	panel_style.content_margin_bottom = 10.0
	objectives_panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(objectives_panel)
	objectives_panel.position = Vector2(24.0, 22.0)
	objectives_panel.size = Vector2(480.0, 130.0)

	objectives_label = RichTextLabel.new()
	objectives_label.name = "ObjectivesLabel"
	objectives_label.bbcode_enabled = true
	objectives_label.fit_content = true
	objectives_label.scroll_active = false
	objectives_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objectives_label.custom_minimum_size = Vector2(452.0, 0.0)
	objectives_label.add_theme_font_size_override("normal_font_size", 18)
	objectives_label.add_theme_font_size_override("bold_font_size", 18)
	objectives_label.add_theme_color_override("default_color", Color(0.9, 0.92, 0.95))
	objectives_panel.add_child(objectives_label)

	# --- Toast (top center) --------------------------------------------------
	toast_label = Label.new()
	toast_label.name = "ToastLabel"
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 24)
	toast_label.add_theme_color_override("font_color", Color(0.98, 0.9, 0.66))
	toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	toast_label.add_theme_constant_override("outline_size", 7)
	toast_label.modulate.a = 0.0
	root.add_child(toast_label)
	toast_label.anchor_left = 0.5
	toast_label.anchor_right = 0.5
	toast_label.anchor_top = 0.0
	toast_label.anchor_bottom = 0.0
	toast_label.offset_left = -470.0
	toast_label.offset_right = 470.0
	toast_label.offset_top = 86.0
	toast_label.offset_bottom = 126.0

	# --- Radar lower-left ----------------------------------------------------
	radar = RadarWidget.new()
	radar.name = "Radar"
	root.add_child(radar)
	radar.anchor_left = 0.0
	radar.anchor_right = 0.0
	radar.anchor_top = 1.0
	radar.anchor_bottom = 1.0
	radar.offset_left = 22.0
	radar.offset_right = 262.0
	radar.offset_top = -262.0
	radar.offset_bottom = -22.0

	visibility_icon = VisibilityIcon.new()
	visibility_icon.name = "VisibilityIcon"
	root.add_child(visibility_icon)
	visibility_icon.anchor_left = 0.0
	visibility_icon.anchor_right = 0.0
	visibility_icon.anchor_top = 1.0
	visibility_icon.anchor_bottom = 1.0
	visibility_icon.offset_left = 28.0
	visibility_icon.offset_right = 228.0
	visibility_icon.offset_top = -318.0
	visibility_icon.offset_bottom = -264.0

	# --- Prompt bottom center -----------------------------------------------
	prompt_label = Label.new()
	prompt_label.name = "PromptLabel"
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 23)
	prompt_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	prompt_label.add_theme_constant_override("outline_size", 8)
	root.add_child(prompt_label)
	prompt_label.anchor_left = 0.5
	prompt_label.anchor_right = 0.5
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = -390.0
	prompt_label.offset_right = 390.0
	prompt_label.offset_top = -130.0
	prompt_label.offset_bottom = -86.0

	# --- Weapon label bottom-right ------------------------------------------
	weapon_label = Label.new()
	weapon_label.name = "WeaponLabel"
	weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	weapon_label.add_theme_font_size_override("font_size", 21)
	weapon_label.add_theme_color_override("font_color", Color(0.88, 0.91, 0.95))
	weapon_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	weapon_label.add_theme_constant_override("outline_size", 7)
	root.add_child(weapon_label)
	weapon_label.anchor_left = 1.0
	weapon_label.anchor_right = 1.0
	weapon_label.anchor_top = 1.0
	weapon_label.anchor_bottom = 1.0
	weapon_label.offset_left = -360.0
	weapon_label.offset_right = -26.0
	weapon_label.offset_top = -62.0
	weapon_label.offset_bottom = -24.0

	# --- Execution reticle ---------------------------------------------------
	reticle = ExecutionReticle.new()
	reticle.name = "ExecutionReticle"
	root.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- Cutscene letterbox bars + caption ----------------------------------
	bar_top = ColorRect.new()
	bar_top.name = "LetterboxTop"
	bar_top.color = Color(0.0, 0.0, 0.0, 0.96)
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_top)
	bar_top.anchor_left = 0.0
	bar_top.anchor_right = 1.0
	bar_top.anchor_top = 0.0
	bar_top.anchor_bottom = 0.0
	bar_top.offset_left = 0.0
	bar_top.offset_right = 0.0
	bar_top.offset_top = 0.0
	bar_top.offset_bottom = 0.0

	bar_bottom = ColorRect.new()
	bar_bottom.name = "LetterboxBottom"
	bar_bottom.color = Color(0.0, 0.0, 0.0, 0.96)
	bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bottom)
	bar_bottom.anchor_left = 0.0
	bar_bottom.anchor_right = 1.0
	bar_bottom.anchor_top = 1.0
	bar_bottom.anchor_bottom = 1.0
	bar_bottom.offset_left = 0.0
	bar_bottom.offset_right = 0.0
	bar_bottom.offset_top = 0.0
	bar_bottom.offset_bottom = 0.0

	cutscene_caption = Label.new()
	cutscene_caption.name = "CutsceneCaption"
	cutscene_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cutscene_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cutscene_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cutscene_caption.add_theme_font_size_override("font_size", 28)
	cutscene_caption.add_theme_color_override("font_color", Color(0.95, 0.95, 0.97))
	cutscene_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	cutscene_caption.add_theme_constant_override("outline_size", 8)
	cutscene_caption.modulate.a = 0.0
	root.add_child(cutscene_caption)
	cutscene_caption.anchor_left = 0.5
	cutscene_caption.anchor_right = 0.5
	cutscene_caption.anchor_top = 1.0
	cutscene_caption.anchor_bottom = 1.0
	cutscene_caption.offset_left = -460.0
	cutscene_caption.offset_right = 460.0
	cutscene_caption.offset_top = -142.0
	cutscene_caption.offset_bottom = -98.0


func bind_world(world_node: GameWorld) -> void:
	if _bound_world != null and is_instance_valid(_bound_world):
		if _bound_world.toast.is_connected(_on_toast):
			_bound_world.toast.disconnect(_on_toast)
		if _bound_world.objectives_changed.is_connected(_on_objectives_changed):
			_bound_world.objectives_changed.disconnect(_on_objectives_changed)
		if _bound_world.execution_started.is_connected(_on_execution_started):
			_bound_world.execution_started.disconnect(_on_execution_started)
		if _bound_world.execution_ended.is_connected(_on_execution_ended):
			_bound_world.execution_ended.disconnect(_on_execution_ended)
	world = world_node
	_bound_world = world_node
	radar.world = world
	visibility_icon.world = world
	reticle.world = world
	_toast_time = 0.0
	_bar_height = 0.0
	_cutscene_tier = 0
	_cutscene_target = ""
	if toast_label != null:
		toast_label.text = ""
		toast_label.modulate.a = 0.0
	prompt_label.text = ""
	weapon_label.text = ""
	if world != null:
		world.toast.connect(_on_toast)
		world.objectives_changed.connect(_on_objectives_changed)
		world.execution_started.connect(_on_execution_started)
		world.execution_ended.connect(_on_execution_ended)
		_on_objectives_changed(world.get_objectives_view())


func _on_toast(text: String) -> void:
	toast_label.text = text
	_toast_time = 3.2


func _on_objectives_changed(items: Array) -> void:
	var lines: Array = ["[b]OBJECTIVES[/b]"]
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var done := bool(item.get("complete", false))
		var optional := not bool(item.get("required", true))
		var text := str(item.get("text", "")).replace("[", "[lb]")
		var mark := "[color=#82e08e][b](x)[/b][/color]" if done else "[color=#e2c36a][b]( )[/b][/color]"
		var body_col := "#8b929c" if done else "#e7eaef"
		var suffix := " [color=#7d8590][i](optional)[/i][/color]" if optional else ""
		lines.append("%s [color=%s]%s[/color]%s" % [mark, body_col, text, suffix])
	objectives_label.text = "\n".join(lines)
	_objective_resize_frames = 3


func _on_execution_started(tier: int, target_name: String) -> void:
	_cutscene_tier = tier
	_cutscene_target = target_name
	var exec_tuning := Tuning.section("execution")
	cutscene_caption.text = "EXECUTION  —  %s  ·  %s" % [target_name.to_upper(), StrikeTimer.tier_display_name(tier, exec_tuning).to_upper()]


func _on_execution_ended(_tier: int, _completed: bool) -> void:
	_cutscene_target = ""


func _process(dt: float) -> void:
	if world == null or not is_instance_valid(world) or world.player == null or not is_instance_valid(world.player):
		return
	var player = world.player

	# Prompt / weapon readouts.
	prompt_label.text = player.prompt_text if world.is_playing() else ""
	if player.weapon_id == "":
		weapon_label.text = "UNARMED"
		weapon_label.add_theme_color_override("font_color", Color(0.72, 0.76, 0.8))
	else:
		var def := Tuning.weapon_definition(player.weapon_id)
		var cls := str(def.get("color", "blue"))
		var col := Color(0.86, 0.9, 0.94)
		match cls:
			"green":
				col = Color(0.55, 0.95, 0.64)
			"blue":
				col = Color(0.56, 0.78, 1.0)
			"red":
				col = Color(1.0, 0.58, 0.52)
			"yellow":
				col = Color(0.98, 0.86, 0.46)
		weapon_label.add_theme_color_override("font_color", col)
		var uses_text := "%d use%s left" % [player.weapon_uses, "" if player.weapon_uses == 1 else "s"]
		weapon_label.text = "%s  ·  %s" % [player.weapon_display_name().to_upper(), uses_text]

	# Toast fade.
	if _toast_time > 0.0:
		_toast_time = maxf(0.0, _toast_time - dt)
		toast_label.modulate.a = clampf(_toast_time, 0.0, 1.0)
	else:
		toast_label.modulate.a = 0.0

	# Objectives panel auto-height.
	if _objective_resize_frames > 0:
		_objective_resize_frames -= 1
		var h := objectives_label.get_content_height() + 24.0
		objectives_panel.size = Vector2(480.0, maxf(h, 64.0))

	# Cutscene letterbox bars + caption.
	var cutscene := world.execution_active
	_bar_height = move_toward(_bar_height, 58.0 if cutscene else 0.0, dt * 260.0)
	bar_top.offset_bottom = _bar_height
	bar_bottom.offset_top = -_bar_height
	cutscene_caption.modulate.a = move_toward(cutscene_caption.modulate.a, 1.0 if cutscene else 0.0, dt * 5.0)
