class_name TestHarness
extends RefCounted
## Tiny assert harness for headless tests.

var checks: int = 0
var failed_checks: int = 0
var failures: Array = []
var current_suite: String = ""


func begin_suite(name: String) -> void:
	current_suite = name
	print("  [suite] %s" % name)


func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failed_checks += 1
		var full := "%s: %s" % [current_suite, message]
		failures.append(full)
		print("    FAIL: %s" % message)
	return condition


func eq(actual, expected, message: String) -> bool:
	return check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func approx(actual: float, expected: float, tolerance: float, message: String) -> bool:
	return check(absf(actual - expected) <= tolerance, "%s (expected %.5f ± %.5f, got %.5f)" % [message, expected, tolerance, actual])


func less(actual: float, other: float, message: String) -> bool:
	return check(actual < other, "%s (expected %.4f < %.4f)" % [message, actual, other])


func greater(actual: float, other: float, message: String) -> bool:
	return check(actual > other, "%s (expected %.4f > %.4f)" % [message, actual, other])
