class_name PlayerUnit
extends CharacterBody3D
## Third-person player controller: crouch/walk/sprint/drag/peek, weapon pickups,
## melee, throws, wall taps, execution hold/commit, health and death.
## All gameplay runs in _physics_process at the fixed 60 Hz timestep.

enum State { FREE, DRAGGING, EXECUTING, DEAD }

var world = null
var camera_rig: CameraRig = null
var visual: Node3D = null
var weapon_visual: Node3D = null

var state: int = State.FREE
var health: float = 100.0
var max_health: float = 100.0
var input_enabled: bool = true

var weapon_id: String = ""
var weapon_uses: int = 0
var mode: String = "walk"
var is_crouching: bool = false

var drag_body = null
var strike_timer: StrikeTimer
var execution_target = null
var execution_tier: int = 0
var execution_duration: float = 1.0
var execution_clock: float = 0.0
var hold_target = null
var hold_start_pos: Vector3 = Vector3.ZERO
var execution_candidate = null

var prompt_text: String = ""
var _prompt_timer: float = 0.0

var _invuln: float = 0.0
var _attack_cooldown: float = 0.0
var _wall_tap_cooldown: float = 0.0
var _step_timer: float = 0.0
var _step_count: int = 0
var _walk_phase: float = 0.0
var _heartbeat_timer: float = 0.0
var _breath_timer: float = 1.5
var _attack_anim: float = 0.0
var _visual_restore_timer: float = 0.0
var _exec_tuning: Dictionary = {}
var _player_tuning: Dictionary = {}


func _ready() -> void:
	add_to_group("player")
	_player_tuning = Tuning.section("player")
	_exec_tuning = Tuning.section("execution")
	max_health = float(_player_tuning.get("max_health", 100.0))
	health = max_health
	strike_timer = StrikeTimer.new(_exec_tuning)

	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.35
	var shape := CapsuleShape3D.new()
	shape.radius = float(_player_tuning.get("radius", 0.34))
	shape.height = float(_player_tuning.get("height", 1.78))
	var col := CollisionShape3D.new()
	col.name = "PlayerCollision"
	col.shape = shape
	col.position = Vector3(0.0, shape.height * 0.5, 0.0)
	add_child(col)

	visual = AssetProvider.instantiate_model("character/player")
	if visual != null:
		visual.position = Vector3.ZERO
		add_child(visual)


func setup(world_node, spawn_pos: Vector3, yaw_deg: float) -> void:
	world = world_node
	global_position = spawn_pos
	rotation.y = deg_to_rad(yaw_deg)
	health = max_health
	state = State.FREE
	invuln_reset()
	velocity = Vector3.ZERO
	if camera_rig != null:
		camera_rig.yaw = rotation.y
		camera_rig.set_target(self)


func assign_camera(rig: CameraRig) -> void:
	camera_rig = rig
	if camera_rig != null:
		camera_rig.set_target(self)
		camera_rig.yaw = rotation.y


func invuln_reset() -> void:
	_invuln = 0.0
	_attack_cooldown = 0.0
	_wall_tap_cooldown = 0.0


func is_alive() -> bool:
	return state != State.DEAD and health > 0.0


func is_executing() -> bool:
	return state == State.EXECUTING


func is_dragging() -> bool:
	return state == State.DRAGGING


func health_fraction() -> float:
	return clampf(health / maxf(max_health, 1.0), 0.0, 1.0)


func facing_dir() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func set_visual_hidden(hidden: bool) -> void:
	if visual != null:
		visual.visible = not hidden


func apply_checkpoint(pos: Vector3, yaw_deg: float = 0.0) -> void:
	if state == State.DEAD or state == State.EXECUTING:
		return
	if state == State.DRAGGING:
		_drop_dragged_body()
	global_position = pos
	velocity = Vector3.ZERO
	rotation.y = deg_to_rad(yaw_deg)
	if camera_rig != null:
		camera_rig.yaw = rotation.y
		camera_rig.set_target(self)
	health = max_health
	_invuln = float(_player_tuning.get("damage", {}).get("invuln_time", 0.55))


func revive_at(pos: Vector3, yaw_deg: float = 0.0) -> void:
	## Revives a dead player at a respawn point (checkpoint retry). Does not reset weapons,
	## so the loadout picked up before dying is kept.
	if state == State.EXECUTING:
		_abort_execution()
	if state == State.DRAGGING:
		_drop_dragged_body()
	state = State.FREE
	health = max_health
	execution_target = null
	execution_clock = 0.0
	hold_target = null
	if strike_timer != null:
		strike_timer.cancel()
	if visual != null:
		visual.rotation.z = 0.0
		visual.position.y = 0.0
		visual.visible = true
	input_enabled = true
	apply_checkpoint(pos, yaw_deg)
	_invuln = float(_player_tuning.get("damage", {}).get("respawn_invuln_time", 1.2))


# --- Main tick --------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if world == null:
		return
	_tick_timers(dt)
	if state == State.DEAD:
		return
	if state == State.EXECUTING:
		_tick_execution(dt)
		return

	var playing: bool = input_enabled and world.is_playing()
	if not playing:
		_apply_motion(Vector2.ZERO, dt, false)
		_set_prompt("")
		execution_candidate = null
		if strike_timer.active:
			_cancel_hold()
		if camera_rig != null:
			camera_rig.set_peek(0.0)
		return

	# Camera mode toggles.
	if Input.is_action_just_pressed("first_person") and camera_rig != null and not strike_timer.active:
		if camera_rig.first_person:
			camera_rig.set_first_person(false)
		else:
			camera_rig.set_peek(0.0)
			camera_rig.set_first_person(true)
		AudioDirector.play_2d("audio/ui/click", -10.0)
	if Input.is_action_just_pressed("camera_lock") and camera_rig != null:
		camera_rig.toggle_lock()
		AudioDirector.play_2d("audio/ui/click", -10.0)

	# Execution hold state.
	execution_candidate = _find_execution_candidate()
	if strike_timer.active:
		if hold_target == null or not is_instance_valid(hold_target) or not _hold_still_valid():
			_cancel_hold()
		else:
			strike_timer.advance(dt)
			if Input.is_action_just_released("execute"):
				_commit_execution()
				return
			if not Input.is_action_pressed("execute"):
				_cancel_hold()
	elif execution_candidate != null and Input.is_action_just_pressed("execute"):
		_begin_hold(execution_candidate)

	# Other actions (blocked while holding an execution).
	if not strike_timer.active:
		if Input.is_action_just_pressed("interact"):
			_handle_interact()
		if Input.is_action_just_pressed("attack"):
			_try_attack()
		if Input.is_action_just_pressed("throw_item"):
			_try_throw()
		if Input.is_action_just_pressed("wall_tap"):
			_try_wall_tap()

	# Peek probe (third-person only, not while dragging).
	var peek_side := 0.0
	var dragging := state == State.DRAGGING
	if Input.is_action_pressed("peek") and not dragging and not strike_timer.active:
		var rig_fp := camera_rig != null and camera_rig.first_person
		if not rig_fp:
			peek_side = _compute_peek_side()
	if camera_rig != null:
		camera_rig.set_peek(peek_side)

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()
	var crouching := Input.is_action_pressed("crouch") and not dragging
	var sprinting := Input.is_action_pressed("sprint") and not dragging and not crouching and input_vec.length() > 0.1 and peek_side == 0.0
	mode = "walk"
	if dragging:
		mode = "drag"
	elif crouching:
		mode = "crouch"
	elif peek_side != 0.0:
		mode = "peek"
	elif sprinting:
		mode = "sprint"
	is_crouching = crouching
	_apply_motion(input_vec, dt, true)
	_update_drag(dt)
	_update_noise_and_steps(dt, input_vec)
	_update_visual(dt)
	_refresh_prompt(dt)


func _tick_timers(dt: float) -> void:
	_invuln = maxf(0.0, _invuln - dt)
	_attack_cooldown = maxf(0.0, _attack_cooldown - dt)
	_wall_tap_cooldown = maxf(0.0, _wall_tap_cooldown - dt)
	_attack_anim = maxf(0.0, _attack_anim - dt)
	if state == State.DEAD:
		return
	# Low-health feedback: heartbeat and breathing, no health bar.
	var ratio := health_fraction()
	var threshold := float(Tuning.value("fx.low_health_threshold", 0.35))
	if ratio <= threshold and ratio > 0.0:
		_heartbeat_timer -= dt
		if _heartbeat_timer <= 0.0:
			var pitch := lerpf(0.86, 1.12, ratio)
			AudioDirector.play_2d("audio/heartbeat", -5.0 - 7.0 * (1.0 - ratio), pitch)
			_heartbeat_timer = lerpf(0.55, 1.05, ratio)
		_breath_timer -= dt
		if _breath_timer <= 0.0:
			AudioDirector.play_2d("audio/breath", -14.0, 1.0)
			_breath_timer = 2.2 + ratio * 1.4


func _apply_motion(input_vec: Vector2, dt: float, allow_turn: bool) -> void:
	var cam_forward := camera_rig.camera_forward_flat() if camera_rig != null else facing_dir()
	var cam_right := camera_rig.camera_right_flat() if camera_rig != null else Vector3(1.0, 0.0, 0.0)
	var desired_dir := cam_forward * (-input_vec.y) + cam_right * input_vec.x
	if desired_dir.length() > 1.0:
		desired_dir = desired_dir.normalized()
	var speed := float(_player_tuning.get("speeds", {}).get(mode, 2.45))
	var target_x := desired_dir.x * speed
	var target_z := desired_dir.z * speed
	var accel := float(_player_tuning.get("acceleration", 16.0)) * dt
	velocity.x = move_toward(velocity.x, target_x, accel)
	velocity.z = move_toward(velocity.z, target_z, accel)
	velocity.y -= float(_player_tuning.get("gravity", 24.0)) * dt
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.2
	move_and_slide()
	if allow_turn and desired_dir.length() > 0.05 and state != State.EXECUTING:
		var target_yaw := atan2(-desired_dir.x, -desired_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(float(_player_tuning.get("turn_rate", 12.0)) * dt, 0.0, 1.0))


func _update_visual(dt: float) -> void:
	if visual == null:
		return
	var target_scale_y := 0.7 if is_crouching else 1.0
	var cur := visual.scale
	cur.y = lerpf(cur.y, target_scale_y, clampf(10.0 * dt, 0.0, 1.0))
	visual.scale = cur
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 0.25 and is_on_floor():
		_walk_phase += horiz_speed * dt * 2.4
		var bob := absf(sin(_walk_phase)) * 0.035
		visual.position.y = lerpf(visual.position.y, bob, clampf(14.0 * dt, 0.0, 1.0))
	else:
		visual.position.y = lerpf(visual.position.y, 0.0, clampf(12.0 * dt, 0.0, 1.0))
	if _attack_anim > 0.0 and weapon_visual != null:
		weapon_visual.rotation.x = -sin((_attack_anim / 0.2) * PI) * 1.1
	elif weapon_visual != null:
		weapon_visual.rotation.x = lerpf(weapon_visual.rotation.x, 0.0, clampf(16.0 * dt, 0.0, 1.0))


func _update_noise_and_steps(dt: float, input_vec: Vector2) -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if input_vec.length() > 0.1 and horiz_speed > 0.25:
		var noise_mode := "crouch" if mode == "peek" else mode
		var intervals: Dictionary = _player_tuning.get("noise_interval", {})
		var interval := float(intervals.get(noise_mode, 0.45))
		_step_timer -= dt
		if _step_timer <= 0.0:
			_step_timer = interval
			_step_count += 1
			var surface: String = world.surface_at(global_position)
			var radius := SoundRules.footstep_radius(noise_mode, surface, _player_tuning)
			world.emit_noise(global_position, radius, "footstep", self)
			var vol := -16.0
			match noise_mode:
				"sprint":
					vol = -3.0
				"walk":
					vol = -10.0
				"drag":
					vol = -13.0
				_:
					vol = -20.0
			var pitch := 0.94 + float(_step_count % 5) * 0.028
			AudioDirector.play_3d("audio/footstep/%s" % surface, global_position, vol, pitch, 16.0, "SFX", false)
	else:
		_step_timer = minf(_step_timer, 0.08)


func _compute_peek_side() -> float:
	var origin := global_position + Vector3(0.0, 1.05, 0.0)
	var right := camera_rig.camera_right_flat() if camera_rig != null else Vector3(1.0, 0.0, 0.0)
	var probe := float(_player_tuning.get("peek", {}).get("probe_distance", 0.85))
	var off := float(_player_tuning.get("peek", {}).get("probe_offset", 0.55))
	var left_origin := origin - right * off
	var right_origin := origin + right * off
	var left_hit := not _raycast(left_origin, left_origin - right * probe, 1).is_empty()
	var right_hit := not _raycast(right_origin, right_origin + right * probe, 1).is_empty()
	if left_hit and not right_hit:
		return -1.0
	if right_hit and not left_hit:
		return 1.0
	if left_hit and right_hit:
		var axis := Input.get_axis("move_left", "move_right")
		return -1.0 if axis < 0.0 else 1.0
	return 0.0


# --- Dragging ---------------------------------------------------------------

func _handle_interact() -> void:
	if state == State.DRAGGING:
		_drop_dragged_body()
		return
	var pickup_radius := float(_player_tuning.get("pickup_radius", 1.4))
	var interact_range := float(_player_tuning.get("interact_range", 2.2))
	var pickup = world.nearest_pickup(global_position, pickup_radius)
	if pickup != null:
		world.take_pickup(pickup, self)
		return
	var switch_node = world.nearest_switch(global_position, interact_range)
	if switch_node != null:
		world.flip_light_switch(switch_node, self)
		return
	var body = world.nearest_body(global_position, interact_range)
	if body != null:
		_start_drag(body)


func _start_drag(body) -> void:
	if body == null or not is_instance_valid(body):
		return
	state = State.DRAGGING
	drag_body = body
	if body.has_method("set_dragged"):
		body.set_dragged(true)
	AudioDirector.play_2d("audio/ui/click", -12.0, 0.8)


func _drop_dragged_body() -> void:
	if drag_body != null and is_instance_valid(drag_body) and drag_body.has_method("set_dragged"):
		drag_body.set_dragged(false)
	drag_body = null
	if state == State.DRAGGING:
		state = State.FREE


func _update_drag(dt: float) -> void:
	if state != State.DRAGGING or drag_body == null or not is_instance_valid(drag_body):
		if state == State.DRAGGING:
			state = State.FREE
		drag_body = null
		return
	var drag_tuning: Dictionary = _player_tuning.get("drag", {})
	var follow := float(drag_tuning.get("follow_distance", 1.15))
	var max_dist := float(drag_tuning.get("max_distance", 2.2))
	var behind := global_position - facing_dir() * follow
	behind.y = 0.06
	var cur: Vector3 = drag_body.global_position
	if cur.distance_to(behind) > max_dist:
		drag_body.global_position = behind
	else:
		drag_body.global_position = cur.lerp(behind, clampf(12.0 * dt, 0.0, 1.0))


# --- Weapons ----------------------------------------------------------------

func weapon_definition() -> Dictionary:
	if weapon_id == "":
		return {}
	return Tuning.weapon_definition(weapon_id)


func weapon_display_name() -> String:
	if weapon_id == "":
		return "Unarmed"
	return str(weapon_definition().get("display_name", weapon_id.capitalize()))


func equip_weapon(id: String, uses: int = -1) -> void:
	if id == "":
		unequip_weapon()
		return
	var def := Tuning.weapon_definition(id)
	weapon_id = id
	weapon_uses = uses if uses > 0 else int(def.get("uses", 1))
	_update_weapon_visual()
	AudioDirector.play_3d("audio/pickup", global_position, -6.0, 1.0, 14.0, "SFX", false)


func unequip_weapon() -> void:
	if weapon_visual != null and is_instance_valid(weapon_visual):
		weapon_visual.queue_free()
	weapon_visual = null
	weapon_id = ""
	weapon_uses = 0


func _update_weapon_visual() -> void:
	if weapon_visual != null and is_instance_valid(weapon_visual):
		weapon_visual.queue_free()
	weapon_visual = null
	if weapon_id == "" or visual == null:
		return
	weapon_visual = AssetProvider.instantiate_model("weapon/%s" % weapon_id)
	if weapon_visual == null:
		return
	weapon_visual.position = Vector3(0.32, 1.02, -0.24)
	weapon_visual.rotation = Vector3(-0.2, 0.0, 0.15)
	visual.add_child(weapon_visual)


func _consume_weapon_use() -> void:
	if weapon_id == "":
		return
	weapon_uses -= 1
	if weapon_uses <= 0:
		unequip_weapon()


func _try_attack() -> void:
	if _attack_cooldown > 0.0:
		return
	_attack_cooldown = float(_player_tuning.get("attack", {}).get("cooldown", 0.7))
	var aim := camera_rig.camera_forward_flat() if camera_rig != null else facing_dir()
	if aim.length_squared() > 0.001:
		rotation.y = atan2(-aim.x, -aim.z)
	var armed := weapon_id != ""
	var def := weapon_definition() if armed else {}
	var is_melee := armed and not bool(def.get("throwable", false))
	var reach := float(def.get("melee_range", _player_tuning.get("attack", {}).get("range", 1.7))) if is_melee else float(_player_tuning.get("attack", {}).get("range", 1.7))
	var noise := float(def.get("noise_radius", _player_tuning.get("attack", {}).get("noise_radius", 3.5))) if armed else float(_player_tuning.get("attack", {}).get("noise_radius", 3.5))
	var damage := float(def.get("damage", _player_tuning.get("attack", {}).get("unarmed_damage", 7.0))) if armed else float(_player_tuning.get("attack", {}).get("unarmed_damage", 7.0))
	if armed and bool(def.get("throwable", false)):
		damage = float(_player_tuning.get("attack", {}).get("unarmed_damage", 7.0))
	var arc_cos := cos(deg_to_rad(float(_player_tuning.get("attack", {}).get("arc_deg", 80.0)) * 0.5))
	var best = null
	var best_dist := 9999.0
	for hunter in world.hunters:
		if not is_instance_valid(hunter) or not hunter.is_alive():
			continue
		var rel: Vector3 = hunter.global_position - global_position
		rel.y = 0.0
		var dist := rel.length()
		if dist > reach + 0.38:
			continue
		if dist > 0.001 and aim.dot(rel / dist) < arc_cos:
			continue
		if dist < best_dist:
			best_dist = dist
			best = hunter
	_attack_anim = 0.2
	AudioDirector.play_3d("audio/swing/%s" % (weapon_id if weapon_id != "" else "unarmed"), global_position, -4.0, 1.0, 20.0, "SFX", false)
	world.emit_noise(global_position, noise, "weapon_swing", self)
	if best != null:
		AudioDirector.play_3d("audio/hit", best.global_position, -1.0, 1.0, 22.0)
		best.take_damage(damage, self)
	if armed:
		_consume_weapon_use()


func _try_throw() -> void:
	if weapon_id == "" or weapon_uses <= 0:
		return
	var def := weapon_definition()
	if not bool(def.get("throwable", false)):
		return
	var aim := Vector3(0.0, 0.0, -1.0)
	if camera_rig != null and camera_rig.camera != null:
		aim = -camera_rig.camera.global_transform.basis.z
		aim = aim.normalized()
	else:
		aim = facing_dir()
	var origin := global_position + Vector3(0.0, 1.25, 0.0)
	var max_range := float(_player_tuning.get("throw", {}).get("range", 15.0))
	var target := origin + aim * max_range
	var hit := _raycast(origin, target, 1)
	if not hit.is_empty():
		target = hit["position"]
	target.y = maxf(target.y, 0.12)
	var throw_radius := maxf(
		float(_player_tuning.get("throw", {}).get("noise_radius", 12.0)),
		float(def.get("noise_radius", 0.0))
	)
	var thrown_id := weapon_id
	_consume_weapon_use()
	_attack_anim = 0.2
	AudioDirector.play_3d("audio/swing/throw", origin, -5.0, 1.15, 20.0, "SFX", false)
	world.spawn_thrown_object(origin, target, thrown_id, throw_radius)


func _try_wall_tap() -> void:
	if _wall_tap_cooldown > 0.0:
		return
	var tap_tuning: Dictionary = _player_tuning.get("wall_tap", {})
	var reach := float(tap_tuning.get("reach", 2.4))
	var origin := global_position + Vector3(0.0, 1.15, 0.0)
	var dir := camera_rig.camera_forward_flat() if camera_rig != null else facing_dir()
	var hit := _raycast(origin, origin + dir * reach, 1)
	if hit.is_empty():
		return
	_wall_tap_cooldown = float(tap_tuning.get("cooldown", 1.1))
	var tap_pos: Vector3 = hit["position"] + hit["normal"] * 0.04
	var radius := float(tap_tuning.get("radius", 9.0))
	world.emit_noise(tap_pos, radius, "wall_tap", self)
	AudioDirector.play_3d("audio/wall_tap", tap_pos, 0.0, 1.0, 26.0)
	_attack_anim = 0.2


# --- Executions -------------------------------------------------------------

func _find_execution_candidate():
	if weapon_id == "" or not bool(weapon_definition().get("can_execute", true)):
		return null
	var exec_player: Dictionary = _player_tuning.get("execution", {})
	var max_range := float(exec_player.get("range", 1.95))
	var behind_dot := float(exec_player.get("behind_dot", -0.2))
	var best = null
	var best_dist := 9999.0
	for hunter in world.hunters:
		if not is_instance_valid(hunter) or not hunter.is_alive():
			continue
		if hunter.alert == null or hunter.alert.state != AlertLedger.State.UNAWARE:
			continue
		var to_player: Vector3 = global_position - hunter.global_position
		to_player.y = 0.0
		var dist := to_player.length()
		if dist > max_range:
			continue
		if dist > 0.001 and hunter.facing_dir().dot(to_player / dist) > behind_dot:
			continue
		if dist < best_dist:
			best_dist = dist
			best = hunter
	return best


func _begin_hold(target) -> void:
	strike_timer.begin()
	hold_target = target
	hold_start_pos = global_position
	AudioDirector.play_2d("audio/ui/click", -14.0, 0.75)


func _cancel_hold() -> void:
	strike_timer.cancel()
	hold_target = null


func _hold_still_valid() -> bool:
	if hold_target == null or not is_instance_valid(hold_target) or not hold_target.is_alive():
		return false
	if hold_target.alert == null or hold_target.alert.state != AlertLedger.State.UNAWARE:
		return false
	var exec_player: Dictionary = _player_tuning.get("execution", {})
	var max_dist := float(exec_player.get("hold_cancel_distance", 2.6))
	if global_position.distance_to(hold_target.global_position) > max_dist:
		return false
	var cancel_move := float(exec_player.get("move_cancel_distance", 0.7))
	if hold_start_pos.distance_to(global_position) > cancel_move:
		return false
	return true


func _commit_execution() -> void:
	var tier := strike_timer.release_and_consume()
	var target = hold_target
	hold_target = null
	if target == null or not is_instance_valid(target) or not target.is_alive():
		return
	var durations: Array = _exec_tuning.get("durations", [1.5, 2.3, 3.4])
	execution_tier = tier
	execution_target = target
	execution_duration = float(durations[clampi(tier, 0, durations.size() - 1)])
	execution_clock = execution_duration
	state = State.EXECUTING
	velocity = Vector3.ZERO
	execution_candidate = null
	_set_prompt("")
	if camera_rig != null:
		camera_rig.set_peek(0.0)
		camera_rig.input_enabled = false
	world.begin_execution(self, target, tier, execution_duration)


func _tick_execution(dt: float) -> void:
	execution_clock -= dt
	if execution_clock <= 0.0:
		_complete_execution()


func execution_progress() -> float:
	if execution_duration <= 0.0001:
		return 1.0
	return clampf(1.0 - execution_clock / execution_duration, 0.0, 1.0)


func _complete_execution() -> void:
	var target = execution_target
	var tier := execution_tier
	execution_target = null
	execution_clock = 0.0
	if target != null and is_instance_valid(target) and target.is_alive():
		target.kill_by_execution(tier, self)
	_consume_weapon_use()
	state = State.FREE
	if camera_rig != null:
		camera_rig.input_enabled = input_enabled
	world.end_execution(self, target, tier, true)


func _abort_execution() -> void:
	var target = execution_target
	var tier := execution_tier
	execution_target = null
	execution_clock = 0.0
	hold_target = null
	if strike_timer != null:
		strike_timer.cancel()
	state = State.FREE
	if camera_rig != null:
		camera_rig.input_enabled = input_enabled
	world.end_execution(self, target, tier, false)


func _set_prompt(text: String) -> void:
	prompt_text = text


func _refresh_prompt(dt: float) -> void:
	_prompt_timer -= dt
	if _prompt_timer > 0.0:
		return
	_prompt_timer = 0.15
	if strike_timer.active:
		var tier := strike_timer.current_tier()
		_set_prompt("Release to execute — %s" % StrikeTimer.tier_display_name(tier, _exec_tuning))
		return
	if execution_candidate != null and is_instance_valid(execution_candidate):
		_set_prompt("Hold [%s] Execute — %s" % [world.execute_key_hint(), str(execution_candidate.get("display_name"))])
		return
	if state == State.DRAGGING:
		_set_prompt("[%s] Drop body" % world.interact_key_hint())
		return
	var pickup = world.nearest_pickup(global_position, float(_player_tuning.get("pickup_radius", 1.4)))
	if pickup != null:
		_set_prompt("[%s] Pick up %s" % [world.interact_key_hint(), world.pickup_display_name(pickup)])
		return
	var switch_node = world.nearest_switch(global_position, float(_player_tuning.get("interact_range", 2.2)))
	if switch_node != null:
		_set_prompt("[%s] Flip light switch" % world.interact_key_hint())
		return
	var body = world.nearest_body(global_position, float(_player_tuning.get("interact_range", 2.2)))
	if body != null:
		_set_prompt("[%s] Drag body" % world.interact_key_hint())
		return
	_set_prompt("")


# --- Damage / death ---------------------------------------------------------

func take_damage(amount: float, source = null) -> bool:
	if state == State.DEAD:
		return false
	if _invuln > 0.0:
		return false
	var dmg := maxf(amount, 0.0)
	if dmg <= 0.0:
		return false
	health = maxf(0.0, health - dmg)
	_invuln = float(_player_tuning.get("damage", {}).get("invuln_time", 0.55))
	world.on_player_hit(dmg, source)
	AudioDirector.play_2d("audio/hit", -2.0, 0.92)
	if health <= 0.0:
		_die()
	return true


func _die() -> void:
	if state == State.DEAD:
		return
	if state == State.EXECUTING:
		_abort_execution()
	if state == State.DRAGGING:
		_drop_dragged_body()
	if strike_timer.active:
		_cancel_hold()
	state = State.DEAD
	velocity = Vector3.ZERO
	if camera_rig != null:
		camera_rig.set_peek(0.0)
		camera_rig.input_enabled = false
	if visual != null:
		visual.rotation.z = deg_to_rad(84.0)
		visual.position.y = 0.28
	_set_prompt("")
	world.on_player_died()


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
