extends SceneTree
## Manual visual-QA helper: renders the reusable settings overlay at the target UI size.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var menu := preload("res://scenes/menus/network_menu.tscn").instantiate()
	root.add_child(menu)
	for frame in 4:
		await process_frame
	var settings_panel := menu.get_node("SettingsPanel") as PaintballSettingsPanel
	settings_panel.open()
	var tabs := settings_panel.find_children("*", "TabContainer", true, false)[0] as TabContainer
	var names := ["display", "keyboard", "gamepad", "accessibility", "updates"]
	var result := OK
	for tab_index in tabs.get_tab_count():
		tabs.current_tab = tab_index
		for frame in 3:
			await process_frame
		var image := root.get_texture().get_image()
		var path := "user://settings-preview-%s.png" % names[tab_index]
		var error := image.save_png(path)
		if error != OK:
			result = error
		print("SETTINGS_PREVIEW=%s ERROR=%d" % [ProjectSettings.globalize_path(path), error])
	quit(0 if result == OK else 1)
