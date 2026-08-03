class_name PaintballMatchSnapshots
extends RefCounted
## Sequence ordering, compact encoding, and local presentation of match snapshots.

const SNAPSHOT_RATE := 5.0

var _outgoing_sequence: int = 0
var _last_unreliable_sequence: int = -1
var _last_reliable_sequence: int = -1
var _elapsed: float = 0.0
var _last_phase: int = -1


func should_broadcast(delta: float) -> bool:
	_elapsed += delta
	if _elapsed < 1.0 / SNAPSHOT_RATE:
		return false
	_elapsed = 0.0
	return true


func next_sequence() -> int:
	_outgoing_sequence += 1
	return _outgoing_sequence


func accept(sequence: int, reliable: bool) -> bool:
	# Reliable transitions/results travel on a different ENet channel from compact
	# timer snapshots. Never let a newer compact packet suppress a critical state.
	if reliable:
		if sequence <= _last_reliable_sequence:
			return false
		_last_reliable_sequence = sequence
		_last_unreliable_sequence = maxi(_last_unreliable_sequence, sequence)
		return true
	if sequence <= _last_unreliable_sequence or sequence <= _last_reliable_sequence:
		return false
	_last_unreliable_sequence = sequence
	return true


func build_compact(rules: PaintballMatchRules) -> Dictionary:
	var full := rules.get_snapshot()
	var full_settings := full.get("settings", {}) as Dictionary
	var compact_players: Array = []
	var states := full.get("players", {}) as Dictionary
	for raw_peer_id in states.keys():
		var peer_id := int(raw_peer_id)
		var state := states[raw_peer_id] as Dictionary
		compact_players.append([
			peer_id,
			int(state.get("score", 0)),
			int(state.get("round_score", 0)),
			bool(state.get("is_out", false)),
			float(state.get("respawn_at", 0.0)),
			float(state.get("invulnerable_until", 0.0)),
		])
	return {
		"compact": true,
		"server_time": float(full.get("server_time", 0.0)),
		"phase": int(full.get("phase", PaintballMatchRules.Phase.IDLE)),
		"round_number": int(full.get("round_number", 1)),
		"settings": {
			"mode": int(full_settings.get("mode", PaintballMatchRules.GameMode.TEAM_PAINTBALL)),
			"round_count": int(full_settings.get("round_count", 1)),
		},
		"team_scores": (full.get("team_scores", {}) as Dictionary).duplicate(true),
		"objectives": (full.get("objectives", []) as Array).duplicate(true),
		"overtime": bool(full.get("overtime", false)),
		"round_seconds_remaining": float(full.get("round_seconds_remaining", 0.0)),
		"phase_seconds_remaining": float(full.get("phase_seconds_remaining", 0.0)),
		"player_states": compact_players,
	}


func apply(
		snapshot: Dictionary,
		player_nodes: Dictionary,
		local_player: NetworkPaintballPlayer,
		hud: NetworkHUD,
		local_peer_id: int,
		host: bool
	) -> Dictionary:
	var phase := int(snapshot.get("phase", PaintballMatchRules.Phase.IDLE))
	var settings_variant: Variant = snapshot.get("settings", {})
	var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
	var round_number := maxi(1, int(snapshot.get("round_number", 1)))
	var round_count := maxi(1, int(settings.get("round_count", 1)))
	hud.set_round(round_number, round_count)
	if phase == PaintballMatchRules.Phase.COUNTDOWN:
		hud.set_match_timer(float(snapshot.get("phase_seconds_remaining", 0.0)))
	else:
		hud.set_match_timer(float(snapshot.get("round_seconds_remaining", 0.0)))
	var numeric_mode := int(settings.get("mode", PaintballMatchRules.GameMode.TEAM_PAINTBALL))
	var mode_name := PaintballMatchConfig.MODE_TEAM
	if numeric_mode == PaintballMatchRules.GameMode.FREE_FOR_ALL:
		mode_name = PaintballMatchConfig.MODE_FFA
	elif numeric_mode == PaintballMatchRules.GameMode.COLOR_CONTROL:
		mode_name = PaintballMatchConfig.MODE_COLOR_CONTROL
	elif numeric_mode == PaintballMatchRules.GameMode.LAST_TEAM_STANDING:
		mode_name = PaintballMatchConfig.MODE_LAST_TEAM_STANDING
	var team_scores_variant: Variant = snapshot.get("team_scores", {})
	var team_scores: Dictionary = team_scores_variant if team_scores_variant is Dictionary else {}
	var states_variant: Variant = snapshot.get("players", {})
	var states: Dictionary = states_variant if states_variant is Dictionary else {}
	if bool(snapshot.get("compact", false)):
		for row_variant in snapshot.get("player_states", []) as Array:
			if not row_variant is Array or (row_variant as Array).size() < 6:
				continue
			var row := row_variant as Array
			states[int(row[0])] = {
				"score": int(row[1]),
				"round_score": int(row[2]),
				"is_out": bool(row[3]),
				"respawn_at": float(row[4]),
				"invulnerable_until": float(row[5]),
			}
	var local_state := states.get(local_peer_id, {}) as Dictionary
	hud.set_match_scores(mode_name, team_scores, int(local_state.get("round_score", local_state.get("score", 0))))
	var objectives_variant: Variant = snapshot.get("objectives", [])
	hud.set_color_control_state(
		mode_name,
		objectives_variant as Array if objectives_variant is Array else [],
		bool(snapshot.get("overtime", false))
	)
	var competition_enabled := phase == PaintballMatchRules.Phase.PLAYING
	for raw_peer_id in states.keys():
		var player := player_nodes.get(int(raw_peer_id)) as NetworkPaintballPlayer
		if player == null:
			continue
		var state := states[raw_peer_id] as Dictionary
		var out := bool(state.get("is_out", false))
		var protection_left := maxf(0.0, float(state.get("invulnerable_until", 0.0)) - float(snapshot.get("server_time", 0.0)))
		player.set_competitive_state(out, protection_left > 0.0, competition_enabled)
	if local_player != null:
		var local_out := bool(local_state.get("is_out", false))
		var respawn_left := maxf(0.0, float(local_state.get("respawn_at", 0.0)) - float(snapshot.get("server_time", 0.0)))
		var invulnerability_left := maxf(0.0, float(local_state.get("invulnerable_until", 0.0)) - float(snapshot.get("server_time", 0.0)))
		if local_out:
			hud.show_out_state(
				respawn_left,
				phase != PaintballMatchRules.Phase.PLAYING,
				numeric_mode == PaintballMatchRules.GameMode.LAST_TEAM_STANDING
			)
		else:
			hud.clear_out_state()
		hud.set_spawn_protection(invulnerability_left > 0.0, invulnerability_left)
	var round_result: Dictionary = {}
	var match_result: Dictionary = {}
	if phase == PaintballMatchRules.Phase.ROUND_OVER:
		var round_result_variant: Variant = snapshot.get("last_round_result", {})
		if round_result_variant is Dictionary:
			round_result = (round_result_variant as Dictionary).duplicate(true)
	elif phase == PaintballMatchRules.Phase.MATCH_OVER:
		var match_result_variant: Variant = snapshot.get("match_result", {})
		if match_result_variant is Dictionary:
			match_result = (match_result_variant as Dictionary).duplicate(true)
	elif _last_phase in [PaintballMatchRules.Phase.ROUND_OVER, PaintballMatchRules.Phase.MATCH_OVER]:
		hud.hide_match_results()
	var result := {
		"phase_changed": phase != _last_phase,
		"phase": phase,
		"round_number": round_number,
		"round_result": round_result,
		"match_result": match_result,
	}
	_last_phase = phase
	return result
