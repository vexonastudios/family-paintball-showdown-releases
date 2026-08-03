extends SceneTree
## Server-authoritative one-life team elimination, lobby, and HUD checks.

const MENU_SCENE: PackedScene = preload("res://scenes/menus/network_menu.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/network_hud.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Last Team Standing] Starting one-life team checks")
	_test_mode_contract()
	_test_authoritative_elimination()
	await _test_lobby_contract()
	await _test_hud_contract()
	if _failures.is_empty():
		print("[Last Team Standing] One-life team checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_mode_contract() -> void:
	_check(
		PaintballMatchConfig.normalize_mode("Elimination") == PaintballMatchConfig.MODE_LAST_TEAM_STANDING,
		"Elimination has a stable Last Team Standing network identifier"
	)
	_check(
		PaintballMatchConfig.is_team_mode(PaintballMatchConfig.MODE_LAST_TEAM_STANDING),
		"Last Team Standing keeps balanced Red and Blue teams"
	)
	var sanitized := PaintballMatchConfig.sanitize_lobby_settings({
		"mode": PaintballMatchConfig.MODE_LAST_TEAM_STANDING,
		"score_limit": 99,
		"round_count": 7,
		"friendly_fire": true,
	})
	_check(int(sanitized.get("score_limit", 0)) == 1, "The one-life mode has no editable score race")
	_check(int(sanitized.get("round_count", 0)) == 1, "One surviving team decides the complete match")
	_check(not bool(sanitized.get("friendly_fire", true)), "Teammates cannot eliminate one another")


func _test_authoritative_elimination() -> void:
	var rules := PaintballMatchRules.new({
		"mode": PaintballMatchConfig.MODE_LAST_TEAM_STANDING,
		"time_limit_seconds": 120.0,
		"score_limit": 50,
		"round_count": 5,
		"friendly_fire": true,
		"countdown_seconds": 0.0,
		"round_over_seconds": 0.1,
		"spawn_invulnerability": false,
	})
	rules.sync_roster({
		1: {"name": "Red One", "team": "Red"},
		2: {"name": "Blue One", "team": "Blue"},
		3: {"name": "Red Two", "team": "Red"},
		4: {"name": "Blue Two", "team": "Blue"},
	})
	var respawn_counter := {"count": 0}
	rules.player_respawned.connect(func(_peer_id: int) -> void: respawn_counter["count"] += 1)
	_check(rules.start_match(), "The authoritative match starts through the ordinary countdown flow")
	var opening_scores := rules.get_snapshot().get("team_scores", {}) as Dictionary
	_check(
		int(opening_scores.get("Red", 0)) == 2 and int(opening_scores.get("Blue", 0)) == 2,
		"The HUD score contract begins with each team's active-player count"
	)

	var first_tag := rules.try_accept_tag(1, 2)
	_check(bool(first_tag.get("accepted", false)), "An opposing player can use the target's only life")
	_check(is_zero_approx(float(first_tag.get("respawn_seconds", -1.0))), "Eliminated players receive no respawn deadline")
	_check(rules.is_player_out(2), "The first eliminated player remains Out while teammates continue")
	rules.tick(10.0)
	_check(rules.is_player_out(2) and int(respawn_counter.get("count", -1)) == 0,
		"Time passing never respawns an eliminated player")
	var survivor_scores := rules.get_snapshot().get("team_scores", {}) as Dictionary
	_check(
		int(survivor_scores.get("Red", 0)) == 2 and int(survivor_scores.get("Blue", 0)) == 1,
		"Every accepted tag immediately updates the active-player count"
	)

	var final_tag := rules.try_accept_tag(3, 4)
	_check(bool(final_tag.get("accepted", false)), "The final opposing player can be eliminated")
	var round_snapshot := rules.get_snapshot()
	_check(int(round_snapshot.get("phase", -1)) == PaintballMatchRules.Phase.ROUND_OVER,
		"The round ends immediately when one team has no active players")
	var round_result := round_snapshot.get("last_round_result", {}) as Dictionary
	_check(str(round_result.get("winner", "")).contains("Red"), "The surviving team is announced as the winner")
	_check(str(round_result.get("reason", "")) == "Last Team Standing",
		"Results clearly identify the elimination win condition")
	rules.tick(0.2)
	var match_snapshot := rules.get_snapshot()
	_check(int(match_snapshot.get("phase", -1)) == PaintballMatchRules.Phase.MATCH_OVER,
		"The one decisive round advances to the standard winner showcase")
	_check(str((match_snapshot.get("match_result", {}) as Dictionary).get("winner", "")).contains("Red"),
		"The match result retains the surviving team")


func _test_lobby_contract() -> void:
	var menu := MENU_SCENE.instantiate()
	root.add_child(menu)
	for frame in 3:
		await process_frame
	var panel := menu.get_node("%MatchSettingsPanel") as PaintballMatchSettingsPanel
	panel.apply_server_settings({
		"match_settings": {
			"mode": PaintballMatchConfig.MODE_LAST_TEAM_STANDING,
			"time_limit_seconds": 480,
			"score_limit": 99,
			"respawn_delay": 5.0,
			"round_count": 7,
			"friendly_fire": true,
			"map": PaintballMatchConfig.MAP_PRISMFALL_CITADEL,
		},
	}, true, PaintballMatchConfig.MAP_PRISMFALL_CITADEL_DISPLAY)
	_check(not (menu.get_node("%ScoreLabel") as Label).visible, "Lobby hides the irrelevant score-limit control")
	_check(not (menu.get_node("%RespawnLabel") as Label).visible, "Lobby hides the irrelevant respawn control")
	_check(not (menu.get_node("%RoundsLabel") as Label).visible, "Lobby presents one decisive match instead of round count")
	var settings := panel.build_settings()
	_check(int(settings.get("score_limit", 0)) == 1 and int(settings.get("round_count", 0)) == 1,
		"Host settings cannot accidentally weaken the one-life rules")
	_check(not bool(settings.get("friendly_fire", true)), "Host settings keep team elimination family-safe")
	menu.queue_free()
	await process_frame


func _test_hud_contract() -> void:
	var hud := HUD_SCENE.instantiate() as NetworkHUD
	root.add_child(hud)
	await process_frame
	hud.set_match_scores(PaintballMatchConfig.MODE_LAST_TEAM_STANDING, {"Red": 3, "Blue": 1})
	_check(hud.local_score_label.text.contains("ALIVE") and hud.local_score_label.text.contains("RED 3"),
		"The compact match HUD shows survivors rather than ordinary tag points")
	hud.show_out_state(0.0, false, true)
	_check(hud.respawn_label.text.contains("One life used"),
		"Eliminated players are told they are watching the rest of their team")
	var scoreboard_text := PaintballMatchHUDFormatter.scoreboard({}, {}, PaintballMatchConfig.MODE_LAST_TEAM_STANDING, 1, false)
	_check(scoreboard_text.begins_with("LAST TEAM STANDING"), "The held scoreboard names the selected mode")
	hud.queue_free()
	await process_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
		return
	_failures.append(description)
	push_error(description)
