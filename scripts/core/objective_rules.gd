class_name ObjectiveRules
extends RefCounted
## Pure objective evaluation. State keys: killed[ids], reached_zones[ids], detections, alerts.


static func _contains(list_raw, value: String) -> bool:
	if typeof(list_raw) != TYPE_ARRAY:
		return false
	for item in list_raw:
		if str(item) == value:
			return true
	return false


static func is_complete(objective: Dictionary, state: Dictionary) -> bool:
	var kind := str(objective.get("type", ""))
	match kind:
		"kill_all", "eliminate_all":
			var targets = objective.get("targets", [])
			if typeof(targets) != TYPE_ARRAY or targets.is_empty():
				return false
			for target in targets:
				if not _contains(state.get("killed", []), str(target)):
					return false
			return true
		"kill_target", "eliminate":
			var target_id := str(objective.get("target", ""))
			if target_id == "":
				var target_list = objective.get("targets", [])
				if typeof(target_list) == TYPE_ARRAY and target_list.size() > 0:
					target_id = str(target_list[0])
			return target_id != "" and _contains(state.get("killed", []), target_id)
		"reach", "reach_zone":
			var zone := str(objective.get("zone", ""))
			return zone != "" and _contains(state.get("reached_zones", []), zone)
		"avoid_detection":
			return int(state.get("detections", 0)) == 0
		"avoid_alerts":
			return int(state.get("alerts", 0)) == 0
		_:
			return false


static func evaluate(objectives: Array, state: Dictionary) -> Array:
	var result: Array = []
	for objective in objectives:
		if typeof(objective) != TYPE_DICTIONARY:
			continue
		result.append({
			"id": str(objective.get("id", "")),
			"text": str(objective.get("text", "")),
			"type": str(objective.get("type", "")),
			"required": bool(objective.get("required", true)),
			"complete": is_complete(objective, state),
		})
	return result


static func all_required_complete(objectives: Array, state: Dictionary) -> bool:
	for objective in objectives:
		if typeof(objective) != TYPE_DICTIONARY:
			continue
		if bool(objective.get("required", true)) and not is_complete(objective, state):
			return false
	return true


static func can_enter_exit(objectives: Array, state: Dictionary) -> bool:
	## The exit trigger unlocks once every required objective other than a "reach" objective is done.
	for objective in objectives:
		if typeof(objective) != TYPE_DICTIONARY:
			continue
		if not bool(objective.get("required", true)):
			continue
		var kind := str(objective.get("type", ""))
		if kind == "reach" or kind == "reach_zone":
			continue
		if not is_complete(objective, state):
			return false
	return true


static func required_count(objectives: Array) -> int:
	var count := 0
	for objective in objectives:
		if typeof(objective) == TYPE_DICTIONARY and bool(objective.get("required", true)):
			count += 1
	return count
