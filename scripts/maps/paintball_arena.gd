class_name PaintballArena
extends Node3D
## Shared low-cost arena contract and geometry helpers. Imported models are visual
## shells; simple primitive collision remains authoritative and deterministic.

@export var arena_half_width: float = 16.0
@export var arena_half_depth: float = 14.0
@export var team_spawn_depth: float = 11.15

var _materials: Dictionary = {}
var _surface_grain_texture: Texture2D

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


func get_gameplay_pickups() -> Array[Dictionary]:
	## Each arena's three proven objective-route positions double as contested
	## pickup stations. This keeps boosts out of spawn rooms and automatically
	## preserves authored elevation on decks, catwalks, and tree forts.
	var zones := get_color_control_zones()
	var pickup_types: Array[String] = [
		PaintballPickup.TYPE_QUICK_FILL,
		PaintballPickup.TYPE_RAPID_MARKER,
		PaintballPickup.TYPE_SPEED_BURST,
	]
	var pickups: Array[Dictionary] = []
	for index in mini(zones.size(), pickup_types.size()):
		var zone := zones[index] as Dictionary
		pickups.append({
			"id": "%s_%s" % [str(zone.get("id", index)), pickup_types[index]],
			"type": pickup_types[index],
			"position": zone.get("position", Vector3.ZERO),
			"respawn_seconds": 22.0,
		})
	return pickups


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


func create_open_frame_model_cover(
		item_name: String,
		model_path: String,
		item_position: Vector3,
		item_scale: Vector3,
		collision_size: Vector3,
		clear_opening: Vector2,
		item_rotation: Vector3 = Vector3.ZERO
	) -> StaticBody3D:
	## Hollow props need a collision silhouette with the same readable opening.
	## Three inexpensive boxes form two posts and a header while leaving the full
	## depth of the visible doorway clear for players and paintballs.
	var body := StaticBody3D.new()
	body.name = item_name
	body.position = item_position
	body.rotation = item_rotation
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	var model := _instantiate_model(model_path)
	if model == null:
		return body
	model.scale = item_scale
	body.add_child(model)
	var arena_diagonal := Vector2(arena_half_width * 2.0, arena_half_depth * 2.0).length()
	_configure_model(model, maxf(60.0, arena_diagonal + 8.0))
	var visual_bounds := _combined_model_bounds(model, body)
	var fitted_size := collision_size
	var fitted_center := Vector3(0.0, collision_size.y * 0.5, 0.0)
	if visual_bounds.size.length_squared() > 0.0001:
		fitted_size = Vector3(
			minf(collision_size.x, maxf(0.2, visual_bounds.size.x * 0.94)),
			minf(collision_size.y, maxf(0.2, visual_bounds.size.y * 0.98)),
			minf(collision_size.z, maxf(0.2, visual_bounds.size.z * 0.94))
		)
		fitted_center = visual_bounds.get_center()
	var opening_width := clampf(clear_opening.x, 0.4, fitted_size.x - 0.3)
	var opening_height := clampf(clear_opening.y, 0.8, fitted_size.y - 0.2)
	var post_width := (fitted_size.x - opening_width) * 0.5
	var header_height := fitted_size.y - opening_height
	var bottom_y := fitted_center.y - fitted_size.y * 0.5
	var opening_center := Vector3(fitted_center.x, bottom_y + opening_height * 0.5, fitted_center.z)
	var pieces: Array[Dictionary] = [
		{
			"name": "LeftPostCollision",
			"position": Vector3(fitted_center.x - opening_width * 0.5 - post_width * 0.5, fitted_center.y, fitted_center.z),
			"size": Vector3(post_width, fitted_size.y, fitted_size.z),
		},
		{
			"name": "RightPostCollision",
			"position": Vector3(fitted_center.x + opening_width * 0.5 + post_width * 0.5, fitted_center.y, fitted_center.z),
			"size": Vector3(post_width, fitted_size.y, fitted_size.z),
		},
		{
			"name": "HeaderCollision",
			"position": Vector3(fitted_center.x, bottom_y + opening_height + header_height * 0.5, fitted_center.z),
			"size": Vector3(opening_width, header_height, fitted_size.z),
		},
	]
	for piece in pieces:
		var collision := CollisionShape3D.new()
		collision.name = str(piece["name"])
		collision.position = piece["position"] as Vector3
		var shape := BoxShape3D.new()
		shape.size = piece["size"] as Vector3
		collision.shape = shape
		body.add_child(collision)
	body.set_meta(&"visible_cover_bounds", visual_bounds)
	body.set_meta(&"open_frame_cover", true)
	body.set_meta(&"frame_collision_size", fitted_size)
	body.set_meta(&"clear_opening_size", Vector2(opening_width, opening_height))
	body.set_meta(&"clear_opening_center", opening_center)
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


func create_route_markings(routes: Array[Dictionary], red_z: float, blue_z: float) -> void:
	## Spawn-side floor typography gives both teams the same low-clutter route
	## vocabulary. These are presentation-only, depth-tested, and distance-faded.
	for route in routes:
		var route_id := str(route.get("id", "route")).to_upper()
		var route_x := float(route.get("x", 0.0))
		var route_text := "[%s]  %s" % [route_id.left(1), str(route.get("name", "ROUTE")).to_upper()]
		_create_floor_route_label(
			"RedRoute%s" % route_id,
			Vector3(route_x, 0.028, red_z),
			route_text,
			Color("ffd1d8"),
			0.0
		)
		_create_floor_route_label(
			"BlueRoute%s" % route_id,
			Vector3(route_x, 0.028, blue_z),
			route_text,
			Color("ccefff"),
			PI
		)


func material_for(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%.2f" % [color.to_html(false), metallic]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = _get_surface_grain_texture()
	material.texture_repeat = true
	material.uv1_scale = Vector3.ONE * 8.0
	# Neutral architecture reads matte while saturated cover retains just enough
	# sheen to separate its silhouette under the shared environment lighting.
	var saturation := color.s
	material.roughness = clampf(0.90 - saturation * 0.18, 0.70, 0.90) if metallic <= 0.0 else 0.48
	material.metallic = metallic
	_materials[key] = material
	return material


func _create_floor_route_label(
		item_name: String,
		item_position: Vector3,
		text: String,
		color: Color,
		facing_yaw: float
	) -> Label3D:
	var label := Label3D.new()
	label.name = item_name
	label.position = item_position
	label.rotation = Vector3(-PI * 0.5, facing_yaw, 0.0)
	label.text = text
	label.font_size = 40
	label.outline_size = 8
	label.modulate = Color(color, 0.82)
	label.outline_modulate = Color(0.03, 0.055, 0.07, 0.92)
	label.no_depth_test = false
	label.pixel_size = 0.0063
	label.visibility_range_end = 28.0
	label.visibility_range_end_margin = 5.0
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	label.add_to_group(&"navigation_marking")
	scenery.add_child(label)
	return label


func _get_surface_grain_texture() -> Texture2D:
	if _surface_grain_texture != null:
		return _surface_grain_texture
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var pattern := posmod(x * 17 + y * 29 + x * y * 7, 23)
			var grain := 0.945 + float(pattern) / 440.0
			if posmod(x * 3 + y * 5, 19) == 0:
				grain -= 0.035
			image.set_pixel(x, y, Color(grain, grain, grain, 1.0))
	image.generate_mipmaps()
	_surface_grain_texture = ImageTexture.create_from_image(image)
	return _surface_grain_texture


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
