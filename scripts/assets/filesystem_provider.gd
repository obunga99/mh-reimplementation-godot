class_name FileSystemProvider
extends RefCounted
## Reads user-supplied assets from the platform Manhunt folder using manifest.json.
## Manifest: {"version": 1, "assets": {"logical/id": "relative/file.ext" | {"file": "...", "type": "..."}}}
## Paths are relative to the Manhunt folder. Nothing outside that folder is accessible.

var root: String
var assets: Dictionary = {}
var warnings: Dictionary = {}


func _init(root_path: String, manifest: Dictionary) -> void:
	root = root_path
	assets = {}
	var raw_assets = manifest.get("assets", null)
	if typeof(raw_assets) == TYPE_DICTIONARY:
		assets = raw_assets
	else:
		# Flat manifest fallback: every key except metadata is an asset id.
		for key in manifest.keys():
			if key == "version" or key == "description" or key == "schema_version":
				continue
			assets[str(key)] = manifest[key]


func provider_name() -> String:
	return "filesystem"


func _warn_once(key: String, message: String) -> void:
	if warnings.has(key):
		return
	warnings[key] = true
	push_warning(message)


func _entry(id: String) -> Dictionary:
	if not assets.has(id):
		return {}
	var raw = assets[id]
	if typeof(raw) == TYPE_STRING:
		return {"file": str(raw), "kind": _infer_kind(str(raw))}
	if typeof(raw) == TYPE_DICTIONARY:
		var rel := str(raw.get("file", ""))
		var kind := str(raw.get("type", raw.get("kind", "")))
		if kind == "":
			kind = _infer_kind(rel)
		return {"file": rel, "kind": kind}
	return {}


static func _infer_kind(rel: String) -> String:
	var ext := rel.get_extension().to_lower()
	match ext:
		"png", "jpg", "jpeg", "webp", "bmp", "svg", "tga":
			return "texture"
		"glb", "gltf", "tscn", "scn":
			return "model"
		"ogg", "wav", "mp3":
			return "audio"
		"json":
			return "level"
		"ogv":
			return "video"
		_:
			return "unknown"


func _full_path(id: String) -> String:
	var entry := _entry(id)
	if entry.is_empty():
		return ""
	var rel := str(entry["file"]).replace("\\", "/")
	if rel == "":
		return ""
	if rel.begins_with("/") or rel.contains("://") or rel.contains(".."):
		_warn_once("unsafe_" + id, "AssetProvider: rejected unsafe path for '%s'." % id)
		return ""
	if rel.length() >= 2 and rel[1] == ":":
		_warn_once("unsafe_" + id, "AssetProvider: rejected absolute path for '%s'." % id)
		return ""
	var root_clean := root.replace("\\", "/").simplify_path().trim_suffix("/")
	var full := (root_clean + "/" + rel).simplify_path()
	if not (full == root_clean or full.begins_with(root_clean + "/")):
		_warn_once("escape_" + id, "AssetProvider: asset '%s' escapes the Manhunt folder." % id)
		return ""
	return full


func asset_file(id: String) -> String:
	var full := _full_path(id)
	if full == "":
		return ""
	if not FileAccess.file_exists(full):
		return ""
	return full


func has(id: String) -> bool:
	return asset_file(id) != ""


func list_ids() -> Array:
	return assets.keys()


func _warn_missing(id: String) -> void:
	_warn_once("missing_" + id, "AssetProvider: asset '%s' is missing or unreadable; using placeholder." % id)


func load_texture(id: String) -> Texture2D:
	var path := asset_file(id)
	if path == "":
		_warn_missing(id)
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		_warn_missing(id)
		return null
	return ImageTexture.create_from_image(img)


func instantiate_model(id: String) -> Node3D:
	var path := asset_file(id)
	if path == "":
		_warn_missing(id)
		return null
	var ext := path.get_extension().to_lower()
	if ext == "glb" or ext == "gltf":
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(path, state)
		if err != OK:
			_warn_missing(id)
			return null
		var node := doc.generate_scene(state)
		if node == null:
			_warn_missing(id)
			return null
		return node
	if ext == "tscn" or ext == "scn":
		var res = ResourceLoader.load(path)
		if res is PackedScene:
			var inst = (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst
		_warn_missing(id)
		return null
	_warn_once("model_ext_" + id, "AssetProvider: model '%s' has unsupported extension .%s." % [id, ext])
	return null


func load_audio(id: String) -> AudioStream:
	var path := asset_file(id)
	if path == "":
		_warn_missing(id)
		return null
	var ext := path.get_extension().to_lower()
	var stream: AudioStream = null
	match ext:
		"ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			stream = AudioStreamMP3.load_from_file(path)
		"wav":
			stream = AudioStreamWAV.load_from_file(path)
		_:
			_warn_once("audio_ext_" + id, "AssetProvider: audio '%s' has unsupported extension .%s." % [id, ext])
			return null
	if stream == null:
		_warn_missing(id)
	return stream


func load_level(id: String) -> Dictionary:
	var path := asset_file(id)
	if path == "":
		_warn_missing(id)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_warn_once("level_parse_" + id, "AssetProvider: level '%s' is not a valid JSON object." % id)
		return {}
	return parsed


func load_video(id: String) -> VideoStream:
	var path := asset_file(id)
	if path == "":
		_warn_missing(id)
		return null
	if path.get_extension().to_lower() != "ogv":
		_warn_once("video_ext_" + id, "AssetProvider: video '%s' must be Ogg Theora (.ogv)." % id)
		return null
	# VideoStreamTheora is a resource; set its file path property. Godot streams it from disk.
	var stream := VideoStreamTheora.new()
	stream.file = path
	return stream
