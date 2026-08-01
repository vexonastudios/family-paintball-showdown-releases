extends SceneTree
## Visual QA helper for the Phase 5 ready/preset/bot lobby at 1280x720.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var network := root.get_node_or_null("NetworkManager")
	if network == null:
		quit(1)
		return
	network.set("automatic_scene_changes", false)
	network.call(&"leave_session", false)
	if int(network.call(&"host_game", "Dad", "Friday Paintball Night", 10)) != OK:
		quit(1)
		return
	network.call(&"update_match_settings", {
		"map": PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_NORMAL,
	})
	var menu := preload("res://scenes/menus/network_menu.tscn").instantiate()
	root.add_child(menu)
	for frame in 12:
		await process_frame
	var image := root.get_texture().get_image()
	var path := "user://phase5-lobby-preview.png"
	var error := image.save_png(path)
	print("PHASE5_LOBBY_PREVIEW=%s ERROR=%d" % [ProjectSettings.globalize_path(path), error])
	network.call(&"leave_session", false)
	quit(0 if error == OK else 1)
