class_name BodyUnit
extends Node3D
## A dead hunter left in the world. Other hunters can spot it and investigate.
## Dragging is handled by the player controller through set_dragged().

var world = null
var hunter_id: String = ""
var display_name: String = ""
var cause: String = "combat"
var tier: int = -1
var discovered: bool = false
var being_dragged: bool = false

var _gore_root: Node3D = null


func setup(world_node, p_hunter_id: String, p_display_name: String, p_cause: String, p_tier: int, pos: Vector3, yaw: float) -> void:
	world = world_node
	hunter_id = p_hunter_id
	display_name = p_display_name
	cause = p_cause
	tier = p_tier
	name = "Body_%s" % hunter_id
	global_position = Vector3(pos.x, maxf(pos.y, 0.02), pos.z)
	rotation.y = yaw + 0.35
	_build_visual()
	_build_gore()


func _build_visual() -> void:
	var model := AssetProvider.instantiate_model("character/enemy/body")
	if model == null:
		return
	model.rotation.z = deg_to_rad(86.0)
	model.position = Vector3(0.0, 0.24, 0.0)
	add_child(model)


func _build_gore() -> void:
	var gore := str(SaveManager.setting("gore", "full"))
	if gore == "off":
		return
	_gore_root = Node3D.new()
	_gore_root.name = "Gore"
	add_child(_gore_root)
	var pool_radius := 0.34
	var bits := 0
	if gore == "full":
		pool_radius = 0.46 + 0.12 * float(maxi(tier + 1, 0) if cause == "execution" else 1)
		bits = 2 + maxi(tier + 1, 0) * 2 if cause == "execution" else 2
	else:
		pool_radius = 0.26
		bits = 0
	# Pool disc (unshaded, decal-like).
	var pool := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = pool_radius
	cyl.bottom_radius = pool_radius * 0.92
	cyl.height = 0.025
	cyl.radial_segments = 14
	pool.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.26, 0.015, 0.02, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool.material_override = mat
	pool.position = Vector3(0.0, 0.012, 0.0)
	_gore_root.add_child(pool)
	if bits <= 0:
		return
	var bit_mesh := BoxMesh.new()
	bit_mesh.size = Vector3(0.1, 0.05, 0.14)
	for i in bits:
		var ang := float(i) * 2.399963
		var r := pool_radius * (0.65 + 0.28 * float(i % 3))
		var bit := MeshInstance3D.new()
		bit.mesh = bit_mesh
		bit.material_override = mat
		bit.position = Vector3(cos(ang) * r, 0.03, sin(ang) * r)
		bit.rotation.y = ang * 1.7
		_gore_root.add_child(bit)


func set_dragged(dragged: bool) -> void:
	being_dragged = dragged
	if _gore_root != null and is_instance_valid(_gore_root):
		_gore_root.visible = not dragged
