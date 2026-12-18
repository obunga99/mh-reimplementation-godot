class_name AlertLedger
extends RefCounted
## Pure hunter alert state machine with an explicit transition table.
## Internal states: Unaware, Suspicious, Investigating, Hunting, Searching.
## Displayed colors: Yellow (Unaware/Suspicious), Orange (Investigating/Searching), Red (Hunting).

enum State { UNAWARE, SUSPICIOUS, INVESTIGATING, HUNTING, SEARCHING }

const STATE_NAMES := {
	State.UNAWARE: "unaware",
	State.SUSPICIOUS: "suspicious",
	State.INVESTIGATING: "investigating",
	State.HUNTING: "hunting",
	State.SEARCHING: "searching",
}

const DISPLAY_COLORS := {
	State.UNAWARE: "yellow",
	State.SUSPICIOUS: "yellow",
	State.INVESTIGATING: "orange",
	State.HUNTING: "red",
	State.SEARCHING: "orange",
}

## Documented transition table (event -> next state).
const TRANSITION_TABLE := {
	"unaware": {
		"sight": "hunting",
		"faint_noise": "suspicious",
		"sound": "investigating",
		"body": "investigating",
		"shout": "investigating",
	},
	"suspicious": {
		"sight": "hunting",
		"faint_noise": "suspicious",
		"sound": "investigating",
		"body": "investigating",
		"shout": "investigating",
		"timeout": "unaware",
	},
	"investigating": {
		"sight": "hunting",
		"sound": "investigating",
		"body": "investigating",
		"shout": "investigating",
		"timeout": "searching",
	},
	"hunting": {
		"lost_sight_timeout": "searching",
	},
	"searching": {
		"sight": "hunting",
		"sound": "investigating",
		"body": "investigating",
		"shout": "investigating",
		"timeout": "unaware",
	},
}

var state: int = State.UNAWARE
var state_time: float = 0.0
var last_known: Vector3 = Vector3.ZERO
var has_los: bool = false
var lost_los_time: float = 0.0
var has_last_known: bool = false
var transition_count: int = 0
var last_event: String = ""

var _alert_tuning: Dictionary
var _faint_threshold: float
var _suspicious_time: float
var _investigate_time: float
var _search_time: float
var _lost_sight_time: float


func _init(alert_tuning: Dictionary = {}, faint_threshold: float = 0.3) -> void:
	configure(alert_tuning, faint_threshold)


func configure(alert_tuning: Dictionary, faint_threshold: float = 0.3) -> void:
	_alert_tuning = alert_tuning
	_faint_threshold = faint_threshold
	_suspicious_time = float(alert_tuning.get("suspicious_time", 2.4))
	_investigate_time = float(alert_tuning.get("investigate_time", 6.0))
	_search_time = float(alert_tuning.get("search_time", 12.0))
	_lost_sight_time = float(alert_tuning.get("hunt_lost_sight_time", 3.0))


func _transition(next_state: int, event_name: String) -> void:
	if next_state != state:
		transition_count += 1
	state = next_state
	state_time = 0.0
	last_event = event_name


func on_sight(player_pos: Vector3) -> void:
	last_known = player_pos
	has_last_known = true
	has_los = true
	lost_los_time = 0.0
	if state != State.HUNTING:
		_transition(State.HUNTING, "sight")


func on_lost_sight_now() -> void:
	has_los = false


func on_sound(sound_pos: Vector3, strength: float = 1.0) -> void:
	if state == State.HUNTING:
		return
	last_known = sound_pos
	has_last_known = true
	if state == State.INVESTIGATING:
		state_time = 0.0
		last_event = "sound"
		return
	if state == State.SEARCHING:
		_transition(State.INVESTIGATING, "sound")
		return
	if strength < _faint_threshold:
		if state == State.UNAWARE:
			_transition(State.SUSPICIOUS, "faint_noise")
		else:
			state_time = 0.0
			last_event = "faint_noise"
		return
	_transition(State.INVESTIGATING, "sound")


func on_body(body_pos: Vector3) -> void:
	if state == State.HUNTING:
		return
	last_known = body_pos
	has_last_known = true
	if state == State.INVESTIGATING:
		state_time = 0.0
		last_event = "body"
		return
	_transition(State.INVESTIGATING, "body")


func on_shout(shout_pos: Vector3) -> bool:
	## Returns true if the shout changed this hunter's state.
	if state == State.UNAWARE or state == State.SUSPICIOUS or state == State.SEARCHING:
		last_known = shout_pos
		has_last_known = true
		_transition(State.INVESTIGATING, "shout")
		return true
	if state == State.INVESTIGATING:
		# Already investigating; keep the existing investigation point unless idle.
		return false
	return false


func tick(dt: float, saw_player: bool = false) -> int:
	if state == State.UNAWARE:
		return state
	state_time += dt
	match state:
		State.SUSPICIOUS:
			if state_time >= _suspicious_time:
				_transition(State.UNAWARE, "timeout")
		State.INVESTIGATING:
			if state_time >= _investigate_time:
				_transition(State.SEARCHING, "timeout")
		State.HUNTING:
			if saw_player:
				lost_los_time = 0.0
				has_los = true
			else:
				has_los = false
				lost_los_time += dt
				if lost_los_time >= _lost_sight_time:
					_transition(State.SEARCHING, "lost_sight_timeout")
		State.SEARCHING:
			if state_time >= _search_time:
				_transition(State.UNAWARE, "timeout")
	return state


func state_name() -> String:
	return STATE_NAMES.get(state, "unknown")


func display_color() -> String:
	return DISPLAY_COLORS.get(state, "yellow")


func is_orange() -> bool:
	return display_color() == "orange"


func is_red() -> bool:
	return display_color() == "red"


func is_alerted() -> bool:
	return state != State.UNAWARE and state != State.SUSPICIOUS


static func table_for(state_name_in: String) -> Dictionary:
	return TRANSITION_TABLE.get(state_name_in, {})


static func display_color_for_state(state_value: int) -> String:
	return DISPLAY_COLORS.get(state_value, "yellow")


static func state_from_name(name_in: String) -> int:
	var lower := name_in.to_lower()
	for state_value in STATE_NAMES.keys():
		if STATE_NAMES[state_value] == lower:
			return state_value
	return State.UNAWARE


func seed(initial_state: int, known_pos: Vector3) -> void:
	## Sets a starting alert state from level data without running sight/sound transitions.
	state = initial_state
	state_time = 0.0
	last_known = known_pos
	has_last_known = true
	if initial_state == State.HUNTING:
		has_los = true
	lost_los_time = 0.0
