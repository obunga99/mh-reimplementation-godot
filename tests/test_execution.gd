class_name TestExecution
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("execution hold timer")
	var t := TestFixtures.tuning()
	var exec_tuning: Dictionary = t["execution"]
	var timer := StrikeTimer.new(exec_tuning)

	timer.begin()
	h.eq(timer.current_tier(), StrikeTimer.Tier.HASTY, "0s hold is Hasty (white)")
	h.eq(StrikeTimer.tier_color_name(timer.current_tier()), "white", "Hasty reticle is white")

	# Fake clock in 0.25 s steps (exactly representable in binary floating point).
	for i in 11:
		timer.advance(0.25)
	h.approx(timer.hold_time, 2.75, 0.0001, "fake clock reaches 2.75s")
	h.eq(timer.current_tier(), StrikeTimer.Tier.HASTY, "2.75s is still Hasty")

	timer.advance(0.25)
	h.approx(timer.hold_time, 3.0, 0.0001, "fake clock reaches exactly 3.0s")
	h.eq(timer.current_tier(), StrikeTimer.Tier.VIOLENT, "exactly 3.0s selects Violent (yellow)")
	h.eq(StrikeTimer.tier_color_name(timer.current_tier()), "yellow", "Violent reticle is yellow")

	for i in 7:
		timer.advance(0.25)
	h.approx(timer.hold_time, 4.75, 0.0001, "fake clock reaches 4.75s")
	h.eq(timer.current_tier(), StrikeTimer.Tier.VIOLENT, "4.75s is still Violent")

	timer.advance(0.25)
	h.approx(timer.hold_time, 5.0, 0.0001, "fake clock reaches exactly 5.0s")
	h.eq(timer.current_tier(), StrikeTimer.Tier.GRUESOME, "exactly 5.0s selects Gruesome (red)")
	h.eq(StrikeTimer.tier_color_name(timer.current_tier()), "red", "Gruesome reticle is red")

	timer.advance(10.0)
	h.eq(timer.current_tier(), StrikeTimer.Tier.GRUESOME, "hold beyond 5s stays Gruesome")

	# Releasing consumes the tier present at release time.
	var before_release := timer.hold_time
	var released_tier := timer.release_and_consume()
	h.eq(released_tier, StrikeTimer.Tier.GRUESOME, "release picks the current tier")
	h.check(not timer.active, "release deactivates timer")
	timer.advance(1.0)
	h.approx(timer.hold_time, before_release, 0.0001, "inactive timer no longer advances")

	# Exact boundary jumps (fake clock as a single large step).
	var jumps := StrikeTimer.new(exec_tuning)
	jumps.begin()
	jumps.advance(3.0)
	h.eq(jumps.current_tier(), StrikeTimer.Tier.VIOLENT, "jump to exactly 3.0s is Violent")
	jumps.cancel()
	h.check(not jumps.active, "cancel deactivates timer")
	h.approx(jumps.hold_time, 0.0, 0.0001, "cancel resets hold time")
	jumps.begin()
	jumps.advance(4.5)
	h.eq(jumps.current_tier(), StrikeTimer.Tier.VIOLENT, "4.5s is Violent")
	jumps.advance(0.5)
	h.eq(jumps.current_tier(), StrikeTimer.Tier.GRUESOME, "5.0s is Gruesome")

	# Tuning sanity and presentation durations.
	h.eq(StrikeTimer.tier_display_name(0, exec_tuning), "Hasty", "tier 0 name")
	h.eq(StrikeTimer.tier_display_name(1, exec_tuning), "Violent", "tier 1 name")
	h.eq(StrikeTimer.tier_display_name(2, exec_tuning), "Gruesome", "tier 2 name")
	var durations: Array = exec_tuning["durations"]
	h.less(float(durations[0]), float(durations[1]), "Violent cutscene longer than Hasty")
	h.less(float(durations[1]), float(durations[2]), "Gruesome cutscene longer than Violent")
	h.eq(StrikeTimer.tier_color(2).r - StrikeTimer.tier_color(2).g > StrikeTimer.tier_color(0).r - StrikeTimer.tier_color(0).g, true, "Gruesome color is redder than Hasty")
