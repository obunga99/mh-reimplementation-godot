class_name SightRules
extends RefCounted
## Pure vision rules shared by hunters, debug tools, and tests.


static func in_view_cone(origin: Vector3, forward: Vector3, target: Vector3, cone_deg: float) -> bool:
	var flat_forward := Vector3(forward.x, 0.0, forward.z)
	var flat_target := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	if flat_forward.length_squared() < 0.000001 or flat_target.length_squared() < 0.000001:
		return true
	var cos_half := cos(deg_to_rad(clampf(cone_deg, 1.0, 360.0)) * 0.5)
	return flat_forward.normalized().dot(flat_target.normalized()) >= cos_half


static func effective_range(base_range: float, light_level: float, dim_threshold: float, dim_floor: float) -> float:
	if light_level <= 0.0:
		return 0.0
	if light_level >= dim_threshold:
		return base_range
	var t := clampf(light_level / maxf(dim_threshold, 0.001), 0.0, 1.0)
	return base_range * lerpf(clampf(dim_floor, 0.0, 1.0), 1.0, t)


static func can_see(
		origin: Vector3,
		forward: Vector3,
		target: Vector3,
		fully_shadowed: bool,
		light_level: float,
		sight_tuning: Dictionary,
		line_clear: bool = true
	) -> bool:
	# Hard rule: a fully shadowed player is invisible at any distance.
	if fully_shadowed:
		return false
	if not line_clear:
		return false
	var base_range := float(sight_tuning.get("base_range", 30.0))
	var range_now := effective_range(
		base_range,
		light_level,
		float(sight_tuning.get("dim_threshold", 0.55)),
		float(sight_tuning.get("dim_range_floor", 0.42))
	)
	if range_now <= 0.0:
		return false
	if origin.distance_to(target) > range_now:
		return false
	return in_view_cone(origin, forward, target, float(sight_tuning.get("cone_deg", 90.0)))


static func reaction_seconds(scene_index: int, sight_tuning: Dictionary) -> float:
	var reaction = sight_tuning.get("reaction_time", {})
	var base := float(reaction.get("base", 0.6))
	var minimum := float(reaction.get("min", 0.18))
	var per_scene := float(reaction.get("per_scene", 0.022))
	return maxf(minimum, base - float(scene_index) * per_scene)


static func can_see_body(
		origin: Vector3,
		forward: Vector3,
		body_pos: Vector3,
		light_level: float,
		sight_tuning: Dictionary,
		line_clear: bool = true
	) -> bool:
	# Bodies are visible in dim light but never in full shadow.
	if light_level <= 0.01 or not line_clear:
		return false
	var range_now := effective_range(
		float(sight_tuning.get("body_range", 17.0)),
		light_level,
		float(sight_tuning.get("dim_threshold", 0.55)),
		float(sight_tuning.get("dim_range_floor", 0.42))
	)
	if origin.distance_to(body_pos) > range_now:
		return false
	return in_view_cone(origin, forward, body_pos, float(sight_tuning.get("cone_deg", 90.0)))
