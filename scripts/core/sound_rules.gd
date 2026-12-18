class_name SoundRules
extends RefCounted
## Pure hearing/noise propagation rules. Distances in metres.

const MODE_CROUCH := "crouch"
const MODE_WALK := "walk"
const MODE_SPRINT := "sprint"
const MODE_DRAG := "drag"


static func surface_multiplier(surface: String, player_tuning: Dictionary) -> float:
	var table: Dictionary = player_tuning.get("surface_multiplier", {})
	return float(table.get(surface, 1.0))


static func footstep_radius(mode: String, surface: String, player_tuning: Dictionary) -> float:
	var table: Dictionary = player_tuning.get("footstep_radius", {})
	if not table.has(mode):
		return 0.0
	return float(table[mode]) * surface_multiplier(surface, player_tuning)


static func occlusion_factor(wall_hits: int, hearing_tuning: Dictionary) -> float:
	var per_wall := clampf(float(hearing_tuning.get("wall_attenuation", 0.55)), 0.0, 1.0)
	var max_walls := int(hearing_tuning.get("max_walls", 2))
	var hits := clampi(wall_hits, 0, max_walls)
	return pow(1.0 - per_wall, float(hits))


static func audibility(distance: float, radius: float, wall_hits: int, hearing_tuning: Dictionary) -> float:
	## 0 = inaudible, 1 = at the source. Falloff is linear with radius, then wall attenuation.
	if radius <= 0.0 or distance >= radius:
		return 0.0
	var falloff := 1.0 - clampf(distance / radius, 0.0, 1.0)
	return clampf(falloff * occlusion_factor(wall_hits, hearing_tuning), 0.0, 1.0)


static func is_audible(distance: float, radius: float, wall_hits: int, hearing_tuning: Dictionary) -> bool:
	var threshold := float(hearing_tuning.get("audible_threshold", 0.1))
	return audibility(distance, radius, wall_hits, hearing_tuning) >= threshold


static func shout_reaches(distance: float, hearing_tuning: Dictionary) -> bool:
	return distance <= float(hearing_tuning.get("shout_radius", 18.0))
