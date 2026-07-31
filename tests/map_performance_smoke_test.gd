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
	var unique_positions: Dictionary = {}
	for index in 12:
		var spawn := arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_AUTO, index, PaintballMatchConfig.MODE_FFA)
		var key := "%0.3f:%0.3f" % [spawn.origin.x, spawn.origin.z]
		unique_positions[key] = true
		_check(absf(spawn.origin.x) < arena.arena_half_width, "%s FFA spawn %d stays inside X bounds" % [map_id, index])
		_check(absf(spawn.origin.z) < arena.arena_half_depth, "%s FFA spawn %d stays inside Z bounds" % [map_id, index])
	_check(unique_positions.size() == 12, "%s supplies 12 unique FFA spawns" % map_id)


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
