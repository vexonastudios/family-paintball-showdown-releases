extends SceneTree
## Optional visual QA helper. Run without --headless; it saves a preview to the
## project-specific Godot user-data folder and then exits.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var packed_main := load("res://scenes/main.tscn") as PackedScene
	if packed_main == null:
		push_error("Could not load the Phase 1 main scene.")
		quit(1)
		return
	var game := packed_main.instantiate()
	root.add_child(game)
	for frame in 12:
		await process_frame
		await physics_frame
	if OS.get_cmdline_user_args().has("--controller"):
		var settings := root.get_node_or_null("SettingsManager")
		if settings != null:
			settings.set_process_input(false)
			settings.call(&"_set_controller_active", false)
			settings.call(&"_set_controller_active", true)
			await process_frame
			await RenderingServer.frame_post_draw
	if OS.get_cmdline_user_args().has("--with-hit"):
		game.player.marker.try_fire(0.0, true)
		for frame in 22:
			await process_frame
			await physics_frame
	if OS.get_cmdline_user_args().has("--paused"):
		game.hud._toggle_pause()
		for frame in 3:
			await process_frame
	var ammo_panel := game.get_node("PracticeHUD/Root/AmmoPanel") as Control
	print("Viewport size: ", root.size, " | Ammo panel: ", ammo_panel.global_position, " / ", ammo_panel.size)
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("phase1_preview.png")
	var result := image.save_png(output_path)
	if result == OK:
		print("Preview saved to: ", output_path)
		quit(0)
	else:
		push_error("Could not save preview: %s" % error_string(result))
		quit(1)
