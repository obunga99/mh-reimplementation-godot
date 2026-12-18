class_name DebugOverlay
extends CanvasLayer
## Toggleable debug overlay (F3): top-down schematic with vision cones, hearing/shout radii,
## shadow zones, alert states, patrol paths, noise events, exit and checkpoints.

var world: GameWorld = null
var _canvas: Control = null


func _ready() -> void:
	layer = 7
	visible = false
	_canvas = Control.new()
	_canvas.name = "DebugCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_overlay)


func bind_world(world_node: GameWorld) -> void:
	world = world_node


func toggle() -> void:
	visible = not visible
	if visible:
		_canvas.queue_redraw()


func set_shown(shown: bool) -> void:
	visible = shown
	if visible:
		_canvas.queue_redraw()


func _process(_dt: float) -> void:
	if visible:
		_canvas.queue_redraw()


func _draw_overlay() -> void:
	if world == null or not is_instance_valid(world):
		return
	var view_size := _canvas.size
	var map_size := 372.0
	var map_rect := Rect2(view_size.x - map_size - 18.0, 18.0, map_size, map_size)
	var bounds_w := world.bounds_max.x - world.bounds_min.x
	var bounds_h := world.bounds_max.y - world.bounds_min.y
	if bounds_w <= 0.01 or bounds_h <= 0.01:
		return
	var pad := 14.0
	var scale_px := minf((map_size - pad * 2.0) / bounds_w, (map_size - pad * 2.0) / bounds_h)
	var origin := map_rect.position + Vector2(pad, pad) + Vector2(
		((map_size - pad * 2.0) - bounds_w * scale_px) * 0.5,
		((map_size - pad * 2.0) - bounds_h * scale_px) * 0.5
	)

	var font := ThemeDB.fallback_font
	_canvas.draw_rect(map_rect, Color(0.02, 0.03, 0.045, 0.86))
	_canvas.draw_rect(Rect2(origin, Vector2(bounds_w, bounds_h) * scale_px), Color(0.09, 0.11, 0.14, 0.9))
	_canvas.draw_rect(Rect2(origin, Vector2(bounds_w, bounds_h) * scale_px), Color(0.55, 0.66, 0.75, 0.9), false, 2.0)

	# Walls from the schema.
	var geometry: Dictionary = world.level.get("geometry", {})
	for raw_wall in geometry.get("walls", []):
		if typeof(raw_wall) != TYPE_DICTIONARY:
			continue
		var s = raw_wall.get("start", [0.0, 0.0])
		var e = raw_wall.get("end", [0.0, 0.0])
		if typeof(s) != TYPE_ARRAY or typeof(e) != TYPE_ARRAY or s.size() < 2 or e.size() < 2:
			continue
		var a := _to_map(origin, scale_px, float(s[0]), float(s[1]))
		var b := _to_map(origin, scale_px, float(e[0]), float(e[1]))
		_canvas.draw_line(a, b, Color(0.82, 0.84, 0.88, 0.95), 2.5, true)

	# Surface patches (subtle).
	for entry in world._surface_rects:
		var rmin: Vector2 = entry["min"]
		var rmax: Vector2 = entry["max"]
		var col := Color(0.42, 0.45, 0.5, 0.12)
		match str(entry["type"]):
			"gravel":
				col = Color(0.62, 0.58, 0.48, 0.16)
			"carpet":
				col = Color(0.62, 0.18, 0.2, 0.16)
			"wood":
				col = Color(0.6, 0.42, 0.22, 0.16)
			"metal":
				col = Color(0.24, 0.44, 0.62, 0.16)
		var p1 := _to_map(origin, scale_px, rmin.x, rmin.y)
		var p2 := _to_map(origin, scale_px, rmax.x, rmax.y)
		_canvas.draw_rect(Rect2(p1, p2 - p1), col)

	# Shadow zones and light zones.
	if world.shadow_field != null:
		for zone in world.shadow_field.light_zones:
			_draw_poly(origin, scale_px, zone["points"], Color(1.0, 0.88, 0.55, 0.13), Color(1.0, 0.88, 0.55, 0.35))
		for poly in world.shadow_field.polygons:
			var enabled := bool(poly.get("enabled", true))
			var fill := Color(0.25, 0.5, 0.95, 0.22) if enabled else Color(0.5, 0.5, 0.55, 0.07)
			var line := Color(0.4, 0.68, 1.0, 0.85) if enabled else Color(0.5, 0.55, 0.6, 0.4)
			_draw_poly(origin, scale_px, poly["points"], fill, line)

	# Noise events (hearing radii): fading circles.
	var hearing_tuning := Tuning.section("hearing")
	var memory := maxf(float(hearing_tuning.get("sound_memory_time", 2.0)), 0.2)
	for ev in world.noise_events:
		var age := float(ev.get("age", 0.0))
		var life := clampf(1.0 - age / memory, 0.0, 1.0)
		var epos: Vector3 = ev.get("position", Vector3.ZERO)
		var radius := float(ev.get("radius", 0.0))
		var c := _to_map(origin, scale_px, epos.x, epos.z)
		var is_tap := str(ev.get("kind", "")) == "wall_tap"
		var ncol := Color(0.4, 0.95, 1.0, 0.75 * life) if is_tap else Color(0.98, 0.82, 0.42, 0.5 * life)
		_canvas.draw_arc(c, maxf(radius * scale_px, 2.0), 0.0, TAU, 28, ncol, 2.0, true)
		_canvas.draw_circle(c, 3.0, ncol)

	# Patrol paths + hunters (vision cone, shout/hearing radius, state label).
	for hunter in world.hunters:
		if hunter == null or not is_instance_valid(hunter) or not hunter.is_alive():
			continue
		var alert = hunter.alert
		# Patrol path.
		if hunter.patrol != null and hunter.patrol.points.size() > 1:
			var prev := Vector2.ZERO
			for i in hunter.patrol.points.size():
				var wp: Vector3 = hunter.patrol.points[i]
				var mp := _to_map(origin, scale_px, wp.x, wp.z)
				if i > 0:
					_canvas.draw_line(prev, mp, Color(0.86, 0.86, 0.5, 0.55), 1.5, true)
				_canvas.draw_circle(mp, 2.2, Color(0.9, 0.88, 0.5, 0.75))
				prev = mp
		var hp: Vector3 = hunter.global_position
		var hc := _to_map(origin, scale_px, hp.x, hp.z)
		var color_name: String = hunter.alert_color()
		var hcol := Color(0.96, 0.84, 0.26)
		match color_name:
			"orange":
				hcol = Color(0.98, 0.56, 0.12)
			"red":
				hcol = Color(0.95, 0.22, 0.17)

		# Shout/hearing aid radius.
		var shout_r := float(hearing_tuning.get("shout_radius", 18.0))
		_canvas.draw_arc(hc, shout_r * scale_px, 0.0, TAU, 40, Color(0.7, 0.75, 0.85, 0.22), 1.0, true)

		# Vision cone wedge (range scales with local light at the hunter).
		var sight_tuning := Tuning.section("sight")
		var light_at_hunter: float = world.light_level_at(hp)
		var range_now := SightRules.effective_range(
			float(sight_tuning.get("base_range", 30.0)),
			maxf(light_at_hunter, 0.12),
			float(sight_tuning.get("dim_threshold", 0.55)),
			float(sight_tuning.get("dim_range_floor", 0.42))
		)
		var fdir: Vector3 = hunter.facing_dir()
		var base_angle := atan2(fdir.z, fdir.x)
		var half := deg_to_rad(float(sight_tuning.get("cone_deg", 90.0)) * 0.5)
		var pts := PackedVector2Array([hc])
		var segments := 10
		var r_px := range_now * scale_px
		for k in segments + 1:
			var a := base_angle - half + (half * 2.0) * float(k) / float(segments)
			pts.append(hc + Vector2(cos(a), sin(a)) * r_px)
		_canvas.draw_colored_polygon(pts, Color(hcol.r, hcol.g, hcol.b, 0.16))
		_canvas.draw_arc(hc, r_px, base_angle - half, base_angle + half, 14, Color(hcol.r, hcol.g, hcol.b, 0.55), 1.5, true)

		# Hunter dot + state label.
		_canvas.draw_circle(hc, 5.0, hcol)
		_canvas.draw_arc(hc, 5.0, 0.0, TAU, 12, Color(0, 0, 0, 0.8), 1.0, true)
		var state_txt := "%s [%s]" % [str(hunter.display_name), str(alert.state_name()) if alert != null else "?"]
		_draw_text(font, hc + Vector2(8.0, -5.0), state_txt, 12, hcol)

	# Player + exit + checkpoints.
	if world.player != null and is_instance_valid(world.player):
		var pp: Vector3 = world.player.global_position
		var pc := _to_map(origin, scale_px, pp.x, pp.z)
		_canvas.draw_circle(pc, 5.0, Color(0.92, 0.97, 1.0))
		var pf: Vector3 = world.player.facing_dir()
		_canvas.draw_line(pc, pc + Vector2(pf.x, pf.z) * 12.0, Color(0.92, 0.97, 1.0), 2.5, true)
	var ec := _to_map(origin, scale_px, world._exit_position.x, world._exit_position.z)
	_canvas.draw_arc(ec, maxf(world._exit_radius * scale_px, 3.0), 0.0, TAU, 24, Color(0.4, 0.95, 0.55, 0.9), 2.0, true)
	_draw_text(font, ec + Vector2(6.0, 14.0), "EXIT", 12, Color(0.5, 0.95, 0.62))
	for cp in world.checkpoints:
		if not bool(cp.get("reached", false)):
			var cpos: Vector3 = cp["position"]
			var cc := _to_map(origin, scale_px, cpos.x, cpos.z)
			_canvas.draw_arc(cc, 5.0, 0.0, TAU, 16, Color(0.35, 0.8, 0.95, 0.9), 1.5, true)

	# Header + legend.
	_draw_text(font, map_rect.position + Vector2(10.0, 18.0), "DEBUG MAP  (F3)", 15, Color(0.92, 0.95, 0.98))
	var legend := "yellow = calm  orange = investigating/searching  red = hunting"
	_draw_text(font, map_rect.position + Vector2(10.0, map_rect.size.y - 10.0), legend, 11, Color(0.72, 0.78, 0.84))

	# Text readout block under the map.
	var lines: Array = []
	var player_pos: Vector3 = world.player.global_position if world.player != null else Vector3.ZERO
	lines.append("state: %s   elapsed: %.1fs   fps: %d" % [_state_name(world.state), float(world.stats.get("elapsed", 0.0)), Engine.get_frames_per_second()])
	lines.append("player: (%.1f, %.1f, %.1f)  light: %.2f  vis: %s" % [player_pos.x, player_pos.z, player_pos.y, world.player_light_level(), world.player_visibility_state()])
	lines.append("surface: %s   weapon: %s   detections: %d   alerts: %d" % [world.surface_at(player_pos), str(world.player.weapon_id) if world.player != null and world.player.weapon_id != "" else "none", int(world.stats.get("detections", 0)), int(world.stats.get("alerts", 0))])
	var alive_count := 0
	for hunter in world.hunters:
		if hunter != null and is_instance_valid(hunter) and hunter.is_alive():
			alive_count += 1
	lines.append("hunters alive: %d / %d   bodies: %d   noise events: %d   pickups: %d" % [alive_count, world.hunters.size(), world.bodies.size(), world.noise_events.size(), world.pickups.size()])
	lines.append("provider: %s   debug keys: F3 toggle" % AssetProvider.provider_name())
	var y := map_rect.position.y + map_rect.size.y + 18.0
	for line in lines:
		_draw_text(font, Vector2(map_rect.position.x, y), line, 13, Color(0.9, 0.93, 0.96))
		y += 17.0


func _state_name(s: int) -> String:
	match s:
		GameWorld.State.PLAYING:
			return "playing"
		GameWorld.State.PAUSED:
			return "paused"
		GameWorld.State.DEAD:
			return "dead"
		GameWorld.State.COMPLETE:
			return "complete"
	return "?"


func _to_map(origin: Vector2, scale_px: float, wx: float, wz: float) -> Vector2:
	return origin + Vector2(wx - world.bounds_min.x, wz - world.bounds_min.y) * scale_px


func _draw_poly(origin: Vector2, scale_px: float, points: PackedVector2Array, fill: Color, line: Color) -> void:
	if points.size() < 3:
		return
	var mapped := PackedVector2Array()
	for p in points:
		mapped.append(_to_map(origin, scale_px, p.x, p.y))
	var tris := Geometry2D.triangulate_polygon(points)
	if not tris.is_empty():
		var poly := PackedVector2Array()
		poly.resize(tris.size())
		for i in tris.size():
			poly[i] = mapped[tris[i]]
		# draw_colored_polygon works for convex polygons; draw triangles individually for concave safety.
		for i in range(0, tris.size(), 3):
			if i + 2 < tris.size():
				_canvas.draw_colored_polygon(PackedVector2Array([mapped[tris[i]], mapped[tris[i + 1]], mapped[tris[i + 2]]]), fill)
	for i in points.size():
		_canvas.draw_line(mapped[i], mapped[(i + 1) % points.size()], line, 1.5, true)


func _draw_text(font: Font, pos: Vector2, text: String, font_size: int, col: Color) -> void:
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 4, Color(0.0, 0.0, 0.0, 0.8))
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, col)
