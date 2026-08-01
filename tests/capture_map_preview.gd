extends SceneTree
## Visual QA helper for map layouts. Example:
## godot --path . --script res://tests/capture_map_preview.gd -- --map=woodland_crossing
## Add --spawn-view to inspect route markings from player height.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var map_id := _argument_value("--map=", PaintballMatchConfig.MAP_PRACTICE_ARENA)
	var world := Node3D.new()
	root.add_child(world)
	var environment_node := WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	environment_node.environment = load("res://resources/environments/paintball_day.tres") as Environment
	world.add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation = Vector3(-0.9, -0.68, -0.12)
	sun.light_color = Color("ffdaa8")
	sun.light_energy = 0.88
	sun.shadow_enabled = false
	world.add_child(sun)
	var map_loader := PaintballMapLoader.new()
	world.add_child(map_loader)
	var arena := map_loader.load_map(map_id)
	if arena == null:
		quit(1)
		return
	PaintballGraphicsProfile.apply_scene(world)
	var camera := Camera3D.new()
	var warehouse := PaintballMatchConfig.normalize_map_id(map_id) == PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE
	var colorworks := PaintballMatchConfig.normalize_map_id(map_id) == PaintballMatchConfig.MAP_COLORWORKS_DEPOT
	var spawn_view := OS.get_cmdline_user_args().has("--spawn-view")
	if spawn_view:
		camera.position = Vector3(0.0, 1.62, arena.team_spawn_depth + 0.55)
	elif colorworks:
		camera.position = Vector3(0.0, 14.0, 24.0)
	elif warehouse:
		camera.position = Vector3(arena.arena_half_width * 0.42, 7.2, arena.arena_half_depth - 13.0)
	else:
		camera.position = Vector3(0.0, maxf(15.0, arena.arena_half_depth * 0.56), arena.arena_half_depth + 27.0)
	camera.fov = 74.0 if spawn_view else (72.0 if warehouse else 68.0)
	camera.current = true
	world.add_child(camera)
	camera.look_at_from_position(
		camera.position,
		Vector3(0.0, 0.2, arena.team_spawn_depth - 7.0)
		if spawn_view
		else (Vector3(0.0, 2.2, -4.0) if warehouse else Vector3(0.0, 1.2, 0.0))
	)
	for frame in 30:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("map_preview_%s.png" % PaintballMatchConfig.normalize_map_id(map_id))
	var result := image.save_png(output_path)
	if result == OK:
		print("Map preview saved to: ", output_path)
		quit(0)
	else:
		push_error("Could not save map preview: %s" % error_string(result))
		quit(1)


func _argument_value(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return fallback
