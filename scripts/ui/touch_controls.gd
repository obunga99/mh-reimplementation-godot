class_name TouchControls
extends CanvasLayer
## On-screen touch controls for gameplay: virtual stick, look pad and action buttons.
## Layout positions (normalized 0..1) and scale come from SaveManager.touch_layout, which
## the TouchEditor rearranges and persists. Handles raw ScreenTouch/ScreenDrag and falls back
## to mouse drag on non-touchscreen devices (touch_mode = "on").

const BUTTON_IDS := ["attack", "execute", "interact", "crouch", "sprint", "peek", "pause", "tap", "throw"]
const DRAW_ORDER := ["look", "stick", "attack", "execute", "interact", "crouch", "sprint", "peek", "pause", "tap", "throw"]
const BUTTON_ACTIONS := {
	"attack": "attack",
	"execute": "execute",
	"interact": "interact",
	"crouch": "crouch",
	"sprint": "sprint",
	"peek": "peek",
	"pause": "pause",
	"tap": "wall_tap",
	"throw": "throw_item",
}
const HOLD_IDS := ["execute", "sprint", "peek"]
const LABELS := {
	"stick": "MOVE",
	"look": "LOOK",
	"attack": "ATK",
	"execute": "EXEC",
	"interact": "USE",
	"crouch": "CROUCH",
	"sprint": "RUN",
	"peek": "PEEK",
	"pause": "II",
	"tap": "TAP",
	"throw": "THROW",
}
const STICK_ACTIONS := ["move_forward", "move_back", "move_left", "move_right"]
const TAP_RELEASE_TIME := 0.07

var active: bool = false
var world: GameWorld = null

var _canvas: Control = null
var _pointers: Dictionary = {}
var _stick_vec: Vector2 = Vector2.ZERO
var _crouch_latched: bool = false
var _release_timers: Dictionary = {}
var _mouse_fallback: bool = true


func _ready() -> void:
	layer = 6
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mouse_fallback = not DisplayServer.is_touchscreen_available()

	_canvas = Control.new()
	_canvas.name = "TouchCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_controls)
	_canvas.resized.connect(func(): _canvas.queue_redraw())
	SaveManager.touch_layout_changed.connect(_on_layout_changed)


func set_active(on: bool) -> void:
	if active == on and visible == on:
		return
	active = on
	visible = on
	if not on:
		_release_all()
	else:
		_canvas.queue_redraw()


func set_world(world_node: GameWorld) -> void:
	if world != world_node:
		_release_all()
	world = world_node


func refresh_layout() -> void:
	if _canvas != null:
		_canvas.queue_redraw()


func _on_layout_changed() -> void:
	refresh_layout()


# --- Layout helpers ----------------------------------------------------------

func _button_size() -> float:
	return float(Tuning.value("touch.button_size", 88.0))


func _stick_radius() -> float:
	return float(Tuning.value("touch.stick_radius", 58.0))


func _look_radius() -> float:
	return float(Tuning.value("touch.look_radius", 150.0))


static func base_radius(control_id: String, button_size: float, stick_radius: float, look_radius: float) -> float:
	match control_id:
		"stick":
			return stick_radius
		"look":
			return look_radius
		_:
			return button_size * 0.5


func _entry(id: String) -> Dictionary:
	var layout: Dictionary = SaveManager.touch_layout
	var raw = layout.get(id, null)
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	return {"x": 0.5, "y": 0.5, "scale": 1.0}


func _center(id: String) -> Vector2:
	var e := _entry(id)
	return Vector2(float(e.get("x", 0.5)) * _canvas.size.x, float(e.get("y", 0.5)) * _canvas.size.y)


func _scale_of(id: String) -> float:
	var e := _entry(id)
	return clampf(float(e.get("scale", 1.0)), 0.3, 3.0)


func _radius(id: String) -> float:
	return base_radius(id, _button_size(), _stick_radius(), _look_radius()) * _scale_of(id)


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not active or not visible:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _pointer_down("t%d" % st.index, st.position):
				get_viewport().set_input_as_handled()
		else:
			_pointer_up("t%d" % st.index)
	elif _mouse_fallback and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _pointer_down("m", mb.position):
				get_viewport().set_input_as_handled()
		else:
			_pointer_up("m")
	elif _mouse_fallback and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_pointer_move("m", mm.position)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_pointer_move("t%d" % sd.index, sd.position)


func _hit_test(pos: Vector2) -> String:
	# Buttons first (closest center wins when radii overlap).
	var best_id := ""
	var best_dist := 1e9
	for id in BUTTON_IDS:
		var d := pos.distance_to(_center(id))
		var r := _radius(id) + 10.0
		if d <= r and d < best_dist:
			best_dist = d
			best_id = id
	if best_id != "":
		return best_id
	if pos.distance_to(_center("stick")) <= _radius("stick") + 22.0:
		return "stick"
	if pos.distance_to(_center("look")) <= _radius("look"):
		return "look"
	return ""


func _pointer_down(pointer: String, pos: Vector2) -> bool:
	if _pointers.has(pointer):
		_pointer_up(pointer)
	var hit := _hit_test(pos)
	if hit == "":
		return false
	if hit == "stick":
		_pointers[pointer] = {"control": "stick"}
		_update_stick(pos)
		_canvas.queue_redraw()
		return true
	if hit == "look":
		_pointers[pointer] = {"control": "look", "last": pos}
		_canvas.queue_redraw()
		return true
	_pointers[pointer] = {"control": hit}
	_press_control(hit)
	_canvas.queue_redraw()
	return true


func _pointer_move(pointer: String, pos: Vector2) -> void:
	if not _pointers.has(pointer):
		return
	var ptr: Dictionary = _pointers[pointer]
	match str(ptr.get("control", "")):
		"stick":
			_update_stick(pos)
			_canvas.queue_redraw()
		"look":
			var last: Vector2 = ptr.get("last", pos)
			var delta := pos - last
			ptr["last"] = pos
			if delta.length_squared() > 0.0001 and world != null and is_instance_valid(world) and world.is_playing() and world.camera_rig != null:
				world.camera_rig.add_look(delta.x, delta.y, "touch")


func _pointer_up(pointer: String) -> void:
	if not _pointers.has(pointer):
		return
	var ptr: Dictionary = _pointers[pointer]
	_pointers.erase(pointer)
	var id := str(ptr.get("control", ""))
	match id:
		"stick":
			_release_stick()
		"look":
			pass
		"crouch":
			pass  # Latched toggle stays pressed until tapped again.
		"pause":
			pass  # Released by its short pulse timer.
		_:
			if BUTTON_ACTIONS.has(id):
				var action: String = BUTTON_ACTIONS[id]
				if HOLD_IDS.has(id):
					Input.action_release(action)
				else:
					_release_timers[action] = TAP_RELEASE_TIME
	_canvas.queue_redraw()


func _press_control(id: String) -> void:
	if id == "crouch":
		_crouch_latched = not _crouch_latched
		if _crouch_latched:
			_press_action("crouch")
		else:
			Input.action_release("crouch")
		return
	if not BUTTON_ACTIONS.has(id):
		return
	var action: String = BUTTON_ACTIONS[id]
	_press_action(action)
	if not HOLD_IDS.has(id):
		_release_timers[action] = TAP_RELEASE_TIME if id != "pause" else maxf(TAP_RELEASE_TIME, 0.09)


func _press_action(action: String) -> void:
	_release_timers.erase(action)
	if Input.is_action_pressed(action):
		Input.action_release(action)
	Input.action_press(action)


func _update_stick(pos: Vector2) -> void:
	var center := _center("stick")
	var radius := maxf(_radius("stick") - 6.0, 10.0)
	var v := (pos - center) / radius
	if v.length() > 1.0:
		v = v.normalized()
	if v.length() < 0.14:
		v = Vector2.ZERO
	_stick_vec = v
	_set_strength("move_right", maxf(v.x, 0.0))
	_set_strength("move_left", maxf(-v.x, 0.0))
	_set_strength("move_back", maxf(v.y, 0.0))
	_set_strength("move_forward", maxf(-v.y, 0.0))


func _set_strength(action: String, value: float) -> void:
	if value > 0.005:
		Input.action_press(action, clampf(value, 0.02, 1.0))
	else:
		Input.action_release(action)


func _release_stick() -> void:
	_stick_vec = Vector2.ZERO
	for action in STICK_ACTIONS:
		Input.action_release(action)


func _release_all() -> void:
	_pointers.clear()
	_release_stick()
	_crouch_latched = false
	for action in ["crouch", "execute", "sprint", "peek", "attack", "interact", "wall_tap", "throw_item", "pause"]:
		Input.action_release(action)
	_release_timers.clear()
	_stick_vec = Vector2.ZERO
	if _canvas != null:
		_canvas.queue_redraw()


func _process(dt: float) -> void:
	if _release_timers.is_empty():
		return
	for action in _release_timers.keys():
		var remaining := float(_release_timers[action]) - dt
		if remaining <= 0.0:
			_release_timers.erase(action)
			Input.action_release(action)
		else:
			_release_timers[action] = remaining


# --- Drawing -----------------------------------------------------------------

func _is_active(id: String) -> bool:
	if id == "crouch" and _crouch_latched:
		return true
	for ptr in _pointers.values():
		if str(ptr.get("control", "")) == id:
			return true
	return false


func _draw_controls() -> void:
	if not active or _canvas == null:
		return
	for id in DRAW_ORDER:
		var offset := _stick_vec if id == "stick" else Vector2.ZERO
		draw_control_visual(_canvas, id, _center(id), _radius(id), false, _is_active(id), offset)


static func draw_control_visual(canvas: CanvasItem, id: String, center: Vector2, radius: float, highlighted: bool, active: bool = false, stick_offset: Vector2 = Vector2.ZERO) -> void:
	var fill := Color(0.06, 0.08, 0.11, 0.44)
	var ring := Color(0.8, 0.86, 0.92, 0.5)
	if highlighted:
		fill = Color(0.3, 0.25, 0.1, 0.6)
		ring = Color(0.98, 0.8, 0.36, 0.96)
	elif active:
		fill = Color(0.3, 0.24, 0.08, 0.56)
		ring = Color(0.98, 0.8, 0.36, 0.92)
	if id == "look":
		canvas.draw_circle(center, radius, Color(0.12, 0.2, 0.3, 0.09))
		canvas.draw_arc(center, radius, 0.0, TAU, 56, Color(0.68, 0.8, 0.92, 0.8 if highlighted else (0.55 if active else 0.28)), 2.0, true)
		canvas.draw_arc(center, radius * 0.4, 0.0, TAU, 28, Color(0.68, 0.8, 0.92, 0.16), 1.5, true)
		_draw_centered_text(canvas, "LOOK", center + Vector2(0.0, -radius * 0.58), 14, Color(0.74, 0.84, 0.94, 0.6))
		return
	canvas.draw_circle(center, radius, fill)
	canvas.draw_arc(center, radius, 0.0, TAU, 44, ring, 2.5 if highlighted else 2.0, true)
	if id == "stick":
		canvas.draw_arc(center, radius * 0.55, 0.0, TAU, 32, Color(0.72, 0.8, 0.88, 0.22), 1.5, true)
		var thumb := center + stick_offset * (radius * 0.5)
		canvas.draw_circle(thumb, radius * 0.34, Color(0.2, 0.25, 0.32, 0.62))
		canvas.draw_arc(thumb, radius * 0.34, 0.0, TAU, 28, Color(0.86, 0.9, 0.95, 0.72), 2.0, true)
		_draw_centered_text(canvas, "MOVE", center + Vector2(0.0, radius + 18.0), 14, Color(0.82, 0.88, 0.94, 0.68))
		return
	var label_text: String = str(LABELS.get(id, id.to_upper()))
	var font_size := int(clampf(radius * 0.36, 12.0, 20.0))
	_draw_centered_text(canvas, label_text, center, font_size, Color(0.92, 0.95, 0.98, 0.9))


static func _draw_centered_text(canvas: CanvasItem, text: String, center: Vector2, font_size: int, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var pos := Vector2(
		center.x - text_size.x * 0.5,
		center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 4, Color(0.0, 0.0, 0.0, 0.72))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
