class_name GameWorld
extends Node3D
## Runtime scene for one level: builds geometry, lighting/shadow visuals, player,
## hunters, pickups, switches, objectives, scoring, execution cutscenes and respawn.
## Simulation advances only in _physics_process at the fixed 60 Hz timestep.

signal scene_completed(result: Dictionary)
signal player_died
signal toast(text: String)
signal damage_taken(amount: float)
signal execution_started(tier: int, target_name: String)
signal execution_ended(tier: int, completed: bool)
signal checkpoint_reached(index: int)
signal state_changed(state: int)
signal objectives_changed(items: Array)

enum State { PLAYING, PAUSED, DEAD, COMPLETE }

const WALL_HEIGHT := 4.0
const PERIMETER_THICKNESS := 0.5

var level: Dictionary = {}
var level_id: String = "level"
var campaign_id: String = ""
var scene_index: int = 0
var par_seconds: float = 180.0
var state: int = State.PLAYING

var shadow_field: ShadowField = null
var player: PlayerUnit = null
var camera_rig: CameraRig = null

var hunters: Array = []
var pickups: Array = []
var bodies: Array = []
var switches: Array = []
var noise_events: Array = []

var objectives: Array = []
var objective_state: Dictionary = {"killed": [], "reached_zones": [], "detections": 0, "alerts": 0}
var stats: Dictionary = {"elapsed": 0.0, "tiers": [], "kills": 0, "alerts": 0, "detections": 0, "executions": 0}

var bounds_min: Vector2 = Vector2(-20.0, -20.0)
var bounds_max: Vector2 = Vector2(20.0, 20.0)
var respawn_points: Array = []
var respawn_index: int = 0
var checkpoints: Array = []
var exit_trigger: Dictionary = {}
var execution_active: bool = false

var _geometry: StaticBody3D = null
var _shadow_visuals: Dictionary = {}
var _checkpoint_nodes: Array = []
var _exit_position: Vector3 = Vector3.ZERO
var _exit_radius: float = 2.0
var _exit_material: StandardMaterial3D = null
var _exit_label: Label3D = null
var _exit_warn_cooldown: float = 0.0
var _noise_next_id: int = 1
var _drop_counter: int = 0
var _thrown_objects: Array = []
var _materials: Dictionary = {}
var _cutscene_cam: Camera3D = null
var _cutscene_mid: Vector3 = Vector3.ZERO
var _exec_target = null
var _exec_tier: int = 0
var _exec_elapsed: float = 0.0
var _exec_shake: float = 0.0
var _exec_cam_base: Vector3 = Vector3.ZERO
var _surface_rects: Array = []
var _default_surface: String = "concrete"


# --- Setup -------------------------------------------------------------------

func setup(level_data: Dictionary) -> void:
	level = level_data if level_data != null else {}
	level_id = str(level.get("id", "level"))
	campaign_id = str(level.get("campaign_id", level_id))
	scene_index = int(level.get("scene_index", 0))
	par_seconds = float(level.get("par_seconds", Tuning.num("scoring.speed_par_seconds", 180.0)))
	objectives = []
	var raw_objectives = level.get("objectives", [])
	if typeof(raw_objectives) == TYPE_ARRAY:
		for obj in raw_objectives:
			if typeof(obj) == TYPE_DICTIONARY:
				objectives.append(obj.duplicate(true))
	state = State.PLAYING
	stats = {"elapsed": 0.0, "tiers": [], "kills": 0, "alerts": 0, "detections": 0, "executions": 0}
	objective_state = {"killed": [], "reached_zones": [], "detections": 0, "alerts": 0}
	respawn_index = 0
	_noise_next_id = 1
	_drop_counter = 0

	var bounds: Dictionary = level.get("bounds", {})
	var size := LevelBlueprint.vec3(bounds.get("size", [40.0, 4.0, 30.0]), Vector3(40.0, 4.0, 30.0))
	bounds_min = Vector2(-absf(size.x) * 0.5, -absf(size.z) * 0.5)
	bounds_max = Vector2(absf(size.x) * 0.5, absf(size.z) * 0.5)
	_default_surface = str(bounds.get("floor_surface", "concrete"))

	shadow_field = ShadowField.new()
	shadow_field.configure(level.get("lighting", {}))

	_parse_surfaces()
	_read_exit_trigger()
	_build_environment()
	_build_geometry()
	_build_lighting_visuals()
	_build_switches()
	_build_pickups()
	_spawn_player()
	_build_exit_and_checkpoints()
	_spawn_hunters()
	_refresh_objectives()


func _read_exit_trigger() -> void:
	var raw_exit = level.get("exit_trigger", {})
	exit_trigger = raw_exit if typeof(raw_exit) == TYPE_DICTIONARY else {}
	_exit_position = LevelBlueprint.vec3(exit_trigger.get("position", [0.0, 0.1, 0.0]), Vector3.ZERO)
	_exit_radius = maxf(float(exit_trigger.get("radius", 2.0)), 0.4)
	_exit_position = clamp_to_bounds(_exit_position)


func _parse_surfaces() -> void:
	_surface_rects.clear()
	var raw = level.get("surfaces", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for entry in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var rect_raw = entry.get("rect", [])
		if typeof(rect_raw) != TYPE_ARRAY or rect_raw.size() < 4:
			continue
		var x1 := float(rect_raw[0])
		var z1 := float(rect_raw[1])
		var x2 := float(rect_raw[2])
		var z2 := float(rect_raw[3])
		_surface_rects.append({
			"type": str(entry.get("type", "concrete")),
			"min": Vector2(minf(x1, x2), minf(z1, z2)),
			"max": Vector2(maxf(x1, x2), maxf(z1, z2)),
		})


# --- Environment / geometry --------------------------------------------------

func _build_environment() -> void:
	var amb: Dictionary = level.get("ambient", {})
	var sky := _parse_color(str(amb.get("sky_color", "#11151b")), Color(0.06, 0.07, 0.09))
	var fog_col := _parse_color(str(amb.get("fog_color", "#151a21")), Color(0.08, 0.1, 0.13))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.58, 0.7)
	env.ambient_light_energy = float(amb.get("ambient_energy", 0.55))
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var fog_density := float(amb.get("fog_density", 0.0))
	env.fog_enabled = fog_density > 0.0
	env.fog_light_color = fog_col
	env.fog_density = fog_density
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "DimKeyLight"
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_color = Color(0.72, 0.8, 0.95)
	sun.light_energy = float(amb.get("sun_energy", 0.35))
	sun.shadow_enabled = false
	add_child(sun)

	# Two cheap static omni lights (no shadows) for depth in the Compatibility renderer.
	var fixtures := [
		[Vector3(0.0, 3.2, 0.0), Color(1.0, 0.82, 0.62), 0.75, 13.0],
		[_exit_position, Color(0.55, 0.86, 0.72), 0.6, 10.0],
	]
	for f in fixtures:
		var lamp := OmniLight3D.new()
		lamp.position = f[0] + Vector3(0.0, 0.2, 0.0)
		lamp.light_color = f[1]
		lamp.light_energy = f[2]
		lamp.omni_range = f[3]
		lamp.shadow_enabled = false
		add_child(lamp)


func _build_geometry() -> void:
	_geometry = StaticBody3D.new()
	_geometry.name = "Geometry"
	_geometry.collision_layer = 1
	_geometry.collision_mask = 0
	add_child(_geometry)

	var size := Vector3(bounds_max.x - bounds_min.x, 4.0, bounds_max.y - bounds_min.y)
	var floor_mat := _mat("env/floor", Color(0.56, 0.58, 0.62, 1.0))
	floor_mat.albedo_texture = AssetProvider.load_texture("env/floor")
	_configure_triplanar(floor_mat, 0.5)
	_add_box(Vector3(size.x, 0.4, size.z), Vector3(0.0, -0.2, 0.0), 0.0, floor_mat, "Floor")

	var wall_mat := _mat("env/wall", Color(0.6, 0.61, 0.65, 1.0))
	wall_mat.albedo_texture = AssetProvider.load_texture("env/wall")
	_configure_triplanar(wall_mat, 0.42)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var h := WALL_HEIGHT
	var t := PERIMETER_THICKNESS
	# Perimeter walls (outer face sits just outside the bounds).
	_add_box(Vector3(size.x + t * 2.0, h, t), Vector3(0.0, h * 0.5, -hz - t * 0.5), 0.0, wall_mat, "WallNorth")
	_add_box(Vector3(size.x + t * 2.0, h, t), Vector3(0.0, h * 0.5, hz + t * 0.5), 0.0, wall_mat, "WallSouth")
	_add_box(Vector3(t, h, size.z), Vector3(-hx - t * 0.5, h * 0.5, 0.0), 0.0, wall_mat, "WallWest")
	_add_box(Vector3(t, h, size.z), Vector3(hx + t * 0.5, h * 0.5, 0.0), 0.0, wall_mat, "WallEast")

	# Interior walls from schema.
	var geometry: Dictionary = level.get("geometry", {})
	for raw_wall in geometry.get("walls", []):
		if typeof(raw_wall) != TYPE_DICTIONARY:
			continue
		var start := _vec2(raw_wall.get("start", [0.0, 0.0]))
		var end := _vec2(raw_wall.get("end", [0.0, 0.0]))
		var delta := end - start
		var length := delta.length()
		if length < 0.05:
			continue
		var wall_h := maxf(float(raw_wall.get("height", 3.0)), 0.5)
		var thick := maxf(float(raw_wall.get("thickness", 0.35)), 0.1)
		var center := Vector3((start.x + end.x) * 0.5, wall_h * 0.5, (start.y + end.y) * 0.5)
		var yaw := atan2(delta.x, delta.y)
		_add_box(Vector3(thick, wall_h, length), center, yaw, wall_mat, "WallSegment")

	# Props: visual through AssetProvider, box collision on layer 1.
	for raw_prop in geometry.get("props", []):
		if typeof(raw_prop) != TYPE_DICTIONARY:
			continue
		var p_type := str(raw_prop.get("type", "crate"))
		var p_pos := LevelBlueprint.vec3(raw_prop.get("position", [0.0, 0.5, 0.0]), Vector3(0.0, 0.5, 0.0))
		var p_size := LevelBlueprint.vec3(raw_prop.get("size", [1.0, 1.0, 1.0]), Vector3(1.0, 1.0, 1.0))
		p_size = Vector3(maxf(p_size.x, 0.1), maxf(p_size.y, 0.1), maxf(p_size.z, 0.1))
		var visual := AssetProvider.instantiate_model("prop/%s" % p_type)
		if visual != null:
			visual.name = "Prop_%s" % p_type
			visual.position = p_pos
			visual.scale = p_size
			add_child(visual)
		else:
			var pmat := _mat("prop/%s" % p_type, Color(0.42, 0.32, 0.2, 1.0))
			_add_box(p_size, p_pos, 0.0, pmat, "Prop_%s" % p_type)
			continue
		var shape := BoxShape3D.new()
		shape.size = p_size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = p_pos
		_geometry.add_child(cs)


func _build_lighting_visuals() -> void:
	if shadow_field == null:
		return

	# Surface markings (subtle floor color strips).
	var surface_colors := {
		"gravel": Color(0.5, 0.48, 0.42, 0.14),
		"carpet": Color(0.5, 0.12, 0.14, 0.16),
		"wood": Color(0.48, 0.33, 0.17, 0.14),
		"metal": Color(0.2, 0.36, 0.5, 0.14),
		"concrete": Color(0.4, 0.42, 0.45, 0.05),
	}
	for entry in _surface_rects:
		var rmin: Vector2 = entry["min"]
		var rmax: Vector2 = entry["max"]
		var quad := PackedVector2Array([
			Vector2(rmin.x, rmin.y), Vector2(rmax.x, rmin.y),
			Vector2(rmax.x, rmax.y), Vector2(rmin.x, rmax.y),
		])
		var col: Color = surface_colors.get(str(entry["type"]), Color(0.4, 0.42, 0.45, 0.08))
		_add_polygon(quad, 0.012, col, "Surface_%s" % str(entry["type"]))

	# Light zones (pale warm floor wash).
	for zone in shadow_field.light_zones:
		var pts: PackedVector2Array = zone["points"]
		_add_polygon(pts, 0.02, Color(1.0, 0.88, 0.6, 0.07), "LightZone_%s" % str(zone["id"]))

	# Shadow zones (dark translucent floor overlay). One visual per zone id.
	for poly in shadow_field.polygons:
		var zone_id := str(poly["id"])
		var pts2: PackedVector2Array = poly["points"]
		var node := _add_polygon(pts2, 0.032, Color(0.0, 0.015, 0.05, 0.56), "Shadow_%s" % zone_id)
		if node != null:
			node.visible = bool(poly["enabled"])
			_shadow_visuals[zone_id] = node


func _add_polygon(points: PackedVector2Array, y: float, color: Color, node_name: String) -> MeshInstance3D:
	if points.size() < 3:
		return null
	var indices := Geometry2D.triangulate_polygon(points)
	if indices.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in indices:
		var p := points[idx]
		st.add_vertex(Vector3(p.x, y, p.y))
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return null
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	mesh_inst.mesh = mesh
	var mat_key := "poly_%s" % color.to_html(true)
	if not _materials.has(mat_key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = color
		_materials[mat_key] = mat
	mesh_inst.material_override = _materials[mat_key]
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)
	return mesh_inst


func _build_switches() -> void:
	var raw = level.get("light_switches", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for data in raw:
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var node := LightSwitchNode.new()
		add_child(node)
		node.setup(self, data)
		switches.append(node)


func _build_pickups() -> void:
	var raw = level.get("pickups", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for data in raw:
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var weapon_id := str(data.get("weapon", ""))
		if weapon_id == "" or Tuning.weapon_definition(weapon_id).is_empty():
			push_warning("GameWorld: skipping pickup with unknown weapon '%s'." % weapon_id)
			continue
		_spawn_pickup(data)


func _spawn_pickup(data: Dictionary) -> WeaponPickup:
	var node := WeaponPickup.new()
	add_child(node)
	node.setup(self, data)
	pickups.append(node)
	return node


func _spawn_player() -> void:
	var spawn: Dictionary = level.get("player_spawn", {})
	var pos := LevelBlueprint.vec3(spawn.get("position", [0.0, 0.2, 0.0]), Vector3(0.0, 0.2, 0.0))
	var yaw := float(spawn.get("yaw", 0.0))
	pos = clamp_to_bounds(pos)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player = PlayerUnit.new()
	player.name = "Player"
	add_child(player)
	player.setup(self, pos, yaw)
	player.assign_camera(camera_rig)

	respawn_points = [{"position": pos, "yaw": yaw}]


func _build_exit_and_checkpoints() -> void:
	_exit_material = StandardMaterial3D.new()
	_exit_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exit_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_exit_material.albedo_color = Color(0.95, 0.65, 0.2, 0.45)
	var pad := MeshInstance3D.new()
	pad.name = "ExitPad"
	var cyl := CylinderMesh.new()
	cyl.top_radius = _exit_radius
	cyl.bottom_radius = _exit_radius
	cyl.height = 0.04
	cyl.radial_segments = 28
	pad.mesh = cyl
	pad.material_override = _exit_material
	pad.position = Vector3(_exit_position.x, 0.05, _exit_position.z)
	add_child(pad)

	_exit_label = Label3D.new()
	_exit_label.text = "EXIT"
	_exit_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_exit_label.font_size = 64
	_exit_label.pixel_size = 0.006
	_exit_label.outline_size = 10
	_exit_label.modulate = Color(0.96, 0.74, 0.36)
	_exit_label.position = Vector3(_exit_position.x, 1.6, _exit_position.z)
	add_child(_exit_label)

	# Checkpoints.
	checkpoints.clear()
	_checkpoint_nodes.clear()
	var raw_cp = level.get("checkpoints", [])
	if typeof(raw_cp) == TYPE_ARRAY:
		for i in raw_cp.size():
			var cp = raw_cp[i]
			if typeof(cp) != TYPE_DICTIONARY:
				continue
			var cpos := clamp_to_bounds(LevelBlueprint.vec3(cp.get("position", [0.0, 0.1, 0.0]), Vector3.ZERO))
			var cyaw := float(cp.get("yaw", 0.0))
			var node := _make_checkpoint_marker(cpos, i)
			checkpoints.append({"position": cpos, "yaw": cyaw, "reached": false, "node": node})
			respawn_points.append({"position": cpos, "yaw": cyaw})
			_checkpoint_nodes.append(node)


func _make_checkpoint_marker(pos: Vector3, index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Checkpoint_%d" % index
	root.position = Vector3(pos.x, 0.0, pos.z)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.03
	cyl.radial_segments = 20
	disc.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.3, 0.75, 0.9, 0.32)
	disc.material_override = mat
	disc.position = Vector3(0.0, 0.04, 0.0)
	root.add_child(disc)
	var label := Label3D.new()
	label.text = "CHECKPOINT"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.005
	label.outline_size = 8
	label.modulate = Color(0.62, 0.88, 0.98)
	label.position = Vector3(0.0, 1.25, 0.0)
	root.add_child(label)
	add_child(root)
	return root


func _spawn_hunters() -> void:
	var raw = level.get("enemies", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for data in raw:
		if typeof(data) != TYPE_DICTIONARY:
			continue
		_spawn_hunter(data)


func _spawn_hunter(data: Dictionary) -> HunterUnit:
	var hunter := HunterUnit.new()
	hunter.name = "Hunter_%s" % str(data.get("id", "hunter"))
	add_child(hunter)
	hunter.setup(self, data, scene_index)
	hunters.append(hunter)
	return hunter


# --- Simulation --------------------------------------------------------------

func is_playing() -> bool:
	return state == State.PLAYING


func set_paused(paused: bool) -> void:
	if paused and state == State.PLAYING:
		state = State.PAUSED
		state_changed.emit(state)
	elif not paused and state == State.PAUSED:
		state = State.PLAYING
		state_changed.emit(state)


func _physics_process(dt: float) -> void:
	if state != State.PLAYING:
		return
	stats["elapsed"] = float(stats["elapsed"]) + dt
	_exit_warn_cooldown = maxf(0.0, _exit_warn_cooldown - dt)

	# Age and prune noise events (bounded; hunters keep their own last-id cursor).
	var memory := maxf(float(Tuning.value("hearing.sound_memory_time", 2.0)), 0.2)
	var i := 0
	while i < noise_events.size():
		var ev: Dictionary = noise_events[i]
		ev["age"] = float(ev.get("age", 0.0)) + dt
		if float(ev["age"]) > memory:
			noise_events.remove_at(i)
		else:
			i += 1

	_tick_pickup_timers(dt)
	_tick_player_triggers()
	if execution_active:
		_tick_cutscene(dt)


func _tick_pickup_timers(dt: float) -> void:
	for p in pickups:
		if p != null and is_instance_valid(p) and p.disabled_timer > 0.0:
			p.disabled_timer = maxf(0.0, p.disabled_timer - dt)
	var j := 0
	while j < _thrown_objects.size():
		var obj = _thrown_objects[j]
		if obj == null or not is_instance_valid(obj):
			_thrown_objects.remove_at(j)
		else:
			j += 1


func _tick_player_triggers() -> void:
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return
	var ppos := player.global_position

	# Checkpoints (any unreached checkpoint within radius).
	for idx in checkpoints.size():
		var cp: Dictionary = checkpoints[idx]
		if bool(cp.get("reached", false)):
			continue
		var cpos: Vector3 = cp["position"]
		var dx := ppos.x - cpos.x
		var dz := ppos.z - cpos.z
		var cradius := float(Tuning.value("player.checkpoint_radius", 1.6))
		if dx * dx + dz * dz <= cradius * cradius:
			cp["reached"] = true
			respawn_index = maxi(respawn_index, idx + 1)
			var marker = cp.get("node")
			if marker != null and is_instance_valid(marker):
				marker.visible = false
			AudioDirector.play_2d("audio/checkpoint", -8.0, 1.0)
			toast.emit("Checkpoint reached")
			checkpoint_reached.emit(idx)

	# Exit trigger.
	var ex := ppos.x - _exit_position.x
	var ez := ppos.z - _exit_position.z
	if ex * ex + ez * ez <= _exit_radius * _exit_radius:
		if ObjectiveRules.can_enter_exit(objectives, objective_state):
			var reached: Array = objective_state["reached_zones"]
			if not reached.has("exit"):
				reached.append("exit")
			_refresh_objectives()
			complete_scene()
		elif _exit_warn_cooldown <= 0.0:
			_exit_warn_cooldown = 3.0
			toast.emit("The exit is sealed — finish your objectives first.")


func complete_scene() -> void:
	if state == State.COMPLETE:
		return
	state = State.COMPLETE
	if execution_active:
		_end_cutscene()
	var result := _build_result()
	scene_completed.emit(result)
	state_changed.emit(state)


func _build_result() -> Dictionary:
	var scoring := Tuning.section("scoring")
	var execution := Tuning.section("execution")
	var input_stats := {
		"elapsed": float(stats["elapsed"]),
		"par_seconds": par_seconds,
		"tiers": stats["tiers"],
		"kills": int(stats["kills"]),
		"detections": int(stats["detections"]),
		"alerts": int(stats["alerts"]),
	}
	var ledger := ScoreLedger.compute(input_stats, scoring, execution)
	var result: Dictionary = ledger.duplicate(true)
	result["level_id"] = level_id
	result["level_name"] = str(level.get("name", level_id))
	result["campaign_id"] = campaign_id
	result["scene_index"] = scene_index
	result["par_seconds"] = par_seconds
	result["objectives"] = ObjectiveRules.evaluate(objectives, objective_state)
	result["kills"] = int(stats["kills"])
	result["executions"] = int(stats["executions"])
	result["tiers"] = (stats["tiers"] as Array).duplicate()
	return result


# --- Objectives / statistics -------------------------------------------------

func _refresh_objectives() -> void:
	objectives_changed.emit(ObjectiveRules.evaluate(objectives, objective_state))


func get_objectives_view() -> Array:
	return ObjectiveRules.evaluate(objectives, objective_state)


func report_detection(hunter) -> void:
	stats["detections"] = int(stats["detections"]) + 1
	objective_state["detections"] = int(stats["detections"])
	var hname := str(hunter.display_name) if hunter != null and is_instance_valid(hunter) else "A hunter"
	if int(stats["detections"]) == 1:
		toast.emit("Spotted by %s!" % hname)
	_refresh_objectives()


func report_alert(hunter) -> void:
	stats["alerts"] = int(stats["alerts"]) + 1
	objective_state["alerts"] = int(stats["alerts"])
	_refresh_objectives()


func _refresh_exit_visual() -> void:
	if _exit_material == null:
		return
	var unlocked := ObjectiveRules.can_enter_exit(objectives, objective_state)
	if unlocked:
		_exit_material.albedo_color = Color(0.28, 0.92, 0.5, 0.5)
		if _exit_label != null:
			_exit_label.modulate = Color(0.5, 0.98, 0.66)
	else:
		_exit_material.albedo_color = Color(0.95, 0.62, 0.2, 0.35)
		if _exit_label != null:
			_exit_label.modulate = Color(0.94, 0.7, 0.36)


func _process(_dt: float) -> void:
	# Cosmetic exit pad pulse / label tint (does not touch simulation state).
	_refresh_exit_visual()
	if _exit_label != null:
		_exit_label.position.y = 1.6 + 0.07 * sin(float(Time.get_ticks_msec()) * 0.003)


# --- World queries (used by player, hunters, HUD) ----------------------------

func clamp_to_bounds(point: Vector3, margin: float = 0.55) -> Vector3:
	return Vector3(
		clampf(point.x, bounds_min.x + margin, bounds_max.x - margin),
		point.y,
		clampf(point.z, bounds_min.y + margin, bounds_max.y - margin)
	)


func surface_at(pos: Vector3) -> String:
	for entry in _surface_rects:
		var rmin: Vector2 = entry["min"]
		var rmax: Vector2 = entry["max"]
		if pos.x >= rmin.x and pos.x <= rmax.x and pos.z >= rmin.y and pos.z <= rmax.y:
			return str(entry["type"])
	return _default_surface


func light_level_at(pos: Vector3) -> float:
	if shadow_field == null:
		return 0.68
	return shadow_field.light_level_at(Vector2(pos.x, pos.z))


func player_visibility_state() -> String:
	if player == null or shadow_field == null:
		return "exposed"
	var st := Tuning.section("shadow")
	var radius := float(st.get("sample_radius", 0.3))
	var count := int(st.get("sample_count", 5))
	if shadow_field.is_footprint_shadowed(player.global_position, radius, count):
		return "hidden"
	if shadow_field.is_shadow_at(Vector2(player.global_position.x, player.global_position.z)):
		return "partial"
	return "exposed"


func is_player_hidden() -> bool:
	return player_visibility_state() == "hidden"


func player_light_level() -> float:
	if player == null:
		return 0.0
	return light_level_at(player.global_position)


func interact_key_hint() -> String:
	return _key_hint("interact")


func execute_key_hint() -> String:
	return _key_hint("execute")


func _key_hint(action: String) -> String:
	var text: String = SaveManager.binding_text(action)
	var slash := text.find(" / ")
	if slash >= 0:
		text = text.substr(0, slash)
	return text


func pickup_display_name(pickup) -> String:
	if pickup == null or not is_instance_valid(pickup):
		return "Item"
	return str(pickup.display_name)


func _flat_dist_sq(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz


func nearest_pickup(pos: Vector3, radius: float):
	var best = null
	var best_d := radius * radius
	for p in pickups:
		if p == null or not is_instance_valid(p):
			continue
		if p.disabled_timer > 0.0:
			continue
		if absf(p.global_position.y - pos.y) > 1.8:
			continue
		var d := _flat_dist_sq(pos, p.global_position)
		# Allow reaching up toward pickups displayed around waist height.
		if d < best_d:
			best_d = d
			best = p
	return best


func nearest_switch(pos: Vector3, radius: float):
	var best = null
	var best_d := radius * radius
	for sw in switches:
		if sw == null or not is_instance_valid(sw):
			continue
		if absf(sw.global_position.y - (pos.y + 1.0)) > 2.2:
			continue
		var d := _flat_dist_sq(pos, sw.global_position)
		if d < best_d:
			best_d = d
			best = sw
	return best


func nearest_body(pos: Vector3, radius: float):
	var best = null
	var best_d := radius * radius
	for body in bodies:
		if body == null or not is_instance_valid(body):
			continue
		if bool(body.get("being_dragged")):
			continue
		var d := _flat_dist_sq(pos, body.global_position)
		if d < best_d:
			best_d = d
			best = body
	return best


# --- Player interactions -----------------------------------------------------

func emit_noise(position: Vector3, radius: float, kind: String, source) -> void:
	if radius <= 0.0:
		return
	noise_events.append({
		"id": _noise_next_id,
		"position": position,
		"radius": radius,
		"kind": kind,
		"source": source,
		"age": 0.0,
	})
	_noise_next_id += 1
	# Keep the queue bounded; ids stay monotonic so hunters never reprocess old events.
	if noise_events.size() > 48:
		noise_events.remove_at(0)


func take_pickup(pickup, player_node) -> void:
	if pickup == null or not is_instance_valid(pickup) or player_node == null:
		return
	if not pickups.has(pickup):
		return
	var new_weapon: String = pickup.weapon_id
	var new_uses: int = pickup.uses
	pickups.erase(pickup)
	pickup.queue_free()
	var old_id: String = player_node.weapon_id
	var old_uses: int = player_node.weapon_uses
	player_node.equip_weapon(new_weapon, new_uses)
	if old_id != "":
		_spawn_dropped_weapon(old_id, old_uses, player_node)
	var def := Tuning.weapon_definition(new_weapon)
	toast.emit("Picked up %s" % str(def.get("display_name", new_weapon)))


func _spawn_dropped_weapon(weapon_id: String, uses: int, player_node) -> void:
	_drop_counter += 1
	var behind: Vector3 = player_node.global_position - player_node.facing_dir() * 0.85
	behind = clamp_to_bounds(behind)
	behind.y = 0.75
	var data := {
		"id": "dropped_%d" % _drop_counter,
		"weapon": weapon_id,
		"uses": maxi(uses, 1),
		"position": [behind.x, behind.y, behind.z],
	}
	var node := _spawn_pickup(data)
	node.disabled_timer = 1.2


func spawn_thrown_object(origin: Vector3, target: Vector3, weapon_id: String, noise_radius: float) -> void:
	var obj := ThrownObject.new()
	add_child(obj)
	obj.setup(self, origin, target, weapon_id, noise_radius)
	_thrown_objects.append(obj)


func flip_light_switch(switch_node, actor = null) -> void:
	if switch_node == null or not is_instance_valid(switch_node) or shadow_field == null:
		return
	var zone_id: String = str(switch_node.zone_id)
	if zone_id == "":
		zone_id = shadow_field.zone_for_switch(str(switch_node.switch_id))
	if zone_id == "":
		return
	var was_enabled := shadow_field.is_zone_enabled(zone_id)
	var now_enabled := not was_enabled
	shadow_field.set_zone_enabled(zone_id, now_enabled)
	if _shadow_visuals.has(zone_id):
		var vis = _shadow_visuals[zone_id]
		if vis != null and is_instance_valid(vis):
			vis.visible = now_enabled
	switch_node.refresh()
	emit_noise(switch_node.global_position, 3.4, "light_switch", actor)
	AudioDirector.play_3d("audio/light_switch", switch_node.global_position, -3.0, 1.0, 18.0)
	if actor == player:
		if now_enabled:
			toast.emit("Lights off — shadow zone active")
		else:
			toast.emit("Lights on — shadow zone exposed")


func shadow_zone_enabled_for_switch(switch_node) -> bool:
	if switch_node == null or not is_instance_valid(switch_node) or shadow_field == null:
		return false
	var zone_id: String = str(switch_node.zone_id)
	if zone_id == "":
		zone_id = shadow_field.zone_for_switch(str(switch_node.switch_id))
	return zone_id != "" and shadow_field.is_zone_enabled(zone_id)


func find_search_switch(around: Vector3, max_distance: float):
	var best = null
	var best_d := max_distance * max_distance
	for sw in switches:
		if sw == null or not is_instance_valid(sw):
			continue
		if not shadow_zone_enabled_for_switch(sw):
			continue
		var d := _flat_dist_sq(around, sw.global_position)
		if d < best_d:
			best_d = d
			best = sw
	return best


# --- Hunters: shout, deaths, bodies -----------------------------------------

func propagate_shout(shouter, pos: Vector3) -> void:
	var hearing := Tuning.section("hearing")
	for hunter in hunters:
		if hunter == null or not is_instance_valid(hunter) or hunter == shouter or not hunter.is_alive():
			continue
		var dist: float = hunter.global_position.distance_to(pos)
		if SoundRules.shout_reaches(dist, hearing):
			hunter.alert.on_shout(pos)


func on_hunter_killed(hunter, cause: String, _attacker, tier: int) -> void:
	if hunter == null or not is_instance_valid(hunter):
		return
	stats["kills"] = int(stats["kills"]) + 1
	var killed: Array = objective_state["killed"]
	if not killed.has(hunter.id):
		killed.append(hunter.id)
	_spawn_body(hunter, cause, tier)
	toast.emit("%s eliminated" % str(hunter.display_name))
	if execution_active and _exec_target == hunter:
		# The cutscene is ending; keep the target reference until end_execution.
		pass
	_refresh_objectives()


func _spawn_body(hunter, cause: String, tier: int) -> void:
	var body := BodyUnit.new()
	add_child(body)
	var pos: Vector3 = hunter.global_position + Vector3(0.18, 0.0, 0.16)
	pos = clamp_to_bounds(pos)
	body.setup(self, str(hunter.id), str(hunter.display_name), cause, tier, pos, hunter.rotation.y)
	bodies.append(body)


func on_player_hit(amount: float, _source) -> void:
	damage_taken.emit(amount)
	if player != null and is_instance_valid(player) and player.is_executing():
		if Tuning.flag("player.execution.interrupt_damage", true):
			player._abort_execution()


func on_player_died() -> void:
	if execution_active:
		_end_cutscene()
		execution_active = false
		_exec_target = null
	state = State.DEAD
	player_died.emit()
	state_changed.emit(state)


# --- Executions / cutscene camera -------------------------------------------

func begin_execution(_player_node, target, tier: int, _duration: float) -> void:
	execution_active = true
	_exec_target = target
	_exec_tier = tier
	_exec_elapsed = 0.0
	_exec_shake = float(Tuning.value("execution.cutscene.grain_boost", 0.45))
	if target != null and is_instance_valid(target):
		target.begin_execution(tier)
	_start_cutscene_camera(target)
	var mid := _cutscene_mid
	AudioDirector.play_3d("audio/execution/tier_%d" % tier, mid, 0.0, 1.0, 34.0)
	execution_started.emit(tier, str(target.get("display_name")) if target != null and is_instance_valid(target) else "Hunter")


func _start_cutscene_camera(target) -> void:
	_cutscene_cam = Camera3D.new()
	_cutscene_cam.name = "CutsceneCamera"
	add_child(_cutscene_cam)
	var pp: Vector3 = player.global_position if player != null else Vector3.ZERO
	var tp: Vector3 = target.global_position if target != null and is_instance_valid(target) else pp
	_cutscene_mid = (pp + tp) * 0.5 + Vector3(0.0, 1.05, 0.0)
	var d: Vector3 = tp - pp
	d.y = 0.0
	if d.length() < 0.05:
		d = Vector3(0.0, 0.0, -1.0)
	d = d.normalized()
	var side := Vector3(-d.z, 0.0, d.x)
	var c: Dictionary = Tuning.section("execution.cutscene")
	var dist := float(c.get("distance", 3.4))
	var height := float(c.get("height", 1.25))
	var side_offset := float(c.get("side_offset", 1.7))
	var desired := _cutscene_mid + side * side_offset - d * (dist * 0.45) + Vector3(0.0, height, 0.0)
	# Pull the camera in if a wall is in the way.
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(_cutscene_mid, desired, 1)
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				desired = _cutscene_mid.lerp(hit["position"], 0.86)
	_exec_cam_base = desired
	_cutscene_cam.global_position = desired
	_cutscene_cam.look_at(_cutscene_mid, Vector3.UP)
	_cutscene_cam.fov = float(c.get("fov", 52.0))
	_cutscene_cam.current = true


func _tick_cutscene(_dt: float) -> void:
	_exec_elapsed += _dt
	if _cutscene_cam == null or not is_instance_valid(_cutscene_cam):
		return
	if _exec_target != null and is_instance_valid(_exec_target) and player != null and is_instance_valid(player):
		var tp: Vector3 = _exec_target.global_position
		var pp: Vector3 = player.global_position
		var mid := (pp + tp) * 0.5 + Vector3(0.0, 0.95, 0.0)
		_cutscene_cam.look_at(mid, Vector3.UP)
	# Handheld camcorder shake (cosmetic).
	var t := _exec_elapsed
	var amp := 0.012 * (1.0 + _exec_shake * 2.0)
	_cutscene_cam.global_position = _exec_cam_base + Vector3(sin(t * 37.0) * amp, sin(t * 43.0) * amp * 0.8, cos(t * 31.0) * amp)


func end_execution(_player_node, target, tier: int, completed: bool) -> void:
	execution_active = false
	_exec_target = null
	_end_cutscene()
	if completed:
		var tiers: Array = stats["tiers"]
		tiers.append(tier)
		stats["tiers"] = tiers
		stats["executions"] = int(stats["executions"]) + 1
		var exec_tuning := Tuning.section("execution")
		toast.emit("%s execution" % StrikeTimer.tier_display_name(tier, exec_tuning))
		_refresh_objectives()
	elif target != null and is_instance_valid(target) and target.is_alive():
		var ppos: Vector3 = player.global_position if player != null and is_instance_valid(player) else _cutscene_mid
		target.cancel_execution(ppos)
	execution_ended.emit(tier, completed)


func _end_cutscene() -> void:
	if _cutscene_cam != null and is_instance_valid(_cutscene_cam):
		_cutscene_cam.queue_free()
	_cutscene_cam = null
	if camera_rig != null and camera_rig.camera != null and is_instance_valid(camera_rig.camera):
		camera_rig.camera.current = true
	if camera_rig != null and player != null and is_instance_valid(player):
		camera_rig.input_enabled = player.input_enabled


# --- Death / respawn ---------------------------------------------------------

func respawn_at_checkpoint() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var idx := clampi(respawn_index, 0, maxi(respawn_points.size() - 1, 0))
	if respawn_points.is_empty():
		return false
	var rp: Dictionary = respawn_points[idx]
	var pos: Vector3 = rp.get("position", Vector3.ZERO)
	var yaw: float = float(rp.get("yaw", 0.0))

	_end_cutscene()
	execution_active = false
	_exec_target = null
	noise_events.clear()
	for obj in _thrown_objects:
		if obj != null and is_instance_valid(obj):
			obj.queue_free()
	_thrown_objects.clear()
	for hunter in hunters:
		if hunter == null or not is_instance_valid(hunter) or not hunter.is_alive():
			continue
		hunter.reset_attempt()
	for p in pickups:
		if p != null and is_instance_valid(p):
			p.disabled_timer = maxf(p.disabled_timer, 0.4)

	player.revive_at(pos, yaw)
	_exit_warn_cooldown = 0.0
	state = State.PLAYING
	state_changed.emit(state)
	return true


# --- Helpers -----------------------------------------------------------------

func _mat(key: String, color: Color) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.92
	mat.metallic = 0.04
	_materials[key] = mat
	return mat


func _configure_triplanar(mat: StandardMaterial3D, scale_value: float) -> void:
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(scale_value, scale_value, scale_value)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _add_box(size: Vector3, pos: Vector3, yaw: float, material: Material, node_name: String) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = material
	mesh_inst.position = pos
	mesh_inst.rotation.y = yaw
	add_child(mesh_inst)

	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	col.rotation.y = yaw
	_geometry.add_child(col)
	return mesh_inst


func _vec2(raw) -> Vector2:
	if typeof(raw) == TYPE_VECTOR2:
		return raw
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO


func _parse_color(hex: String, fallback: Color) -> Color:
	if hex == "":
		return fallback
	return Color.from_string(hex, fallback)
