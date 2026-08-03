extends SceneTree
## Phase 6 deterministic objective authority, map, snapshot, and presentation checks.

const HUD_SCENE: PackedScene = preload("res://scenes/ui/network_hud.tscn")
const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Phase 6] Starting Color Control checks")
	_test_mode_contract()
	_test_capture_simulation()
	_test_match_rules_scoring_and_overtime()
	await _test_map_contracts()
	await _test_presentation_contract()
	await _test_live_authoritative_match()
	if _failures.is_empty():
		print("[Phase 6] Color Control checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_mode_contract() -> void:
	_check(PaintballMatchConfig.normalize_mode("Color Control") == PaintballMatchConfig.MODE_COLOR_CONTROL,
		"Color Control has a stable lobby/network identifier")
	_check(PaintballMatchConfig.is_team_mode(PaintballMatchConfig.MODE_COLOR_CONTROL),
		"Color Control keeps team assignment and friendly-fire semantics")
	var sanitized := PaintballMatchConfig.sanitize_lobby_settings({"mode": "control"})
	_check(str(sanitized.get("mode", "")) == PaintballMatchConfig.MODE_COLOR_CONTROL,
		"Host settings preserve the objective mode")
	_check(int(sanitized.get("score_limit", 0)) == 100,
		"Color Control defaults to a useful objective-score limit")
	var family_preset := PaintballMatchConfig.preset_settings(
		PaintballMatchConfig.PRESET_YOUNG_PLAYERS,
		PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE,
		PaintballMatchConfig.MODE_COLOR_CONTROL
	)
	_check(str(family_preset.get("mode", "")) == PaintballMatchConfig.MODE_COLOR_CONTROL,
		"Family presets preserve the host's selected objective mode")


func _test_capture_simulation() -> void:
	var control := PaintballColorControlRules.new()
	var zones := control.configure([_zone("alpha", "Mixing Floor", Vector3.ZERO)])
	_check(zones.size() == 1, "Objective authority accepts one sanitized zone")
	var red_only := {
		1: {"position": Vector3.ZERO, "team": PaintballMatchRules.Team.RED, "active": true},
	}
	var captured := false
	for second in 6:
		for event in control.tick(1.0, red_only):
			captured = captured or str(event.get("type", "")) == "captured"
	var state := control.get_snapshot()[0]
	_check(captured and int(state.get("owner_team", 0)) == PaintballMatchRules.Team.RED,
		"An uncontested player captures a neutral zone in six bounded seconds")

	var contested := red_only.duplicate(true)
	contested[2] = {"position": Vector3(0.5, 0.0, 0.0), "team": PaintballMatchRules.Team.BLUE, "active": true}
	var contested_events := control.tick(1.0, contested)
	state = control.get_snapshot()[0]
	_check(bool(state.get("contested", false)) and control.is_contested(),
		"Opposing players pause capture and mark the zone contested")
	_check(not contested_events.any(func(event: Dictionary) -> bool: return str(event.get("type", "")) == "points"),
		"Contesting an owned zone also denies its scoring tick")

	var blue_only := {
		2: {"position": Vector3.ZERO, "team": PaintballMatchRules.Team.BLUE, "active": true},
	}
	for second in 6:
		control.tick(1.0, blue_only)
	state = control.get_snapshot()[0]
	_check(int(state.get("owner_team", 0)) == PaintballMatchRules.Team.BLUE,
		"An opposing team can take over an owned zone")
	control.reset()
	state = control.get_snapshot()[0]
	_check(int(state.get("owner_team", -1)) == PaintballMatchRules.Team.NONE,
		"Round reset returns every control zone to neutral")


func _test_match_rules_scoring_and_overtime() -> void:
	var rules := _new_control_rules(3)
	_check(rules.start_match(), "Color Control starts through the ordinary authoritative match lifecycle")
	var tag := rules.try_accept_tag(1, 2)
	_check(bool(tag.get("accepted", false)), "Tags remain legal during Color Control")
	_check(int((rules.get_snapshot().get("team_scores", {}) as Dictionary).get("Red", -1)) == 0,
		"Tags record player performance but do not replace objective scoring")
	# Let the tagged blue player respawn away from the zone while red captures.
	for second in 9:
		rules.tick(1.0, {1: Vector3.ZERO, 2: Vector3(20.0, 0.0, 20.0)})
	var snapshot := rules.get_snapshot()
	_check(int((snapshot.get("team_scores", {}) as Dictionary).get("Red", 0)) >= 3,
		"Owned zones award one server-owned point per second")
	_check(int(snapshot.get("phase", 0)) in [PaintballMatchRules.Phase.ROUND_OVER, PaintballMatchRules.Phase.MATCH_OVER],
		"Objective score limit ends the round through the shared result flow")
	_check(str((snapshot.get("last_round_result", {}) as Dictionary).get("reason", "")) == "Control Limit",
		"Results explain that the objective limit ended the round")

	var overtime_rules := _new_control_rules(100)
	overtime_rules.start_match()
	var both_teams := {1: Vector3.ZERO, 2: Vector3(0.5, 0.0, 0.0)}
	for second in 10:
		overtime_rules.tick(1.0, both_teams)
	snapshot = overtime_rules.get_snapshot()
	_check(bool(snapshot.get("overtime", false)) and int(snapshot.get("phase", 0)) == PaintballMatchRules.Phase.PLAYING,
		"A contested zone keeps the round alive at zero on the server clock")
	overtime_rules.tick(0.1, {1: Vector3.ZERO, 2: Vector3(20.0, 0.0, 20.0)})
	_check(int(overtime_rules.get_snapshot().get("phase", 0)) == PaintballMatchRules.Phase.ROUND_OVER,
		"Overtime ends immediately after the final contest is resolved")


func _new_control_rules(score_limit: int) -> PaintballMatchRules:
	var rules := PaintballMatchRules.new({
		"mode": PaintballMatchConfig.MODE_COLOR_CONTROL,
		"time_limit_seconds": 10.0,
		"score_limit": score_limit,
		"countdown_seconds": 0.0,
		"round_over_seconds": 1.0,
		"respawn_delay": 0.25,
		"spawn_invulnerability": false,
	})
	rules.sync_roster({
		1: {"name": "Red Player", "team": "Red"},
		2: {"name": "Blue Player", "team": "Blue"},
	})
	rules.configure_color_control_zones([_zone("alpha", "Mixing Floor", Vector3.ZERO)])
	return rules


func _test_map_contracts() -> void:
	var loader := PaintballMapLoader.new()
	root.add_child(loader)
	for map_id in PaintballMatchConfig.map_ids():
		var arena := loader.load_map(map_id)
		await physics_frame
		var zones := arena.get_color_control_zones()
		_check(zones.size() == 3, "%s supplies three readable objective lanes" % map_id)
		var unique_ids: Dictionary = {}
		for zone in zones:
			var position := zone.get("position", Vector3.INF) as Vector3
			unique_ids[str(zone.get("id", ""))] = true
			_check(position.is_finite(), "%s objective positions are finite" % map_id)
			_check(absf(position.x) < arena.arena_half_width and absf(position.z) < arena.arena_half_depth,
				"%s objectives stay inside authoritative arena bounds" % map_id)
		_check(unique_ids.size() == 3, "%s objective IDs are unique" % map_id)
		if map_id == PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE:
			var elevated := 0
			for zone in zones:
				if (zone.get("position", Vector3.ZERO) as Vector3).y > 3.0:
					elevated += 1
			_check(elevated == 2, "Warehouse Color Control uses both catwalks and the ground floor")
		if map_id == PaintballMatchConfig.MAP_PINEWATCH_HEIGHTS:
			var elevated := 0
			for zone in zones:
				if (zone.get("position", Vector3.ZERO) as Vector3).y > 3.0:
					elevated += 1
			_check(elevated == 2, "Pinewatch Color Control uses both tree forts and Fern Hollow")
		if map_id == PaintballMatchConfig.MAP_PRISMFALL_CITADEL:
			var elevation_bands: Dictionary = {}
			for zone in zones:
				var height := (zone.get("position", Vector3.ZERO) as Vector3).y
				elevation_bands["ground" if height < 1.0 else ("rampart" if height < 6.0 else "crown")] = true
			_check(elevation_bands.size() == 3, "Prismfall Color Control contests all three playable levels")
	loader.queue_free()
	await process_frame


func _test_presentation_contract() -> void:
	var definitions := [
		_zone("alpha", "Left", Vector3(-5.0, 0.08, 0.0)),
		_zone("bravo", "Center", Vector3.ZERO),
		_zone("charlie", "Right", Vector3(5.0, 0.08, 0.0)),
	]
	var presenter := PaintballColorControlPresenter.new()
	root.add_child(presenter)
	presenter.configure(definitions)
	presenter.apply_snapshot(PaintballColorControlRules.new().configure(definitions))
	_check(presenter.get_zone_visual_count() == 3, "World presentation creates one bounded visual per objective")
	_check(presenter.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Objective presentation adds no client-side collision authority")
	_check(presenter.find_children("*", "Light3D", true, false).is_empty(),
		"Objective presentation adds no per-zone lights")
	_check(presenter.find_children("*", "GPUParticles3D", true, false).is_empty(),
		"Objective presentation adds no runtime GPU particles")

	var hud := HUD_SCENE.instantiate() as NetworkHUD
	root.add_child(hud)
	await process_frame
	hud.set_color_control_state(PaintballMatchConfig.MODE_COLOR_CONTROL, PaintballColorControlRules.new().configure(definitions), true)
	_check(hud.objective_panel.visible and hud.objective_title_label.text.contains("OVERTIME"),
		"HUD exposes readable objective state and overtime")
	hud.set_color_control_state(PaintballMatchConfig.MODE_TEAM, [], false)
	_check(not hud.objective_panel.visible, "Objective HUD stays hidden in traditional modes")
	presenter.queue_free()
	hud.queue_free()
	await process_frame


func _test_live_authoritative_match() -> void:
	var network := root.get_node_or_null("NetworkManager")
	_check(network != null, "NetworkManager is available for the live objective match")
	if network == null:
		return
	network.set("automatic_scene_changes", false)
	network.call(&"leave_session", false)
	await process_frame
	_check(int(network.call(&"host_game", "Control Host", "Phase 6 Control", 4)) == OK,
		"Listen server opens a four-player Color Control lobby")
	_check(bool(network.call(&"update_match_settings", {
		"mode": PaintballMatchConfig.MODE_COLOR_CONTROL,
		"map": PaintballMatchConfig.MAP_PRACTICE_ARENA,
		"bot_count": 3,
		"bot_difficulty": PaintballMatchConfig.BOT_DIFFICULTY_CHALLENGING,
		"countdown_seconds": 0.0,
		"time_limit_seconds": 60,
		"score_limit": 20,
		"spawn_invulnerability": false,
		"infinite_paintballs": true,
	})), "Host replicates Color Control and fills empty seats with bots")
	_check(bool(network.call(&"start_match")), "Ready host starts Color Control through the production transition")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	var ready := await _wait_until(
		func() -> bool:
			return bool(network.get("match_ready_released")) and match_scene.player_nodes.size() == 4 \
				and match_scene.match_rules != null and match_scene.get("_objective_presenter") != null,
		8000
	)
	_check(ready, "Production match creates players, rules, and three objective visuals")
	if ready:
		var presenter := match_scene.get("_objective_presenter") as PaintballColorControlPresenter
		_check(presenter.get_zone_visual_count() == 3, "Live clients render the replicated three-zone contract")
		var bots_have_orders := true
		for player_variant in match_scene.player_nodes.values():
			var player := player_variant as NetworkPaintballPlayer
			if player != null and player.is_bot_controlled:
				bots_have_orders = bots_have_orders and bool(match_scene.get_bot_objective_target(player).get("valid", false))
		_check(bots_have_orders, "Every server bot receives an attack/defend objective destination")

		# Freeze bot decisions only for this deterministic scoring probe, place the
		# authoritative host in Alpha, and let the ordinary server clock sample the
		# real CharacterBody positions. Bot routing itself remains covered above.
		for brain_variant in (match_scene.get("_bot_brains") as Dictionary).values():
			(brain_variant as PaintballBotBrain).set_physics_process(false)
		for player_variant in match_scene.player_nodes.values():
			var player := player_variant as NetworkPaintballPlayer
			if player != null and player.is_bot_controlled:
				player.global_position = Vector3(0.0, 0.05, -12.0)
				player.velocity = Vector3.ZERO
		var alpha := (match_scene.arena.get_color_control_zones()[0] as Dictionary).get("position", Vector3.ZERO) as Vector3
		var host_player := match_scene.player_nodes.get(1) as NetworkPaintballPlayer
		host_player.global_position = alpha + Vector3(0.0, 0.02, 0.0)
		host_player.velocity = Vector3.ZERO
		var server_scored := await _wait_until(
			func() -> bool:
				var scores := match_scene.match_rules.get_snapshot().get("team_scores", {}) as Dictionary
				return int(scores.get("Red", 0)) > 0,
			9000
		)
		_check(server_scored, "Production server samples real bodies, captures Alpha, and awards objective score")
		_check((match_scene.hud.get("_events") as Array).any(func(message: String) -> bool: return message.contains("captured")),
			"Reliable capture announcement reaches the local event feed")
	await _cleanup_audio(match_scene)
	network.call(&"leave_session", false, "Phase 6 objective smoke complete")
	match_scene.queue_free()
	await process_frame
	await process_frame
	_check(int(network.get("state")) == 0, "Color Control match closes without stale transport state")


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


func _zone(zone_id: String, zone_name: String, position: Vector3) -> Dictionary:
	return {"id": zone_id, "name": zone_name, "position": position, "radius": 3.25}


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		print("  FAIL: ", description)
		_failures.append(description)
