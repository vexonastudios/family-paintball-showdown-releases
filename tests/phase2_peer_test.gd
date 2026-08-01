extends SceneTree
## Multi-process Phase 2 integration peer. Run only through run_phase2_tests.ps1
## or give every peer a distinct --profile and user-data directory.

const STATE_OFFLINE := 0
const STATE_CONNECTING := 1
const STATE_LOBBY := 2
const STATE_IN_MATCH := 3

var _arguments: Dictionary = {}
var _checks: Array[Dictionary] = []
var _failures: Array[String] = []
var _network: Node = null
var _session_messages: Array[String] = []
var _connection_errors: Array[String] = []
var _left_peer_ids: Array[int] = []
var _match_started_count: int = 0
var _captured_roster: Array[Dictionary] = []
var _captured_stats: Array[Dictionary] = []
var _captured_server: Dictionary = {}
var _gameplay_details: Dictionary = {}
var _started_msec: int = 0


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
	_network.connect(&"session_ended", Callable(self, &"_on_session_ended"))
	_network.connect(&"connection_error", Callable(self, &"_on_connection_error"))
	_network.connect(&"player_left", Callable(self, &"_on_player_left"))
	_network.connect(&"match_started", Callable(self, &"_on_match_started"))

	var scenario := str(_arguments.get("scenario", ""))
	match scenario:
		"basic":
			await _run_basic()
		"duplicate":
			await _run_duplicate()
		"capacity":
			await _run_capacity()
		"start_late":
			await _run_start_late()
		"gameplay":
			await _run_gameplay()
		"disconnect":
			await _run_disconnect()
		"repeat":
			await _run_repeat()
		_:
			_check(false, "Known Phase 2 peer scenario was supplied")
	_finish()


func _run_basic() -> void:
	var role := _role()
	if role == "host":
		if not _start_host(2):
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_assert_lobby_contract(2, ["Adult", "River"])
		_capture_network_state()
		await _wait_seconds(1.0)
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.3)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_assert_lobby_contract(2, ["Adult", "River"])
		_check(not bool(_network.call(&"is_host")), "Joined peer is not the host")
		_check(not bool(_network.call(&"start_match")), "A client cannot start the match")
		_check(_state() == STATE_LOBBY, "Rejected client start attempt leaves the lobby unchanged")
		_capture_network_state()
		var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 6000)
		_check(host_closed, "Client returns offline when the host closes")
		_check(_messages_contain("host closed"), "Client receives a clear host-closed message")
	else:
		_check(false, "Basic scenario role is host or client")


func _run_duplicate() -> void:
	var role := _role()
	if role == "host":
		if not _start_host(3):
			return
		if not await _wait_for_player_count(3, 8000):
			return
		_assert_lobby_contract(3, ["Adult", "Alex", "Alex 2"])
		_assert_unique_names()
		_capture_network_state()
		await _wait_seconds(1.2)
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.3)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(3, 8000):
			return
		_assert_lobby_contract(3, ["Adult", "Alex", "Alex 2"])
		_assert_unique_names()
		_capture_network_state()
		var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 6000)
		_check(host_closed, "Duplicate-name client handles host shutdown")
	else:
		_check(false, "Duplicate scenario role is host or client")


func _run_capacity() -> void:
	var role := _role()
	var expected_names := _capacity_names()
	if role == "host":
		if not _start_host(12):
			return
		if not await _wait_for_player_count(12, 20000):
			return
		_assert_lobby_contract(12, expected_names)
		_assert_unique_names()
		_assert_zero_network_stats(12)
		var admitted_ids: Array = (_network.get("players") as Dictionary).keys()
		admitted_ids.sort()
		_touch_coordination_marker("capacity-full-ready", "twelve players admitted")
		if not await _wait_for_coordination_marker("capacity-rejected-observed", 10000):
			return
		await _wait_seconds(0.45)
		var remaining_ids: Array = (_network.get("players") as Dictionary).keys()
		remaining_ids.sort()
		_check(remaining_ids == admitted_ids, "Rejected thirteenth participant does not disturb admitted peer IDs")
		_assert_lobby_contract(12, expected_names)
		_assert_zero_network_stats(12)
		_capture_network_state()
		_touch_coordination_marker("capacity-host-verified", "accepted roster remains authoritative")
		for client_index in range(1, 12):
			if not await _wait_for_coordination_marker("capacity-client-%02d-captured" % client_index, 12000):
				return
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.35)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(12, 20000):
			return
		if not await _wait_for_coordination_marker("capacity-full-ready", 8000):
			return
		if not await _wait_for_coordination_marker("capacity-host-verified", 12000):
			return
		_assert_lobby_contract(12, expected_names)
		_assert_unique_names()
		_assert_zero_network_stats(12)
		var client_index := int(_arguments.get("client-index", "0"))
		_check(client_index >= 1 and client_index <= 11, "Capacity client has a valid stable test index")
		_check(_local_player_name() == "Kid%02d" % client_index, "Capacity client retains its distinct canonical name")
		_capture_network_state()
		_touch_coordination_marker("capacity-client-%02d-captured" % client_index, "client roster captured")
		var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 12000)
		_check(host_closed, "Capacity client handles host shutdown after convergence")
	elif role == "rejected":
		if not _start_client():
			return
		var rejected := await _wait_until(
			func() -> bool:
				return _state() == STATE_OFFLINE and str(_network.get("last_error")).contains("full"),
			8000
		)
		_check(rejected, "Thirteenth total participant receives an application-level full-game rejection")
		_check(str(_network.get("last_error")) == "This game is full (12 players).", "Full-game rejection is explicit and family-friendly")
		_check(_player_count() == 0, "Rejected capacity client retains no admitted roster state")
		_touch_coordination_marker("capacity-rejected-observed", "full reason received")
	else:
		_check(false, "Capacity scenario role is host, client, or rejected")


func _run_start_late() -> void:
	var role := _role()
	if role == "host":
		if not _start_host(4):
			return
		if not await _wait_for_player_count(2, 8000):
			return
		var everyone_ready := await _wait_until(
			func() -> bool: return PaintballLobbyRoster.all_humans_ready(_network.get("players") as Dictionary),
			3000
		)
		_check(everyone_ready, "Host waits for the joined child to confirm Ready")
		if not everyone_ready:
			return
		_check(bool(_network.call(&"start_match")), "Host can start a lobby match")
		var host_in_match := await _wait_until(func() -> bool: return _state() == STATE_IN_MATCH, 2000)
		_check(host_in_match, "Host enters the match state")
		_check(_match_started_count == 1, "Host receives one match-start signal")
		_touch_marker(str(_arguments.get("match-ready-file", "")), "match started")
		await _wait_seconds(3.0)
		_check(_player_count() == 2, "Late join does not change the active roster")
		_capture_network_state()
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.3)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_check(bool(_network.call(&"set_local_ready", true)), "Joined child can confirm Ready")
		_check(not bool(_network.call(&"start_match")), "Client cannot start before the host")
		var entered_match := await _wait_until(func() -> bool: return _state() == STATE_IN_MATCH, 5000)
		_check(entered_match, "Existing client receives authoritative match start")
		_check(_match_started_count == 1, "Existing client receives one match-start signal")
		_capture_network_state()
		var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 7000)
		_check(host_closed, "In-match client handles host shutdown")
	elif role == "late":
		if not _start_client():
			return
		var rejected := await _wait_until(
			func() -> bool:
				return _state() == STATE_OFFLINE and str(_network.get("last_error")).contains("already started"),
			6000
		)
		_check(rejected, "A late join receives the match-in-progress rejection")
		_check(str(_network.get("last_error")).contains("wait for the next lobby"), "Late-join error explains what to do next")
		_check(_player_count() == 0, "Rejected late client retains no stale roster")
	else:
		_check(false, "Start-late scenario role is host, client, or late")


func _run_gameplay() -> void:
	var role := _role()
	if role == "host":
		await _run_gameplay_host()
	elif role == "client":
		await _run_gameplay_client()
	else:
		_check(false, "Gameplay scenario role is host or client")


func _run_gameplay_host() -> void:
	if not _start_host(2):
		return
	if not await _wait_for_player_count(2, 8000):
		return
	if not await _wait_for_coordination_marker("client-lobby-ready", 8000):
		return
	_network.set("automatic_scene_changes", true)
	_check(bool(_network.call(&"start_match")), "Host starts gameplay through the production match transition")
	var scene_loaded := await _wait_until(func() -> bool: return current_scene is MultiplayerPractice, 6000)
	_check(scene_loaded, "Host loads multiplayer_practice.tscn through the production scene change")
	if not scene_loaded:
		return
	var match_scene := current_scene as MultiplayerPractice
	var barrier_released := await _wait_until(
		func() -> bool:
			return bool(_network.get("match_ready_released")) and match_scene.player_nodes.size() == 2,
		8000
	)
	_check(barrier_released, "Production load barrier releases after both gameplay scenes report loaded")
	if not barrier_released:
		return
	_check(match_scene.local_player != null and match_scene.local_player.peer_id == 1, "Host gameplay scene owns peer 1")
	_check(_all_match_players_active(match_scene), "Host starts simulation only after the load barrier")
	_touch_coordination_marker("host-match-ready", "host scene ready")
	if not await _wait_for_coordination_marker("client-match-ready", 8000):
		return
	if match_scene.match_rules != null:
		var opening_countdown_done := await _wait_until(
			func() -> bool:
				return int(match_scene.match_rules.get_snapshot().get("phase", 0)) == PaintballMatchRules.Phase.PLAYING,
			5000
		)
		_check(opening_countdown_done, "Phase 3 opening countdown completes before movement validation")
		if not opening_countdown_done:
			return

	var remote_ids := _remote_peer_ids()
	_check(remote_ids.size() == 1, "Gameplay host identifies the client without assuming a sequential peer ID")
	if remote_ids.size() != 1:
		return
	var client_peer_id := remote_ids[0]
	var client_body := match_scene.player_nodes.get(client_peer_id) as NetworkPaintballPlayer
	var host_body := match_scene.player_nodes.get(1) as NetworkPaintballPlayer
	_check(client_body != null and host_body != null, "Host gameplay scene has both authoritative CharacterBody nodes")
	if client_body == null or host_body == null:
		return

	# Clear central lane for the movement test. Only the server changes gameplay
	# bodies; the client must receive this placement in an ordinary snapshot.
	_prepare_authoritative_body(client_body, Vector3(0.0, 0.05, 10.0), 0.0)
	_prepare_authoritative_body(host_body, Vector3(8.0, 0.05, 10.0), 0.0)
	for frame in 4:
		await physics_frame
	_touch_coordination_marker("movement-lane-prepared", "movement lane ready")
	if not await _wait_for_coordination_marker("client-positioned", 6000):
		return
	var movement_start := client_body.global_position
	var movement_started_msec := Time.get_ticks_msec()
	_touch_coordination_marker("movement-go", "move now")
	if not await _wait_for_coordination_marker("movement-released", 5000):
		return
	var moved := await _wait_until(
		func() -> bool: return _horizontal_distance(client_body.global_position, movement_start) > 0.8,
		2500
	)
	_check(moved, "Client's real move_forward Input reaches the authoritative server body")
	if not moved:
		return
	var release_position := client_body.global_position
	var movement_elapsed := maxf(float(Time.get_ticks_msec() - movement_started_msec) / 1000.0, 0.001)
	var movement_distance := _horizontal_distance(release_position, movement_start)
	var average_speed := movement_distance / movement_elapsed
	_check(movement_distance < 6.0, "Authoritative movement stays within a sane displacement bound")
	_check(average_speed <= client_body.walk_speed + 1.0, "Authoritative average speed stays near the configured walk speed")
	var stopped := await _wait_until(func() -> bool: return _horizontal_speed(client_body.velocity) < 0.18, 2500)
	_check(stopped, "Authoritative body stops after the client releases movement Input")
	if not stopped:
		return
	var stopped_position := client_body.global_position
	await _wait_seconds(0.45)
	var stop_drift := _horizontal_distance(client_body.global_position, stopped_position)
	_check(stop_drift < 0.18, "Released client does not continue drifting on the server")
	stopped_position = client_body.global_position
	_write_position_payload("movement-authority.json", stopped_position)
	if not await _wait_for_coordination_marker("client-movement-captured", 6000):
		return

	# Deterministic four-metre tag lane. The host is the target; the client must
	# still request the shot using the normal aim and fire Input actions.
	# The server prepares positions here; the owning client explicitly prepares
	# its view below so this lane is independent of each map's centre-facing spawn.
	_prepare_authoritative_body(client_body, Vector3(0.0, 0.05, 6.0), PI)
	_prepare_authoritative_body(host_body, Vector3(0.0, 0.05, 10.0), 0.0)
	client_body.marker.restart_full_ammo()
	match_scene.authority_projectiles.recycle_all()
	for frame in 5:
		await physics_frame
	if match_scene.match_rules != null:
		var round_open := await _wait_until(
			func() -> bool:
				return int(match_scene.match_rules.get_snapshot().get("phase", 0)) == PaintballMatchRules.Phase.PLAYING,
			5000
		)
		_check(round_open, "Phase 3 countdown completes before the deterministic tag shot")
		if not round_open:
			return
		var protection_expired := await _wait_until(
			func() -> bool: return not match_scene.match_rules.is_player_invulnerable(1),
			4000
		)
		_check(protection_expired, "Phase 3 spawn protection expires before the deterministic tag shot")
		if not protection_expired:
			return
	_touch_coordination_marker("tag-lane-prepared", "tag lane ready")
	if not await _wait_for_coordination_marker("client-aim-ready", 6000):
		return
	var aiming_received := await _wait_until(func() -> bool: return bool(client_body.get("_server_aiming")), 2000)
	_check(aiming_received, "Client's real aim Input reaches the authoritative marker state")
	var ammo_before := client_body.marker.ammo_in_hopper
	_check(ammo_before == client_body.marker.hopper_capacity, "Server begins deterministic tag lane with a full hopper")
	_touch_coordination_marker("fire-go", "fire once")
	if not await _wait_for_coordination_marker("client-fired", 4000):
		return
	var tagged_once := await _wait_until(
		func() -> bool:
			var shooter_stats := (_network.get("network_stats") as Dictionary).get(client_peer_id, {}) as Dictionary
			var target_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
			return int(shooter_stats.get("tags", 0)) == 1 and int(target_stats.get("times_tagged", 0)) == 1,
		4000
	)
	_check(tagged_once, "One client Input shot produces one server-authoritative player tag")
	if not tagged_once:
		return
	await _wait_seconds(0.45)
	var shooter_stats := (_network.get("network_stats") as Dictionary).get(client_peer_id, {}) as Dictionary
	var target_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
	var ammo_after := client_body.marker.ammo_in_hopper
	_check(int(shooter_stats.get("tags", 0)) == 1, "Server awards exactly one tag to the client")
	_check(int(target_stats.get("times_tagged", 0)) == 1, "Server records exactly one time-tagged for the host")
	_check(ammo_after == ammo_before - 1, "Exactly one server-authoritative paintball is consumed")
	_gameplay_details = {
		"client_peer_id": client_peer_id,
		"movement_start": _vector_to_array(movement_start),
		"movement_release": _vector_to_array(release_position),
		"movement_stop": _vector_to_array(stopped_position),
		"movement_distance": movement_distance,
		"movement_average_speed": average_speed,
		"stop_drift": stop_drift,
		"tag_shooter_position": _vector_to_array(client_body.global_position),
		"tags": int(shooter_stats.get("tags", 0)),
		"times_tagged": int(target_stats.get("times_tagged", 0)),
		"ammo_before": ammo_before,
		"ammo_after": ammo_after,
	}
	_touch_coordination_marker("tag-verified", "server tag verified")
	if not await _wait_for_coordination_marker("client-tag-captured", 6000):
		return
	_capture_network_state()
	await _cleanup_match_audio(match_scene)
	_network.set("automatic_scene_changes", false)
	_network.call(&"leave_session", false, "")
	await _wait_seconds(0.3)


func _run_gameplay_client() -> void:
	if not _start_client():
		return
	if not await _wait_for_player_count(2, 8000):
		return
	_check(bool(_network.call(&"set_local_ready", true)), "Gameplay client confirms Ready before the host starts")
	var ready_synced := await _wait_until(
		func() -> bool:
			var local_id := int(_network.call(&"get_local_peer_id"))
			return bool(((_network.get("players") as Dictionary).get(local_id, {}) as Dictionary).get("ready", false)),
		2500
	)
	_check(ready_synced, "Gameplay Ready state returns through the authoritative lobby snapshot")
	if not ready_synced:
		return
	_network.set("automatic_scene_changes", true)
	_touch_coordination_marker("client-lobby-ready", "client scene changes enabled")
	var scene_loaded := await _wait_until(func() -> bool: return current_scene is MultiplayerPractice, 8000)
	_check(scene_loaded, "Client loads multiplayer_practice.tscn through the production scene change")
	if not scene_loaded:
		return
	var match_scene := current_scene as MultiplayerPractice
	var barrier_released := await _wait_until(
		func() -> bool:
			return bool(_network.get("match_ready_released")) and match_scene.local_player != null,
		8000
	)
	_check(barrier_released, "Client receives the production match-ready release")
	if not barrier_released:
		return
	_check(match_scene.player_nodes.size() == 2, "Client gameplay scene spawns the synchronized two-player roster")
	_check(match_scene.local_player.peer_id == int(_network.call(&"get_local_peer_id")), "Client owns only its local first-person player")
	_check(_all_match_players_active(match_scene), "Client simulation starts only after the load barrier")
	# Input/snapshot RPCs intentionally have a short production warmup.
	await _wait_seconds(1.15)
	_touch_coordination_marker("client-match-ready", "client gameplay ready")

	if not await _wait_for_coordination_marker("movement-lane-prepared", 6000):
		return
	var local_player := match_scene.local_player
	var positioned := await _wait_until(
		func() -> bool: return local_player.global_position.distance_to(Vector3(0.0, 0.05, 10.0)) < 0.6,
		5000
	)
	_check(positioned, "Client receives the server-prepared movement position through snapshots")
	if not positioned:
		return
	_touch_coordination_marker("client-positioned", "client snapshot converged")
	if not await _wait_for_coordination_marker("movement-go", 5000):
		return
	Input.action_press(&"move_forward")
	await _wait_seconds(0.85)
	Input.action_release(&"move_forward")
	_touch_coordination_marker("movement-released", "move_forward released")
	var authority_payload := await _wait_for_position_payload("movement-authority.json", 6000)
	if authority_payload.is_empty():
		return
	var authoritative_stop := _array_to_vector(authority_payload.get("position", []))
	var movement_converged := await _wait_until(
		func() -> bool:
			return local_player.global_position.distance_to(authoritative_stop) < 0.55 \
				and _horizontal_speed(local_player.velocity) < 0.35,
		5000
	)
	_check(movement_converged, "Client prediction reconciles to the stopped server snapshot")
	_gameplay_details["movement_stop"] = _vector_to_array(local_player.global_position)
	_gameplay_details["movement_authority"] = _vector_to_array(authoritative_stop)
	_touch_coordination_marker("client-movement-captured", "movement snapshot captured")

	if not await _wait_for_coordination_marker("tag-lane-prepared", 6000):
		return
	var tag_positioned := await _wait_until(
		func() -> bool: return local_player.global_position.distance_to(Vector3(0.0, 0.05, 6.0)) < 0.6,
		5000
	)
	_check(tag_positioned, "Client receives the deterministic tag-lane position through snapshots")
	if not tag_positioned:
		return
	# Locally owned view rotation is intentionally client-authoritative. Set an
	# exact south-facing view instead of relying on a map-specific spawn angle.
	local_player.rotation = Vector3(0.0, PI, 0.0)
	local_player.head.rotation.x = 0.0
	local_player.set("_pitch", 0.0)
	await _wait_seconds(0.12)
	Input.action_press(&"aim")
	await _wait_seconds(0.3)
	_touch_coordination_marker("client-aim-ready", "aim held")
	if not await _wait_for_coordination_marker("fire-go", 5000):
		return
	Input.action_press(&"fire")
	await physics_frame
	Input.action_release(&"fire")
	_touch_coordination_marker("client-fired", "single fire press sent")
	if not await _wait_for_coordination_marker("tag-verified", 6000):
		return
	var local_peer_id := int(_network.call(&"get_local_peer_id"))
	var stats_converged := await _wait_until(
		func() -> bool:
			var local_stats := (_network.get("network_stats") as Dictionary).get(local_peer_id, {}) as Dictionary
			var host_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
			return int(local_stats.get("tags", 0)) == 1 and int(host_stats.get("times_tagged", 0)) == 1,
		4000
	)
	_check(stats_converged, "Client receives the authoritative tag and times-tagged totals")
	var ammo_text := match_scene.hud.ammo_label.text
	var observed_ammo := int(ammo_text.split("/")[0].strip_edges()) if ammo_text.contains("/") else -1
	_check(observed_ammo == 11, "Client HUD receives the server-authoritative one-shot ammo state")
	var local_stats := (_network.get("network_stats") as Dictionary).get(local_peer_id, {}) as Dictionary
	var host_stats := (_network.get("network_stats") as Dictionary).get(1, {}) as Dictionary
	_gameplay_details["tag_shooter_position"] = _vector_to_array(local_player.global_position)
	_gameplay_details["tags"] = int(local_stats.get("tags", 0))
	_gameplay_details["times_tagged"] = int(host_stats.get("times_tagged", 0))
	_gameplay_details["ammo_after"] = observed_ammo
	_gameplay_details["ammo_text"] = ammo_text
	Input.action_release(&"aim")
	_capture_network_state()
	_touch_coordination_marker("client-tag-captured", "client tag state captured")
	await _cleanup_match_audio(match_scene)
	_network.set("automatic_scene_changes", false)
	var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 6000)
	_check(host_closed, "Gameplay client handles host shutdown after synchronized results")


func _run_disconnect() -> void:
	var role := _role()
	if role == "host":
		if not _start_host(2):
			return
		if not await _wait_for_player_count(2, 8000):
			return
		var joined_ids := _remote_peer_ids()
		_check(joined_ids.size() == 1, "Host sees one non-host peer before disconnect")
		var removed := await _wait_until(func() -> bool: return _player_count() == 1, 8000)
		_check(removed, "Host removes a client that leaves")
		if not joined_ids.is_empty():
			_check(_left_peer_ids.has(joined_ids[0]), "Host emits player-left for the actual nonsequential peer ID")
		_capture_network_state()
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.3)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_capture_network_state()
		_network.call(&"leave_session", false, "You left the LAN game.")
		await _wait_seconds(0.45)
		_check(_state() == STATE_OFFLINE, "Leaving client closes its local ENet session")
	else:
		_check(false, "Disconnect scenario role is host or client")


func _run_repeat() -> void:
	var role := _role()
	var cycle_two_file := str(_arguments.get("cycle-two-file", ""))
	var cycle_two_client_ready_file := str(_arguments.get("cycle-two-client-ready-file", ""))
	if role == "host":
		if not _start_host(2):
			return
		if not await _wait_for_player_count(2, 8000):
			return
		var first_remote_ids := _remote_peer_ids()
		_check(first_remote_ids.size() == 1, "First lifecycle accepts one client")
		var first_left := await _wait_until(func() -> bool: return _player_count() == 1, 8000)
		_check(first_left, "First lifecycle cleans up the client")
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.45)
		var second_host_error := int(_network.call(&"host_game", "Adult", "Phase 2 Repeat", 2))
		_check(second_host_error == OK, "Host can bind and host again in the same process")
		if second_host_error != OK:
			return
		_touch_marker(cycle_two_file, "cycle two ready")
		if not await _wait_for_player_count(2, 8000):
			return
		var second_remote_ids := _remote_peer_ids()
		_check(second_remote_ids.size() == 1, "Second lifecycle accepts one client")
		_assert_lobby_contract(2, ["Adult", "LoopKid"])
		_capture_network_state()
		var client_captured := await _wait_until(
			func() -> bool: return FileAccess.file_exists(cycle_two_client_ready_file),
			4000
		)
		_check(client_captured, "Second-lifecycle client confirms its synchronized snapshot")
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.3)
	elif role == "client":
		if not _start_client():
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_check(_local_player_name() == "LoopKid", "First lifecycle registers the remembered name")
		_network.call(&"leave_session", false, "")
		await _wait_seconds(0.45)
		var cycle_ready := await _wait_until(func() -> bool: return FileAccess.file_exists(cycle_two_file), 8000)
		_check(cycle_ready, "Client observes the second host lifecycle readiness marker")
		if not cycle_ready:
			return
		if not _start_client():
			return
		if not await _wait_for_player_count(2, 8000):
			return
		_check(_local_player_name() == "LoopKid", "Second lifecycle registers the same local profile name")
		_capture_network_state()
		_touch_marker(cycle_two_client_ready_file, "client synchronized")
		var host_closed := await _wait_until(func() -> bool: return _state() == STATE_OFFLINE, 6000)
		_check(host_closed, "Second lifecycle shuts down cleanly")
	else:
		_check(false, "Repeat scenario role is host or client")


func _start_host(expected_players: int) -> bool:
	var maximum_players := int(_arguments.get("max-players", str(maxi(expected_players, 2))))
	var host_error := int(_network.call(&"host_game", _name(), "Phase 2 Test", maximum_players))
	_check(host_error == OK, "Listen server starts on the LAN gameplay port")
	if host_error != OK:
		return false
	_check(bool(_network.call(&"is_host")), "Listen-server process is authoritative host")
	_check(_state() == STATE_LOBBY, "Host enters the lobby state")
	_touch_marker(str(_arguments.get("ready-file", "")), "host ready")
	return true


func _start_client() -> bool:
	var join_error := int(_network.call(&"join_game", str(_arguments.get("address", "127.0.0.1")), _name()))
	_check(join_error == OK, "Client begins a manual-IP connection")
	return join_error == OK


func _wait_for_player_count(expected: int, timeout_msec: int) -> bool:
	var converged := await _wait_until(
		func() -> bool:
			return _state() in [STATE_LOBBY, STATE_IN_MATCH] and _player_count() == expected,
		timeout_msec
	)
	_check(converged, "Roster converges to %d players within %0.1f seconds" % [expected, float(timeout_msec) / 1000.0])
	return converged


func _assert_lobby_contract(expected_count: int, expected_names: Array) -> void:
	_check(_player_count() == expected_count, "Authoritative roster has %d players" % expected_count)
	var names := _current_names()
	var wanted: Array[String] = []
	for value in expected_names:
		wanted.append(str(value))
	wanted.sort()
	_check(names == wanted, "Every peer sees the expected canonical player names")
	var server := _network.get("server_info") as Dictionary
	_check(str(server.get("server_name", "")) == "Phase 2 Test" or str(server.get("server_name", "")) == "Phase 2 Repeat", "Server name replicates")
	_check(int(server.get("max_players", 0)) >= expected_count, "Host-inclusive player limit replicates")
	var stats := _network.get("network_stats") as Dictionary
	_check(stats.size() == expected_count, "Every registered player has authoritative stats")
	for peer_key in (_network.get("players") as Dictionary).keys():
		var profile := (_network.get("players") as Dictionary).get(peer_key, {}) as Dictionary
		_check(profile.has("ready") and profile.get("ready") is bool, "Registered profile %s carries authoritative Ready state" % str(profile.get("name", "Player")))
		if int(peer_key) == 1:
			_check(bool(profile.get("ready", false)), "The host starts Ready")
		_check(stats.has(peer_key), "Stats use the same peer ID as profile %s" % str(profile.get("name", "Player")))


func _assert_unique_names() -> void:
	var lowered: Array[String] = []
	for name_value in _current_names():
		lowered.append(name_value.to_lower())
	var unique: Dictionary = {}
	for lowered_name in lowered:
		unique[lowered_name] = true
	_check(unique.size() == lowered.size(), "Duplicate requested names become case-insensitively unique")


func _capacity_names() -> Array[String]:
	var names: Array[String] = ["Adult"]
	for client_index in range(1, 12):
		names.append("Kid%02d" % client_index)
	return names


func _assert_zero_network_stats(expected_count: int) -> void:
	var stats := _network.get("network_stats") as Dictionary
	_check(stats.size() == expected_count, "Capacity roster has one authoritative stat record per admitted player")
	var all_zero := true
	for stats_value in stats.values():
		var player_stats := stats_value as Dictionary
		if int(player_stats.get("tags", -1)) != 0 or int(player_stats.get("times_tagged", -1)) != 0:
			all_zero = false
			break
	_check(all_zero, "All admitted capacity peers converge on identical zeroed starting stats")


func _capture_network_state() -> void:
	_captured_roster.clear()
	_captured_stats.clear()
	var roster := _network.get("players") as Dictionary
	var stats := _network.get("network_stats") as Dictionary
	var peer_ids: Array = roster.keys()
	peer_ids.sort()
	for raw_peer_id in peer_ids:
		var player_peer_id := int(raw_peer_id)
		var profile := roster.get(raw_peer_id, {}) as Dictionary
		_captured_roster.append({
			"peer_id": player_peer_id,
			"name": str(profile.get("name", "Player")),
			"color": str(profile.get("color", "")),
			"ready": bool(profile.get("ready", false)),
		})
		var player_stats := stats.get(raw_peer_id, {}) as Dictionary
		_captured_stats.append({
			"peer_id": player_peer_id,
			"tags": int(player_stats.get("tags", 0)),
			"times_tagged": int(player_stats.get("times_tagged", 0)),
		})
	_captured_server = (_network.get("server_info") as Dictionary).duplicate(true)


func _current_names() -> Array[String]:
	var names: Array[String] = []
	for profile_value in (_network.get("players") as Dictionary).values():
		var profile := profile_value as Dictionary
		names.append(str(profile.get("name", "Player")))
	names.sort()
	return names


func _local_player_name() -> String:
	var local_peer_id := int(_network.call(&"get_local_peer_id"))
	var profile := (_network.get("players") as Dictionary).get(local_peer_id, {}) as Dictionary
	return str(profile.get("name", ""))


func _remote_peer_ids() -> Array[int]:
	var result: Array[int] = []
	for raw_peer_id in (_network.get("players") as Dictionary).keys():
		var player_peer_id := int(raw_peer_id)
		if player_peer_id != 1:
			result.append(player_peer_id)
	return result


func _player_count() -> int:
	return (_network.get("players") as Dictionary).size()


func _state() -> int:
	return int(_network.get("state"))


func _name() -> String:
	return str(_arguments.get("name", "Player"))


func _role() -> String:
	return str(_arguments.get("role", ""))


func _messages_contain(fragment: String) -> bool:
	var lower_fragment := fragment.to_lower()
	for message in _session_messages:
		if message.to_lower().contains(lower_fragment):
			return true
	return false


func _all_match_players_active(match_scene: MultiplayerPractice) -> bool:
	if match_scene.player_nodes.is_empty():
		return false
	for player_value in match_scene.player_nodes.values():
		var player := player_value as NetworkPaintballPlayer
		if player == null or not player.network_active:
			return false
	return true


func _prepare_authoritative_body(body: NetworkPaintballPlayer, position: Vector3, yaw: float) -> void:
	body.global_position = position
	body.rotation = Vector3(0.0, yaw, 0.0)
	body.head.rotation.x = 0.0
	body.set("_pitch", 0.0)
	body.velocity = Vector3.ZERO
	body.set("_server_move", Vector2.ZERO)
	body.set("_server_sprint", false)
	body.set("_server_aiming", false)
	body.set("_server_jump_queued", false)


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _horizontal_speed(value: Vector3) -> float:
	return Vector2(value.x, value.z).length()


func _vector_to_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func _array_to_vector(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() < 3:
		return Vector3.INF
	var parts := value as Array
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


func _coordination_path(file_name: String) -> String:
	var directory := str(_arguments.get("coord-dir", ""))
	if directory.is_empty():
		return ""
	return directory.path_join(file_name)


func _touch_coordination_marker(file_name: String, contents: String) -> void:
	_touch_marker(_coordination_path(file_name), contents)


func _wait_for_coordination_marker(file_name: String, timeout_msec: int) -> bool:
	var path := _coordination_path(file_name)
	var appeared := not path.is_empty() and await _wait_until(func() -> bool: return FileAccess.file_exists(path), timeout_msec)
	_check(appeared, "Coordination marker arrives: %s" % file_name)
	return appeared


func _write_position_payload(file_name: String, position: Vector3) -> void:
	var path := _coordination_path(file_name)
	if path.is_empty():
		_check(false, "Position coordination path was supplied")
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "Authoritative position payload can be written")
	if file != null:
		file.store_string(JSON.stringify({"position": _vector_to_array(position)}))
		file.close()


func _wait_for_position_payload(file_name: String, timeout_msec: int) -> Dictionary:
	var path := _coordination_path(file_name)
	var appeared := not path.is_empty() and await _wait_until(func() -> bool: return FileAccess.file_exists(path), timeout_msec)
	_check(appeared, "Authoritative position payload arrives")
	if not appeared:
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(parsed is Dictionary and (parsed as Dictionary).has("position"), "Authoritative position payload is valid JSON")
	if not parsed is Dictionary:
		return {}
	return parsed as Dictionary


func _cleanup_match_audio(match_scene: MultiplayerPractice) -> void:
	for player_value in match_scene.player_nodes.values():
		var player := player_value as NetworkPaintballPlayer
		if player != null and is_instance_valid(player.marker.action_audio):
			player.marker.action_audio.stop()
			player.marker.action_audio.stream = null
			player.avatar.stop_audio_for_tests()
	match_scene.splat_pool.stop_audio_for_tests()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	await _wait_seconds(0.15)


func _wait_until(predicate: Callable, timeout_msec: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _wait_seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _touch_marker(path: String, contents: String) -> void:
	if path.is_empty():
		_check(false, "Required coordination marker path was supplied")
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "Coordination marker can be written")
	if file != null:
		file.store_string(contents)
		file.close()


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
		print("  PASS [%s/%s]: %s" % [str(_arguments.get("scenario", "?")), _role(), description])
	else:
		_failures.append(description)
		push_error("  FAIL [%s/%s]: %s" % [str(_arguments.get("scenario", "?")), _role(), description])


func _on_session_ended(message: String) -> void:
	_session_messages.append(message)


func _on_connection_error(message: String) -> void:
	_connection_errors.append(message)


func _on_player_left(peer_id: int) -> void:
	_left_peer_ids.append(peer_id)


func _on_match_started() -> void:
	_match_started_count += 1


func _finish() -> void:
	Input.action_release(&"move_forward")
	Input.action_release(&"aim")
	Input.action_release(&"fire")
	var result := {
		"test": "phase2_peer",
		"scenario": str(_arguments.get("scenario", "")),
		"role": _role(),
		"requested_name": _name(),
		"passed": _failures.is_empty(),
		"checks": _checks,
		"failures": _failures,
		"roster": _captured_roster,
		"stats": _captured_stats,
		"server": _captured_server,
		"session_messages": _session_messages,
		"connection_errors": _connection_errors,
		"left_peer_ids": _left_peer_ids,
		"match_started_count": _match_started_count,
		"gameplay": _gameplay_details,
		"last_error": str(_network.get("last_error")) if _network != null else "",
		"elapsed_msec": Time.get_ticks_msec() - _started_msec,
	}
	var result_path := str(_arguments.get("result-file", ""))
	if result_path.is_empty():
		result_path = "user://phase2_%s_%s_result.json" % [str(_arguments.get("scenario", "unknown")), _role()]
	var file := FileAccess.open(result_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Phase 2 peer result to %s" % result_path)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	if _failures.is_empty():
		print("[Phase 2 peer] %s/%s passed" % [str(_arguments.get("scenario", "?")), _role()])
		quit(0)
	else:
		print("[Phase 2 peer] %s/%s failed (%d checks)" % [str(_arguments.get("scenario", "?")), _role(), _failures.size()])
		quit(1)
