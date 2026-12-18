class_name SmokeTest
extends Node
## Headless smoke test: boots the app flow (main menu -> scene select -> scene 0)
## without user data (no Manhunt folder). Quits the app when done.

var _app: App
var _failures: Array = []


func run(app: App) -> void:
	_app = app
	_check(_app.current_screen == "menu", "main menu is shown after boot")
	_check(_has_child(_app, "MainMenu"), "MainMenu node exists")
	_app.show_scene_select()
	await get_tree().process_frame
	_check(_app.current_screen == "scene_select", "scene select screen is shown")
	_check(_has_child(_app, "SceneSelect"), "SceneSelect node exists")
	_app.start_scene(0)
	var frames: int = 0
	while _app.world == null and frames < 10:
		await get_tree().process_frame
		frames += 1
	_check(_app.world != null, "scene 0 world is created")
	if _app.world != null:
		_check(_app.hud != null and _app.hud.visible, "hud is visible during play")
		_app._teardown_world()
		_check(_app.world == null, "world is torn down")
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("SMOKE: all checks passed")
		get_tree().quit(0)
	else:
		for f in _failures:
			print("SMOKE FAIL: %s" % f)
		print("SMOKE: %d checks failed" % _failures.size())
		get_tree().quit(1)


func _has_child(node: Node, child_name: String) -> bool:
	if node.name == child_name:
		return true
	for c in node.get_children():
		if _has_child(c, child_name):
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("SMOKE PASS: %s" % message)
	else:
		_failures.append(message)
		print("SMOKE FAIL: %s" % message)
