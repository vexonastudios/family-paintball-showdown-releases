class_name PaintballProjectile
extends Node3D
## Lightweight visible projectile. Collision uses a swept ray every physics tick so
## fast paintballs cannot skip through thin practice targets.

signal impacted(projectile: PaintballProjectile, collider: Object, world_position: Vector3, normal: Vector3, paint_color: Color, shooter: CollisionObject3D)
signal lifetime_finished(projectile: PaintballProjectile)

@export var gravity_strength: float = 4.8
@export var maximum_lifetime: float = 3.2
@export_flags_3d_physics var collision_mask: int = 7

var is_active: bool = false
var launched_at_msec: int = 0
var velocity: Vector3 = Vector3.ZERO
var paint_color: Color = Color.DEEP_SKY_BLUE
var shooter: CollisionObject3D = null
var _age: float = 0.0

@onready var ball_mesh: MeshInstance3D = $BallMesh


func _ready() -> void:
	var shared_material := ball_mesh.material_override
	if shared_material != null:
		ball_mesh.material_override = shared_material.duplicate() as Material
	set_physics_process(false)
	visible = false


func launch(origin: Vector3, direction: Vector3, speed: float, color: Color, source: CollisionObject3D) -> void:
	global_position = origin
	velocity = direction.normalized() * speed
	paint_color = color
	shooter = source
	_age = 0.0
	launched_at_msec = Time.get_ticks_msec()
	is_active = true
	visible = true
	var material := ball_mesh.material_override as StandardMaterial3D
	if material != null:
		material.albedo_color = paint_color
	set_physics_process(true)


func recycle() -> void:
	is_active = false
	visible = false
	velocity = Vector3.ZERO
	shooter = null
	global_position = Vector3(0.0, -1000.0, 0.0)
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not is_active:
		return
	_age += delta
	if _age >= maximum_lifetime:
		lifetime_finished.emit(self)
		return
	var start := global_position
	velocity += Vector3.DOWN * gravity_strength * delta
	var destination := start + velocity * delta
	var excluded_rids: Array[RID] = []
	if is_instance_valid(shooter):
		excluded_rids.append(shooter.get_rid())
	var query := PhysicsRayQueryParameters3D.create(start, destination, collision_mask, excluded_rids)
	query.collide_with_areas = false
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"] as Vector3
		set_physics_process(false)
		is_active = false
		impacted.emit(
			self,
			hit["collider"] as Object,
			hit["position"] as Vector3,
			hit["normal"] as Vector3,
			paint_color,
			shooter
		)
		return
	global_position = destination
	rotate_object_local(Vector3.RIGHT, velocity.length() * delta * 0.06)
