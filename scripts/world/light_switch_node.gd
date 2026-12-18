class_name LightSwitchNode
extends Node3D
## Wall/power switch that toggles a shadow zone linked through shadow_field.
## When the zone is enabled (dark), the switch glows amber; flipping exposes it.

var world = null
var switch_id: String = ""
var zone_id: String = ""

var _panel_mat: StandardMaterial3D = null
var _label: Label3D = null


func setup(world_node, data: Dictionary) -> void:
	world = world_node
	switch_id = str(data.get("id", "switch"))
	zone_id = str(data.get("zone", ""))
	if zone_id == "" and world != null and world.shadow_field != null:
		zone_id = world.shadow_field.zone_for_switch(switch_id)
	var pos := LevelBlueprint.vec3(data.get("position", [0.0, 1.1, 0.0]), Vector3(0.0, 1.1, 0.0))
	global_position = pos
	name = "Switch_%s" % switch_id
	_build_visual(maxf(pos.y, 0.2))
	refresh()


func _build_visual(stand_height: float) -> void:
	# Pole from floor up to the switch.
	var pole := MeshInstance3D.new()
	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.09, stand_height, 0.09)
	pole.mesh = pole_mesh
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.27)
	pole.material_override = pole_mat
	pole.position = Vector3(0.0, -stand_height * 0.5, 0.0)
	add_child(pole)

	_panel_mat = StandardMaterial3D.new()
	_panel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_panel_mat.albedo_color = Color(0.95, 0.7, 0.15)
	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.34, 0.42, 0.16)
	panel.mesh = panel_mesh
	panel.material_override = _panel_mat
	add_child(panel)

	var lever := MeshInstance3D.new()
	var lever_mesh := BoxMesh.new()
	lever_mesh.size = Vector3(0.1, 0.16, 0.1)
	lever.mesh = lever_mesh
	var lever_mat := StandardMaterial3D.new()
	lever_mat.albedo_color = Color(0.08, 0.09, 0.1)
	lever.material_override = lever_mat
	lever.position = Vector3(0.0, -0.04, 0.12)
	add_child(lever)

	_label = Label3D.new()
	_label.text = "LIGHTS"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	_label.pixel_size = 0.004
	_label.outline_size = 6
	_label.modulate = Color(0.95, 0.93, 0.85)
	_label.position = Vector3(0.0, 0.42, 0.0)
	add_child(_label)


func refresh() -> void:
	if _panel_mat == null:
		return
	var zone_enabled := false
	if world != null and world.shadow_field != null:
		zone_enabled = world.shadow_field.is_zone_enabled(zone_id)
		if not zone_enabled and zone_id == "":
			zone_enabled = world.shadow_field.is_zone_enabled(world.shadow_field.zone_for_switch(switch_id))
	# Amber = dark zone active; pale mint = lights on (shadow zone disabled).
	_panel_mat.albedo_color = Color(0.96, 0.68, 0.14) if zone_enabled else Color(0.66, 0.9, 0.8)
