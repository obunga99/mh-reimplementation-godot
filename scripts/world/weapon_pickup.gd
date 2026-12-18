class_name WeaponPickup
extends Node3D
## A weapon lying in the world. Color-coded pad shows the weapon class:
## green = silent, blue = versatile, red = loud, yellow = lure/throwable.

const CLASS_COLORS := {
	"green": Color(0.24, 0.86, 0.4),
	"blue": Color(0.24, 0.56, 0.96),
	"red": Color(0.94, 0.26, 0.2),
	"yellow": Color(0.96, 0.8, 0.24),
}

var world = null
var pickup_id: String = ""
var weapon_id: String = ""
var display_name: String = ""
var uses: int = 1
var disabled_timer: float = 0.0

var _visual: Node3D = null
var _pad_mat: StandardMaterial3D = null
var _bob_phase: float = 0.0
var _base_y: float = 0.75


func setup(world_node, data: Dictionary, pos_override = null) -> void:
	world = world_node
	pickup_id = str(data.get("id", "pickup_%s" % str(data.get("weapon", "item"))))
	weapon_id = str(data.get("weapon", ""))
	var def := Tuning.weapon_definition(weapon_id)
	display_name = str(def.get("display_name", weapon_id.capitalize()))
	uses = maxi(int(data.get("uses", def.get("uses", 1))), 1)
	var raw_pos = pos_override if pos_override != null else data.get("position", [0.0, 0.75, 0.0])
	var pos := LevelBlueprint.vec3(raw_pos, Vector3(0.0, 0.75, 0.0))
	_base_y = pos.y
	name = "Pickup_%s" % pickup_id
	global_position = pos
	_bob_phase = float(absi(pickup_id.hash()) % 628) / 100.0
	_build_visual(str(def.get("color", "blue")), pos.y)


func _build_visual(class_color: String, floor_offset_y: float) -> void:
	_visual = AssetProvider.instantiate_model("weapon/%s" % weapon_id)
	if _visual != null:
		_visual.scale = Vector3(1.25, 1.25, 1.25)
		add_child(_visual)

	# Floor pad colored by weapon class so pickups read at a glance.
	var col: Color = CLASS_COLORS.get(class_color, Color(0.7, 0.7, 0.75))
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pad_mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.34
	cyl.height = 0.02
	cyl.radial_segments = 18
	pad.mesh = cyl
	pad.material_override = _pad_mat
	pad.position = Vector3(0.0, 0.035 - floor_offset_y, 0.0)
	add_child(pad)

	var label := Label3D.new()
	label.text = display_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.0042
	label.outline_size = 8
	label.modulate = Color(col.r, col.g, col.b).lightened(0.35)
	label.position = Vector3(0.0, 0.52, 0.0)
	add_child(label)


func _process(dt: float) -> void:
	# Cosmetic only: bobbing/spin never feeds simulation.
	if world == null or not world.is_playing():
		return
	_bob_phase += dt
	if _visual != null:
		_visual.rotation.y += dt * 1.3
	position.y = _base_y + 0.045 * sin(_bob_phase * 2.4)
	if disabled_timer > 0.0:
		disabled_timer = maxf(0.0, disabled_timer - dt)
	if _pad_mat != null:
		_pad_mat.albedo_color.a = 0.25 if disabled_timer > 0.0 else 0.55
