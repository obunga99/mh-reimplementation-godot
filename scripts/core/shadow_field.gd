class_name ShadowField
extends RefCounted
## Lighting/shadow map for a scene. Supports polygon zones and a tile mask.
## A position is hidden only when the whole footprint is inside enabled shadow.

var ambient_light: float = 0.68
var dim_light: float = 0.36
var polygons: Array = []          # [{id: String, points: PackedVector2Array, enabled: bool, switch_id: String}]
var tile_cell: float = 0.0
var tile_origin: Vector2 = Vector2.ZERO
var tile_rows: PackedStringArray = PackedStringArray()
var light_zones: Array = []       # [{id, points: PackedVector2Array, level: float}]


func configure(lighting: Dictionary) -> void:
	ambient_light = float(lighting.get("ambient_light", 0.68))
	dim_light = float(lighting.get("dim_light", 0.36))
	polygons.clear()
	light_zones.clear()
	tile_rows = PackedStringArray()
	tile_cell = 0.0
	for raw in lighting.get("shadow_polygons", []):
		var pts := PackedVector2Array()
		for p in raw.get("points", []):
			pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.size() >= 3:
			polygons.append({
				"id": str(raw.get("id", "shadow_%d" % polygons.size())),
				"points": pts,
				"enabled": bool(raw.get("enabled", true)),
				"switch_id": str(raw.get("switch_id", "")),
			})
	var mask = lighting.get("tile_mask", null)
	if typeof(mask) == TYPE_DICTIONARY:
		tile_cell = float(mask.get("cell_size", 1.0))
		var origin = mask.get("origin", [0.0, 0.0])
		if typeof(origin) == TYPE_ARRAY and origin.size() >= 2:
			tile_origin = Vector2(float(origin[0]), float(origin[1]))
		for row in mask.get("rows", []):
			tile_rows.append(str(row))
	for raw_zone in lighting.get("light_zones", []):
		var zpts := PackedVector2Array()
		for p in raw_zone.get("points", []):
			zpts.append(Vector2(float(p[0]), float(p[1])))
		if zpts.size() >= 3:
			light_zones.append({
				"id": str(raw_zone.get("id", "light_%d" % light_zones.size())),
				"points": zpts,
				"level": float(raw_zone.get("level", ambient_light)),
			})


func set_zone_enabled(zone_id: String, enabled: bool) -> bool:
	for poly in polygons:
		if poly["id"] == zone_id:
			poly["enabled"] = enabled
			return true
	return false


func is_zone_enabled(zone_id: String) -> bool:
	for poly in polygons:
		if poly["id"] == zone_id:
			return bool(poly["enabled"])
	return false


func zone_for_switch(switch_id: String) -> String:
	for poly in polygons:
		if poly["switch_id"] == switch_id:
			return str(poly["id"])
	return ""


static func point_in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var count := polygon.size()
	if count < 3:
		return false
	var inside := false
	var j := count - 1
	for i in count:
		var a := polygon[i]
		var b := polygon[j]
		# On-edge counts as inside.
		if _point_on_segment(point, a, b):
			return true
		if ((a.y > point.y) != (b.y > point.y)):
			var cross_x := (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x
			if point.x < cross_x:
				inside = not inside
		j = i
	return inside


static func _point_on_segment(p: Vector2, a: Vector2, b: Vector2) -> bool:
	var ab := b - a
	var ap := p - a
	var cross := ab.x * ap.y - ab.y * ap.x
	if absf(cross) > 0.0005:
		return false
	var dot := ap.dot(ab)
	return dot >= -0.0005 and dot <= ab.length_squared() + 0.0005


func is_shadow_at(point: Vector2) -> bool:
	for poly in polygons:
		if poly["enabled"] and point_in_polygon(point, poly["points"]):
			return true
	if tile_cell > 0.0 and tile_rows.size() > 0:
		var cx := int(floor((point.x - tile_origin.x) / tile_cell))
		var cz := int(floor((point.y - tile_origin.y) / tile_cell))
		if cz >= 0 and cz < tile_rows.size():
			var row: String = tile_rows[cz]
			if cx >= 0 and cx < row.length():
				var ch := row[cx]
				if ch == "#" or ch == "S":
					return true
	return false


func is_footprint_shadowed(world_pos: Vector3, radius: float, sample_count: int = 5) -> bool:
	## Returns true only if every footprint sample lies in shadow.
	var c := Vector2(world_pos.x, world_pos.z)
	if not is_shadow_at(c):
		return false
	if sample_count <= 1 or radius <= 0.0:
		return true
	if not is_shadow_at(c + Vector2(radius, 0.0)):
		return false
	if not is_shadow_at(c + Vector2(-radius, 0.0)):
		return false
	if not is_shadow_at(c + Vector2(0.0, radius)):
		return false
	if not is_shadow_at(c + Vector2(0.0, -radius)):
		return false
	if sample_count >= 9:
		var d := radius * 0.7071
		if not is_shadow_at(c + Vector2(d, d)):
			return false
		if not is_shadow_at(c + Vector2(-d, d)):
			return false
		if not is_shadow_at(c + Vector2(d, -d)):
			return false
		if not is_shadow_at(c + Vector2(-d, -d)):
			return false
	return true


func light_level_at(point: Vector2) -> float:
	## Local light level in [0, 1]. Shadow returns 0.0; dim zones override ambient.
	if is_shadow_at(point):
		return 0.0
	for zone in light_zones:
		if point_in_polygon(point, zone["points"]):
			return float(zone["level"])
	return ambient_light


func shadow_center(index: int) -> Vector2:
	if index < 0 or index >= polygons.size():
		return Vector2.ZERO
	var pts: PackedVector2Array = polygons[index]["points"]
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	return sum / float(pts.size())


func span_points() -> Array:
	## Representative points inside each shadow zone (for AI search checks).
	var result: Array = []
	for i in polygons.size():
		if polygons[i]["enabled"]:
			result.append(shadow_center(i))
	return result
