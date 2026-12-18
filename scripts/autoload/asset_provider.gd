extends Node
## AssetProvider autoload: logical-ID asset loader.
## Uses FileSystemProvider when a valid manifest.json exists in the platform Manhunt folder,
## otherwise PlaceholderProvider. Missing individual assets fall back to placeholders with warnings.

signal notice_changed(text: String)
signal provider_changed

var placeholder: PlaceholderProvider
var filesystem: FileSystemProvider = null
var using_fallback: bool = true
var manifest_found: bool = false
var startup_notice: String = ""
var _cache: Dictionary = {}
var _warned: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	_cache.clear()
	_warned.clear()
	placeholder = PlaceholderProvider.new()
	filesystem = null
	using_fallback = true
	manifest_found = false
	startup_notice = ""
	var root := GamePaths.manhunt_root()
	var mpath := GamePaths.manifest_path()
	if not DirAccess.dir_exists_absolute(root):
		startup_notice = "Manhunt folder not found: %s — using built-in placeholder assets. Create manifest.json there to load your own files." % root
	elif not FileAccess.file_exists(mpath):
		startup_notice = "manifest.json not found in %s — using built-in placeholder assets. Create manifest.json there to load your own files." % root
	else:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(mpath))
		if typeof(parsed) != TYPE_DICTIONARY:
			startup_notice = "manifest.json in %s is not valid JSON — using built-in placeholder assets." % root
		else:
			var candidate := FileSystemProvider.new(root, parsed)
			if candidate.assets.is_empty():
				startup_notice = "manifest.json in %s has no assets — using built-in placeholder assets." % root
			else:
				filesystem = candidate
				manifest_found = true
				using_fallback = false
	if startup_notice != "":
		push_warning(startup_notice)
	notice_changed.emit(startup_notice)
	provider_changed.emit()


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(message)


func provider_name() -> String:
	return "filesystem" if filesystem != null else "placeholder"


func has_asset(id: String) -> bool:
	if filesystem != null and filesystem.has(id):
		return true
	return placeholder.has(id)


func asset_file(id: String) -> String:
	if filesystem == null:
		return ""
	return filesystem.asset_file(id)


func load_texture(id: String) -> Texture2D:
	var key := "tex:" + id
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	if filesystem != null:
		tex = filesystem.load_texture(id)
	if tex == null:
		tex = placeholder.load_texture(id)
	_cache[key] = tex
	return tex


func instantiate_model(id: String) -> Node3D:
	var node: Node3D = null
	if filesystem != null:
		node = filesystem.instantiate_model(id)
	if node == null:
		node = placeholder.instantiate_model(id)
	return node


func load_audio(id: String) -> AudioStream:
	var key := "audio:" + id
	if _cache.has(key):
		return _cache[key]
	var stream: AudioStream = null
	if filesystem != null:
		stream = filesystem.load_audio(id)
	if stream == null:
		stream = placeholder.load_audio(id)
	_cache[key] = stream
	return stream


func load_level(id: String) -> Dictionary:
	var key := "level:" + id
	if _cache.has(key):
		return _cache[key]
	var data: Dictionary = {}
	if filesystem != null:
		data = filesystem.load_level(id)
	if data.is_empty():
		if filesystem != null:
			_warn_once("level_fallback_" + id, "AssetProvider: level '%s' could not be loaded; trying placeholder level." % id)
		data = placeholder.load_level(id)
	_cache[key] = data
	return data


func load_video(id: String) -> VideoStream:
	var key := "video:" + id
	if _cache.has(key):
		return _cache[key]
	var stream: VideoStream = null
	if filesystem != null:
		stream = filesystem.load_video(id)
	if stream == null:
		_warn_once("video_missing_" + id, "AssetProvider: video '%s' is not available; skipping playback." % id)
	_cache[key] = stream
	return stream


func video_available(id: String) -> bool:
	if filesystem == null:
		return false
	return filesystem.has(id)


func get_notice() -> String:
	return startup_notice
