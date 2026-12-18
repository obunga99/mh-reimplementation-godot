class_name LevelGenerator
extends RefCounted
## Deterministic placeholder level builder for campaign scenes without a handcrafted JSON file.
## All values come from the campaign entry and config/tuning.json (campaign section).


static func build(entry: Dictionary, tuning: Dictionary = {}) -> Dictionary:
	var gen: Dictionary = entry.get("generator", {})
	var campaign_tuning: Dictionary = tuning.get("campaign", {})
	var seed_value := int(gen.get("seed", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var scene_index := int(entry.get("scene_index", 0))
	var size_x := float(gen.get("size", campaign_tuning.get("generated_arena_base_size", 38.0)))
	var size_z := size_x * 0.82
	var half_x := size_x * 0.5
	var half_z := size_z * 0.5
	var enemy_count := clampi(int(gen.get("enemies", 4)), 2, 8)
	var par_seconds := float(gen.get("par_seconds", 160.0))

	var walls: Array = []
	var wall_segments: Array = []
	# Interior cover walls on a coarse grid, leaving a ring around the perimeter open.
	var grid_x := [-half_x * 0.42, 0.0, half_x * 0.42]
	var grid_z := [-half_z * 0.4, 0.0, half_z * 0.4]
	for gx in grid_x:
		if rng.randf() < 0.72:
			var z0 := -half_z + 4.0 + rng.randf() * (half_z * 0.5)
			var length := 4.0 + rng.randf() * 5.0
			var seg := {"start": [gx, z0], "end": [gx, minf(z0 + length, half_z - 4.0)], "height": 3.0, "thickness": 0.4}
			if absf(seg["end"][1] - seg["start"][1]) > 1.5:
				walls.append(seg)
				wall_segments.append(seg)
	for gz in grid_z:
		if rng.randf() < 0.72:
			var x0 := -half_x + 4.0 + rng.randf() * (half_x * 0.5)
			var length2 := 4.0 + rng.randf() * 5.0
			var seg2 := {"start": [x0, gz], "end": [minf(x0 + length2, half_x - 4.0), gz], "height": 3.0, "thickness": 0.4}
			if absf(seg2["end"][0] - seg2["start"][0]) > 1.5:
				walls.append(seg2)
				wall_segments.append(seg2)

	var spawn := Vector3(-half_x + 3.2, 0.2, half_z - 3.2)
	var exit_pos := Vector3(half_x - 3.2, 0.1, -half_z + 3.2)

	# Props (crates/barrels) away from spawn, exit and walls.
	var props: Array = []
	for i in 7:
		for attempt in 12:
			var p := Vector3(rng.randf_range(-half_x + 3.0, half_x - 3.0), 0.6, rng.randf_range(-half_z + 3.0, half_z - 3.0))
			if _is_clear(Vector2(p.x, p.z), wall_segments, 1.6) and p.distance_to(spawn) > 3.0 and p.distance_to(exit_pos) > 3.0:
				var kind := "crate" if rng.randf() < 0.7 else "barrel"
				var s := 1.2 + rng.randf() * 0.5
				props.append({"type": kind, "position": [p.x, 0.6, p.z], "size": [s, 1.2, s]})
				break

	# Shadow zones: corner spawn shadow, two random nooks, and one switchable zone.
	var shadow_polys: Array = []
	shadow_polys.append({
		"id": "spawn_shadow",
		"points": [[-half_x + 0.2, half_z - 7.0], [-half_x + 8.5, half_z - 7.0], [-half_x + 8.5, half_z - 0.2], [-half_x + 0.2, half_z - 0.2]],
		"enabled": true,
	})
	var shadow_centers: Array = []
	for i in 2:
		for attempt in 20:
			var c := Vector2(rng.randf_range(-half_x + 5.0, half_x - 5.0), rng.randf_range(-half_z + 5.0, half_z - 5.0))
			if _is_clear(c, wall_segments, 2.4) and c.distance_to(Vector2(exit_pos.x, exit_pos.z)) > 4.0:
				var hw := 2.6
				var hh := 2.2
				var sp := {
					"id": "nook_%d" % i,
					"points": [[c.x - hw, c.y - hh], [c.x + hw, c.y - hh], [c.x + hw, c.y + hh], [c.x - hw, c.y + hh]],
					"enabled": true,
				}
				if i == 1:
					sp["switch_id"] = "switch_%d" % scene_index
				shadow_polys.append(sp)
				shadow_centers.append(c)
				break
	var switch_pos := Vector3.ZERO
	var light_switches: Array = []
	if shadow_centers.size() >= 2:
		var swc: Vector2 = shadow_centers[1] + Vector2(2.8, 2.2)
		switch_pos = Vector3(swc.x, 1.1, swc.y)
		light_switches.append({"id": "switch_%d" % scene_index, "position": [switch_pos.x, switch_pos.y, switch_pos.z], "zone": "nook_1"})
	shadow_polys.append({
		"id": "gate_shadow",
		"points": [[half_x - 8.0, -half_z + 0.3], [half_x - 0.3, -half_z + 0.3], [half_x - 0.3, -half_z + 6.5], [half_x - 8.0, -half_z + 6.5]],
		"enabled": true,
	})

	var light_zones: Array = []
	light_zones.append({
		"id": "dim_center",
		"points": [[-6.0, -5.0], [6.0, -5.0], [6.0, 5.0], [-6.0, 5.0]],
		"level": 0.35,
	})

	var surfaces: Array = [
		{"type": "gravel", "rect": [-half_x, half_z - 8.0, -half_x + 9.0, half_z]},
		{"type": "wood", "rect": [-half_x * 0.28, -half_z * 0.28, half_x * 0.28, half_z * 0.28]},
		{"type": "metal", "rect": [half_x * 0.35, -half_z, half_x, -half_z * 0.3]},
		{"type": "carpet", "rect": [half_x * 0.3, half_z * 0.3, half_x, half_z]},
	]

	# Enemies with clear patrol loops.
	var enemies: Array = []
	var enemy_names := ["Scout", "Bruiser", "Runner", "Watchman", "Butcher", "Lurker", "Stalker", "Sentry"]
	for i in enemy_count:
		var center := Vector2.ZERO
		var radius := 2.2 + rng.randf() * 1.6
		var found := false
		for attempt in 30:
			var c2 := Vector2(rng.randf_range(-half_x + 5.0, half_x - 5.0), rng.randf_range(-half_z + 5.0, half_z - 5.0))
			if c2.distance_to(Vector2(spawn.x, spawn.z)) < 7.0 or c2.distance_to(Vector2(exit_pos.x, exit_pos.z)) < 4.0:
				continue
			if not _is_clear(c2, wall_segments, radius + 0.8):
				continue
			var ok := true
			for k in 4:
				var ang := TAU * float(k) / 4.0
				var wp := c2 + Vector2(cos(ang), sin(ang)) * radius
				if absf(wp.x) > half_x - 2.0 or absf(wp.y) > half_z - 2.0 or not _is_clear(wp, wall_segments, 1.0):
					ok = false
					break
			if ok:
				center = c2
				found = true
				break
		var stationary := i == enemy_count - 1 and enemy_count >= 4
		var patrol: Array = []
		if found:
			for k in 4:
				var ang2 := TAU * float(k) / 4.0
				var wp2 := center + Vector2(cos(ang2), sin(ang2)) * radius
				patrol.append({"position": [wp2.x, 0.1, wp2.y], "wait": 1.0 + rng.randf() * 1.2})
		else:
			center = Vector2(-half_x + 6.0 + i * 2.0, -half_z + 6.0)
			patrol.append({"position": [center.x, 0.1, center.y], "wait": 999.0})
			stationary = true
		var spawn_pos: Vector3
		if stationary:
			spawn_pos = Vector3(center.x, 0.1, center.y)
			patrol = [{"position": [spawn_pos.x, 0.1, spawn_pos.z], "wait": 999.0}]
		else:
			var first: Dictionary = patrol[0]
			spawn_pos = Vector3(first["position"][0], 0.1, first["position"][2])
		enemies.append({
			"id": "hunter_%d" % i,
			"name": enemy_names[i % enemy_names.size()],
			"type": "runner" if i % 2 == 1 else "brute",
			"spawn": [spawn_pos.x, spawn_pos.y, spawn_pos.z],
			"yaw": rad_to_deg(rng.randf_range(-PI, PI)),
			"alert": "unaware",
			"loop": not stationary,
			"patrol": patrol,
		})

	# Pickups: palette spread near spawn, center, and mid-map.
	var weapon_cycle := ["glass_shard", "steel_pipe", "nail_bat", "empty_bottle", "brick"]
	var pickup_positions := [
		Vector3(spawn.x + 2.0, 0.75, spawn.z - 4.0),
		Vector3(-2.0, 0.75, 2.0),
		Vector3(half_x * 0.3, 0.75, half_z * 0.2),
		Vector3(-half_x * 0.35, 0.75, -half_z * 0.3),
		Vector3(half_x - 6.0, 0.75, half_z - 6.0),
	]
	var pickup_count := clampi(int(campaign_tuning.get("generated_pickups", 3)) + 1, 3, 5)
	var pickups: Array = []
	for i in pickup_count:
		var wp_pos: Vector3 = pickup_positions[i]
		pickups.append({"id": "pickup_%d" % i, "weapon": weapon_cycle[i % weapon_cycle.size()], "position": [wp_pos.x, wp_pos.y, wp_pos.z]})

	var kill_targets: Array = []
	for i in mini(enemy_count, 2):
		kill_targets.append("hunter_%d" % i)

	var checkpoints: Array = [
		{"position": [0.0, 0.1, half_z - 4.0]},
		{"position": [0.0, 0.1, 0.0]},
	]

	return {
		"schema_version": 1,
		"id": str(entry.get("id", "generated_%d" % scene_index)),
		"name": str(entry.get("name", "Generated Scene %d" % scene_index)),
		"scene_index": scene_index,
		"par_seconds": par_seconds,
		"generated": true,
		"ambient": {
			"sky_color": "#11151b",
			"fog_color": "#141a21",
			"fog_density": 0.008,
			"sun_energy": 0.35 + 0.03 * float(scene_index % 4),
			"ambient_energy": 0.55,
		},
		"bounds": {"size": [size_x, 4.0, size_z], "floor_surface": "concrete"},
		"player_spawn": {"position": [spawn.x, spawn.y, spawn.z], "yaw": -45.0},
		"lighting": {
			"ambient_light": 0.68,
			"dim_light": 0.36,
			"shadow_polygons": shadow_polys,
			"light_zones": light_zones,
		},
		"surfaces": surfaces,
		"geometry": {"walls": walls, "props": props},
		"enemies": enemies,
		"pickups": pickups,
		"objectives": [
			{
				"id": "kill_targets",
				"type": "kill_all",
				"targets": kill_targets,
				"text": "Eliminate the marked hunters",
				"required": true,
			},
			{
				"id": "reach_exit",
				"type": "reach",
				"zone": "exit",
				"text": "Reach the extraction point",
				"required": true,
			},
			{
				"id": "ghost",
				"type": "avoid_detection",
				"text": "Ghost: never be seen",
				"required": false,
			},
		],
		"exit_trigger": {"zone": "exit", "position": [exit_pos.x, exit_pos.y, exit_pos.z], "radius": 2.0},
		"checkpoints": checkpoints,
		"light_switches": light_switches,
		"videos": {},
	}


static func _is_clear(point: Vector2, segments: Array, radius: float) -> bool:
	for seg in segments:
		var a := Vector2(float(seg["start"][0]), float(seg["start"][1]))
		var b := Vector2(float(seg["end"][0]), float(seg["end"][1]))
		if _distance_point_segment(point, a, b) < radius:
			return false
	return true


static func _distance_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq < 0.000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / length_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)
