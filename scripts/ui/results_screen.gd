class_name ResultsScreen
extends Control
## End-of-scene rating: 1-5 stars with weighted score breakdown, stats, objectives.

signal retry_requested
signal next_requested
signal scenes_requested
signal menu_requested

var result: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.make_backdrop(self, 1.0)
	_build()


func _build() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 70)
	margin.add_theme_constant_override("margin_right", 70)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 26)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var level_name := str(result.get("level_name", "Scene complete"))
	var scene_index := int(result.get("scene_index", 0))
	var stars := clampi(int(result.get("stars", 1)), 1, 5)
	var total := clampf(float(result.get("total", 0.0)), 0.0, 1.0)
	var elapsed := float(result.get("elapsed", 0.0))
	var par := float(result.get("par_seconds", 180.0))

	var kicker := UITheme.label("SCENE CLEARED  ·  SCENE %02d" % (scene_index + 1), 20, UITheme.COL_ACCENT)
	root.add_child(kicker)
	var title := UITheme.title(level_name, 46)
	root.add_child(title)

	# Stars + total.
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", 20)
	root.add_child(star_row)
	var star_display := StarDisplay.new()
	star_display.name = "StarDisplay"
	star_display.star_size = 34.0
	star_display.set_stars(stars)
	star_display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	star_row.add_child(star_display)
	var total_lbl := UITheme.label("RATING  %d / 5   ·   SCORE %d%%" % [stars, int(round(total * 100.0))], 28, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	total_lbl.name = "TotalScoreLabel"
	star_row.add_child(total_lbl)

	# Breakdown cards.
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	root.add_child(cards)
	var weights: Dictionary = result.get("weights", {})
	var w_speed := float(weights.get("speed", 0.4))
	var w_brut := float(weights.get("brutality", 0.3))
	var w_stealth := float(weights.get("stealth", 0.3))
	cards.add_child(_make_card(
		"SPEED", w_speed, float(result.get("speed", 0.0)),
		"Time %s  ·  par %s" % [UITheme.fmt_time(elapsed), UITheme.fmt_time(par)]
	))
	cards.add_child(_make_card(
		"BRUTALITY", w_brut, float(result.get("brutality", 0.0)),
		_tier_summary()
	))
	cards.add_child(_make_card(
		"STEALTH", w_stealth, float(result.get("stealth", 0.0)),
		"Detections %d  ·  Alerts %d" % [int(result.get("detections", 0)), int(result.get("alerts", 0))]
	))

	# Objective list.
	var obj_panel := PanelContainer.new()
	obj_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(obj_panel)
	var obj_box := VBoxContainer.new()
	obj_panel.add_child(obj_box)
	obj_box.add_child(UITheme.label("OBJECTIVES", 18, UITheme.COL_ACCENT))
	var obj_text := RichTextLabel.new()
	obj_text.bbcode_enabled = true
	obj_text.fit_content = true
	obj_text.scroll_active = false
	obj_text.add_theme_font_size_override("normal_font_size", 18)
	obj_text.add_theme_font_size_override("bold_font_size", 18)
	obj_text.custom_minimum_size = Vector2(0.0, 94.0)
	var objectives_raw = result.get("objectives", [])
	var lines: Array = []
	if typeof(objectives_raw) == TYPE_ARRAY:
		for item in objectives_raw:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var done := bool(item.get("complete", false))
			var optional := not bool(item.get("required", true))
			var text := str(item.get("text", "")).replace("[", "[lb]")
			var mark := "[color=#82e08e][b](x)[/b][/color]" if done else "[color=#e2c36a][b]( )[/b][/color]"
			var col := "#8b929c" if done else "#e7eaef"
			var suffix := " [color=#7d8590][i](optional)[/i][/color]" if optional else ""
			lines.append("%s [color=%s]%s[/color]%s" % [mark, col, text, suffix])
	obj_text.text = "\n".join(lines)
	obj_box.add_child(obj_text)

	# Best record line.
	var campaign_id := str(result.get("campaign_id", result.get("level_id", "")))
	var best_stars := SaveManager.stars_for(campaign_id)
	var record := UITheme.label(
		"Kills %d  ·  Executions %d  ·  Best rating for this scene: %d / 5" % [
			int(result.get("kills", 0)), int(result.get("executions", 0)), best_stars
		], 17, UITheme.COL_DIM
	)
	root.add_child(record)

	# Buttons.
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	root.add_child(buttons)
	var retry := UITheme.button("RETRY SCENE", 210.0, 56.0)
	retry.name = "RetryButton"
	retry.pressed.connect(func(): retry_requested.emit())
	buttons.add_child(retry)

	var next_idx := scene_index + 1
	var can_next := GameSession.has_next() and GameSession.is_unlocked(next_idx)
	var next_btn := UITheme.button("NEXT SCENE", 210.0, 56.0)
	next_btn.name = "NextButton"
	next_btn.disabled = not can_next
	next_btn.pressed.connect(func(): next_requested.emit())
	buttons.add_child(next_btn)
	if can_next:
		next_btn.grab_focus.call_deferred()

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)

	var scenes := UITheme.button("SCENE SELECT", 210.0, 56.0)
	scenes.name = "ScenesButton"
	scenes.pressed.connect(func(): scenes_requested.emit())
	buttons.add_child(scenes)
	var menu := UITheme.button("MAIN MENU", 190.0, 56.0)
	menu.name = "MenuButton"
	menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(menu)


func _make_card(title_text: String, weight: float, value: float, detail: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := UITheme.label(title_text, 18, UITheme.COL_ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UITheme.label("weight %d%%" % int(round(weight * 100.0)), 15, UITheme.COL_DIM))
	var value_lbl := UITheme.label("%d%%" % int(round(clampf(value, 0.0, 1.0) * 100.0)), 34, UITheme.COL_TEXT)
	box.add_child(value_lbl)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(value, 0.0, 1.0)
	bar.custom_minimum_size = Vector2(0.0, 10.0)
	box.add_child(bar)
	var detail_lbl := UITheme.label(detail, 15, UITheme.COL_DIM)
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(detail_lbl)
	return panel


func _tier_summary() -> String:
	var tiers_raw = result.get("tiers", [])
	var exec_tuning := Tuning.section("execution")
	var names = exec_tuning.get("tier_names", ["Hasty", "Violent", "Gruesome"])
	var counts := [0, 0, 0]
	if typeof(tiers_raw) == TYPE_ARRAY:
		for t in tiers_raw:
			counts[clampi(int(t), 0, 2)] += 1
	var parts: Array = []
	for i in 3:
		parts.append("%s %d" % [str(names[i]) if i < names.size() else "Tier %d" % i, counts[i]])
	return "Executions: " + "  ·  ".join(parts)
