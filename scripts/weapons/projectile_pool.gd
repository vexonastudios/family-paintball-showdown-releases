class_name PaintballProjectilePool
extends Node3D
## Fixed-size projectile pool. Reusing the oldest active item makes the node count
## strictly bounded even during long practice sessions.

signal paintball_impact(collider: Object, world_position: Vector3, normal: Vector3, paint_color: Color, shooter: CollisionObject3D)

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/weapons/paintball_projectile.tscn")

@export_range(8, 256, 1) var pool_size: int = 40
@export var projectile_speed: float = 34.0
@export var projectile_gravity_strength: float = 4.8
@export var auto_initialize: bool = true
@export var recycle_oldest_when_full: bool = true

var _projectiles: Array[PaintballProjectile] = []


func _ready() -> void:
	if auto_initialize:
		initialize_pool()


func initialize_pool(requested_size: int = -1) -> void:
	if not _projectiles.is_empty():
		return
	if requested_size > 0:
		pool_size = requested_size
	for index in pool_size:
		var projectile := PROJECTILE_SCENE.instantiate() as PaintballProjectile
		projectile.name = "Paintball_%02d" % index
		projectile.gravity_strength = projectile_gravity_strength
		add_child(projectile)
		projectile.impacted.connect(_on_projectile_impacted)
		projectile.lifetime_finished.connect(_on_projectile_lifetime_finished)
		_projectiles.append(projectile)


func launch(origin: Vector3, direction: Vector3, paint_color: Color, shooter: CollisionObject3D) -> bool:
	var projectile := _find_available_projectile()
	if projectile == null:
		return false
	projectile.launch(origin, direction, projectile_speed, paint_color, shooter)
	return true


func recycle_all() -> void:
	for projectile in _projectiles:
		projectile.recycle()


func recycle_for_shooter(shooter_body: CollisionObject3D) -> void:
	if shooter_body == null:
		return
	for projectile in _projectiles:
		if projectile.is_active and projectile.shooter == shooter_body:
			projectile.recycle()


func get_active_count() -> int:
	var active_count := 0
	for projectile in _projectiles:
		if projectile.is_active:
			active_count += 1
	return active_count


func get_pool_size() -> int:
	return _projectiles.size()


func _find_available_projectile() -> PaintballProjectile:
	for projectile in _projectiles:
		if not projectile.is_active:
			return projectile
	if not recycle_oldest_when_full:
		return null
	var oldest: PaintballProjectile = null
	for projectile in _projectiles:
		if oldest == null or projectile.launched_at_msec < oldest.launched_at_msec:
			oldest = projectile
	if oldest != null:
		oldest.recycle()
	return oldest


func _on_projectile_impacted(
		projectile: PaintballProjectile,
		collider: Object,
		world_position: Vector3,
		normal: Vector3,
		paint_color: Color,
		shooter: CollisionObject3D
	) -> void:
	paintball_impact.emit(collider, world_position, normal, paint_color, shooter)
	projectile.recycle()


func _on_projectile_lifetime_finished(projectile: PaintballProjectile) -> void:
	projectile.recycle()
