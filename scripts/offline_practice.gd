class_name OfflinePracticeGame
extends Node3D
## Phase 1 authority seam. All valid impacts and tag totals pass through this node;
## in Phase 2 the listen server will take over these decisions.

var tag_count: int = 0
var shots_fired: int = 0
var tutorial_active: bool = true

const TUTORIAL_STEPS := [
	["move", "MOVE WITH  [W A S D]", "MOVE WITH  [L STICK]"],
	["look", "LOOK AROUND WITH  [MOUSE]", "LOOK AROUND WITH  [R STICK]"],
	["fire", "LAUNCH A PAINTBALL WITH  [LEFT MOUSE]", "LAUNCH A PAINTBALL WITH  [RT]"],
	["aim", "HOLD  [RIGHT MOUSE]  TO AIM", "HOLD  [LT]  TO AIM"],
	["crouch", "PRESS  [C / CTRL]  TO CROUCH", "PRESS  [B]  TO CROUCH"],
	["reload", "PRESS  [R]  TO REFILL THE HOPPER", "PRESS  [X]  TO REFILL THE HOPPER"],
	["tag", "TAG ONE OF THE COLORFUL TARGETS", "TAG ONE OF THE COLORFUL TARGETS"],
]

var _tutorial_progress: Dictionary = {}
var _tutorial_spawn_position := Vector3.ZERO
var _tutorial_start_yaw: float = 0.0
var _tutorial_skipped: bool = false
var _tutorial_controller_mode: bool = false

@onready var arena: PracticeArena = $PracticeArena
@onready var projectile_pool: PaintballProjectilePool = $ProjectilePool
@onready var splat_pool: PaintSplatPool = $SplatPool
@onready var player: PaintballPlayer = $Player
@onready var hud: PracticeHUD = $PracticeHUD


func _ready() -> void:
	PaintballGraphicsProfile.apply_scene(self)
	player.global_transform = arena.get_player_spawn_transform()
	player.spawn_transform = player.global_transform
	projectile_pool.paintball_impact.connect(_on_paintball_impact)
	player.marker.ammo_changed.connect(hud.set_ammo)
	player.marker.reload_started.connect(_on_reload_started)
	player.marker.reload_finished.connect(_on_reload_finished)
	player.marker.fired.connect(_on_marker_fired)
	player.marker.dry_fired.connect(hud.show_empty_hopper)
	hud.restart_requested.connect(restart_practice)
	hud.quit_requested.connect(_return_to_main_menu)
	player.marker.configure(projectile_pool, player.camera, player, Color("29b6f6"))
	hud.set_tag_total(tag_count, shots_fired)
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null:
		_tutorial_controller_mode = bool(settings.call(&"is_controller_active"))
		if settings.has_signal(&"input_method_changed"):
			settings.input_method_changed.connect(_on_input_method_changed)
	hud.set_controller_mode(_tutorial_controller_mode)
	_start_tutorial()


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed(&"skip_tutorial") and tutorial_active:
		tutorial_active = false
		_tutorial_skipped = true
		hud.hide_tutorial()
		return
	if not tutorial_active:
		return
	if player.global_position.distance_to(_tutorial_spawn_position) >= 1.25:
		_mark_tutorial_action("move")
	if absf(wrapf(player.rotation.y - _tutorial_start_yaw, -PI, PI)) >= 0.12:
		_mark_tutorial_action("look")
	if Input.is_action_pressed(&"aim"):
		_mark_tutorial_action("aim")
	if player.is_crouching:
		_mark_tutorial_action("crouch")


func restart_practice() -> void:
	tag_count = 0
	shots_fired = 0
	projectile_pool.recycle_all()
	splat_pool.clear_all()
	for target_node in get_tree().get_nodes_in_group(&"paint_targets"):
		if target_node is PaintTarget:
			(target_node as PaintTarget).reset_target()
	player.reset_to_spawn()
	player.marker.restart_full_ammo()
	hud.reset_display()
	hud.set_ammo(player.marker.ammo_in_hopper, player.marker.reserve_ammo)
	if not _tutorial_skipped:
		_start_tutorial()


func _on_paintball_impact(
		collider: Object,
		world_position: Vector3,
		normal: Vector3,
		paint_color: Color,
		shooter: CollisionObject3D
	) -> void:
	splat_pool.place_splat(world_position, normal, paint_color)
	var valid_tag := false
	if collider != null and collider.has_method(&"receive_paintball_hit"):
		valid_tag = bool(collider.call(&"receive_paintball_hit", world_position, normal, paint_color, shooter))
	if valid_tag:
		tag_count += 1
		hud.set_tag_total(tag_count, shots_fired)
		hud.show_tag(paint_color)
		_mark_tutorial_action("tag")


func _on_marker_fired() -> void:
	shots_fired += 1
	hud.record_shot(shots_fired, tag_count)
	_mark_tutorial_action("fire")


func _on_reload_started(duration: float) -> void:
	hud.set_reloading(true, duration)
	_mark_tutorial_action("reload")


func _on_reload_finished() -> void:
	hud.set_reloading(false)


func _return_to_main_menu() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method(&"leave_session"):
		network.call(&"leave_session", true, "")
	else:
		get_tree().change_scene_to_file("res://scenes/menus/network_menu.tscn")


func _start_tutorial() -> void:
	tutorial_active = true
	_tutorial_progress.clear()
	_tutorial_spawn_position = player.global_position
	_tutorial_start_yaw = player.rotation.y
	_refresh_tutorial_prompt()


func _mark_tutorial_action(action: String) -> void:
	if not tutorial_active or bool(_tutorial_progress.get(action, false)):
		return
	_tutorial_progress[action] = true
	_refresh_tutorial_prompt()


func _refresh_tutorial_prompt() -> void:
	for index in TUTORIAL_STEPS.size():
		var step: Array = TUTORIAL_STEPS[index]
		if not bool(_tutorial_progress.get(str(step[0]), false)):
			var prompt_index := 2 if _tutorial_controller_mode else 1
			hud.show_tutorial_step(index + 1, TUTORIAL_STEPS.size(), str(step[prompt_index]), _tutorial_controller_mode)
			return
	tutorial_active = false
	hud.show_tutorial_complete()


func _on_input_method_changed(controller_now_active: bool) -> void:
	_tutorial_controller_mode = controller_now_active
	hud.set_controller_mode(controller_now_active)
	if tutorial_active:
		_refresh_tutorial_prompt()
