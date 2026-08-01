extends SceneTree
## Phase 5 family-lobby contracts plus a real server-owned bot match smoke test.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Phase 5] Starting family match UX and bot checks")
	_test_presets_and_ready_contract()
	_test_shuffle_and_load_barrier()
	await _test_navigation_graphs()
	await _test_authoritative_bot_match()
	if _failures.is_empty():
		print("[Phase 5] Family match UX and server bot checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_presets_and_ready_contract() -> void:
	for preset_id in PaintballMatchConfig.preset_ids():
		var preset := PaintballMatchConfig.preset_settings(
			preset_id,
			PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE
		)
		_check(str(preset.get("map", "")) == PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE,
			"%s preserves the host's selected map" % PaintballMatchConfig.preset_display_name(preset_id))
		_check(not bool(preset.get("friendly_fire", true)),
			"%s remains family-safe with friendly fire off" % PaintballMatchConfig.preset_display_name(preset_id))
	var young := PaintballMatchConfig.preset_settings(PaintballMatchConfig.PRESET_YOUNG_PLAYERS)
	_check(bool(young.get("infinite_paintballs", false)), "Young Players preset removes refill pressure")
	_check(is_equal_approx(float(young.get("respawn_delay", 0.0)), 4.0), "Young Players preset leaves time to read tagged-out feedback")
	var competitive := PaintballMatchConfig.preset_settings(PaintballMatchConfig.PRESET_COMPETITIVE)
	_check(not bool(competitive.get("family_heights", true)), "Competitive preset normalizes player height")
	var sanitized := PaintballMatchConfig.sanitize_lobby_settings({
		"bot_count": 99,
		"bot_difficulty": "impossible",
	})
	_check(int(sanitized.get("bot_count", -1)) == 11, "Bot count is capped by the 12-player host-inclusive limit")
	_check(str(sanitized.get("bot_difficulty", "")) == PaintballMatchConfig.BOT_DIFFICULTY_NORMAL,
		"Unknown bot difficulty falls back to Normal")

	var roster := {
		1: PaintballLobbyRoster.make_profile("Host", {"ready": true, "profile_id": "abc-123"}, 4),
		2: PaintballLobbyRoster.make_profile("River", {"ready": false, "profile_id": "def-456"}, 4),
		PaintballLobbyRoster.BOT_PEER_ID_START: PaintballLobbyRoster.make_bot_profile(0, "easy", 4),
	}
	_check(PaintballLobbyRoster.human_count(roster) == 2, "Ready totals count people separately from bots")
	_check(PaintballLobbyRoster.bot_count(roster) == 1, "Bot roster entries are explicit")
	_check(not PaintballLobbyRoster.all_humans_ready(roster), "A getting-ready child blocks match start")
	_check(PaintballLobbyRoster.set_ready(roster, 2, true), "A human player can confirm Ready")
	_check(PaintballLobbyRoster.all_humans_ready(roster), "Bots are always ready and all humans can release start")
	PaintballLobbyRoster.reset_remote_readiness(roster)
	_check(not bool((roster[2] as Dictionary).get("ready", true)), "Host changes reset remote Ready confirmation")
	_check(bool((roster[1] as Dictionary).get("ready", false)), "The listen-server host remains ready after its own change")


func _test_shuffle_and_load_barrier() -> void:
	var roster: Dictionary = {}
	for peer_id in range(1, 7):
		roster[peer_id] = PaintballLobbyRoster.make_profile("Player %d" % peer_id, {"ready": true}, 4)
	PaintballLobbyRoster.ensure_balanced_teams(roster, PaintballMatchConfig.MODE_TEAM)
	var before: Array[String] = []
	for peer_id in range(1, 7):
		before.append(str((roster[peer_id] as Dictionary).get("team", "")))
	_check(PaintballLobbyRoster.shuffle_balanced_teams(roster, PaintballMatchConfig.MODE_TEAM, 5271),
		"Host can deterministically shuffle a Team Paintball roster")
	_check(absi(
		PaintballLobbyRoster.team_count(roster, PaintballLobbyRoster.TEAM_RED)
		- PaintballLobbyRoster.team_count(roster, PaintballLobbyRoster.TEAM_BLUE)
	) <= 1, "Team shuffle always remains balanced")
	var after: Array[String] = []
	for peer_id in range(1, 7):
		after.append(str((roster[peer_id] as Dictionary).get("team", "")))
	_check(before != after, "Team shuffle changes assignments for the fixed validation seed")

	var barrier := PaintballMatchLoadBarrier.new()
	var load_roster := {
		1: PaintballLobbyRoster.make_profile("Host", {"ready": true}, 4),
		1000: PaintballLobbyRoster.make_bot_profile(0, "normal", 4),
	}
	barrier.reset(77)
	_check(barrier.record(1, 77, load_roster), "Human host reports the match scene ready")
	_check(barrier.all_loaded(load_roster), "Server bots never block the cross-PC scene load barrier")
	_check(barrier.timed_out_remote_peers(load_roster).is_empty(), "Bots can never be rejected as timed-out PCs")


func _test_navigation_graphs() -> void:
	var loader := PaintballMapLoader.new()
	root.add_child(loader)
	for map_id in PaintballMatchConfig.map_ids():
		var arena := loader.load_map(map_id)
		await physics_frame
		var navigation := PaintballBotNavigation.new()
		navigation.rebuild(arena)
		_check(navigation.point_count() >= 12, "%s creates a bounded usable bot waypoint graph" % map_id)
		var next := navigation.next_waypoint(
			arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_RED, 0, PaintballMatchConfig.MODE_TEAM).origin,
			arena.get_match_spawn_transform(PaintballLobbyRoster.TEAM_BLUE, 0, PaintballMatchConfig.MODE_TEAM).origin
		)
		_check(next.is_finite(), "%s returns a finite tactical waypoint" % map_id)
	loader.queue_free()
	await process_frame


func _test_authoritative_bot_match() -> void:
	var network := root.get_node_or_null("NetworkManager")
	_check(network != null, "NetworkManager is available for the bot match")
	if network == null:
		return
	network.set("automatic_scene_changes", false)
	network.call(&"leave_session", false)
	await process_frame
	_check(int(network.call(&"host_game", "Bot Test Host", "Phase 5 Bots", 4)) == OK,
		"Listen server opens a four-player bot lobby")
	_check(bool(network.call(&"update_match_settings", {
		"mode": PaintballMatchConfig.MODE_TEAM,
		"map": PaintballMatchConfig.MAP_PRACTICE_ARENA,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_CHALLENGING,
		"countdown_seconds": 0.0,
		"spawn_invulnerability": false,
		"infinite_paintballs": true,
	})), "Host fills the three empty seats with challenging bots")
	var roster := network.get("players") as Dictionary
	_check(roster.size() == 4, "Bot fill respects the host-inclusive player cap")
	_check(PaintballLobbyRoster.human_count(roster) == 1 and PaintballLobbyRoster.bot_count(roster) == 3,
		"Lobby distinguishes one person and three bots")
	_check(PaintballLobbyRoster.all_humans_ready(roster), "Bots do not add fake Ready requirements")
	_check(bool(network.call(&"start_match")), "Ready host can start the authoritative bot match")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	var ready := await _wait_until(
		func() -> bool:
			return bool(network.get("match_ready_released")) and match_scene.player_nodes.size() == 4 \
				and match_scene.get("_bot_brains") is Dictionary \
				and (match_scene.get("_bot_brains") as Dictionary).size() == 3,
		8000
	)
	_check(ready, "One shared match scene creates three fixed server bot brains")
	if ready:
		var initial_positions: Dictionary = {}
		for raw_peer_id in match_scene.player_nodes.keys():
			var peer_id := int(raw_peer_id)
			var player := match_scene.player_nodes[raw_peer_id] as NetworkPaintballPlayer
			if player.is_bot_controlled:
				initial_positions[peer_id] = player.global_position
		var bots_acted := await _wait_until(
			func() -> bool:
				for raw_peer_id in initial_positions.keys():
					var player := match_scene.player_nodes.get(raw_peer_id) as NetworkPaintballPlayer
					if player != null and player.global_position.distance_to(initial_positions[raw_peer_id] as Vector3) > 0.35:
						return true
				return false,
			6000
		)
		_check(bots_acted, "Server bot decisions drive real authoritative CharacterBody movement")
		_check((match_scene.get("_bot_navigation") as PaintballBotNavigation).point_count() >= 12,
			"All bots share one bounded navigation graph")
		for brain_variant in (match_scene.get("_bot_brains") as Dictionary).values():
			var brain := brain_variant as PaintballBotBrain
			_check(brain.get_think_interval() >= 0.1, "Bot thinking remains deliberately rate-limited")
	await _cleanup_audio(match_scene)
	network.call(&"leave_session", false, "Phase 5 bot smoke complete")
	match_scene.queue_free()
	await process_frame
	await process_frame
	_check(int(network.get("state")) == 0, "Bot match closes without stale transport or roster state")


func _cleanup_audio(match_scene: MultiplayerPractice) -> void:
	for player_variant in match_scene.player_nodes.values():
		var player := player_variant as NetworkPaintballPlayer
		if player != null:
			player.marker.action_audio.stop()
			player.marker.action_audio.stream = null
			player.avatar.stop_audio_for_tests()
	match_scene.splat_pool.stop_audio_for_tests()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	await create_timer(0.15).timeout


func _wait_until(predicate: Callable, timeout_msec: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		print("  FAIL: ", description)
		_failures.append(description)
