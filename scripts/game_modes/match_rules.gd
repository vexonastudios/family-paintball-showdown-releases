class_name PaintballMatchRules
extends RefCounted
## Pure, server-side Phase 3 rules. It owns time, legal tags, scores, Out state,
## respawn deadlines, round progression, and results. It has no scene or network
## dependency, which makes the authority rules deterministic and easy to test.

signal settings_changed(settings: Dictionary)
signal roster_changed(snapshot: Dictionary)
signal team_changed(peer_id: int, team: int)
signal phase_changed(previous_phase: int, current_phase: int)
signal countdown_changed(seconds_remaining: float)
signal round_started(round_number: int)
signal shot_recorded(peer_id: int)
signal tag_accepted(result: Dictionary)
signal player_marked_out(peer_id: int, respawn_seconds: float)
signal player_respawned(peer_id: int)
signal score_changed(snapshot: Dictionary)
signal objective_event(event: Dictionary)
signal round_ended(result: Dictionary)
signal match_ended(result: Dictionary)

enum GameMode {
	TEAM_PAINTBALL,
	FREE_FOR_ALL,
	COLOR_CONTROL,
	LAST_TEAM_STANDING,
}

enum Team {
	NONE,
	RED,
	BLUE,
}

enum Phase {
	IDLE,
	COUNTDOWN,
	PLAYING,
	ROUND_OVER,
	MATCH_OVER,
}

const TEAM_RED_NAME := "Red"
const TEAM_BLUE_NAME := "Blue"
const TEAM_NONE_NAME := "Solo"

var _settings: Dictionary = {}
var _players: Dictionary = {}
var _phase: Phase = Phase.IDLE
var _server_time: float = 0.0
var _phase_seconds_remaining: float = 0.0
var _round_seconds_remaining: float = 0.0
var _round_number: int = 0
var _team_scores: Dictionary = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
var _team_match_scores: Dictionary = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
var _team_round_wins: Dictionary = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
var _last_round_result: Dictionary = {}
var _match_result: Dictionary = {}
var _color_control := PaintballColorControlRules.new()
var _overtime: bool = false


func _init(raw_settings: Dictionary = {}) -> void:
	configure(raw_settings)


func configure(raw_settings: Dictionary) -> Dictionary:
	var mode := _mode_from_variant(raw_settings.get("mode", GameMode.TEAM_PAINTBALL))
	var last_team_standing := mode == GameMode.LAST_TEAM_STANDING
	var default_score := 15 if mode == GameMode.FREE_FOR_ALL else (100 if mode == GameMode.COLOR_CONTROL else (1 if last_team_standing else 30))
	_settings = {
		"mode": mode,
		"mode_name": _mode_name(mode),
		"time_limit_seconds": _safe_float(raw_settings.get("time_limit_seconds", 480.0), 480.0, 10.0, 1800.0),
		"score_limit": 1 if last_team_standing else _safe_int(raw_settings.get("score_limit", default_score), default_score, 1, 100),
		"respawn_delay_seconds": _safe_float(raw_settings.get("respawn_delay_seconds", raw_settings.get("respawn_delay", 5.0)), 5.0, 0.25, 15.0),
		"infinite_paintballs": _safe_bool(raw_settings.get("infinite_paintballs", false), false),
		"friendly_fire": false if last_team_standing else (_safe_bool(raw_settings.get("friendly_fire", false), false) if mode != GameMode.FREE_FOR_ALL else false),
		"round_count": 1 if last_team_standing else _safe_int(raw_settings.get("round_count", 1), 1, 1, 9),
		"spawn_invulnerability_enabled": _safe_bool(raw_settings.get("spawn_invulnerability_enabled", raw_settings.get("spawn_invulnerability", true)), true),
		"spawn_invulnerability_seconds": _safe_float(raw_settings.get("spawn_invulnerability_seconds", 2.0), 2.0, 0.0, 5.0),
		"countdown_seconds": _safe_float(raw_settings.get("countdown_seconds", 3.0), 3.0, 0.0, 10.0),
		"round_over_seconds": _safe_float(raw_settings.get("round_over_seconds", 8.0), 8.0, 0.0, 30.0),
		"map": _safe_map_id(raw_settings.get("map", PaintballMatchConfig.DEFAULT_MAP)),
	}
	settings_changed.emit(get_settings())
	return get_settings()


func configure_color_control_zones(definitions: Array) -> Array[Dictionary]:
	if int(_settings.get("mode", GameMode.TEAM_PAINTBALL)) != GameMode.COLOR_CONTROL:
		_color_control.configure([])
		return []
	return _color_control.configure(definitions)


func sync_roster(roster: Dictionary) -> void:
	var retained: Dictionary = {}
	var peer_ids: Array = roster.keys()
	peer_ids.sort()
	for raw_peer_id in peer_ids:
		var peer_id := int(raw_peer_id)
		if peer_id <= 0:
			continue
		var profile_variant: Variant = roster.get(raw_peer_id, {})
		var profile: Dictionary = profile_variant if profile_variant is Dictionary else {}
		if _players.has(peer_id):
			var existing := _players[peer_id] as Dictionary
			existing["name"] = _safe_name(str(profile.get("name", existing.get("name", "Player"))))
			if _phase == Phase.IDLE:
				existing["team"] = _team_from_variant(profile.get("team", existing.get("team", Team.NONE)))
			retained[peer_id] = existing
		else:
			retained[peer_id] = _new_player_state(
				peer_id,
				_safe_name(str(profile.get("name", "Player"))),
				_team_from_variant(profile.get("team", Team.NONE))
			)
	_players = retained
	if _phase == Phase.IDLE:
		rebalance_teams()
	roster_changed.emit(get_snapshot())


func add_player(peer_id: int, player_name: String, requested_team: int = Team.NONE) -> bool:
	if peer_id <= 0 or _players.has(peer_id) or _phase != Phase.IDLE:
		return false
	_players[peer_id] = _new_player_state(peer_id, _safe_name(player_name), _team_from_variant(requested_team))
	rebalance_teams()
	roster_changed.emit(get_snapshot())
	return true


func remove_player(peer_id: int) -> bool:
	if not _players.has(peer_id):
		return false
	_players.erase(peer_id)
	if _phase == Phase.IDLE:
		rebalance_teams()
	roster_changed.emit(get_snapshot())
	return true


func host_move_player(peer_id: int, requested_team: int) -> bool:
	if _phase != Phase.IDLE or not _players.has(peer_id):
		return false
	var clean_team := _team_from_variant(requested_team)
	if clean_team not in [Team.RED, Team.BLUE] or not _uses_teams():
		return false
	var state := _players[peer_id] as Dictionary
	var previous := int(state["team"])
	state["team"] = clean_team
	state["team_name"] = _team_name(clean_team)
	_players[peer_id] = state
	if absi(_count_team(Team.RED) - _count_team(Team.BLUE)) > 1:
		var candidates: Array[int] = []
		for raw_id in _players.keys():
			var candidate_id := int(raw_id)
			if candidate_id != peer_id and int((_players[candidate_id] as Dictionary)["team"]) == clean_team:
				candidates.append(candidate_id)
		candidates.sort()
		if not candidates.is_empty():
			var swap_id: int = candidates.back()
			var swap_state := _players[swap_id] as Dictionary
			swap_state["team"] = previous if previous in [Team.RED, Team.BLUE] else _opposite_team(clean_team)
			swap_state["team_name"] = _team_name(int(swap_state["team"]))
			_players[swap_id] = swap_state
			team_changed.emit(swap_id, int(swap_state["team"]))
	team_changed.emit(peer_id, clean_team)
	roster_changed.emit(get_snapshot())
	return true


func rebalance_teams() -> void:
	var ids: Array = _players.keys()
	ids.sort()
	if int(_settings.get("mode", GameMode.TEAM_PAINTBALL)) == GameMode.FREE_FOR_ALL:
		for raw_id in ids:
			var solo := _players[raw_id] as Dictionary
			solo["team"] = Team.NONE
			solo["team_name"] = TEAM_NONE_NAME
			_players[raw_id] = solo
		return
	# NetworkManager is the lobby/team authority. Preserve every valid balanced
	# host-selected assignment exactly so jersey colors, spawn sides, and friendly
	# fire all use the same team contract in the match rules.
	var red := _count_team(Team.RED)
	var blue := _count_team(Team.BLUE)
	for raw_id in ids:
		var player := _players[raw_id] as Dictionary
		var requested := int(player.get("team", Team.NONE))
		if requested == Team.RED:
			player["team_name"] = TEAM_RED_NAME
		elif requested == Team.BLUE:
			player["team_name"] = TEAM_BLUE_NAME
		elif red <= blue:
			player["team"] = Team.RED
			player["team_name"] = TEAM_RED_NAME
			red += 1
		else:
			player["team"] = Team.BLUE
			player["team_name"] = TEAM_BLUE_NAME
			blue += 1
		_players[raw_id] = player
	while absi(red - blue) > 1:
		var larger := Team.RED if red > blue else Team.BLUE
		var smaller := _opposite_team(larger)
		for index in range(ids.size() - 1, -1, -1):
			var move_id := int(ids[index])
			var move_state := _players[move_id] as Dictionary
			if int(move_state["team"]) != larger:
				continue
			move_state["team"] = smaller
			move_state["team_name"] = _team_name(smaller)
			_players[move_id] = move_state
			if larger == Team.RED:
				red -= 1
				blue += 1
			else:
				blue -= 1
				red += 1
			break


func start_match() -> bool:
	if _phase not in [Phase.IDLE, Phase.MATCH_OVER] or _players.is_empty():
		return false
	_reset_match_totals()
	_round_number = 1
	_prepare_round()
	_set_phase(Phase.COUNTDOWN, float(_settings["countdown_seconds"]))
	if _phase_seconds_remaining <= 0.0:
		_begin_playing_round()
	return true


func tick(delta: float, player_positions: Dictionary = {}) -> void:
	if is_nan(delta) or is_inf(delta) or delta <= 0.0:
		return
	var safe_delta := minf(delta, 10.0)
	_server_time += safe_delta
	match _phase:
		Phase.COUNTDOWN:
			_phase_seconds_remaining = maxf(0.0, _phase_seconds_remaining - safe_delta)
			countdown_changed.emit(_phase_seconds_remaining)
			if _phase_seconds_remaining <= 0.0:
				_begin_playing_round()
		Phase.PLAYING:
			_round_seconds_remaining = maxf(0.0, _round_seconds_remaining - safe_delta)
			_update_player_deadlines()
			if _is_color_control():
				_update_color_control(safe_delta, player_positions)
				if _phase != Phase.PLAYING:
					return
				_overtime = _round_seconds_remaining <= 0.0 and _color_control.is_contested()
			if _round_seconds_remaining <= 0.0 and not _overtime:
				_end_round("Time Up")
		Phase.ROUND_OVER:
			_phase_seconds_remaining = maxf(0.0, _phase_seconds_remaining - safe_delta)
			if _phase_seconds_remaining <= 0.0:
				_advance_after_round()


func record_shot(peer_id: int) -> bool:
	if _phase != Phase.PLAYING or not _players.has(peer_id):
		return false
	var state := _players[peer_id] as Dictionary
	if bool(state["is_out"]):
		return false
	state["shots"] = int(state["shots"]) + 1
	state["round_shots"] = int(state["round_shots"]) + 1
	_players[peer_id] = state
	shot_recorded.emit(peer_id)
	return true


func try_accept_tag(shooter_peer_id: int, tagged_peer_id: int) -> Dictionary:
	var rejected := {
		"accepted": false,
		"counts_for_score": false,
		"reason": "Tag not accepted",
		"shooter_peer_id": shooter_peer_id,
		"tagged_peer_id": tagged_peer_id,
	}
	if _phase != Phase.PLAYING:
		rejected["reason"] = "Round is not active"
		return rejected
	if shooter_peer_id == tagged_peer_id or not _players.has(shooter_peer_id) or not _players.has(tagged_peer_id):
		rejected["reason"] = "Invalid player"
		return rejected
	var shooter := _players[shooter_peer_id] as Dictionary
	var tagged := _players[tagged_peer_id] as Dictionary
	if bool(shooter["is_out"]):
		rejected["reason"] = "Shooter is Out"
		return rejected
	if bool(tagged["is_out"]):
		rejected["reason"] = "Player is already Out"
		return rejected
	if is_player_invulnerable(tagged_peer_id):
		rejected["reason"] = "Spawn protection"
		return rejected
	var same_team := _uses_teams() \
		and int(shooter["team"]) == int(tagged["team"])
	if same_team and not bool(_settings["friendly_fire"]):
		rejected["reason"] = "Friendly paint only"
		return rejected
	var scores := not same_team
	if scores:
		shooter["score"] = int(shooter["score"]) + 1
		shooter["tags"] = int(shooter["tags"]) + 1
		shooter["hits"] = int(shooter["hits"]) + 1
		shooter["round_score"] = int(shooter["round_score"]) + 1
		shooter["round_tags"] = int(shooter["round_tags"]) + 1
		shooter["round_hits"] = int(shooter["round_hits"]) + 1
		if int(_settings["mode"]) == GameMode.TEAM_PAINTBALL:
			var team_name := _team_name(int(shooter["team"]))
			_team_scores[team_name] = int(_team_scores.get(team_name, 0)) + 1
			_team_match_scores[team_name] = int(_team_match_scores.get(team_name, 0)) + 1
	tagged["times_tagged"] = int(tagged["times_tagged"]) + 1
	tagged["round_times_tagged"] = int(tagged["round_times_tagged"]) + 1
	tagged["is_out"] = true
	tagged["invulnerable_until"] = 0.0
	var respawn_seconds := 0.0 if _is_last_team_standing() else float(_settings["respawn_delay_seconds"])
	tagged["respawn_at"] = 0.0 if _is_last_team_standing() else _server_time + respawn_seconds
	_players[shooter_peer_id] = shooter
	_players[tagged_peer_id] = tagged
	if _is_last_team_standing():
		_sync_last_team_standing_scores()
	var result := {
		"accepted": true,
		"counts_for_score": scores,
		"reason": "Tagged" if scores else "Friendly tag - no point",
		"shooter_peer_id": shooter_peer_id,
		"tagged_peer_id": tagged_peer_id,
		"shooter_score": int(shooter["score"]),
		"shooter_round_score": int(shooter["round_score"]),
		"team_scores": _team_scores.duplicate(true),
		"respawn_seconds": respawn_seconds,
	}
	tag_accepted.emit(result.duplicate(true))
	player_marked_out.emit(tagged_peer_id, respawn_seconds)
	score_changed.emit(get_snapshot())
	if _is_last_team_standing() and _last_team_standing_resolved():
		_end_round("Last Team Standing")
	elif scores and _score_limit_reached(shooter_peer_id):
		_end_round("Score Limit")
	return result


func skip_intermission() -> bool:
	if _phase != Phase.ROUND_OVER:
		return false
	_phase_seconds_remaining = 0.0
	_advance_after_round()
	return true


func reset_to_lobby() -> void:
	_phase = Phase.IDLE
	_phase_seconds_remaining = 0.0
	_round_seconds_remaining = 0.0
	_round_number = 0
	_last_round_result.clear()
	_match_result.clear()
	for raw_id in _players.keys():
		var state := _players[raw_id] as Dictionary
		state["is_out"] = false
		state["respawn_at"] = 0.0
		state["invulnerable_until"] = 0.0
		_players[raw_id] = state


func get_settings() -> Dictionary:
	return _settings.duplicate(true)


func get_snapshot() -> Dictionary:
	return {
		"server_time": _server_time,
		"phase": int(_phase),
		"phase_name": _phase_name(_phase),
		"round_number": _round_number,
		"settings": get_settings(),
		"players": _players.duplicate(true),
		"team_scores": _team_scores.duplicate(true),
		"team_match_scores": _team_match_scores.duplicate(true),
		"team_round_wins": _team_round_wins.duplicate(true),
		"objectives": _color_control.get_snapshot() if _is_color_control() else [],
		"overtime": _overtime,
		"round_seconds_remaining": _round_seconds_remaining,
		"phase_seconds_remaining": _phase_seconds_remaining,
		"last_round_result": _last_round_result.duplicate(true),
		"match_result": _match_result.duplicate(true),
	}


func get_player_state(peer_id: int) -> Dictionary:
	return (_players.get(peer_id, {}) as Dictionary).duplicate(true)


func get_phase_seconds_remaining() -> float:
	return _phase_seconds_remaining


func get_round_seconds_remaining() -> float:
	return _round_seconds_remaining


func get_respawn_seconds_remaining(peer_id: int) -> float:
	if not _players.has(peer_id):
		return 0.0
	var state := _players[peer_id] as Dictionary
	return maxf(0.0, float(state["respawn_at"]) - _server_time) if bool(state["is_out"]) else 0.0


func get_invulnerability_seconds_remaining(peer_id: int) -> float:
	if not _players.has(peer_id):
		return 0.0
	return maxf(0.0, float((_players[peer_id] as Dictionary)["invulnerable_until"]) - _server_time)


func is_player_out(peer_id: int) -> bool:
	return bool((_players.get(peer_id, {}) as Dictionary).get("is_out", false))


func is_player_invulnerable(peer_id: int) -> bool:
	return get_invulnerability_seconds_remaining(peer_id) > 0.0


func uses_infinite_paintballs() -> bool:
	return bool(_settings.get("infinite_paintballs", false))


func _new_player_state(peer_id: int, player_name: String, team: int) -> Dictionary:
	return {
		"peer_id": peer_id,
		"name": player_name,
		"team": team,
		"team_name": _team_name(team),
		"score": 0,
		"tags": 0,
		"times_tagged": 0,
		"shots": 0,
		"hits": 0,
		"round_score": 0,
		"round_tags": 0,
		"round_times_tagged": 0,
		"round_shots": 0,
		"round_hits": 0,
		"round_wins": 0,
		"is_out": false,
		"respawn_at": 0.0,
		"invulnerable_until": 0.0,
	}


func _reset_match_totals() -> void:
	_team_match_scores = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
	_team_round_wins = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
	_last_round_result.clear()
	_match_result.clear()
	_overtime = false
	_color_control.reset()
	for raw_id in _players.keys():
		var state := _players[raw_id] as Dictionary
		for key in ["score", "tags", "times_tagged", "shots", "hits", "round_wins"]:
			state[key] = 0
		state["is_out"] = false
		state["respawn_at"] = 0.0
		state["invulnerable_until"] = 0.0
		_players[raw_id] = state


func _prepare_round() -> void:
	_team_scores = {TEAM_RED_NAME: 0, TEAM_BLUE_NAME: 0}
	_overtime = false
	_color_control.reset()
	_round_seconds_remaining = float(_settings["time_limit_seconds"])
	for raw_id in _players.keys():
		var state := _players[raw_id] as Dictionary
		for key in ["round_score", "round_tags", "round_times_tagged", "round_shots", "round_hits"]:
			state[key] = 0
		state["is_out"] = false
		state["respawn_at"] = 0.0
		state["invulnerable_until"] = 0.0
		_players[raw_id] = state


func _begin_playing_round() -> void:
	_round_seconds_remaining = float(_settings["time_limit_seconds"])
	var protection := float(_settings["spawn_invulnerability_seconds"]) if bool(_settings["spawn_invulnerability_enabled"]) else 0.0
	for raw_id in _players.keys():
		var state := _players[raw_id] as Dictionary
		state["is_out"] = false
		state["respawn_at"] = 0.0
		state["invulnerable_until"] = _server_time + protection
		_players[raw_id] = state
	if _is_last_team_standing():
		_sync_last_team_standing_scores()
	_set_phase(Phase.PLAYING, 0.0)
	round_started.emit(_round_number)


func _update_player_deadlines() -> void:
	var respawned: Array[int] = []
	for raw_id in _players.keys():
		var peer_id := int(raw_id)
		var state := _players[peer_id] as Dictionary
		if bool(state["is_out"]) and float(state["respawn_at"]) > 0.0 and _server_time >= float(state["respawn_at"]):
			state["is_out"] = false
			state["respawn_at"] = 0.0
			var protection := float(_settings["spawn_invulnerability_seconds"]) if bool(_settings["spawn_invulnerability_enabled"]) else 0.0
			state["invulnerable_until"] = _server_time + protection
			_players[peer_id] = state
			respawned.append(peer_id)
	for peer_id in respawned:
		player_respawned.emit(peer_id)


func _score_limit_reached(scoring_peer_id: int) -> bool:
	var limit := int(_settings["score_limit"])
	if int(_settings["mode"]) in [GameMode.COLOR_CONTROL, GameMode.LAST_TEAM_STANDING]:
		return false
	if _uses_teams():
		var team_name := _team_name(int((_players[scoring_peer_id] as Dictionary)["team"]))
		return int(_team_scores.get(team_name, 0)) >= limit
	return int((_players[scoring_peer_id] as Dictionary)["round_score"]) >= limit


func _end_round(reason: String) -> void:
	if _phase != Phase.PLAYING:
		return
	var winners := _round_winner_ids()
	var winner_text := _winner_text_for_round(winners)
	if _uses_teams():
		if winners.size() == 1:
			var winning_team := str(winners[0])
			_team_round_wins[winning_team] = int(_team_round_wins.get(winning_team, 0)) + 1
			for raw_id in _players.keys():
				var team_player := _players[raw_id] as Dictionary
				if _team_name(int(team_player["team"])) == winning_team:
					team_player["round_wins"] = int(team_player["round_wins"]) + 1
					_players[raw_id] = team_player
	else:
		for raw_winner_id in winners:
			var winner_id := int(raw_winner_id)
			var winner_state := _players[winner_id] as Dictionary
			winner_state["round_wins"] = int(winner_state["round_wins"]) + 1
			_players[winner_id] = winner_state
	_last_round_result = {
		"title": "Round Over",
		"reason": reason,
		"winner": winner_text,
		"winner_ids": winners.duplicate(),
		"final_scores": _scoreboard_result(),
		"awards": _build_awards(),
		"round_number": _round_number,
	}
	for raw_id in _players.keys():
		var state := _players[raw_id] as Dictionary
		state["is_out"] = false
		state["respawn_at"] = 0.0
		state["invulnerable_until"] = 0.0
		_players[raw_id] = state
	_set_phase(Phase.ROUND_OVER, float(_settings["round_over_seconds"]))
	round_ended.emit(_last_round_result.duplicate(true))


func _advance_after_round() -> void:
	if _round_number >= int(_settings["round_count"]):
		_finalize_match()
		return
	_round_number += 1
	_prepare_round()
	_set_phase(Phase.COUNTDOWN, float(_settings["countdown_seconds"]))
	if _phase_seconds_remaining <= 0.0:
		_begin_playing_round()


func _finalize_match() -> void:
	var winner := _match_winner_text()
	_match_result = {
		"title": "Match Over",
		"winner": winner,
		"final_scores": _match_scoreboard_result(),
		"awards": _build_awards(),
		"round_number": _round_number,
	}
	_set_phase(Phase.MATCH_OVER, 0.0)
	match_ended.emit(_match_result.duplicate(true))


func _round_winner_ids() -> Array:
	return PaintballMatchResults.round_winner_ids(_settings, _team_scores, _players)


func _winner_text_for_round(winners: Array) -> String:
	return PaintballMatchResults.round_winner_text(_settings, _players, winners)


func _match_winner_text() -> String:
	return PaintballMatchResults.match_winner_text(
		_settings,
		_players,
		_team_round_wins,
		_team_match_scores
	)


func _scoreboard_result() -> Dictionary:
	return PaintballMatchResults.scoreboard(_settings, _players, _team_scores, false)


func _match_scoreboard_result() -> Dictionary:
	if _is_last_team_standing():
		return {
			"Red Team": int(_team_round_wins.get(TEAM_RED_NAME, 0)),
			"Blue Team": int(_team_round_wins.get(TEAM_BLUE_NAME, 0)),
		}
	return PaintballMatchResults.scoreboard(_settings, _players, _team_match_scores, true)


func _build_awards() -> Dictionary:
	return PaintballMatchResults.awards(_settings, _players)


func _set_phase(next_phase: Phase, seconds: float) -> void:
	var previous := int(_phase)
	_phase = next_phase
	_phase_seconds_remaining = maxf(0.0, seconds)
	phase_changed.emit(previous, int(_phase))


func _count_team(team: int) -> int:
	var result := 0
	for state_variant in _players.values():
		if int((state_variant as Dictionary)["team"]) == team:
			result += 1
	return result


func _opposite_team(team: int) -> int:
	return Team.BLUE if team == Team.RED else Team.RED


func _team_from_variant(value: Variant) -> int:
	if value is int or value is float:
		var numeric := int(value)
		return numeric if numeric in [Team.NONE, Team.RED, Team.BLUE] else Team.NONE
	var lowered := str(value).strip_edges().to_lower()
	if lowered == "red":
		return Team.RED
	if lowered == "blue":
		return Team.BLUE
	return Team.NONE


func _team_name(team: int) -> String:
	if team == Team.RED:
		return TEAM_RED_NAME
	if team == Team.BLUE:
		return TEAM_BLUE_NAME
	return TEAM_NONE_NAME


func _mode_from_variant(value: Variant) -> int:
	if value is int or value is float:
		var numeric := int(value)
		return numeric if numeric in [GameMode.TEAM_PAINTBALL, GameMode.FREE_FOR_ALL, GameMode.COLOR_CONTROL, GameMode.LAST_TEAM_STANDING] else GameMode.TEAM_PAINTBALL
	var lowered := str(value).strip_edges().to_lower()
	if lowered in ["ffa", "free_for_all", "free-for-all"]:
		return GameMode.FREE_FOR_ALL
	if lowered in ["color_control", "color control", "control"]:
		return GameMode.COLOR_CONTROL
	if lowered in ["last_team_standing", "last team standing", "elimination", "one life"]:
		return GameMode.LAST_TEAM_STANDING
	return GameMode.TEAM_PAINTBALL


func _mode_name(mode: int) -> String:
	if mode == GameMode.FREE_FOR_ALL:
		return PaintballMatchConfig.MODE_FFA
	if mode == GameMode.COLOR_CONTROL:
		return PaintballMatchConfig.MODE_COLOR_CONTROL
	if mode == GameMode.LAST_TEAM_STANDING:
		return PaintballMatchConfig.MODE_LAST_TEAM_STANDING
	return PaintballMatchConfig.MODE_TEAM


func _uses_teams() -> bool:
	return int(_settings.get("mode", GameMode.TEAM_PAINTBALL)) != GameMode.FREE_FOR_ALL


func _is_color_control() -> bool:
	return int(_settings.get("mode", GameMode.TEAM_PAINTBALL)) == GameMode.COLOR_CONTROL


func _is_last_team_standing() -> bool:
	return int(_settings.get("mode", GameMode.TEAM_PAINTBALL)) == GameMode.LAST_TEAM_STANDING


func _active_team_count(team: int) -> int:
	var active := 0
	for state_variant in _players.values():
		var state := state_variant as Dictionary
		if int(state.get("team", Team.NONE)) == team and not bool(state.get("is_out", false)):
			active += 1
	return active


func _sync_last_team_standing_scores() -> void:
	_team_scores[TEAM_RED_NAME] = _active_team_count(Team.RED)
	_team_scores[TEAM_BLUE_NAME] = _active_team_count(Team.BLUE)
	# One round decides this mode, so the final match card can retain survivor
	# counts even after ordinary result cleanup restores avatar state.
	_team_match_scores = _team_scores.duplicate(true)


func _last_team_standing_resolved() -> bool:
	return _active_team_count(Team.RED) <= 0 or _active_team_count(Team.BLUE) <= 0


func _update_color_control(delta: float, player_positions: Dictionary) -> void:
	if not _color_control.is_configured():
		return
	var participants: Dictionary = {}
	for raw_peer_id in _players.keys():
		var peer_id := int(raw_peer_id)
		var state := _players[peer_id] as Dictionary
		var raw_position: Variant = player_positions.get(peer_id, Vector3.INF)
		if not raw_position is Vector3 or not (raw_position as Vector3).is_finite():
			continue
		participants[peer_id] = {
			"position": raw_position as Vector3,
			"team": int(state.get("team", Team.NONE)),
			"active": not bool(state.get("is_out", false)),
		}
	var events := _color_control.tick(delta, participants)
	var score_changed_this_tick := false
	for event in events:
		if str(event.get("type", "")) == "points":
			var red_points := int(event.get("red_points", 0))
			var blue_points := int(event.get("blue_points", 0))
			_team_scores[TEAM_RED_NAME] = int(_team_scores[TEAM_RED_NAME]) + red_points
			_team_scores[TEAM_BLUE_NAME] = int(_team_scores[TEAM_BLUE_NAME]) + blue_points
			_team_match_scores[TEAM_RED_NAME] = int(_team_match_scores[TEAM_RED_NAME]) + red_points
			_team_match_scores[TEAM_BLUE_NAME] = int(_team_match_scores[TEAM_BLUE_NAME]) + blue_points
			score_changed_this_tick = score_changed_this_tick or red_points > 0 or blue_points > 0
		else:
			objective_event.emit(event.duplicate(true))
	if score_changed_this_tick:
		score_changed.emit(get_snapshot())
		var limit := int(_settings["score_limit"])
		if int(_team_scores[TEAM_RED_NAME]) >= limit or int(_team_scores[TEAM_BLUE_NAME]) >= limit:
			_end_round("Control Limit")


func _phase_name(value: Phase) -> String:
	match value:
		Phase.COUNTDOWN:
			return "Countdown"
		Phase.PLAYING:
			return "Playing"
		Phase.ROUND_OVER:
			return "Round Over"
		Phase.MATCH_OVER:
			return "Match Over"
	return "Lobby"


func _safe_int(value: Variant, fallback: int, minimum: int, maximum: int) -> int:
	if value is int or value is float:
		var numeric := float(value)
		if not is_nan(numeric) and not is_inf(numeric):
			return clampi(int(numeric), minimum, maximum)
	return fallback


func _safe_float(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if value is int or value is float:
		var numeric := float(value)
		if not is_nan(numeric) and not is_inf(numeric):
			return clampf(numeric, minimum, maximum)
	return fallback


func _safe_bool(value: Variant, fallback: bool) -> bool:
	return value if value is bool else fallback


func _safe_name(value: String) -> String:
	var cleaned := value.strip_edges().left(18)
	return cleaned if not cleaned.is_empty() else "Player"


func _safe_map_id(value: Variant) -> String:
	return PaintballMatchConfig.normalize_map_id(value)
