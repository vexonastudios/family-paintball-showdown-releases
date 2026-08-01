extends SceneTree
## Visual QA helper for the teammate chase camera and tagged-out HUD.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var network := root.get_node_or_null("NetworkManager")
	if network == null:
		quit(1)
		return
	network.set("automatic_scene_changes", false)
	if int(network.call(&"host_game", "Dad", "Spectator Preview", 4, true, false)) != OK:
		quit(1)
		return
	network.call(&"update_match_settings", {
		"mode": PaintballMatchConfig.MODE_TEAM,
		"map": PaintballMatchConfig.MAP_PRACTICE_ARENA,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_EASY,
		"countdown_seconds": 0.0,
		"spawn_invulnerability": false,
	}, false)
	network.call(&"start_match")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	for frame in 20:
		await physics_frame
	if match_scene.local_player == null:
		quit(1)
		return
	var opposing_peer_id := 0
	for player_variant in match_scene.player_nodes.values():
		var candidate := player_variant as NetworkPaintballPlayer
		if candidate != null and candidate.team_name != match_scene.local_player.team_name:
			opposing_peer_id = candidate.peer_id
			break
	var tag_result := match_scene.match_rules.try_accept_tag(opposing_peer_id, match_scene.local_player.peer_id)
	if not bool(tag_result.get("accepted", false)):
		quit(1)
		return
	match_scene.set("_spectator_transition_remaining", 0.0)
	match_scene.call(&"_update_spectator", 0.1)
	for frame in 14:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("spectator_preview.png")
	var result := image.save_png(output_path)
	network.call(&"leave_session", false)
	if result == OK:
		print("Spectator preview saved to: ", output_path)
		quit(0)
	else:
		quit(1)
