extends SceneTree
## Headless unit test runner.
## Usage: godot --headless --path . --script res://tests/run_tests.gd
## Exits with code 0 when every check passes, 1 otherwise.

const SUITES := [
	preload("res://tests/test_sight.gd"),
	preload("res://tests/test_shadow.gd"),
	preload("res://tests/test_sound.gd"),
	preload("res://tests/test_alert.gd"),
	preload("res://tests/test_execution.gd"),
	preload("res://tests/test_scoring.gd"),
	preload("res://tests/test_radar.gd"),
	preload("res://tests/test_objectives.gd"),
	preload("res://tests/test_persistence.gd"),
	preload("res://tests/test_patrol.gd"),
]


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var h := TestHarness.new()
	print("== Running clean-room stealth engine unit tests ==")
	for suite in SUITES:
		suite.run(h)
	var elapsed := Time.get_ticks_msec() - started
	print("== Tests complete: %d checks, %d failed (%d ms) ==" % [h.checks, h.failed_checks, elapsed])
	if h.failed_checks > 0:
		print("Failures:")
		for failure in h.failures:
			print(" - %s" % failure)
		quit(1)
		return
	quit(0)
