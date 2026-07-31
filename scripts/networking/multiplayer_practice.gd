class_name MultiplayerPractice
extends Node3D
## Authoritative LAN arena. Peer 1 owns movement, projectiles, legal tags, match
## time, Out/respawn state, scores, rounds, and results. Clients render snapshots.

const NETWORK_PLAYER_SCENE: PackedScene = preload("res://scenes/player/network_player.tscn")
const MATCH_SNAPSHOT_RATE := 5.0

var player_nodes: Dictionary = {}
var local_player: NetworkPaintballPlayer = null
var match_rules: PaintballMatchRules = null
var _server_event_id: int = 0
var _match_snapshot_sequence: int = 0
var _last_received_match_sequence: int = -1
var _last_received_reliable_sequence: int = -1
var _match_sync_elapsed: float = 0.0
var _last_applied_phase: int = -1
var _respawn_cycles: Dictionary = {}
var _returning_to_lobby: bool = false
var _return_lobby_committed: bool = false
var _return_lobby_acks: Dictionary = {}

@onready var arena: PracticeArena = $PracticeArena
@onready var authority_projectiles: PaintballProjectilePool = $AuthorityProjectiles
@onready var cosmetic_projectiles: PaintballProjectilePool = $CosmeticProjectiles
@onready var splat_pool: PaintSplatPool = $SplatPool
@onready var players_root: Node3D = $Players
@onready var hud: NetworkHUD = $NetworkHUD


func _ready() -> void:
	var network := _network_manager()
	if network == null or int(network.get("state")) != 3:
		push_warning("Multiplayer practice opened without an active LAN match.")
		return
	if multiplayer.is_server():
		authority_projectiles.recycle_oldest_when_full = false
		authority_projectiles.initialize_pool(224)
		authority_projectiles.paintball_impact.connect(_on_server_paintball_impact)
		var server_info := network.get("server_info") as Dictionary
		var settings_variant: Variant = server_info.get("match_settings", {})
		var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
		match_rules = PaintballMatchRules.new(settings)
		match_rules.sync_roster(network.get("players") as Dictionary)
		_connect_match_rules()
	else:
		cosmetic_projectiles.initialize_pool(72)
	network.connect(&"lobby_updated", _on_lobby_updated)
	network.connect(&"session_ended", _on_session_ended)
	network.connect(&"match_ready", _on_match_ready)
	hud.leave_requested.connect(_leave_game)
	hud.menu_open_changed.connect(_on_menu_open_changed)
	hud.rematch_requested.connect(_on_rematch_requested)
	hud.next_round_requested.connect(_on_next_round_requested)
	hud.return_to_lobby_requested.connect(_on_return_to_lobby_requested)
	_spawn_roster(network.get("players") as Dictionary)
	hud.update_roster(
		network.get("players") as Dictionary,
		network.get("network_stats") as Dictionary,
		network.get("server_info") as Dictionary
	)
	for player in player_nodes.values():
		(player as NetworkPaintballPlayer).set_network_active(bool(network.get("match_ready_released")))
	network.call(&"report_match_loaded")


func _process(delta: float) -> void:
	if _returning_to_lobby or not multiplayer.is_server() or match_rules == null or not _match_is_ready():
		return
	match_rules.tick(delta)
	_match_sync_elapsed += delta
	if _match_sync_elapsed >= 1.0 / MATCH_SNAPSHOT_RATE:
		_match_sync_elapsed = 0.0
		_broadcast_match_snapshot(false)


func _spawn_roster(roster: Dictionary) -> void:
	var peer_ids: Array = roster.keys()
	peer_ids.sort()
	for index in peer_ids.size():
		var player_peer_id := int(peer_ids[index])
		if player_nodes.has(player_peer_id):
			continue
		var profile := roster[player_peer_id] as Dictionary
		_spawn_player(player_peer_id, profile, index)


func _spawn_player(player_peer_id: int, profile: Dictionary, spawn_index: int) -> void:
	var player := NETWORK_PLAYER_SCENE.instantiate() as NetworkPaintballPlayer
	player.name = str(player_peer_id)
	player.peer_id = player_peer_id
	player.display_name = str(profile.get("name", "Player"))
	player.team_name = str(profile.get("team", "Solo"))
	player.player_color = Color.from_string(str(profile.get("color", "29b6f6")), Color("29b6f6"))
	player.transform = _spawn_transform_for_profile(player_peer_id, profile, spawn_index)
	players_root.add_child(player, true)
	player.spawn_transform = player.global_transform
	player_nodes[player_peer_id] = player
	var network := _network_manager()
	if network != null:
		player.set_network_active(bool(network.get("match_ready_released")))
	if player_peer_id == multiplayer.get_unique_id():
		local_player = player
		player.connection_warning_changed.connect(hud.set_connection_warning)
	if multiplayer.is_server():
		var infinite_paint := match_rules != null and match_rules.uses_infinite_paintballs()
		player.marker.starting_reserve = 120 if infinite_paint else 48
		player.marker.reserve_ammo = player.marker.starting_reserve
		player.marker.ammo_changed.connect(_on_server_ammo_changed.bind(player_peer_id))
		player.marker.reload_started.connect(_on_server_reload_started.bind(player_peer_id))
		player.marker.reload_finished.connect(_on_server_reload_finished.bind(player_peer_id))
		player.marker.dry_fired.connect(_on_server_dry_fired.bind(player_peer_id))
		player.marker.shot_launched.connect(_on_server_shot_launched.bind(player_peer_id))
		player.marker.configure(authority_projectiles, player.camera, player, player.player_color)


func _spawn_transform_for_index(index: int) -> Transform3D:
	var spawn := arena.get_player_spawn_transform()
	var column := index % 6
	var row: int = index / 6
	spawn.origin += Vector3((float(column) - 2.5) * 2.35, 0.0, -float(row) * 2.8)
	return spawn


func _spawn_transform_for_profile(player_peer_id: int, profile: Dictionary, fallback_index: int) -> Transform3D:
	var network := _network_manager()
	var server: Dictionary = network.get("server_info") as Dictionary if network != null else {}
	var settings_variant: Variant = server.get("match_settings", {})
	var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
	var mode := str(settings.get("mode", "team"))
	var team := str(profile.get("team", "Solo"))
	var team_index := 0
	var roster: Dictionary = network.get("players") as Dictionary if network != null else {}
	var ids: Array = roster.keys()
	ids.sort()
	for raw_id in ids:
		var candidate := roster[raw_id] as Dictionary
		if int(raw_id) == player_peer_id:
			break
		if mode == "ffa" or str(candidate.get("team", "Solo")) == team:
			team_index += 1
	if not arena.has_method(&"get_match_spawn_transform"):
		return _spawn_transform_for_index(fallback_index)
	return arena.get_match_spawn_transform(team, team_index if mode == "team" else fallback_index, mode)


func _on_lobby_updated(roster: Dictionary, stats: Dictionary, server: Dictionary) -> void:
	var current_ids: Array = player_nodes.keys()
	for raw_id in current_ids:
		var player_peer_id := int(raw_id)
		if not roster.has(player_peer_id):
			var leaving_player := player_nodes[player_peer_id] as NetworkPaintballPlayer
			player_nodes.erase(player_peer_id)
			if is_instance_valid(leaving_player):
				if multiplayer.is_server():
					authority_projectiles.recycle_for_shooter(leaving_player)
				_retire_player_after_snapshot_grace(leaving_player)
	_spawn_roster(roster)
	if multiplayer.is_server() and match_rules != null:
		match_rules.sync_roster(roster)
	hud.update_roster(roster, stats, server)


func _on_server_paintball_impact(
		collider: Object,
		world_position: Vector3,
		normal: Vector3,
		paint_color: Color,
		shooter: CollisionObject3D
	) -> void:
	if not multiplayer.is_server():
		return
	_server_event_id += 1
	splat_pool.place_splat(world_position, normal, paint_color)
	for recipient_id in _admitted_remote_peer_ids():
		_replicate_impact.rpc_id(recipient_id, _server_event_id, world_position, normal, paint_color)
	if collider is NetworkPaintballPlayer and shooter is NetworkPaintballPlayer:
		var tagged_player := collider as NetworkPaintballPlayer
		var shooting_player := shooter as NetworkPaintballPlayer
		if tagged_player.peer_id == shooting_player.peer_id or match_rules == null:
			return
		var tag_result := match_rules.try_accept_tag(shooting_player.peer_id, tagged_player.peer_id)
		if not bool(tag_result.get("accepted", false)):
			var rejection_reason := str(tag_result.get("reason", ""))
			if rejection_reason == "Spawn protection":
				_send_shot_blocked(shooting_player.peer_id, "That player has spawn protection")
			elif rejection_reason == "Friendly paint only":
				_send_shot_blocked(shooting_player.peer_id, "Friendly paint - teammates stay in")
			return
		_sync_network_stats_from_rules()
		_broadcast_match_snapshot(true)
		var counts_for_score := bool(tag_result.get("counts_for_score", false))
		_handle_tag_local(shooting_player.peer_id, tagged_player.peer_id, paint_color, counts_for_score)
		for recipient_id in _admitted_remote_peer_ids():
			_replicate_tag.rpc_id(
				recipient_id,
				_server_event_id,
				shooting_player.peer_id,
				tagged_player.peer_id,
				paint_color,
				counts_for_score
			)
	elif collider is PaintTarget:
		(collider as PaintTarget).receive_paintball_hit(world_position, normal, paint_color, shooter)
		for recipient_id in _admitted_remote_peer_ids():
			_replicate_target_tag.rpc_id(
				recipient_id,
				(collider as Node).get_path(),
				world_position,
				normal,
				paint_color
			)


func _on_server_shot_launched(origin: Vector3, direction: Vector3, paint_color: Color, shooter_peer_id: int) -> void:
	_server_event_id += 1
	if match_rules != null:
		match_rules.record_shot(shooter_peer_id)
	var recipients := _admitted_remote_peer_ids()
	if shooter_peer_id == 1:
		var save_data := _save_data_manager()
		if save_data != null:
			save_data.call(&"record_local_shot")
	elif recipients.has(shooter_peer_id):
		_receive_accepted_shot.rpc_id(shooter_peer_id, _server_event_id)
	for recipient_id in recipients:
		_replicate_shot.rpc_id(
			recipient_id,
			_server_event_id,
			shooter_peer_id,
			origin,
			direction,
			paint_color
		)


func _on_server_ammo_changed(current: int, reserve: int, owner_peer_id: int) -> void:
	_send_marker_state(owner_peer_id, current, reserve, false, 0.0)


func _on_server_reload_started(duration: float, owner_peer_id: int) -> void:
	var player := player_nodes.get(owner_peer_id) as NetworkPaintballPlayer
	if player != null:
		_send_marker_state(owner_peer_id, player.marker.ammo_in_hopper, player.marker.reserve_ammo, true, duration)


func _on_server_reload_finished(owner_peer_id: int) -> void:
	var player := player_nodes.get(owner_peer_id) as NetworkPaintballPlayer
	if player != null:
		_send_marker_state(owner_peer_id, player.marker.ammo_in_hopper, player.marker.reserve_ammo, false, 0.0)


func _on_server_dry_fired(reserve_remaining: int, owner_peer_id: int) -> void:
	var message := "Hopper empty - press R to refill"
	if reserve_remaining <= 0:
		var player := player_nodes.get(owner_peer_id) as NetworkPaintballPlayer
		if player != null and match_rules != null and match_rules.uses_infinite_paintballs():
			player.marker.reserve_ammo = 120
			player.marker.emit_ammo_state()
			message = "Fresh paintballs ready - press R to refill"
		elif player != null:
			message = "Out of paintballs - a fresh supply arrives when you respawn"
	_send_shot_blocked(owner_peer_id, message)


func _send_shot_blocked(owner_peer_id: int, message: String) -> void:
	if _returning_to_lobby:
		return
	if owner_peer_id == 1:
		hud.show_shot_blocked(message)
	elif player_nodes.has(owner_peer_id):
		_receive_shot_blocked.rpc_id(owner_peer_id, message)


func _send_marker_state(owner_peer_id: int, current: int, reserve: int, reloading: bool, seconds: float) -> void:
	if _returning_to_lobby:
		return
	if not _match_is_ready():
		# Configure() emits an initial ammo signal while scenes are still loading.
		# Update the listen-server HUD locally, but wait for the shared barrier
		# before addressing a client's match-scene RPC path.
		if owner_peer_id == 1:
			hud.set_ammo(current, reserve, reloading)
		return
	if owner_peer_id == 1:
		hud.set_ammo(current, reserve, reloading)
	elif player_nodes.has(owner_peer_id):
		_receive_marker_state.rpc_id(owner_peer_id, current, reserve, reloading, seconds)


@rpc("any_peer", "call_remote", "reliable", 1)
func _server_request_initial_state() -> void:
	if _returning_to_lobby or not multiplayer.is_server() or not _match_is_ready():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var player := player_nodes.get(sender_id) as NetworkPaintballPlayer
	if player != null:
		_receive_marker_state.rpc_id(
			sender_id,
			player.marker.ammo_in_hopper,
			player.marker.reserve_ammo,
			player.marker.is_reloading,
			player.marker.reload_timer.time_left if player.marker.is_reloading else 0.0
		)
	if match_rules != null:
		_match_snapshot_sequence += 1
		_receive_match_snapshot_reliable.rpc_id(sender_id, _match_snapshot_sequence, match_rules.get_snapshot())


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _replicate_shot(event_id: int, shooter_peer_id: int, origin: Vector3, direction: Vector3, paint_color: Color) -> void:
	var shooter := player_nodes.get(shooter_peer_id) as NetworkPaintballPlayer
	if shooter == null:
		return
	cosmetic_projectiles.launch(origin, direction, paint_color, shooter)
	shooter.marker.play_remote_fire_effect(paint_color)
	# Keep the event identifier in the signature to make future duplicate filtering
	# possible without changing the RPC contract.
	if event_id < 0:
		push_warning("Invalid cosmetic event identifier.")


@rpc("authority", "call_remote", "reliable", 1)
func _receive_accepted_shot(_event_id: int) -> void:
	var save_data := _save_data_manager()
	if save_data != null:
		save_data.call(&"record_local_shot")


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _replicate_impact(_event_id: int, world_position: Vector3, normal: Vector3, paint_color: Color) -> void:
	splat_pool.place_splat(world_position, normal, paint_color)


@rpc("authority", "call_remote", "reliable", 1)
func _replicate_tag(
		_event_id: int,
		shooter_peer_id: int,
		tagged_peer_id: int,
		paint_color: Color,
		counts_for_score: bool
	) -> void:
	_handle_tag_local(shooter_peer_id, tagged_peer_id, paint_color, counts_for_score)


@rpc("authority", "call_remote", "reliable", 1)
func _replicate_target_tag(target_path: NodePath, world_position: Vector3, normal: Vector3, paint_color: Color) -> void:
	var target := get_tree().root.get_node_or_null(target_path)
	if target is PaintTarget:
		(target as PaintTarget).receive_paintball_hit(world_position, normal, paint_color, null)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_marker_state(current: int, reserve: int, reloading: bool, _seconds: float) -> void:
	hud.set_ammo(current, reserve, reloading)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_shot_blocked(message: String) -> void:
	hud.show_shot_blocked(message)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_match_snapshot(sequence: int, snapshot: Dictionary) -> void:
	_receive_match_snapshot_common(sequence, snapshot, false)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_match_snapshot_reliable(sequence: int, snapshot: Dictionary) -> void:
	_receive_match_snapshot_common(sequence, snapshot, true)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_player_out(peer_id: int, respawn_seconds: float) -> void:
	_apply_player_out_local(peer_id, respawn_seconds)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_player_respawn(peer_id: int, spawn: Transform3D, protected: bool) -> void:
	var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if player != null:
		player.apply_authoritative_respawn(spawn, protected)
	if local_player != null and local_player.peer_id == peer_id:
		hud.clear_out_state()
		hud.set_spawn_protection(protected)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_round_reset() -> void:
	authority_projectiles.recycle_all()
	cosmetic_projectiles.recycle_all()
	splat_pool.clear_all()
	hud.hide_match_results()


func _handle_tag_local(
		shooter_peer_id: int,
		tagged_peer_id: int,
		paint_color: Color,
		counts_for_score: bool = true
	) -> void:
	var network := _network_manager()
	if network == null:
		return
	var roster := network.get("players") as Dictionary
	var shooter_profile := roster.get(shooter_peer_id, {}) as Dictionary
	var tagged_profile := roster.get(tagged_peer_id, {}) as Dictionary
	var shooter_name := str(shooter_profile.get("name", "Player"))
	var tagged_name := str(tagged_profile.get("name", "Player"))
	hud.add_event(
		"%s tagged teammate %s - no point" % [shooter_name, tagged_name]
		if not counts_for_score else "%s tagged %s" % [shooter_name, tagged_name]
	)
	var local_id := multiplayer.get_unique_id()
	var save_data := _save_data_manager()
	if local_id == shooter_peer_id:
		hud.show_tag_feedback(paint_color)
		if save_data != null and counts_for_score:
			save_data.call(&"record_local_tag")
	elif local_id == tagged_peer_id:
		hud.show_tagged_feedback(paint_color)
		if save_data != null:
			save_data.call(&"record_local_times_tagged")


func _on_menu_open_changed(open: bool) -> void:
	if is_instance_valid(local_player):
		local_player.set_input_enabled(not open)


func _leave_game() -> void:
	var network := _network_manager()
	if network != null:
		network.call(&"leave_session", true, "You left the LAN game.")


func _on_session_ended(_message: String) -> void:
	if is_instance_valid(local_player):
		local_player.set_input_enabled(false)


func _on_match_ready() -> void:
	for player in player_nodes.values():
		(player as NetworkPaintballPlayer).set_network_active(true)
	if multiplayer.is_server():
		if match_rules != null and match_rules.start_match():
			_broadcast_match_snapshot(true)
	else:
		get_tree().create_timer(0.15).timeout.connect(_send_initial_state_request)


func _connect_match_rules() -> void:
	match_rules.phase_changed.connect(_on_rules_phase_changed)
	match_rules.round_started.connect(_on_rules_round_started)
	match_rules.player_marked_out.connect(_on_rules_player_marked_out)
	match_rules.player_respawned.connect(_on_rules_player_respawned)
	match_rules.round_ended.connect(_on_rules_round_ended)
	match_rules.match_ended.connect(_on_rules_match_ended)


func _on_rules_phase_changed(_previous_phase: int, current_phase: int) -> void:
	var competition_active := current_phase in [
		PaintballMatchRules.Phase.PLAYING,
	]
	for player_value in player_nodes.values():
		var player := player_value as NetworkPaintballPlayer
		player.set_competitive_state(player.is_out, player.spawn_protected, competition_active)
	if current_phase in [PaintballMatchRules.Phase.ROUND_OVER, PaintballMatchRules.Phase.MATCH_OVER]:
		authority_projectiles.recycle_all()
	_broadcast_match_snapshot(true)


func _on_rules_round_started(_round_number: int) -> void:
	authority_projectiles.recycle_all()
	splat_pool.clear_all()
	for peer_id_variant in player_nodes.keys():
		var peer_id := int(peer_id_variant)
		_server_respawn_player(peer_id, match_rules.is_player_invulnerable(peer_id))
	for recipient_id in _admitted_remote_peer_ids():
		_receive_round_reset.rpc_id(recipient_id)
	_broadcast_match_snapshot(true)


func _on_rules_player_marked_out(peer_id: int, respawn_seconds: float) -> void:
	var tagged_player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if tagged_player != null:
		# No pre-Out projectile may become score-eligible again after this player
		# respawns. Retire every authority ball owned by the newly Out shooter.
		authority_projectiles.recycle_for_shooter(tagged_player)
	_apply_player_out_local(peer_id, respawn_seconds)
	for recipient_id in _admitted_remote_peer_ids():
		_receive_player_out.rpc_id(recipient_id, peer_id, respawn_seconds)


func _on_rules_player_respawned(peer_id: int) -> void:
	_server_respawn_player(peer_id, match_rules.is_player_invulnerable(peer_id))
	_broadcast_match_snapshot(true)


func _on_rules_round_ended(_result: Dictionary) -> void:
	_sync_network_stats_from_rules()
	_broadcast_match_snapshot(true)


func _on_rules_match_ended(_result: Dictionary) -> void:
	_sync_network_stats_from_rules()
	_broadcast_match_snapshot(true)


func _server_respawn_player(peer_id: int, protected: bool) -> void:
	if not multiplayer.is_server():
		return
	var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if player == null:
		return
	var spawn := _match_spawn_for_peer(peer_id)
	player.apply_authoritative_respawn(spawn, protected)
	for recipient_id in _admitted_remote_peer_ids():
		_receive_player_respawn.rpc_id(recipient_id, peer_id, spawn, protected)


func _match_spawn_for_peer(peer_id: int) -> Transform3D:
	var network := _network_manager()
	if network == null:
		return arena.get_player_spawn_transform()
	var roster := network.get("players") as Dictionary
	var server := network.get("server_info") as Dictionary
	var settings_variant: Variant = server.get("match_settings", {})
	var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
	var mode := str(settings.get("mode", "team"))
	var profile := roster.get(peer_id, {}) as Dictionary
	var team := str(profile.get("team", "Solo"))
	var ids: Array = roster.keys()
	ids.sort()
	var base_index := 0
	for raw_id in ids:
		if int(raw_id) == peer_id:
			break
		var other := roster[raw_id] as Dictionary
		if mode == "ffa" or str(other.get("team", "Solo")) == team:
			base_index += 1
	var cycle := int(_respawn_cycles.get(peer_id, 0))
	_respawn_cycles[peer_id] = cycle + 1
	var spawn_index := (base_index + cycle * (2 if mode == "team" else 3)) % (6 if mode == "team" else 12)
	return arena.get_match_spawn_transform(team, spawn_index, mode)


func _apply_player_out_local(peer_id: int, respawn_seconds: float) -> void:
	var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if player != null:
		player.set_competitive_state(true, false, true)
	if local_player != null and local_player.peer_id == peer_id:
		hud.show_out_state(respawn_seconds)
		hud.set_spawn_protection(false)


func _broadcast_match_snapshot(reliable: bool) -> void:
	if _returning_to_lobby or not multiplayer.is_server() or match_rules == null or not _match_is_ready():
		return
	_match_snapshot_sequence += 1
	var snapshot := match_rules.get_snapshot() if reliable else _build_compact_match_snapshot()
	_apply_match_snapshot(snapshot)
	for recipient_id in _admitted_remote_peer_ids():
		if reliable:
			_receive_match_snapshot_reliable.rpc_id(recipient_id, _match_snapshot_sequence, snapshot)
		else:
			_receive_match_snapshot.rpc_id(recipient_id, _match_snapshot_sequence, snapshot)


func _receive_match_snapshot_common(sequence: int, snapshot: Dictionary, reliable: bool) -> void:
	if _returning_to_lobby:
		return
	# Reliable transitions/results travel on a different ENet channel from compact
	# timer snapshots. A newer compact packet must never suppress an older-but-
	# critical Round Over or Match Over payload that is still in transit.
	if reliable:
		if sequence <= _last_received_reliable_sequence:
			return
		_last_received_reliable_sequence = sequence
		_last_received_match_sequence = maxi(_last_received_match_sequence, sequence)
	elif sequence <= _last_received_match_sequence or sequence <= _last_received_reliable_sequence:
		return
	else:
		_last_received_match_sequence = sequence
	_apply_match_snapshot(snapshot)


func _build_compact_match_snapshot() -> Dictionary:
	var full := match_rules.get_snapshot()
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
		"round_seconds_remaining": float(full.get("round_seconds_remaining", 0.0)),
		"phase_seconds_remaining": float(full.get("phase_seconds_remaining", 0.0)),
		"player_states": compact_players,
	}


func _apply_match_snapshot(snapshot: Dictionary) -> void:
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
	var mode_name := "ffa" if int(settings.get("mode", PaintballMatchRules.GameMode.TEAM_PAINTBALL)) == PaintballMatchRules.GameMode.FREE_FOR_ALL else "team"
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
	var local_id := multiplayer.get_unique_id()
	var local_state := states.get(local_id, {}) as Dictionary
	hud.set_match_scores(mode_name, team_scores, int(local_state.get("round_score", local_state.get("score", 0))))
	var competition_enabled := phase == PaintballMatchRules.Phase.PLAYING
	for raw_peer_id in states.keys():
		var peer_id := int(raw_peer_id)
		var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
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
			hud.show_out_state(respawn_left, phase != PaintballMatchRules.Phase.PLAYING)
		else:
			hud.clear_out_state()
		hud.set_spawn_protection(invulnerability_left > 0.0, invulnerability_left)
	if phase == PaintballMatchRules.Phase.ROUND_OVER:
		var round_result_variant: Variant = snapshot.get("last_round_result", {})
		if round_result_variant is Dictionary and not (round_result_variant as Dictionary).is_empty():
			hud.show_match_results(round_result_variant as Dictionary, multiplayer.is_server())
	elif phase == PaintballMatchRules.Phase.MATCH_OVER:
		var match_result_variant: Variant = snapshot.get("match_result", {})
		if match_result_variant is Dictionary and not (match_result_variant as Dictionary).is_empty():
			hud.show_match_results(match_result_variant as Dictionary, multiplayer.is_server())
	elif _last_applied_phase in [PaintballMatchRules.Phase.ROUND_OVER, PaintballMatchRules.Phase.MATCH_OVER]:
		hud.hide_match_results()
	if phase != _last_applied_phase:
		_on_local_phase_changed(phase, round_number)
	_last_applied_phase = phase


func _on_local_phase_changed(phase: int, round_number: int) -> void:
	match phase:
		PaintballMatchRules.Phase.COUNTDOWN:
			hud.add_event("Round %d starts soon - find a colorful lane!" % round_number)
		PaintballMatchRules.Phase.PLAYING:
			hud.add_event("Round %d started - tag safely and have fun!" % round_number)
		PaintballMatchRules.Phase.ROUND_OVER:
			hud.add_event("Round Over")
		PaintballMatchRules.Phase.MATCH_OVER:
			hud.add_event("Match Over")


func _sync_network_stats_from_rules() -> void:
	if not multiplayer.is_server() or match_rules == null:
		return
	var snapshot := match_rules.get_snapshot()
	var states := snapshot.get("players", {}) as Dictionary
	var replacement: Dictionary = {}
	for raw_peer_id in states.keys():
		var peer_id := int(raw_peer_id)
		var state := states[raw_peer_id] as Dictionary
		replacement[peer_id] = {
			"score": int(state.get("score", 0)),
			"tags": int(state.get("tags", 0)),
			"times_tagged": int(state.get("times_tagged", 0)),
			"shots": int(state.get("shots", 0)),
			"hits": int(state.get("hits", 0)),
			"round_wins": int(state.get("round_wins", 0)),
			"teamwork": int(state.get("tags", 0)),
		}
	var network := _network_manager()
	if network != null and network.has_method(&"server_replace_stats"):
		network.call(&"server_replace_stats", replacement)


func _on_rematch_requested() -> void:
	if not multiplayer.is_server() or match_rules == null:
		return
	var snapshot := match_rules.get_snapshot()
	if int(snapshot.get("phase", 0)) == PaintballMatchRules.Phase.MATCH_OVER:
		_respawn_cycles.clear()
		if match_rules.start_match():
			_sync_network_stats_from_rules()
			_broadcast_match_snapshot(true)
	else:
		_apply_match_snapshot(snapshot)


func _on_next_round_requested() -> void:
	if not multiplayer.is_server() or match_rules == null:
		return
	if match_rules.skip_intermission():
		_broadcast_match_snapshot(true)
	else:
		_apply_match_snapshot(match_rules.get_snapshot())


func _on_return_to_lobby_requested() -> void:
	if not multiplayer.is_server() or _returning_to_lobby:
		return
	_returning_to_lobby = true
	_stop_match_streams_for_lobby()
	var recipients := _admitted_remote_peer_ids()
	for recipient_id in recipients:
		_prepare_return_to_lobby.rpc_id(recipient_id)
	if recipients.is_empty():
		_commit_return_to_lobby()
	else:
		_return_to_lobby_after_timeout()


@rpc("authority", "call_remote", "reliable", 1)
func _prepare_return_to_lobby() -> void:
	if _returning_to_lobby:
		return
	_returning_to_lobby = true
	_stop_match_streams_for_lobby()
	_ack_return_to_lobby.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable", 1)
func _ack_return_to_lobby() -> void:
	if not multiplayer.is_server() or not _returning_to_lobby or _return_lobby_committed:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not _admitted_remote_peer_ids().has(sender_id):
		return
	_return_lobby_acks[sender_id] = true
	for peer_id in _admitted_remote_peer_ids():
		if not _return_lobby_acks.has(peer_id):
			return
	_commit_return_to_lobby()


func _stop_match_streams_for_lobby() -> void:
	authority_projectiles.recycle_all()
	cosmetic_projectiles.recycle_all()
	for player_value in player_nodes.values():
		var player := player_value as NetworkPaintballPlayer
		player.set_input_enabled(false)
		player.set_network_active(false)
		player.set_competitive_state(player.is_out, false, false)
	hud.add_event("Returning everyone to the connected lobby...")


func _return_to_lobby_after_timeout() -> void:
	await get_tree().create_timer(0.65).timeout
	var multiplayer_api: MultiplayerAPI = multiplayer
	if _returning_to_lobby and not _return_lobby_committed \
			and multiplayer_api != null and multiplayer_api.is_server():
		_commit_return_to_lobby()


func _commit_return_to_lobby() -> void:
	if _return_lobby_committed:
		return
	_return_lobby_committed = true
	var network := _network_manager()
	if network != null and network.has_method(&"return_to_lobby"):
		network.call(&"return_to_lobby")


func _retire_player_after_snapshot_grace(player: NetworkPaintballPlayer) -> void:
	# Lobby membership is reliable while snapshots are a separate, unreliable
	# stream. Keep an invisible RPC path briefly so an already-in-flight snapshot
	# cannot target a node freed earlier in the same disconnect transition.
	player.set_input_enabled(false)
	player.set_network_active(false)
	player.set_physics_process(false)
	player.collision_layer = 0
	player.collision_mask = 0
	player.visible = false
	await get_tree().create_timer(0.45).timeout
	if is_instance_valid(player):
		player.queue_free()


func _send_initial_state_request() -> void:
	if not multiplayer.is_server():
		_server_request_initial_state.rpc_id(1)


func _network_manager() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _save_data_manager() -> Node:
	return get_node_or_null("/root/SaveDataManager")


func _admitted_remote_peer_ids() -> Array[int]:
	var result: Array[int] = []
	var network := _network_manager()
	if network == null or not network.has_method(&"get_admitted_remote_peer_ids"):
		return result
	for peer_id_variant in network.call(&"get_admitted_remote_peer_ids") as Array:
		result.append(int(peer_id_variant))
	return result


func _match_is_ready() -> bool:
	var network := _network_manager()
	return network != null and bool(network.get("match_ready_released"))
