extends Node
## ENet listen-server lifecycle and lobby authority. This autoload is present at
## the same node path on every peer, making its RPC endpoints deterministic.

signal connection_status_changed(message: String)
signal connection_error(message: String)
signal lobby_updated(players: Dictionary, stats: Dictionary, server: Dictionary)
signal player_left(peer_id: int)
signal match_started
signal match_ready
signal returned_to_lobby
signal session_ended(message: String)
signal lan_servers_updated(servers: Array)
signal lan_search_error(message: String)

enum SessionState {
	OFFLINE,
	CONNECTING,
	LOBBY,
	IN_MATCH,
}

const GAME_PORT := 27840
const MAX_SUPPORTED_PLAYERS := 12
const NETWORK_PROTOCOL := 6
const BUILD_VERSION := "0.7.4"
const RECONNECT_GRACE_MSEC := 30_000
const ENET_CHANNELS := 3
const MENU_SCENE := "res://scenes/menus/network_menu.tscn"
const NETWORK_PRACTICE_SCENE := "res://scenes/networking/multiplayer_practice.tscn"
const OFFLINE_PRACTICE_SCENE := "res://scenes/main.tscn"
const DEFAULT_APPEARANCE_COLOR := PaintballLobbyRoster.DEFAULT_APPEARANCE_COLOR

var state: SessionState = SessionState.OFFLINE
var players: Dictionary = {}
var network_stats: Dictionary = {}
var server_info: Dictionary = {}
var last_error: String = ""
var automatic_scene_changes: bool = true
var match_ready_released: bool = false

var _enet_peer: ENetMultiplayerPeer = null
var _lan_discovery: LanDiscovery
var _pending_profile: Dictionary = {}
var _pending_address: String = ""
var _max_total_players: int = MAX_SUPPORTED_PLAYERS
var _pending_peer_registrations: Dictionary = {}
var _pending_rejected_peers: Dictionary = {}
var _reconnect_reservations: Dictionary = {}
var _match_load_barrier := PaintballMatchLoadBarrier.new()
var _transport_generation: int = 0
var _connection_timer: Timer
var _match_load_timer: Timer


func _ready() -> void:
	var scene_multiplayer := multiplayer as SceneMultiplayer
	if scene_multiplayer != null:
		scene_multiplayer.allow_object_decoding = false
		scene_multiplayer.server_relay = false
	_lan_discovery = LanDiscovery.new()
	_lan_discovery.name = "LanDiscovery"
	add_child(_lan_discovery)
	_lan_discovery.servers_updated.connect(lan_servers_updated.emit)
	_lan_discovery.search_error.connect(lan_search_error.emit)
	_connection_timer = Timer.new()
	_connection_timer.name = "ConnectionTimer"
	_connection_timer.one_shot = true
	_connection_timer.wait_time = 7.0
	_connection_timer.timeout.connect(_on_connection_timeout)
	add_child(_connection_timer)
	_match_load_timer = Timer.new()
	_match_load_timer.name = "MatchLoadTimer"
	_match_load_timer.one_shot = true
	_match_load_timer.wait_time = 12.0
	_match_load_timer.timeout.connect(_on_match_load_timeout)
	add_child(_match_load_timer)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(
		player_name: String,
		requested_server_name: String,
		maximum_players: int = 12,
		local_only: bool = false,
		persist_preferences: bool = true
	) -> Error:
	_shutdown_transport()
	last_error = ""
	_max_total_players = clampi(maximum_players, 2, MAX_SUPPORTED_PLAYERS)
	var new_peer := ENetMultiplayerPeer.new()
	new_peer.set_bind_ip("127.0.0.1" if local_only else "0.0.0.0")
	# One extra transport slot lets the application return a friendly full-lobby
	# reason instead of failing silently at the ENet handshake.
	var create_error := new_peer.create_server(GAME_PORT, MAX_SUPPORTED_PLAYERS, ENET_CHANNELS)
	if create_error != OK:
		last_error = "Could not host on port %d: %s" % [GAME_PORT, error_string(create_error)]
		connection_error.emit(last_error)
		return create_error
	_enet_peer = new_peer
	multiplayer.multiplayer_peer = _enet_peer
	state = SessionState.LOBBY
	var clean_name := PaintballLobbyRoster.clean_player_name(player_name)
	var clean_server_name := requested_server_name.strip_edges().left(32)
	if clean_server_name.is_empty():
		clean_server_name = "%s's Paintball Game" % clean_name
	var host_preferences := _local_profile_preferences("29b6f6")
	host_preferences["ready"] = true
	players = {1: PaintballLobbyRoster.make_profile(clean_name, host_preferences, NETWORK_PROTOCOL)}
	network_stats = {
		1: _empty_stats(),
	}
	var initial_settings := _preferred_match_settings()
	server_info = {
		"server_name": clean_server_name,
		"host_name": clean_name,
		"port": GAME_PORT,
		"max_players": _max_total_players,
		"mode": PaintballMatchConfig.mode_display_name(initial_settings["mode"]),
		"map": PaintballMatchConfig.map_display_name(initial_settings.get("map", PaintballMatchConfig.DEFAULT_MAP)),
		"match_settings": initial_settings,
		"protocol": NETWORK_PROTOCOL,
		"build_version": BUILD_VERSION,
		"in_match": false,
		"local_ip": get_primary_local_ipv4(),
		"session_id": "%s-%d" % [get_primary_local_ipv4(), Time.get_ticks_msec()],
		"local_practice": local_only,
	}
	_sync_bot_roster()
	_ensure_balanced_teams()
	if persist_preferences:
		_save_host_preferences(clean_name, clean_server_name, _max_total_players)
	if local_only:
		connection_status_changed.emit("Starting private practice...")
	else:
		var discovery_error := _lan_discovery.start_broadcast(_build_discovery_payload())
		if discovery_error == OK:
			connection_status_changed.emit("Hosting on %s:%d" % [server_info["local_ip"], GAME_PORT])
		else:
			connection_status_changed.emit(
				"Hosting on %s:%d. Automatic LAN search is unavailable, so join using this IP."
				% [server_info["local_ip"], GAME_PORT]
			)
	_emit_lobby()
	return OK


func join_game(address: String, player_name: String) -> Error:
	_shutdown_transport()
	last_error = ""
	var clean_address := address.strip_edges()
	if clean_address.is_empty():
		clean_address = "127.0.0.1"
	_pending_profile = {
		"name": PaintballLobbyRoster.clean_player_name(player_name),
		"protocol": NETWORK_PROTOCOL,
		"build_version": BUILD_VERSION,
	}
	_pending_profile.merge(_local_profile_preferences(DEFAULT_APPEARANCE_COLOR), true)
	_pending_address = clean_address
	var new_peer := ENetMultiplayerPeer.new()
	var create_error := new_peer.create_client(clean_address, GAME_PORT, ENET_CHANNELS)
	if create_error != OK:
		last_error = "Could not start the connection: %s" % error_string(create_error)
		connection_error.emit(last_error)
		return create_error
	_enet_peer = new_peer
	multiplayer.multiplayer_peer = _enet_peer
	state = SessionState.CONNECTING
	_connection_timer.start()
	_save_player_name(str(_pending_profile["name"]))
	connection_status_changed.emit("Connecting to %s:%d..." % [clean_address, GAME_PORT])
	return OK


func leave_session(return_to_menu: bool = true, message: String = "") -> void:
	var was_active := state != SessionState.OFFLINE
	_shutdown_transport()
	if not message.is_empty():
		last_error = message
	if was_active:
		session_ended.emit(message)
	if return_to_menu and automatic_scene_changes:
		get_tree().call_deferred(&"change_scene_to_file", MENU_SCENE)


func open_offline_practice() -> void:
	_shutdown_transport()
	if automatic_scene_changes:
		get_tree().call_deferred(&"change_scene_to_file", OFFLINE_PRACTICE_SCENE)


func start_bot_practice(
		player_name: String,
		requested_bot_count: int = 3,
		difficulty: String = PaintballMatchConfig.BOT_DIFFICULTY_EASY,
		requested_map: Variant = PaintballMatchConfig.MAP_PRACTICE_ARENA
	) -> Error:
	var bot_count := clampi(requested_bot_count, 1, MAX_SUPPORTED_PLAYERS - 1)
	var map_id := PaintballMatchConfig.normalize_map_id(requested_map)
	var host_error := host_game(
		player_name,
		"Private Bot Practice",
		bot_count + 1,
		true,
		false
	)
	if host_error != OK:
		return host_error
	var settings_ok := update_match_settings({
		"mode": PaintballMatchConfig.MODE_FFA,
		"map": map_id,
		"bot_count": bot_count,
		"bot_difficulty": difficulty,
		"time_limit_seconds": 360,
		"score_limit": 15,
		"respawn_delay": 4.0,
		"infinite_paintballs": true,
		"friendly_fire": false,
		"round_count": 1,
		"spawn_invulnerability": true,
		"spawn_invulnerability_seconds": 2.5,
		"countdown_seconds": 3.0,
		"family_heights": true,
	}, false)
	if not settings_ok or not start_match():
		_shutdown_transport()
		return ERR_CANT_CREATE
	return OK


func start_map_walkthrough(player_name: String, requested_map: Variant) -> Error:
	## Launches the real authoritative arena locally with one human, no bots,
	## no LAN advertisement, and no ticking match clock. This keeps a map tour
	## representative of the actual game without turning it into a second map
	## loading or movement implementation.
	var map_id := PaintballMatchConfig.normalize_map_id(requested_map)
	var map_name := PaintballMatchConfig.map_display_name(map_id)
	var host_error := host_game(
		player_name,
		"%s Walkthrough" % map_name,
		2,
		true,
		false
	)
	if host_error != OK:
		return host_error
	server_info["map_walkthrough"] = true
	var settings_ok := update_match_settings({
		"mode": PaintballMatchConfig.MODE_FFA,
		"map": map_id,
		"bot_count": 0,
		"time_limit_seconds": 1800,
		"score_limit": 100,
		"respawn_delay": 1.0,
		"infinite_paintballs": true,
		"friendly_fire": false,
		"round_count": 1,
		"spawn_invulnerability": false,
		"countdown_seconds": 0.0,
		"family_heights": true,
	}, false)
	if not settings_ok or not start_match():
		_shutdown_transport()
		return ERR_CANT_CREATE
	connection_status_changed.emit("Opening %s for a private walkthrough..." % map_name)
	return OK


func start_match() -> bool:
	if not multiplayer.is_server() or state != SessionState.LOBBY:
		return false
	if not PaintballLobbyRoster.all_humans_ready(players):
		connection_status_changed.emit("Everyone must choose Ready before the match can start.")
		return false
	var match_epoch := int(Time.get_ticks_msec() & 0x7fffffff)
	_match_load_barrier.reset(match_epoch)
	_reset_network_stats()
	_ensure_balanced_teams()
	match_ready_released = false
	server_info["in_match"] = true
	server_info["match_epoch"] = match_epoch
	_broadcast_lobby()
	for peer_id in get_admitted_remote_peer_ids():
		_begin_match.rpc_id(peer_id, match_epoch)
	_begin_match(match_epoch)
	_match_load_timer.start()
	return true


func update_match_settings(changes: Dictionary, persist_preferences: bool = true) -> bool:
	## Host-only lobby mutation. Clients receive the sanitized dictionary through
	## the normal reliable lobby snapshot and never decide match rules locally.
	if not multiplayer.is_server() or state != SessionState.LOBBY:
		return false
	var current := server_info.get("match_settings", PaintballMatchConfig.default_lobby_settings()) as Dictionary
	var merged := current.duplicate(true)
	merged.merge(changes, true)
	var sanitized := PaintballMatchConfig.sanitize_lobby_settings(merged)
	var settings_changed := sanitized != current
	server_info["match_settings"] = sanitized
	server_info["mode"] = PaintballMatchConfig.mode_display_name(sanitized["mode"])
	server_info["map"] = PaintballMatchConfig.map_display_name(sanitized["map"])
	_sync_bot_roster()
	_ensure_balanced_teams()
	if settings_changed:
		PaintballLobbyRoster.reset_remote_readiness(players)
	if persist_preferences:
		var save_data := get_node_or_null("/root/SaveDataManager")
		if save_data != null and save_data.has_method(&"set_host_match_settings"):
			save_data.call(&"set_host_match_settings", sanitized)
	_broadcast_lobby()
	return true


func request_team_change(peer_id: int, requested_team: String) -> bool:
	## Only the listen-server host can move players. If the requested move would
	## create a two-player imbalance, another player is swapped automatically.
	if not multiplayer.is_server() or state != SessionState.LOBBY or not players.has(peer_id):
		return false
	var settings := server_info.get("match_settings", PaintballMatchConfig.default_lobby_settings()) as Dictionary
	if not PaintballLobbyRoster.request_team_change(players, peer_id, requested_team, str(settings.get("mode", "team"))):
		return false
	PaintballLobbyRoster.reset_remote_readiness(players)
	_broadcast_lobby()
	return true


func set_local_ready(ready: bool) -> bool:
	if state != SessionState.LOBBY:
		return false
	var local_peer_id := get_local_peer_id()
	if multiplayer.is_server():
		if not PaintballLobbyRoster.set_ready(players, local_peer_id, ready):
			return false
		_broadcast_lobby()
		return true
	_request_ready.rpc_id(1, ready)
	return true


func shuffle_teams() -> bool:
	if not multiplayer.is_server() or state != SessionState.LOBBY:
		return false
	var settings := server_info.get("match_settings", PaintballMatchConfig.default_lobby_settings()) as Dictionary
	if not PaintballLobbyRoster.shuffle_balanced_teams(
		players,
		str(settings.get("mode", PaintballMatchConfig.MODE_TEAM)),
		int(Time.get_ticks_usec())
	):
		return false
	PaintballLobbyRoster.reset_remote_readiness(players)
	_broadcast_lobby()
	return true


func server_replace_stats(replacement: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sanitized: Dictionary = {}
	for raw_peer_id in players.keys():
		var peer_id := int(raw_peer_id)
		var incoming := replacement.get(peer_id, replacement.get(str(peer_id), {})) as Dictionary
		var record := _empty_stats()
		for key in record.keys():
			record[key] = maxi(0, int(incoming.get(key, record[key])))
		sanitized[peer_id] = record
	network_stats = sanitized
	_broadcast_stats()
	_emit_lobby()


func return_to_lobby() -> bool:
	if not multiplayer.is_server() or state != SessionState.IN_MATCH:
		return false
	server_info["in_match"] = false
	server_info.erase("match_epoch")
	_match_load_barrier.reset()
	match_ready_released = false
	PaintballLobbyRoster.reset_remote_readiness(players)
	if is_instance_valid(_match_load_timer):
		_match_load_timer.stop()
	for peer_id in get_admitted_remote_peer_ids():
		_receive_return_to_lobby.rpc_id(peer_id, players, network_stats, server_info)
	_receive_return_to_lobby(players, network_stats, server_info)
	_lan_discovery.update_broadcast(_build_discovery_payload())
	return true


func _process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	_prune_reconnect_reservations()
	if _pending_peer_registrations.is_empty():
		return
	var now := Time.get_ticks_msec()
	var expired: Array[int] = []
	for raw_peer_id in _pending_peer_registrations.keys():
		var peer_id := int(raw_peer_id)
		if now - int(_pending_peer_registrations[peer_id]) >= 4000:
			expired.append(peer_id)
	for peer_id in expired:
		_pending_peer_registrations.erase(peer_id)
		if _enet_peer != null:
			_enet_peer.disconnect_peer(peer_id)


func report_match_loaded() -> void:
	if state != SessionState.IN_MATCH or _match_load_barrier.epoch <= 0:
		return
	if multiplayer.is_server():
		_record_loaded_match_peer(1, _match_load_barrier.epoch)
	else:
		_report_match_loaded.rpc_id(1, _match_load_barrier.epoch)


func start_lan_search(preferred_address: String = "") -> Error:
	var preferred_hosts := PackedStringArray()
	var address := preferred_address.strip_edges()
	if address.to_lower() == "localhost":
		address = "127.0.0.1"
	if not address.is_empty() and not address.contains(":") and address.is_valid_ip_address():
		preferred_hosts.append(address)
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data != null:
		var remembered_address := str(save_data.get("last_server_ip")).strip_edges()
		if remembered_address.to_lower() == "localhost":
			remembered_address = "127.0.0.1"
		if not remembered_address.is_empty() \
				and not remembered_address.contains(":") \
				and remembered_address.is_valid_ip_address() \
				and not preferred_hosts.has(remembered_address):
			preferred_hosts.append(remembered_address)
	return _lan_discovery.start_search(preferred_hosts)


func stop_lan_search() -> void:
	_lan_discovery.stop_search()


func is_host() -> bool:
	return state != SessionState.OFFLINE and multiplayer.is_server()


func get_network_protocol() -> int:
	return NETWORK_PROTOCOL


func get_build_version() -> String:
	return BUILD_VERSION


func get_local_peer_id() -> int:
	if state == SessionState.OFFLINE:
		return 1
	return multiplayer.get_unique_id()


func get_admitted_remote_peer_ids() -> Array[int]:
	var result: Array[int] = []
	if not multiplayer.is_server():
		return result
	var connected_peers := multiplayer.get_peers()
	for raw_peer_id in players.keys():
		var peer_id := int(raw_peer_id)
		if peer_id != 1 and connected_peers.has(peer_id):
			result.append(peer_id)
	return result


func get_primary_local_ipv4() -> String:
	var addresses := get_local_ipv4_addresses()
	if addresses.is_empty():
		return "127.0.0.1"
	return addresses[0]


func get_local_ipv4_addresses() -> Array[String]:
	var preferred: Array[String] = []
	var other: Array[String] = []
	for raw_address in IP.get_local_addresses():
		var address := str(raw_address)
		if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254.") or address == "0.0.0.0":
			continue
		if address.begins_with("192.168.") or address.begins_with("10.") or _is_private_172(address):
			preferred.append(address)
		else:
			other.append(address)
	preferred.append_array(other)
	return preferred


func server_record_tag(shooter_peer_id: int, tagged_peer_id: int) -> void:
	if not multiplayer.is_server() or shooter_peer_id == tagged_peer_id:
		return
	if not network_stats.has(shooter_peer_id) or not network_stats.has(tagged_peer_id):
		return
	var shooter_stats := network_stats[shooter_peer_id] as Dictionary
	shooter_stats["tags"] = int(shooter_stats.get("tags", 0)) + 1
	network_stats[shooter_peer_id] = shooter_stats
	var tagged_stats := network_stats[tagged_peer_id] as Dictionary
	tagged_stats["times_tagged"] = int(tagged_stats.get("times_tagged", 0)) + 1
	network_stats[tagged_peer_id] = tagged_stats
	_broadcast_stats()
	_emit_lobby()


@rpc("any_peer", "call_remote", "reliable", 0)
func _request_register(profile: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	_pending_peer_registrations.erase(sender_id)
	if int(profile.get("protocol", -1)) != NETWORK_PROTOCOL:
		_reject_peer(
			sender_id,
			"Different game builds cannot play together. Host: %s; this PC: %s."
			% [BUILD_VERSION, str(profile.get("build_version", "unknown"))]
		)
		return
	if state != SessionState.LOBBY or bool(server_info.get("in_match", false)):
		_reject_peer(sender_id, "This game has already started. Please wait for the next lobby.")
		return
	if players.size() >= _max_total_players:
		_remove_one_bot()
	if players.size() >= _max_total_players:
		_reject_peer(sender_id, "This game is full (%d players)." % _max_total_players)
		return
	if players.has(sender_id):
		_receive_registration.rpc_id(sender_id, players, network_stats, server_info)
		return
	var profile_id := PaintballLobbyRoster.sanitize_profile_id(str(profile.get("profile_id", "")))
	var reservation := _take_reconnect_reservation(profile_id)
	var requested_name := PaintballLobbyRoster.clean_player_name(str(
		reservation.get("name", profile.get("name", "Player"))
	))
	var unique_name := PaintballLobbyRoster.make_unique_name(players, requested_name)
	var palette := ["29b6f6", "ff667a", "7ed957", "ffb347", "9b72ff", "f4d35e"]
	var profile_data := profile.duplicate(true)
	profile_data["color"] = PaintballLobbyRoster.sanitize_color(str(profile.get("color", palette[players.size() % palette.size()])))
	profile_data["ready"] = false
	profile_data["is_bot"] = false
	profile_data["profile_id"] = profile_id
	players[sender_id] = PaintballLobbyRoster.make_profile(unique_name, profile_data, NETWORK_PROTOCOL)
	if not reservation.is_empty():
		var restored := players[sender_id] as Dictionary
		restored["team"] = PaintballLobbyRoster.sanitize_team(str(reservation.get("team", "")))
		restored["preferred_team"] = PaintballLobbyRoster.sanitize_preferred_team(str(
			reservation.get("preferred_team", PaintballLobbyRoster.TEAM_AUTO)
		))
		players[sender_id] = restored
		network_stats[sender_id] = (reservation.get("stats", _empty_stats()) as Dictionary).duplicate(true)
	else:
		network_stats[sender_id] = _empty_stats()
	_sync_bot_roster()
	_ensure_balanced_teams()
	_receive_registration.rpc_id(sender_id, players, network_stats, server_info)
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable", 0)
func _request_ready(ready: bool) -> void:
	if not multiplayer.is_server() or state != SessionState.LOBBY:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if PaintballLobbyRoster.set_ready(players, sender_id, ready):
		_broadcast_lobby()


@rpc("authority", "call_remote", "reliable", 0)
func _receive_registration(new_players: Dictionary, new_stats: Dictionary, new_server_info: Dictionary) -> void:
	players = new_players.duplicate(true)
	network_stats = new_stats.duplicate(true)
	server_info = new_server_info.duplicate(true)
	state = SessionState.LOBBY
	_save_successful_join()
	stop_lan_search()
	connection_status_changed.emit("Joined %s" % str(server_info.get("server_name", "LAN Game")))
	_emit_lobby()


@rpc("authority", "call_remote", "reliable", 0)
func _sync_lobby(new_players: Dictionary, new_stats: Dictionary, new_server_info: Dictionary) -> void:
	players = new_players.duplicate(true)
	network_stats = new_stats.duplicate(true)
	server_info = new_server_info.duplicate(true)
	_emit_lobby()


@rpc("authority", "call_remote", "reliable", 0)
func _sync_stats(new_stats: Dictionary) -> void:
	network_stats = new_stats.duplicate(true)
	_emit_lobby()


@rpc("authority", "call_local", "reliable", 0)
func _receive_return_to_lobby(new_players: Dictionary, new_stats: Dictionary, new_server_info: Dictionary) -> void:
	players = new_players.duplicate(true)
	network_stats = new_stats.duplicate(true)
	server_info = new_server_info.duplicate(true)
	state = SessionState.LOBBY
	_match_load_barrier.reset()
	match_ready_released = false
	returned_to_lobby.emit()
	_emit_lobby()
	if automatic_scene_changes:
		_change_to_menu_after_return_grace(_transport_generation)


func _change_to_menu_after_return_grace(generation: int) -> void:
	# Keep match RPC paths alive briefly after the cross-scene transition so an
	# already-in-flight unordered input packet cannot target a freed node.
	await get_tree().create_timer(0.25).timeout
	if generation == _transport_generation and state == SessionState.LOBBY and automatic_scene_changes:
		get_tree().change_scene_to_file(MENU_SCENE)


@rpc("authority", "call_remote", "reliable", 0)
func _join_rejected(reason: String) -> void:
	last_error = reason
	connection_error.emit(reason)
	var return_to_menu := state == SessionState.IN_MATCH
	leave_session(return_to_menu, reason)


@rpc("authority", "call_local", "reliable", 0)
func _begin_match(epoch: int) -> void:
	if epoch <= 0:
		return
	state = SessionState.IN_MATCH
	_match_load_barrier.reset(epoch)
	match_ready_released = false
	if multiplayer.is_server():
		# Keep advertising the in-progress state so a late child sees a clear
		# "Round in progress" entry instead of wondering where the game went.
		_lan_discovery.stop_search()
		_lan_discovery.update_broadcast(_build_discovery_payload())
	else:
		_lan_discovery.stop_all()
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data != null:
		save_data.call(&"record_lan_session")
	match_started.emit()
	if automatic_scene_changes:
		get_tree().call_deferred(&"change_scene_to_file", NETWORK_PRACTICE_SCENE)


@rpc("any_peer", "call_remote", "reliable", 0)
func _report_match_loaded(epoch: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	_record_loaded_match_peer(sender_id, epoch)


@rpc("authority", "call_local", "reliable", 0)
func _release_match_ready(epoch: int) -> void:
	if state != SessionState.IN_MATCH or epoch != _match_load_barrier.epoch or match_ready_released:
		return
	match_ready_released = true
	if is_instance_valid(_match_load_timer):
		_match_load_timer.stop()
	match_ready.emit()


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		_pending_rejected_peers.erase(peer_id)
		_pending_peer_registrations[peer_id] = Time.get_ticks_msec()
		connection_status_changed.emit("Player %d connected; waiting for profile." % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_pending_peer_registrations.erase(peer_id)
	_pending_rejected_peers.erase(peer_id)
	_match_load_barrier.remove(peer_id)
	if players.has(peer_id):
		if state == SessionState.LOBBY:
			_store_reconnect_reservation(peer_id)
		players.erase(peer_id)
		network_stats.erase(peer_id)
		if state == SessionState.LOBBY:
			_sync_bot_roster()
			_ensure_balanced_teams()
		player_left.emit(peer_id)
		_broadcast_lobby()
		_try_release_match_ready()


func _on_connected_to_server() -> void:
	if state != SessionState.CONNECTING:
		return
	connection_status_changed.emit("Connected. Joining the lobby...")
	_request_register.rpc_id(1, _pending_profile)


func _on_connection_failed() -> void:
	if state == SessionState.OFFLINE:
		return
	var message := "Could not reach the host. Check the IP address, Private-network firewall access, and Wi-Fi/Ethernet connection."
	last_error = message
	_shutdown_transport()
	connection_error.emit(message)
	session_ended.emit(message)


func _on_server_disconnected() -> void:
	if state == SessionState.OFFLINE:
		return
	var message := "The host closed the game or the connection was lost."
	last_error = message
	_shutdown_transport()
	session_ended.emit(message)
	if automatic_scene_changes:
		get_tree().call_deferred(&"change_scene_to_file", MENU_SCENE)


func _on_connection_timeout() -> void:
	if state != SessionState.CONNECTING:
		return
	var message := "Connection timed out. Check the host IP and Windows Firewall Private-network permission."
	last_error = message
	_shutdown_transport()
	connection_error.emit(message)
	session_ended.emit(message)


func _broadcast_lobby() -> void:
	if not multiplayer.is_server():
		return
	for peer_id in get_admitted_remote_peer_ids():
		_sync_lobby.rpc_id(peer_id, players, network_stats, server_info)
	_lan_discovery.update_broadcast(_build_discovery_payload())
	_emit_lobby()


func _broadcast_stats() -> void:
	if not multiplayer.is_server():
		return
	for peer_id in get_admitted_remote_peer_ids():
		_sync_stats.rpc_id(peer_id, network_stats)


func _emit_lobby() -> void:
	lobby_updated.emit(players.duplicate(true), network_stats.duplicate(true), server_info.duplicate(true))


func _reject_peer(peer_id: int, reason: String) -> void:
	_pending_rejected_peers[peer_id] = true
	_join_rejected.rpc_id(peer_id, reason)
	_disconnect_rejected_peer(peer_id, _transport_generation)


func _disconnect_rejected_peer(peer_id: int, generation: int) -> void:
	await get_tree().create_timer(0.25).timeout
	if generation == _transport_generation and multiplayer.is_server() and _enet_peer != null \
			and _pending_rejected_peers.has(peer_id):
		_pending_rejected_peers.erase(peer_id)
		_enet_peer.disconnect_peer(peer_id)


func _shutdown_transport() -> void:
	_transport_generation += 1
	if is_instance_valid(_connection_timer):
		_connection_timer.stop()
	if is_instance_valid(_match_load_timer):
		_match_load_timer.stop()
	if is_instance_valid(_lan_discovery):
		_lan_discovery.stop_all()
	if _enet_peer != null:
		_enet_peer.close()
	_enet_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = SessionState.OFFLINE
	players.clear()
	network_stats.clear()
	server_info.clear()
	_pending_profile.clear()
	_pending_address = ""
	_pending_peer_registrations.clear()
	_pending_rejected_peers.clear()
	_reconnect_reservations.clear()
	_match_load_barrier.reset()
	match_ready_released = false


func _record_loaded_match_peer(peer_id: int, epoch: int) -> void:
	if not multiplayer.is_server() or state != SessionState.IN_MATCH:
		return
	if not _match_load_barrier.record(peer_id, epoch, players):
		return
	_try_release_match_ready()


func _try_release_match_ready() -> void:
	if not multiplayer.is_server() or state != SessionState.IN_MATCH or match_ready_released:
		return
	if not _match_load_barrier.all_loaded(players):
		return
	for peer_id in get_admitted_remote_peer_ids():
		_release_match_ready.rpc_id(peer_id, _match_load_barrier.epoch)
	_release_match_ready(_match_load_barrier.epoch)


func _on_match_load_timeout() -> void:
	if not multiplayer.is_server() or state != SessionState.IN_MATCH or match_ready_released:
		return
	var timed_out_peers := _match_load_barrier.timed_out_remote_peers(players)
	for peer_id in timed_out_peers:
		players.erase(peer_id)
		network_stats.erase(peer_id)
		player_left.emit(peer_id)
		_reject_peer(peer_id, "This PC took too long to load the arena. Return to the lobby and try again.")
	if not timed_out_peers.is_empty():
		_broadcast_lobby()
	_try_release_match_ready()


func _build_discovery_payload() -> Dictionary:
	return {
		"server_name": str(server_info.get("server_name", "LAN Game")),
		"host_name": str(server_info.get("host_name", "Host")),
		"port": GAME_PORT,
		"player_count": players.size(),
		"human_count": PaintballLobbyRoster.human_count(players),
		"bot_count": PaintballLobbyRoster.bot_count(players),
		"max_players": _max_total_players,
		"mode": str(server_info.get("mode", "LAN Practice")),
		"map": str(server_info.get("map", PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE_DISPLAY)),
		"protocol": NETWORK_PROTOCOL,
		"build_version": BUILD_VERSION,
		"in_match": bool(server_info.get("in_match", false)),
		"session_id": str(server_info.get("session_id", "")),
	}


func _empty_stats() -> Dictionary:
	return {
		"tags": 0,
		"times_tagged": 0,
		"score": 0,
		"shots": 0,
		"hits": 0,
		"round_wins": 0,
		"teamwork": 0,
	}


func _reset_network_stats() -> void:
	network_stats.clear()
	for raw_peer_id in players.keys():
		network_stats[int(raw_peer_id)] = _empty_stats()


func _preferred_match_settings() -> Dictionary:
	var defaults := PaintballMatchConfig.default_lobby_settings()
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null or not save_data.has_method(&"get_host_match_settings"):
		return defaults
	var saved := save_data.call(&"get_host_match_settings") as Dictionary
	if saved.is_empty():
		return defaults
	return PaintballMatchConfig.merge_saved_lobby_settings(saved)


func _ensure_balanced_teams() -> void:
	var settings := server_info.get("match_settings", PaintballMatchConfig.default_lobby_settings()) as Dictionary
	PaintballLobbyRoster.ensure_balanced_teams(players, str(settings.get("mode", "team")))


func _local_profile_preferences(fallback_color: String) -> Dictionary:
	var result := {
		"color": fallback_color,
		"preferred_team": "Auto",
		"shirt_style": 0,
		"helmet_style": 0,
		"height_cm": PaintballFamilyProfile.DEFAULT_HEIGHT_CM,
		"portrait_png": PackedByteArray(),
		"profile_id": "",
	}
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null:
		return result
	result["color"] = str(save_data.get("character_color"))
	result["preferred_team"] = str(save_data.get("preferred_team"))
	result["shirt_style"] = int(save_data.get("shirt_style"))
	result["helmet_style"] = int(save_data.get("helmet_style"))
	result["height_cm"] = PaintballFamilyProfile.sanitize_height_cm(save_data.get("player_height_cm"))
	result["profile_id"] = PaintballLobbyRoster.sanitize_profile_id(str(save_data.get("profile_id")))
	if save_data.has_method(&"get_portrait_bytes"):
		result["portrait_png"] = PaintballFamilyProfile.sanitize_portrait_bytes(
			save_data.call(&"get_portrait_bytes")
		)
	return result


func _sync_bot_roster() -> void:
	if not multiplayer.is_server() or state != SessionState.LOBBY:
		return
	var settings := server_info.get("match_settings", PaintballMatchConfig.default_lobby_settings()) as Dictionary
	var requested := clampi(int(settings.get("bot_count", 0)), 0, MAX_SUPPORTED_PLAYERS - 1)
	var difficulty := PaintballMatchConfig.normalize_bot_difficulty(
		settings.get("bot_difficulty", PaintballMatchConfig.BOT_DIFFICULTY_NORMAL)
	)
	var allowed := mini(requested, maxi(0, _max_total_players - PaintballLobbyRoster.human_count(players)))
	var bot_ids: Array[int] = []
	for raw_peer_id in players.keys():
		var peer_id := int(raw_peer_id)
		if PaintballLobbyRoster.is_bot_profile(players[raw_peer_id] as Dictionary):
			bot_ids.append(peer_id)
	bot_ids.sort()
	while bot_ids.size() > allowed:
		var remove_id: int = int(bot_ids.pop_back())
		players.erase(remove_id)
		network_stats.erase(remove_id)
	for index in allowed:
		var bot_id := PaintballLobbyRoster.BOT_PEER_ID_START + index
		if not players.has(bot_id):
			players[bot_id] = PaintballLobbyRoster.make_bot_profile(index, difficulty, NETWORK_PROTOCOL)
			network_stats[bot_id] = _empty_stats()
		else:
			var profile := players[bot_id] as Dictionary
			profile["bot_difficulty"] = difficulty
			profile["ready"] = true
			players[bot_id] = profile


func _remove_one_bot() -> bool:
	var bot_ids: Array[int] = []
	for raw_peer_id in players.keys():
		if PaintballLobbyRoster.is_bot_profile(players[raw_peer_id] as Dictionary):
			bot_ids.append(int(raw_peer_id))
	if bot_ids.is_empty():
		return false
	bot_ids.sort()
	var peer_id: int = int(bot_ids.back())
	players.erase(peer_id)
	network_stats.erase(peer_id)
	return true


func _store_reconnect_reservation(peer_id: int) -> void:
	var profile := players.get(peer_id, {}) as Dictionary
	var profile_id := PaintballLobbyRoster.sanitize_profile_id(str(profile.get("profile_id", "")))
	if profile_id.is_empty() or PaintballLobbyRoster.is_bot_profile(profile):
		return
	var reservation := profile.duplicate(true)
	reservation["stats"] = (network_stats.get(peer_id, _empty_stats()) as Dictionary).duplicate(true)
	reservation["expires_msec"] = Time.get_ticks_msec() + RECONNECT_GRACE_MSEC
	_reconnect_reservations[profile_id] = reservation


func _take_reconnect_reservation(profile_id: String) -> Dictionary:
	_prune_reconnect_reservations()
	if profile_id.is_empty() or not _reconnect_reservations.has(profile_id):
		return {}
	var result := (_reconnect_reservations[profile_id] as Dictionary).duplicate(true)
	_reconnect_reservations.erase(profile_id)
	return result


func _prune_reconnect_reservations() -> void:
	var now := Time.get_ticks_msec()
	var expired: Array[String] = []
	for raw_profile_id in _reconnect_reservations.keys():
		var profile_id := str(raw_profile_id)
		var reservation := _reconnect_reservations[raw_profile_id] as Dictionary
		if now >= int(reservation.get("expires_msec", 0)):
			expired.append(profile_id)
	for profile_id in expired:
		_reconnect_reservations.erase(profile_id)


func _save_player_name(name_value: String) -> void:
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null:
		return
	save_data.call(&"set_player_name", name_value, true)


func _save_host_preferences(name_value: String, server_name_value: String, maximum_players: int) -> void:
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null:
		return
	save_data.call(&"set_player_name", name_value, false)
	save_data.call(&"set_host_preferences", server_name_value, maximum_players)


func _save_successful_join() -> void:
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null or _pending_address.is_empty():
		return
	# Keep the child's requested name locally even if the host adds a temporary
	# suffix such as "Alex 2" to make a lobby display name unique.
	save_data.call(&"set_player_name", str(_pending_profile.get("name", "Player")), false)
	save_data.call(&"set_last_server_ip", _pending_address, true)


func _is_private_172(address: String) -> bool:
	if not address.begins_with("172."):
		return false
	var pieces := address.split(".")
	if pieces.size() < 2:
		return false
	var second := int(pieces[1])
	return second >= 16 and second <= 31
