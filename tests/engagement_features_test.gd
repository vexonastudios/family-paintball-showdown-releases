extends SceneTree
## Focused checks for private bot practice and local teammate spectating.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/menus/network_menu.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Engagement] Starting map-walkthrough, bot-practice, and teammate-spectator checks")
	var network := root.get_node_or_null("NetworkManager")
	var save_data := root.get_node_or_null("SaveDataManager")
	_check(network != null, "NetworkManager is available")
	_check(save_data != null, "SaveDataManager is available")
	if network == null:
		_finish()
		return
	network.set("automatic_scene_changes", false)
	var menu := MENU_SCENE.instantiate()
	root.add_child(menu)
	await process_frame
	var walkthrough_option := menu.get_node("%WalkthroughMapOption") as OptionButton
	var walkthrough_button := menu.get_node("%WalkthroughButton") as Button
	var learn_to_play_button := menu.get_node("%LearnToPlayButton") as Button
	var connection_help_button := menu.get_node("%ConnectionHelpButton") as Button
	var connection_help_overlay := menu.get_node("%ConnectionHelpOverlay") as Control
	var direct_connect_edit := menu.get_node("%IpEdit") as LineEdit
	var host_page_button := menu.get_node("%HostPageButton") as Button
	_check(menu.get_viewport().gui_get_focus_owner() == host_page_button, "Main menu exposes an immediate controller focus target")
	_check(walkthrough_option.item_count == PaintballMatchConfig.map_ids().size(), "Main menu lists every walkthrough arena")
	_check(walkthrough_button.text == "WALK THROUGH MAP", "Main menu exposes a clear walkthrough action")
	_check(learn_to_play_button.text == "LEARN TO PLAY", "Main menu restores a clear guided-training entry point")
	_check(connection_help_button.text == "CONNECTION HELP", "Main menu exposes connection help without entering a lobby")
	menu.call(&"_on_ip_text_changed", "192.168.1.200:27840")
	_check(
		save_data != null and str(save_data.get("last_server_ip")) == "192.168.1.200",
		"A valid direct-connect address is remembered before any connection attempt"
	)
	direct_connect_edit.text = "192.168.1.201:27840"
	menu.call(&"_persist_direct_connect_address")
	_check(direct_connect_edit.text == "192.168.1.201", "Host-address paste accepts and normalizes the displayed game port")
	_check(
		save_data != null and str(save_data.get("last_server_ip")) == "192.168.1.201",
		"Leaving the direct-connect field flushes its latest valid address to local storage"
	)
	menu.call(&"_open_connection_help")
	var diagnostic_text := str((menu.get_node("%ConnectionDiagnosticsLabel") as Label).text)
	_check(connection_help_overlay.visible, "Connection help opens as an in-menu overlay")
	_check(diagnostic_text.contains("LAN address:"), "Connection help reports this PC's usable LAN address state")
	_check(diagnostic_text.contains("UDP 27840") and diagnostic_text.contains("UDP 27841"), "Connection help identifies both required UDP ports")
	_check(diagnostic_text.contains("Build:") and diagnostic_text.contains("Network protocol:"), "Connection help identifies build compatibility")
	_check(not diagnostic_text.contains("127.0.0.1\nBuild:"), "Connection help never recommends loopback as the host address")
	menu.call(&"_close_connection_help")
	_check(not connection_help_overlay.visible, "Connection help closes without leaving the main menu")
	menu.call(&"_on_open_host_pressed")
	var controller_back_event := InputEventAction.new()
	controller_back_event.action = &"ui_cancel"
	controller_back_event.pressed = true
	menu.call(&"_unhandled_input", controller_back_event)
	_check((menu.get_node("%MainPage") as Control).visible, "Controller B returns from a submenu to the main page")
	for map_index in walkthrough_option.item_count:
		walkthrough_option.select(map_index)
		_check(
			str(menu.call(&"_selected_walkthrough_map")) == PaintballMatchConfig.map_ids()[map_index],
			"Main-menu map choice %d resolves to the authoritative map ID" % (map_index + 1)
		)
	menu.queue_free()
	await process_frame

	for map_id in PaintballMatchConfig.map_ids():
		var walkthrough_error := int(network.call(&"start_map_walkthrough", "Explorer", map_id))
		var walkthrough_server := network.get("server_info") as Dictionary
		var walkthrough_settings := walkthrough_server.get("match_settings", {}) as Dictionary
		var map_name := PaintballMatchConfig.map_display_name(map_id)
		_check(walkthrough_error == OK, "%s launches directly from the main-menu walkthrough path" % map_name)
		_check(bool(walkthrough_server.get("map_walkthrough", false)), "%s is marked as a walkthrough" % map_name)
		_check(bool(walkthrough_server.get("local_practice", false)), "%s stays private to this PC" % map_name)
		_check(str(walkthrough_settings.get("map", "")) == map_id, "%s uses the requested real arena" % map_name)
		_check(int(walkthrough_settings.get("bot_count", -1)) == 0, "%s creates no bots" % map_name)
		_check(float(walkthrough_settings.get("countdown_seconds", -1.0)) == 0.0, "%s opens without a start countdown" % map_name)
		network.call(&"leave_session", false)
		await process_frame

	var practice_menu := MENU_SCENE.instantiate()
	root.add_child(practice_menu)
	await process_frame
	var practice_map_option := practice_menu.get_node("%WalkthroughMapOption") as OptionButton
	practice_map_option.select(PaintballMatchConfig.map_ids().find(PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE))
	practice_menu.call(&"_on_walkthrough_map_selected", practice_map_option.selected)
	_check(
		(practice_menu.get_node("%PracticeBotsButton") as Button).tooltip_text.contains("Splashworks Warehouse"),
		"Main menu makes the selected bot-practice arena explicit"
	)
	practice_menu.call(&"_on_practice_bots_pressed")
	await process_frame
	_check(int(network.get("state")) == 3, "One menu action starts private practice against three bots")
	practice_menu.queue_free()
	await process_frame
	var practice_server := network.get("server_info") as Dictionary
	var practice_settings := practice_server.get("match_settings", {}) as Dictionary
	_check(bool(practice_server.get("local_practice", false)), "Bot practice is marked local-only and never needs LAN discovery")
	_check(str(practice_settings.get("mode", "")) == PaintballMatchConfig.MODE_FFA, "Bot practice uses an immediately readable Free-for-All")
	_check(str(practice_settings.get("map", "")) == PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE, "Bot practice honors the arena selected on the main menu")
	_check(int(practice_settings.get("bot_count", 0)) == 3, "Bot practice creates the promised three opponents")
	_check(bool(practice_settings.get("infinite_paintballs", false)), "Bot practice removes refill-supply pressure")
	_check(is_equal_approx(float(practice_settings.get("respawn_delay", 0.0)), 4.0), "Bot practice leaves four seconds to read who made the tag")
	var practice_match := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(practice_match)
	for frame in 8:
		await physics_frame
	var practice_player := practice_match.local_player
	_check(practice_player != null, "Bot practice creates the local playable body")
	if practice_player != null:
		_check(bool(practice_player.get("_has_snapshot")), "Initial entry uses the complete authoritative respawn path")
		_check(
			practice_player.camera.current and practice_player.camera.get_viewport().get_camera_3d() == practice_player.camera,
			"Local first-person camera owns the viewport before any tag or respawn"
		)
		_check(practice_player.camera.global_position.y > 0.8, "Bot-practice camera starts clearly above the arena floor")
		for activation_frame in 240:
			if practice_player.competition_enabled:
				break
			await physics_frame
		_check(practice_player.competition_enabled, "Bot-practice input unlocks when the round begins")
		var practice_start := practice_player.global_position
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.action_press(&"move_forward")
		for movement_step in 30:
			await physics_frame
		Input.action_release(&"move_forward")
		var practice_distance := Vector2(
			practice_player.global_position.x - practice_start.x,
			practice_player.global_position.z - practice_start.z
		).length()
		_check(practice_distance > 0.35, "Real forward input moves even when relative mouse capture is unavailable")
		var near_win_remaining := int(practice_match.call(&"_ffa_near_win_remaining", {
			"counts_for_score": true,
			"shooter_peer_id": practice_player.peer_id,
			"shooter_round_score": int(practice_settings.get("score_limit", 15)) - 3,
		}))
		_check(near_win_remaining == 3, "FFA scoring detects the three-tags-to-win milestone from the round score")
		practice_match.call(&"_show_ffa_near_win", practice_player.peer_id, near_win_remaining)
		var practice_profile := (network.get("players") as Dictionary).get(practice_player.peer_id, {}) as Dictionary
		var practice_name := str(practice_profile.get("name", "Player")).strip_edges().left(18).to_upper()
		_check(
			practice_match.hud.feedback_label.text.contains(practice_name)
				and practice_match.hud.notification_detail.text.contains("3 more tags"),
			"Near-win warning identifies the exact leader and remaining tags on the priority HUD"
		)
		_check(practice_match.hud.announcer_audio.playing, "Near-win warning plays the selected ElevenLabs announcer voice")
		var announced_milestones := practice_match.get("_ffa_announced_milestones") as Dictionary
		var milestone_count := announced_milestones.size()
		practice_match.call(&"_show_ffa_near_win", practice_player.peer_id, near_win_remaining)
		_check(
			(practice_match.get("_ffa_announced_milestones") as Dictionary).size() == milestone_count,
			"Each FFA leader milestone is announced only once per round"
		)
		practice_match.hud.call(&"_clear_feedback")
		practice_match.hud.show_tag_feedback(Color("32c8ff"))
		_check(practice_match.hud.tag_confirm_audio.playing, "The shooter immediately hears a clean tag-confirm sound")
		var compact_top_bar := practice_match.hud.get_node("Root/TopBar") as Control
		var compact_event_panel := practice_match.hud.get_node("Root/EventPanel") as Control
		var compact_ammo_panel := practice_match.hud.get_node("Root/AmmoPanel") as Control
		var hud_viewport_size := practice_match.hud.get_viewport().get_visible_rect().size
		_check(compact_top_bar.size.y <= 54.0, "Compact match bar preserves substantially more vertical play space")
		_check(
			compact_event_panel.size.x <= 314.0 and compact_event_panel.size.y <= 88.0
				and (practice_match.hud.get("_events") as Array).size() <= 3,
			"Compact event feed is bounded to three restrained lines"
		)
		_check(
			compact_ammo_panel.size.x <= 194.0 and compact_ammo_panel.size.y <= 88.0,
			"Compact ammo readout stays in the bottom-right periphery"
		)
		_check(
			practice_match.hud.notification_toast.size.x <= 282.0
				and practice_match.hud.notification_toast.size.y <= 42.0
				and practice_match.hud.notification_toast.position.x >= hud_viewport_size.x * 0.7
				and not practice_match.hud.notification_detail.visible,
			"Tag confirmation is a small peripheral card that leaves the aiming lane clear"
		)
		practice_match.hud.stop_tagged_audio_for_tests()
	practice_match.queue_free()
	await process_frame
	network.call(&"leave_session", false)
	await process_frame

	_check(int(network.call(&"host_game", "Coach", "Spectator Test", 4, true, false)) == OK, "Private team fixture starts")
	_check(bool(network.call(&"update_match_settings", {
		"mode": PaintballMatchConfig.MODE_TEAM,
		"map": PaintballMatchConfig.MAP_PRACTICE_ARENA,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_EASY,
		"countdown_seconds": 0.0,
		"spawn_invulnerability": false,
	}, false)), "Private team fixture fills empty seats with bots")
	_check(bool(network.call(&"start_match")), "Private team fixture enters the match")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	for frame in 8:
		await physics_frame
	var local_player := match_scene.local_player
	_check(local_player != null, "Local player exists for spectator handoff")
	if local_player != null:
		var local_scoreboard := PaintballMatchHUDFormatter.scoreboard(
			network.get("players") as Dictionary,
			network.get("network_stats") as Dictionary,
			PaintballMatchConfig.MODE_TEAM,
			local_player.peer_id,
			false
		)
		_check(local_scoreboard.contains("<YOU>"), "Scoreboard explicitly marks the player on this PC")
		_check(local_scoreboard.contains("<YOU> = This PC"), "Scoreboard explains its local-player marker")
		match_scene.hud.show_match_results({
			"title": "Match Over",
			"winner": "Red Team wins the match!",
			"final_scores": {"Red Team": 12, "Blue Team": 9},
			"awards": {
				"most_accurate": "Coach",
				"most_tags": "Splash Bot",
				"best_teamwork": "Red Team",
			},
		}, true)
		_check(match_scene.hud.personal_summary_label.text.begins_with("YOUR MATCH"), "Results include a clear local performance summary")
		_check(match_scene.hud.most_accurate_label.text.contains("YOU"), "Results explicitly recognize the local player in awards")
		_check(match_scene.hud.winner_label.get_theme_color(&"font_color").is_equal_approx(Color("ff7180")), "Winner reveal uses the winning team's visual identity")
		match_scene.hud.hide_match_results()
		match_scene.hud.set_spawn_protection(true, 2.4)
		_check(
			match_scene.hud.spawn_protection_panel.visible
				and match_scene.hud.spawn_protection_label.text.contains("CAN'T BE TAGGED")
				and match_scene.hud.spawn_protection_label.text.contains("2.4"),
			"Spawn protection clearly explains its benefit and remaining time"
		)
		match_scene.hud.set_spawn_protection(false)
		match_scene.hud.show_nearby_impact(-PI * 0.5)
		_check(
			match_scene.hud.incoming_direction.visible
				and is_equal_approx(match_scene.hud.incoming_direction.rotation, -PI * 0.5)
				and match_scene.hud.incoming_arrow.color.is_equal_approx(Color("ffd166e8")),
			"A nearby paint impact produces a short amber direction cue"
		)
		match_scene.hud.call(&"_clear_near_miss")
		_check(not match_scene.hud.incoming_direction.visible, "Near-miss direction clears independently without adding HUD spam")
		var standing_eye_height := local_player.get_current_eye_height()
		Input.action_press(&"crouch")
		await physics_frame
		Input.action_release(&"crouch")
		await physics_frame
		_check(local_player.is_crouching, "First C press crouches the real network player")
		_check(match_scene.hud.crouch_status_label.visible, "Crouch HUD clearly says that the player is crouched")
		Input.action_press(&"crouch")
		await physics_frame
		Input.action_release(&"crouch")
		for frame in 8:
			await physics_frame
		_check(not local_player.is_crouching, "Second C press stands the real network player")
		_check(local_player.get_current_eye_height() > standing_eye_height - 0.08, "Standing restores the first-person eye height")
		_check(not match_scene.hud.crouch_status_label.visible, "Standing removes the crouch HUD state")
		var opposing_peer_id := 0
		for player_variant in match_scene.player_nodes.values():
			var candidate := player_variant as NetworkPaintballPlayer
			if candidate != null and candidate.team_name != local_player.team_name:
				opposing_peer_id = candidate.peer_id
				break
		var tag_result := match_scene.match_rules.try_accept_tag(opposing_peer_id, local_player.peer_id)
		_check(bool(tag_result.get("accepted", false)), "Server authority marks the local player Out")
		_check(not match_scene.is_spectating(), "A brief local tagged-out presentation happens before spectating")
		_check(
			float(match_scene.get("_spectator_transition_remaining")) >= 2.4,
			"Attacker identification remains in first person for roughly two extra seconds"
		)
		match_scene.hud.show_out_state(4.0)
		match_scene.hud.show_tagged_feedback(Color("32c8ff"), "Riley", PI * 0.5, true)
		_check(match_scene.hud.feedback_label.text == "TAGGED BY RILEY", "Tagged feedback identifies who made the tag")
		_check(
			match_scene.hud.incoming_direction.visible
				and is_equal_approx(match_scene.hud.incoming_direction.rotation, PI * 0.5)
				and match_scene.hud.edge_flash_top.visible,
			"Tagged feedback points toward the authoritative attack direction and adds a restrained edge flash"
		)
		_check(
			match_scene.hud.notification_toast.visible
				and match_scene.hud.notification_detail.text.contains("back in the action"),
			"Tagged feedback uses the professional title-and-detail toast"
		)
		match_scene.hud.show_match_notice("Routine update", "Lower priority", NetworkHUD.NOTICE_INFO)
		_check(
			match_scene.hud.feedback_label.text == "TAGGED BY RILEY"
				and match_scene.hud.get("_notification_queue").size() == 1,
			"Critical player feedback cannot be overwritten by a routine notification"
		)
		_check(match_scene.hud.tagged_impact_audio.playing, "The tagged child immediately hears a close paint-and-gear impact")
		_check(match_scene.hud.feedback_timer.time_left >= 3.9, "The attacker card remains readable through the longer tagged-out window")
		await process_frame
		await process_frame
		_check(local_player.camera.position.y < 0.0, "The local camera communicates a harmless stumble instead of cutting instantly")
		await create_timer(0.13).timeout
		_check(match_scene.hud.out_stumble_audio.playing, "A distinct soft stumble follows the initial paint impact")
		match_scene.set("_spectator_transition_remaining", 0.0)
		match_scene.call(&"_update_spectator", 0.01)
		var first_target := match_scene.get_spectator_target_peer_id()
		var first_player := match_scene.player_nodes.get(first_target) as NetworkPaintballPlayer
		_check(match_scene.is_spectating(), "A tagged-out child automatically enters spectator mode")
		_check(first_player != null and first_player.team_name == local_player.team_name, "Team mode only reveals an active teammate")
		_check(match_scene.get_node("TeammateSpectatorCamera").get("current"), "The local chase camera becomes the active view")
		var focused_name_label := first_player.avatar.get_node_or_null("PlayerNameLabel") if first_player != null else null
		_check(focused_name_label != null and not focused_name_label.visible, "The watched player's world nameplate does not obstruct the chase camera")
		match_scene.call(&"_cycle_spectator", 1)
		var next_target := match_scene.get_spectator_target_peer_id()
		_check(next_target > 0, "A/D teammate cycling always retains a valid view")
		match_scene.call(&"_server_respawn_player", local_player.peer_id, false)
		match_scene.call(&"_update_spectator", 0.2)
		_check(not match_scene.is_spectating() and local_player.camera.current, "Respawn restores the child's own camera cleanly")
		match_scene.set("_last_countdown_second", -1)
		match_scene.call(&"_update_countdown_presentation", {
			"phase": PaintballMatchRules.Phase.COUNTDOWN,
			"phase_seconds_remaining": 3.0,
		})
		_check(
			match_scene.hud.match_callout.visible
				and match_scene.hud.match_callout_primary.text == "3"
				and match_scene.hud.announcer_audio.playing,
			"Authoritative countdown snapshots present and announce three seconds"
		)
		match_scene.call(&"_update_countdown_presentation", {
			"phase": PaintballMatchRules.Phase.COUNTDOWN,
			"phase_seconds_remaining": 2.0,
		})
		_check(match_scene.hud.match_callout_primary.text == "2", "Countdown advances exactly once at the next synchronized second")
		match_scene.call(&"_update_countdown_presentation", {
			"phase": PaintballMatchRules.Phase.COUNTDOWN,
			"phase_seconds_remaining": 1.0,
		})
		_check(match_scene.hud.match_callout_primary.text == "1", "Countdown reaches one without relying on a client-local timer")
		match_scene.call(&"_on_local_phase_changed", PaintballMatchRules.Phase.PLAYING, 1)
		_check(match_scene.hud.match_callout_primary.text == "GO!", "The live phase has its own spoken Go cue")

		var showcase_snapshot := match_scene.match_rules.get_snapshot()
		var winning_team := local_player.team_name
		var showcase_result := {
			"title": "Round Over",
			"winner": "%s Team wins the round!" % winning_team,
			"winner_ids": [winning_team],
			"final_scores": {"Red Team": 10, "Blue Team": 8},
			"awards": {},
		}
		match_scene.set("_winner_showcase_round_number", -1)
		match_scene.call(&"_begin_winner_showcase", showcase_result, showcase_snapshot)
		var showcase_target_id := int(match_scene.get("_winner_showcase_target_peer_id"))
		var showcase_target := match_scene.player_nodes.get(showcase_target_id) as NetworkPaintballPlayer
		_check(bool(match_scene.get("_winner_showcase_active")), "A completed round enters a dedicated winner presentation")
		_check(float(match_scene.get("_winner_showcase_remaining")) >= 5.9, "Winner presentation reserves at least five seconds before results")
		_check(
			showcase_target != null and showcase_target.team_name == winning_team,
			"Team victory camera deterministically selects a member of the winning team"
		)
		_check(
			match_scene.get_node("TeammateSpectatorCamera").get("current")
				and match_scene.hud.match_callout.visible
				and match_scene.hud.match_callout_primary.text.contains("WINS"),
			"All players receive a clear in-arena winner camera and victory card"
		)
		_check(match_scene.hud.announcer_audio.playing, "Winner camera begins with the selected ElevenLabs announcer")
		match_scene.call(&"_update_winner_showcase", 5.0)
		_check(bool(match_scene.get("_winner_showcase_active")), "Results do not interrupt the first five seconds of the winner camera")
		match_scene.call(&"_update_winner_showcase", 1.1)
		_check(
			not bool(match_scene.get("_winner_showcase_active")) and match_scene.hud.results_overlay.visible,
			"Scorecards appear only after the six-second winner showcase completes"
		)
		match_scene.hud.hide_match_results()
		var settings := root.get_node_or_null("SettingsManager")
		if settings != null:
			var previous_reduce_motion := bool(settings.get("reduce_motion"))
			settings.set("reduce_motion", true)
			local_player.play_local_tagged_out_presentation()
			_check(local_player.camera.position.is_zero_approx(), "Reduce Motion removes the camera drop while preserving tagged-out feedback")
			settings.set("reduce_motion", previous_reduce_motion)

	for player_variant in match_scene.player_nodes.values():
		var player := player_variant as NetworkPaintballPlayer
		if player != null:
			player.marker.action_audio.stop()
			player.marker.action_audio.stream = null
			player.avatar.stop_audio_for_tests()
	match_scene.splat_pool.stop_audio_for_tests()
	match_scene.hud.stop_tagged_audio_for_tests()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	network.call(&"leave_session", false)
	match_scene.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[Engagement] All map-walkthrough, bot-practice, and teammate-spectator checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
