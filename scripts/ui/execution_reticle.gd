class_name ExecutionReticle
extends Control
## Hold-to-execute reticle: white 0-3 s (Hasty), yellow 3-5 s (Violent), red 5 s+ (Gruesome).

var world: GameWorld = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if world == null or not is_instance_valid(world) or world.player == null or not is_instance_valid(world.player):
		return
	var player = world.player
	if world.execution_active or not player.is_alive() or not world.is_playing():
		return
	var center := size * 0.5 + Vector2(0.0, -26.0)
	var timer: StrikeTimer = player.strike_timer
	if timer == null:
		return
	var exec_tuning := Tuning.section("execution")
	var radius := float(Tuning.value("hud.reticle_radius", 46.0))
	var thickness := float(Tuning.value("hud.reticle_thickness", 5.0))
	if timer.active:
		var tier := timer.current_tier()
		var col := StrikeTimer.tier_color(tier)
		var thresholds: Array = timer.thresholds
		var t3 := float(thresholds[0]) if thresholds.size() > 0 else 3.0
		var t5 := float(thresholds[1]) if thresholds.size() > 1 else 5.0
		var span := t5 + 1.0
		# Track ring: dim base + colored progress.
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.1, 0.12, 0.14, 0.72), thickness + 4.0, true)
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.75, 0.78, 0.82, 0.28), thickness, true)
		var frac := clampf(timer.hold_time / span, 0.0, 1.0)
		if frac > 0.001:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * frac, 48, col, thickness, true)
		# Tier threshold tick marks (3 s and 5 s).
		for mark_t in [t3, t5]:
			var a := -PI * 0.5 + TAU * clampf(mark_t / span, 0.0, 1.0)
			var dir := Vector2(cos(a), sin(a))
			draw_line(center + dir * (radius - 9.0), center + dir * (radius + 9.0), Color(0.96, 0.96, 0.98, 0.85), 2.5, true)
		# Inner pulsing disc.
		var pulse := 0.5 + 0.5 * sin(timer.hold_time * 9.0)
		draw_circle(center, 12.0 + pulse * 2.5, Color(col.r, col.g, col.b, 0.32))
		draw_circle(center, 5.0, col)
		# Labels.
		var font := ThemeDB.fallback_font
		var tier_name := StrikeTimer.tier_display_name(tier, exec_tuning)
		_draw_centered(font, Vector2(center.x, center.y + radius + 34.0), "%s  ·  %.2f s" % [tier_name, timer.hold_time], 24, col)
		_draw_centered(font, Vector2(center.x, center.y + radius + 62.0), "Release to commit execution", 17, Color(0.9, 0.92, 0.95, 0.9))
	elif player.execution_candidate != null and is_instance_valid(player.execution_candidate):
		draw_arc(center, radius * 0.55, 0.0, TAU, 32, Color(0.95, 0.96, 0.98, 0.72), 2.5, true)
		draw_circle(center, 4.0, Color(0.95, 0.96, 0.98, 0.9))


func _draw_centered(font: Font, pos: Vector2, text: String, font_size: int, col: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	draw_string_outline(font, pos - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 5, Color(0.0, 0.0, 0.0, 0.8))
	draw_string(font, pos - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, col)
