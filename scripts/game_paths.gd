# Add as an Autoload named "GamePaths" (Project Settings > Globals > Autoload).
extends Node
## Platform-specific location of the user's Manhunt folder and storage access helpers.
## Every asset path in the game is resolved through this autoload.

signal storage_rechecked

const ANDROID_ROOT := "/storage/emulated/0/Manhunt"
const WINDOWS_ROOT := "C:/Manhunt"
const ANDROID_PACKAGE := "com.manhunt.game"


func _ready() -> void:
	if OS.get_name() == "Android":
		request_android_access()
	if not DirAccess.dir_exists_absolute(manhunt_root()):
		push_warning("Manhunt files folder not found: %s" % manhunt_root())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		storage_rechecked.emit()


func manhunt_root() -> String:
	match OS.get_name():
		"Android":
			return ANDROID_ROOT
		"Windows":
			return WINDOWS_ROOT
		_:  # Linux and anything else Unix-like
			return OS.get_environment("HOME").path_join("Manhunt")


func asset_path(relative: String) -> String:
	return manhunt_root().path_join(relative)


func manifest_path() -> String:
	return asset_path("manifest.json")


func has_storage_access() -> bool:
	return DirAccess.dir_exists_absolute(manhunt_root())


func needs_storage_gate() -> bool:
	## On Android 11+, All files access is required to read /storage/emulated/0/Manhunt.
	return OS.get_name() == "Android" and not has_storage_access()


func request_android_access() -> void:
	if OS.get_name() != "Android":
		return
	# Requests the manifest-declared runtime permissions (read/write storage).
	# MANAGE_EXTERNAL_STORAGE is a special "All files access" permission; Android
	# shows its own settings page for that, opened by open_app_settings().
	OS.request_permissions()


func open_app_settings() -> bool:
	## Opens this app's "All files access" settings page on Android.
	## Returns false when unavailable; the gate screen then shows manual instructions.
	if OS.get_name() != "Android":
		return false
	var launched := false
	var app_class = JavaClassWrapper.wrap("org.godotengine.godot.Godot")
	var activity = app_class.getInstance().getActivity()
	var intent_class = JavaClassWrapper.wrap("android.content.Intent")
	var uri_class = JavaClassWrapper.wrap("android.net.Uri")
	if activity != null and intent_class != null and uri_class != null:
		var intent = intent_class.new("android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION")
		intent.setData(uri_class.parse("package:%s" % ANDROID_PACKAGE))
		activity.startActivity(intent)
		launched = true
	return launched


func open_app_details_settings() -> bool:
	## Fallback settings page (App info) if the All files access page is unavailable.
	if OS.get_name() != "Android":
		return false
	var app_class = JavaClassWrapper.wrap("org.godotengine.godot.Godot")
	var activity = app_class.getInstance().getActivity()
	var intent_class = JavaClassWrapper.wrap("android.content.Intent")
	var uri_class = JavaClassWrapper.wrap("android.net.Uri")
	if activity == null or intent_class == null or uri_class == null:
		return false
	var intent = intent_class.new("android.settings.APPLICATION_DETAILS_SETTINGS")
	intent.setData(uri_class.parse("package:%s" % ANDROID_PACKAGE))
	activity.startActivity(intent)
	return true
