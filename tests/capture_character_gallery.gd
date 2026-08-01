extends SceneTree
## Visual QA helper for the shipping character variants, identity plates, and heights.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/network_player.tscn")


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	var environment_resource := Environment.new()
	environment_resource.background_mode = Environment.BG_COLOR
	environment_resource.background_color = Color("14243a")
	environment_resource.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment_resource.ambient_light_color = Color("c4dcf3")
	environment_resource.ambient_light_energy = 0.72
	environment.environment = environment_resource
	stage.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, -28.0, 0.0)
	light.light_energy = 1.3
	light.shadow_enabled = true
	stage.add_child(light)
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8.0, 5.5)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("315e78")
	floor_material.roughness = 0.88
	floor.material_override = floor_material
	stage.add_child(floor)

	var profiles := [
		{"name": "Maya", "team": "Red", "color": Color("f24f62"), "height": 142},
		{"name": "Paint Pal 3", "team": "Blue", "color": Color("29b6f6"), "height": 175},
		{"name": "Theo", "team": "Red", "color": Color("ff765f"), "height": 122},
	]
	for index in profiles.size():
		var profile: Dictionary = profiles[index]
		var player := PLAYER_SCENE.instantiate() as NetworkPaintballPlayer
		player.peer_id = index + 2
		player.display_name = str(profile.name)
		player.team_name = str(profile.team)
		player.player_color = profile.color
		var portrait := PackedByteArray()
		if index == 1:
			var portrait_image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
			portrait_image.fill(Color("ffd166"))
			portrait = portrait_image.save_png_to_buffer()
		player.configure_family_profile(profile.height, true, portrait)
		player.position = Vector3((float(index) - 1.0) * 1.45, 0.0, 0.0)
		player.rotation.y = PI
		stage.add_child(player)
		player.set_physics_process(false)
		player.avatar.update_presentation(0.0, true, 0.0, false, false, index == 1, false)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.25, 6.4)
	camera.fov = 42.0
	camera.cull_mask = 1
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.05, 0.0))
	stage.add_child(camera)
	camera.current = true
	for mesh_variant in stage.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if not mesh_instance.visible or mesh_instance.mesh == null:
			continue
		for surface_index in mesh_instance.mesh.get_surface_count():
			if mesh_instance.get_active_material(surface_index) == null:
				print("WARNING null material: ", mesh_instance.get_path(), " surface ", surface_index)
	for frame in 16:
		await process_frame
	var output_path := OS.get_user_data_dir().path_join("character_gallery.png")
	var result := root.get_texture().get_image().save_png(output_path)
	if result == OK:
		print("Character gallery saved to: ", output_path)
	quit(result)
