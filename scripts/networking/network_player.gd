class_name NetworkPaintballPlayer
extends PaintballPlayer
## Client sends bounded input; the listen server owns CharacterBody movement,
## marker rules, projectiles, and hit validity. Clients interpolate snapshots and
## locally predict only their own view/movement for responsive home-LAN play.

signal connection_warning_changed(active: bool)

const INPUT_SEND_RATE := 30.0
const SNAPSHOT_SEND_RATE := 15.0
const RPC_WARMUP_SECONDS := 0.9
const INPUT_TIMEOUT_MSEC := 600
const MIN_INPUT_PACKET_INTERVAL_MSEC := 12
const MIN_FIRE_REQUEST_INTERVAL_MSEC := 80

var peer_id: int = 1
var display_name: String = "Player"
var team_name: String = "Solo"
var player_color: Color = Color("29b6f6")
var input_enabled: bool = true
var network_active: bool = false
var is_out: bool = false
var spawn_protected: bool = false
var competition_enabled: bool = true

var _is_local_player: bool = false
var _network_age: float = 0.0
var _input_send_elapsed: float = 0.0
var _snapshot_send_elapsed: float = 0.0
var _input_sequence: int = 0
var _last_received_sequence: int = -1
var _last_server_input_msec: int = 0
var _last_input_packet_msec: int = 0
var _last_fire_request_msec: int = 0
var _last_snapshot_msec: int = 0
var _connection_warning_active: bool = false

var _local_move: Vector2 = Vector2.ZERO
var _local_sprint: bool = false
var _local_aiming: bool = false
var _local_crouching: bool = false
var _server_move: Vector2 = Vector2.ZERO
var _server_sprint: bool = false
var _server_aiming: bool = false
var _server_crouching: bool = false
var _server_jump_queued: bool = false

var _snapshot_transform: Transform3D
var _snapshot_velocity: Vector3 = Vector3.ZERO
var _snapshot_pitch: float = 0.0
var _snapshot_crouching: bool = false
var _has_snapshot: bool = false

@onready var jersey_mesh: MeshInstance3D = $Avatar/Jersey


func _ready() -> void:
	set_multiplayer_authority(1)
	_is_local_player = peer_id == multiplayer.get_unique_id()
	spawn_transform = global_transform
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 18.0))
	_apply_family_profile_dimensions(true)
	camera.current = _is_local_player
	marker.visible = _is_local_player
	_configure_avatar()
	_create_name_label()
	_create_portrait_badges()
	_create_third_person_marker()
	if _is_local_player:
		add_to_group(&"local_network_player")
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_last_server_input_msec = Time.get_ticks_msec()
	_last_snapshot_msec = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	if not _is_local_player or not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_look_delta((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not network_active:
		velocity = Vector3.ZERO
		return
	_network_age += delta
	if is_out:
		velocity = Vector3.ZERO
		_server_move = Vector2.ZERO
		_server_sprint = false
		_server_crouching = false
		_server_jump_queued = false
		if multiplayer.is_server():
			_snapshot_send_elapsed += delta
			if _network_age >= RPC_WARMUP_SECONDS and _snapshot_send_elapsed >= 1.0 / SNAPSHOT_SEND_RATE:
				_snapshot_send_elapsed = 0.0
				_send_snapshot_to_admitted_peers()
		return
	if _is_local_player:
		_collect_local_input()
		_update_local_camera(delta)
	if multiplayer.is_server():
		if _is_local_player:
			_server_move = _local_move
			_server_sprint = _local_sprint
			_server_aiming = _local_aiming
			_server_crouching = _local_crouching
			if input_enabled and Input.is_action_just_pressed(&"jump"):
				_server_jump_queued = true
			if input_enabled and Input.is_action_just_pressed(&"fire"):
				server_try_fire()
			if input_enabled and Input.is_action_just_pressed(&"reload"):
				server_try_reload()
		elif Time.get_ticks_msec() - _last_server_input_msec > INPUT_TIMEOUT_MSEC:
			_server_move = Vector2.ZERO
			_server_sprint = false
			_server_aiming = false
			_server_crouching = false
		_simulate_movement(delta, _server_move, _server_sprint, _server_crouching, _server_jump_queued)
		_server_jump_queued = false
		_snapshot_send_elapsed += delta
		if _network_age >= RPC_WARMUP_SECONDS and _snapshot_send_elapsed >= 1.0 / SNAPSHOT_SEND_RATE:
			_snapshot_send_elapsed = 0.0
			_send_snapshot_to_admitted_peers()
	else:
		if _is_local_player:
			_send_local_input(delta)
			_simulate_movement(delta, _local_move, _local_sprint, _local_crouching, false)
			_apply_local_correction(delta)
			_update_connection_warning()
		else:
			_interpolate_remote(delta)


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		_local_move = Vector2.ZERO
		_local_sprint = false
		_local_aiming = false
		_local_crouching = false


func set_network_active(active: bool) -> void:
	network_active = active
	_last_server_input_msec = Time.get_ticks_msec()
	_last_snapshot_msec = Time.get_ticks_msec()


func set_competitive_state(out: bool, protected: bool, enabled: bool = true) -> void:
	is_out = out
	spawn_protected = protected and not out
	competition_enabled = enabled
	if out or not enabled:
		_local_move = Vector2.ZERO
		_local_sprint = false
		_local_aiming = false
		_local_crouching = false
		_server_move = Vector2.ZERO
		_server_sprint = false
		_server_aiming = false
		_server_crouching = false
		_server_jump_queued = false
		velocity = Vector3.ZERO
	collision_layer = 0 if out else 2
	collision_mask = 0 if out else 5
	avatar.visible = not out
	marker.visible = _is_local_player and not out and enabled


func apply_authoritative_respawn(new_transform: Transform3D, protected: bool) -> void:
	global_transform = new_transform
	spawn_transform = new_transform
	velocity = Vector3.ZERO
	_snapshot_transform = new_transform
	_snapshot_velocity = Vector3.ZERO
	_has_snapshot = true
	_snapshot_crouching = false
	_local_crouching = false
	_server_crouching = false
	is_crouching = false
	_current_body_height = _standing_height
	_apply_body_height()
	set_competitive_state(false, protected, true)
	if multiplayer.is_server():
		marker.restart_full_ammo()


func server_try_fire() -> bool:
	if not multiplayer.is_server() or not network_active or is_out or not competition_enabled:
		return false
	return marker.try_fire(Vector2(velocity.x, velocity.z).length(), _server_aiming)


func server_try_reload() -> bool:
	if not multiplayer.is_server() or not network_active or is_out or not competition_enabled:
		return false
	return marker.request_reload()


func receive_paintball_hit(
		_world_position: Vector3,
		_normal: Vector3,
		_paint_color: Color,
		_shooter: CollisionObject3D
	) -> bool:
	return multiplayer.is_server() and network_active and competition_enabled and not is_out and not spawn_protected


func _collect_local_input() -> void:
	if not input_enabled or is_out or not competition_enabled \
			or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless"):
		_local_move = Vector2.ZERO
		_local_sprint = false
		_local_aiming = false
		_local_crouching = false
		return
	_local_move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward").limit_length(1.0)
	_local_crouching = Input.is_action_pressed(&"crouch")
	_local_sprint = Input.is_action_pressed(&"sprint") and _local_move.y < 0.0 and not _local_crouching
	_local_aiming = Input.is_action_pressed(&"aim")


func _update_local_camera(delta: float) -> void:
	camera.fov = lerpf(camera.fov, aimed_fov if _local_aiming else normal_fov, clampf(delta * 10.0, 0.0, 1.0))


func _send_local_input(delta: float) -> void:
	if _network_age < RPC_WARMUP_SECONDS:
		return
	_input_send_elapsed += delta
	if _input_send_elapsed >= 1.0 / INPUT_SEND_RATE:
		_input_send_elapsed = 0.0
		_input_sequence += 1
		_submit_input.rpc_id(1, _input_sequence, _local_move, _local_sprint, _local_aiming, _local_crouching, rotation.y, head.rotation.x)
	if input_enabled and Input.is_action_just_pressed(&"jump"):
		_request_jump.rpc_id(1)
	if input_enabled and Input.is_action_just_pressed(&"fire"):
		_request_fire.rpc_id(1, _local_aiming, rotation.y, head.rotation.x)
	if input_enabled and Input.is_action_just_pressed(&"reload"):
		_request_reload.rpc_id(1)


@rpc("any_peer", "call_remote", "unreliable_ordered", 0)
func _submit_input(
		sequence: int,
		move_input: Vector2,
		sprinting: bool,
		aiming: bool,
		crouching: bool,
		requested_yaw: float,
		requested_pitch: float
	) -> void:
	var multiplayer_api: MultiplayerAPI = multiplayer
	if multiplayer_api == null or not multiplayer_api.is_server() or not network_active or is_out or not competition_enabled \
			or multiplayer_api.get_remote_sender_id() != peer_id:
		return
	if sequence <= _last_received_sequence:
		return
	if not move_input.is_finite():
		return
	if not _view_is_finite(requested_yaw, requested_pitch):
		return
	var now := Time.get_ticks_msec()
	if _last_input_packet_msec > 0 and now - _last_input_packet_msec < MIN_INPUT_PACKET_INTERVAL_MSEC:
		return
	_last_received_sequence = sequence
	_last_server_input_msec = now
	_last_input_packet_msec = now
	_server_move = move_input.limit_length(1.0)
	_server_crouching = crouching
	_server_sprint = sprinting and _server_move.y < 0.0 and not _server_crouching
	_server_aiming = aiming
	_apply_validated_view(requested_yaw, requested_pitch)


@rpc("any_peer", "call_remote", "reliable", 1)
func _request_jump() -> void:
	var multiplayer_api: MultiplayerAPI = multiplayer
	if multiplayer_api != null and multiplayer_api.is_server() and network_active and not is_out and competition_enabled \
			and multiplayer_api.get_remote_sender_id() == peer_id:
		_server_jump_queued = true


@rpc("any_peer", "call_remote", "reliable", 1)
func _request_fire(aiming: bool, requested_yaw: float, requested_pitch: float) -> void:
	var multiplayer_api: MultiplayerAPI = multiplayer
	if multiplayer_api == null or not multiplayer_api.is_server() or not network_active or is_out or not competition_enabled \
			or multiplayer_api.get_remote_sender_id() != peer_id:
		return
	if not _view_is_finite(requested_yaw, requested_pitch):
		return
	var now := Time.get_ticks_msec()
	if _last_fire_request_msec > 0 and now - _last_fire_request_msec < MIN_FIRE_REQUEST_INTERVAL_MSEC:
		return
	_last_fire_request_msec = now
	# The click travels reliably on a separate channel from movement. Revalidate
	# its view sample so ordinary packet loss cannot make a fair shot use an old
	# server-facing direction; the server still derives muzzle and trajectory.
	_apply_validated_view(requested_yaw, requested_pitch)
	_server_aiming = aiming
	server_try_fire()


@rpc("any_peer", "call_remote", "reliable", 1)
func _request_reload() -> void:
	var multiplayer_api: MultiplayerAPI = multiplayer
	if multiplayer_api != null and multiplayer_api.is_server() and network_active and not is_out and competition_enabled \
			and multiplayer_api.get_remote_sender_id() == peer_id:
		server_try_reload()


@rpc("authority", "call_remote", "unreliable_ordered", 0)
func _receive_snapshot(
		authoritative_transform: Transform3D,
		authoritative_velocity: Vector3,
		authoritative_pitch: float,
		authoritative_crouching: bool,
		_acknowledged_sequence: int
	) -> void:
	_snapshot_transform = authoritative_transform
	_snapshot_velocity = authoritative_velocity
	_snapshot_pitch = authoritative_pitch
	_snapshot_crouching = authoritative_crouching
	_has_snapshot = true
	_last_snapshot_msec = Time.get_ticks_msec()


func _simulate_movement(
		delta: float,
		move_input: Vector2,
		sprinting: bool,
		crouching: bool,
		jump_requested: bool
	) -> void:
	_update_crouch(delta, crouching)
	var input_direction := (global_basis * Vector3(move_input.x, 0.0, move_input.y)).normalized()
	var desired_speed := crouch_speed if is_crouching else (sprint_speed if sprinting else walk_speed)
	var desired_velocity := input_direction * desired_speed
	var acceleration := ground_acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, desired_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired_velocity.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif jump_requested:
		velocity.y = jump_velocity
	else:
		velocity.y = -0.25
	move_and_slide()
	if global_position.y < -6.0:
		reset_to_spawn()


func _apply_local_correction(delta: float) -> void:
	if not _has_snapshot:
		return
	var error_distance := global_position.distance_to(_snapshot_transform.origin)
	if error_distance > 1.25:
		global_position = _snapshot_transform.origin
		velocity = _snapshot_velocity
	else:
		global_position = global_position.lerp(_snapshot_transform.origin, clampf(delta * 5.0, 0.0, 0.22))
		velocity = velocity.lerp(_snapshot_velocity, clampf(delta * 3.0, 0.0, 0.15))


func _interpolate_remote(delta: float) -> void:
	if not _has_snapshot:
		return
	_update_crouch(delta, _snapshot_crouching)
	global_transform = global_transform.interpolate_with(_snapshot_transform, clampf(delta * 12.0, 0.0, 1.0))
	head.rotation.x = lerp_angle(head.rotation.x, _snapshot_pitch, clampf(delta * 12.0, 0.0, 1.0))
	velocity = _snapshot_velocity


func _update_connection_warning() -> void:
	if _network_age < RPC_WARMUP_SECONDS + 1.0:
		return
	var warning_now := Time.get_ticks_msec() - _last_snapshot_msec > 1500
	if warning_now != _connection_warning_active:
		_connection_warning_active = warning_now
		connection_warning_changed.emit(warning_now)


func _view_is_finite(requested_yaw: float, requested_pitch: float) -> bool:
	return not is_nan(requested_yaw) and not is_inf(requested_yaw) \
		and not is_nan(requested_pitch) and not is_inf(requested_pitch)


func _apply_validated_view(requested_yaw: float, requested_pitch: float) -> void:
	var allowed_yaw_step := 0.7
	rotation.y += clampf(angle_difference(rotation.y, requested_yaw), -allowed_yaw_step, allowed_yaw_step)
	head.rotation.x = clampf(
		requested_pitch,
		deg_to_rad(minimum_pitch_degrees),
		deg_to_rad(maximum_pitch_degrees)
	)


func _send_snapshot_to_admitted_peers() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network == null or not network.has_method(&"get_admitted_remote_peer_ids"):
		return
	var recipients: Array = network.call(&"get_admitted_remote_peer_ids") as Array
	for recipient_variant in recipients:
		var recipient_id := int(recipient_variant)
		_receive_snapshot.rpc_id(
			recipient_id,
			global_transform,
			velocity,
			head.rotation.x,
			is_crouching,
			_last_received_sequence
		)


func _configure_avatar() -> void:
	var jersey_material := jersey_mesh.get_active_material(0)
	if jersey_material != null:
		jersey_material = jersey_material.duplicate() as Material
		if jersey_material is StandardMaterial3D:
			(jersey_material as StandardMaterial3D).albedo_color = player_color
		jersey_mesh.material_override = jersey_material
	for child in avatar.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).layers = 2 if _is_local_player else 1


func _create_name_label() -> void:
	var label := Label3D.new()
	label.name = "PlayerNameLabel"
	label.text = "%s  [%s]" % [display_name, team_name.to_upper()] if team_name in ["Red", "Blue"] else display_name
	label.position = Vector3(0.0, 2.05, 0.0)
	label.font_size = 30
	label.outline_size = 8
	label.pixel_size = 0.007
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.modulate = player_color.lightened(0.28)
	label.visible = not _is_local_player
	avatar.add_child(label)


func _create_portrait_badges() -> void:
	var texture := PaintballFamilyProfile.portrait_texture(portrait_png)
	if texture == null:
		return
	var render_layer := 2 if _is_local_player else 1
	var portrait := Sprite3D.new()
	portrait.name = "FamilyPortrait"
	portrait.texture = texture
	portrait.position = Vector3(-0.43, 2.28, 0.0)
	portrait.pixel_size = 0.0048
	portrait.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	portrait.no_depth_test = false
	portrait.layers = render_layer
	portrait.visible = not _is_local_player
	avatar.add_child(portrait)
	_create_jersey_portrait("FrontPortraitBadge", texture, Vector3(0.0, 1.02, -0.305), PI, render_layer)
	_create_jersey_portrait("BackPortraitBadge", texture, Vector3(0.0, 1.02, 0.305), 0.0, render_layer)


func _create_jersey_portrait(
		badge_name: String,
		texture: Texture2D,
		badge_position: Vector3,
		yaw: float,
		render_layer: int
	) -> void:
	var badge := Sprite3D.new()
	badge.name = badge_name
	badge.texture = texture
	badge.position = badge_position
	badge.rotation.y = yaw
	badge.pixel_size = 0.0032
	badge.layers = render_layer
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	avatar.add_child(badge)


func _create_third_person_marker() -> void:
	var marker_model := MeshInstance3D.new()
	marker_model.name = "RecreationalMarker"
	marker_model.position = Vector3(0.38, 1.03, -0.14)
	marker_model.rotation = Vector3(-0.15, 0.0, 0.0)
	marker_model.layers = 2 if _is_local_player else 1
	marker_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.14, 0.48)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("26374f")
	material.roughness = 0.8
	box.material = material
	marker_model.mesh = box
	avatar.add_child(marker_model)
