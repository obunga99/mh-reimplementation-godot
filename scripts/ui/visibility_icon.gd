class_name VisibilityIcon
extends Control
## HUD hidden/exposed icon. Fully in shadow => HIDDEN (invisible to hunters).

var world: GameWorld = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(190.0, 52.0)


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var state := "exposed"
	if world != null and is_instance_valid(world):
		state = world.player_visibility_state()
	var hidden := state == "hidden"
	var col := Color(0.45, 0.82, 0.98) if hidden else Color(0.98, 0.74, 0.32)
	var center := Vector2(26.0, size.y * 0.5)
	if hidden:
		draw_circle(center, 23.0, Color(0.05, 0.12, 0.18, 0.85))
		draw_arc(center, 23.0, 0.0, TAU, 28, Color(0.35, 0.7, 0.9, 0.9), 2.0, true)
	else:
		draw_circle(center, 23.0, Color(0.16, 0.1, 0.04, 0.82))
		draw_arc(center, 23.0, 0.0, TAU, 28, Color(0.95, 0.68, 0.28, 0.9), 2.0, true)

	# Eye outline (ellipse via squashed arc transform).
	draw_set_transform(center, 0.0, Vector2(1.0, 0.58))
	draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 24, col, 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(center, 5.0, col)
	if hidden:
		draw_line(center + Vector2(-15.0, -14.0), center + Vector2(15.0, 14.0), Color(0.45, 0.82, 0.98), 3.0, true)

	var font := ThemeDB.fallback_font
	var text := "HIDDEN" if hidden else "EXPOSED"
	var sub := "in shadow" if hidden else ("partly lit" if state == "partial" else "in light")
	draw_string(font, Vector2(58.0, size.y * 0.5 + 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, col)
	draw_string(font, Vector2(58.0, size.y * 0.5 + 20.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(col.r, col.g, col.b, 0.8))
