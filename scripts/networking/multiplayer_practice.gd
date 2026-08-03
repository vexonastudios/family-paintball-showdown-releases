class_name MultiplayerPractice
extends Node3D
## Authoritative LAN arena. Peer 1 owns movement, projectiles, legal tags, match
## time, Out/respawn state, scores, rounds, and results. Clients render snapshots.

const NETWORK_PLAYER_SCENE: PackedScene = preload("res://scenes/player/network_player.tscn")
const TAGGED_OUT_TRANSITION_SECONDS := 2.5
const REDUCED_MOTION_TRANSITION_SECONDS := 0.16
const PICKUP_COLLECTION_RADIUS := 1.55
const WINNER_SHOWCASE_SECONDS := 6.0

var player_nodes: Dictionary = {}
var local_player: NetworkPaintballPlayer = null
var match_rules: PaintballMatchRules = null
var arena: PaintballArena = null
var _server_event_id: int = 0
var _snapshots := PaintballMatchSnapshots.new()
var _respawn_cycles: Dictionary = {}
var _bot_navigation := PaintballBotNavigation.new()
var _bot_brains: Dictionary = {}
var _objective_presenter: PaintballColorControlPresenter = null
var _returning_to_lobby: bool = false
var _return_lobby_committed: bool = false
var _return_lobby_acks: Dictionary = {}
var _spectator_camera: Camera3D = null
var _spectator_target_peer_id: int = 0
var _spectator_active: bool = false
var _spectator_transition_remaining: float = 0.0
var _local_out_transition_started: bool = false
var _map_walkthrough: bool = false
var _match_playing: bool = false
var _ffa_announced_milestones: Dictionary = {}
var _pickup_nodes: Array[PaintballPickup] = []
var _pickup_states: Array[Dictionary] = []
var _player_powerup_expiry: Dictionary = {}
var _last_countdown_second: int = -1
var _winner_showcase_active: bool = false
var _winner_showcase_remaining: float = 0.0
var _winner_showcase_elapsed: float = 0.0
var _winner_showcase_target_peer_id: int = 0
var _winner_showcase_round_number: int = -1
var _winner_showcase_result: Dictionary = {}

@onready var map_loader: PaintballMapLoader = $MapLoader
@onready var authority_projectiles: PaintballProjectilePool = $AuthorityProjectiles
@onready var cosmetic_projectiles: PaintballProjectilePool = $CosmeticProjectiles
@onready var splat_pool: PaintSplatPool = $SplatPool
@onready var players_root: Node3D = $Players
@onready var pickups_root: Node3D = $Pickups
@onready var hud: NetworkHUD = $NetworkHUD


func _ready() -> void:
	var network := _network_manager()
	if network == null or int(network.get("state")) != 3:
		push_warning("Multiplayer practice opened without an active LAN match.")
		return
	var server_info := network.get("server_info") as Dictionary
	_map_walkthrough = bool(server_info.get("map_walkthrough", false))
	var settings_variant: Variant = server_info.get("match_settings", {})
	var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
	var selected_map := str(settings.get("map", server_info.get("map", PaintballMatchConfig.DEFAULT_MAP)))
	arena = map_loader.load_map(selected_map)
	if arena == null:
		push_error("The selected paintball arena could not be created.")
		return
	_spawn_gameplay_pickups()
	if PaintballMatchConfig.normalize_mode(settings.get("mode", PaintballMatchConfig.MODE_TEAM)) == PaintballMatchConfig.MODE_COLOR_CONTROL:
		_objective_presenter = PaintballColorControlPresenter.new()
		_objective_presenter.name = "ColorControlObjectives"
		add_child(_objective_presenter)
		_objective_presenter.configure(arena.get_color_control_zones())
	PaintballGraphicsProfile.apply_scene(self)
	_create_spectator_camera()
	if multiplayer.is_server():
		await get_tree().physics_frame
		_bot_navigation.rebuild(arena)
		authority_projectiles.recycle_oldest_when_full = false
		authority_projectiles.initialize_pool(224)
		authority_projectiles.paintball_impact.connect(_on_server_paintball_impact)
		match_rules = PaintballMatchRules.new(settings)
		match_rules.configure_color_control_zones(arena.get_color_control_zones())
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
	if _winner_showcase_active:
		_update_winner_showcase(delta)
	else:
		_update_spectator(delta)
	if _returning_to_lobby or not multiplayer.is_server() or match_rules == null or not _match_is_ready():
		return
	_server_tick_pickups()
	if not _map_walkthrough:
		match_rules.tick(delta, _server_player_positions())
	if _snapshots.should_broadcast(delta):
		_broadcast_match_snapshot(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _spectator_active or event.is_echo() or not event.is_pressed():
		return
	if event.is_action(&"move_left"):
		_cycle_spectator(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action(&"move_right"):
		_cycle_spectator(1)
		get_viewport().set_input_as_handled()


func _spawn_roster(roster: Dictionary) -> void:
	var peer_ids: Array = roster.keys()
	peer_ids.sort()
	for index in peer_ids.size():
		var player_peer_id := int(peer_ids[index])
		if player_nodes.has(player_peer_id):
			continue
		var profile := roster[player_peer_id] as Dictionary
		_spawn_player(player_peer_id, profile, index)
	# Packed player scenes also serve offline practice and therefore ship with a
	# current camera. Reassert local ownership after every roster expansion so a
	# newly added remote body can never leave the viewport on the spectator rig.
	if is_instance_valid(local_player) and not _spectator_active and not _winner_showcase_active:
		local_player.camera.make_current()


func _spawn_gameplay_pickups() -> void:
	_pickup_nodes.clear()
	_pickup_states.clear()
	for specification_variant in arena.get_gameplay_pickups():
		if not specification_variant is Dictionary:
			continue
		var specification := specification_variant as Dictionary
		var pickup := PaintballPickup.new()
		pickup.configure(specification)
		pickups_root.add_child(pickup)
		_pickup_nodes.append(pickup)
		_pickup_states.append({
			"available": true,
			"respawn_at_msec": 0,
			"type": pickup.pickup_type,
			"respawn_seconds": pickup.respawn_seconds,
		})


func _server_tick_pickups() -> void:
	var now := Time.get_ticks_msec()
	_server_expire_powerups(now)
	if not _map_walkthrough and not _match_playing:
		return
	for pickup_index in _pickup_states.size():
		var state := _pickup_states[pickup_index]
		if not bool(state.get("available", false)):
			if now >= int(state.get("respawn_at_msec", 0)):
				state["available"] = true
				state["respawn_at_msec"] = 0
				_pickup_states[pickup_index] = state
				_set_pickup_available_local(pickup_index, true, 0.0)
				for recipient_id in _admitted_remote_peer_ids():
					_receive_pickup_available.rpc_id(recipient_id, pickup_index)
			else:
				continue
		var pickup := _pickup_nodes[pickup_index]
		for player_variant in player_nodes.values():
			var player := player_variant as NetworkPaintballPlayer
			if not _player_can_collect_pickup(player, pickup.pickup_type):
				continue
			if player.global_position.distance_squared_to(pickup.global_position) \
					> PICKUP_COLLECTION_RADIUS * PICKUP_COLLECTION_RADIUS:
				continue
			_server_collect_pickup(pickup_index, player)
			break


func _player_can_collect_pickup(player: NetworkPaintballPlayer, pickup_type: String) -> bool:
	if player == null or player.is_out or not player.network_active or not player.competition_enabled:
		return false
	match PaintballPickup.normalize_type(pickup_type):
		PaintballPickup.TYPE_QUICK_FILL:
			return player.marker.ammo_in_hopper < player.marker.hopper_capacity \
				or player.marker.reserve_ammo < player.marker.starting_reserve
		PaintballPickup.TYPE_SPEED_BURST:
			return not player.speed_burst_active
		PaintballPickup.TYPE_RAPID_MARKER:
			return not player.rapid_marker_active
	return false


func _server_collect_pickup(pickup_index: int, player: NetworkPaintballPlayer) -> void:
	if not multiplayer.is_server() or pickup_index < 0 or pickup_index >= _pickup_states.size():
		return
	var state := _pickup_states[pickup_index]
	if not bool(state.get("available", false)):
		return
	var pickup_type := str(state.get("type", PaintballPickup.TYPE_QUICK_FILL))
	var duration := PaintballPickup.effect_duration(pickup_type)
	var respawn_seconds := float(state.get("respawn_seconds", 22.0))
	state["available"] = false
	state["respawn_at_msec"] = Time.get_ticks_msec() + int(respawn_seconds * 1000.0)
	_pickup_states[pickup_index] = state
	_apply_server_pickup(player, pickup_type, duration)
	_receive_pickup_collected(pickup_index, pickup_type, player.peer_id, duration, respawn_seconds)
	for recipient_id in _admitted_remote_peer_ids():
		_receive_pickup_collected.rpc_id(
			recipient_id,
			pickup_index,
			pickup_type,
			player.peer_id,
			duration,
			respawn_seconds
		)


func _apply_server_pickup(player: NetworkPaintballPlayer, pickup_type: String, duration: float) -> void:
	match PaintballPickup.normalize_type(pickup_type):
		PaintballPickup.TYPE_QUICK_FILL:
			player.marker.grant_quick_fill(12)
		PaintballPickup.TYPE_SPEED_BURST, PaintballPickup.TYPE_RAPID_MARKER:
			var effects := _player_powerup_expiry.get(player.peer_id, {}) as Dictionary
			effects[pickup_type] = Time.get_ticks_msec() + int(duration * 1000.0)
			_player_powerup_expiry[player.peer_id] = effects
			player.set_pickup_effect(pickup_type, true)


func _server_expire_powerups(now_msec: int) -> void:
	for peer_variant in _player_powerup_expiry.keys():
		var peer_id := int(peer_variant)
		var effects := _player_powerup_expiry[peer_variant] as Dictionary
		for type_variant in effects.keys():
			if now_msec < int(effects[type_variant]):
				continue
			var pickup_type := str(type_variant)
			effects.erase(type_variant)
			var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
			if player != null:
				player.set_pickup_effect(pickup_type, false)
			_send_powerup_state(peer_id, pickup_type, false, 0.0)
		if effects.is_empty():
			_player_powerup_expiry.erase(peer_variant)
		else:
			_player_powerup_expiry[peer_variant] = effects


func _clear_player_powerups(peer_id: int, notify_owner: bool = true) -> void:
	var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if player != null:
		player.clear_pickup_effects()
	var effects := _player_powerup_expiry.get(peer_id, {}) as Dictionary
	_player_powerup_expiry.erase(peer_id)
	if not notify_owner:
		return
	for pickup_type in [PaintballPickup.TYPE_SPEED_BURST, PaintballPickup.TYPE_RAPID_MARKER]:
		if effects.has(pickup_type) or (player != null and peer_id == multiplayer.get_unique_id()):
			_send_powerup_state(peer_id, pickup_type, false, 0.0)


func _clear_all_powerups(notify_owners: bool = true) -> void:
	for peer_variant in player_nodes.keys():
		_clear_player_powerups(int(peer_variant), notify_owners)
	_player_powerup_expiry.clear()


func _reset_all_pickups() -> void:
	for pickup_index in _pickup_states.size():
		var state := _pickup_states[pickup_index]
		state["available"] = true
		state["respawn_at_msec"] = 0
		_pickup_states[pickup_index] = state
		_set_pickup_available_local(pickup_index, true, 0.0)


func _set_pickup_available_local(pickup_index: int, available: bool, remaining_seconds: float) -> void:
	if pickup_index < 0 or pickup_index >= _pickup_nodes.size():
		return
	_pickup_nodes[pickup_index].set_available(available, remaining_seconds)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_pickup_collected(
		pickup_index: int,
		pickup_type: String,
		collector_peer_id: int,
		duration: float,
		respawn_seconds: float
	) -> void:
	_set_pickup_available_local(pickup_index, false, respawn_seconds)
	if pickup_index >= 0 and pickup_index < _pickup_nodes.size():
		_pickup_nodes[pickup_index].play_collected()
	if local_player == null or local_player.peer_id != collector_peer_id:
		return
	if duration > 0.0:
		local_player.set_pickup_effect(pickup_type, true)
	hud.show_pickup_acquired(pickup_type, duration)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_pickup_available(pickup_index: int) -> void:
	_set_pickup_available_local(pickup_index, true, 0.0)


func _send_powerup_state(peer_id: int, pickup_type: String, active: bool, remaining_seconds: float) -> void:
	if peer_id == multiplayer.get_unique_id():
		_receive_powerup_state(peer_id, pickup_type, active, remaining_seconds)
	elif _admitted_remote_peer_ids().has(peer_id):
		_receive_powerup_state.rpc_id(peer_id, peer_id, pickup_type, active, remaining_seconds)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_powerup_state(peer_id: int, pickup_type: String, active: bool, remaining_seconds: float) -> void:
	if local_player == null or local_player.peer_id != peer_id:
		return
	local_player.set_pickup_effect(pickup_type, active)
	hud.set_powerup_state(pickup_type, active, remaining_seconds)


func _server_pickup_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	var now := Time.get_ticks_msec()
	for state in _pickup_states:
		var available := bool(state.get("available", false))
		snapshot.append({
			"available": available,
			"remaining": 0.0 if available else maxf(0.0, float(int(state.get("respawn_at_msec", 0)) - now) / 1000.0),
		})
	return snapshot


func _server_powerup_snapshot(peer_id: int) -> Dictionary:
	var result: Dictionary = {}
	var effects := _player_powerup_expiry.get(peer_id, {}) as Dictionary
	var now := Time.get_ticks_msec()
	for type_variant in effects.keys():
		var remaining := maxf(0.0, float(int(effects[type_variant]) - now) / 1000.0)
		if remaining > 0.0:
			result[str(type_variant)] = remaining
	return result


@rpc("authority", "call_remote", "reliable", 1)
func _receive_pickup_snapshot(pickup_snapshot: Array, powerup_snapshot: Dictionary) -> void:
	for pickup_index in mini(pickup_snapshot.size(), _pickup_nodes.size()):
		var state_variant: Variant = pickup_snapshot[pickup_index]
		if not state_variant is Dictionary:
			continue
		var state := state_variant as Dictionary
		_set_pickup_available_local(
			pickup_index,
			bool(state.get("available", false)),
			float(state.get("remaining", 0.0))
		)
	if local_player == null:
		return
	local_player.clear_pickup_effects()
	hud.clear_powerups()
	for type_variant in powerup_snapshot.keys():
		var pickup_type := str(type_variant)
		var remaining := float(powerup_snapshot[type_variant])
		local_player.set_pickup_effect(pickup_type, true)
		hud.set_powerup_state(pickup_type, true, remaining)


func _spawn_player(player_peer_id: int, profile: Dictionary, spawn_index: int) -> void:
	var player := NETWORK_PLAYER_SCENE.instantiate() as NetworkPaintballPlayer
	# Disable the packed scene's offline current-camera default before entering
	# the tree. Otherwise each bot briefly steals the viewport during _ready(),
	# and clearing it makes Godot fall back to the ground-level spectator camera.
	var packed_camera := player.get_node("Head/Camera3D") as Camera3D
	packed_camera.current = false
	player.name = str(player_peer_id)
	player.peer_id = player_peer_id
	player.display_name = str(profile.get("name", "Player"))
	player.team_name = str(profile.get("team", "Solo"))
	player.player_color = Color.from_string(str(profile.get("color", "29b6f6")), Color("29b6f6"))
	player.is_bot_controlled = PaintballLobbyRoster.is_bot_profile(profile)
	player.configure_family_profile(
		profile.get("height_cm", PaintballFamilyProfile.DEFAULT_HEIGHT_CM),
		_family_heights_enabled(),
		profile.get("portrait_png", PackedByteArray())
	)
	var initial_spawn := _spawn_transform_for_profile(player_peer_id, profile, spawn_index)
	players_root.add_child(player, true)
	# Initial entry must run the same complete body/camera reset as every later
	# respawn. Merely assigning transform before the CharacterBody entered the
	# physics world could leave its first collision recovery below the floor;
	# being tagged appeared to "fix" it because respawn used this full path.
	player.apply_authoritative_respawn(initial_spawn, false)
	player_nodes[player_peer_id] = player
	var network := _network_manager()
	if network != null:
		player.set_network_active(bool(network.get("match_ready_released")))
	if player_peer_id == multiplayer.get_unique_id():
		local_player = player
		player.connection_warning_changed.connect(hud.set_connection_warning)
		player.crouch_state_changed.connect(hud.set_crouch_state)
		hud.set_crouch_state(player.is_crouching, false)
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
		if player.is_bot_controlled:
			var brain := PaintballBotBrain.new()
			brain.name = "BotBrain%d" % player_peer_id
			add_child(brain)
			brain.configure(
				player,
				self,
				_bot_navigation,
				str(profile.get("bot_difficulty", PaintballMatchConfig.BOT_DIFFICULTY_NORMAL)),
				player_peer_id * 7919
			)
			_bot_brains[player_peer_id] = brain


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
		if not PaintballMatchConfig.is_team_mode(mode) or str(candidate.get("team", "Solo")) == team:
			team_index += 1
	if not arena.has_method(&"get_match_spawn_transform"):
		return _spawn_transform_for_index(fallback_index)
	return arena.get_match_spawn_transform(team, team_index if PaintballMatchConfig.is_team_mode(mode) else fallback_index, mode)


func _family_heights_enabled() -> bool:
	var network := _network_manager()
	if network == null:
		return true
	var server := network.get("server_info") as Dictionary
	var settings_variant: Variant = server.get("match_settings", {})
	return bool((settings_variant as Dictionary).get("family_heights", true)) \
		if settings_variant is Dictionary else true


func _on_lobby_updated(roster: Dictionary, stats: Dictionary, server: Dictionary) -> void:
	var current_ids: Array = player_nodes.keys()
	for raw_id in current_ids:
		var player_peer_id := int(raw_id)
		if not roster.has(player_peer_id):
			var leaving_player := player_nodes[player_peer_id] as NetworkPaintballPlayer
			player_nodes.erase(player_peer_id)
			var brain := _bot_brains.get(player_peer_id) as PaintballBotBrain
			_bot_brains.erase(player_peer_id)
			if is_instance_valid(brain):
				brain.queue_free()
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
	_show_local_nearby_impact(world_position)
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
				_send_shot_blocked(shooting_player.peer_id, "SPAWN PROTECTED - TRY AGAIN IN A MOMENT")
			elif rejection_reason == "Friendly paint only":
				_send_shot_blocked(shooting_player.peer_id, "Friendly paint - teammates stay in")
			return
		_sync_network_stats_from_rules()
		_broadcast_match_snapshot(true)
		var counts_for_score := bool(tag_result.get("counts_for_score", false))
		_handle_tag_local(shooting_player.peer_id, tagged_player.peer_id, paint_color, counts_for_score)
		var ffa_tags_remaining := _ffa_near_win_remaining(tag_result)
		if ffa_tags_remaining > 0:
			_show_ffa_near_win(shooting_player.peer_id, ffa_tags_remaining)
		for recipient_id in _admitted_remote_peer_ids():
			_replicate_tag.rpc_id(
				recipient_id,
				_server_event_id,
				shooting_player.peer_id,
				tagged_player.peer_id,
				paint_color,
				counts_for_score
			)
			if ffa_tags_remaining > 0:
				_receive_ffa_near_win.rpc_id(
					recipient_id,
					_server_event_id,
					shooting_player.peer_id,
					ffa_tags_remaining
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
	elif _admitted_remote_peer_ids().has(owner_peer_id):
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
	elif _admitted_remote_peer_ids().has(owner_peer_id):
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
		_receive_match_snapshot_reliable.rpc_id(sender_id, _snapshots.next_sequence(), match_rules.get_snapshot())
	_receive_pickup_snapshot.rpc_id(
		sender_id,
		_server_pickup_snapshot(),
		_server_powerup_snapshot(sender_id)
	)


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
	_show_local_nearby_impact(world_position)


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
func _receive_ffa_near_win(
		_event_id: int,
		leader_peer_id: int,
		tags_remaining: int
	) -> void:
	_show_ffa_near_win(leader_peer_id, tags_remaining)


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
		_stop_spectating()
		hud.clear_out_state()
		hud.set_spawn_protection(protected)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_round_reset() -> void:
	_cancel_winner_showcase()
	_winner_showcase_round_number = -1
	_ffa_announced_milestones.clear()
	authority_projectiles.recycle_all()
	cosmetic_projectiles.recycle_all()
	splat_pool.clear_all()
	_reset_all_pickups()
	if local_player != null:
		local_player.clear_pickup_effects()
	hud.clear_powerups()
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
		var direction_radians := 0.0
		var has_direction := false
		var attacker := player_nodes.get(shooter_peer_id) as NetworkPaintballPlayer
		if attacker != null and local_player != null:
			var toward_attacker := attacker.global_position - local_player.global_position
			toward_attacker.y = 0.0
			var view_forward := -local_player.camera.global_basis.z
			view_forward.y = 0.0
			var view_right := local_player.camera.global_basis.x
			view_right.y = 0.0
			if toward_attacker.length_squared() > 0.01 and view_forward.length_squared() > 0.01:
				toward_attacker = toward_attacker.normalized()
				direction_radians = atan2(toward_attacker.dot(view_right.normalized()), toward_attacker.dot(view_forward.normalized()))
				has_direction = true
		hud.show_tagged_feedback(paint_color, shooter_name, direction_radians, has_direction)
		if save_data != null:
			save_data.call(&"record_local_times_tagged")


func _ffa_near_win_remaining(tag_result: Dictionary) -> int:
	if match_rules == null or not bool(tag_result.get("counts_for_score", false)):
		return 0
	var settings := match_rules.get_settings()
	if int(settings.get("mode", PaintballMatchRules.GameMode.TEAM_PAINTBALL)) != PaintballMatchRules.GameMode.FREE_FOR_ALL:
		return 0
	var shooter_round_score := int(tag_result.get("shooter_round_score", 0))
	var shooter_peer_id := int(tag_result.get("shooter_peer_id", 0))
	var snapshot_players := match_rules.get_snapshot().get("players", {}) as Dictionary
	for peer_id_variant in snapshot_players:
		if int(peer_id_variant) == shooter_peer_id:
			continue
		var player_state := snapshot_players[peer_id_variant] as Dictionary
		if int(player_state.get("round_score", 0)) > shooter_round_score:
			return 0
	var remaining := int(settings.get("score_limit", 15)) - shooter_round_score
	return remaining if remaining in [3, 2, 1] else 0


func _show_ffa_near_win(leader_peer_id: int, tags_remaining: int) -> void:
	var remaining := clampi(tags_remaining, 1, 3)
	var milestone_key := "%d:%d" % [leader_peer_id, remaining]
	if _ffa_announced_milestones.has(milestone_key):
		return
	_ffa_announced_milestones[milestone_key] = true
	var network := _network_manager()
	if network == null:
		return
	var roster := network.get("players") as Dictionary
	var leader_profile := roster.get(leader_peer_id, {}) as Dictionary
	var leader_name := str(leader_profile.get("name", "The leader"))
	var tag_word := "tag" if remaining == 1 else "tags"
	hud.add_event("%s needs %d more %s to win" % [leader_name, remaining, tag_word])
	hud.show_ffa_near_win(leader_name, remaining)


func _show_local_nearby_impact(world_position: Vector3) -> void:
	if local_player == null or local_player.is_out:
		return
	var distance := local_player.global_position.distance_to(world_position)
	if distance < 0.75 or distance > 3.2:
		return
	var toward_impact := world_position - local_player.global_position
	toward_impact.y = 0.0
	var view_forward := -local_player.camera.global_basis.z
	view_forward.y = 0.0
	var view_right := local_player.camera.global_basis.x
	view_right.y = 0.0
	if toward_impact.length_squared() <= 0.01 or view_forward.length_squared() <= 0.01:
		return
	toward_impact = toward_impact.normalized()
	var direction_radians := atan2(
		toward_impact.dot(view_right.normalized()),
		toward_impact.dot(view_forward.normalized())
	)
	hud.show_nearby_impact(direction_radians)


func _on_menu_open_changed(open: bool) -> void:
	if is_instance_valid(local_player):
		local_player.set_input_enabled(not open)


func _leave_game() -> void:
	var network := _network_manager()
	if network != null:
		network.call(
			&"leave_session",
			true,
			"Walkthrough finished." if _map_walkthrough else "You left the LAN game."
		)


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
	match_rules.objective_event.connect(_on_rules_objective_event)
	match_rules.round_ended.connect(_on_rules_round_ended)
	match_rules.match_ended.connect(_on_rules_match_ended)


func _on_rules_phase_changed(_previous_phase: int, current_phase: int) -> void:
	var competition_active := current_phase in [
		PaintballMatchRules.Phase.PLAYING,
	]
	_match_playing = competition_active
	for player_value in player_nodes.values():
		var player := player_value as NetworkPaintballPlayer
		player.set_competitive_state(player.is_out, player.spawn_protected, competition_active)
	if current_phase in [PaintballMatchRules.Phase.ROUND_OVER, PaintballMatchRules.Phase.MATCH_OVER]:
		authority_projectiles.recycle_all()
		_clear_all_powerups()
	_broadcast_match_snapshot(true)


func _on_rules_round_started(_round_number: int) -> void:
	_ffa_announced_milestones.clear()
	authority_projectiles.recycle_all()
	splat_pool.clear_all()
	_clear_all_powerups(false)
	_reset_all_pickups()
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
	_clear_player_powerups(peer_id)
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


func _on_rules_objective_event(event: Dictionary) -> void:
	if str(event.get("type", "")) != "captured":
		return
	_show_objective_event(event)
	for recipient_id in _admitted_remote_peer_ids():
		_receive_objective_event.rpc_id(recipient_id, event)
	_broadcast_match_snapshot(true)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_objective_event(event: Dictionary) -> void:
	_show_objective_event(event)


func _show_objective_event(event: Dictionary) -> void:
	var team_name := str(event.get("team_name", "A team"))
	var zone_name := str(event.get("zone_name", "a control zone"))
	hud.add_event("%s captured %s" % [team_name, zone_name])
	hud.show_match_notice(
		"%s CAPTURED" % zone_name,
		"%s now controls this zone." % team_name,
		NetworkHUD.NOTICE_SUCCESS
	)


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
		if not PaintballMatchConfig.is_team_mode(mode) or str(other.get("team", "Solo")) == team:
			base_index += 1
	var cycle := int(_respawn_cycles.get(peer_id, 0))
	_respawn_cycles[peer_id] = cycle + 1
	var team_mode := PaintballMatchConfig.is_team_mode(mode)
	var spawn_index := (base_index + cycle * (2 if team_mode else 3)) % (6 if team_mode else 12)
	return arena.get_match_spawn_transform(team, spawn_index, mode)


func _apply_player_out_local(peer_id: int, respawn_seconds: float) -> void:
	var player := player_nodes.get(peer_id) as NetworkPaintballPlayer
	if player != null:
		player.set_competitive_state(true, false, true)
	if local_player != null and local_player.peer_id == peer_id:
		hud.clear_powerups()
		hud.show_out_state(respawn_seconds, false, _is_last_team_standing_mode())
		hud.set_spawn_protection(false)
		_start_local_out_transition()


func _is_last_team_standing_mode() -> bool:
	var network := _network_manager()
	if network == null:
		return false
	var server_variant: Variant = network.get("server_info")
	var server: Dictionary = server_variant if server_variant is Dictionary else {}
	var settings_variant: Variant = server.get("match_settings", {})
	var settings: Dictionary = settings_variant if settings_variant is Dictionary else {}
	return PaintballMatchConfig.normalize_mode(
		settings.get("mode", server.get("game_mode", PaintballMatchConfig.MODE_TEAM))
	) == PaintballMatchConfig.MODE_LAST_TEAM_STANDING


func _create_spectator_camera() -> void:
	_spectator_camera = Camera3D.new()
	_spectator_camera.name = "TeammateSpectatorCamera"
	_spectator_camera.current = false
	_spectator_camera.fov = 72.0
	_spectator_camera.near = 0.08
	_spectator_camera.cull_mask = 1
	add_child(_spectator_camera)
	_spectator_camera.current = false


func _update_spectator(delta: float) -> void:
	if not is_instance_valid(local_player) or not local_player.is_out:
		_local_out_transition_started = false
		_spectator_transition_remaining = 0.0
		if _spectator_active:
			_stop_spectating()
		return
	if not _local_out_transition_started:
		_start_local_out_transition()
	if not _spectator_active:
		_spectator_transition_remaining = maxf(0.0, _spectator_transition_remaining - delta)
		if _spectator_transition_remaining > 0.0:
			return
		_begin_spectating()
	var target := player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if not _is_valid_spectator_target(target):
		_cycle_spectator(1)
		target = player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if not _is_valid_spectator_target(target):
		hud.show_spectator_target("", true)
		return
	var focus := target.global_position + Vector3.UP * maxf(1.1, target.get_current_eye_height() * 0.82)
	var desired_position := focus + target.global_basis.z.normalized() * 4.2 + Vector3.UP * 1.15
	var query := PhysicsRayQueryParameters3D.create(focus, desired_position)
	query.collision_mask = 1
	query.exclude = [target.get_rid()]
	var collision := get_world_3d().direct_space_state.intersect_ray(query)
	if not collision.is_empty():
		desired_position = collision.get("position", desired_position) as Vector3
		desired_position += (collision.get("normal", Vector3.UP) as Vector3) * 0.24
	_spectator_camera.global_position = _spectator_camera.global_position.lerp(
		desired_position,
		clampf(delta * 8.0, 0.0, 1.0)
	)
	var forward_focus := focus - target.global_basis.z.normalized() * 2.2
	_spectator_camera.look_at(forward_focus, Vector3.UP)


func _start_local_out_transition() -> void:
	if _local_out_transition_started or not is_instance_valid(local_player):
		return
	_local_out_transition_started = true
	var settings := get_node_or_null("/root/SettingsManager")
	var reduced_motion := settings != null and bool(settings.get("reduce_motion"))
	_spectator_transition_remaining = (
		REDUCED_MOTION_TRANSITION_SECONDS if reduced_motion else TAGGED_OUT_TRANSITION_SECONDS
	)
	local_player.play_local_tagged_out_presentation()


func _begin_spectating() -> void:
	if _spectator_active or not is_instance_valid(_spectator_camera) or not is_instance_valid(local_player):
		return
	_spectator_active = true
	local_player.camera.current = false
	_spectator_camera.current = true
	_cycle_spectator(1)
	var target := player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if _is_valid_spectator_target(target):
		var focus := target.global_position + Vector3.UP * maxf(1.1, target.get_current_eye_height() * 0.82)
		_spectator_camera.global_position = focus + target.global_basis.z.normalized() * 4.2 + Vector3.UP * 1.15


func _stop_spectating() -> void:
	var previous_target := player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(previous_target):
		previous_target.avatar.set_spectator_focus(false)
	_spectator_active = false
	_spectator_target_peer_id = 0
	_local_out_transition_started = false
	_spectator_transition_remaining = 0.0
	if is_instance_valid(_spectator_camera):
		_spectator_camera.current = false
	if is_instance_valid(local_player):
		local_player.camera.current = true
	if is_instance_valid(hud):
		hud.show_spectator_target("", true)


func _cycle_spectator(direction: int) -> void:
	var previous_target := player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(previous_target):
		previous_target.avatar.set_spectator_focus(false)
	var candidates := _spectator_candidates()
	if candidates.is_empty():
		_spectator_target_peer_id = 0
		hud.show_spectator_target("", true)
		return
	var current_index := candidates.find(_spectator_target_peer_id)
	var next_index := 0 if current_index < 0 else posmod(current_index + signi(direction), candidates.size())
	_spectator_target_peer_id = int(candidates[next_index])
	var target := player_nodes.get(_spectator_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(target):
		target.avatar.set_spectator_focus(true)
	hud.show_spectator_target(target.display_name if target != null else "", _spectator_is_team_only())


func _spectator_candidates() -> Array[int]:
	var candidates: Array[int] = []
	if not is_instance_valid(local_player):
		return candidates
	var team_only := _spectator_is_team_only()
	var peer_ids: Array = player_nodes.keys()
	peer_ids.sort()
	for peer_id_variant in peer_ids:
		var peer_id := int(peer_id_variant)
		var candidate := player_nodes.get(peer_id) as NetworkPaintballPlayer
		if peer_id == local_player.peer_id or not _is_valid_spectator_target(candidate):
			continue
		if team_only and candidate.team_name != local_player.team_name:
			continue
		candidates.append(peer_id)
	return candidates


func _spectator_is_team_only() -> bool:
	var network := _network_manager()
	if network == null:
		return true
	var server := network.get("server_info") as Dictionary
	var settings := server.get("match_settings", {}) as Dictionary
	return PaintballMatchConfig.is_team_mode(settings.get("mode", PaintballMatchConfig.MODE_TEAM))


func _is_valid_spectator_target(target: NetworkPaintballPlayer) -> bool:
	return is_instance_valid(target) and target != local_player and not target.is_out and target.visible


func is_spectating() -> bool:
	return _spectator_active


func get_spectator_target_peer_id() -> int:
	return _spectator_target_peer_id


func _broadcast_match_snapshot(reliable: bool) -> void:
	if _returning_to_lobby or not multiplayer.is_server() or match_rules == null or not _match_is_ready():
		return
	var sequence := _snapshots.next_sequence()
	var snapshot := match_rules.get_snapshot() if reliable else _snapshots.build_compact(match_rules)
	_apply_match_snapshot(snapshot)
	for recipient_id in _admitted_remote_peer_ids():
		if reliable:
			_receive_match_snapshot_reliable.rpc_id(recipient_id, sequence, snapshot)
		else:
			_receive_match_snapshot.rpc_id(recipient_id, sequence, snapshot)


func _receive_match_snapshot_common(sequence: int, snapshot: Dictionary, reliable: bool) -> void:
	if _returning_to_lobby or not _snapshots.accept(sequence, reliable):
		return
	_apply_match_snapshot(snapshot)


func _apply_match_snapshot(snapshot: Dictionary) -> void:
	var result := _snapshots.apply(
		snapshot,
		player_nodes,
		local_player,
		hud,
		multiplayer.get_unique_id(),
		multiplayer.is_server()
	)
	if _objective_presenter != null:
		var objectives_variant: Variant = snapshot.get("objectives", [])
		if objectives_variant is Array:
			_objective_presenter.apply_snapshot(objectives_variant as Array)
	if bool(result.get("phase_changed", false)):
		_on_local_phase_changed(int(result["phase"]), int(result["round_number"]))
	_update_countdown_presentation(snapshot)
	var phase := int(result.get("phase", PaintballMatchRules.Phase.IDLE))
	if phase == PaintballMatchRules.Phase.ROUND_OVER:
		var round_result_variant: Variant = result.get("round_result", {})
		if round_result_variant is Dictionary and not (round_result_variant as Dictionary).is_empty():
			_begin_winner_showcase(round_result_variant as Dictionary, snapshot)
	elif phase == PaintballMatchRules.Phase.MATCH_OVER:
		var match_result_variant: Variant = result.get("match_result", {})
		if match_result_variant is Dictionary and not (match_result_variant as Dictionary).is_empty():
			if _winner_showcase_active:
				_winner_showcase_result = (match_result_variant as Dictionary).duplicate(true)
			else:
				hud.show_match_results(match_result_variant as Dictionary, multiplayer.is_server())


func _on_local_phase_changed(phase: int, round_number: int) -> void:
	match phase:
		PaintballMatchRules.Phase.COUNTDOWN:
			_cancel_winner_showcase()
			_winner_showcase_round_number = -1
			_last_countdown_second = -1
			hud.add_event("Round %d starts soon - find a colorful lane!" % round_number)
			hud.show_match_notice("ROUND %d" % round_number, "Get ready — the match starts soon.", NetworkHUD.NOTICE_INFO)
		PaintballMatchRules.Phase.PLAYING:
			_cancel_winner_showcase()
			_winner_showcase_round_number = -1
			_last_countdown_second = 0
			hud.add_event("Round %d started - tag safely and have fun!" % round_number)
			hud.show_match_live(
				"ONE LIFE  •  LAST TEAM ACTIVE WINS"
				if _is_last_team_standing_mode()
				else "PLAY THE OBJECTIVE"
			)
		PaintballMatchRules.Phase.ROUND_OVER:
			hud.add_event("Round Over")
		PaintballMatchRules.Phase.MATCH_OVER:
			hud.add_event("Match Over")


func _update_countdown_presentation(snapshot: Dictionary) -> void:
	if int(snapshot.get("phase", PaintballMatchRules.Phase.IDLE)) != PaintballMatchRules.Phase.COUNTDOWN:
		return
	var remaining := clampi(int(ceil(float(snapshot.get("phase_seconds_remaining", 0.0)))), 0, 3)
	if remaining <= 0 or remaining == _last_countdown_second:
		return
	_last_countdown_second = remaining
	hud.show_match_countdown(remaining)


func _begin_winner_showcase(results: Dictionary, snapshot: Dictionary) -> void:
	var round_number := int(snapshot.get("round_number", 1))
	if _winner_showcase_round_number == round_number:
		return
	_winner_showcase_round_number = round_number
	_winner_showcase_active = true
	_winner_showcase_remaining = WINNER_SHOWCASE_SECONDS
	_winner_showcase_elapsed = 0.0
	_winner_showcase_result = results.duplicate(true)
	_winner_showcase_target_peer_id = _winner_target_peer_id(results, snapshot)
	if _spectator_active:
		_stop_spectating()
	var target := player_nodes.get(_winner_showcase_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(target):
		if is_instance_valid(local_player):
			local_player.camera.current = false
		if is_instance_valid(_spectator_camera):
			_spectator_camera.fov = 66.0
			_spectator_camera.current = true
		target.avatar.set_cinematic_focus(true)
		if target == local_player:
			target.marker.visible = false
		_snap_winner_camera_to_target(target)
	hud.show_winner_showcase(_winner_showcase_result, WINNER_SHOWCASE_SECONDS)


func _winner_target_peer_id(results: Dictionary, snapshot: Dictionary) -> int:
	var winners_variant: Variant = results.get("winner_ids", [])
	var winners: Array = winners_variant as Array if winners_variant is Array else []
	var states_variant: Variant = snapshot.get("players", {})
	var states: Dictionary = states_variant if states_variant is Dictionary else {}
	if winners.size() == 1 and (winners[0] is int or winners[0] is float):
		var direct_peer_id := int(winners[0])
		if player_nodes.has(direct_peer_id):
			return direct_peer_id
	var winning_team := str(winners[0]) if winners.size() == 1 else ""
	var best_peer_id := 0
	var best_score := -1
	var peer_ids: Array = states.keys()
	peer_ids.sort()
	for peer_id_variant in peer_ids:
		var peer_id := int(peer_id_variant)
		if not player_nodes.has(peer_id):
			continue
		var state := states[peer_id_variant] as Dictionary
		if not winning_team.is_empty() and str(state.get("team_name", "")) != winning_team:
			continue
		var score := int(state.get("round_score", 0))
		if score > best_score:
			best_score = score
			best_peer_id = peer_id
	return best_peer_id


func _snap_winner_camera_to_target(target: NetworkPaintballPlayer) -> void:
	if not is_instance_valid(_spectator_camera) or not is_instance_valid(target):
		return
	var focus := target.global_position + Vector3.UP * maxf(1.05, target.get_current_eye_height() * 0.76)
	var forward := -target.global_basis.z.normalized()
	_spectator_camera.global_position = focus + forward * 3.8 + Vector3.UP * 0.45
	_spectator_camera.look_at(focus, Vector3.UP)


func _update_winner_showcase(delta: float) -> void:
	_winner_showcase_remaining = maxf(0.0, _winner_showcase_remaining - delta)
	_winner_showcase_elapsed += delta
	var target := player_nodes.get(_winner_showcase_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(target) and is_instance_valid(_spectator_camera):
		var focus := target.global_position + Vector3.UP * maxf(1.05, target.get_current_eye_height() * 0.76)
		var forward := -target.global_basis.z.normalized()
		var right := target.global_basis.x.normalized()
		var orbit := sin(_winner_showcase_elapsed * 0.42) * 0.65
		var desired_position := focus + forward * 3.8 + right * orbit + Vector3.UP * 0.45
		var query := PhysicsRayQueryParameters3D.create(focus, desired_position)
		query.collision_mask = 1
		query.exclude = [target.get_rid()]
		var collision := get_world_3d().direct_space_state.intersect_ray(query)
		if not collision.is_empty():
			desired_position = collision.get("position", desired_position) as Vector3
			desired_position += (collision.get("normal", Vector3.UP) as Vector3) * 0.22
		_spectator_camera.global_position = _spectator_camera.global_position.lerp(
			desired_position,
			clampf(delta * 3.8, 0.0, 1.0)
		)
		_spectator_camera.fov = lerpf(_spectator_camera.fov, 48.0, clampf(delta * 0.9, 0.0, 1.0))
		_spectator_camera.look_at(focus, Vector3.UP)
	if _winner_showcase_remaining <= 0.0:
		_finish_winner_showcase()


func _finish_winner_showcase() -> void:
	if not _winner_showcase_active:
		return
	_restore_winner_camera_target()
	_winner_showcase_active = false
	_winner_showcase_remaining = 0.0
	hud.hide_winner_showcase()
	hud.show_match_results(_winner_showcase_result, multiplayer.is_server())


func _cancel_winner_showcase() -> void:
	if _winner_showcase_active:
		_restore_winner_camera_target()
	_winner_showcase_active = false
	_winner_showcase_remaining = 0.0
	_winner_showcase_elapsed = 0.0
	_winner_showcase_target_peer_id = 0
	_winner_showcase_result.clear()
	if is_instance_valid(hud):
		hud.hide_winner_showcase()


func _restore_winner_camera_target() -> void:
	var target := player_nodes.get(_winner_showcase_target_peer_id) as NetworkPaintballPlayer
	if is_instance_valid(target):
		target.avatar.set_cinematic_focus(false)
		if target == local_player:
			target.marker.visible = true
	if is_instance_valid(_spectator_camera):
		_spectator_camera.current = false
		_spectator_camera.fov = 72.0
	if is_instance_valid(local_player):
		local_player.camera.current = true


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


func get_bot_objective_target(bot_player: NetworkPaintballPlayer) -> Dictionary:
	if bot_player == null or match_rules == null:
		return {}
	var snapshot := match_rules.get_snapshot()
	var settings := snapshot.get("settings", {}) as Dictionary
	if int(settings.get("mode", PaintballMatchRules.GameMode.TEAM_PAINTBALL)) != PaintballMatchRules.GameMode.COLOR_CONTROL:
		return _best_available_pickup_for_bot(bot_player)
	var team := PaintballMatchRules.Team.RED if bot_player.team_name == PaintballMatchRules.TEAM_RED_NAME else PaintballMatchRules.Team.BLUE
	var best: Dictionary = {}
	var best_score := INF
	var objectives_variant: Variant = snapshot.get("objectives", [])
	if not objectives_variant is Array:
		return {}
	for zone_variant in objectives_variant as Array:
		if not zone_variant is Dictionary:
			continue
		var zone := zone_variant as Dictionary
		var position_variant: Variant = zone.get("position", Vector3.ZERO)
		if not position_variant is Vector3:
			continue
		var priority := 0.0 if bool(zone.get("contested", false)) else (1.0 if int(zone.get("owner_team", 0)) != team else 2.0)
		var distance := bot_player.global_position.distance_squared_to(position_variant as Vector3)
		var spread_bias := float(posmod(hash(str(zone.get("id", ""))) + bot_player.peer_id * 17, 13)) * 0.35
		var score := priority * 10000.0 + distance + spread_bias
		if score < best_score:
			best_score = score
			best = {"valid": true, "position": position_variant as Vector3, "zone_id": str(zone.get("id", ""))}
	return best


func _best_available_pickup_for_bot(bot_player: NetworkPaintballPlayer) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := 35.0 * 35.0
	for pickup_index in mini(_pickup_states.size(), _pickup_nodes.size()):
		var state := _pickup_states[pickup_index]
		var pickup := _pickup_nodes[pickup_index]
		if not bool(state.get("available", false)) \
				or not _player_can_collect_pickup(bot_player, pickup.pickup_type):
			continue
		var distance := bot_player.global_position.distance_squared_to(pickup.global_position)
		var stable_bias := float(posmod(bot_player.peer_id * 19 + pickup_index * 7, 11)) * 0.3
		if distance + stable_bias >= best_distance:
			continue
		best_distance = distance + stable_bias
		best = {
			"valid": true,
			"position": pickup.global_position,
			"pickup_id": pickup.pickup_id,
		}
	return best


func _server_player_positions() -> Dictionary:
	var positions: Dictionary = {}
	for raw_peer_id in player_nodes.keys():
		var player := player_nodes[raw_peer_id] as NetworkPaintballPlayer
		if is_instance_valid(player):
			positions[int(raw_peer_id)] = player.global_position
	return positions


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
