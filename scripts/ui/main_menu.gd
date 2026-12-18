class_name MainMenuScreen
extends Control
## Title screen: Play, Settings, Touch Layout Editor, Quit, plus asset fallback notice.

signal play_requested
signal settings_requested
signal touch_editor_requested
signal quit_requested

var _notice_panel: PanelContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.make_backdrop(self, 1.0)

	# Left accent band.
	var band := ColorRect.new()
	band.color = Color(0.95, 0.72, 0.3, 0.9)
	add_child(band)
	band.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	band.offset_right = 10.0

	# Main column.
	var col := VBoxContainer.new()
	col.name = "MenuColumn"
	add_child(col)
	col.anchor_left = 0.0
	col.anchor_top = 0.5
	col.anchor_right = 0.0
	col.anchor_bottom = 0.5
	col.offset_left = 96.0
	col.offset_right = 560.0
	col.offset_top = -250.0
	col.offset_bottom = 300.0
	col.add_theme_constant_override("separation", 14)

	var kicker := UITheme.label("CLEAN-ROOM STEALTH", 18, UITheme.COL_ACCENT)
	col.add_child(kicker)
	var title := UITheme.title("MANHUNT", 72)
	col.add_child(title)
	var sub := UITheme.label("Third-person stealth · 20 main scenes + 4 bonus scenes", 19, UITheme.COL_DIM)
	col.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 24.0)
	col.add_child(spacer)

	var play := UITheme.button("PLAY", 360.0, 62.0)
	play.name = "PlayButton"
	play.pressed.connect(func(): play_requested.emit())
	col.add_child(play)
	var settings_btn := UITheme.button("SETTINGS", 360.0, 56.0)
	settings_btn.name = "SettingsButton"
	settings_btn.pressed.connect(func(): settings_requested.emit())
	col.add_child(settings_btn)
	var touch_btn := UITheme.button("TOUCH LAYOUT EDITOR", 360.0, 56.0)
	touch_btn.name = "TouchEditorButton"
	touch_btn.pressed.connect(func(): touch_editor_requested.emit())
	col.add_child(touch_btn)
	var quit_btn := UITheme.button("QUIT", 360.0, 56.0)
	quit_btn.name = "QuitButton"
	quit_btn.pressed.connect(func(): quit_requested.emit())
	col.add_child(quit_btn)

	# Progress summary.
	var unlocked := int(SaveManager.get_progress().get("unlocked", 0)) + 1
	var stars_map: Dictionary = SaveManager.get_progress().get("stars", {})
	var total_stars := 0
	for k in stars_map.keys():
		total_stars += int(stars_map[k])
	var progress_label := UITheme.label(
		"Scenes unlocked: %d / %d   ·   Stars earned: %d" % [mini(unlocked, GameSession.scene_count()), GameSession.scene_count(), total_stars],
		17, UITheme.COL_DIM
	)
	progress_label.position = Vector2(96.0, 0.0)
	add_child(progress_label)
	progress_label.anchor_top = 1.0
	progress_label.anchor_bottom = 1.0
	progress_label.offset_left = 96.0
	progress_label.offset_top = -84.0
	progress_label.offset_right = 900.0
	progress_label.offset_bottom = -56.0

	# Controls hint bottom-right.
	var hint := UITheme.label(
		"F3 debug overlay  ·  L camera lock  ·  V first/third person  ·  Q peek  ·  E execute  ·  F interact\nTouch: virtual stick + drag right side to look — rearrange in Touch Layout Editor",
		15, UITheme.COL_DIM, HORIZONTAL_ALIGNMENT_RIGHT
	)
	add_child(hint)
	hint.anchor_left = 0.42
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 0.0
	hint.offset_right = -40.0
	hint.offset_top = -84.0
	hint.offset_bottom = -24.0

	# Asset fallback notice (names the expected Manhunt folder).
	var notice: String = AssetProvider.get_notice()
	if notice != "":
		_build_notice(notice)
	else:
		var ok_lbl := UITheme.label(
			"Custom asset manifest loaded from %s  ·  provider: %s" % [GamePaths.manhunt_root(), AssetProvider.provider_name()],
			15, UITheme.COL_GOOD
		)
		add_child(ok_lbl)
		ok_lbl.anchor_top = 1.0
		ok_lbl.anchor_bottom = 1.0
		ok_lbl.offset_left = 96.0
		ok_lbl.offset_top = -114.0
		ok_lbl.offset_right = 1180.0
		ok_lbl.offset_bottom = -88.0


func _build_notice(notice: String) -> void:
	_notice_panel = PanelContainer.new()
	_notice_panel.name = "AssetNotice"
	add_child(_notice_panel)
	_notice_panel.anchor_left = 0.0
	_notice_panel.anchor_top = 1.0
	_notice_panel.anchor_right = 1.0
	_notice_panel.anchor_bottom = 1.0
	_notice_panel.offset_left = 96.0
	_notice_panel.offset_right = -96.0
	_notice_panel.offset_top = -168.0
	_notice_panel.offset_bottom = -34.0

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_notice_panel.add_child(row)
	var lbl := UITheme.label(notice, 16, Color(0.98, 0.88, 0.66))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var dismiss := UITheme.button("DISMISS", 140.0, 46.0)
	dismiss.pressed.connect(func():
		if _notice_panel != null and is_instance_valid(_notice_panel):
			_notice_panel.visible = false
	)
	row.add_child(dismiss)
