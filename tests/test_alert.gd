class_name TestAlert
extends RefCounted


static func _new_ledger(faint: float = 0.3) -> AlertLedger:
	var t := TestFixtures.tuning()
	return AlertLedger.new(t["alert"], faint)


static func run(h: TestHarness) -> void:
	h.begin_suite("alert state machine")
	var t := TestFixtures.tuning()
	var alert_tuning: Dictionary = t["alert"]

	var table_unaware := AlertLedger.table_for("unaware")
	h.eq(table_unaware.get("sound"), "investigating", "transition table: Unaware + sound -> Investigating")
	h.eq(table_unaware.get("sight"), "hunting", "transition table: Unaware + sight -> Hunting")
	h.eq(AlertLedger.table_for("hunting").get("lost_sight_timeout"), "searching", "transition table: Hunting -> Searching on lost sight timeout")
	h.eq(AlertLedger.table_for("searching").get("timeout"), "unaware", "transition table: Searching -> Unaware on timeout")
	h.eq(AlertLedger.display_color_for_state(AlertLedger.State.UNAWARE), "yellow", "display: Unaware is yellow")
	h.eq(AlertLedger.display_color_for_state(AlertLedger.State.SUSPICIOUS), "yellow", "display: Suspicious is yellow")
	h.eq(AlertLedger.display_color_for_state(AlertLedger.State.INVESTIGATING), "orange", "display: Investigating is orange")
	h.eq(AlertLedger.display_color_for_state(AlertLedger.State.SEARCHING), "orange", "display: Searching is orange")
	h.eq(AlertLedger.display_color_for_state(AlertLedger.State.HUNTING), "red", "display: Hunting is red")

	var ledger := _new_ledger()
	h.eq(ledger.state_name(), "unaware", "starts unaware")
	h.eq(ledger.display_color(), "yellow", "starts yellow")

	var sound_pos := Vector3(6.0, 0.0, 3.0)
	ledger.on_sound(sound_pos, 0.9)
	h.eq(ledger.state_name(), "investigating", "Unaware + sound -> Investigating")
	h.eq(ledger.display_color(), "orange", "Investigator displays orange")
	h.eq(ledger.last_known, sound_pos, "Orange investigates the sound's position, not the player's")
	h.check(not ledger.has_los, "sound investigation has no line of sight")

	ledger.tick(float(alert_tuning["investigate_time"]), false)
	h.eq(ledger.state_name(), "searching", "Investigating + timeout -> Searching")
	h.eq(ledger.last_known, sound_pos, "Searching remembers the investigated sound position")

	ledger.tick(float(alert_tuning["search_time"]), false)
	h.eq(ledger.state_name(), "unaware", "Searching + timeout -> Unaware")
	h.eq(ledger.display_color(), "yellow", "Unaware displays yellow")

	# Faint noise -> Suspicious -> timeout -> Unaware.
	var faint := _new_ledger()
	faint.on_sound(Vector3(3.0, 0.0, 0.0), 0.05)
	h.eq(faint.state_name(), "suspicious", "faint noise enters Suspicious")
	h.eq(faint.display_color(), "yellow", "Suspicious displays yellow")
	faint.tick(float(alert_tuning["suspicious_time"]), false)
	h.eq(faint.state_name(), "unaware", "Suspicious times out to Unaware")

	# Dead body.
	var body_hunter := _new_ledger()
	var body_pos := Vector3(-7.0, 0.2, 2.0)
	body_hunter.on_body(body_pos)
	h.eq(body_hunter.state_name(), "investigating", "seeing a body -> Investigating")
	h.eq(body_hunter.display_color(), "orange", "body investigation displays orange")
	h.eq(body_hunter.last_known, body_pos, "body investigation targets the body position")

	# Shout propagation.
	var shouter := _new_ledger()
	var shout_pos := Vector3(12.0, 0.0, -4.0)
	h.check(shouter.on_shout(shout_pos), "unaware hunter reacts to a shout")
	h.eq(shouter.state_name(), "investigating", "shout makes Unaware hunter Investigating")
	h.eq(shouter.last_known, shout_pos, "shout investigation goes to the shouter's position")
	h.eq(shouter.display_color(), "orange", "shout reaction displays orange")

	# Sight -> Hunting -> lost LOS -> Searching -> Unaware.
	var hunter := _new_ledger()
	var player_pos := Vector3(1.0, 0.0, -2.0)
	hunter.on_sight(player_pos)
	h.eq(hunter.state_name(), "hunting", "sight -> Hunting")
	h.eq(hunter.display_color(), "red", "Hunting displays red")
	h.check(hunter.has_los, "hunting has line of sight")
	h.eq(hunter.last_known, player_pos, "hunting tracks the seen player position")

	hunter.on_sound(Vector3(30.0, 0.0, 30.0), 1.0)
	h.eq(hunter.last_known, player_pos, "Hunting ignores distracting sounds")
	h.eq(hunter.state_name(), "hunting", "Hunting stays Hunting on sound")

	var lost_after := float(alert_tuning["hunt_lost_sight_time"])
	hunter.tick(lost_after - 0.05, false)
	h.eq(hunter.state_name(), "hunting", "Hunting persists until lost-sight timer expires")
	hunter.tick(0.06, false)
	h.eq(hunter.state_name(), "searching", "Hunting + lost sight timeout -> Searching")
	h.eq(hunter.display_color(), "orange", "Searching displays orange")
	h.eq(hunter.last_known, player_pos, "Searching tracks the last-known player position")

	hunter.tick(float(alert_tuning["search_time"]) * 0.5, false)
	h.eq(hunter.state_name(), "searching", "Searching lasts for its timeout")
	hunter.tick(float(alert_tuning["search_time"]) * 0.5 + 0.01, false)
	h.eq(hunter.state_name(), "unaware", "Searching + timeout -> Unaware")

	# Re-acquiring sight during Hunting resets lost-sight timer.
	var reacquire := _new_ledger()
	reacquire.on_sight(player_pos)
	reacquire.tick(lost_after - 0.1, false)
	reacquire.tick(0.1, true)
	reacquire.tick(lost_after - 0.1, false)
	h.eq(reacquire.state_name(), "hunting", "sight resets lost-sight timer")
	reacquire.on_lost_sight_now()
	reacquire.tick(lost_after + 0.1, false)
	h.eq(reacquire.state_name(), "searching", "player entering shadow then hidden leads to Searching after timer")

	# Searching + sound re-enters Investigating at the new sound position.
	var searcher := _new_ledger()
	searcher.on_sound(Vector3(1.0, 0.0, 1.0), 0.9)
	searcher.tick(float(alert_tuning["investigate_time"]) + 0.1, false)
	h.eq(searcher.state_name(), "searching", "precondition: searching")
	var new_noise := Vector3(-8.0, 0.0, 4.0)
	searcher.on_sound(new_noise, 0.9)
	h.eq(searcher.state_name(), "investigating", "Searching + sound -> Investigating")
	h.eq(searcher.last_known, new_noise, "new sound updates investigated position")
