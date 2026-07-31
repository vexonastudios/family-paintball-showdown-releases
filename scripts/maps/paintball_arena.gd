class_name PaintballArena
extends Node3D
## Shared low-cost arena contract and geometry helpers. Imported models are visual
## shells; simple primitive collision remains authoritative and deterministic.

@export var arena_half_width: float = 16.0
@export var arena_half_depth: float = 14.0
@export var team_spawn_depth: float = 11.15

var _materials: Dictionary = {}

@onready var geometry: Node3D = $Geometry
@onready var scenery: Node3D = $Scenery
@onready var player_spawn: Marker3D = $PlayerSpawn


func _ready() -> void:
	build_arena()


func build_arena() -> void:
	pass


func get_player_spawn_transform() -> Transform3D:
	return player_spawn.global_transform


func get_match_spawn_transform(team: String, team_index: int, mode: String) -> Transform3D:
	if mode == PaintballMatchConfig.MODE_TEAM:
		var lane_index := posmod(team_index, 6)
		var row := int(team_index / 6)
		var x_spacing := minf(4.0, (arena_half_width * 1.55) / 5.0)
		var x := (float(lane_index) - 2.5) * x_spacing
		var south_side := team.to_lower() == PaintballLobbyRoster.TEAM_RED.to_lower()
		var z := team_spawn_depth - float(row) * 2.3 if south_side else -team_spawn_depth + float(row) * 2.3
		var yaw := 0.0 if south_side else PI
		return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.05, z))
	var edge_x := arena_half_width - 2.2
	var edge_z := arena_half_depth - 2.2
	var ffa_positions: Array[Vector3] = [
		Vector3(-edge_x, 0.05, edge_z), Vector3(-edge_x * 0.5, 0.05, edge_z),
		Vector3(0.0, 0.05, edge_z), Vector3(edge_x * 0.5, 0.05, edge_z),
		Vector3(edge_x, 0.05, edge_z), Vector3(edge_x, 0.05, edge_z * 0.25),
		Vector3(edge_x, 0.05, -edge_z), Vector3(edge_x * 0.4, 0.05, -edge_z),
		Vector3(-edge_x * 0.4, 0.05, -edge_z), Vector3(-edge_x, 0.05, -edge_z),
		Vector3(-edge_x, 0.05, -edge_z * 0.25), Vector3(edge_x, 0.05, -edge_z * 0.25),
	]
	var position := ffa_positions[posmod(team_index, ffa_positions.size())]
	var yaw := atan2(-position.x, -position.z)
	return Transform3D(Basis(Vector3.UP, yaw), position)


func create_box(
		item_name: String,
		item_position: Vector3,
		size: Vector3,
		color: Color,
		item_rotation: Vector3 = Vector3.ZERO,
		metallic: float = 0.0
	) -> StaticBody3D:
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
	box_mesh.material = material_for(color, metallic)
	mesh_instance.mesh = box_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


func create_visual_box(
		item_name: String,
		item_position: Vector3,
		size: Vector3,
		color: Color,
		item_rotation: Vector3 = Vector3.ZERO
	) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = item_name
	mesh_instance.position = item_position
	mesh_instance.rotation = item_rotation
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material_for(color)
	mesh_instance.mesh = box_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(mesh_instance)
	return mesh_instance


func create_cylinder(
		item_name: String,
		item_position: Vector3,
		radius: float,
		height: float,
		color: Color,
		item_rotation: Vector3 = Vector3.ZERO
	) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.rotation = item_rotation
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var cylinder_mesh := CylinderMesh.new()
	cylinder_mesh.top_radius = radius
	cylinder_mesh.bottom_radius = radius
	cylinder_mesh.height = height
	cylinder_mesh.radial_segments = 12
	cylinder_mesh.material = material_for(color)
	mesh_instance.mesh = cylinder_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	body.add_child(collision)
	return body


func create_capsule_bunker(
		item_name: String,
		item_position: Vector3,
		radius: float,
		height: float,
		color: Color,
		item_rotation: Vector3 = Vector3.ZERO
	) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.rotation = item_rotation
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = radius
	capsule_mesh.height = maxf(height, radius * 2.0)
	capsule_mesh.radial_segments = 12
	capsule_mesh.rings = 4
	capsule_mesh.material = material_for(color)
	mesh_instance.mesh = capsule_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(height, radius * 2.0)
	collision.shape = shape
	body.add_child(collision)
	return body


func create_cone_bunker(
		item_name: String,
		item_position: Vector3,
		radius: float,
		height: float,
		color: Color
	) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = radius * 0.14
	cone_mesh.bottom_radius = radius
	cone_mesh.height = height
	cone_mesh.radial_segments = 12
	cone_mesh.material = material_for(color)
	mesh_instance.mesh = cone_mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius * 0.74
	shape.height = height
	collision.shape = shape
	body.add_child(collision)
	return body


func create_model_prop(
		item_name: String,
		model_path: String,
		item_position: Vector3,
		item_scale: Vector3 = Vector3.ONE,
		item_rotation: Vector3 = Vector3.ZERO,
		visibility_end: float = 75.0
	) -> Node3D:
	var holder := Node3D.new()
	holder.name = item_name
	holder.position = item_position
	holder.rotation = item_rotation
	scenery.add_child(holder)
	var model := _instantiate_model(model_path)
	if model == null:
		return holder
	model.scale = item_scale
	holder.add_child(model)
	_configure_model(model, visibility_end)
	return holder


func create_model_cover(
		item_name: String,
		model_path: String,
		item_position: Vector3,
		item_scale: Vector3,
		collision_size: Vector3,
		item_rotation: Vector3 = Vector3.ZERO
	) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.rotation = item_rotation
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var model := _instantiate_model(model_path)
	if model != null:
		model.scale = item_scale
		body.add_child(model)
		_configure_model(model, 60.0)
	var collision := CollisionShape3D.new()
	collision.position.y = collision_size.y * 0.5
	var shape := BoxShape3D.new()
	shape.size = collision_size
	collision.shape = shape
	body.add_child(collision)
	return body


func create_label(item_name: String, item_position: Vector3, text: String, color: Color) -> Label3D:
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
	label.visibility_range_end = 48.0
	scenery.add_child(label)
	return label


func material_for(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%.2f" % [color.to_html(false), metallic]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82 if metallic <= 0.0 else 0.48
	material.metallic = metallic
	_materials[key] = material
	return material


func _instantiate_model(model_path: String) -> Node3D:
	var packed := load(model_path) as PackedScene
	if packed == null:
		push_warning("Arena model could not be loaded: %s" % model_path)
		return null
	return packed.instantiate() as Node3D


func _configure_model(model: Node, visibility_end: float) -> void:
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.visibility_range_end = visibility_end
		mesh_instance.lod_bias = 0.85
