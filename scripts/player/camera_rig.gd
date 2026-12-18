class_name CameraRig
extends Node3D
## Third-person fixed auto-camera with optional lock, first-person aim mode,
## collision via SpringArm3D, peek offset, and smooth configurable look.

var target: Node3D
var arm: SpringArm3D
var camera: Camera3D

var yaw: float = 0.0
var pitch: float = deg_to_rad(-16.0)
var locked: bool = false
var first_person: bool = false
var input_enabled: bool = true

var _manual_look_timer: float = 0.0
var _smoothed_target: Vector3 = Vector3.ZERO
var _peek_side: float = 0.0
var _peek_current: float = 0.0
var _initialized: bool = false

var _cam_tuning: Dictionary = {}
var _distance: float = 4.3
var _height: float = 1.95
var _fov: float = 65.0


func _ready() -> void:
	_cam_tuning = Tuning.section("camera")
	_distance = float(_cam_tuning.get("distance", 4.3))
	_height = float(_cam_tuning.get("height", 1.95))
	_fov = float(_cam_tuning.get("fov", 65.0))
	pitch = deg_to_rad(float(_cam_tuning.get("pitch_deg", -16.0)))
	locked = bool(SaveManager.setting("camera_lock", false))
	arm = SpringArm3D.new()
	arm.name = "SpringArm"
	arm.spring_length = _distance
	arm.margin = float(_cam_tuning.get("collision_margin", 0.22))
	arm.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 0.22
	arm.shape = shape
	add_child(arm)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = _fov
	camera.near = 0.08
	camera.far = 140.0
	camera.position = Vector3.ZERO
	arm.add_child(camera)
	arm.rotation.x = pitch


func set_target(node: Node3D) -> void:
	target = node
	if target != null:
		_smoothed_target = target.global_position
		_initialized = true


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		add_look(motion.relative.x, motion.relative.y, "mouse")


func add_look(rel_x: float, rel_y: float, source: String = "mouse") -> void:
	if not input_enabled:
		return
	var mult := float(SaveManager.setting("look_sensitivity", 1.0))
	var sensitivity := 0.0023
	if source == "mouse":
		sensitivity = float(_cam_tuning.get("mouse_sensitivity", 0.0023))
	elif source == "touch":
		sensitivity = float(_cam_tuning.get("touch_sensitivity", 0.0032))
	elif source == "gamepad":
		sensitivity = float(_cam_tuning.get("gamepad_sensitivity", 2.4)) * 0.016
	else:
		sensitivity = float(_cam_tuning.get("mouse_sensitivity", 0.0023))
	var invert_x := bool(SaveManager.setting("invert_x", false))
	var invert_y := bool(SaveManager.setting("invert_y", false))
	var dx := rel_x * sensitivity * mult
	var dy := rel_y * sensitivity * mult
	if invert_x:
		dx = -dx
	if invert_y:
		dy = -dy
	yaw -= dx
	pitch -= dy
	_clamp_pitch()
	_manual_look_timer = 0.0


func _clamp_pitch() -> void:
	var lo := deg_to_rad(float(_cam_tuning.get("min_pitch_deg", -58.0)))
	var hi := deg_to_rad(float(_cam_tuning.get("max_pitch_deg", 32.0)))
	pitch = clampf(pitch, lo, hi)


func _physics_process(dt: float) -> void:
	if not input_enabled:
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length_squared() > 0.01:
		var mult := float(SaveManager.setting("look_sensitivity", 1.0))
		var pad_sens := float(_cam_tuning.get("gamepad_sensitivity", 2.4))
		var invert_x := bool(SaveManager.setting("invert_x", false))
		var invert_y := bool(SaveManager.setting("invert_y", false))
		var dx := look.x * pad_sens * mult * dt * (1.0 if not invert_x else -1.0)
		var dy := look.y * pad_sens * mult * dt * (1.0 if not invert_y else -1.0)
		yaw -= dx
		pitch -= dy
		_clamp_pitch()
		_manual_look_timer = 0.0


func _process(dt: float) -> void:
	if target == null:
		return
	if not _initialized:
		_smoothed_target = target.global_position
		_initialized = true
	_manual_look_timer += dt

	# Auto-align yaw behind player's facing after a short delay, unless locked.
	if input_enabled and not locked and not first_person:
		if _manual_look_timer >= float(_cam_tuning.get("auto_align_delay", 1.3)):
			var speed := float(_cam_tuning.get("auto_align_speed", 1.7))
			var desired_yaw: float = target.rotation.y
			yaw = lerp_angle(yaw, desired_yaw, clampf(speed * dt, 0.0, 1.0))

	# Smoothly follow the player's position.
	var smooth := float(_cam_tuning.get("smooth", 14.0))
	var follow := 1.0 - exp(-smooth * dt)
	var target_pos := target.global_position
	if first_person:
		# First-person snaps tightly to the head to avoid nausea.
		_smoothed_target = target_pos
	else:
		_smoothed_target = _smoothed_target.lerp(target_pos, follow)

	# Peek interpolation.
	_peek_current = lerpf(_peek_current, _peek_side, clampf(12.0 * dt, 0.0, 1.0))

	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	if first_person:
		global_position = target_pos + Vector3(0.0, float(_cam_tuning.get("first_person_head_height", 1.62)), 0.0)
		arm.spring_length = 0.0
		arm.rotation.x = pitch
		rotation.y = yaw
	else:
		var lateral := _peek_current * float(_cam_tuning.get("lateral_shift", 0.8))
		global_position = _smoothed_target + Vector3(0.0, _height, 0.0) + right * lateral
		arm.spring_length = _distance
		arm.rotation.x = pitch
		rotation.y = yaw + deg_to_rad(float(_cam_tuning.get("max_yaw_deg", 16.0))) * _peek_current

	var want_fov := float(_cam_tuning.get("first_person_fov", 74.0)) if first_person else _fov
	camera.fov = lerpf(camera.fov, want_fov, clampf(10.0 * dt, 0.0, 1.0))


func toggle_lock() -> void:
	locked = not locked
	SaveManager.set_setting("camera_lock", locked)


func set_peek(side: float) -> void:
	_peek_side = clampf(side, -1.0, 1.0)


func set_first_person(enabled: bool) -> void:
	if first_person == enabled:
		return
	first_person = enabled
	if target != null and target.has_method("set_visual_hidden"):
		target.call("set_visual_hidden", enabled)
	if arm != null and arm.has_method("set_collision_mask"):
		arm.collision_mask = 0 if enabled else 1


func camera_yaw() -> float:
	return yaw


func camera_forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func camera_right_flat() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))
