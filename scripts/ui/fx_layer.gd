class_name FxLayer
extends CanvasLayer
## Full-screen camcorder post-processing layer. Reads FX toggles/intensities from
## SaveManager settings, player health and damage events. Purely cosmetic.

var world: GameWorld = null

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _damage_flash: float = 0.0
var _fade: float = 0.0
var _fx_grain_enabled: bool = true
var _fx_scanlines_enabled: bool = true
var _fx_static_enabled: bool = true


func _ready() -> void:
	layer = 2
	_rect = ColorRect.new()
	_rect.name = "FxRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/tv_fx.gdshader")
	_rect.material = _mat
	add_child(_rect)
	SaveManager.settings_changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	_fx_grain_enabled = bool(SaveManager.setting("fx_grain", true))
	_fx_scanlines_enabled = bool(SaveManager.setting("fx_scanlines", true))
	_fx_static_enabled = bool(SaveManager.setting("fx_static", true))
	if _mat == null:
		return
	_mat.set_shader_parameter("grain", float(SaveManager.setting("grain", 0.35)) if _fx_grain_enabled else 0.0)
	_mat.set_shader_parameter("scanlines", float(SaveManager.setting("scanlines", 0.22)) if _fx_scanlines_enabled else 0.0)
	_mat.set_shader_parameter("static_amount", float(SaveManager.setting("static", 0.06)) if _fx_static_enabled else 0.0)


func bind_world(world_node: GameWorld) -> void:
	if world != null and is_instance_valid(world) and world.damage_taken.is_connected(_on_damage):
		world.damage_taken.disconnect(_on_damage)
	world = world_node
	_damage_flash = 0.0
	_fade = 0.0
	if world != null:
		world.damage_taken.connect(_on_damage)


func _on_damage(amount: float) -> void:
	_damage_flash = clampf(_damage_flash + clampf(amount / 26.0, 0.25, 0.85), 0.0, 1.0)


func _process(dt: float) -> void:
	if _mat == null:
		return
	_damage_flash = maxf(0.0, _damage_flash - dt * 2.4)

	var low := 0.0
	var fade_target := 0.0
	if world != null and is_instance_valid(world) and world.player != null and is_instance_valid(world.player):
		var pl := world.player
		var threshold := maxf(float(Tuning.value("fx.low_health_threshold", 0.35)), 0.01)
		var ratio := pl.health_fraction()
		low = clampf((threshold - ratio) / threshold, 0.0, 1.0)
		if bool(pl.is_alive()):
			# Heartbeat visual pulses subtly with the remaining health.
			low *= 0.82 + 0.18 * sin(float(Time.get_ticks_msec()) * 0.006)
		if str(SaveManager.setting("gore", "full")) == "off":
			if (pl.is_executing() or world.execution_active) and bool(pl.is_alive()):
				fade_target = 1.0
	var rate := 3.4 if fade_target > _fade else 2.2
	_fade = move_toward(_fade, fade_target, dt * rate)

	_mat.set_shader_parameter("low_health", low)
	_mat.set_shader_parameter("damage_flash", _damage_flash)
	_mat.set_shader_parameter("fade_black", _fade)
