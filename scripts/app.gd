class_name App
extends Control
## Root controller: boot/storage gate, startup intro video, menus, scene lifecycle,
## pause/death/results flow, video cutscenes, touch controls and debug overlay.

const INTRO_VIDEO_ID := "video/intro"

var world: GameWorld = null
var fx_layer: FxLayer = null
var hud: GameHud = null
var debug_overlay: DebugOverlay = null
var touch_controls: TouchControls = null
var video_screen: VideoScreen = null
var menu_layer: CanvasLayer = null
var menu_root: Control = null
var current_menu: Control = null
var current_screen: String = "boot"

var _settings_return: String = "menu"
var _touch_editor: TouchEditor = null
var _touch_editor_return: String = "menu"
var _video_continuation: Callable = Callable()
var _smoke_mode: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UITheme.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_smoke_mode = OS.get_cmdline_user_args().has("--smoke-test") or OS.get_cmdline_args().has("--smoke-test")

	_build_layers()
	GamePaths.storage_rechecked.connect(_on_storage_rechecked)
	SaveManager.settings_changed.connect(_on_settings_changed)
	_boot.call_deferred()


func _build_layers() -> void:
	fx_layer = FxLayer.new()
	fx_layer.name = "FxLayer"
	add_child(fx_layer)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)

	touch_controls = TouchControls.new()
	touch_controls.name = "TouchControls"
	add_child(touch_controls)

	debug_overlay = DebugOverlay.new()
	debug_overlay.name = "DebugOverlay"
	add_child(debug_overlay)

	menu_layer = CanvasLayer.new()
	menu_layer.name = "MenuLayer"
	menu_layer.layer = 10
	add_child(menu_layer)
	menu_root = Control.new()
	menu_root.name = "MenuRoot"
	menu_root.theme = UITheme.theme()
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(menu_root)
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	video_screen = VideoScreen.new()
	video_screen.name = "VideoScreen"
	add_child(video_screen)
	video_screen.finished.connect(_on_video_finished)


# --- Boot / storage gate -------------------------------------------------------

func _boot() -> void:
	if GamePaths.needs_storage_gate():
		_show_storage_gate()
		return
	_enter_startup_flow()
	if _smoke_mode:
		var smoke := SmokeTest.new()
		smoke.name = "SmokeTest"
		add_child(smoke)
		smoke.run(self)


func _enter_startup_flow() -> void:
	if not _smoke_mode and not SaveManager.intro_seen():
		if AssetProvider.video_available(INTRO_VIDEO_ID):
			var stream := AssetProvider.load_video(INTRO_VIDEO_ID)
			if stream != null:
				_play_video(stream, "INTRO", func():
					SaveManager.mark_intro_seen()
					show_main_menu()
				)
				return
		push_warning("VideoScreen: intro video '%s' is not available (missing .ogv); skipping." % INTRO_VIDEO_ID)
		# Do not mark intro_seen when the file is absent, so it plays once the .ogv is added.
	show_main_menu()


func _show_storage_gate() -> void:
	current_screen = "storage_gate"
	_capture_mouse(false)
	var gate := StorageGateScreen.new()
	gate.name = "StorageGate"
	gate.recheck_requested.connect(_on_gate_recheck)
	gate.continue_requested.connect(func():
		AssetProvider.reload()
		_enter_startup_flow()
	)
	_set_menu(gate)


func _on_gate_recheck() -> void:
	if not GamePaths.needs_storage_gate():
		AssetProvider.reload()
		if SaveManager.intro_seen() or not _smoke_mode:
			_enter_startup_flow()
	else:
		_show_storage_gate()


func _on_storage_rechecked() -> void:
	if current_screen == "storage_gate" and not GamePaths.needs_storage_gate():
		AssetProvider.reload()
		_enter_startup_flow()


# --- Menu routing ---------------------------------------------------------------

func _clear_menu() -> void:
	if current_menu != null and is_instance_valid(current_menu):
		if current_menu.get_parent() != null:
			current_menu.get_parent().remove_child(current_menu)
		current_menu.queue_free()
	current_menu = null


func _set_menu(screen: Control) -> void:
	_clear_menu()
	current_menu = screen
	menu_root.add_child(screen)


func show_main_menu() -> void:
	_teardown_world()
	_clear_menu()
	_capture_mouse(false)
	current_screen = "menu"
	var menu := MainMenuScreen.new()
	menu.name = "MainMenu"
	menu.play_requested.connect(func(): show_scene_select())
	menu.settings_requested.connect(func(): show_settings("menu"))
	menu.touch_editor_requested.connect(func(): open_touch_editor("menu"))
	menu.quit_requested.connect(_on_quit_requested)
	_set_menu(menu)


func show_scene_select() -> void:
	_teardown_world()
	_capture_mouse(false)
	current_screen = "scene_select"
	var select := SceneSelectScreen.new()
	select.name = "SceneSelect"
	select.scene_chosen.connect(func(index: int): start_scene(index))
	select.back_requested.connect(func(): show_main_menu())
	_set_menu(select)


func show_settings(return_to: String = "menu") -> void:
	_settings_return = return_to
	current_screen = "settings"
	var screen := SettingsScreen.new()
	screen.name = "Settings"
	screen.back_requested.connect(_on_settings_back)
	_set_menu(screen)


func _on_settings_back() -> void:
	if _settings_return == "pause":
		_show_pause_menu()
	else:
		show_main_menu()


func open_touch_editor(return_to: String = "menu") -> void:
	_touch_editor_return = return_to
	_clear_menu()
	touch_controls.set_active(false)
	_capture_mouse(false)
	current_screen = "touch_editor"
	_touch_editor = TouchEditor.new()
	_touch_editor.name = "TouchEditor"
	add_child(_touch_editor)
	_touch_editor.closed.connect(_on_touch_editor_closed)


func _on_touch_editor_closed() -> void:
	if _touch_editor != null and is_instance_valid(_touch_editor):
		_touch_editor.queue_free()
	_touch_editor = null
	if _touch_editor_return == "pause":
		_show_pause_menu()
	else:
		show_main_menu()


func _on_quit_requested() -> void:
	SaveManager.save()
	get_tree().quit()


# --- Scene lifecycle ------------------------------------------------------------

func start_scene(index: int) -> void:
	if index < 0 or index >= GameSession.scene_count():
		show_scene_select()
		return
	_teardown_world()
	_clear_menu()
	_capture_mouse(false)
	current_screen = "loading"
	var level := GameSession.prepare_scene(index)
	if level.is_empty():
		push_error("App: no level data for scene %d." % index)
		show_scene_select()
		return
	# Scene cutscene video (if present in level.videos and converted to .ogv).
	var video_id := ""
	var videos = level.get("videos", {})
	if typeof(videos) == TYPE_DICTIONARY:
		video_id = str(videos.get("intro", ""))
	if video_id != "" and not _smoke_mode:
		if AssetProvider.video_available(video_id):
			var stream := AssetProvider.load_video(video_id)
			if stream != null:
				_play_video(stream, "SCENE %02d" % (index + 1), func(): _begin_world(level))
				return
		else:
			push_warning("VideoScreen: scene video '%s' is not available (missing .ogv); skipping." % video_id)
	_begin_world(level)


func _begin_world(level: Dictionary) -> void:
	if not is_inside_tree():
		return
	var w := GameWorld.new()
	w.name = "GameWorld"
	add_child(w)
	world = w
	w.setup(level)
	w.scene_completed.connect(_on_scene_completed)
	w.player_died.connect(_on_player_died)

	hud.bind_world(w)
	hud.visible = true
	fx_layer.bind_world(w)
	debug_overlay.bind_world(w)
	debug_overlay.set_shown(bool(SaveManager.setting("debug_overlay", false)))
	touch_controls.set_world(w)

	AudioDirector.stop_music()
	AudioDirector.play_ambient("audio/ambient/%s" % str(w.level_id))
	current_screen = "play"
	_capture_mouse(true)
	_apply_touch_visibility()


func _teardown_world() -> void:
	if _touch_editor != null and is_instance_valid(_touch_editor):
		_touch_editor.queue_free()
	_touch_editor = null
	if touch_controls != null:
		touch_controls.set_active(false)
	if world != null and is_instance_valid(world):
		if world.scene_completed.is_connected(_on_scene_completed):
			world.scene_completed.disconnect(_on_scene_completed)
		if world.player_died.is_connected(_on_player_died):
			world.player_died.disconnect(_on_player_died)
		if world.get_parent() != null:
			world.get_parent().remove_child(world)
		world.queue_free()
	world = null
	if hud != null:
		hud.visible = false
		hud.bind_world(null)
	if fx_layer != null:
		fx_layer.bind_world(null)
	if debug_overlay != null:
		debug_overlay.bind_world(null)
		debug_overlay.set_shown(false)
	if touch_controls != null:
		touch_controls.set_world(null)
	AudioDirector.stop_ambient()


# --- Input / settings hooks ------------------------------------------------------

func _process(_dt: float) -> void:
	if current_screen == "play":
		if Input.is_action_just_pressed("pause"):
			pause_game()
			return
	elif current_screen == "paused":
		if current_menu is PauseMenu and Input.is_action_just_pressed("pause"):
			resume_game()
			return
	if world != null and is_instance_valid(world) and current_screen in ["play", "paused", "dead", "results"]:
		if Input.is_action_just_pressed("debug_toggle"):
			debug_overlay.toggle()
			SaveManager.set_setting("debug_overlay", debug_overlay.visible)


func _on_settings_changed() -> void:
	if current_screen == "play":
		_apply_touch_visibility()


func _is_mobile() -> bool:
	var name := OS.get_name()
	return name == "Android" or name == "iOS"


func _capture_mouse(capture: bool) -> void:
	if _is_mobile():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _touch_mode_enabled() -> bool:
	var mode := str(SaveManager.setting("touch_mode", "auto"))
	if mode == "on":
		return true
	if mode == "off":
		return false
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


func _apply_touch_visibility() -> void:
	if touch_controls == null:
		return
	touch_controls.set_active(current_screen == "play" and _touch_mode_enabled())


# --- Pause ----------------------------------------------------------------------

func pause_game() -> void:
	if current_screen != "play":
		return
	if world == null or not is_instance_valid(world) or not world.is_playing():
		return
	world.set_paused(true)
	_show_pause_menu()
	AudioDirector.play_2d("audio/ui/click", -10.0)


func _show_pause_menu() -> void:
	_clear_menu()
	current_screen = "paused"
	touch_controls.set_active(false)
	_capture_mouse(false)
	var menu := PauseMenu.new()
	menu.name = "PauseMenu"
	menu.respawn_mode = str(SaveManager.setting("respawn_mode", "checkpoint"))
	if world != null and is_instance_valid(world):
		menu.scene_label = str(world.level.get("name", world.level_id))
		menu.elapsed_seconds = float(world.stats.get("elapsed", 0.0))
	menu.resume_requested.connect(resume_game)
	menu.restart_requested.connect(_on_pause_restart)
	menu.settings_requested.connect(func(): show_settings("pause"))
	menu.touch_editor_requested.connect(func(): open_touch_editor("pause"))
	menu.quit_requested.connect(func(): show_scene_select())
	_set_menu(menu)


func resume_game() -> void:
	if current_screen != "paused":
		return
	if world != null and is_instance_valid(world):
		world.set_paused(false)
	_clear_menu()
	current_screen = "play"
	_capture_mouse(true)
	_apply_touch_visibility()


func _on_pause_restart() -> void:
	if world == null or not is_instance_valid(world):
		show_scene_select()
		return
	if str(SaveManager.setting("respawn_mode", "checkpoint")) == "restart":
		start_scene(GameSession.current_index)
		return
	if world.respawn_at_checkpoint():
		_clear_menu()
		world.set_paused(false)
		current_screen = "play"
		_capture_mouse(true)
		_apply_touch_visibility()
	else:
		start_scene(GameSession.current_index)


# --- Death / retry ---------------------------------------------------------------

func _on_player_died() -> void:
	if current_screen != "play":
		return
	current_screen = "dead"
	_capture_mouse(false)
	touch_controls.set_active(false)
	_show_death_screen()


func _show_death_screen() -> void:
	var menu := DeathScreen.new()
	menu.name = "DeathScreen"
	menu.respawn_mode = str(SaveManager.setting("respawn_mode", "checkpoint"))
	if world != null and is_instance_valid(world):
		menu.kills = int(world.stats.get("kills", 0))
		menu.elapsed_seconds = float(world.stats.get("elapsed", 0.0))
		menu.scene_label = str(world.level.get("name", world.level_id))
	menu.retry_requested.connect(retry_after_death)
	menu.quit_requested.connect(func(): show_scene_select())
	_set_menu(menu)


func retry_after_death() -> void:
	if current_screen != "dead":
		return
	var mode := str(SaveManager.setting("respawn_mode", "checkpoint"))
	if mode == "restart" or world == null or not is_instance_valid(world):
		start_scene(GameSession.current_index)
		return
	if world.respawn_at_checkpoint():
		_clear_menu()
		current_screen = "play"
		_capture_mouse(true)
		_apply_touch_visibility()
	else:
		start_scene(GameSession.current_index)


# --- Results --------------------------------------------------------------------

func _on_scene_completed(result: Dictionary) -> void:
	if current_screen == "results":
		return
	current_screen = "results"
	touch_controls.set_active(false)
	_capture_mouse(false)
	if hud != null:
		hud.visible = false
	AudioDirector.stop_ambient()
	var scene_index := int(result.get("scene_index", GameSession.current_index))
	var scene_id := str(result.get("campaign_id", GameSession.entry_id(scene_index)))
	SaveManager.record_scene_result(scene_id, scene_index, int(result.get("stars", 1)), float(result.get("total", 0.0)))

	var screen := ResultsScreen.new()
	screen.name = "Results"
	screen.result = result.duplicate(true)
	screen.retry_requested.connect(func(): start_scene(scene_index))
	screen.next_requested.connect(func():
		if GameSession.has_next() and GameSession.is_unlocked(scene_index + 1):
			start_scene(scene_index + 1)
	)
	screen.scenes_requested.connect(func(): show_scene_select())
	screen.menu_requested.connect(func(): show_main_menu())
	_set_menu(screen)


# --- Video playback -------------------------------------------------------------

func _play_video(stream: VideoStream, label_text: String, on_done: Callable) -> void:
	_video_continuation = on_done
	current_screen = "video"
	_capture_mouse(false)
	video_screen.play_video(stream, bool(SaveManager.setting("skip_video", true)), label_text)


func _on_video_finished() -> void:
	var cb := _video_continuation
	_video_continuation = Callable()
	if cb.is_valid():
		cb.call()
