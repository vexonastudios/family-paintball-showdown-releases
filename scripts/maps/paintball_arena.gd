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
	if PaintballMatchConfig.is_team_mode(mode):
		var lane_index := posmod(team_index, 6)
		var row := int(team_index / 6)
		# A six-player side should not materialize in one tight clump. On the
		# family-scale maps this spreads each team across its protected home end
		# while retaining the old safe behavior for any compact test fixture.
		var x_spacing := minf(7.0, (arena_half_width * 1.55) / 5.0)
		var x := (float(lane_index) - 2.5) * x_spacing
		var south_side := team.to_lower() == PaintballLobbyRoster.TEAM_RED.to_lower()
		var z := team_spawn_depth - float(row) * 2.3 if south_side else -team_spawn_depth + float(row) * 2.3
		var yaw := atan2(x, z)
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
	# Godot's camera/character forward axis is -Z. This angle turns every
	# perimeter FFA (and walkthrough) spawn toward the arena centre.
	var yaw := atan2(position.x, position.z)
	return Transform3D(Basis(Vector3.UP, yaw), position)


func get_bot_navigation_points() -> Array[Vector3]:
	## Lightweight tactical seeds consumed by the server-only bot graph. The
	## graph filters occupied points and blocked connections against real arena
	## collision after procedural geometry has entered the physics world.
	var points: Array[Vector3] = []
	# Nine samples per axis keep adjacent graph seeds inside the bot link
	# distance even on the expanded 80–90 metre arenas. This remains a single
	# small shared graph and avoids runtime navigation-mesh work.
	for x_ratio in [-0.84, -0.63, -0.42, -0.21, 0.0, 0.21, 0.42, 0.63, 0.84]:
		for z_ratio in [-0.84, -0.63, -0.42, -0.21, 0.0, 0.21, 0.42, 0.63, 0.84]:
			points.append(Vector3(arena_half_width * x_ratio, 0.08, arena_half_depth * z_ratio))
	for team in [PaintballLobbyRoster.TEAM_RED, PaintballLobbyRoster.TEAM_BLUE]:
		for index in 6:
			points.append(get_match_spawn_transform(team, index, PaintballMatchConfig.MODE_TEAM).origin)
	for zone in get_color_control_zones():
		points.append(zone.get("position", Vector3.ZERO) as Vector3)
	return points


func get_color_control_zones() -> Array[Dictionary]:
	## Maps may override these names/positions, but every arena receives a useful
	## three-lane objective layout without adding scene nodes or physics areas.
	return [
		_objective_zone("alpha", "Left Lane", Vector3(-arena_half_width * 0.58, 0.08, 0.0)),
		_objective_zone("bravo", "Center", Vector3(0.0, 0.08, 0.0)),
		_objective_zone("charlie", "Right Lane", Vector3(arena_half_width * 0.58, 0.08, 0.0)),
	]


func _objective_zone(zone_id: String, display_name: String, zone_position: Vector3, radius: float = 3.25) -> Dictionary:
	return {
		"id": zone_id,
		"name": display_name,
		"position": zone_position,
		"radius": radius,
	}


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
		# Collision cover must never disappear while it can still block a shot or
		# player. Expanded arenas need a longer bound than the original 60 metres.
		var arena_diagonal := Vector2(arena_half_width * 2.0, arena_half_depth * 2.0).length()
		_configure_model(model, maxf(60.0, arena_diagonal + 8.0))
	var collision := CollisionShape3D.new()
	var fitted_size := collision_size
	var fitted_center := Vector3(0.0, collision_size.y * 0.5, 0.0)
	var visual_bounds := _combined_model_bounds(model, body) if model != null else AABB()
	if visual_bounds.size.length_squared() > 0.0001:
		# Keep the cheap deterministic box, but fit it *inside* the visible prop.
		# Several old hand-authored boxes—especially log stacks—extended far into
		# empty air and caused paint to splat on an apparent invisible wall.
		fitted_size = Vector3(
			minf(collision_size.x, maxf(0.2, visual_bounds.size.x * 0.94)),
			minf(collision_size.y, maxf(0.2, visual_bounds.size.y * 0.98)),
			minf(collision_size.z, maxf(0.2, visual_bounds.size.z * 0.94))
		)
		fitted_center = visual_bounds.get_center()
	collision.position = fitted_center
	var shape := BoxShape3D.new()
	shape.size = fitted_size
	collision.shape = shape
	body.add_child(collision)
	body.set_meta(&"visible_cover_bounds", visual_bounds)
	body.set_meta(&"fitted_collision_size", fitted_size)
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


func _combined_model_bounds(model: Node3D, relative_to: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	var to_relative := relative_to.global_transform.affine_inverse()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_to_relative := to_relative * mesh_instance.global_transform
		var child_bounds := mesh_to_relative * mesh_instance.get_aabb()
		combined = combined.merge(child_bounds) if found else child_bounds
		found = true
	return combined if found else AABB()
