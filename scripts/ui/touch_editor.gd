class_name TouchEditor
extends CanvasLayer
## Full-screen touch layout editor: drag controls to move, drag the selected control's
## corner handle to resize. Positions are normalized (x 0.05-0.95, y 0.10-0.92) and saved
## to the profile via SaveManager so the layout persists across launches.

signal closed

const MIN_X := 0.05
const MAX_X := 0.95
const MIN_Y := 0.10
const MAX_Y := 0.92
const HIT_ORDER := ["attack", "execute", "interact", "crouch", "sprint", "peek", "pause", "tap", "throw", "stick", "look"]
const DRAW_ORDER := ["look", "stick", "attack", "execute", "interact", "crouch", "sprint", "peek", "pause", "tap", "throw"]
const HANDLE_RADIUS := 15.0
const HANDLE_OFFSET := 0.92

var _root: Control = null
var _canvas: Control = null
var _selected: String = ""
var _drag_mode: String = ""
var _drag_pointer: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _mouse_fallback: bool = true
var _closed: bool = false


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mouse_fallback = not DisplayServer.is_touchscreen_available()

	_root = Control.new()
	_root.name = "TouchEditorRoot"
	_root.theme = UITheme.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.035, 0.05, 0.9)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_canvas = Control.new()
	_canvas.name = "EditorCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_editor)
	_canvas.resized.connect(func(): _canvas.queue_redraw())

	# Top toolbar.
	var bar := PanelContainer.new()
	bar.name = "EditorBar"
	_root.add_child(bar)
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 22.0
	bar.offset_right = -22.0
	bar.offset_top = 14.0
	bar.offset_bottom = 80.0
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 16)
	bar.add_child(bar_row)
	bar_row.add_child(UITheme.title("TOUCH LAYOUT EDITOR", 28))
	var hint := UITheme.label("Drag a control to move · select it, then drag the corner handle to resize · saved automatically", 16, UITheme.COL_DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_row.add_child(hint)
	var reset := UITheme.button("RESET DEFAULTS", 200.0, 46.0)
	reset.name = "ResetButton"
	reset.pressed.connect(_on_reset)
	bar_row.add_child(reset)
	var done := UITheme.button("DONE", 140.0, 46.0)
	done.name = "DoneButton"
	done.pressed.connect(_close)
	bar_row.add_child(done)

	var help := UITheme.label(
		"Bottom-right handle = resize  ·  Esc = done.  Menu touch controls use this layout when touch controls are enabled in Settings > Gameplay.",
		15, UITheme.COL_DIM, HORIZONTAL_ALIGNMENT_CENTER
	)
	_root.add_child(help)
	help.anchor_left = 0.0
	help.anchor_right = 1.0
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 20.0
	help.offset_right = -20.0
	help.offset_top = -34.0
	help.offset_bottom = -10.0

	SaveManager.touch_layout_changed.connect(_on_layout_changed)
	_canvas.queue_redraw.call_deferred()


func _on_layout_changed() -> void:
	if _canvas != null:
		_canvas.queue_redraw()


# --- Layout helpers ----------------------------------------------------------

func _button_size() -> float:
	return float(Tuning.value("touch.button_size", 88.0))


func _stick_radius() -> float:
	return float(Tuning.value("touch.stick_radius", 58.0))


func _look_radius() -> float:
	return float(Tuning.value("touch.look_radius", 150.0))


func _entry(id: String) -> Dictionary:
	var raw = SaveManager.touch_layout.get(id, null)
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	return {"x": 0.5, "y": 0.5, "scale": 1.0}


func _view_size() -> Vector2:
	return _canvas.size


func _center(id: String) -> Vector2:
	var e := _entry(id)
	return Vector2(float(e.get("x", 0.5)) * _canvas.size.x, float(e.get("y", 0.5)) * _canvas.size.y)


func _scale_of(id: String) -> float:
	return clampf(float(_entry(id).get("scale", 1.0)), 0.3, 3.0)


func _radius(id: String) -> float:
	var base := TouchControls.base_radius(id, _button_size(), _stick_radius(), _look_radius())
	return base * _scale_of(id)


func _control_at(pos: Vector2) -> String:
	for id in HIT_ORDER:
		if pos.distance_to(_center(id)) <= _radius(id) + 6.0:
			return id
	return ""


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _closed or _canvas == null:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_down("t%d" % st.index, st.position)
		else:
			_handle_up("t%d" % st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_handle_move("t%d" % sd.index, sd.position)
	elif _mouse_fallback and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_handle_down("m", mb.position)
			else:
				_handle_up("m")
	elif _mouse_fallback and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_mode != "" and _drag_pointer == "m":
			_handle_move("m", mm.position)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			_close()


func _handle_down(pointer: String, pos: Vector2) -> void:
	if pos.y < 86.0:
		return  # Keep the top toolbar clickable even if a control is moved underneath it.
	var hit := _control_at(pos)
	if hit == "":
		_selected = ""
		_canvas.queue_redraw()
		return
	var center := _center(hit)
	var r := _radius(hit)
	var handle_pos := center + Vector2(r * HANDLE_OFFSET, r * HANDLE_OFFSET)
	_drag_pointer = pointer
	if _selected == hit and pos.distance_to(handle_pos) <= HANDLE_RADIUS + 10.0:
		_selected = hit
		_drag_mode = "resize"
		_drag_offset = Vector2.ZERO
	else:
		_selected = hit
		_drag_mode = "move"
		_drag_offset = center - pos
	_canvas.queue_redraw()
	get_viewport().set_input_as_handled()


func _handle_move(pointer: String, pos: Vector2) -> void:
	if _drag_mode == "" or pointer != _drag_pointer or _selected == "":
		return
	var vs := _view_size()
	if vs.x < 1.0 or vs.y < 1.0:
		return
	var e := _entry(_selected)
	var x := float(e.get("x", 0.5))
	var y := float(e.get("y", 0.5))
	var s := float(e.get("scale", 1.0))
	if _drag_mode == "move":
		var c := (pos + _drag_offset) / vs
		x = clampf(c.x, MIN_X, MAX_X)
		y = clampf(c.y, MIN_Y, MAX_Y)
	elif _drag_mode == "resize":
		var center := Vector2(x * vs.x, y * vs.y)
		var raw_radius := ((pos.x - center.x) + (pos.y - center.y)) * 0.5 / HANDLE_OFFSET
		var base := TouchControls.base_radius(_selected, _button_size(), _stick_radius(), _look_radius())
		var min_scale := float(Tuning.value("touch.min_scale", 0.65))
		var max_scale := float(Tuning.value("touch.max_scale", 1.8))
		s = clampf(raw_radius / maxf(base, 1.0), min_scale, max_scale)
	SaveManager.set_touch_control(_selected, x, y, s, false)
	_canvas.queue_redraw()


func _handle_up(pointer: String) -> void:
	if pointer != _drag_pointer:
		return
	_drag_pointer = ""
	if _drag_mode != "":
		_drag_mode = ""
		SaveManager.save()
		_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _drag_mode == "" and _selected != "" and event.is_action_pressed("ui_cancel"):
		_selected = ""
		_canvas.queue_redraw()
		get_viewport().set_input_as_handled()


func _on_reset() -> void:
	SaveManager.reset_touch_layout(true)
	_selected = ""
	_drag_mode = ""
	_drag_pointer = ""
	_canvas.queue_redraw()


func _close() -> void:
	if _closed:
		return
	_closed = true
	if _drag_mode != "":
		SaveManager.save()
	_drag_mode = ""
	_drag_pointer = ""
	closed.emit()


# --- Drawing -----------------------------------------------------------------

func _draw_editor() -> void:
	if _canvas == null:
		return
	var vs := _canvas.size
	if vs.x < 10.0 or vs.y < 10.0:
		return
	# Faint floor grid for spatial reference.
	var grid_col := Color(0.5, 0.62, 0.74, 0.07)
	var gx := 0.0
	while gx < vs.x:
		_canvas.draw_line(Vector2(gx, 0.0), Vector2(gx, vs.y), grid_col, 1.0)
		gx += 64.0
	var gy := 0.0
	while gy < vs.y:
		_canvas.draw_line(Vector2(0.0, gy), Vector2(vs.x, gy), grid_col, 1.0)
		gy += 64.0

	for id in DRAW_ORDER:
		var center := _center(id)
		var r := _radius(id)
		TouchControls.draw_control_visual(_canvas, id, center, r, id == _selected, false, Vector2.ZERO)
		if id == _selected:
			_canvas.draw_arc(center, r + 7.0, 0.0, TAU, 56, UITheme.COL_ACCENT, 2.5, true)
			# Resize handle at bottom-right of the control.
			var handle := center + Vector2(r * HANDLE_OFFSET, r * HANDLE_OFFSET)
			_canvas.draw_circle(handle, HANDLE_RADIUS, Color(0.16, 0.13, 0.07, 0.95))
			_canvas.draw_arc(handle, HANDLE_RADIUS, 0.0, TAU, 24, UITheme.COL_ACCENT, 2.5, true)
			_canvas.draw_line(handle + Vector2(-6.0, -6.0), handle + Vector2(6.0, 6.0), UITheme.COL_ACCENT, 2.0, true)
			_canvas.draw_line(handle + Vector2(-6.0, 6.0), handle + Vector2(6.0, -6.0), UITheme.COL_ACCENT, 2.0, true)
			var info := "%s  ·  x%.2f" % [id, _scale_of(id)]
			TouchControls._draw_centered_text(_canvas, info, center + Vector2(0.0, r + 34.0), 17, Color(0.98, 0.86, 0.55, 0.95))
