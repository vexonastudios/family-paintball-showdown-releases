class_name PracticeArena
extends Node3D
## Builds a compact, bright training yard from primitive meshes and matching simple
## collision shapes. Every visual can later be replaced while keeping spawn/target
## contracts intact.

var _materials: Dictionary = {}

@onready var geometry: Node3D = $Geometry
@onready var player_spawn: Marker3D = $PlayerSpawn


func _ready() -> void:
	_build_floor_and_bounds()
	_build_cover()
	_build_signs()


func get_player_spawn_transform() -> Transform3D:
	return player_spawn.global_transform


func get_match_spawn_transform(team: String, team_index: int, mode: String) -> Transform3D:
	## Spawn contracts stay in the map script so replacing this placeholder arena
	## later does not require changing match or networking code.
	if mode == "team":
		var lane_index := posmod(team_index, 6)
		var row := int(team_index / 6)
		var x := (float(lane_index) - 2.5) * 4.0
		var south_side := team.to_lower() == "red"
		var z := 11.15 - float(row) * 2.3 if south_side else -11.15 + float(row) * 2.3
		var yaw := 0.0 if south_side else PI
		return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.05, z))
	var ffa_positions: Array[Vector3] = [
		Vector3(-12.8, 0.05, 10.7), Vector3(-7.0, 0.05, 11.3),
		Vector3(0.0, 0.05, 11.3), Vector3(7.0, 0.05, 11.3),
		Vector3(12.8, 0.05, 10.7), Vector3(13.7, 0.05, 2.7),
		Vector3(12.8, 0.05, -10.7), Vector3(5.0, 0.05, -11.6),
		Vector3(-5.0, 0.05, -11.6), Vector3(-12.8, 0.05, -10.7),
		Vector3(-13.7, 0.05, -2.7), Vector3(13.7, 0.05, -3.2),
	]
	var position := ffa_positions[posmod(team_index, ffa_positions.size())]
	var yaw := atan2(-position.x, -position.z)
	return Transform3D(Basis(Vector3.UP, yaw), position)


func _build_floor_and_bounds() -> void:
	_create_box("Floor", Vector3(0.0, -0.35, 0.0), Vector3(32.0, 0.7, 28.0), Color("78b95b"))
	_create_box("NorthFence", Vector3(0.0, 1.25, -14.2), Vector3(32.6, 2.5, 0.4), Color("4b78a8"))
	_create_box("SouthFence", Vector3(0.0, 1.25, 14.2), Vector3(32.6, 2.5, 0.4), Color("4b78a8"))
	_create_box("WestFence", Vector3(-16.2, 1.25, 0.0), Vector3(0.4, 2.5, 28.0), Color("4b78a8"))
	_create_box("EastFence", Vector3(16.2, 1.25, 0.0), Vector3(0.4, 2.5, 28.0), Color("4b78a8"))
	_create_box("SpawnBackstop", Vector3(0.0, 1.15, 13.0), Vector3(7.5, 2.3, 0.55), Color("35c3d8"))


func _build_cover() -> void:
	# Central lane stays clear for the first practice target.
	_create_box("LeftFort", Vector3(-10.8, 1.4, -7.8), Vector3(4.5, 2.8, 3.8), Color("f39c4a"))
	_create_box("LeftFortWindow", Vector3(-10.8, 3.0, -7.8), Vector3(3.0, 0.35, 3.2), Color("ffd166"))
	_create_box("RightFort", Vector3(10.8, 1.4, -7.8), Vector3(4.5, 2.8, 3.8), Color("8c71d9"))
	_create_box("RightFortWindow", Vector3(10.8, 3.0, -7.8), Vector3(3.0, 0.35, 3.2), Color("c7a9ff"))

	_create_box("LeftLowWall", Vector3(-5.0, 0.75, 5.4), Vector3(4.6, 1.5, 0.55), Color("ffd166"), Vector3(0.0, 0.18, 0.0))
	_create_box("RightLowWall", Vector3(5.2, 0.75, 4.7), Vector3(4.6, 1.5, 0.55), Color("ff6b7a"), Vector3(0.0, -0.2, 0.0))
	_create_box("CenterChevronLeft", Vector3(-3.0, 1.0, -2.0), Vector3(4.2, 2.0, 0.5), Color("42c8a5"), Vector3(0.0, 0.58, 0.0))
	_create_box("CenterChevronRight", Vector3(3.0, 1.0, -2.0), Vector3(4.2, 2.0, 0.5), Color("42c8a5"), Vector3(0.0, -0.58, 0.0))

	_create_box("HayLeftA", Vector3(-12.5, 0.55, 6.3), Vector3(2.1, 1.1, 1.3), Color("efc75e"))
	_create_box("HayLeftB", Vector3(-10.5, 0.55, 6.3), Vector3(1.7, 1.1, 1.3), Color("f5d87c"))
	_create_box("HayRightA", Vector3(11.8, 0.55, 5.5), Vector3(2.1, 1.1, 1.3), Color("efc75e"))
	_create_box("HayRightB", Vector3(10.0, 1.45, 5.5), Vector3(2.0, 0.75, 1.2), Color("f5d87c"))

	_create_cylinder("BlueBarrelA", Vector3(-7.5, 0.7, 0.8), 0.62, 1.4, Color("2e9bf0"))
	_create_cylinder("BlueBarrelB", Vector3(-6.35, 0.7, 0.5), 0.62, 1.4, Color("32b9f2"))
	_create_cylinder("RedBarrelA", Vector3(7.6, 0.7, 0.2), 0.62, 1.4, Color("ef5b6c"))
	_create_cylinder("RedBarrelB", Vector3(6.45, 0.7, 0.55), 0.62, 1.4, Color("ff7c65"))

	_create_box("LeftRamp", Vector3(-12.2, 0.5, -1.7), Vector3(4.0, 0.45, 2.4), Color("70d6a7"), Vector3(0.0, 0.0, -0.18))
	_create_box("RightRamp", Vector3(12.2, 0.5, -1.7), Vector3(4.0, 0.45, 2.4), Color("70d6a7"), Vector3(0.0, 0.0, 0.18))


func _build_signs() -> void:
	_create_label("WelcomeSign", Vector3(0.0, 2.7, 12.7), "PAINTBALL PRACTICE", Color("fff3bd"))
	_create_label("LeftLaneSign", Vector3(-12.0, 2.5, 10.0), "LEFT LANE", Color("d8f3ff"))
	_create_label("RightLaneSign", Vector3(12.0, 2.5, 10.0), "RIGHT LANE", Color("ffe0e5"))
	_create_label("RedSpawnSign", Vector3(-13.7, 2.2, 12.9), "RED START", Color("ffb1bb"))
	_create_label("BlueSpawnSign", Vector3(13.7, 2.2, -12.9), "BLUE START", Color("b9e8ff"))


func _create_box(
		item_name: String,
		item_position: Vector3,
		size: Vector3,
		color: Color,
		item_rotation: Vector3 = Vector3.ZERO
	) -> void:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.rotation = item_rotation
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = _material_for(color)
	mesh_instance.mesh = box_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)


func _create_cylinder(
		item_name: String,
		item_position: Vector3,
		radius: float,
		height: float,
		color: Color
	) -> void:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var cylinder_mesh := CylinderMesh.new()
	cylinder_mesh.top_radius = radius
	cylinder_mesh.bottom_radius = radius
	cylinder_mesh.height = height
	cylinder_mesh.radial_segments = 10
	cylinder_mesh.material = _material_for(color)
	mesh_instance.mesh = cylinder_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	body.add_child(collision)


func _create_label(item_name: String, item_position: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.name = item_name
	label.position = item_position
	label.text = text
	label.font_size = 34
	label.outline_size = 10
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.fixed_size = false
	label.pixel_size = 0.009
	geometry.add_child(label)


func _material_for(color: Color) -> StandardMaterial3D:
	var key := color.to_html(false)
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	_materials[key] = material
	return material
