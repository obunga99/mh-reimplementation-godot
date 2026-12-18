class_name TestSound
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("hearing / noise")
	var t := TestFixtures.tuning()
	var player: Dictionary = t["player"]
	var hearing: Dictionary = t["hearing"]

	var sprint_r := SoundRules.footstep_radius("sprint", "concrete", player)
	var walk_r := SoundRules.footstep_radius("walk", "concrete", player)
	var crouch_r := SoundRules.footstep_radius("crouch", "concrete", player)
	h.greater(sprint_r, walk_r, "sprint footstep radius is larger than walk")
	h.greater(walk_r, crouch_r, "walk footstep radius is larger than crouch")
	h.less(crouch_r, 1.0, "crouch footstep radius is near silent")

	var gravel := SoundRules.footstep_radius("walk", "gravel", player)
	var concrete := SoundRules.footstep_radius("walk", "concrete", player)
	var carpet := SoundRules.footstep_radius("walk", "carpet", player)
	h.greater(gravel, concrete, "gravel is louder than concrete")
	h.greater(concrete, carpet, "concrete is louder than carpet")

	# Acceptance: sprinting wakes a hunter further away than walking; crouching does not.
	h.check(SoundRules.is_audible(10.0, sprint_r, 0, hearing), "sprint audible at 10m")
	h.check(not SoundRules.is_audible(10.0, walk_r, 0, hearing), "walk inaudible at 10m")
	h.check(SoundRules.is_audible(4.0, walk_r, 0, hearing), "walk audible at 4m")
	h.check(not SoundRules.is_audible(4.0, crouch_r, 0, hearing), "crouch inaudible at 4m")

	h.approx(SoundRules.audibility(0.0, 10.0, 0, hearing), 1.0, 0.001, "noise at source is full strength")
	h.approx(SoundRules.audibility(5.0, 10.0, 0, hearing), 0.5, 0.001, "linear falloff at half radius")
	h.approx(SoundRules.audibility(10.0, 10.0, 0, hearing), 0.0, 0.001, "outside radius is silent")
	h.approx(SoundRules.audibility(12.0, 10.0, 0, hearing), 0.0, 0.001, "beyond radius is silent")

	var open_level := SoundRules.audibility(4.0, walk_r, 0, hearing)
	var wall_level := SoundRules.audibility(4.0, walk_r, 1, hearing)
	h.less(wall_level, open_level, "wall attenuates hearing")
	h.check(not SoundRules.is_audible(4.5, walk_r, 2, hearing), "two walls block a walk noise beyond 4.5m")
	h.check(SoundRules.is_audible(0.3, walk_r, 2, hearing), "adjacent noise still audible through two walls")

	h.check(SoundRules.shout_reaches(10.0, hearing), "hunter within shout radius is reached")
	h.check(not SoundRules.shout_reaches(25.0, hearing), "hunter outside shout radius is not reached")
