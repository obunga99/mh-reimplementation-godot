class_name StarDisplay
extends Control
## Draws 1-5 procedural stars for the results screen (original shapes, flat colors).

var stars: int = 0
var max_stars: int = 5
var star_size: float = 24.0
var filled_color: Color = Color(0.97, 0.78, 0.3)
var empty_color: Color = Color(0.16, 0.18, 0.22)
var outline_color: Color = Color(0.52, 0.56, 0.62)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_min_size()


func set_stars(value: int) -> void:
	stars = clampi(value, 0, max_stars)
	_apply_min_size()
	queue_redraw()


func _apply_min_size() -> void:
	custom_minimum_size = Vector2(star_size * 2.2 * float(max_stars), star_size * 2.1)


func _make_star(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var radius := outer if i % 2 == 0 else inner
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return pts


func _draw() -> void:
	var step := star_size * 2.2
	var total_w := step * float(max_stars)
	var start_x := (size.x - total_w) * 0.5 + step * 0.5
	var cy := size.y * 0.5
	for i in max_stars:
		var c := Vector2(start_x + step * float(i), cy)
		var outer := star_size
		var inner := star_size * 0.46
		var pts := _make_star(c, outer, inner)
		var filled := i < stars
		draw_colored_polygon(pts, filled_color if filled else empty_color)
		# Outline around the star.
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, filled_color.lightened(0.25) if filled else outline_color, 2.0, true)
		if filled:
			draw_circle(c, star_size * 0.16, Color(1.0, 0.95, 0.75, 0.75))
