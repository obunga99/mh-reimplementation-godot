class_name TestPersistence
extends RefCounted


static func run(h: TestHarness) -> void:
	h.begin_suite("touch layout / profile persistence")
	var t := TestFixtures.tuning()
	var defaults: Dictionary = t["touch"]["default_layout"]
	var path := "user://test_profile_%d.json" % Time.get_ticks_usec()
	var store := ProfileStore.new(path, defaults)
	store.load_profile()
	var layout := store.get_touch_layout()
	h.check(layout.has("stick"), "default touch layout contains stick")
	h.check(layout.has("attack"), "default touch layout contains attack")
	h.check(layout.has("look"), "default touch layout contains look")
	h.check(store.get_setting("gore") == "full", "default gore setting is full")
	h.approx(float(store.get_setting("grain")), 0.35, 0.0001, "default grain intensity")

	# Move, resize, save.
	store.set_touch_control("attack", 0.42, 0.37, 1.35)
	store.set_touch_control("stick", 0.2, 0.8, 0.85)
	store.set_setting("gore", "reduced")
	store.set_setting("look_sensitivity", 1.4)
	h.check(store.save_profile(), "profile saves successfully")

	# Simulate a new launch.
	var reloaded := ProfileStore.new(path, defaults)
	reloaded.load_profile()
	var a: Dictionary = reloaded.get_touch_layout()["attack"]
	h.approx(float(a["x"]), 0.42, 0.0001, "touch control x persists across launches")
	h.approx(float(a["y"]), 0.37, 0.0001, "touch control y persists across launches")
	h.approx(float(a["scale"]), 1.35, 0.0001, "touch control scale persists across launches")
	var s: Dictionary = reloaded.get_touch_layout()["stick"]
	h.approx(float(s["x"]), 0.2, 0.0001, "stick position persists")
	h.approx(float(s["scale"]), 0.85, 0.0001, "stick scale persists")
	h.eq(reloaded.get_setting("gore"), "reduced", "gore setting persists")
	h.approx(float(reloaded.get_setting("look_sensitivity")), 1.4, 0.0001, "sensitivity setting persists")
	h.approx(float(reloaded.get_touch_layout()["look"]["x"]), float(defaults["look"][0]), 0.0001, "unmodified controls keep defaults")

	# Clamping and reset.
	reloaded.set_touch_control("attack", 5.0, -2.0, 99.0)
	var clamped: Dictionary = reloaded.get_touch_layout()["attack"]
	h.approx(float(clamped["x"]), 1.0, 0.0001, "x is clamped to normalized range")
	h.approx(float(clamped["y"]), 0.0, 0.0001, "y is clamped to normalized range")
	h.approx(float(clamped["scale"]), 2.2, 0.0001, "scale is clamped")
	reloaded.reset_touch_layout()
	h.approx(float(reloaded.get_touch_layout()["attack"]["x"]), float(defaults["attack"][0]), 0.0001, "reset restores default layout")
	reloaded.save_profile()
	var reset_loaded := ProfileStore.new(path, defaults)
	reset_loaded.load_profile()
	h.approx(float(reset_loaded.get_touch_layout()["attack"]["scale"]), 1.0, 0.0001, "reset persists")

	# Campaign progress persistence.
	reset_loaded.record_result("cannery", 0, 4, 0.72)
	h.check(reset_loaded.save_profile(), "progress saves")
	var progress_loaded := ProfileStore.new(path, defaults)
	progress_loaded.load_profile()
	h.eq(int(progress_loaded.get_progress()["stars"]["cannery"]), 4, "stars persist")
	h.eq(int(progress_loaded.get_progress()["unlocked"]), 1, "next scene unlock persists")
	progress_loaded.record_result("cannery", 0, 2, 0.4)
	h.eq(int(progress_loaded.get_progress()["stars"]["cannery"]), 4, "best star rating is not lowered")
	h.approx(float(progress_loaded.get_progress()["best_scores"]["cannery"]), 0.72, 0.0001, "best score keeps maximum")

	# Corrupt profile falls back to defaults without crashing.
	var corrupt_path := "user://test_profile_corrupt_%d.json" % Time.get_ticks_usec()
	var corrupt_file := FileAccess.open(corrupt_path, FileAccess.WRITE)
	corrupt_file.store_string("{not valid json")
	corrupt_file.close()
	var corrupt_store := ProfileStore.new(corrupt_path, defaults)
	corrupt_store.load_profile()
	h.check(corrupt_store.get_touch_layout().has("attack"), "corrupt profile loads defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(corrupt_path))
