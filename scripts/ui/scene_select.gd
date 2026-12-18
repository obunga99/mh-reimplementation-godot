class_name SceneSelectScreen
extends Control
## Scene select: 20 main scenes + 4 bonus scenes, lock and star status from SaveManager.

signal scene_chosen(index: int)
signal back_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.make_backdrop(self, 1.0)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# Header row.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root.add_child(header)
	var title := UITheme.title("SCENE SELECT", 38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var provider_lbl := UITheme.label("assets: %s" % AssetProvider.provider_name(), 15, UITheme.COL_DIM)
	header.add_child(provider_lbl)
	var back := UITheme.button("BACK", 140.0, 48.0)
	back.name = "BackButton"
	back.pressed.connect(func(): back_requested.emit())
	header.add_child(back)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)

	var main_indices: Array = []
	var bonus_indices: Array = []
	for i in GameSession.scene_count():
		var entry := GameSession.get_entry(i)
		if bool(entry.get("main", true)):
			main_indices.append(i)
		else:
			bonus_indices.append(i)

	content.add_child(UITheme.label("MAIN SCENES (%d)" % main_indices.size(), 20, UITheme.COL_ACCENT))
	content.add_child(_build_grid(main_indices))

	content.add_child(UITheme.label("BONUS SCENES (%d) — unlocked after the main campaign or by finishing adjacent scenes" % bonus_indices.size(), 20, UITheme.COL_ACCENT))
	content.add_child(_build_grid(bonus_indices))

	var footer := UITheme.label(
		"Manhunt folder: %s   ·   %s" % [GamePaths.manhunt_root(), AssetProvider.get_notice() if AssetProvider.get_notice() != "" else "custom assets loaded"],
		15, UITheme.COL_DIM
	)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(footer)


func _build_grid(indices: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "SceneGrid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for idx in indices:
		var index := int(idx)
		var entry := GameSession.get_entry(index)
		var scene_id := str(entry.get("id", "scene_%d" % index))
		var scene_name := str(entry.get("name", "Scene %d" % (index + 1)))
		var unlocked := GameSession.is_unlocked(index)
		var stars := SaveManager.stars_for(scene_id)
		var status := "LOCKED" if not unlocked else ("Best: %d / 5" % stars if stars > 0 else "Not cleared")
		var b := UITheme.button("%02d  %s\n%s" % [index + 1, scene_name, status], 260.0, 78.0)
		b.name = "SceneButton_%d" % index
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = not unlocked
		if unlocked:
			b.pressed.connect(func(): scene_chosen.emit(index))
		grid.add_child(b)
	return grid
