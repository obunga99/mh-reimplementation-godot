class_name TestRadar
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("radar")
	var t := TestFixtures.tuning()
	var radar_tuning: Dictionary = t["radar"]
	var player_pos := Vector3.ZERO
	var yaw := 0.0  # facing -Z

	var enemies := [
		{"id": "still", "position": Vector3(0.0, 0.0, -5.0), "alert_color": "yellow", "moving": false, "noisy": false},
		{"id": "walker", "position": Vector3(0.0, 0.0, -5.0), "alert_color": "yellow", "moving": true, "noisy": false},
		{"id": "noisemaker", "position": Vector3(5.0, 0.0, 0.0), "alert_color": "orange", "moving": false, "noisy": true},
		{"id": "chaser", "position": Vector3(0.0, 0.0, 6.0), "alert_color": "red", "moving": true, "noisy": true},
		{"id": "far", "position": Vector3(0.0, 0.0, -80.0), "alert_color": "red", "moving": true, "noisy": true},
	]
	var blips := RadarFilter.blips(enemies, player_pos, yaw, radar_tuning)
	h.eq(blips.size(), 3, "stationary silent enemies are omitted; out-of-range enemies are omitted")

	var by_id := {}
	for blip in blips:
		by_id[blip["id"]] = blip
	h.check(not by_id.has("still"), "stationary silent enemy has no radar arrow")
	h.check(by_id.has("walker"), "moving enemy appears on radar")
	h.check(by_id.has("noisemaker"), "noisy stationary enemy appears on radar")
	h.check(by_id.has("chaser"), "hunting moving enemy appears on radar")
	h.check(not by_id.has("far"), "enemy beyond radar range is omitted")

	h.eq(by_id["walker"]["color"], "yellow", "yellow alert maps to yellow arrow")
	h.eq(by_id["noisemaker"]["color"], "orange", "orange alert maps to orange arrow")
	h.eq(by_id["chaser"]["color"], "red", "red alert maps to red arrow")

	h.approx(float(by_id["walker"]["direction"].x), 0.0, 0.001, "enemy ahead has no lateral offset")
	h.check(float(by_id["walker"]["direction"].y) > 0.0, "enemy ahead appears upward on radar")
	h.check(float(by_id["noisemaker"]["direction"].x) > 0.0, "enemy to the right appears on radar right")
	h.approx(float(by_id["noisemaker"]["direction"].y), 0.0, 0.001, "enemy to the right has no forward offset")
	h.approx(float(by_id["chaser"]["direction"].y), -6.0, 0.001, "enemy behind appears downward")

	# Rotate player 90 degrees left: facing -X. Enemy at +X is now behind.
	var turned := RadarFilter.blips(enemies, player_pos, PI * 0.5, radar_tuning)
	var turned_by_id := {}
	for blip in turned:
		turned_by_id[blip["id"]] = blip
	h.check(float(turned_by_id["noisemaker"]["direction"].y) < 0.0, "radar rotates with player facing")

	h.eq(RadarFilter.color_for({"alert": "hunting"}), "red", "hunting maps to red")
	h.eq(RadarFilter.color_for({"alert": "investigating"}), "orange", "investigating maps to orange")
	h.eq(RadarFilter.color_for({"alert": "unaware"}), "yellow", "unaware maps to yellow")
