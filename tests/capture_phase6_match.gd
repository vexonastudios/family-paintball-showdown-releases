extends SceneTree
## Visual QA helper for Color Control world markers and in-match HUD at 1280x720.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var network := root.get_node_or_null("NetworkManager")
	if network == null:
		quit(1)
		return
	network.set("automatic_scene_changes", false)
	network.call(&"leave_session", false)
	if int(network.call(&"host_game", "Dad", "Friday Color Control", 10)) != OK:
		quit(1)
		return
	network.call(&"update_match_settings", {
		"mode": PaintballMatchConfig.MODE_COLOR_CONTROL,
		"map": PaintballMatchConfig.MAP_PRACTICE_ARENA,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_NORMAL,
		"countdown_seconds": 0.0,
		"score_limit": 100,
	})
	network.call(&"start_match")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	for frame in 90:
		await process_frame
		if match_scene.local_player != null and bool(network.get("match_ready_released")):
			break
	if match_scene.local_player == null:
		quit(1)
		return
	var center_zone := match_scene.arena.get_color_control_zones()[1] as Dictionary
	var center := center_zone.get("position", Vector3.ZERO) as Vector3
	match_scene.local_player.global_position = center + Vector3(0.0, 0.0, 8.5)
	match_scene.local_player.rotation.y = 0.0
	match_scene.local_player.head.rotation.x = -0.08
	match_scene.local_player.velocity = Vector3.ZERO
	for frame in 30:
		await process_frame
	var image := root.get_texture().get_image()
	var path := "user://phase6-color-control-preview.png"
	var error := image.save_png(path)
	print("PHASE6_COLOR_CONTROL_PREVIEW=%s ERROR=%d" % [ProjectSettings.globalize_path(path), error])
	network.call(&"leave_session", false)
	quit(0 if error == OK else 1)
