class_name StrikeTimer
extends RefCounted
## Hold-to-commit execution timer. Tier is purely a function of hold time:
##   0.0 .. <3.0 s  -> Hasty    (white)
##   3.0 .. <5.0 s  -> Violent  (yellow)
##   5.0 s and up   -> Gruesome (red)

enum Tier { HASTY, VIOLENT, GRUESOME }

var thresholds: Array = [3.0, 5.0]
var hold_time: float = 0.0
var active: bool = false


func _init(execution_tuning: Dictionary = {}) -> void:
	configure(execution_tuning)


func configure(execution_tuning: Dictionary) -> void:
	var raw = execution_tuning.get("tier_thresholds", [3.0, 5.0])
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 2:
		thresholds = [float(raw[0]), float(raw[1])]


func begin() -> void:
	hold_time = 0.0
	active = true


func cancel() -> void:
	hold_time = 0.0
	active = false


func advance(dt: float) -> void:
	if active:
		hold_time += maxf(dt, 0.0)


func current_tier() -> int:
	if hold_time >= thresholds[1]:
		return Tier.GRUESOME
	if hold_time >= thresholds[0]:
		return Tier.VIOLENT
	return Tier.HASTY


func release_and_consume() -> int:
	## Returns the tier selected at release time and deactivates the timer.
	var tier := current_tier()
	active = false
	return tier


static func tier_display_name(tier: int, execution_tuning: Dictionary = {}) -> String:
	var names = execution_tuning.get("tier_names", ["Hasty", "Violent", "Gruesome"])
	if typeof(names) == TYPE_ARRAY and tier >= 0 and tier < names.size():
		return str(names[tier])
	return ["Hasty", "Violent", "Gruesome"][clampi(tier, 0, 2)]


static func tier_color_name(tier: int) -> String:
	match tier:
		Tier.VIOLENT:
			return "yellow"
		Tier.GRUESOME:
			return "red"
		_:
			return "white"


static func tier_color(tier: int) -> Color:
	match tier:
		Tier.VIOLENT:
			return Color(0.98, 0.83, 0.22)
		Tier.GRUESOME:
			return Color(0.92, 0.18, 0.16)
		_:
			return Color(0.94, 0.95, 0.97)
