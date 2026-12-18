class_name TestScoring
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("scoring / stars")
	var t := TestFixtures.tuning()
	var scoring: Dictionary = t["scoring"]
	var execution: Dictionary = t["execution"]
	var weights: Dictionary = scoring["weights"]
	h.approx(float(weights["speed"]), 0.4, 0.0001, "default speed weight 40%")
	h.approx(float(weights["brutality"]), 0.3, 0.0001, "default brutality weight 30%")
	h.approx(float(weights["stealth"]), 0.3, 0.0001, "default stealth weight 30%")

	var perfect := {
		"elapsed": 90.0,
		"par_seconds": 180.0,
		"tiers": [2, 2],
		"kills": 2,
		"detections": 0,
		"alerts": 0,
	}
	var perfect_result := ScoreLedger.compute(perfect, scoring, execution)
	h.approx(float(perfect_result["speed"]), 1.0, 0.0001, "faster than par caps speed score at 1.0")
	h.approx(float(perfect_result["brutality"]), 1.0, 0.0001, "all Gruesome executions give full brutality")
	h.approx(float(perfect_result["stealth"]), 1.0, 0.0001, "never detected gives full stealth")
	h.approx(float(perfect_result["total"]), 1.0, 0.0001, "perfect run totals 1.0")
	h.eq(int(perfect_result["stars"]), 5, "perfect run earns 5 stars")

	h.approx(ScoreLedger.total_from_weights(1.0, 0.0, 0.0, weights), 0.4, 0.0001, "weighted total honours 40% speed")
	h.approx(ScoreLedger.total_from_weights(0.0, 1.0, 0.0, weights), 0.3, 0.0001, "weighted total honours 30% brutality")
	h.approx(ScoreLedger.total_from_weights(0.0, 0.0, 1.0, weights), 0.3, 0.0001, "weighted total honours 30% stealth")

	var sloppy := {
		"elapsed": 360.0,
		"par_seconds": 180.0,
		"tiers": [],
		"kills": 0,
		"detections": 3,
		"alerts": 2,
	}
	var sloppy_result := ScoreLedger.compute(sloppy, scoring, execution)
	h.approx(float(sloppy_result["speed"]), 0.5, 0.0001, "twice par gives 0.5 speed")
	h.approx(float(sloppy_result["brutality"]), 0.0, 0.0001, "no kills or executions gives no brutality")
	var expected_stealth := clampf(1.0 - 3.0 * float(scoring["detection_penalty"]) - 2.0 * float(scoring["alert_penalty"]), 0.0, 1.0)
	h.approx(float(sloppy_result["stealth"]), expected_stealth, 0.0001, "stealth uses detection and alert penalties")
	var expected_total := 0.5 * 0.4 + 0.0 * 0.3 + expected_stealth * 0.3
	h.approx(float(sloppy_result["total"]), expected_total, 0.0001, "total combines weighted components")
	h.check(int(sloppy_result["stars"]) < int(perfect_result["stars"]), "sloppy run earns fewer stars")

	var clean: Dictionary = sloppy.duplicate()
	clean["detections"] = 0
	clean["alerts"] = 0
	var clean_result := ScoreLedger.compute(clean, scoring, execution)
	h.greater(float(clean_result["stealth"]), float(sloppy_result["stealth"]), "avoiding detection improves stealth score")

	var hasty := {
		"elapsed": 180.0,
		"par_seconds": 180.0,
		"tiers": [0],
		"kills": 1,
		"detections": 0,
		"alerts": 0,
	}
	var gruesome: Dictionary = hasty.duplicate()
	gruesome["tiers"] = [2]
	var hasty_result := ScoreLedger.compute(hasty, scoring, execution)
	var gruesome_result := ScoreLedger.compute(gruesome, scoring, execution)
	h.less(float(hasty_result["brutality"]), float(gruesome_result["brutality"]), "Gruesome scores more brutality than Hasty")
	h.less(float(hasty_result["total"]), float(gruesome_result["total"]), "brutality raises the weighted total")

	h.eq(ScoreLedger.stars_for(0.0, scoring), 1, "minimum rating is 1 star")
	h.eq(ScoreLedger.stars_for(0.29, scoring), 1, "below first threshold is 1 star")
	h.eq(ScoreLedger.stars_for(0.30, scoring), 2, "first threshold earns 2 stars")
	h.eq(ScoreLedger.stars_for(0.50, scoring), 3, "second threshold earns 3 stars")
	h.eq(ScoreLedger.stars_for(0.68, scoring), 4, "third threshold earns 4 stars")
	h.eq(ScoreLedger.stars_for(0.86, scoring), 5, "fourth threshold earns 5 stars")
	h.eq(ScoreLedger.stars_for(1.0, scoring), 5, "5 stars is the maximum")
