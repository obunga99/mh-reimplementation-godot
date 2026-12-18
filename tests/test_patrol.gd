class_name TestPatrol
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("patrol routes")
	var route := PatrolRoute.new()
	route.configure([
		{"position": [0.0, 0.0, 0.0], "wait": 1.0},
		{"position": [5.0, 0.0, 0.0], "wait": 2.0},
		{"position": [5.0, 0.0, 5.0], "wait": 0.5},
	], true)
	h.check(route.has_route(), "route has waypoints")
	h.eq(route.target(), Vector3.ZERO, "starts at first waypoint")
	route.arrive()
	h.check(route.waiting, "arriving starts pause")
	h.check(not route.tick_wait(0.4), "pause does not advance early")
	h.check(route.tick_wait(0.7), "pause completion advances waypoint")
	h.eq(route.index, 1, "advanced to second waypoint")
	h.eq(route.target(), Vector3(5.0, 0.0, 0.0), "second waypoint position")
	route.arrive()
	route.tick_wait(2.1)
	h.eq(route.index, 2, "advanced to third waypoint")
	route.arrive()
	route.tick_wait(0.6)
	h.eq(route.index, 0, "looping route wraps to first waypoint")
	h.check(not route.finished, "looping route never finishes")

	var one_way := PatrolRoute.new()
	one_way.configure([
		{"position": [0.0, 0.0, 0.0], "wait": 0.0},
		{"position": [2.0, 0.0, 0.0], "wait": 0.0},
	], false)
	one_way.arrive()
	h.eq(one_way.index, 1, "zero wait advances immediately")
	one_way.arrive()
	h.check(one_way.finished, "non-looping route finishes at last waypoint")
	h.eq(one_way.index, 1, "non-looping route stays on last waypoint")

	var guard := PatrolRoute.new()
	guard.configure([{"position": [1.0, 0.0, 1.0], "wait": 999.0}], false)
	guard.arrive()
	h.check(guard.waiting, "stationary guard waits indefinitely")
	h.check(not guard.finished, "stationary guard route is not finished")
	h.check(not guard.tick_wait(50.0), "stationary guard stays put")
