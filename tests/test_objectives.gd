class_name TestObjectives
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("level schema / objectives / campaign")
	var t := TestFixtures.tuning()
	var sample := TestFixtures.sample_level()
	var sample_errors := LevelBlueprint.validate(sample)
	h.check(sample_errors.is_empty(), "sample level passes schema validation (%s)" % "; ".join(sample_errors))
	h.eq(int(sample["schema_version"]), 1, "sample uses schema version 1")
	h.check(sample["objectives"].size() >= 3 and sample["objectives"].size() <= 4, "sample has 3-4 objectives")

	var campaign := TestFixtures.campaign()
	var scenes: Array = campaign.get("scenes", [])
	h.eq(scenes.size(), 24, "campaign defines 20 main + 4 bonus scenes")
	var main_count := 0
	var bonus_count := 0
	var all_valid := true
	for i in scenes.size():
		var entry: Dictionary = scenes[i]
		if bool(entry.get("main", true)):
			main_count += 1
		else:
			bonus_count += 1
		var level: Dictionary
		if entry.has("generator"):
			level = LevelGenerator.build(entry, t)
			var errors := LevelBlueprint.validate(level)
			if not errors.is_empty():
				all_valid = false
				h.check(false, "generated scene %d (%s) invalid: %s" % [i, str(entry.get("name", "?")), "; ".join(errors)])
			h.check(level["objectives"].size() >= 3 and level["objectives"].size() <= 4, "generated scene %d has 3-4 objectives" % i)
			h.check(level["enemies"].size() >= 2, "generated scene %d has hunters" % i)
			if i == 1:
				var again := LevelGenerator.build(entry, t)
				h.eq(JSON.stringify(level), JSON.stringify(again), "level generator is deterministic")
		elif entry.has("level"):
			level = sample
	h.check(all_valid, "all generated levels pass schema validation")
	h.eq(main_count, 20, "20 main scenes")
	h.eq(bonus_count, 4, "4 bonus scenes")

	# Objective evaluation for the sample scene.
	var objectives: Array = sample["objectives"]
	var empty_state := {"killed": [], "reached_zones": [], "detections": 0, "alerts": 0}
	h.check(not ObjectiveRules.all_required_complete(objectives, empty_state), "objectives incomplete at scene start")
	h.check(not ObjectiveRules.can_enter_exit(objectives, empty_state), "exit locked until kill objective is done")

	var killed_state := {"killed": ["dockhand", "foreman"], "reached_zones": [], "detections": 0, "alerts": 0}
	h.check(ObjectiveRules.can_enter_exit(objectives, killed_state), "exit unlocks after required kill objective")
	h.check(not ObjectiveRules.all_required_complete(objectives, killed_state), "reach objective still required")

	var finished_state := {"killed": ["dockhand", "foreman"], "reached_zones": ["exit"], "detections": 0, "alerts": 0}
	h.check(ObjectiveRules.all_required_complete(objectives, finished_state), "all required objectives complete after reaching exit")
	var evaluated := ObjectiveRules.evaluate(objectives, finished_state)
	var ghost_complete := false
	for item in evaluated:
		if item["id"] == "ghost":
			ghost_complete = bool(item["complete"])
	h.check(ghost_complete, "avoid_detection bonus objective completes with zero detections")

	var detected_state := finished_state.duplicate()
	detected_state["detections"] = 1
	h.check(ObjectiveRules.all_required_complete(objectives, detected_state), "optional ghost objective does not block finishing")
	var detected_eval := ObjectiveRules.evaluate(objectives, detected_state)
	for item in detected_eval:
		if item["id"] == "ghost":
			h.check(not bool(item["complete"]), "avoid_detection fails after one detection")

	# Specific objective kinds.
	h.check(ObjectiveRules.is_complete({"type": "kill_target", "target": "watchman"}, {"killed": ["watchman"]}), "kill_target completes for its target")
	h.check(not ObjectiveRules.is_complete({"type": "kill_target", "target": "watchman"}, {"killed": ["dockhand"]}), "kill_target ignores other kills")
	h.check(ObjectiveRules.is_complete({"type": "kill_all", "targets": ["a", "b"]}, {"killed": ["b", "a"]}), "kill_all ignores order")
	h.check(not ObjectiveRules.is_complete({"type": "kill_all", "targets": ["a", "b"]}, {"killed": ["a"]}), "kill_all needs every target")
	h.check(ObjectiveRules.is_complete({"type": "reach", "zone": "exit"}, {"reached_zones": ["exit"]}), "reach completes in zone")
	h.check(not ObjectiveRules.is_complete({"type": "unknown"}, {}), "unknown objective evaluates false")

	# Schema validation catches malformed data.
	var bad := {"schema_version": 1, "id": "bad"}
	var bad_errors := LevelBlueprint.validate(bad)
	h.check(bad_errors.size() >= 4, "validation reports missing required fields")
	var bad2 := sample.duplicate(true)
	bad2["enemies"] = [{"id": "x", "spawn": [0.0, 0.0], "patrol": []}]
	bad2["objectives"] = [{"id": "o", "type": "nonsense"}]
	var bad_errors2 := LevelBlueprint.validate(bad2)
	h.check(bad_errors2.size() >= 2, "validation reports malformed enemy and objective")
