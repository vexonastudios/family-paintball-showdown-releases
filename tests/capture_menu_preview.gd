extends SceneTree
## Visual QA helper for the shipping LAN menu. It renders the configured
## 1280x720 viewport, saves a PNG to the project user-data folder, then exits.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var packed_menu := load("res://scenes/menus/network_menu.tscn") as PackedScene
	if packed_menu == null:
		push_error("Could not load the network menu scene.")
		quit(1)
		return
	var menu := packed_menu.instantiate()
	root.add_child(menu)
	for frame in 45:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("network_menu_preview.png")
	var result := image.save_png(output_path)
	if result == OK:
		print("Menu preview saved to: ", output_path)
		quit(0)
	else:
		push_error("Could not save menu preview: %s" % error_string(result))
		quit(1)
