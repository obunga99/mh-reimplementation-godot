class_name TestSight
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("vision / sight rules")
	var t := TestFixtures.tuning()
	var sight: Dictionary = t["sight"]
	var origin := Vector3(0.0, 1.55, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	var target := Vector3(0.0, 1.15, -8.0)

	var shadow_seen := SightRules.can_see(origin, forward, target, true, 0.68, sight, true)
	h.check(not shadow_seen, "player fully in shadow is invisible even nearby and in light range")

	var adjacent := Vector3(0.0, 1.15, -0.8)
	var adjacent_seen := SightRules.can_see(origin, forward, adjacent, true, 0.68, sight, true)
	h.check(not adjacent_seen, "player in shadow adjacent to hunter is never seen (hard rule)")

	h.check(SightRules.can_see(origin, forward, target, false, 0.68, sight, true), "lit player in cone and range is visible")
	h.check(not SightRules.can_see(origin, forward, target, false, 0.68, sight, false), "wall blocks line of sight")
	h.check(not SightRules.can_see(origin, forward, Vector3(0.0, 1.15, 8.0), false, 0.68, sight, true), "player behind hunter is not visible")
	h.check(not SightRules.can_see(origin, forward, Vector3(9.0, 1.15, -1.0), false, 0.68, sight, true), "player outside 90 degree cone is not visible")
	h.check(not SightRules.can_see(origin, forward, Vector3(0.0, 1.15, -40.0), false, 0.68, sight, true), "player beyond base range is not visible")

	var lit_range := SightRules.effective_range(30.0, 0.68, 0.55, 0.42)
	var dim_range := SightRules.effective_range(30.0, 0.35, 0.55, 0.42)
	h.approx(lit_range, 30.0, 0.001, "lit range is full base range")
	h.less(dim_range, lit_range, "dim light shortens effective vision range")
	h.check(SightRules.can_see(origin, forward, Vector3(0.0, 1.15, -25.0), false, 0.68, sight, true), "25m target visible in full light")
	h.check(not SightRules.can_see(origin, forward, Vector3(0.0, 1.15, -25.0), false, 0.35, sight, true), "25m target not visible in dim light")
	h.check(not SightRules.can_see(origin, forward, target, false, 0.0, sight, true), "zero light means no vision range")

	h.check(SightRules.can_see_body(origin, forward, Vector3(0.0, 0.2, -8.0), 0.68, sight, true), "body visible in light")
	h.check(not SightRules.can_see_body(origin, forward, Vector3(0.0, 0.2, -8.0), 0.0, sight, true), "body in full shadow is not visible")
	h.check(not SightRules.can_see_body(origin, forward, Vector3(0.0, 0.2, -8.0), 0.68, sight, false), "wall blocks body sight")

	var r0 := SightRules.reaction_seconds(0, sight)
	var r15 := SightRules.reaction_seconds(15, sight)
	h.less(r15, r0, "reaction time drops on later scenes")
	h.check(r15 >= float(sight["reaction_time"]["min"]), "reaction time never underflows minimum")
