extends SceneTree
## Deterministic checks for pickup placement, presentation, host authority, HUD,
## temporary marker/movement effects, expiry, and bot routing.

const MATCH_SCENE: PackedScene = preload("res://scenes/networking/multiplayer_practice.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Pickups] Starting world-pickup and temporary-boost checks")
	await _check_every_map_layout()
	_check_pickup_presentation()
	await _check_live_authoritative_flow()
	if _failures.is_empty():
		print("[Pickups] All pickup, boost, marker, HUD, and bot checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check_every_map_layout() -> void:
	var loader := PaintballMapLoader.new()
	root.add_child(loader)
	for map_id in PaintballMatchConfig.map_ids():
		var arena := loader.load_map(map_id)
		await physics_frame
		var specs := arena.get_gameplay_pickups()
		_check(specs.size() == 3, "%s supplies exactly three contested pickup stations" % map_id)
		var found_types: Dictionary = {}
		for spec_variant in specs:
			if not spec_variant is Dictionary:
				continue
			var spec := spec_variant as Dictionary
			var pickup_type := PaintballPickup.normalize_type(spec.get("type", ""))
			var position_variant: Variant = spec.get("position", Vector3.INF)
			found_types[pickup_type] = true
			_check(position_variant is Vector3 and (position_variant as Vector3).is_finite(), "%s pickup position is finite" % map_id)
			if not position_variant is Vector3:
				continue
			var position := position_variant as Vector3
			_check(absf(position.x) < arena.arena_half_width and absf(position.z) < arena.arena_half_depth, "%s pickup stays inside playable bounds" % map_id)
			_check(_has_floor_below(arena, position), "%s pickup is supported by a floor or elevated deck" % map_id)
			_check(_player_volume_is_clear(arena, position), "%s pickup leaves standing room for a player" % map_id)
		_check(found_types.has(PaintballPickup.TYPE_QUICK_FILL), "%s includes Quick-Fill" % map_id)
		_check(found_types.has(PaintballPickup.TYPE_SPEED_BURST), "%s includes Speed Splash" % map_id)
		_check(found_types.has(PaintballPickup.TYPE_RAPID_MARKER), "%s includes Rapid Marker" % map_id)
	loader.queue_free()
	await process_frame


func _check_pickup_presentation() -> void:
	for pickup_type in PaintballPickup.TYPES:
		var pickup := PaintballPickup.new()
		pickup.configure({
			"id": "test_%s" % pickup_type,
			"type": pickup_type,
			"position": Vector3.ZERO,
		})
		root.add_child(pickup)
		_check(pickup.find_children("*", "MeshInstance3D", true, false).size() >= 6, "%s has a readable low-poly world station" % PaintballPickup.display_name(pickup_type))
		_check(pickup.find_children("*", "Label3D", true, false).size() == 3, "%s explains its effect in world space" % PaintballPickup.display_name(pickup_type))
		_check(pickup.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s adds no hidden collision" % PaintballPickup.display_name(pickup_type))
		_check(pickup.find_children("*", "Light3D", true, false).is_empty(), "%s adds no per-pickup light" % PaintballPickup.display_name(pickup_type))
		_check(pickup.find_children("*", "GPUParticles3D", true, false).is_empty(), "%s adds no runtime particles" % PaintballPickup.display_name(pickup_type))
		pickup.set_available(false, 12.0)
		_check(not pickup.is_available and (pickup.get_node("PickupCountdown") as Label3D).visible, "%s exposes a restrained recharge state" % PaintballPickup.display_name(pickup_type))
		pickup.queue_free()


func _check_live_authoritative_flow() -> void:
	var network := root.get_node_or_null("NetworkManager")
	_check(network != null, "NetworkManager is available for the pickup fixture")
	if network == null:
		return
	network.set("automatic_scene_changes", false)
	var error := int(network.call(&"start_map_walkthrough", "Pickup Tester", PaintballMatchConfig.MAP_PRACTICE_ARENA))
	_check(error == OK, "A private authoritative pickup fixture starts")
	if error != OK:
		return
	var match_scene := MATCH_SCENE.instantiate() as MultiplayerPractice
	root.add_child(match_scene)
	for frame in 12:
		await physics_frame
	var player := match_scene.local_player
	_check(player != null, "Pickup fixture creates the local authoritative player")
	_check(match_scene.get("_pickup_nodes").size() == 3, "Production match creates three bounded pickup stations")
	if player == null:
		match_scene.queue_free()
		network.call(&"leave_session", false)
		return
	for frame in 120:
		if player.competition_enabled:
			break
		await physics_frame
	_check(player.competition_enabled, "Pickup collection waits for active competition")

	var pickup_nodes := match_scene.get("_pickup_nodes") as Array[PaintballPickup]
	var quick_index := _pickup_index(pickup_nodes, PaintballPickup.TYPE_QUICK_FILL)
	var rapid_index := _pickup_index(pickup_nodes, PaintballPickup.TYPE_RAPID_MARKER)
	var speed_index := _pickup_index(pickup_nodes, PaintballPickup.TYPE_SPEED_BURST)
	_check(quick_index >= 0 and rapid_index >= 0 and speed_index >= 0, "Live fixture resolves every pickup type")

	player.marker.ammo_in_hopper = 1
	player.marker.reserve_ammo = 1
	_collect_at(match_scene, player, pickup_nodes[quick_index])
	_check(player.marker.ammo_in_hopper == player.marker.hopper_capacity, "Quick-Fill immediately fills the authoritative hopper")
	_check(player.marker.reserve_ammo >= 13, "Quick-Fill grants the promised reserve paint")
	_check(not pickup_nodes[quick_index].is_available, "Collected Quick-Fill enters its shared recharge state")

	_collect_at(match_scene, player, pickup_nodes[rapid_index])
	_check(player.rapid_marker_active, "Rapid Marker activates on the authoritative player")
	_check(player.marker.hopper_capacity == 20 and player.marker.ammo_in_hopper == 20, "Rapid Marker equips its preloaded 20-ball hopper")
	_check(player.marker.minimum_fire_interval <= 0.101 and player.marker.reload_duration < 1.0, "Rapid Marker improves fire and reload cadence")
	Input.action_press(&"fire")
	player.set("_next_local_rapid_fire_msec", 0)
	_check(bool(player.call(&"_wants_local_fire")), "Holding fire drives the temporary full-auto marker")
	Input.action_release(&"fire")

	_collect_at(match_scene, player, pickup_nodes[speed_index])
	_check(player.speed_burst_active, "Speed Splash activates on the authoritative player")
	_check(is_equal_approx(NetworkPaintballPlayer.SPEED_BURST_MULTIPLIER, 1.25), "Speed Splash uses the restrained 25-percent movement multiplier")
	_check((match_scene.hud.get_node("Root/BoostPanel") as PanelContainer).visible, "Active timed pickups use a compact peripheral HUD panel")

	var now := Time.get_ticks_msec()
	match_scene.set("_player_powerup_expiry", {
		player.peer_id: {
			PaintballPickup.TYPE_RAPID_MARKER: now - 1,
			PaintballPickup.TYPE_SPEED_BURST: now - 1,
		}
	})
	match_scene.call(&"_server_expire_powerups", now)
	await process_frame
	_check(not player.rapid_marker_active and not player.speed_burst_active, "Timed pickup effects expire authoritatively")
	_check(player.marker.hopper_capacity == 12 and player.marker.minimum_fire_interval >= 0.179, "Rapid Marker expiry restores the standard marker")
	_check(not (match_scene.hud.get_node("Root/BoostPanel") as PanelContainer).visible, "Expired boosts leave no stale HUD card")

	player.global_position = match_scene.arena.get_player_spawn_transform().origin
	var pickup_states := match_scene.get("_pickup_states") as Array[Dictionary]
	var quick_state := pickup_states[quick_index]
	quick_state["respawn_at_msec"] = Time.get_ticks_msec() - 1
	pickup_states[quick_index] = quick_state
	match_scene.set("_pickup_states", pickup_states)
	match_scene.call(&"_server_tick_pickups")
	_check(pickup_nodes[quick_index].is_available, "Pickup station returns after its bounded recharge")
	player.marker.ammo_in_hopper = 0
	var bot_route := match_scene.call(&"_best_available_pickup_for_bot", player) as Dictionary
	_check(bool(bot_route.get("valid", false)), "Server bot routing can deliberately seek a useful available pickup")

	match_scene.queue_free()
	await process_frame
	network.call(&"leave_session", false)
	await process_frame


func _collect_at(match_scene: MultiplayerPractice, player: NetworkPaintballPlayer, pickup: PaintballPickup) -> void:
	player.global_position = pickup.global_position
	player.velocity = Vector3.ZERO
	match_scene.call(&"_server_tick_pickups")


func _pickup_index(pickups: Array[PaintballPickup], pickup_type: String) -> int:
	for index in pickups.size():
		if pickups[index].pickup_type == pickup_type:
			return index
	return -1


func _has_floor_below(arena: PaintballArena, pickup_position: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		pickup_position + Vector3.UP * 0.55,
		pickup_position + Vector3.DOWN * 1.5,
		1
	)
	query.collide_with_areas = false
	return not arena.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _player_volume_is_clear(arena: PaintballArena, pickup_position: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.65
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, pickup_position + Vector3.UP * 0.9)
	query.collision_mask = 1
	query.collide_with_areas = false
	return arena.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		print("  FAIL: ", description)
		_failures.append(description)
