class_name PaintballBotBrain
extends Node
## Server-only input producer for one bot. It owns no movement or weapon rules:
## the existing authoritative NetworkPaintballPlayer validates and simulates
## every decision exactly as it does for a human client.

const MAX_AIM_DISTANCE := 42.0

var bot: NetworkPaintballPlayer = null
var game: Node = null
var navigation: PaintballBotNavigation = null
var difficulty: String = PaintballMatchConfig.BOT_DIFFICULTY_NORMAL

var _rng := RandomNumberGenerator.new()
var _think_interval := 0.18
var _reaction_seconds := 0.32
var _fire_interval := 0.46
var _aim_error_radians := deg_to_rad(3.5)
var _think_elapsed := 0.0
var _last_fire_msec := 0
var _target_acquired_msec := 0
var _target_peer_id := 0
var _strafe_sign := 1.0


func configure(
		bot_player: NetworkPaintballPlayer,
		match_game: Node,
		shared_navigation: PaintballBotNavigation,
		requested_difficulty: String,
		seed_value: int
	) -> void:
	bot = bot_player
	game = match_game
	navigation = shared_navigation
	difficulty = PaintballMatchConfig.normalize_bot_difficulty(requested_difficulty)
	_rng.seed = seed_value
	_strafe_sign = -1.0 if seed_value % 2 == 0 else 1.0
	_apply_difficulty()
	_think_elapsed = _rng.randf_range(0.0, _think_interval)


func get_think_interval() -> float:
	return _think_interval


func get_target_peer_id() -> int:
	return _target_peer_id


func _physics_process(delta: float) -> void:
	if bot == null or game == null or not is_instance_valid(bot) or not multiplayer.is_server():
		return
	if not bot.network_active or bot.is_out or not bot.competition_enabled:
		bot.server_apply_bot_input(Vector2.ZERO, false, false, false, bot.rotation.y, bot.head.rotation.x)
		return
	_think_elapsed += delta
	if _think_elapsed < _think_interval:
		return
	_think_elapsed = fmod(_think_elapsed, _think_interval)
	_think()


func _think() -> void:
	var target := _choose_target()
	var objective := _choose_objective()
	if target == null:
		_target_peer_id = 0
		if bool(objective.get("valid", false)):
			_move_toward(objective.get("position", bot.global_position) as Vector3)
		else:
			bot.server_apply_bot_input(Vector2.ZERO, false, false, false, bot.rotation.y, 0.0)
		return
	if target.peer_id != _target_peer_id:
		_target_peer_id = target.peer_id
		_target_acquired_msec = Time.get_ticks_msec()
	var aim_origin := bot.global_position + Vector3(0.0, bot.get_current_eye_height(), 0.0)
	var target_point := target.global_position + Vector3(0.0, target.get_current_eye_height() * 0.72, 0.0)
	var to_target := target_point - aim_origin
	var distance := to_target.length()
	var visible := distance <= MAX_AIM_DISTANCE and _has_line_of_sight(target, aim_origin, target_point)
	var move_world := Vector3.ZERO
	var aiming := visible
	var crouching := false
	var desired_yaw := bot.rotation.y
	var desired_pitch := 0.0

	if visible:
		var true_direction := to_target.normalized()
		desired_yaw = atan2(-true_direction.x, -true_direction.z) + _rng.randf_range(-_aim_error_radians, _aim_error_radians)
		desired_pitch = -asin(clampf(true_direction.y, -1.0, 1.0)) \
			+ _rng.randf_range(-_aim_error_radians * 0.65, _aim_error_radians * 0.65)
		var flat_to_target := Vector3(to_target.x, 0.0, to_target.z).normalized()
		if distance > 13.0:
			move_world = flat_to_target
		elif distance < 5.0:
			move_world = -flat_to_target
		else:
			move_world = flat_to_target.cross(Vector3.UP) * _strafe_sign
		crouching = distance < 10.0 and _rng.randf() < 0.16
		_try_fire(target, true_direction)
	else:
		_target_acquired_msec = Time.get_ticks_msec()
		var destination := objective.get("position", target.global_position) as Vector3 \
			if bool(objective.get("valid", false)) else target.global_position
		var waypoint := navigation.next_waypoint(bot.global_position, destination) \
			if navigation != null else destination
		move_world = waypoint - bot.global_position
		move_world.y = 0.0
		if move_world.length_squared() > 0.01:
			move_world = move_world.normalized()
			if navigation != null:
				move_world = navigation.steer_around_obstacle(bot.global_position, move_world, bot.get_rid())
			desired_yaw = atan2(-move_world.x, -move_world.z)

	var local_move := _world_direction_to_local_input(move_world)
	var sprinting := not visible and local_move.y < -0.6
	bot.server_apply_bot_input(local_move, sprinting, aiming, crouching, desired_yaw, desired_pitch)
	if bot.marker.ammo_in_hopper <= 0 or (not visible and bot.marker.ammo_in_hopper <= 3):
		bot.server_try_reload()


func _choose_objective() -> Dictionary:
	if game != null and game.has_method(&"get_bot_objective_target"):
		var result: Variant = game.call(&"get_bot_objective_target", bot)
		return result as Dictionary if result is Dictionary else {}
	return {}


func _move_toward(destination: Vector3) -> void:
	var waypoint := navigation.next_waypoint(bot.global_position, destination) if navigation != null else destination
	var move_world := waypoint - bot.global_position
	move_world.y = 0.0
	if move_world.length_squared() <= 0.01:
		bot.server_apply_bot_input(Vector2.ZERO, false, false, false, bot.rotation.y, 0.0)
		return
	move_world = move_world.normalized()
	if navigation != null:
		move_world = navigation.steer_around_obstacle(bot.global_position, move_world, bot.get_rid())
	var desired_yaw := atan2(-move_world.x, -move_world.z)
	bot.server_apply_bot_input(_world_direction_to_local_input(move_world), true, false, false, desired_yaw, 0.0)


func _choose_target() -> NetworkPaintballPlayer:
	var player_nodes_variant: Variant = game.get("player_nodes")
	if not player_nodes_variant is Dictionary:
		return null
	var candidates: Array[NetworkPaintballPlayer] = []
	var mode := PaintballMatchConfig.MODE_TEAM
	var network := get_node_or_null("/root/NetworkManager")
	if network != null:
		var server := network.get("server_info") as Dictionary
		var settings := server.get("match_settings", {}) as Dictionary
		mode = PaintballMatchConfig.normalize_mode(settings.get("mode", PaintballMatchConfig.MODE_TEAM))
	for player_variant in (player_nodes_variant as Dictionary).values():
		var player := player_variant as NetworkPaintballPlayer
		if player == null or player == bot or player.is_out or player.spawn_protected or not player.competition_enabled:
			continue
		if PaintballMatchConfig.is_team_mode(mode) and player.team_name == bot.team_name:
			continue
		candidates.append(player)
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(first: NetworkPaintballPlayer, second: NetworkPaintballPlayer) -> bool:
		return bot.global_position.distance_squared_to(first.global_position) \
			< bot.global_position.distance_squared_to(second.global_position)
	)
	return candidates[0]


func _has_line_of_sight(target: NetworkPaintballPlayer, origin: Vector3, target_point: Vector3) -> bool:
	var space := bot.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, target_point, 3)
	query.exclude = [bot.get_rid()]
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	return not hit.is_empty() and hit.get("collider") == target


func _try_fire(target: NetworkPaintballPlayer, true_direction: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if float(now - _target_acquired_msec) / 1000.0 < _reaction_seconds:
		return
	var effective_fire_interval := minf(_fire_interval, 0.16) if bot.rapid_marker_active else _fire_interval
	if float(now - _last_fire_msec) / 1000.0 < effective_fire_interval:
		return
	var forward := -bot.global_basis.z.normalized()
	if forward.dot(true_direction) < cos(_aim_error_radians * 1.8 + deg_to_rad(1.0)):
		return
	if target.is_out or target.spawn_protected:
		return
	_last_fire_msec = now
	bot.server_try_fire()


func _world_direction_to_local_input(world_direction: Vector3) -> Vector2:
	if world_direction.is_zero_approx():
		return Vector2.ZERO
	var flat := Vector3(world_direction.x, 0.0, world_direction.z).normalized()
	return Vector2(flat.dot(bot.global_basis.x), flat.dot(bot.global_basis.z)).limit_length(1.0)


func _apply_difficulty() -> void:
	match difficulty:
		PaintballMatchConfig.BOT_DIFFICULTY_EASY:
			_think_interval = 0.30
			_reaction_seconds = 0.62
			_fire_interval = 0.78
			_aim_error_radians = deg_to_rad(7.0)
		PaintballMatchConfig.BOT_DIFFICULTY_CHALLENGING:
			_think_interval = 0.12
			_reaction_seconds = 0.20
			_fire_interval = 0.34
			_aim_error_radians = deg_to_rad(1.7)
		_:
			_think_interval = 0.18
			_reaction_seconds = 0.34
			_fire_interval = 0.48
			_aim_error_radians = deg_to_rad(3.5)
