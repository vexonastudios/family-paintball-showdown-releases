class_name PaintballMarker
extends Node3D
## Phase 1 marker logic. It owns ammo/reload/fire-rate rules and asks the shared
## projectile pool to launch; it never decides whether an impact earns a tag.

signal ammo_changed(current: int, reserve: int)
signal reload_started(duration: float)
signal reload_finished
signal fired
signal dry_fired(reserve_remaining: int)
signal shot_launched(origin: Vector3, direction: Vector3, paint_color: Color)
signal presentation_fired

@export_range(1, 100, 1) var hopper_capacity: int = 12
@export_range(0, 500, 1) var starting_reserve: int = 48
@export_range(0.08, 1.0, 0.01) var minimum_fire_interval: float = 0.18
@export_range(0.2, 5.0, 0.05) var reload_duration: float = 1.35
@export_range(0.0, 5.0, 0.05) var standing_spread_degrees: float = 0.38
@export_range(0.0, 7.0, 0.05) var moving_spread_degrees: float = 1.15
@export_range(0.0, 3.0, 0.05) var aimed_spread_degrees: float = 0.16

var ammo_in_hopper: int = 0
var reserve_ammo: int = 0
var is_reloading: bool = false
var paint_color: Color = Color("29b6f6")

var _projectile_pool: PaintballProjectilePool = null
var _view_camera: Camera3D = null
var _shooter: CollisionObject3D = null
var _next_allowed_fire_msec: int = 0
var _random := RandomNumberGenerator.new()
var _rest_position: Vector3
var _rest_rotation: Vector3
var _view_speed: float = 0.0
var _view_aiming: bool = false
var _view_crouching: bool = false
var _view_move_input: Vector2 = Vector2.ZERO
var _view_grounded: bool = true
var _view_vertical_speed: float = 0.0
var _view_state_initialized: bool = false
var _aim_blend: float = 0.0
var _sprint_blend: float = 0.0
var _crouch_blend: float = 0.0
var _airborne_blend: float = 0.0
var _landing_offset: float = 0.0
var _jump_offset: float = 0.0
var _recoil_strength: float = 0.0
var _sway_time: float = 0.0
var _presentation_reloading: bool = false
var _presentation_reload_elapsed: float = 0.0
var _presentation_reload_duration: float = 1.35
var _base_hopper_capacity: int = 12
var _base_fire_interval: float = 0.18
var _base_reload_duration: float = 1.35
var _rapid_marker_active: bool = false

@onready var muzzle: Marker3D = $Muzzle
@onready var paint_puff: MeshInstance3D = $Muzzle/PaintPuff
@onready var puff_timer: Timer = $PuffTimer
@onready var reload_timer: Timer = $ReloadTimer
@onready var action_audio: AudioStreamPlayer = $ActionAudio
@onready var hopper_lid: MeshInstance3D = $HopperLid
@onready var hopper: MeshInstance3D = $Hopper
@onready var trigger: MeshInstance3D = $Trigger
@onready var right_forearm: MeshInstance3D = $RightForearm
@onready var left_forearm: MeshInstance3D = $LeftForearm


func _ready() -> void:
	_random.randomize()
	_rest_position = position
	_rest_rotation = rotation
	_base_hopper_capacity = hopper_capacity
	_base_fire_interval = minimum_fire_interval
	_base_reload_duration = reload_duration
	ammo_in_hopper = hopper_capacity
	reserve_ammo = starting_reserve
	paint_puff.visible = false
	reload_timer.timeout.connect(_on_reload_timer_timeout)
	puff_timer.timeout.connect(_on_puff_timer_timeout)
	_align_forearm(right_forearm, Vector3(0.34, -0.58, 0.34), Vector3(0.055, -0.19, 0.055))
	_align_forearm(left_forearm, Vector3(-0.37, -0.58, 0.18), Vector3(-0.075, -0.145, -0.245))


func _process(delta: float) -> void:
	var motion_scale := 1.0
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("reduce_motion")):
		motion_scale = 0.18
	_sway_time += delta * (2.0 + minf(_view_speed, 8.0) * 0.45)
	_recoil_strength = move_toward(_recoil_strength, 0.0, delta * 7.5)
	_aim_blend = lerpf(_aim_blend, 1.0 if _view_aiming else 0.0, clampf(delta * 11.0, 0.0, 1.0))
	var sprinting := _view_speed > 6.2 and not _view_aiming and not _presentation_reloading
	_sprint_blend = lerpf(_sprint_blend, 1.0 if sprinting else 0.0, clampf(delta * 8.5, 0.0, 1.0))
	_crouch_blend = lerpf(_crouch_blend, 1.0 if _view_crouching else 0.0, clampf(delta * 10.0, 0.0, 1.0))
	_airborne_blend = lerpf(_airborne_blend, 0.0 if _view_grounded else 1.0, clampf(delta * 7.0, 0.0, 1.0))
	_landing_offset = move_toward(_landing_offset, 0.0, delta * 0.28)
	_jump_offset = move_toward(_jump_offset, 0.0, delta * 0.18)
	var movement_amount := clampf(_view_speed / 7.4, 0.0, 1.0) * motion_scale * lerpf(1.0, 0.28, _aim_blend)
	var bob := Vector3(
		sin(_sway_time * 1.85) * 0.012 * movement_amount,
		absf(cos(_sway_time * 3.7)) * 0.009 * movement_amount,
		0.0
	)
	var aim_position := Vector3(0.035, -0.19, -0.64)
	var target_position := _rest_position.lerp(aim_position, _aim_blend * 0.88)
	target_position.y -= 0.026 * _crouch_blend * motion_scale
	var target_rotation := _rest_rotation
	target_position += Vector3(0.085, -0.11, 0.055) * _sprint_blend * motion_scale
	target_rotation += Vector3(-0.08, 0.12, 0.2) * _sprint_blend * motion_scale
	var strafe_amount := clampf(_view_move_input.x, -1.0, 1.0) * movement_amount
	target_position.x += strafe_amount * 0.018
	target_rotation.y -= strafe_amount * 0.018
	target_rotation.z -= strafe_amount * 0.047
	target_position += Vector3(0.0, -0.022, 0.025) * _airborne_blend * motion_scale
	target_position.y += (_landing_offset + _jump_offset) * motion_scale
	target_rotation.x -= _landing_offset * 0.85 * motion_scale
	target_rotation.z += _jump_offset * 0.35 * motion_scale
	var reload_arc := 0.0
	if _presentation_reloading:
		_presentation_reload_elapsed = minf(
			_presentation_reload_elapsed + delta,
			_presentation_reload_duration
		)
		var reload_phase := _presentation_reload_elapsed / maxf(_presentation_reload_duration, 0.01)
		reload_arc = sin(reload_phase * PI)
		target_position += Vector3(0.06, -0.17, 0.08) * reload_arc * lerpf(0.4, 1.0, motion_scale)
		target_rotation += Vector3(0.18, -0.12, 0.72) * reload_arc * lerpf(0.4, 1.0, motion_scale)
	target_position += bob
	target_position.z += _recoil_strength * 0.085 * lerpf(0.45, 1.0, motion_scale)
	target_rotation.x += _recoil_strength * 0.12 * lerpf(0.45, 1.0, motion_scale)
	position = position.lerp(target_position, clampf(delta * 17.0, 0.0, 1.0))
	rotation = rotation.lerp(target_rotation, clampf(delta * 19.0, 0.0, 1.0))
	hopper_lid.rotation.x = lerpf(hopper_lid.rotation.x, -1.15 * reload_arc, clampf(delta * 18.0, 0.0, 1.0))
	trigger.position.z = lerpf(trigger.position.z, 0.012 if _recoil_strength > 0.35 else -0.035, clampf(delta * 24.0, 0.0, 1.0))
	if paint_puff.visible:
		paint_puff.scale = paint_puff.scale.lerp(Vector3.ONE * 0.18, clampf(delta * 24.0, 0.0, 1.0))


func configure(
		projectile_pool: PaintballProjectilePool,
		view_camera: Camera3D,
		shooter_body: CollisionObject3D,
		selected_paint_color: Color
	) -> void:
	_projectile_pool = projectile_pool
	_view_camera = view_camera
	_shooter = shooter_body
	paint_color = selected_paint_color
	var puff_material := paint_puff.material_override as StandardMaterial3D
	if puff_material != null:
		puff_material.albedo_color = paint_color
	emit_ammo_state()


func set_viewmodel_team_color(team_color: Color) -> void:
	# First-person arms must agree with the authoritative team assignment. Keep
	# the gloves neutral while tinting the sleeves and marker's accent hardware.
	var sleeve_material := StandardMaterial3D.new()
	sleeve_material.albedo_color = team_color.darkened(0.12)
	sleeve_material.metallic = 0.02
	sleeve_material.roughness = 0.76
	right_forearm.material_override = sleeve_material
	left_forearm.material_override = sleeve_material

	var accent_material := StandardMaterial3D.new()
	accent_material.albedo_color = team_color.lightened(0.06)
	accent_material.metallic = 0.08
	accent_material.roughness = 0.48
	for node_name in [&"Hopper", &"TopRail", &"RearSight", &"FrontSight", &"BarrelTip", &"Trigger"]:
		var accent_mesh := get_node_or_null(NodePath(node_name)) as MeshInstance3D
		if accent_mesh != null:
			accent_mesh.material_override = accent_material


func try_fire(horizontal_speed: float, aiming: bool) -> bool:
	if is_reloading or _projectile_pool == null or _view_camera == null or _shooter == null:
		return false
	var now := Time.get_ticks_msec()
	if now < _next_allowed_fire_msec:
		return false
	if ammo_in_hopper <= 0:
		_next_allowed_fire_msec = now + 180
		_recoil_strength = maxf(_recoil_strength, 0.18)
		action_audio.stream = FriendlyAudio.empty_boop()
		action_audio.pitch_scale = _random.randf_range(0.96, 1.04)
		action_audio.play()
		dry_fired.emit(reserve_ammo)
		return false
	var spread := standing_spread_degrees
	if horizontal_speed > 0.8:
		spread = moving_spread_degrees
	if aiming:
		spread = aimed_spread_degrees
	var view_forward := -_view_camera.global_basis.z
	var view_right := _view_camera.global_basis.x
	var view_up := _view_camera.global_basis.y
	var spread_tangent := tan(deg_to_rad(spread))
	var aim_direction := (
		view_forward
		+ view_right * _random.randf_range(-spread_tangent, spread_tangent)
		+ view_up * _random.randf_range(-spread_tangent, spread_tangent)
	).normalized()
	var aim_point := _view_camera.global_position + aim_direction * 100.0
	var excluded_rids: Array[RID] = [_shooter.get_rid()]
	var aim_query := PhysicsRayQueryParameters3D.create(
		_view_camera.global_position,
		aim_point,
		7,
		excluded_rids
	)
	aim_query.collide_with_areas = false
	aim_query.hit_from_inside = true
	var aim_hit := _view_camera.get_world_3d().direct_space_state.intersect_ray(aim_query)
	if not aim_hit.is_empty():
		aim_point = aim_hit["position"] as Vector3
	# Compensate the visual muzzle offset and the expected drop so a valid still,
	# aimed shot converges on the crosshair at ordinary arena ranges.
	var estimated_flight_time := muzzle.global_position.distance_to(aim_point) / maxf(_projectile_pool.projectile_speed, 0.1)
	aim_point += Vector3.UP * 0.5 * _projectile_pool.projectile_gravity_strength * estimated_flight_time * estimated_flight_time
	var launch_direction := (aim_point - muzzle.global_position).normalized()
	if not _projectile_pool.launch(muzzle.global_position, launch_direction, paint_color, _shooter):
		return false
	ammo_in_hopper -= 1
	_next_allowed_fire_msec = now + int(minimum_fire_interval * 1000.0)
	paint_puff.visible = true
	paint_puff.scale = Vector3.ONE * 0.65
	puff_timer.start()
	action_audio.stream = FriendlyAudio.paint_pop()
	action_audio.pitch_scale = _random.randf_range(0.94, 1.07)
	action_audio.play()
	ammo_changed.emit(ammo_in_hopper, reserve_ammo)
	fired.emit()
	presentation_fired.emit()
	_recoil_strength = 1.0
	shot_launched.emit(muzzle.global_position, launch_direction, paint_color)
	return true


func request_reload() -> bool:
	if is_reloading or ammo_in_hopper >= hopper_capacity or reserve_ammo <= 0:
		return false
	is_reloading = true
	set_reload_presentation(true, reload_duration)
	reload_timer.wait_time = reload_duration
	reload_timer.start()
	action_audio.stream = FriendlyAudio.reload_open()
	action_audio.pitch_scale = _random.randf_range(0.97, 1.03)
	action_audio.play()
	reload_started.emit(reload_duration)
	return true


func restart_full_ammo() -> void:
	reload_timer.stop()
	is_reloading = false
	set_reload_presentation(false)
	ammo_in_hopper = hopper_capacity
	reserve_ammo = starting_reserve
	_next_allowed_fire_msec = 0
	emit_ammo_state()
	reload_finished.emit()


func grant_quick_fill(bonus_reserve: int = 12) -> void:
	## Pickups may refill immediately, but ordinary reloads and ammo ownership
	## remain unchanged. The modest reserve bonus keeps the station useful in
	## finite-paint matches without eliminating supply pressure.
	reload_timer.stop()
	is_reloading = false
	set_reload_presentation(false)
	ammo_in_hopper = hopper_capacity
	reserve_ammo = mini(reserve_ammo + maxi(0, bonus_reserve), starting_reserve + 24)
	_next_allowed_fire_msec = 0
	emit_ammo_state()
	reload_finished.emit()


func set_rapid_marker_active(active: bool) -> void:
	if _rapid_marker_active == active:
		return
	_rapid_marker_active = active
	hopper_capacity = 20 if active else _base_hopper_capacity
	minimum_fire_interval = 0.10 if active else _base_fire_interval
	reload_duration = 0.82 if active else _base_reload_duration
	if active:
		ammo_in_hopper = hopper_capacity
		_next_allowed_fire_msec = 0
		var rapid_material := StandardMaterial3D.new()
		rapid_material.albedo_color = Color("ffb84d")
		rapid_material.emission_enabled = true
		rapid_material.emission = Color("ff9f36") * 0.72
		rapid_material.emission_energy_multiplier = 1.1
		rapid_material.metallic = 0.12
		rapid_material.roughness = 0.38
		hopper.material_override = rapid_material
	else:
		hopper.material_override = null
	emit_ammo_state()


func is_rapid_marker_active() -> bool:
	return _rapid_marker_active


func emit_ammo_state() -> void:
	ammo_changed.emit(ammo_in_hopper, reserve_ammo)


func set_view_state(
		horizontal_speed: float,
		aiming: bool,
		crouching: bool,
		move_input: Vector2 = Vector2.ZERO,
		grounded: bool = true,
		vertical_speed: float = 0.0
	) -> void:
	if _view_state_initialized:
		if _view_grounded and not grounded and vertical_speed > 0.35:
			_jump_offset = maxf(_jump_offset, 0.024)
		elif not _view_grounded and grounded:
			var landing_strength := clampf(absf(_view_vertical_speed) / 7.5, 0.35, 1.0)
			_landing_offset = minf(_landing_offset, -lerpf(0.028, 0.062, landing_strength))
	_view_state_initialized = true
	_view_speed = maxf(0.0, horizontal_speed)
	_view_aiming = aiming
	_view_crouching = crouching
	_view_move_input = move_input.limit_length(1.0)
	_view_grounded = grounded
	_view_vertical_speed = vertical_speed


func get_motion_presentation_state() -> Dictionary:
	return {
		"aim_blend": _aim_blend,
		"sprint_blend": _sprint_blend,
		"crouch_blend": _crouch_blend,
		"airborne_blend": _airborne_blend,
		"landing_offset": _landing_offset,
		"strafe_input": _view_move_input.x,
	}


func get_crosshair_state() -> Dictionary:
	var spread := 0.28 + clampf(_view_speed / 7.4, 0.0, 1.0) * 0.72
	if _view_aiming:
		spread = 0.0
	if _presentation_reloading:
		spread = 1.0
	return {
		"spread": spread,
		"aiming": _view_aiming,
		"reloading": _presentation_reloading,
		"sprinting": _view_speed > 6.2 and not _view_aiming,
	}


func set_reload_presentation(reloading: bool, duration: float = 1.35) -> void:
	if reloading == _presentation_reloading:
		return
	_presentation_reloading = reloading
	if reloading:
		_presentation_reload_elapsed = 0.0
		_presentation_reload_duration = maxf(0.2, duration)
	else:
		_presentation_reload_elapsed = _presentation_reload_duration


func play_remote_fire_effect(remote_paint_color: Color) -> void:
	var puff_material := paint_puff.material_override as StandardMaterial3D
	if puff_material != null:
		puff_material.albedo_color = remote_paint_color
	paint_puff.visible = true
	paint_puff.scale = Vector3.ONE * 0.65
	puff_timer.start()
	action_audio.stream = FriendlyAudio.paint_pop()
	action_audio.pitch_scale = _random.randf_range(0.94, 1.07)
	action_audio.play()
	_recoil_strength = 1.0
	presentation_fired.emit()


func _on_reload_timer_timeout() -> void:
	var needed := hopper_capacity - ammo_in_hopper
	var transferred := mini(needed, reserve_ammo)
	ammo_in_hopper += transferred
	reserve_ammo -= transferred
	is_reloading = false
	set_reload_presentation(false)
	action_audio.stream = FriendlyAudio.reload_close()
	action_audio.pitch_scale = _random.randf_range(0.97, 1.03)
	action_audio.play()
	ammo_changed.emit(ammo_in_hopper, reserve_ammo)
	reload_finished.emit()


func _on_puff_timer_timeout() -> void:
	paint_puff.visible = false


func _align_forearm(arm: MeshInstance3D, shoulder: Vector3, hand: Vector3) -> void:
	var direction := (hand - shoulder).normalized()
	var side := Vector3.UP.cross(direction)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var forward := side.cross(direction).normalized()
	arm.position = (shoulder + hand) * 0.5
	arm.basis = Basis(side, direction, forward).scaled(Vector3(1.0, shoulder.distance_to(hand) / 0.46, 1.0))
