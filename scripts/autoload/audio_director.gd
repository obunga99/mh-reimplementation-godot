extends Node
## AudioDirector autoload: bus setup, pooled 3D positional playback with occlusion,
## 2D UI/feedback playback, and music/ambient channels. No per-frame allocations.

const BUS_LAYOUT := {
	"Music": "Master",
	"Ambient": "Master",
	"SFX": "Master",
	"Video": "Master",
	"UI": "Master",
}
const POOL_3D_SIZE := 20
const POOL_2D_SIZE := 6

var _pool_3d: Array = []
var _pool_2d: Array = []
var _next_3d: int = 0
var _next_2d: int = 0
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _current_music: String = ""
var _current_ambient: String = ""
var _volume_applied: bool = false


func _ready() -> void:
	_ensure_buses()
	_build_pools()
	apply_volumes()
	if has_node("/root/SaveManager"):
		SaveManager.settings_changed.connect(apply_volumes)


func _ensure_buses() -> void:
	for bus_name in BUS_LAYOUT.keys():
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, BUS_LAYOUT[bus_name])


func _build_pools() -> void:
	for i in POOL_3D_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 4.0
		p.max_distance = 42.0
		p.max_db = 0.0
		p.panning_strength = 1.0
		add_child(p)
		_pool_3d.append(p)
	for i in POOL_2D_SIZE:
		var p2 := AudioStreamPlayer.new()
		p2.bus = "UI"
		add_child(p2)
		_pool_2d.append(p2)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Ambient"
	add_child(_ambient_player)


func apply_volumes() -> void:
	if not has_node("/root/SaveManager"):
		return
	var s = SaveManager.settings
	_set_bus_linear("Master", float(s.get("master_volume", 1.0)))
	_set_bus_linear("Music", float(s.get("music_volume", 0.8)))
	_set_bus_linear("Ambient", float(s.get("ambient_volume", 0.75)))
	_set_bus_linear("SFX", float(s.get("sfx_volume", 1.0)))
	_set_bus_linear("UI", float(s.get("sfx_volume", 1.0)))
	_set_bus_linear("Video", float(s.get("video_volume", 0.9)))


func _set_bus_linear(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.001)
	if clamped > 0.001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))


func _next_3d_player() -> AudioStreamPlayer3D:
	for i in _pool_3d.size():
		var idx := (_next_3d + i) % _pool_3d.size()
		var p: AudioStreamPlayer3D = _pool_3d[idx]
		if not p.playing:
			_next_3d = (idx + 1) % _pool_3d.size()
			return p
	var fallback: AudioStreamPlayer3D = _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	return fallback


func _next_2d_player() -> AudioStreamPlayer:
	for i in _pool_2d.size():
		var idx := (_next_2d + i) % _pool_2d.size()
		var p: AudioStreamPlayer = _pool_2d[idx]
		if not p.playing:
			_next_2d = (idx + 1) % _pool_2d.size()
			return p
	var fallback: AudioStreamPlayer = _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _pool_2d.size()
	return fallback


func _wall_attenuation(from: Vector3, to: Vector3) -> float:
	# One raycast per sound event (not per frame). Wall hits lower volume.
	if not is_inside_tree():
		return 0.0
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 0.0
	var world: World3D = cam.get_world_3d()
	if world == null:
		return 0.0
	var space := world.direct_space_state
	if space == null:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	var occ := SoundRules.occlusion_factor(1, Tuning.section("hearing"))
	return 20.0 * log(maxf(occ, 0.05)) / log(10.0)


func play_3d(asset_id: String, world_pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, max_distance: float = 38.0, bus: String = "SFX", occlude: bool = true) -> void:
	if not is_inside_tree():
		return
	var stream := AssetProvider.load_audio(asset_id)
	if stream == null:
		return
	var p := _next_3d_player()
	p.stream = stream
	p.position = world_pos
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.max_distance = max_distance
	p.bus = bus
	var final_db := volume_db
	if occlude:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			final_db += _wall_attenuation(cam.global_position, world_pos + Vector3(0.0, 1.0, 0.0))
	p.volume_db = final_db
	p.play()


func play_2d(asset_id: String, volume_db: float = 0.0, pitch: float = 1.0, bus: String = "UI") -> void:
	if not is_inside_tree():
		return
	var stream := AssetProvider.load_audio(asset_id)
	if stream == null:
		return
	var p := _next_2d_player()
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.volume_db = volume_db
	p.bus = bus
	p.play()


func play_music(asset_id: String) -> void:
	if _current_music == asset_id and _music_player.playing:
		return
	_current_music = asset_id
	var stream := AssetProvider.load_audio(asset_id)
	if stream == null:
		return
	_music_player.stream = stream
	_music_player.volume_db = -4.0
	_music_player.play()


func stop_music() -> void:
	_current_music = ""
	_music_player.stop()


func play_ambient(asset_id: String) -> void:
	if _current_ambient == asset_id and _ambient_player.playing:
		return
	_current_ambient = asset_id
	var stream := AssetProvider.load_audio(asset_id)
	if stream == null:
		return
	_ambient_player.stream = stream
	_ambient_player.volume_db = -6.0
	_ambient_player.play()


func stop_ambient() -> void:
	_current_ambient = ""
	_ambient_player.stop()


func stop_all_gameplay() -> void:
	for p in _pool_3d:
		p.stop()
	stop_ambient()
