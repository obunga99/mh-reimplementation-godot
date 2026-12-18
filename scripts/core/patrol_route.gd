class_name PatrolRoute
extends RefCounted
## Waypoint route with pauses. Loops or stops at the last point.

var points: Array = []      # Array[Vector3]
var waits: Array = []       # Array[float]
var loop: bool = true
var index: int = 0
var waiting: bool = false
var wait_left: float = 0.0
var finished: bool = false


func configure(raw_route, p_loop: bool, default_wait: float = 1.5) -> void:
	points.clear()
	waits.clear()
	index = 0
	waiting = false
	wait_left = 0.0
	finished = false
	loop = p_loop
	if typeof(raw_route) != TYPE_ARRAY:
		return
	for raw in raw_route:
		if typeof(raw) == TYPE_DICTIONARY:
			points.append(_to_vec3(raw.get("position", [0.0, 0.0, 0.0])))
			waits.append(float(raw.get("wait", default_wait)))
		elif typeof(raw) == TYPE_ARRAY:
			points.append(_to_vec3(raw))
			waits.append(default_wait)


static func _to_vec3(raw) -> Vector3:
	if typeof(raw) == TYPE_VECTOR3:
		return raw
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3.ZERO


func has_route() -> bool:
	return points.size() > 0


func target() -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	return points[index]


func target_wait() -> float:
	if waits.is_empty():
		return 0.0
	return float(waits[index])


func arrive() -> void:
	if points.is_empty():
		return
	waiting = true
	wait_left = target_wait()
	if wait_left <= 0.0001:
		_advance()


func _advance() -> void:
	waiting = false
	wait_left = 0.0
	if index + 1 < points.size():
		index += 1
	elif loop and points.size() > 1:
		index = 0
	else:
		finished = true


func tick_wait(dt: float) -> bool:
	## Advances waiting. Returns true when a new waypoint becomes active.
	if not waiting:
		return false
	wait_left -= dt
	if wait_left <= 0.0:
		_advance()
		return true
	return false


func current_path() -> Array:
	return points
