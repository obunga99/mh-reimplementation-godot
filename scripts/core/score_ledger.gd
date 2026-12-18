class_name ScoreLedger
extends RefCounted
## Pure end-of-scene rating: weighted 40% speed / 30% brutality / 30% stealth by default.


static func compute(stats: Dictionary, scoring_tuning: Dictionary, execution_tuning: Dictionary = {}) -> Dictionary:
	var weights_raw: Dictionary = scoring_tuning.get("weights", {})
	var w_speed := float(weights_raw.get("speed", 0.4))
	var w_brutality := float(weights_raw.get("brutality", 0.3))
	var w_stealth := float(weights_raw.get("stealth", 0.3))
	var weight_sum := w_speed + w_brutality + w_stealth
	if weight_sum <= 0.0:
		weight_sum = 1.0

	var elapsed := maxf(float(stats.get("elapsed", 0.0)), 0.1)
	var par := maxf(float(stats.get("par_seconds", scoring_tuning.get("speed_par_seconds", 180.0))), 0.1)
	var speed_score := clampf(par / elapsed, 0.0, 1.0)

	var tiers_raw = stats.get("tiers", [])
	var tiers: Array = []
	if typeof(tiers_raw) == TYPE_ARRAY:
		tiers = tiers_raw
	var tier_scores_raw = execution_tuning.get("tier_score", [0.35, 0.7, 1.0])
	var brutality_score := 0.0
	var kills := int(stats.get("kills", 0))
	if tiers.size() > 0:
		var total := 0.0
		for t in tiers:
			var idx := clampi(int(t), 0, tier_scores_raw.size() - 1)
			total += float(tier_scores_raw[idx])
		brutality_score = total / float(tiers.size())
	elif kills > 0:
		brutality_score = float(scoring_tuning.get("no_execution_brutality", 0.15)) + float(scoring_tuning.get("kill_brutality_floor", 0.1))
	brutality_score = clampf(brutality_score, 0.0, 1.0)

	var detections := maxi(int(stats.get("detections", 0)), 0)
	var alerts := maxi(int(stats.get("alerts", 0)), 0)
	var stealth_score := clampf(
		1.0
		- float(detections) * float(scoring_tuning.get("detection_penalty", 0.22))
		- float(alerts) * float(scoring_tuning.get("alert_penalty", 0.035)),
		0.0,
		1.0
	)

	var total_score := clampf(
		(speed_score * w_speed + brutality_score * w_brutality + stealth_score * w_stealth) / weight_sum,
		0.0,
		1.0
	)

	var stars := stars_for(total_score, scoring_tuning)

	return {
		"total": total_score,
		"stars": stars,
		"speed": speed_score,
		"brutality": brutality_score,
		"stealth": stealth_score,
		"weights": {"speed": w_speed, "brutality": w_brutality, "stealth": w_stealth},
		"detections": detections,
		"alerts": alerts,
		"kills": kills,
		"executions": tiers.size(),
		"elapsed": elapsed,
	}


static func total_from_weights(speed: float, brutality: float, stealth: float, weights: Dictionary) -> float:
	var ws := float(weights.get("speed", 0.4))
	var wb := float(weights.get("brutality", 0.3))
	var wt := float(weights.get("stealth", 0.3))
	var denom := ws + wb + wt
	if denom <= 0.0:
		return 0.0
	return clampf((speed * ws + brutality * wb + stealth * wt) / denom, 0.0, 1.0)


static func _thresholds(scoring_tuning: Dictionary) -> Array:
	var raw = scoring_tuning.get("star_thresholds", [0.3, 0.5, 0.68, 0.86])
	if typeof(raw) == TYPE_ARRAY:
		return raw
	return [0.3, 0.5, 0.68, 0.86]


static func stars_for(total_score: float, scoring_tuning: Dictionary) -> int:
	## One star minimum; each threshold passed (2★..5★) adds one, capped at 5.
	var thresholds_raw := _thresholds(scoring_tuning)
	var stars := 1
	for threshold in thresholds_raw:
		if total_score >= float(threshold):
			stars += 1
	return clampi(stars, 1, 5)
