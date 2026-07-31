class_name PaintballPlayer
extends CharacterBody3D
## Responsive capsule movement and first-person view. Input is intentionally kept
## separate from marker rules so Phase 2 can validate movement on the host.

@export var walk_speed: float = 5.2
@export var sprint_speed: float = 7.4
@export var ground_acceleration: float = 24.0
@export var air_acceleration: float = 7.0
@export var jump_velocity: float = 6.4
@export var minimum_pitch_degrees: float = -82.0
@export var maximum_pitch_degrees: float = 82.0
@export var normal_fov: float = 75.0
@export var aimed_fov: float = 65.0

var spawn_transform: Transform3D
var _pitch: float = 0.0
var _gravity: float = 18.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var marker: PaintballMarker = $Head/Camera3D/PaintballMarker


func _ready() -> void:
	add_to_group(&"local_player")
	spawn_transform = global_transform
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 18.0))
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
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
	var desired_speed := sprint_speed if Input.is_action_pressed(&"sprint") and input_vector.y < 0.0 else walk_speed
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
	camera.fov = lerpf(camera.fov, aimed_fov if aiming else normal_fov, clampf(delta * 10.0, 0.0, 1.0))
	if Input.is_action_just_pressed(&"fire"):
		marker.try_fire(Vector2(velocity.x, velocity.z).length(), aiming)
	if Input.is_action_just_pressed(&"reload"):
		marker.request_reload()
	if global_position.y < -6.0:
		reset_to_spawn()


func reset_to_spawn() -> void:
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation.x = 0.0
	camera.fov = normal_fov


func get_pitch_radians() -> float:
	return _pitch
