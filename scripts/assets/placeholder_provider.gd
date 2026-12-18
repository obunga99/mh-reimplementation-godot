class_name PlaceholderProvider
extends RefCounted
## Generates original placeholder meshes, textures and synthesized audio at runtime.
## Nothing here is copyrighted content; it exists so the game is playable with an empty folder.

const SAMPLE_RATE := 22050

var _texture_cache: Dictionary = {}
var _audio_cache: Dictionary = {}
var _mesh_cache: Dictionary = {}
var _material_cache: Dictionary = {}


func provider_name() -> String:
	return "placeholder"


func has(_id: String) -> bool:
	return true


# --- Textures ---------------------------------------------------------------

func load_texture(id: String) -> Texture2D:
	if _texture_cache.has(id):
		return _texture_cache[id]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var base := _color_from_id(id)
	var hash_val := absi(id.hash())
	for y in 64:
		for x in 64:
			var checker := ((x / 8) + (y / 8)) % 2 == 0
			var shade := 0.82 if checker else 1.0
			var c := Color(base.r * shade, base.g * shade, base.b * shade, 1.0)
			if x < 3 or y < 3 or x > 60 or y > 60:
				c = base.lightened(0.35)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_texture_cache[id] = tex
	return tex


# --- Models -----------------------------------------------------------------

func instantiate_model(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "PlaceholderModel"
	var lower := id.to_lower()
	if lower.begins_with("character/player"):
		root.add_child(_make_capsule(0.34, 1.5, Color(0.32, 0.42, 0.5), 0.85))
		root.add_child(_make_nose(Color(0.85, 0.88, 0.92), 1.45))
		root.add_child(_make_box(Vector3(0.18, 0.5, 0.18), Color(0.2, 0.26, 0.32), Vector3(0.25, 0.95, 0.0), "ArmR"))
		root.add_child(_make_box(Vector3(0.18, 0.5, 0.18), Color(0.2, 0.26, 0.32), Vector3(-0.25, 0.95, 0.0), "ArmL"))
	elif lower.begins_with("character/enemy") or lower.begins_with("enemy") or lower.begins_with("hunter"):
		root.add_child(_make_capsule(0.36, 1.55, Color(0.58, 0.3, 0.22), 0.88))
		root.add_child(_make_nose(Color(0.95, 0.75, 0.55), 1.48))
		root.add_child(_make_box(Vector3(0.2, 0.55, 0.2), Color(0.36, 0.2, 0.16), Vector3(0.28, 0.95, 0.0), "ArmR"))
		root.add_child(_make_box(Vector3(0.2, 0.55, 0.2), Color(0.36, 0.2, 0.16), Vector3(-0.28, 0.95, 0.0), "ArmL"))
	elif lower.begins_with("weapon/"):
		var color := Color(0.6, 0.62, 0.66)
		if lower.contains("shard"):
			color = Color(0.25, 0.85, 0.38)
		elif lower.contains("pipe"):
			color = Color(0.22, 0.55, 0.96)
		elif lower.contains("bat"):
			color = Color(0.9, 0.22, 0.18)
		elif lower.contains("bottle") or lower.contains("brick") or lower.contains("yellow"):
			color = Color(0.96, 0.8, 0.22)
		root.add_child(_make_box(Vector3(0.09, 0.1, 0.75), color, Vector3(0.0, 0.0, -0.1), "WeaponBody"))
		# Colored grip band so the weapon class reads at a glance.
		var band_color := _weapon_color_from_id(id)
		root.add_child(_make_box(Vector3(0.13, 0.14, 0.14), band_color, Vector3(0.0, 0.0, 0.18), "WeaponBand"))
	elif lower.begins_with("prop/"):
		var kind := lower.get_slice("/", 1)
		var col := Color(0.36, 0.3, 0.23)
		if kind.contains("barrel"):
			col = Color(0.28, 0.36, 0.44)
		elif kind.contains("pallet"):
			col = Color(0.45, 0.36, 0.22)
		root.add_child(_make_box(Vector3(1.0, 1.0, 1.0), col, Vector3.ZERO, "PropMesh"))
	else:
		root.add_child(_make_box(Vector3(1.0, 1.0, 1.0), _color_from_id(id), Vector3.ZERO, "PlaceholderMesh"))
	return root


func _color_from_id(id: String) -> Color:
	var hash_val := absi(id.hash())
	var hue := float(hash_val % 360) / 360.0
	return Color.from_hsv(hue, 0.45, 0.55)


func _weapon_color_from_id(id: String) -> Color:
	var lower := id.to_lower()
	if lower.contains("shard") or lower.contains("green"):
		return Color(0.22, 0.85, 0.36)
	if lower.contains("pipe") or lower.contains("blue"):
		return Color(0.2, 0.52, 0.95)
	if lower.contains("bat") or lower.contains("red"):
		return Color(0.9, 0.2, 0.16)
	if lower.contains("bottle") or lower.contains("brick") or lower.contains("yellow"):
		return Color(0.96, 0.8, 0.2)
	return Color(0.8, 0.8, 0.8)


func _material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.metallic = 0.05
	_material_cache[key] = mat
	return mat


func _make_capsule(radius: float, height: float, color: Color, center_y: float) -> MeshInstance3D:
	var mesh_key := "capsule_%s_%s" % [radius, height]
	if not _mesh_cache.has(mesh_key):
		var capsule := CapsuleMesh.new()
		capsule.radius = radius
		capsule.height = height
		capsule.radial_segments = 8
		capsule.rings = 4
		_mesh_cache[mesh_key] = capsule
	var node := MeshInstance3D.new()
	node.mesh = _mesh_cache[mesh_key]
	node.material_override = _material(color)
	node.position = Vector3(0.0, center_y, 0.0)
	return node


func _make_nose(color: Color, y: float) -> MeshInstance3D:
	var mesh_key := "nose"
	if not _mesh_cache.has(mesh_key):
		var cone := PrismMesh.new()
		cone.size = Vector3(0.16, 0.22, 0.16)
		_mesh_cache[mesh_key] = cone
	var node := MeshInstance3D.new()
	node.mesh = _mesh_cache[mesh_key]
	node.material_override = _material(color)
	node.position = Vector3(0.0, y, -0.32)
	node.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	return node


func _make_box(size: Vector3, color: Color, pos: Vector3, node_name: String) -> MeshInstance3D:
	var mesh_key := "box_%s_%s_%s" % [size.x, size.y, size.z]
	if not _mesh_cache.has(mesh_key):
		var box := BoxMesh.new()
		box.size = size
		_mesh_cache[mesh_key] = box
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = _mesh_cache[mesh_key]
	node.material_override = _material(color)
	node.position = pos
	return node


# --- Audio synthesis --------------------------------------------------------

func load_audio(id: String) -> AudioStream:
	if _audio_cache.has(id):
		return _audio_cache[id]
	var stream := _synthesize_audio(id)
	_audio_cache[id] = stream
	return stream


func _synthesize_audio(id: String) -> AudioStreamWAV:
	var lower := id.to_lower()
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(id.hash()) + 17
	var duration := 0.16
	var loop := false
	var kind := "tick"
	if lower.contains("footstep") or lower.contains("step"):
		kind = "footstep"
		duration = 0.16
		if lower.contains("gravel"):
			duration = 0.22
		elif lower.contains("metal"):
			duration = 0.2
	elif lower.contains("tap"):
		kind = "tap"
		duration = 0.09
	elif lower.contains("swing"):
		kind = "swing"
		duration = 0.24
	elif lower.contains("exec"):
		kind = "execution"
		duration = 0.65
	elif lower.contains("heartbeat"):
		kind = "heartbeat"
		duration = 0.5
	elif lower.contains("ambient") or lower.contains("drone") or lower.contains("music"):
		kind = "ambient"
		duration = 4.0
		loop = true
	elif lower.contains("whistle"):
		kind = "whistle"
		duration = 0.45
	elif lower.contains("voice") or lower.contains("grunt") or lower.contains("talk"):
		kind = "voice"
		duration = 0.35
	elif lower.contains("pickup"):
		kind = "pickup"
		duration = 0.25
	elif lower.contains("throw") or lower.contains("impact"):
		kind = "impact"
		duration = 0.25
	elif lower.contains("ui") or lower.contains("click"):
		kind = "ui"
		duration = 0.06
	elif lower.contains("hit") or lower.contains("damage") or lower.contains("punch"):
		kind = "hit"
		duration = 0.2
	elif lower.contains("breath"):
		kind = "breath"
		duration = 0.7
	elif lower.contains("shout"):
		kind = "shout"
		duration = 0.55
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise_filter := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var u := float(i) / float(maxi(count - 1, 1))
		var s := 0.0
		match kind:
			"footstep":
				var noise := rng.randf_range(-1.0, 1.0)
				var base_hz := 85.0
				if lower.contains("carpet"):
					base_hz = 55.0
					noise *= 0.35
				elif lower.contains("gravel"):
					base_hz = 120.0
					noise *= 1.25
				elif lower.contains("metal"):
					base_hz = 170.0
					noise *= 0.9
				elif lower.contains("wood"):
					base_hz = 105.0
					noise *= 0.7
				else:
					base_hz = 95.0
					noise *= 0.8
				var env := exp(-u * 7.0) * minf(u * 80.0, 1.0)
				s = (sin(TAU * base_hz * t) * 0.6 + noise * 0.55) * env * 0.38
			"tap":
				var env2 := exp(-u * 11.0)
				s = (sin(TAU * 420.0 * t) * 0.5 + sin(TAU * 930.0 * t) * 0.25 + rng.randf_range(-1.0, 1.0) * 0.25) * env2 * 0.45
			"swing":
				var env3 := sin(PI * u)
				noise_filter = lerpf(noise_filter, rng.randf_range(-1.0, 1.0), 0.35)
				s = noise_filter * env3 * 0.35
			"execution":
				var env4 := exp(-u * 3.2) * minf(u * 30.0, 1.0)
				var meat := sin(TAU * (70.0 - 25.0 * u) * t) * 0.9
				var crunch := noise_filter * 0.7
				var band := 0.5 + 0.5 * sin(TAU * 9.0 * t)
				s = (meat + crunch * band) * env4 * 0.5
			"heartbeat":
				var beat := 0.0
				if t < 0.13:
					beat = sin(TAU * 54.0 * t) * exp(-t * 22.0)
				elif t > 0.2 and t < 0.34:
					beat = sin(TAU * 48.0 * (t - 0.2)) * exp(-(t - 0.2) * 20.0) * 0.75
				s = beat * 0.75
			"ambient":
				noise_filter = lerpf(noise_filter, rng.randf_range(-1.0, 1.0), 0.012)
				var drift := 0.5 + 0.5 * sin(TAU * 0.125 * t)
				var drone := sin(TAU * 48.0 * t) * 0.25 + sin(TAU * 72.5 * t) * 0.12
				s = (drone + noise_filter * 0.35) * (0.22 + 0.12 * drift)
			"whistle":
				var freq := 760.0 + 260.0 * sin(PI * u)
				var env5 := sin(PI * u)
				s = (sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 2.0 * t) * 0.08) * env5 * 0.35
			"voice":
				var env6 := sin(PI * u) * (0.7 + 0.3 * sin(TAU * 13.0 * t))
				noise_filter = lerpf(noise_filter, rng.randf_range(-1.0, 1.0), 0.2)
				s = (sin(TAU * 128.0 * t) * 0.6 + noise_filter * 0.35) * env6 * 0.4
			"shout":
				var env7 := exp(-u * 2.2) * minf(u * 40.0, 1.0)
				s = (sin(TAU * 210.0 * t) * 0.45 + sin(TAU * 315.0 * t) * 0.25 + noise_filter * 0.15) * env7 * 0.45
			"pickup":
				var env8 := exp(-u * 4.0)
				s = (sin(TAU * 660.0 * t) + sin(TAU * 990.0 * t) * 0.5) * env8 * 0.22
			"impact":
				var env9 := exp(-u * 8.0)
				s = (sin(TAU * 150.0 * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.5) * env9 * 0.42
			"ui":
				s = sin(TAU * 520.0 * t) * exp(-u * 8.0) * 0.25
			"hit":
				var env10 := exp(-u * 7.0)
				noise_filter = lerpf(noise_filter, rng.randf_range(-1.0, 1.0), 0.4)
				s = (sin(TAU * 92.0 * t) * 0.7 + noise_filter * 0.6) * env10 * 0.42
			"breath":
				var env11 := sin(PI * u)
				noise_filter = lerpf(noise_filter, rng.randf_range(-1.0, 1.0), 0.06)
				s = noise_filter * env11 * 0.22
			_:
				s = sin(TAU * 440.0 * t) * exp(-u * 6.0) * 0.2
		# Soft fade at loop edges for ambient.
		if loop:
			var fade := minf(minf(u, 1.0 - u) * 40.0, 1.0)
			s *= fade
		samples[i] = clampf(s, -1.0, 1.0)
	return _make_wav(samples, loop)


func _make_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


# --- Levels / video ---------------------------------------------------------

func load_level(id: String) -> Dictionary:
	# Bundled sample level is our own content and may be used by the placeholder provider.
	if id == "level/sample" or id == "level/sample_cannery":
		var path := "res://content/levels/sample_cannery.json"
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) == TYPE_DICTIONARY:
				return parsed
	push_warning("PlaceholderProvider has no level for '%s'." % id)
	return {}


func load_video(_id: String) -> VideoStream:
	return null
