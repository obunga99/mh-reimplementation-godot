class_name ThrownObject
extends Node3D
## Distraction projectile (bottle / brick). Flies a short arc and makes noise on impact.

var world = null
var weapon_id: String = ""
var noise_radius: float = 10.0

var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _t: float = 0.0
var _duration: float = 0.6
var _landed: bool = false
var _linger: float = 2.2
var _visual: Node3D = null


func setup(world_node, from: Vector3, to: Vector3, p_weapon_id: String, p_noise_radius: float) -> void:
	world = world_node
	weapon_id = p_weapon_id
	noise_radius = p_noise_radius
	_from = from
	_to = to
	name = "Thrown_%s" % weapon_id
	var speed := maxf(float(Tuning.value("player.throw.flight_speed", 13.0)), 1.0)
	_duration = clampf(_from.distance_to(_to) / speed, 0.22, 1.6)
	global_position = _from
	_visual = AssetProvider.instantiate_model("weapon/%s" % weapon_id)
	if _visual != null:
		_visual.scale = Vector3(0.8, 0.8, 0.8)
		add_child(_visual)


func _physics_process(dt: float) -> void:
	if world == null:
		return
	if not world.is_playing():
		return
	if not _landed:
		_t += dt
		var u := clampf(_t / _duration, 0.0, 1.0)
		var p := _from.lerp(_to, u)
		var dist := _from.distance_to(_to)
		p.y += sin(u * PI) * (0.6 + dist * 0.055)
		global_position = p
		if _visual != null:
			_visual.rotation.x += dt * 11.0
			_visual.rotation.z += dt * 6.5
		if u >= 1.0:
			_land()
		return
	_linger -= dt
	if _linger <= 0.0:
		queue_free()


func _land() -> void:
	_landed = true
	global_position = Vector3(_to.x, maxf(_to.y, 0.07), _to.z)
	if _visual != null:
		_visual.rotation = Vector3(0.0, 0.0, PI * 0.5)
	AudioDirector.play_3d("audio/throw/impact", global_position, 0.0, 1.0, 32.0)
	world.emit_noise(global_position, noise_radius, "throw_impact", self)
