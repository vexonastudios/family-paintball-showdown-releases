extends SceneTree
## Single-process integration smoke for the host path, discovery loopback, match
## load barrier, deterministic player spawn, and authoritative marker setup.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")

var _failures: Array[String] = []
var _discovered_servers: Array = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Phase 2] Starting host scene smoke test")
	var network := root.get_node_or_null("/root/NetworkManager")
	if network == null:
		push_error("NetworkManager autoload is unavailable")
		quit(1)
		return
	network.set("automatic_scene_changes", false)
	network.call(&"leave_session", false)
	await process_frame

	network.connect(&"lan_servers_updated", _on_servers_updated)
	_check(int(network.call(&"host_game", "Adult Host", "Smoke Test Game", 4)) == OK, "Host opens ENet port")
	_check(bool(network.call(&"is_host")), "Listen server reports host authority")
	var roster := network.get("players") as Dictionary
	var server_info := network.get("server_info") as Dictionary
	_check(roster.size() == 1, "Host is included in the roster")
	_check(int(server_info.get("max_players", 0)) == 4, "Selected total player limit is host-inclusive")
	_check(str((roster[1] as Dictionary).get("name", "")) == "Adult Host", "Host profile is registered")

	var route_fixture := LanDiscovery.build_search_targets(
		PackedStringArray(["192.168.1.200", "169.254.1.5"]),
		PackedStringArray(["192.168.1.25"])
	)
	_check(route_fixture.has("192.168.1.25"), "LAN finder retries the remembered direct-connect host")
	_check(route_fixture.has("192.168.1.255"), "LAN finder targets the active home subnet broadcast")
	_check(route_fixture.has(LanDiscovery.MULTICAST_ADDRESS), "LAN finder includes a router-friendly multicast route")
	_check(route_fixture.has("255.255.255.255"), "LAN finder retains the standard global broadcast route")
	_check(route_fixture.has("127.0.0.1"), "LAN finder retains same-PC discovery for family testing")

	_check(int(network.call(&"start_lan_search", "192.168.1.25")) == OK, "LAN finder opens beside the host discovery socket")
	var live_targets := (network.get_node("LanDiscovery").get("_search_targets") as PackedStringArray)
	_check(live_targets.has("192.168.1.25"), "The menu's direct-connect address becomes a live discovery hint")
	await create_timer(1.25).timeout
	_check(not _discovered_servers.is_empty(), "Loopback LAN discovery finds the host")
	if not _discovered_servers.is_empty():
		var found := _discovered_servers[0] as Dictionary
		_check(str(found.get("ip", "")).is_valid_ip_address(), "Discovery trusts a valid reply-packet source address")
		_check(str(found.get("server_name", "")) == "Smoke Test Game", "Discovery returns the server name")

	_check(bool(network.call(&"start_match")), "Host can start LAN practice")
	_check(int(network.get("state")) == 3, "Server enters the in-match state")
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	await process_frame
	await process_frame
	_check(bool(network.get("match_ready_released")), "Match load barrier releases after the host scene is ready")
	_check(match_scene.player_nodes.size() == 1, "The roster creates one stable player node")
	_check(match_scene.players_root.has_node("1"), "The host player uses peer ID 1 as its node name")
	_check(match_scene.local_player != null, "The listen-server host owns the local view")
	if match_scene.local_player != null:
		_check(match_scene.local_player.network_active, "Player simulation starts only after the load barrier")
		if match_scene.match_rules != null:
			while int(match_scene.match_rules.get_snapshot().get("phase", 0)) != PaintballMatchRules.Phase.PLAYING:
				await process_frame
		var ammo_before := match_scene.local_player.marker.ammo_in_hopper
		_check(match_scene.local_player.server_try_fire(), "The server accepts an authoritative paintball shot")
		_check(match_scene.local_player.marker.ammo_in_hopper == ammo_before - 1, "Only the server marker consumes paintballs")
		_check(match_scene.authority_projectiles.get_active_count() == 1, "The accepted shot uses the authority-only pool")
		match_scene.local_player.marker.action_audio.stop()
		match_scene.local_player.marker.action_audio.stream = null
		match_scene.local_player.avatar.stop_audio_for_tests()
		match_scene.splat_pool.stop_audio_for_tests()
		var ui_audio := root.get_node_or_null("UIAudioManager")
		if ui_audio != null:
			ui_audio.call(&"stop_for_tests")
		# Release presentation caches and give the dummy audio driver one update so
		# headless validation exits without reporting a playback orphan.
		FriendlyAudio.release_cached_streams_for_tests()
		await create_timer(0.15).timeout

	network.call(&"leave_session", false, "Smoke test complete")
	match_scene.queue_free()
	await process_frame
	await process_frame
	_check(int(network.get("state")) == 0, "Leaving resets the multiplayer transport")

	if _failures.is_empty():
		print("[Phase 2] Host scene smoke test passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _on_servers_updated(servers: Array) -> void:
	_discovered_servers = servers.duplicate(true)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		print("  FAIL: ", description)
		_failures.append(description)
