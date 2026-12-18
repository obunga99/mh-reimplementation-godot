class_name VideoScreen
extends CanvasLayer
## Fullscreen .ogv (Ogg Theora) playback via Godot's built-in VideoStreamPlayer.
## Click / tap / skip key skips when enabled; emits `finished` on end or skip.
## Never blocks progress: a null stream finishes immediately.

signal finished

var _player: VideoStreamPlayer = null
var _hint: Label = null
var _root: Control = null
var _playing: bool = false
var _done: bool = false
var _skip_enabled: bool = true
var _elapsed: float = 0.0
var _hint_seconds: float = 4.0
var _last_label: String = ""


func _ready() -> void:
	layer = 20
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.name = "VideoRoot"
	_root.theme = UITheme.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var black := ColorRect.new()
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_player = VideoStreamPlayer.new()
	_player.name = "VideoPlayer"
	_player.expand = true
	_player.loop = false
	_player.autoplay = false
	_player.volume_db = 0.0
	_player.bus = StringName(str(Tuning.value("video.bus", "Video")))
	_root.add_child(_player)
	_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player.finished.connect(_on_player_finished)

	_hint = Label.new()
	_hint.name = "SkipHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97))
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_hint.add_theme_constant_override("outline_size", 7)
	_root.add_child(_hint)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 24.0
	_hint.offset_right = -30.0
	_hint.offset_top = -64.0
	_hint.offset_bottom = -24.0


func is_playing_video() -> bool:
	return _playing


func play_video(stream: VideoStream, skip_enabled: bool = true, label_text: String = "") -> void:
	_done = false
	_elapsed = 0.0
	_skip_enabled = skip_enabled
	_hint_seconds = float(Tuning.value("video.skip_hint_seconds", 4.0))
	_last_label = label_text
	_hint.text = ("%s  ·  click / tap / press skip key to skip" % label_text) if label_text != "" else "Click / tap / press skip key to skip"
	if stream == null:
		# Missing video: skip silently, finish on the next idle tick.
		_playing = true
		visible = false
		_finish.call_deferred()
		return
	_player.stream = stream
	_player.bus = StringName(str(Tuning.value("video.bus", "Video")))
	_player.volume_db = 0.0
	visible = true
	_playing = true
	_hint.visible = skip_enabled
	_hint.modulate.a = 1.0
	_player.play()


func stop() -> void:
	if not _playing and not visible:
		return
	_playing = false
	_done = true
	if _player != null:
		_player.stop()
		_player.stream = null
	visible = false


func _process(dt: float) -> void:
	if not _playing:
		return
	_elapsed += dt
	if _skip_enabled and _hint != null:
		_hint.modulate.a = clampf(_hint_seconds - _elapsed, 0.0, 1.0)
	if _player == null:
		_finish()
		return
	# Safety: decoders that cannot start (headless / unsupported) must never hang progression.
	if _elapsed > 0.6 and not _player.is_playing() and not _done:
		_finish()


func _input(event: InputEvent) -> void:
	if not visible or not _playing or not _skip_enabled:
		return
	var skip := false
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (event.is_action_pressed("skip") or key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
			skip = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			skip = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			skip = true
	elif event.is_action_pressed("skip"):
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_finish()


func _on_player_finished() -> void:
	_finish()


func _finish() -> void:
	if _done or not _playing:
		return
	_done = true
	_playing = false
	if _player != null:
		_player.stop()
		_player.stream = null
	visible = false
	finished.emit()
