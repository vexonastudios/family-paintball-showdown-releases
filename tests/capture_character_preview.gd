extends SceneTree
## Visual QA helper for the two normalized character variants and paintball gear.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var environment_node := WorldEnvironment.new()
	environment_node.environment = load("res://resources/environments/paintball_day.tres") as Environment
	world.add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.78, -0.48, 0.0)
	sun.light_color = Color("ffe1b8")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	world.add_child(sun)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8.0, 6.0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("26384e")
	floor_material.roughness = 0.88
	floor_mesh.material = floor_material
	var floor_instance := MeshInstance3D.new()
	floor_instance.mesh = floor_mesh
	world.add_child(floor_instance)

	var colors := [Color("26b5ff"), Color("ff4f87")]
	for index in 2:
		var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PaintballPlayer
		player.position = Vector3(-0.72 if index == 0 else 0.72, 0.0, 0.0)
		world.add_child(player)
		player.set_physics_process(false)
		player.camera.current = false
		player.marker.visible = false
		player.avatar.configure(colors[index], index, false)
		player.avatar.update_presentation(0.0, true, 0.0, index == 1, false, true, false)
		var label := Label3D.new()
		label.text = "RANGER %s" % ["BLUE" if index == 0 else "PINK"]
		label.position = Vector3(0.0, 2.08, 0.0)
		label.font_size = 32
		label.outline_size = 8
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = colors[index].lightened(0.25)
		player.add_child(label)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 2.15, -4.2)
	camera.fov = 47.0
	world.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.0, 0.0))
	camera.current = true
	for frame in 35:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("character_preview.png")
	var result := image.save_png(output_path)
	if result == OK:
		print("Character preview saved to: ", output_path)
		quit(0)
	else:
		push_error("Could not save character preview: %s" % error_string(result))
		quit(1)
