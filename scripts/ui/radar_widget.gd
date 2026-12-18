class_name RadarWidget
extends Control
## Lower-left radar: directional arrows relative to player facing, colored by alert state.
## Uses RadarFilter (stationary, silent hunters are omitted).

var world: GameWorld = null

const COLOR_YELLOW := Color(0.96, 0.84, 0.26)
const COLOR_ORANGE := Color(0.98, 0.56, 0.12)
const COLOR_RED := Color(0.95, 0.22, 0.17)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(240.0, 240.0)


func _process(_dt: float) -> void:
	if visible and world != null and is_instance_valid(world):
		queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(float(Tuning.value("radar.radius_px", 112.0)), minf(size.x, size.y) * 0.5 - 4.0)
	# Backing disc + range rings.
	draw_circle(center, radius, Color(0.025, 0.035, 0.05, 0.74))
	draw_arc(center, radius * 0.5, 0.0, TAU, 40, Color(0.5, 0.62, 0.7, 0.22), 1.5, true)
	draw_arc(center, radius, 0.0, TAU, 56, Color(0.55, 0.66, 0.74, 0.8), 2.2, true)
	# Crosshair ticks.
	for i in 4:
		var a := float(i) * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		draw_line(center + dir * (radius - 7.0), center + dir * (radius - 1.0), Color(0.6, 0.72, 0.8, 0.6), 2.0)

	if world == null or not is_instance_valid(world) or world.player == null or not is_instance_valid(world.player):
		_draw_player_arrow(center)
		return

	var player = world.player
	var radar_tuning := Tuning.section("radar")
	var max_range := maxf(float(radar_tuning.get("range", 32.0)), 1.0)
	var scale_px := (radius - 14.0) / max_range
	var arrow_size := float(radar_tuning.get("arrow_size", 8.0))

	var enemies: Array = []
	for hunter in world.hunters:
		if hunter == null or not is_instance_valid(hunter) or not hunter.is_alive():
			continue
		var noisy: bool = hunter.is_noisy()
		var moving: bool = hunter.is_moving() or noisy
		enemies.append({
			"id": hunter.id,
			"position": hunter.global_position,
			"moving": moving,
			"noisy": noisy,
			"alert_color": hunter.alert_color(),
		})
	var blips := RadarFilter.blips(enemies, player.global_position, player.rotation.y, radar_tuning)
	for blip in blips:
		var dir_vec: Vector2 = blip.get("direction", Vector2.ZERO)
		var dist: float = float(blip.get("distance", 0.0))
		var pos := center + dir_vec * scale_px
		var offset := pos - center
		if offset.length() > radius - 10.0 and offset.length() > 0.001:
			pos = center + offset.normalized() * (radius - 10.0)
		var col := COLOR_YELLOW
		match str(blip.get("color", "yellow")):
			"orange":
				col = COLOR_ORANGE
			"red":
				col = COLOR_RED
		var d := dir_vec.normalized() if dir_vec.length() > 0.001 else Vector2(0.0, 1.0)
		var perp := Vector2(-d.y, d.x)
		var tip := pos + d * (arrow_size * 1.15)
		var tail_l := pos - d * (arrow_size * 0.7) + perp * (arrow_size * 0.7)
		var tail_r := pos - d * (arrow_size * 0.7) - perp * (arrow_size * 0.7)
		draw_colored_polygon(PackedVector2Array([tip, tail_l, tail_r]), col)
		draw_arc(pos, arrow_size * 0.25, 0.0, TAU, 10, Color(1, 1, 1, 0.5), 1.2, true)
		if dist < 0.001:
			draw_arc(pos, arrow_size * 1.5, 0.0, TAU, 16, col, 2.0, true)

	_draw_player_arrow(center)


func _draw_player_arrow(center: Vector2) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -10.0),
		center + Vector2(7.0, 8.0),
		center + Vector2(0.0, 4.0),
		center + Vector2(-7.0, 8.0),
	])
	draw_colored_polygon(pts, Color(0.9, 0.95, 0.98))
