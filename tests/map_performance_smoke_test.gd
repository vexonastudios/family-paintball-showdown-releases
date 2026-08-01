extends SceneTree
## Deterministic content budget for every arena. This catches accidental asset
## explosions before subjective visual improvements become frame-rate problems.

const MAX_MESH_INSTANCES := 160
const MAX_STATIC_BODIES := 64
const MAX_TRIANGLES := 75000

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Maps] Starting arena content-budget test")
	var loader := PaintballMapLoader.new()
	root.add_child(loader)
	for map_id in PaintballMatchConfig.map_ids():
		var arena := loader.load_map(map_id)
		await process_frame
		_check(arena != null, "%s loads through the shared map loader" % map_id)
		if arena == null:
			continue
		var mesh_count := arena.find_children("*", "MeshInstance3D", true, false).size()
		var body_count := arena.find_children("*", "StaticBody3D", true, false).size()
		var triangle_count := _count_triangles(arena)
		_check(mesh_count <= MAX_MESH_INSTANCES, "%s stays under the mesh-instance budget (%d)" % [map_id, mesh_count])
		_check(body_count <= MAX_STATIC_BODIES, "%s stays under the static-body budget (%d)" % [map_id, body_count])
		_check(triangle_count <= MAX_TRIANGLES, "%s stays under the triangle budget (%d)" % [map_id, triangle_count])
		_check(arena.find_children("*", "Light3D", true, false).is_empty(), "%s adds no per-map lights" % map_id)
		_check(arena.find_children("*", "GPUParticles3D", true, false).is_empty(), "%s adds no runtime GPU particles" % map_id)
		_check(_model_cover_collisions_fit(arena), "%s imported cover collisions stay inside visible props" % map_id)
		if map_id == PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE:
			_check(_warehouse_modules_are_solid(arena), "%s visible perimeter supports have authoritative collision" % map_id)
		_check(_has_surface_variation(arena), "%s uses subtle repeated surface grain instead of flat primitive color" % map_id)
		_check(_has_bounded_route_markings(arena), "%s gives both teams a compact three-route navigation vocabulary" % map_id)
		_check_spawn_contract(arena, map_id)
		print("  BUDGET: %-20s meshes=%3d bodies=%2d triangles=%5d" % [map_id, mesh_count, body_count, triangle_count])
	if _failures.is_empty():
		print("[Maps] All arena budgets and spawn contracts passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check_spawn_contract(arena: PaintballArena, map_id: String) -> void:
	var red_spawn := arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_RED, 0, PaintballMatchConfig.MODE_TEAM)
	var blue_spawn := arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_BLUE, 0, PaintballMatchConfig.MODE_TEAM)
	_check(red_spawn.origin.z > 0.0 and blue_spawn.origin.z < 0.0, "%s separates team spawn sides" % map_id)
	_check(arena.arena_half_width * 2.0 >= 72.0, "%s provides at least 72 metres of family-scale width" % map_id)
	_check(arena.arena_half_depth * 2.0 >= 56.0, "%s provides at least 56 metres of family-scale depth" % map_id)
	_check(red_spawn.origin.distance_to(blue_spawn.origin) >= 48.0, "%s gives opposing teams at least 48 metres of orientation space" % map_id)
	_check(_spawn_faces_center(red_spawn) and _spawn_faces_center(blue_spawn), "%s team spawns face into the arena" % map_id)
	var unique_positions: Dictionary = {}
	for index in 12:
		var spawn := arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_AUTO, index, PaintballMatchConfig.MODE_FFA)
		var key := "%0.3f:%0.3f" % [spawn.origin.x, spawn.origin.z]
		unique_positions[key] = true
		_check(absf(spawn.origin.x) < arena.arena_half_width, "%s FFA spawn %d stays inside X bounds" % [map_id, index])
		_check(absf(spawn.origin.z) < arena.arena_half_depth, "%s FFA spawn %d stays inside Z bounds" % [map_id, index])
		_check(_spawn_faces_center(spawn), "%s FFA spawn %d faces into the arena" % [map_id, index])
	_check(unique_positions.size() == 12, "%s supplies 12 unique FFA spawns" % map_id)


func _spawn_faces_center(spawn: Transform3D) -> bool:
	var to_center := Vector3(-spawn.origin.x, 0.0, -spawn.origin.z).normalized()
	var forward := -spawn.basis.z.normalized()
	return forward.dot(to_center) > 0.97


func _model_cover_collisions_fit(arena: PaintballArena) -> bool:
	for child in arena.find_children("*", "StaticBody3D", true, false):
		var body := child as StaticBody3D
		if not body.has_meta(&"visible_cover_bounds"):
			continue
		var visual := body.get_meta(&"visible_cover_bounds") as AABB
		var fitted := body.get_meta(&"fitted_collision_size") as Vector3
		if fitted.x > visual.size.x + 0.01 or fitted.y > visual.size.y + 0.01 or fitted.z > visual.size.z + 0.01:
			return false
	return true


func _warehouse_modules_are_solid(arena: PaintballArena) -> bool:
	var body := arena.get_node_or_null("Geometry/PerimeterModuleCollision") as StaticBody3D
	if body == null or body.collision_layer != 1:
		return false
	var shapes := body.find_children("*WallModuleCollision*", "CollisionShape3D", false, false)
	if shapes.size() != 16:
		return false
	for shape_variant in shapes:
		var collision := shape_variant as CollisionShape3D
		if collision == null or collision.disabled or not (collision.shape is BoxShape3D):
			return false
	return true


func _has_surface_variation(arena: PaintballArena) -> bool:
	for child in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null or mesh_instance.mesh.get_surface_count() == 0:
			continue
		var material := mesh_instance.get_active_material(0) as StandardMaterial3D
		if material != null and material.albedo_texture != null and material.texture_repeat:
			return true
	return false


func _has_bounded_route_markings(arena: PaintballArena) -> bool:
	var markings := arena.get_tree().get_nodes_in_group(&"navigation_marking")
	var arena_markings := 0
	for node_variant in markings:
		var label := node_variant as Label3D
		if label != null and arena.is_ancestor_of(label):
			arena_markings += 1
			if label.no_depth_test or label.visibility_range_end > 28.0:
				return false
	return arena_markings == 6


func _count_triangles(arena: Node) -> int:
	var total := 0
	for child in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		total += mesh_instance.mesh.get_faces().size() / 3
	return total


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
