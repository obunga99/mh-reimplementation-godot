class_name HunterUnit
extends CharacterBody3D
## Hunter AI: patrol, vision/hearing/body senses, alert state machine, shout propagation,
## melee combat, search behavior, difficulty scaling, and execution victim state.

var world = null
var id: String = "hunter"
var display_name: String = "Hunter"
var hunter_type: String = "brute"
var scene_index: int = 0

var alert: AlertLedger
var patrol: PatrolRoute
var alive: bool = true
var health: float = 100.0
var max_health: float = 100.0

var visual: Node3D = null
var _lamp: MeshInstance3D = null
var _lamp_material: StandardMaterial3D = null
var _shape: CollisionShape3D = null

var _sight_tuning: Dictionary = {}
var _hearing_tuning: Dictionary = {}
var _alert_tuning: Dictionary = {}
var _ai_tuning: Dictionary = {}
var _type_tuning: Dictionary = {}

var _speed_mult: float = 1.0
var _damage_mult: float = 1.0
var _reaction_time: float = 0.6
var _alert_reaction_time: float = 0.12
var _patrol_speed: float = 1.25
var _investigate_speed: float = 2.0
var _hunt_speed: float = 4.35
var _search_speed: float = 1.7
var _shadow_check_enabled: bool = false
var _light_switch_enabled: bool = false
var _extra_search_points: int = 0

var _sense_accum: float = 0.0
var _sees_player: bool = false
var _sight_accum: float = 0.0
var _last_noise_id: int = 0
var _seen_bodies: Dictionary = {}
var _last_alert_state: int = AlertLedger.State.UNAWARE
var _alert_reported: bool = false

var _being_executed: bool = false
var _noisy_timer: float = 0.0
var _moving: bool = false
var _attack_cooldown: float = 0.0
var _windup_timer: float = 0.0
var _attack_hit_pending: bool = false
var _shout_cooldown: float = 0.0
var _invuln_hit: float = 0.0

var _idle_timer: float = 3.0
var _idle_whistle_toggle: bool = false

var _search_points: Array = []
var _search_index: int = 0
var _search_wait: float = 0.0
var _search_point_elapsed: float = 0.0
var _search_switch = null
var _search_switch_elapsed: float = 0.0

var _avoid_side: float = 0.0
var _avoid_refresh_timer: float = 0.0
var _stuck_elapsed: float = 0.0
var _rng := RandomNumberGenerator.new()

var _scan_angle: float = 0.0
var _spawn_data: Dictionary = {}
var _initial_state: int = AlertLedger.State.UNAWARE


func _ready() -> void:
	add_to_group("hunters")


func setup(world_node, data: Dictionary, p_scene_index: int) -> void:
	world = world_node
	scene_index = p_scene_index
	id = str(data.get("id", "hunter"))
	display_name = str(data.get("name", id.capitalize()))
	hunter_type = str(data.get("type", Tuning.value("ai.default_type", "brute")))

	_sight_tuning = Tuning.section("sight")
	_hearing_tuning = Tuning.section("hearing")
	_alert_tuning = Tuning.section("alert")
	_ai_tuning = Tuning.section("ai")
	_type_tuning = Tuning.section("ai.types.%s" % hunter_type)
	if _type_tuning.is_empty():
		_type_tuning = Tuning.section("ai.types.%s" % str(Tuning.value("ai.default_type", "brute")))

	var diff: Dictionary = _ai_tuning.get("difficulty", {})
	_speed_mult = minf(float(diff.get("max_speed_mult", 1.32)), 1.0 + float(scene_index) * float(diff.get("speed_per_scene", 0.018)))
	_speed_mult *= float(_type_tuning.get("speed_mult", 1.0))
	_damage_mult = float(_type_tuning.get("damage_mult", 1.0))
	max_health = float(_type_tuning.get("health", 90.0)) * (1.0 + float(scene_index) * 0.012)
	health = max_health
	var speeds: Dictionary = _ai_tuning.get("speeds", {})
	_patrol_speed = float(speeds.get("patrol", 1.25)) * _speed_mult
	_investigate_speed = float(speeds.get("investigate", 2.0)) * _speed_mult
	_hunt_speed = float(speeds.get("hunt", 4.35)) * _speed_mult
	_search_speed = float(speeds.get("search", 1.7)) * _speed_mult
	_reaction_time = SightRules.reaction_seconds(scene_index, _sight_tuning)
	_alert_reaction_time = float(_sight_tuning.get("reaction_time", {}).get("alerted", 0.12))
	_shadow_check_enabled = scene_index >= int(diff.get("shadow_check_from_scene", 10))
	_light_switch_enabled = scene_index >= int(diff.get("light_switch_from_scene", 14))
	_extra_search_points = int(diff.get("extra_search_points", 2)) if _shadow_check_enabled else 0

	alert = AlertLedger.new(_alert_tuning, float(_hearing_tuning.get("faint_threshold", 0.3)))
	patrol = PatrolRoute.new()
	patrol.configure(data.get("patrol", []), bool(data.get("loop", true)), float(_ai_tuning.get("patrol_wait_default", 1.5)))

	_rng.seed = (abs(id.hash()) * 2654435761 + scene_index * 7919 + 17) & 0x7fffffff
	_idle_timer = _rng.randf_range(float(_ai_tuning.get("whistle_interval", [7.0, 16.0])[0]), float(_ai_tuning.get("whistle_interval", [7.0, 16.0])[1]))

	collision_layer = 4
	collision_mask = 1 | 2
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.3
	var radius := 0.36
	var height := 1.8
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = height
	_shape = CollisionShape3D.new()
	_shape.name = "HunterCollision"
	_shape.shape = capsule
	_shape.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(_shape)

	visual = AssetProvider.instantiate_model("character/enemy/%s" % hunter_type)
	if visual != null:
		add_child(visual)
	_build_lamp()

	global_position = LevelBlueprint.vec3(data.get("spawn", [0.0, 0.1, 0.0]), Vector3(0.0, 0.1, 0.0))
	rotation.y = deg_to_rad(float(data.get("yaw", 0.0)))

	var initial_name := str(data.get("alert", "unaware")).to_lower()
	var initial_state := AlertLedger.state_from_name(initial_name)
	_initial_state = initial_state
	_spawn_data = data.duplicate(true)
	alert.seed(initial_state, global_position)
	if initial_state == AlertLedger.State.SUSPICIOUS:
		alert.state_time = 0.0
	_last_alert_state = alert.state
	_update_lamp()


func reset_attempt() -> void:
	## Rewinds a living hunter to its spawn state for checkpoint retries.
	if not alive:
		return
	global_position = LevelBlueprint.vec3(_spawn_data.get("spawn", [0.0, 0.1, 0.0]), global_position)
	rotation.y = deg_to_rad(float(_spawn_data.get("yaw", 0.0)))
	velocity = Vector3.ZERO
	alert.seed(_initial_state, global_position)
	if _initial_state == AlertLedger.State.SUSPICIOUS:
		alert.state_time = 0.0
	_last_alert_state = alert.state
	_alert_reported = false
	_sees_player = false
	_sense_accum = 0.0
	_sight_accum = 0.0
	_being_executed = false
	_windup_timer = 0.0
	_attack_hit_pending = false
	_attack_cooldown = 0.0
	_shout_cooldown = 0.0
	_invuln_hit = 0.0
	_noisy_timer = 0.0
	_moving = false
	_stuck_elapsed = 0.0
	_avoid_side = 0.0
	_clear_search()
	patrol.configure(_spawn_data.get("patrol", []), bool(_spawn_data.get("loop", true)), float(_ai_tuning.get("patrol_wait_default", 1.5)))
	_update_lamp()


func _build_lamp() -> void:
	_lamp = MeshInstance3D.new()
	_lamp.name = "AlertLamp"
	var sphere := SphereMesh.new()
	sphere.radius = 0.095
	sphere.height = 0.19
	sphere.radial_segments = 8
	sphere.rings = 4
	_lamp.mesh = sphere
	_lamp.position = Vector3(0.0, 2.1, 0.0)
	_lamp_material = StandardMaterial3D.new()
	_lamp_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp_material.albedo_color = Color(0.95, 0.82, 0.22)
	_lamp.material_override = _lamp_material
	add_child(_lamp)


func _update_lamp() -> void:
	if _lamp == null or _lamp_material == null:
		return
	var color_name := alert.display_color() if alert != null else "yellow"
	match color_name:
		"red":
			_lamp_material.albedo_color = Color(0.95, 0.16, 0.13)
		"orange":
			_lamp_material.albedo_color = Color(0.97, 0.52, 0.1)
		_:
			_lamp_material.albedo_color = Color(0.95, 0.82, 0.22)


func is_alive() -> bool:
	return alive


func facing_dir() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func is_moving() -> bool:
	return _moving


func is_noisy() -> bool:
	return _noisy_timer > 0.0


func alert_color() -> String:
	return alert.display_color() if alert != null else "yellow"


func _physics_process(dt: float) -> void:
	if not alive or world == null:
		return
	if not world.is_playing():
		_decelerate(dt)
		_moving = false
		return
	# Timers.
	_noisy_timer = maxf(0.0, _noisy_timer - dt)
	_attack_cooldown = maxf(0.0, _attack_cooldown - dt)
	_shout_cooldown = maxf(0.0, _shout_cooldown - dt)
	_invuln_hit = maxf(0.0, _invuln_hit - dt)

	if _being_executed:
		_decelerate(dt)
		_moving = false
		return

	# Senses at 10 Hz.
	var senses_hz := maxf(float(Tuning.value("simulation.senses_hz", 10.0)), 1.0)
	var sense_interval := 1.0 / senses_hz
	_sense_accum += dt
	if _sense_accum >= sense_interval:
		var step := _sense_accum
		_sense_accum = 0.0
		_run_senses(step)

	# Advance the alert state machine every fixed tick.
	alert.tick(dt, _sees_player and alert.state == AlertLedger.State.HUNTING)
	_handle_state_change()

	match alert.state:
		AlertLedger.State.UNAWARE, AlertLedger.State.SUSPICIOUS:
			_tick_patrol(dt)
		AlertLedger.State.INVESTIGATING:
			_tick_investigate(dt)
		AlertLedger.State.HUNTING:
			_tick_hunt(dt)
		AlertLedger.State.SEARCHING:
			_tick_search(dt)

	_moving = Vector2(velocity.x, velocity.z).length() > 0.15


func _handle_state_change() -> void:
	if alert.state == _last_alert_state:
		return
	var old_state := _last_alert_state
	_last_alert_state = alert.state
	_scan_angle = rotation.y
	match alert.state:
		AlertLedger.State.SEARCHING:
			_begin_search()
		AlertLedger.State.HUNTING:
			_clear_search()
		AlertLedger.State.INVESTIGATING:
			_clear_search()
		AlertLedger.State.UNAWARE:
			_clear_search()
			patrol.waiting = false
			patrol.finished = false
			_sight_accum = 0.0
		AlertLedger.State.SUSPICIOUS:
			_clear_search()
	_update_lamp()
	# Alert statistics.
	if alert.state == AlertLedger.State.INVESTIGATING or alert.state == AlertLedger.State.SEARCHING or alert.state == AlertLedger.State.HUNTING:
		if not _alert_reported and old_state != AlertLedger.State.HUNTING:
			_alert_reported = true
			world.report_alert(self)
	elif alert.state == AlertLedger.State.UNAWARE:
		_alert_reported = false


# --- Senses -----------------------------------------------------------------

func _run_senses(sense_dt: float) -> void:
	var player = world.player
	_sees_player = false
	if player != null and is_instance_valid(player) and player.is_alive():
		var eye := global_position + Vector3(0.0, float(_sight_tuning.get("eye_height", 1.55)), 0.0)
		var target: Vector3 = player.global_position + Vector3(0.0, float(_sight_tuning.get("target_height", 1.15)), 0.0)
		var shadow_tuning: Dictionary = Tuning.section("shadow")
		var fully_shadowed: bool = world.shadow_field.is_footprint_shadowed(
			player.global_position,
			float(shadow_tuning.get("sample_radius", 0.3)),
			int(shadow_tuning.get("sample_count", 5))
		)
		var light_level: float = world.light_level_at(player.global_position)
		var line_clear := true
		if not fully_shadowed and light_level > 0.0:
			line_clear = _raycast(eye, target, 1).is_empty()
		var visible_player := SightRules.can_see(eye, facing_dir(), target, fully_shadowed, light_level, _sight_tuning, line_clear)
		_sees_player = visible_player
		if visible_player:
			if alert.state == AlertLedger.State.HUNTING:
				alert.on_sight(player.global_position)
				_sight_accum = _reaction_time
			else:
				var need := _reaction_time
				if alert.state == AlertLedger.State.INVESTIGATING or alert.state == AlertLedger.State.SEARCHING:
					need = _alert_reaction_time
				_sight_accum += sense_dt
				if _sight_accum >= need:
					var was_hunting := alert.state == AlertLedger.State.HUNTING
					alert.on_sight(player.global_position)
					_sight_accum = need
					if not was_hunting:
						world.report_detection(self)
						_shout()
		else:
			_sight_accum = maxf(0.0, _sight_accum - sense_dt * 1.5)
		if alert.state == AlertLedger.State.HUNTING and not visible_player:
			alert.on_lost_sight_now()

	# Hearing: process noise events newer than the last seen event id.
	if world.noise_events.size() > 0:
		var eye_h := global_position + Vector3(0.0, 1.2, 0.0)
		for event in world.noise_events:
			var event_id := int(event.get("id", 0))
			if event_id <= _last_noise_id:
				continue
			_last_noise_id = event_id
			if event.get("source") == self:
				continue
			var pos: Vector3 = event.get("position", Vector3.ZERO)
			var radius := float(event.get("radius", 0.0))
			if radius <= 0.0:
				continue
			var dist := global_position.distance_to(pos)
			if dist >= radius:
				continue
			var noise_target := pos + Vector3(0.0, 0.3, 0.0)
			var wall_hits := 1 if not _raycast(eye_h, noise_target, 1).is_empty() else 0
			var strength := SoundRules.audibility(dist, radius, wall_hits, _hearing_tuning)
			if strength >= float(_hearing_tuning.get("audible_threshold", 0.1)):
				alert.on_sound(pos, strength)

	# Bodies.
	if alert.state != AlertLedger.State.HUNTING:
		_sense_bodies()


func _sense_bodies() -> void:
	if world.bodies.is_empty():
		return
	var eye := global_position + Vector3(0.0, float(_sight_tuning.get("eye_height", 1.55)), 0.0)
	for body in world.bodies:
		if body == null or not is_instance_valid(body):
			continue
		var body_key: int = body.get_instance_id()
		if _seen_bodies.has(body_key):
			continue
		var body_pos: Vector3 = body.global_position + Vector3(0.0, 0.35, 0.0)
		var light_level: float = world.light_level_at(body.global_position)
		if light_level <= 0.01:
			continue
		var line_clear := _raycast(eye, body_pos, 1).is_empty()
		if SightRules.can_see_body(eye, facing_dir(), body_pos, light_level, _sight_tuning, line_clear):
			_seen_bodies[body_key] = true
			alert.on_body(body.global_position)


func _shout() -> void:
	if _shout_cooldown > 0.0:
		return
	_shout_cooldown = float(_alert_tuning.get("shout_cooldown", 5.0))
	_noisy_timer = maxf(_noisy_timer, float(_ai_tuning.get("idle_whistle_noise_time", 1.2)))
	AudioDirector.play_3d("audio/shout", global_position + Vector3(0.0, 1.5, 0.0), 0.0, 1.0, 40.0)
	world.propagate_shout(self, global_position)


# --- Movement behaviors -----------------------------------------------------

func _tick_patrol(dt: float) -> void:
	if not patrol.has_route():
		_decelerate(dt)
		return
	if alert.state == AlertLedger.State.SUSPICIOUS:
		_decelerate(dt)
		_scan(dt, 1.4)
		return
	if patrol.waiting:
		_decelerate(dt)
		_tick_idle(dt)
		patrol.tick_wait(dt)
		return
	if patrol.finished:
		_decelerate(dt)
		_tick_idle(dt)
		return
	var target := patrol.target()
	var arrived := _move_toward_point(target, _patrol_speed, dt, float(_alert_tuning.get("arrive_radius", 1.2)))
	if arrived:
		patrol.arrive()
		_idle_timer = _rng.randf_range(float(_ai_tuning.get("whistle_interval", [7.0, 16.0])[0]), float(_ai_tuning.get("whistle_interval", [7.0, 16.0])[1]))
		if _stuck_elapsed > 0.0:
			_stuck_elapsed = 0.0


func _tick_idle(dt: float) -> void:
	_idle_timer -= dt
	if _idle_timer <= 0.0:
		var interval: Array = _ai_tuning.get("whistle_interval", [7.0, 16.0])
		_idle_timer = _rng.randf_range(float(interval[0]), float(interval[1]))
		_idle_whistle_toggle = not _idle_whistle_toggle
		var asset := "audio/whistle" if _idle_whistle_toggle else "audio/voice/idle"
		AudioDirector.play_3d(asset, global_position + Vector3(0.0, 1.5, 0.0), -9.0, _rng.randf_range(0.9, 1.12), 20.0)
		_noisy_timer = maxf(_noisy_timer, float(_ai_tuning.get("idle_whistle_noise_time", 1.2)))


func _tick_investigate(dt: float) -> void:
	var target := alert.last_known
	var dist := global_position.distance_to(target)
	var arrived := dist <= float(_alert_tuning.get("arrive_radius", 1.2))
	if not arrived:
		arrived = _move_toward_point(target, _investigate_speed, dt, float(_alert_tuning.get("arrive_radius", 1.2)))
	if arrived or _stuck_elapsed >= float(_ai_tuning.get("stuck_time", 1.0)) + 0.5:
		_decelerate(dt)
		_scan(dt, 1.6)


func _tick_hunt(dt: float) -> void:
	var player = world.player
	if player == null or not is_instance_valid(player) or not player.is_alive():
		_decelerate(dt)
		return
	var target: Vector3 = player.global_position if _sees_player else alert.last_known
	var dist_player := global_position.distance_to(player.global_position)
	var attack_range := float(_ai_tuning.get("attack_range", 1.55))

	# Attack windup resolves even if the player moves slightly.
	if _windup_timer > 0.0:
		_windup_timer -= dt
		_decelerate(dt)
		_face_point(player.global_position, dt)
		if _windup_timer <= 0.0 and _attack_hit_pending:
			_attack_hit_pending = false
			_attack_cooldown = float(_ai_tuning.get("attack_cooldown", 1.15))
			var reach := attack_range + float(_ai_tuning.get("attack_damage_reach_bonus", 0.75))
			if player.is_alive() and global_position.distance_to(player.global_position) <= reach:
				var dmg := float(_ai_tuning.get("attack_damage", 17.0)) * _damage_mult
				player.take_damage(dmg, self)
				_noisy_timer = maxf(_noisy_timer, 0.5)
		return

	if _sees_player and dist_player <= attack_range + 0.12:
		_decelerate(dt)
		_face_point(player.global_position, dt)
		if _attack_cooldown <= 0.0:
			_windup_timer = float(_ai_tuning.get("attack_windup", 0.45))
			_attack_hit_pending = true
			_noisy_timer = maxf(_noisy_timer, 0.8)
			AudioDirector.play_3d("audio/swing/hunter", global_position + Vector3(0.0, 1.3, 0.0), -2.0, 0.85, 22.0)
			AudioDirector.play_3d("audio/voice/attack", global_position + Vector3(0.0, 1.5, 0.0), -3.0, 1.0, 22.0)
		return

	var arrived := _move_toward_point(target, _hunt_speed, dt, attack_range * 0.55)
	if arrived and not _sees_player:
		_decelerate(dt)
		_scan(dt, 1.8)


# --- Search -----------------------------------------------------------------

func _clear_search() -> void:
	_search_points.clear()
	_search_index = 0
	_search_wait = 0.0
	_search_point_elapsed = 0.0
	_search_switch = null
	_search_switch_elapsed = 0.0


func _begin_search() -> void:
	_clear_search()
	if _light_switch_enabled:
		_search_switch = world.find_search_switch(alert.last_known, float(_ai_tuning.get("search_switch_max_distance", 22.0)))
		if _search_switch != null:
			_search_switch_elapsed = 0.0
			return
	_generate_search_points(alert.last_known)


func _generate_search_points(center: Vector3) -> void:
	_search_points.clear()
	_search_index = 0
	_search_wait = 0.0
	_search_point_elapsed = 0.0
	var radius := float(_alert_tuning.get("search_radius", 6.0))
	var count := int(_alert_tuning.get("search_points", 3)) + _extra_search_points
	if _shadow_check_enabled and world.shadow_field != null:
		# Add nearby enabled shadow zone centers as explicit search checks.
		var shadow_centers: Array = []
		for poly in world.shadow_field.polygons:
			if not bool(poly.get("enabled", true)):
				continue
			var pts: PackedVector2Array = poly["points"]
			var sum := Vector2.ZERO
			for p in pts:
				sum += p
			var center2 := sum / float(maxi(pts.size(), 1))
			var dist2 := center2.distance_to(Vector2(center.x, center.z))
			if dist2 <= radius * 2.5:
				shadow_centers.append({"dist": dist2, "pos": Vector3(center2.x, 0.1, center2.y)})
		shadow_centers.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
		for i in mini(shadow_centers.size(), 2):
			_search_points.append(shadow_centers[i]["pos"])
	for i in count:
		var angle := _rng.randf_range(0.0, TAU)
		var r := sqrt(_rng.randf()) * radius
		var point := center + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		point.y = 0.1
		_search_points.append(world.clamp_to_bounds(point))


func _advance_search_point() -> void:
	_search_index += 1
	_search_point_elapsed = 0.0
	if _search_index >= _search_points.size():
		_generate_search_points(alert.last_known)


func _tick_search(dt: float) -> void:
	if _search_switch != null:
		if not is_instance_valid(_search_switch) or not world.shadow_zone_enabled_for_switch(_search_switch):
			_search_switch = null
		else:
			_search_switch_elapsed += dt
			var sw_pos: Vector3 = _search_switch.global_position
			var use_radius := float(_ai_tuning.get("search_switch_use_radius", 1.5))
			var dist := Vector2(global_position.x - sw_pos.x, global_position.z - sw_pos.z).length()
			if dist <= use_radius:
				world.flip_light_switch(_search_switch, self)
				_search_switch = null
				_generate_search_points(alert.last_known)
				return
			if _search_switch_elapsed >= float(_ai_tuning.get("search_switch_timeout", 9.0)):
				_search_switch = null
				_generate_search_points(alert.last_known)
				return
			_move_toward_point(sw_pos, _search_speed, dt, use_radius)
			return
	if _search_points.is_empty():
		_generate_search_points(alert.last_known)
	if _search_wait > 0.0:
		_decelerate(dt)
		_search_wait -= dt
		_scan(dt, 1.5)
		if _search_wait <= 0.0:
			_advance_search_point()
		return
	var target: Vector3 = _search_points[_search_index]
	_search_point_elapsed += dt
	var arrived := _move_toward_point(target, _search_speed, dt, float(_alert_tuning.get("arrive_radius", 1.2)))
	if arrived or _search_point_elapsed >= float(_ai_tuning.get("search_travel_timeout", 7.0)):
		_search_wait = float(_alert_tuning.get("search_point_time", 2.0))
		_search_point_elapsed = 0.0


# --- Movement helpers -------------------------------------------------------

func _scan(dt: float, rate: float) -> void:
	rotation.y += rate * dt


func _face_point(point: Vector3, dt: float) -> void:
	var dx := point.x - global_position.x
	var dz := point.z - global_position.z
	if absf(dx) + absf(dz) < 0.001:
		return
	var target_yaw := atan2(-dx, -dz)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(float(_ai_tuning.get("turn_rate", 8.0)) * dt, 0.0, 1.0))


func _decelerate(dt: float) -> void:
	var accel := float(_ai_tuning.get("acceleration", 12.0)) * dt
	velocity.x = move_toward(velocity.x, 0.0, accel)
	velocity.z = move_toward(velocity.z, 0.0, accel)
	velocity.y -= float(Tuning.num("player.gravity", 24.0)) * dt
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.2
	move_and_slide()


func _move_toward_point(target: Vector3, speed: float, dt: float, stop_distance: float) -> bool:
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist <= stop_distance:
		_decelerate(dt)
		_stuck_elapsed = 0.0
		return true
	var desired := to / dist
	var probe := float(_ai_tuning.get("avoid_probe", 1.5))
	_avoid_refresh_timer -= dt
	if _avoid_refresh_timer <= 0.0:
		_avoid_refresh_timer = float(_ai_tuning.get("avoid_refresh", 0.12))
		var origin := global_position + Vector3(0.0, 0.9, 0.0)
		var ahead_hit := not _raycast(origin, origin + desired * probe, 1).is_empty()
		if not ahead_hit:
			_avoid_side = 0.0
		else:
			var turn := deg_to_rad(float(_ai_tuning.get("avoid_turn_deg", 55.0)))
			var left_dir := desired.rotated(Vector3.UP, turn)
			var right_dir := desired.rotated(Vector3.UP, -turn)
			var left_clear := _raycast(origin, origin + left_dir * probe, 1).is_empty()
			var right_clear := _raycast(origin, origin + right_dir * probe, 1).is_empty()
			if left_clear and not right_clear:
				_avoid_side = 1.0
			elif right_clear and not left_clear:
				_avoid_side = -1.0
			elif left_clear and right_clear:
				if _avoid_side == 0.0:
					_avoid_side = 1.0 if (abs(global_position.x * 3.0 + global_position.z) % 2.0) < 1.0 else -1.0
			elif _avoid_side == 0.0:
				_avoid_side = 1.0
	var move_dir := desired
	if _avoid_side != 0.0:
		move_dir = desired.rotated(Vector3.UP, deg_to_rad(float(_ai_tuning.get("avoid_turn_deg", 55.0))) * _avoid_side)
	var target_vx := move_dir.x * speed
	var target_vz := move_dir.z * speed
	var accel := float(_ai_tuning.get("acceleration", 12.0)) * dt
	velocity.x = move_toward(velocity.x, target_vx, accel)
	velocity.z = move_toward(velocity.z, target_vz, accel)
	velocity.y -= float(Tuning.num("player.gravity", 24.0)) * dt
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.2
	var target_yaw := atan2(-move_dir.x, -move_dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(float(_ai_tuning.get("turn_rate", 8.0)) * dt, 0.0, 1.0))
	var before := global_position
	move_and_slide()
	var moved := before.distance_to(global_position)
	if moved < speed * dt * 0.25:
		_stuck_elapsed += dt
	else:
		_stuck_elapsed = maxf(0.0, _stuck_elapsed - dt * 2.0)
	if _stuck_elapsed >= float(_ai_tuning.get("stuck_time", 1.0)):
		_avoid_side = -_avoid_side if _avoid_side != 0.0 else 1.0
		_stuck_elapsed *= 0.5
	return false


# --- Damage, execution, death ----------------------------------------------

func take_damage(amount: float, attacker = null) -> bool:
	if not alive or _being_executed or _invuln_hit > 0.0:
		return false
	var dmg := maxf(amount, 0.0)
	if dmg <= 0.0:
		return false
	_invuln_hit = 0.12
	health -= dmg
	AudioDirector.play_3d("audio/voice/hurt", global_position + Vector3(0.0, 1.5, 0.0), -4.0, 1.0, 24.0)
	if attacker != null and attacker == world.player:
		_alert_to_attacker(attacker)
	if health <= 0.0:
		_die("combat", attacker, -1)
	return true


func _alert_to_attacker(attacker) -> void:
	if alert == null or attacker == null:
		return
	var was_hunting := alert.state == AlertLedger.State.HUNTING
	alert.on_sight(attacker.global_position)
	_sight_accum = _reaction_time
	if not was_hunting:
		world.report_detection(self)
		_shout()


func begin_execution(_tier: int) -> void:
	if not alive:
		return
	_being_executed = true
	velocity = Vector3.ZERO
	_windup_timer = 0.0
	_attack_hit_pending = false


func cancel_execution(attacker_pos: Vector3) -> void:
	if not alive or not _being_executed:
		return
	_being_executed = false
	var was_hunting := alert.state == AlertLedger.State.HUNTING
	alert.on_sight(attacker_pos)
	_sight_accum = _reaction_time
	if not was_hunting:
		world.report_detection(self)
		_shout()


func kill_by_execution(tier: int, attacker) -> void:
	if not alive:
		return
	_being_executed = false
	_die("execution", attacker, tier)


func _die(cause: String, attacker, tier: int) -> void:
	if not alive:
		return
	alive = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_moving = false
	_noisy_timer = 0.0
	_windup_timer = 0.0
	_attack_hit_pending = false
	if _lamp != null:
		_lamp.visible = false
	if visual != null:
		visual.visible = false
	AudioDirector.play_3d("audio/voice/death", global_position + Vector3(0.0, 1.0, 0.0), -3.0, 0.9, 30.0)
	world.on_hunter_killed(self, cause, attacker, tier)


# --- Helpers ----------------------------------------------------------------

func _raycast(from: Vector3, to: Vector3, mask: int = 1) -> Dictionary:
	if not is_inside_tree():
		return {}
	var world_3d := get_world_3d()
	if world_3d == null:
		return {}
	var space := world_3d.direct_space_state
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return space.intersect_ray(query)
