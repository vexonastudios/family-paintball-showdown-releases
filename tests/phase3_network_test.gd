extends SceneTree
## Phase 3 authoritative-rules and LAN integration checks. Run through
## tests/run_phase3_tests.ps1 so each peer receives isolated save data.

const STATE_OFFLINE := 0
const STATE_LOBBY := 2
const STATE_IN_MATCH := 3

var _arguments: Dictionary = {}
var _checks: Array[Dictionary] = []
var _failures: Array[String] = []
var _network: Node = null
var _details: Dictionary = {}
var _started_msec := 0


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	_started_msec = Time.get_ticks_msec()
	_arguments = _parse_arguments()
	_network = root.get_node_or_null("NetworkManager")
	_check(_network != null, "NetworkManager autoload is available")
	if _network == null:
		_finish()
		return
	_network.set("automatic_scene_changes", false)
	_network.call(&"leave_session", false)
	await process_frame

	match _scenario():
		"settings-write":
			await _run_settings_write()
		"settings-read":
			await _run_settings_read()
		"lobby":
			await _run_lobby()
		"rules":
			await _run_rules()
		"match":
			await _run_match()
		_:
			_check(false, "A known Phase 3 test scenario was supplied")
	_finish()


func _run_settings_write() -> void:
	if not _start_host(2, "Phase 3 Settings"):
		return
	var accepted := bool(_network.call(&"update_match_settings", {
		"mode": "ffa",
		"time_limit_seconds": 99_999,
		"score_limit": -8,
		"respawn_delay": 0.1,
		"infinite_paintballs": true,
		"friendly_fire": true,
		"round_count": 99,
		"spawn_invulnerability": false,
		"spawn_invulnerability_seconds": 99.0,
		"countdown_seconds": -3.0,
		"map": "unknown_map",
	}))
	_check(accepted, "Host can update match settings while in the lobby")
	var settings := _settings()
	_assert_sanitized_persisted_settings(settings)
	_check(str((_network.get("server_info") as Dictionary).get("mode", "")) == "Free-for-All", "Friendly game-mode label follows the sanitized FFA setting")
	var save_data := root.get_node_or_null("SaveDataManager")
	_check(save_data != null, "SaveDataManager autoload is available")
	if save_data != null:
		var saved := save_data.call(&"get_host_match_settings") as Dictionary
		_check(saved == settings, "Sanitized host settings are written to the local profile immediately")
	_network.call(&"leave_session", false)
	await _wait_seconds(0.2)


func _run_settings_read() -> void:
	if not _start_host(2, "Phase 3 Remembered"):
		return
	var settings := _settings()
	_assert_sanitized_persisted_settings(settings)
	_check(str((_network.get("server_info") as Dictionary).get("mode", "")) == "Free-for-All", "A later game restores the remembered mode")
	_check(str(((_network.get("players") as Dictionary).get(1, {}) as Dictionary).get("team", "")) == "Solo", "Remembered FFA settings assign the new host to Solo")
	_network.call(&"leave_session", false)
	await _wait_seconds(0.2)


func _assert_sanitized_persisted_settings(settings: Dictionary) -> void:
	_check(str(settings.get("mode", "")) == "ffa", "Mode is normalized to FFA")
	_check(int(settings.get("time_limit_seconds", -1)) == 1800, "Time limit is clamped to 30 minutes")
	_check(int(settings.get("score_limit", -1)) == 1, "Score limit is clamped to one")
	_check(is_equal_approx(float(settings.get("respawn_delay", -1.0)), 1.0), "Respawn delay is clamped to one second")
	_check(bool(settings.get("infinite_paintballs", false)), "Infinite-paintball preference is retained")
	_check(not bool(settings.get("friendly_fire", true)), "FFA always disables the team friendly-fire option")
	_check(int(settings.get("round_count", -1)) == 7, "Round count is clamped to seven")
	_check(not bool(settings.get("spawn_invulnerability", true)), "Spawn-protection toggle is retained")
	_check(is_equal_approx(float(settings.get("spawn_invulnerability_seconds", -1.0)), 5.0), "Spawn-protection duration is clamped to five seconds")
	_check(is_zero_approx(float(settings.get("countdown_seconds", -1.0))), "Countdown is clamped to zero")
	_check(str(settings.get("map", "")) == PaintballMatchConfig.DEFAULT_MAP, "Unknown maps fall back to the default warehouse")


func _run_lobby() -> void:
	if _role() == "host":
		await _run_lobby_host()
	elif _role() == "client":
		await _run_lobby_client()
	else:
		_check(false, "Lobby scenario role is host or client")


func _run_lobby_host() -> void:
	if not _start_host(2, "Phase 3 Lobby"):
		return
	if not await _wait_for_player_count(2, 8000):
		return
	_assert_balanced_team_roster()
	var remote_ids := _remote_peer_ids()
	_check(remote_ids.size() == 1, "Host identifies the joined child by authoritative peer ID")
	if remote_ids.size() != 1:
		return
	var child_id := remote_ids[0]
	var roster := _network.get("players") as Dictionary
	_assert_network_family_profiles(roster)
	var host_team := str((roster.get(1, {}) as Dictionary).get("team", ""))
	var child_team_before := str((roster.get(child_id, {}) as Dictionary).get("team", ""))
	_check(host_team != child_team_before, "Two-player Team Paintball starts on opposing teams")
	_check(bool(_network.call(&"request_team_change", child_id, host_team)), "Host can move a selected child to the requested team")
	roster = _network.get("players") as Dictionary
	var child_team_after := str((roster.get(child_id, {}) as Dictionary).get("team", ""))
	var host_team_after := str((roster.get(1, {}) as Dictionary).get("team", ""))
	_check(child_team_after == host_team, "Selected child receives the requested team")
	_check(host_team_after == child_team_before, "Automatic swap preserves a balanced two-player match")
	_assert_balanced_team_roster()

	_check(bool(_network.call(&"update_match_settings", {
		"mode": "ffa",
		"time_limit_seconds": 90,
		"score_limit": 12,
		"respawn_delay": 2.5,
		"friendly_fire": true,
		"round_count": 2,
		"spawn_invulnerability": true,
		"spawn_invulnerability_seconds": 1.5,
	})), "Host can switch the lobby to Free-for-All")
	_check(await _wait_until(func() -> bool: return _all_players_on_team("Solo"), 1500), "FFA assigns every connected player to Solo")
	var ffa_settings := _settings()
	_check(str(ffa_settings.get("mode", "")) == "ffa", "Authoritative lobby stores FFA mode")
	_check(int(ffa_settings.get("time_limit_seconds", 0)) == 90, "Authoritative lobby stores a custom time limit")
	_check(int(ffa_settings.get("score_limit", 0)) == 12, "Authoritative lobby stores a custom FFA score limit")
	_check(is_equal_approx(float(ffa_settings.get("respawn_delay", 0.0)), 2.5), "Authoritative lobby stores a custom respawn delay")
	_check(not bool(ffa_settings.get("friendly_fire", true)), "FFA strips irrelevant friendly fire even when requested")
	_check(int(ffa_settings.get("round_count", 0)) == 2, "Authoritative lobby stores the round count")
	_touch_coordination_marker("ffa-ready", "ffa settings synchronized")
	if not await _wait_for_coordination_marker("client-ffa-captured", 7000):
		return

	_check(bool(_network.call(&"update_match_settings", {"mode": "team", "friendly_fire": false})), "Host can return the same lobby to Team Paintball")
	_assert_balanced_team_roster()
	_touch_coordination_marker("team-returned", "team settings synchronized")
	if not await _wait_for_coordination_marker("client-team-captured", 7000):
		return
	_capture_state()
	_network.call(&"leave_session", false)
	await _wait_seconds(0.25)


func _run_lobby_client() -> void:
	if not _start_client():
		return
	if not await _wait_for_player_count(2, 8000):
		return
	_assert_network_family_profiles(_network.get("players") as Dictionary)
	_check(not bool(_network.call(&"update_match_settings", {"mode": "ffa"})), "Client cannot change authoritative match settings")
	var local_id := int(_network.call(&"get_local_peer_id"))
	_check(not bool(_network.call(&"request_team_change", local_id, "Red")), "Client cannot move itself between teams")
	if not await _wait_for_coordination_marker("ffa-ready", 7000):
		return
	var ffa_arrived := await _wait_until(
		func() -> bool:
			return str(_settings().get("mode", "")) == "ffa" and _all_players_on_team("Solo"),
		3000
	)
	_check(ffa_arrived, "Client receives sanitized FFA settings and Solo assignments")
	_check(not bool(_settings().get("friendly_fire", true)), "Client receives the server-forced FFA friendly-fire value")
	_touch_coordination_marker("client-ffa-captured", "client saw ffa")
	if not await _wait_for_coordination_marker("team-returned", 7000):
		return
	var team_arrived := await _wait_until(
		func() -> bool:
			return str(_settings().get("mode", "")) == "team" and _teams_are_balanced(),
		3000
	)
	_check(team_arrived, "Client receives restored Team Paintball settings and balanced assignments")
	_capture_state()
	_touch_coordination_marker("client-team-captured", "client saw teams")
	var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 7000)
	_check(host_closed, "Client exits cleanly when the Phase 3 lobby host closes")


func _run_rules() -> void:
	# Filled with direct PaintballMatchRules assertions after the production API
	# is present. Keeping this scenario explicit makes an absent rules layer fail,
	# rather than silently reducing Phase 3 coverage.
	var script: Variant = load("res://scripts/game_modes/match_rules.gd")
	_check(script != null, "Authoritative PaintballMatchRules script loads")
	if script == null:
		return
	await _run_direct_rules_cases(script)


func _run_direct_rules_cases(script: Script) -> void:
	# PaintballMatchRules is intentionally a pure RefCounted service. These tests
	# drive server time explicitly, so no frame-rate or wall-clock timing can make
	# an authority result flaky.
	var sanitized: RefCounted = script.new({
		"mode": "ffa",
		"time_limit_seconds": 99_999.0,
		"score_limit": -1,
		"respawn_delay_seconds": -5.0,
		"friendly_fire": true,
		"round_count": 99,
		"spawn_invulnerability_enabled": false,
		"spawn_invulnerability_seconds": 99.0,
		"countdown_seconds": -2.0,
		"round_over_seconds": 99.0,
		"map": "not_shipped",
	})
	var clean_settings := sanitized.call(&"get_settings") as Dictionary
	_check(str(clean_settings.get("mode_name", "")) == "ffa", "Rules normalize the Free-for-All mode")
	_check(int(clean_settings.get("time_limit_seconds", 0)) == 1800, "Rules cap a round at 30 minutes")
	_check(int(clean_settings.get("score_limit", 0)) == 1, "Rules require at least one point")
	_check(is_equal_approx(float(clean_settings.get("respawn_delay_seconds", 0.0)), 0.25), "Rules enforce a positive respawn delay")
	_check(not bool(clean_settings.get("friendly_fire", true)), "Rules force friendly fire off in FFA")
	_check(int(clean_settings.get("round_count", 0)) == 9, "Rules cap a direct rules series at nine rounds")
	_check(not bool(clean_settings.get("spawn_invulnerability_enabled", true)), "Rules retain the spawn-protection toggle")
	_check(is_equal_approx(float(clean_settings.get("spawn_invulnerability_seconds", 0.0)), 5.0), "Rules cap spawn protection at five seconds")
	_check(is_zero_approx(float(clean_settings.get("countdown_seconds", -1.0))), "Rules clamp negative countdown time to zero")
	_check(is_equal_approx(float(clean_settings.get("round_over_seconds", 0.0)), 30.0), "Rules cap the results intermission")
	_check(str(clean_settings.get("map", "")) == PaintballMatchConfig.DEFAULT_MAP, "Rules reject unknown map identifiers")
	for map_id in PaintballMatchConfig.map_ids():
		var map_rules: RefCounted = script.new({"map": map_id})
		var map_settings := map_rules.call(&"get_settings") as Dictionary
		_check(str(map_settings.get("map", "")) == map_id, "Rules retain shipped map identifier: %s" % map_id)

	var countdown_rules: RefCounted = script.new({
		"mode": "team",
		"time_limit_seconds": 10.0,
		"score_limit": 5,
		"countdown_seconds": 1.0,
		"spawn_invulnerability_enabled": false,
	})
	countdown_rules.call(&"sync_roster", {1: {"name": "Adult", "team": "Red"}, 2: {"name": "River", "team": "Blue"}})
	var round_start_events := {"count": 0}
	countdown_rules.connect(&"round_started", func(_round: int) -> void: round_start_events["count"] = int(round_start_events["count"]) + 1)
	_check(bool(countdown_rules.call(&"start_match")), "Rules start a configured countdown")
	_check(str((countdown_rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Countdown", "Nonzero countdown stays outside Playing")
	_check(not bool(countdown_rules.call(&"record_shot", 1)), "Server rejects shots during countdown")
	_check(not bool((countdown_rules.call(&"try_accept_tag", 1, 2) as Dictionary).get("accepted", true)), "Server rejects tags during countdown")
	countdown_rules.call(&"tick", -1.0)
	countdown_rules.call(&"tick", NAN)
	countdown_rules.call(&"tick", INF)
	_check(is_equal_approx(float(countdown_rules.call(&"get_phase_seconds_remaining")), 1.0), "Invalid tick values cannot advance server time")
	countdown_rules.call(&"tick", 0.999)
	_check(str((countdown_rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Countdown", "Countdown remains gated just before its boundary")
	countdown_rules.call(&"tick", 0.002)
	_check(str((countdown_rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Playing", "Crossing countdown boundary enters Playing")
	_check(int(round_start_events["count"]) == 1, "Countdown starts the round exactly once")
	var detached_snapshot := countdown_rules.call(&"get_snapshot") as Dictionary
	var detached_players := detached_snapshot.get("players", {}) as Dictionary
	var detached_one := detached_players.get(1, {}) as Dictionary
	detached_one["score"] = 999
	detached_players[1] = detached_one
	detached_snapshot["players"] = detached_players
	_check(int((countdown_rules.call(&"get_player_state", 1) as Dictionary).get("score", -1)) == 0, "Mutating a returned snapshot cannot alter authoritative state")

	var team_rules: RefCounted = script.new({
		"mode": "team",
		"time_limit_seconds": 10.0,
		"score_limit": 2,
		"respawn_delay_seconds": 0.5,
		"friendly_fire": false,
		"round_count": 2,
		"spawn_invulnerability_enabled": false,
		"countdown_seconds": 0.0,
		"round_over_seconds": 0.0,
	})
	team_rules.call(&"sync_roster", {
		1: {"name": "Adult", "team": "Red"},
		2: {"name": "River", "team": "Blue"},
		3: {"name": "Sky", "team": "Red"},
		4: {"name": "Rowan", "team": "Blue"},
	})
	Phase3RulesAssertions.assert_team_coherence(team_rules, "Team rules balance numeric and display teams", _check)
	_check(bool(team_rules.call(&"host_move_player", 2, 1)), "Rules let the host move a player to Red before play")
	Phase3RulesAssertions.assert_team_coherence(team_rules, "Host team move keeps numeric and display teams coherent", _check)
	var moved := team_rules.call(&"get_player_state", 2) as Dictionary
	_check(int(moved.get("team", -1)) == 1 and str(moved.get("team_name", "")) == "Red", "Host-selected player receives Red and another player is swapped for balance")
	var canonical_rules: RefCounted = script.new({"mode": "team"})
	canonical_rules.call(&"sync_roster", {
		1: {"name": "Adult", "team": "Red"},
		2: {"name": "River", "team": "Red"},
		3: {"name": "Sky", "team": "Blue"},
		4: {"name": "Rowan", "team": "Blue"},
	})
	_check(
		int((canonical_rules.call(&"get_player_state", 1) as Dictionary).get("team", 0)) == 1
		and int((canonical_rules.call(&"get_player_state", 2) as Dictionary).get("team", 0)) == 1
		and int((canonical_rules.call(&"get_player_state", 3) as Dictionary).get("team", 0)) == 2
		and int((canonical_rules.call(&"get_player_state", 4) as Dictionary).get("team", 0)) == 2,
		"Match rules preserve the lobby authority's valid balanced host-selected teams"
	)

	_check(bool(team_rules.call(&"start_match")), "Team match starts from an authoritative roster")
	var playing := team_rules.call(&"get_snapshot") as Dictionary
	_check(str(playing.get("phase_name", "")) == "Playing", "Zero countdown enters Playing immediately")
	_check(int(playing.get("round_number", 0)) == 1, "The first round is authoritative")
	_check(not bool(team_rules.call(&"host_move_player", 1, 2)), "Team assignments are locked once play starts")
	_check(bool(team_rules.call(&"record_shot", 1)), "Active player shot is counted by the server rules")
	_check(not bool(team_rules.call(&"record_shot", 99)), "Unknown player cannot report a shot")
	var self_tag := team_rules.call(&"try_accept_tag", 1, 1) as Dictionary
	_check(not bool(self_tag.get("accepted", true)), "A player cannot tag itself")

	var state_one := team_rules.call(&"get_player_state", 1) as Dictionary
	var teammate_id := Phase3RulesAssertions.peer_on_team(team_rules, int(state_one.get("team", 0)), 1)
	var opponent_id := Phase3RulesAssertions.peer_not_on_team(team_rules, int(state_one.get("team", 0)))
	_check(teammate_id > 0 and opponent_id > 0, "Rules test roster includes a teammate and opponent")
	var friendly_rejected := team_rules.call(&"try_accept_tag", 1, teammate_id) as Dictionary
	_check(not bool(friendly_rejected.get("accepted", true)), "Friendly fire off rejects a teammate tag")
	var accepted := team_rules.call(&"try_accept_tag", 1, opponent_id) as Dictionary
	_check(bool(accepted.get("accepted", false)), "Opponent tag is accepted during Team Paintball")
	_check(bool(accepted.get("counts_for_score", false)), "Opponent tag awards one point")
	var shooter_state := team_rules.call(&"get_player_state", 1) as Dictionary
	var tagged_state := team_rules.call(&"get_player_state", opponent_id) as Dictionary
	_check(int(shooter_state.get("score", 0)) == 1 and int(shooter_state.get("tags", 0)) == 1 and int(shooter_state.get("hits", 0)) == 1, "Accepted opponent tag increments only server-owned shooter totals")
	_check(int(tagged_state.get("times_tagged", 0)) == 1 and bool(tagged_state.get("is_out", false)), "Tagged player becomes Out and records one time tagged")
	_check(not bool(team_rules.call(&"record_shot", opponent_id)), "Out player cannot report a shot")
	var duplicate_tag := team_rules.call(&"try_accept_tag", 1, opponent_id) as Dictionary
	_check(not bool(duplicate_tag.get("accepted", true)), "An already-Out player cannot be tagged twice")

	var respawn_events := {"count": 0, "peer_id": 0}
	team_rules.connect(&"player_respawned", func(peer_id: int) -> void:
		respawn_events["count"] = int(respawn_events["count"]) + 1
		respawn_events["peer_id"] = peer_id
	)
	team_rules.call(&"tick", 0.49)
	_check(bool(team_rules.call(&"is_player_out", opponent_id)), "Player remains Out just before the authoritative respawn deadline")
	team_rules.call(&"tick", 0.02)
	_check(not bool(team_rules.call(&"is_player_out", opponent_id)), "Player respawns when server time crosses the deadline")
	_check(int(respawn_events["count"]) == 1 and int(respawn_events["peer_id"]) == opponent_id, "Exactly one respawn event identifies the tagged player")
	team_rules.call(&"tick", 0.5)
	_check(int(respawn_events["count"]) == 1, "Respawn event is not repeated on later ticks")

	var round_finisher := team_rules.call(&"try_accept_tag", 1, opponent_id) as Dictionary
	_check(bool(round_finisher.get("accepted", false)), "A second legal tag reaches the configured team score limit")
	var round_over := team_rules.call(&"get_snapshot") as Dictionary
	_check(str(round_over.get("phase_name", "")) == "Round Over", "Score limit closes the round exactly once")
	var first_result := round_over.get("last_round_result", {}) as Dictionary
	_check(str(first_result.get("reason", "")) == "Score Limit", "Round result records the score-limit reason")
	_check(str(first_result.get("title", "")) == "Round Over", "Round result uses family-friendly Out terminology")
	_check(not bool(team_rules.call(&"record_shot", 1)), "Shots are frozen while the round result is shown")
	_check(bool(team_rules.call(&"skip_intermission")), "Host can advance immediately from the round result")
	var round_two := team_rules.call(&"get_snapshot") as Dictionary
	_check(str(round_two.get("phase_name", "")) == "Playing" and int(round_two.get("round_number", 0)) == 2, "Next round resets into Playing with the incremented round number")
	shooter_state = team_rules.call(&"get_player_state", 1) as Dictionary
	_check(int(shooter_state.get("tags", 0)) == 2 and int(shooter_state.get("round_score", -1)) == 0, "Next round preserves match totals while resetting round score")

	# Use the same scoring side again, with one authoritative respawn in between.
	_check(bool((team_rules.call(&"try_accept_tag", 1, opponent_id) as Dictionary).get("accepted", false)), "Round two accepts its first opponent tag")
	team_rules.call(&"tick", 0.51)
	_check(bool((team_rules.call(&"try_accept_tag", 1, opponent_id) as Dictionary).get("accepted", false)), "Round two accepts its score-limit tag after respawn")
	_check(str((team_rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Round Over", "Final configured round reaches Round Over")
	_check(bool(team_rules.call(&"skip_intermission")), "Host finalizes the series from the last round")
	var match_over := team_rules.call(&"get_snapshot") as Dictionary
	_check(str(match_over.get("phase_name", "")) == "Match Over", "Configured final round transitions to Match Over")
	var match_result := match_over.get("match_result", {}) as Dictionary
	_check(str(match_result.get("title", "")) == "Match Over", "Final result presents a positive Match Over title")
	_check(str(match_result.get("winner", "")).contains("wins the match"), "Final result identifies the winning team")
	var awards := match_result.get("awards", {}) as Dictionary
	_check(awards.has("most_accurate") and awards.has("most_tags") and awards.has("best_teamwork"), "Final result includes all three positive awards")
	Phase3RulesAssertions.assert_family_friendly_result(match_result, _check)
	_check(bool(team_rules.call(&"start_match")), "Match Over can begin a clean rematch")
	var rematch := team_rules.call(&"get_snapshot") as Dictionary
	shooter_state = team_rules.call(&"get_player_state", 1) as Dictionary
	_check(int(rematch.get("round_number", 0)) == 1 and str(rematch.get("phase_name", "")) == "Playing", "Rematch restarts at round one")
	_check(int(shooter_state.get("score", -1)) == 0 and int(shooter_state.get("round_wins", -1)) == 0, "Rematch clears prior match scores and round wins")

	var protected_rules: RefCounted = script.new({
		"mode": "ffa",
		"time_limit_seconds": 10.0,
		"score_limit": 99,
		"respawn_delay_seconds": 0.25,
		"round_count": 1,
		"spawn_invulnerability_enabled": true,
		"spawn_invulnerability_seconds": 0.5,
		"countdown_seconds": 0.0,
		"round_over_seconds": 0.0,
	})
	protected_rules.call(&"sync_roster", {1: {"name": "Adult", "team": "Red"}, 2: {"name": "River", "team": "Blue"}})
	Phase3RulesAssertions.assert_team_coherence(protected_rules, "FFA roster uses coherent Solo labels", _check)
	_check(bool(protected_rules.call(&"start_match")), "Protected FFA match starts")
	_check(bool(protected_rules.call(&"is_player_invulnerable", 2)), "Newly spawned player starts protected")
	var protected_tag := protected_rules.call(&"try_accept_tag", 1, 2) as Dictionary
	_check(not bool(protected_tag.get("accepted", true)) and str(protected_tag.get("reason", "")) == "Spawn protection", "Spawn protection rejects an otherwise valid hit")
	protected_rules.call(&"tick", 0.51)
	_check(not bool(protected_rules.call(&"is_player_invulnerable", 2)), "Protection expires only under server time")
	var ffa_tag := protected_rules.call(&"try_accept_tag", 1, 2) as Dictionary
	_check(bool(ffa_tag.get("accepted", false)) and bool(ffa_tag.get("counts_for_score", false)), "FFA awards a personal point after protection expires")
	_check(int(ffa_tag.get("shooter_round_score", 0)) == 1, "Accepted tags expose the authoritative round score for milestone callouts")
	var ffa_shooter := protected_rules.call(&"get_player_state", 1) as Dictionary
	_check(int(ffa_shooter.get("score", 0)) == 1, "FFA changes only the authoritative personal score")
	protected_rules.call(&"tick", 9.49)
	var timed_out := protected_rules.call(&"get_snapshot") as Dictionary
	_check(str(timed_out.get("phase_name", "")) == "Round Over", "Authoritative timer closes an FFA round at zero")
	_check(str((timed_out.get("last_round_result", {}) as Dictionary).get("reason", "")) == "Time Up", "Timed result clearly says Time Up")
	_check(is_zero_approx(float(timed_out.get("round_seconds_remaining", -1.0))), "Round timer never falls below zero")
	_check(bool(protected_rules.call(&"skip_intermission")), "Timed final round can finalize")
	Phase3RulesAssertions.assert_family_friendly_result((protected_rules.call(&"get_snapshot") as Dictionary).get("match_result", {}) as Dictionary, _check)

	var friendly_rules: RefCounted = script.new({
		"mode": "team",
		"time_limit_seconds": 10.0,
		"score_limit": 99,
		"friendly_fire": true,
		"spawn_invulnerability_enabled": false,
		"countdown_seconds": 0.0,
	})
	friendly_rules.call(&"sync_roster", {
		1: {"name": "Adult", "team": "Red"},
		2: {"name": "River", "team": "Blue"},
		3: {"name": "Sky", "team": "Red"},
		4: {"name": "Rowan", "team": "Blue"},
	})
	_check(bool(friendly_rules.call(&"start_match")), "Friendly-fire test round starts")
	var friendly_result := friendly_rules.call(&"try_accept_tag", 1, 3) as Dictionary
	_check(bool(friendly_result.get("accepted", false)), "Friendly fire on marks a teammate Out")
	_check(not bool(friendly_result.get("counts_for_score", true)), "Friendly tag awards no point")
	var friendly_shooter := friendly_rules.call(&"get_player_state", 1) as Dictionary
	var friendly_target := friendly_rules.call(&"get_player_state", 3) as Dictionary
	_check(int(friendly_shooter.get("score", -1)) == 0 and int(friendly_shooter.get("tags", -1)) == 0, "Friendly tag never increases shooter score or tag totals")
	_check(bool(friendly_target.get("is_out", false)) and int(friendly_target.get("times_tagged", 0)) == 1, "Friendly tag still produces one server-owned Out state")
	Phase3RulesAssertions.assert_family_friendly_result(friendly_result, _check)
	_details["rules_match_result"] = match_result
	_details["rules_ffa_result"] = (protected_rules.call(&"get_snapshot") as Dictionary).get("match_result", {})


func _run_match() -> void:
	if _role() == "host":
		await _run_match_host()
	elif _role() == "client":
		await _run_match_client()
	else:
		_check(false, "Match scenario role is host or client")


func _run_match_host() -> void:
	if not _start_host(2, "Phase 3 Match"):
		return
	if not await _wait_for_player_count(2, 8000):
		return
	_check(bool(_network.call(&"update_match_settings", {
		"mode": "team",
		"time_limit_seconds": 60,
		"score_limit": 2,
		"respawn_delay": 1.0,
		"infinite_paintballs": false,
		"friendly_fire": false,
		"round_count": 1,
		"spawn_invulnerability": false,
		"spawn_invulnerability_seconds": 0.5,
		"countdown_seconds": 0.0,
	})), "Host configures a short deterministic Team Paintball match")
	_touch_coordination_marker("host-match-settings-ready", "host settings synchronized")
	if not await _wait_for_coordination_marker("client-lobby-ready", 7000):
		return
	_network.set("automatic_scene_changes", true)
	_check(bool(_network.call(&"start_match")), "Host starts the production Phase 3 match scene")
	var scene_loaded := await _wait_until(func() -> bool: return _is_match_scene(current_scene), 7000)
	_check(scene_loaded, "Host loads multiplayer_practice.tscn")
	if not scene_loaded:
		return
	var match_scene := current_scene
	var ready := await _wait_until(
		func() -> bool:
			var rules: Variant = match_scene.get("match_rules")
			return bool(_network.get("match_ready_released")) \
				and (match_scene.get("player_nodes") as Dictionary).size() == 2 \
				and rules is RefCounted \
				and str((rules as RefCounted).call(&"get_snapshot").get("phase_name", "")) == "Playing",
		9000
	)
	_check(ready, "Host load barrier releases and server rules enter Playing")
	if not ready:
		return
	if not await _wait_for_coordination_marker("client-match-ready", 8000):
		return

	var rules := match_scene.get("match_rules") as RefCounted
	var round_events := {"count": 0}
	var match_events := {"count": 0}
	rules.connect(&"round_ended", func(_result: Dictionary) -> void: round_events["count"] = int(round_events["count"]) + 1)
	rules.connect(&"match_ended", func(_result: Dictionary) -> void: match_events["count"] = int(match_events["count"]) + 1)
	var remote_ids := _remote_peer_ids()
	_check(remote_ids.size() == 1, "Host identifies one joined match peer")
	if remote_ids.size() != 1:
		return
	var child_id := remote_ids[0]
	var bodies := match_scene.get("player_nodes") as Dictionary
	var host_body := bodies.get(1) as NetworkPaintballPlayer
	var child_body := bodies.get(child_id) as NetworkPaintballPlayer
	_check(host_body != null and child_body != null, "Server owns both authoritative player bodies")
	if host_body == null or child_body == null:
		return
	var roster := _network.get("players") as Dictionary
	_check(str((roster.get(1, {}) as Dictionary).get("team", "")) != str((roster.get(child_id, {}) as Dictionary).get("team", "")), "Two match players remain on opposing teams")
	_check(not host_body.is_out and not host_body.spawn_protected, "Target begins active without spawn protection")
	var authority_pool := match_scene.get_node("AuthorityProjectiles") as PaintballProjectilePool
	_check(
		authority_pool.launch(Vector3(0.0, 20.0, 0.0), Vector3.UP, host_body.player_color, host_body),
		"Server can hold an in-flight projectile owned by the soon-to-be Out player"
	)

	_inject_authoritative_tag(match_scene, child_body, host_body)
	var first_out := await _wait_until(
		func() -> bool:
			var shooter_stats := (_network.get("network_stats") as Dictionary).get(child_id, {}) as Dictionary
			var target_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
			return host_body.is_out and int(shooter_stats.get("score", 0)) == 1 \
				and int(shooter_stats.get("tags", 0)) == 1 and int(target_stats.get("times_tagged", 0)) == 1,
		2500
	)
	_check(first_out, "Server impact marks the host Out and awards exactly one child score")
	_check(authority_pool.get_active_count() == 0, "Marking a shooter Out retires its old projectiles before respawn")
	_check(
		host_body.collision_layer == 0 and host_body.avatar.is_out_presentation(),
		"Out body cannot block paintballs and begins its short retirement animation"
	)
	_check(int(round_events["count"]) == 0, "First tag does not end a two-point round")
	_touch_coordination_marker("first-out-triggered", "server accepted first tag")
	if not await _wait_for_coordination_marker("client-first-out-captured", 6000):
		return

	var respawned := await _wait_until(func() -> bool: return not host_body.is_out and host_body.collision_layer == 2, 3500)
	_check(respawned, "Server respawns the Out player after the configured one-second delay")
	_check(not host_body.spawn_protected, "Disabled spawn protection stays disabled after respawn")
	_check(host_body.marker.ammo_in_hopper == host_body.marker.hopper_capacity, "Respawn supplies a full hopper")
	_touch_coordination_marker("first-respawn-triggered", "server respawned host")
	if not await _wait_for_coordination_marker("client-first-respawn-captured", 6000):
		return

	_inject_authoritative_tag(match_scene, child_body, host_body)
	var round_over := await _wait_until(
		func() -> bool: return str((rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Round Over",
	2500
	)
	_check(round_over, "Second authoritative tag reaches score limit and shows Round Over")
	var stats_after_limit := (_network.get("network_stats") as Dictionary).duplicate(true)
	_check(int(((stats_after_limit.get(child_id, {}) as Dictionary).get("score", 0))) == 2, "Server records an exact score of two at the limit")
	_check(int(round_events["count"]) == 1, "Round Over is emitted exactly once")
	_check(bool(match_scene.get("_winner_showcase_active")), "Host enters the synchronized winner showcase before results")
	_check(not (match_scene.get("hud") as NetworkHUD).results_overlay.visible, "Round Over does not abruptly cover the winner camera")
	_check(float(match_scene.get("_winner_showcase_remaining")) >= 5.0, "Winner camera holds for at least five seconds")
	_inject_authoritative_tag(match_scene, child_body, host_body)
	await _wait_seconds(0.15)
	var stats_after_duplicate := _network.get("network_stats") as Dictionary
	_check(int(((stats_after_duplicate.get(child_id, {}) as Dictionary).get("score", 0))) == 2, "A late duplicate impact cannot overshoot the score limit")
	_check(int(round_events["count"]) == 1, "Late duplicate impact cannot emit another Round Over")
	var host_results_revealed := await _wait_until(
		func() -> bool: return (match_scene.get("hud") as NetworkHUD).results_overlay.visible,
		7500
	)
	_check(host_results_revealed, "Host sees Round Over results after the six-second winner showcase")
	_check((match_scene.get("hud") as NetworkHUD).results_title_label.text == "ROUND OVER", "Host result title uses Round Over wording")
	_touch_coordination_marker("round-over-triggered", "server round over")
	if not await _wait_for_coordination_marker("client-round-over-captured", 6000):
		return

	match_scene.call(&"_on_next_round_requested")
	var match_over := await _wait_until(
		func() -> bool: return str((rules.call(&"get_snapshot") as Dictionary).get("phase_name", "")) == "Match Over",
	2000
	)
	_check(match_over, "Final configured round advances to Match Over")
	_check(int(match_events["count"]) == 1, "Match Over is emitted exactly once")
	var final_result := (rules.call(&"get_snapshot") as Dictionary).get("match_result", {}) as Dictionary
	_check(str(final_result.get("winner", "")).contains("wins the match"), "Authoritative match result names the winning team")
	_check((match_scene.get("hud") as NetworkHUD).results_title_label.text == "MATCH OVER", "Host HUD advances from Round Over to Match Over")
	_check((match_scene.get("hud") as NetworkHUD).result_host_actions.visible, "Only the host receives result action controls")
	Phase3RulesAssertions.assert_family_friendly_result(final_result, _check)
	_details["match_result"] = final_result
	_details["match_stats"] = (_network.get("network_stats") as Dictionary).duplicate(true)
	_touch_coordination_marker("match-over-triggered", "server match over")
	if not await _wait_for_coordination_marker("client-match-over-captured", 7000):
		return
	match_scene.call(&"_on_rematch_requested")
	var rematch_ready := await _wait_until(
		func() -> bool:
			var snapshot := rules.call(&"get_snapshot") as Dictionary
			return str(snapshot.get("phase_name", "")) == "Playing" and int(snapshot.get("round_number", 0)) == 1 \
				and _network_stats_are_zero(),
		3000
	)
	_check(rematch_ready, "Production rematch resets rules and synchronized stats to round one")
	_check(not (match_scene.get("hud") as NetworkHUD).results_overlay.visible, "Rematch closes the host results overlay")
	_touch_coordination_marker("rematch-triggered", "server began rematch")
	if not await _wait_for_coordination_marker("client-rematch-captured", 7000):
		return
	await _cleanup_match_audio(match_scene)
	match_scene.call(&"_on_return_to_lobby_requested")
	var returned := await _wait_until(
		func() -> bool:
			return _state() == STATE_LOBBY and not bool((_network.get("server_info") as Dictionary).get("in_match", true)) \
				and (_network.get("players") as Dictionary).size() == 2,
		5000
	)
	_check(returned, "Host returns to the connected lobby without dropping players")
	_check(bool(_network.call(&"update_match_settings", {"score_limit": 3})), "Returned host can edit the next match configuration")
	if not await _wait_for_coordination_marker("client-lobby-returned", 7000):
		return
	_capture_state()
	_network.set("automatic_scene_changes", false)
	_network.call(&"leave_session", false)
	await _wait_seconds(0.25)


func _run_match_client() -> void:
	if not _start_client():
		return
	if not await _wait_for_player_count(2, 8000):
		return
	if not await _wait_for_coordination_marker("host-match-settings-ready", 7000):
		return
	_check(bool(_network.call(&"set_local_ready", true)), "Match client confirms Ready before the host starts")
	var ready_synced := await _wait_until(
		func() -> bool:
			var local_id := int(_network.call(&"get_local_peer_id"))
			return bool(((_network.get("players") as Dictionary).get(local_id, {}) as Dictionary).get("ready", false)),
		2500
	)
	_check(ready_synced, "Match Ready state returns through the authoritative lobby snapshot")
	if not ready_synced:
		return
	_network.set("automatic_scene_changes", true)
	_touch_coordination_marker("client-lobby-ready", "client permits match scene change")
	var scene_loaded := await _wait_until(func() -> bool: return _is_match_scene(current_scene), 9000)
	_check(scene_loaded, "Client loads multiplayer_practice.tscn from the host start")
	if not scene_loaded:
		return
	var match_scene := current_scene
	var ready := await _wait_until(
		func() -> bool:
			return bool(_network.get("match_ready_released")) \
				and (match_scene.get("player_nodes") as Dictionary).size() == 2 \
				and match_scene.get("local_player") != null \
				and (match_scene.get("hud") as NetworkHUD).match_timer_label.text == "1:00",
		9000
	)
	_check(ready, "Client receives the barrier release and initial authoritative timer")
	if not ready:
		return
	var local_id := int(_network.call(&"get_local_peer_id"))
	var local_body := match_scene.get("local_player") as NetworkPaintballPlayer
	var bodies := match_scene.get("player_nodes") as Dictionary
	var host_body := bodies.get(1) as NetworkPaintballPlayer
	var hud := match_scene.get("hud") as NetworkHUD
	_check(local_body.peer_id == local_id and local_id != 1, "Client owns only its local first-person body")
	_check(host_body != null, "Client scene includes the remote host body")
	_check(not hud.results_overlay.visible, "Client result controls stay hidden until the server ends a round")
	_touch_coordination_marker("client-match-ready", "client match synchronized")

	if not await _wait_for_coordination_marker("first-out-triggered", 7000):
		return
	var saw_out := await _wait_until(
		func() -> bool:
			var local_stats := (_network.get("network_stats") as Dictionary).get(local_id, {}) as Dictionary
			var host_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
			return host_body.is_out and int(local_stats.get("score", 0)) == 1 \
				and int(local_stats.get("tags", 0)) == 1 and int(host_stats.get("times_tagged", 0)) == 1,
		3500
	)
	_check(saw_out, "Client converges on the server-owned remote Out state and first score")
	_check(not hud.out_overlay.visible, "Shooter does not receive the target's Out overlay")
	# The authoritative snapshot and reliable presentation RPC use independent
	# network messages; either may arrive first on a loaded CI runner.
	var saw_tagged_wording := await _wait_until(
		func() -> bool: return hud.event_feed.text.to_lower().contains("tagged"),
		1500
	)
	_check(saw_tagged_wording, "Client event feed uses Tagged wording")
	_touch_coordination_marker("client-first-out-captured", "client saw first out")

	if not await _wait_for_coordination_marker("first-respawn-triggered", 7000):
		return
	var saw_respawn := await _wait_until(func() -> bool: return not host_body.is_out and host_body.collision_layer == 2, 3500)
	_check(saw_respawn, "Client converges on the authoritative remote respawn")
	_touch_coordination_marker("client-first-respawn-captured", "client saw respawn")

	if not await _wait_for_coordination_marker("round-over-triggered", 10000):
		return
	var saw_round_over := await _wait_until(
		func() -> bool:
			var local_stats := (_network.get("network_stats") as Dictionary).get(local_id, {}) as Dictionary
			return hud.results_overlay.visible and hud.results_title_label.text == "ROUND OVER" \
				and int(local_stats.get("score", 0)) == 2 and int(local_stats.get("tags", 0)) == 2,
		3500
	)
	_check(saw_round_over, "Client receives exact score-limit stats and Round Over overlay")
	_check(hud.result_waiting_label.visible and not hud.result_host_actions.visible, "Child client sees a clear wait-for-host result message")
	_check(hud.final_scores_label.text.contains("2"), "Client result panel renders the winning score")
	_touch_coordination_marker("client-round-over-captured", "client saw round over")

	if not await _wait_for_coordination_marker("match-over-triggered", 7000):
		return
	var saw_match_over := await _wait_until(
		func() -> bool: return hud.results_overlay.visible and hud.results_title_label.text == "MATCH OVER",
	3500
	)
	_check(saw_match_over, "Client receives the reliable Match Over result update")
	_check(not hud.most_accurate_label.text.is_empty() and not hud.most_tags_label.text.is_empty() \
		and not hud.best_teamwork_label.text.is_empty(), "Client renders all positive match awards")
	var visible_copy := {
		"title": hud.results_title_label.text,
		"winner": hud.winner_label.text,
		"scores": hud.final_scores_label.text,
		"awards": [hud.most_accurate_label.text, hud.most_tags_label.text, hud.best_teamwork_label.text],
	}
	Phase3RulesAssertions.assert_family_friendly_result(visible_copy, _check)
	_details["client_results"] = visible_copy
	_details["match_stats"] = (_network.get("network_stats") as Dictionary).duplicate(true)
	_touch_coordination_marker("client-match-over-captured", "client saw match over")
	if not await _wait_for_coordination_marker("rematch-triggered", 7000):
		return
	var saw_rematch := await _wait_until(
		func() -> bool:
			return not hud.results_overlay.visible and _network_stats_are_zero() \
				and local_body.competition_enabled and not local_body.is_out,
		3500
	)
	_check(saw_rematch, "Client receives clean rematch stats, active player state, and hidden results")
	await _cleanup_match_audio(match_scene)
	_touch_coordination_marker("client-rematch-captured", "client saw clean rematch")

	var returned := await _wait_until(
		func() -> bool:
			return _state() == STATE_LOBBY and not bool((_network.get("server_info") as Dictionary).get("in_match", true)) \
				and (_network.get("players") as Dictionary).size() == 2,
		7000
	)
	_check(returned, "Client returns to the same connected lobby after the host's choice")
	var next_settings_arrived := await _wait_until(func() -> bool: return int(_settings().get("score_limit", 0)) == 3, 3000)
	_check(next_settings_arrived, "Client can receive new host settings after returning to lobby")
	_capture_state()
	_touch_coordination_marker("client-lobby-returned", "client retained lobby connection")
	var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 7000)
	_check(host_closed, "Returned client handles the eventual host close cleanly")


func _start_host(maximum_players: int, server_name: String) -> bool:
	_prepare_network_family_profile()
	var error := int(_network.call(&"host_game", _name(), server_name, maximum_players))
	_check(error == OK, "Listen server opens the LAN gameplay port")
	if error != OK:
		return false
	_check(bool(_network.call(&"is_host")), "Listen server reports host authority")
	_check(_state() == STATE_LOBBY, "Host enters the lobby")
	_touch_marker(str(_arguments.get("ready-file", "")), "host ready")
	return true


func _start_client() -> bool:
	_prepare_network_family_profile()
	var error := int(_network.call(&"join_game", str(_arguments.get("address", "127.0.0.1")), _name()))
	_check(error == OK, "Client begins a manual local-IP connection")
	return error == OK


func _prepare_network_family_profile() -> void:
	var save_data := root.get_node_or_null("SaveDataManager")
	if save_data == null:
		return
	var requested_height := 188 if _role() == "host" or _role() == "single" else 122
	if save_data.has_method(&"set_player_height_cm"):
		save_data.call(&"set_player_height_cm", requested_height, true)
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color("ff7180") if requested_height > 150 else Color("65c7ff"))
	if save_data.has_method(&"set_portrait_bytes"):
		save_data.call(&"set_portrait_bytes", image.save_png_to_buffer())


func _assert_network_family_profiles(roster: Dictionary) -> void:
	var seen_heights: Dictionary = {}
	var all_portraits_valid := true
	for profile_variant in roster.values():
		var profile := profile_variant as Dictionary
		seen_heights[int(profile.get("height_cm", 0))] = true
		var portrait := PaintballFamilyProfile.sanitize_portrait_bytes(
			profile.get("portrait_png", PackedByteArray())
		)
		all_portraits_valid = all_portraits_valid and not portrait.is_empty() \
			and str(profile.get("portrait_id", "")).length() == 16
	_check(seen_heights.has(188) and seen_heights.has(122), "Host-validated real heights replicate to both lobby peers")
	_check(all_portraits_valid, "Processed family portraits replicate as bounded LAN profile data")


func _wait_for_player_count(expected: int, timeout_msec: int) -> bool:
	var converged := await _wait_until(
		func() -> bool:
			return _state() in [STATE_LOBBY, STATE_IN_MATCH] \
				and (_network.get("players") as Dictionary).size() == expected,
		timeout_msec
	)
	_check(converged, "Authoritative roster converges to %d players" % expected)
	return converged


func _assert_balanced_team_roster() -> void:
	var roster := _network.get("players") as Dictionary
	var valid := true
	for profile_value in roster.values():
		if str((profile_value as Dictionary).get("team", "")) not in ["Red", "Blue"]:
			valid = false
	_check(valid, "Team Paintball assigns every player to Red or Blue")
	_check(_teams_are_balanced(), "Automatic team counts never differ by more than one")


func _teams_are_balanced() -> bool:
	var red_count := 0
	var blue_count := 0
	for profile_value in (_network.get("players") as Dictionary).values():
		var team := str((profile_value as Dictionary).get("team", ""))
		if team == "Red":
			red_count += 1
		elif team == "Blue":
			blue_count += 1
		else:
			return false
	return absi(red_count - blue_count) <= 1


func _all_players_on_team(team: String) -> bool:
	var roster := _network.get("players") as Dictionary
	if roster.is_empty():
		return false
	for profile_value in roster.values():
		if str((profile_value as Dictionary).get("team", "")) != team:
			return false
	return true


func _network_stats_are_zero() -> bool:
	var stats := _network.get("network_stats") as Dictionary
	if stats.size() != (_network.get("players") as Dictionary).size():
		return false
	for stats_variant in stats.values():
		var record := stats_variant as Dictionary
		for key in ["score", "tags", "times_tagged", "shots", "hits", "round_wins", "teamwork"]:
			if int(record.get(key, 0)) != 0:
				return false
	return true


func _settings() -> Dictionary:
	return ((_network.get("server_info") as Dictionary).get("match_settings", {}) as Dictionary)


func _remote_peer_ids() -> Array[int]:
	var result: Array[int] = []
	for raw_peer_id in (_network.get("players") as Dictionary).keys():
		var peer_id := int(raw_peer_id)
		if peer_id != 1:
			result.append(peer_id)
	result.sort()
	return result


func _capture_state() -> void:
	var roster_result: Array[Dictionary] = []
	var roster := _network.get("players") as Dictionary
	var ids: Array = roster.keys()
	ids.sort()
	for raw_peer_id in ids:
		var peer_id := int(raw_peer_id)
		var profile := roster.get(raw_peer_id, {}) as Dictionary
		roster_result.append({
			"peer_id": peer_id,
			"name": str(profile.get("name", "Player")),
			"team": str(profile.get("team", "")),
			"color": str(profile.get("color", "")),
		})
	_details["roster"] = roster_result
	_details["server"] = (_network.get("server_info") as Dictionary).duplicate(true)
	_details["stats"] = (_network.get("network_stats") as Dictionary).duplicate(true)


func _is_match_scene(scene: Node) -> bool:
	return scene != null and scene.name == &"MultiplayerPractice" \
		and scene.get("player_nodes") is Dictionary and scene.get("hud") is NetworkHUD


func _inject_authoritative_tag(match_scene: Node, shooter: NetworkPaintballPlayer, target: NetworkPaintballPlayer) -> void:
	match_scene.call(
		&"_on_server_paintball_impact",
		target,
		target.global_position + Vector3(0.0, 1.0, 0.0),
		Vector3.UP,
		shooter.player_color,
		shooter
	)


func _cleanup_match_audio(match_scene: Node) -> void:
	if match_scene != null and match_scene.get("player_nodes") is Dictionary:
		for player_variant in (match_scene.get("player_nodes") as Dictionary).values():
			var player := player_variant as NetworkPaintballPlayer
			if player != null and is_instance_valid(player.marker.action_audio):
				player.marker.action_audio.stop()
				player.marker.action_audio.stream = null
				player.avatar.stop_audio_for_tests()
	if match_scene != null and match_scene.get("splat_pool") is PaintSplatPool:
		(match_scene.get("splat_pool") as PaintSplatPool).stop_audio_for_tests()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	await _wait_seconds(0.12)


func _state() -> int:
	return int(_network.get("state"))


func _scenario() -> String:
	return str(_arguments.get("scenario", ""))


func _role() -> String:
	return str(_arguments.get("role", "single"))


func _name() -> String:
	return str(_arguments.get("name", "Adult" if _role() == "host" else "River"))


func _coordination_path(file_name: String) -> String:
	var directory := str(_arguments.get("coord-dir", ""))
	return directory.path_join(file_name) if not directory.is_empty() else ""


func _touch_coordination_marker(file_name: String, contents: String) -> void:
	_touch_marker(_coordination_path(file_name), contents)


func _wait_for_coordination_marker(file_name: String, timeout_msec: int) -> bool:
	var path := _coordination_path(file_name)
	var appeared := not path.is_empty() and await _wait_until(func() -> bool: return FileAccess.file_exists(path), timeout_msec)
	_check(appeared, "Coordination marker arrives: %s" % file_name)
	return appeared


func _touch_marker(path: String, contents: String) -> void:
	if path.is_empty():
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "Coordination marker can be written")
	if file != null:
		file.store_string(contents)
		file.close()


func _wait_until(predicate: Callable, timeout_msec: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _wait_seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _parse_arguments() -> Dictionary:
	var parsed: Dictionary = {}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--") or not argument.contains("="):
			continue
		var separator := argument.find("=")
		parsed[argument.substr(2, separator - 2)] = argument.substr(separator + 1)
	return parsed


func _check(condition: bool, description: String) -> void:
	_checks.append({"description": description, "passed": condition})
	if condition:
		print("  PASS [%s/%s]: %s" % [_scenario(), _role(), description])
	else:
		_failures.append(description)
		push_error("  FAIL [%s/%s]: %s" % [_scenario(), _role(), description])


func _finish() -> void:
	if _network != null and _state() != STATE_OFFLINE:
		_network.call(&"leave_session", false)
	var result := {
		"test": "phase3_network",
		"scenario": _scenario(),
		"role": _role(),
		"passed": _failures.is_empty(),
		"checks": _checks,
		"failures": _failures,
		"details": _details,
		"elapsed_msec": Time.get_ticks_msec() - _started_msec,
	}
	var result_path := str(_arguments.get("result-file", ""))
	if result_path.is_empty():
		result_path = "user://phase3_%s_%s_result.json" % [_scenario(), _role()]
	var file := FileAccess.open(result_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Phase 3 result to %s" % result_path)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	quit(0 if _failures.is_empty() else 1)
