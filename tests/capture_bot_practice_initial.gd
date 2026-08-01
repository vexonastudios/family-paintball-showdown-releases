extends SceneTree
## Visual QA helper for the exact first spawn used by main-menu bot practice.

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
	var start_error := int(network.call(
		&"start_bot_practice",
		"Initial Spawn QA",
		3,
		PaintballMatchConfig.BOT_DIFFICULTY_EASY,
		PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE
	))
	if start_error != OK:
		quit(1)
		return
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	for frame in 120:
		await process_frame
		if match_scene.local_player != null and bool(network.get("match_ready_released")):
			break
	var player := match_scene.local_player
	if player == null:
		quit(1)
		return
	for frame in 3:
		await process_frame
	print("INITIAL_PLAYER_POSITION=", player.global_position)
	print("INITIAL_CAMERA_POSITION=", player.camera.global_position)
	await RenderingServer.frame_post_draw
	var output_path := OS.get_user_data_dir().path_join("bot-practice-initial-spawn.png")
	var result := root.get_texture().get_image().save_png(output_path)
	print("BOT_PRACTICE_INITIAL_PREVIEW=%s ERROR=%d" % [output_path, result])
	for frame in 300:
		if player.competition_enabled:
			break
		await process_frame
	for frame in 12:
		await process_frame
	print("PLAYING_PLAYER_POSITION=", player.global_position)
	print("PLAYING_CAMERA_POSITION=", player.camera.global_position)
	print("PLAYING_MARKER_VISIBLE=", player.marker.visible)
	print("PLAYING_CURRENT_CAMERA=", player.camera.get_viewport().get_camera_3d().get_path())
	print("PLAYING_CAMERA_CULL_MASK=", player.camera.cull_mask)
	print("PLAYING_MARKER_POSITION=", player.marker.position, " GLOBAL=", player.marker.global_position)
	var marker_body := player.marker.get_node("Body") as MeshInstance3D
	print("PLAYING_MARKER_BODY_VISIBLE=", marker_body.is_visible_in_tree(), " LAYERS=", marker_body.layers)
	await RenderingServer.frame_post_draw
	var playing_path := OS.get_user_data_dir().path_join("bot-practice-playing.png")
	var playing_result := root.get_texture().get_image().save_png(playing_path)
	print("BOT_PRACTICE_PLAYING_PREVIEW=%s ERROR=%d" % [playing_path, playing_result])
	network.call(&"leave_session", false)
	quit(0 if result == OK and playing_result == OK else 1)
