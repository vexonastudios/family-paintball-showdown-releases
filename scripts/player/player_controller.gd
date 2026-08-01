class_name PaintballPlayer
extends CharacterBody3D
## Responsive capsule movement and first-person view. Input is intentionally kept
## separate from marker rules so Phase 2 can validate movement on the host.

signal crouch_state_changed(crouching: bool, stand_blocked: bool)

@export var walk_speed: float = 5.2
@export var sprint_speed: float = 7.4
@export var ground_acceleration: float = 24.0
@export var air_acceleration: float = 7.0
@export var jump_velocity: float = 6.4
@export var minimum_pitch_degrees: float = -82.0
@export var maximum_pitch_degrees: float = 82.0
@export var normal_fov: float = 75.0
@export var aimed_fov: float = 65.0
@export var sprint_fov: float = 79.0
@export var crouch_speed: float = 3.2
@export_range(0.55, 0.8, 0.01) var crouch_height_ratio: float = 0.64

var spawn_transform: Transform3D
var height_cm: int = PaintballFamilyProfile.DEFAULT_HEIGHT_CM
var family_heights_enabled: bool = true
var portrait_png: PackedByteArray = PackedByteArray()
var is_crouching: bool = false
var _pitch: float = 0.0
var _gravity: float = 18.0
var _standing_height: float = PaintballFamilyProfile.BASE_GAMEPLAY_HEIGHT
var _crouching_height: float = PaintballFamilyProfile.BASE_GAMEPLAY_HEIGHT * 0.64
var _current_body_height: float = PaintballFamilyProfile.BASE_GAMEPLAY_HEIGHT
var _body_radius: float = 0.38
var _profile_scale: float = 1.0
var _collision_shape_ready: bool = false
var _family_profile_explicit: bool = false
var _crouch_toggle_active: bool = false
var _stand_blocked: bool = false

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var marker: PaintballMarker = $Head/Camera3D/PaintballMarker
@onready var avatar: PaintballAvatarVisual = $Avatar
@onready var body_collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group(&"local_player")
	spawn_transform = global_transform
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 18.0))
	if not _family_profile_explicit:
		_load_local_family_profile()
	_apply_family_profile_dimensions(true)
	_initialize_presentation(Color("29b6f6"), height_cm, true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_look_delta((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func apply_look_delta(relative: Vector2) -> void:
	var sensitivity := 0.0022
	var invert_y := false
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null:
		sensitivity = float(settings.get("mouse_sensitivity"))
		invert_y = bool(settings.get("invert_y"))
	rotate_y(-relative.x * sensitivity)
	var y_direction := -1.0 if not invert_y else 1.0
	_pitch += relative.y * sensitivity * y_direction
	_pitch = clampf(_pitch, deg_to_rad(minimum_pitch_degrees), deg_to_rad(maximum_pitch_degrees))
	head.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	var input_vector := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var input_direction := (global_basis * Vector3(input_vector.x, 0.0, input_vector.y)).normalized()
	_update_crouch(delta, _wants_crouch())
	var sprinting := Input.is_action_pressed(&"sprint") and input_vector.y < 0.0 and not is_crouching
	var desired_speed := crouch_speed if is_crouching else (sprint_speed if sprinting else walk_speed)
	var desired_velocity := input_direction * desired_speed
	var acceleration := ground_acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, desired_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired_velocity.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = jump_velocity
	else:
		velocity.y = -0.25
	move_and_slide()
	var aiming := Input.is_action_pressed(&"aim")
	camera.fov = lerpf(camera.fov, _camera_fov_target(aiming, sprinting), clampf(delta * 9.0, 0.0, 1.0))
	if Input.is_action_just_pressed(&"fire"):
		marker.try_fire(Vector2(velocity.x, velocity.z).length(), aiming)
	if Input.is_action_just_pressed(&"reload"):
		marker.request_reload()
	_update_presentation(sprinting, aiming, marker.is_reloading)
	if global_position.y < -6.0:
		reset_to_spawn()


func reset_to_spawn() -> void:
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation.x = 0.0
	camera.fov = normal_fov
	is_crouching = false
	_crouch_toggle_active = false
	_stand_blocked = false
	_current_body_height = _standing_height
	_apply_body_height()
	crouch_state_changed.emit(false, false)
	avatar.set_out(false)
	_update_presentation(false, false, false)


func get_pitch_radians() -> float:
	return _pitch


func get_current_eye_height() -> float:
	return head.position.y if is_instance_valid(head) else 1.45


func _initialize_presentation(team_color: Color, style_seed: int, local_player: bool) -> void:
	var portrait_texture := PaintballFamilyProfile.portrait_texture(portrait_png)
	avatar.configure(team_color, style_seed, local_player, portrait_texture)
	if not marker.presentation_fired.is_connected(avatar.play_fire):
		marker.presentation_fired.connect(avatar.play_fire)


func _update_presentation(sprinting: bool, aiming: bool, reloading: bool) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	avatar.update_presentation(
		horizontal_speed,
		is_on_floor(),
		velocity.y,
		is_crouching,
		sprinting,
		aiming,
		reloading
	)
	var relative_velocity := global_basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var presentation_move := Vector2(relative_velocity.x, relative_velocity.z)
	if presentation_move.length_squared() > 0.0001:
		presentation_move = presentation_move.normalized()
	marker.set_view_state(
		horizontal_speed,
		aiming,
		is_crouching,
		presentation_move,
		is_on_floor(),
		velocity.y
	)
	marker.set_reload_presentation(reloading, marker.reload_duration)


func _camera_fov_target(aiming: bool, sprinting: bool) -> float:
	if aiming:
		return aimed_fov
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("reduce_motion")):
		return normal_fov
	return sprint_fov if sprinting else normal_fov


func configure_family_profile(
		requested_height_cm: Variant,
		heights_enabled: bool,
		requested_portrait: Variant = PackedByteArray()
	) -> void:
	height_cm = PaintballFamilyProfile.sanitize_height_cm(requested_height_cm)
	family_heights_enabled = heights_enabled
	portrait_png = PaintballFamilyProfile.sanitize_portrait_bytes(requested_portrait)
	_family_profile_explicit = true
	if is_node_ready():
		_apply_family_profile_dimensions(true)


func _load_local_family_profile() -> void:
	var save_data := get_node_or_null("/root/SaveDataManager")
	if save_data == null:
		return
	if _has_property(save_data, &"player_height_cm"):
		height_cm = PaintballFamilyProfile.sanitize_height_cm(save_data.get("player_height_cm"))
	if save_data.has_method(&"get_portrait_bytes"):
		portrait_png = PaintballFamilyProfile.sanitize_portrait_bytes(save_data.call(&"get_portrait_bytes"))


func _apply_family_profile_dimensions(immediate: bool = false) -> void:
	_standing_height = PaintballFamilyProfile.gameplay_height(height_cm, family_heights_enabled)
	_crouching_height = maxf(_standing_height * crouch_height_ratio, 0.88)
	_profile_scale = _standing_height / PaintballFamilyProfile.BASE_GAMEPLAY_HEIGHT
	_body_radius = 0.38 * lerpf(0.9, 1.04, inverse_lerp(
		PaintballFamilyProfile.MIN_GAMEPLAY_HEIGHT,
		PaintballFamilyProfile.MAX_GAMEPLAY_HEIGHT,
		_standing_height
	))
	if not _collision_shape_ready and body_collision.shape is CapsuleShape3D:
		body_collision.shape = body_collision.shape.duplicate()
		_collision_shape_ready = true
	if immediate:
		_current_body_height = _crouching_height if is_crouching else _standing_height
	_apply_body_height()


func _update_crouch(delta: float, wants_crouch: bool) -> void:
	var should_crouch := wants_crouch
	var stand_blocked := not wants_crouch and is_crouching and not _can_stand()
	if stand_blocked:
		should_crouch = true
	var state_changed := should_crouch != is_crouching or stand_blocked != _stand_blocked
	is_crouching = should_crouch
	_stand_blocked = stand_blocked
	var target_height := _crouching_height if is_crouching else _standing_height
	_current_body_height = move_toward(_current_body_height, target_height, delta * 6.5)
	_apply_body_height()
	if state_changed:
		crouch_state_changed.emit(is_crouching, _stand_blocked)


func _wants_crouch() -> bool:
	var settings := get_node_or_null("/root/SettingsManager")
	var use_toggle := settings != null and bool(settings.get("toggle_crouch"))
	if not use_toggle:
		_crouch_toggle_active = Input.is_action_pressed(&"crouch")
		return _crouch_toggle_active
	if Input.is_action_just_pressed(&"crouch"):
		_crouch_toggle_active = not _crouch_toggle_active
	return _crouch_toggle_active


func _apply_body_height() -> void:
	if not is_instance_valid(body_collision) or not body_collision.shape is CapsuleShape3D:
		return
	var capsule := body_collision.shape as CapsuleShape3D
	capsule.radius = minf(_body_radius, _current_body_height * 0.45)
	capsule.height = maxf(_current_body_height, capsule.radius * 2.0)
	body_collision.position.y = _current_body_height * 0.5 + 0.025
	var eye_height := minf(_standing_height * (1.55 / 1.75), _current_body_height - 0.16)
	head.position.y = maxf(0.62, eye_height)
	# The animated rig owns the crouching pose; family height remains one uniform
	# visual scale so crouching never squashes heads, portraits, or equipment.
	avatar.scale = Vector3.ONE * _profile_scale


func _can_stand() -> bool:
	if not is_inside_tree() or body_collision.disabled:
		return true
	var proposed := CapsuleShape3D.new()
	proposed.radius = _body_radius
	proposed.height = _standing_height
	# Anchor the proposed standing capsule to the actual bottom of the current
	# crouched capsule. The old body-origin approximation left only 1 cm beneath
	# the query; its 1.5 cm safety margin therefore detected the floor itself and
	# rejected every second-C stand request.
	var current_foot_y := body_collision.global_position.y - _current_body_height * 0.5
	var proposed_center := Vector3(
		global_position.x,
		current_foot_y + _standing_height * 0.5 + 0.035,
		global_position.z
	)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = proposed
	query.transform = Transform3D(Basis.IDENTITY, proposed_center)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.margin = 0.015
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _has_property(source: Object, property_name: StringName) -> bool:
	for property in source.get_property_list():
		if StringName(property.get("name", "")) == property_name:
			return true
	return false
