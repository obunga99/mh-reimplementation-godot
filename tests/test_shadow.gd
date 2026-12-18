class_name TestShadow
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("shadow / safe zones")
	var field := ShadowField.new()
	field.configure({
		"ambient_light": 0.68,
		"shadow_polygons": [
			{"id": "room", "points": [[0.0, 0.0], [2.0, 0.0], [2.0, 2.0], [0.0, 2.0]], "enabled": true, "switch_id": "sw1"},
			{"id": "off", "points": [[10.0, 10.0], [12.0, 10.0], [12.0, 12.0], [10.0, 12.0]], "enabled": false},
		],
		"light_zones": [
			{"id": "dim", "points": [[5.0, 5.0], [8.0, 5.0], [8.0, 8.0], [5.0, 8.0]], "level": 0.35},
		],
	})
	h.check(field.is_shadow_at(Vector2(1.0, 1.0)), "point inside enabled polygon is in shadow")
	h.check(not field.is_shadow_at(Vector2(3.0, 1.0)), "point outside polygon is lit")
	h.check(not field.is_shadow_at(Vector2(11.0, 11.0)), "disabled polygon does not hide player")
	h.check(field.is_footprint_shadowed(Vector3(1.0, 0.0, 1.0), 0.3, 5), "footprint fully inside shadow is hidden")
	h.check(not field.is_footprint_shadowed(Vector3(1.9, 0.0, 1.0), 0.3, 5), "footprint partially outside shadow is treated as lit")
	h.check(not field.is_footprint_shadowed(Vector3(2.05, 0.0, 1.0), 0.3, 5), "center lit footprint is exposed")
	h.check(field.is_footprint_shadowed(Vector3(1.9, 0.0, 1.0), 0.3, 1), "center-only sample mode treats near-edge as hidden")
	h.check(field.is_footprint_shadowed(Vector3(1.0, 0.0, 1.0), 0.6, 9), "9-sample footprint inside shadow is hidden")

	h.approx(field.light_level_at(Vector2(1.0, 1.0)), 0.0, 0.001, "light level in shadow is zero")
	h.approx(field.light_level_at(Vector2(6.0, 6.0)), 0.35, 0.001, "dim light zone overrides ambient level")
	h.approx(field.light_level_at(Vector2(20.0, 20.0)), 0.68, 0.001, "outside zones uses ambient light")

	h.eq(field.zone_for_switch("sw1"), "room", "switch maps to shadow zone")
	field.set_zone_enabled("room", false)
	h.check(not field.is_shadow_at(Vector2(1.0, 1.0)), "flipping switch disables shadow zone")
	field.set_zone_enabled("room", true)
	h.check(field.is_shadow_at(Vector2(1.0, 1.0)), "flipping switch back re-enables shadow zone")

	var tiles := ShadowField.new()
	tiles.configure({
		"tile_mask": {
			"cell_size": 2.0,
			"origin": [-4.0, -4.0],
			"rows": ["##..", "##..", "..##", "..##"],
		},
	})
	h.check(tiles.is_shadow_at(Vector2(-3.0, -3.0)), "tile mask shadow cell hides")
	h.check(not tiles.is_shadow_at(Vector2(5.0, 5.0)), "outside tile mask is lit")
	h.check(tiles.is_footprint_shadowed(Vector3(-3.0, 0.0, -3.0), 0.3, 5), "footprint fully inside shadow tile is hidden")
	h.check(not tiles.is_footprint_shadowed(Vector3(-0.1, 0.0, -0.1), 0.3, 5), "footprint crossing tile boundary is partially lit")
