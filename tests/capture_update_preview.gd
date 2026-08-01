extends SceneTree
## Visual QA helper for the verified-update state on the shipping LAN menu.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var updater := root.get_node_or_null("UpdateManager")
	var packed_menu := load("res://scenes/menus/network_menu.tscn") as PackedScene
	if updater == null or packed_menu == null:
		push_error("Could not prepare the update preview.")
		quit(1)
		return
	var menu := packed_menu.instantiate()
	root.add_child(menu)
	for frame in 20:
		await process_frame
	updater.set("available_version", "0.8.0")
	updater.call(&"_set_state", "ready", "Paintball Party LAN 0.8.0 is ready. Restart once to install it.")
	for frame in 20:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("update-ready-preview.png")
	var result := image.save_png(output_path)
	if result == OK:
		print("Update preview saved to: ", output_path)
		quit(0)
	else:
		push_error("Could not save update preview: %s" % error_string(result))
		quit(1)
