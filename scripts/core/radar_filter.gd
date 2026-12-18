class_name RadarFilter
extends RefCounted
## Builds radar blips relative to the player's facing.
## Stationary, silent hunters are omitted.

const ALERT_COLORS := {
	"yellow": "yellow",
	"orange": "orange",
	"red": "red",
	"unaware": "yellow",
	"suspicious": "yellow",
	"investigating": "orange",
	"searching": "orange",
	"hunting": "red",
}


static func is_on_radar(enemy: Dictionary) -> bool:
	return bool(enemy.get("moving", false)) or bool(enemy.get("noisy", false))


static func color_for(enemy: Dictionary) -> String:
	var raw := str(enemy.get("alert_color", enemy.get("alert", "yellow")))
	return ALERT_COLORS.get(raw, "yellow")


static func player_basis(yaw: float) -> Array:
	## Returns [right, forward] for a yaw where forward = (-sin, 0, -cos).
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return [right, forward]


static func blips(enemies: Array, player_pos: Vector3, player_yaw: float, radar_tuning: Dictionary) -> Array:
	var result: Array = []
	var max_range := float(radar_tuning.get("range", 32.0))
	var basis := player_basis(player_yaw)
	var right: Vector3 = basis[0]
	var forward: Vector3 = basis[1]
	for enemy in enemies:
		if not is_on_radar(enemy):
			continue
		var pos: Vector3 = enemy.get("position", Vector3.ZERO)
		var rel := pos - player_pos
		rel.y = 0.0
		var distance := rel.length()
		if distance > max_range:
			continue
		var local_x := rel.dot(right)
		var local_y := rel.dot(forward)
		result.append({
			"id": str(enemy.get("id", "")),
			"direction": Vector2(local_x, local_y),
			"distance": distance,
			"angle": atan2(local_x, local_y),
			"color": color_for(enemy),
			"alert": str(enemy.get("alert", "yellow")),
		})
	return result
