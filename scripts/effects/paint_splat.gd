class_name PaintSplat
extends Node3D
## Compatibility-renderer splat: a tiny alpha-textured mesh rather than a Decal.

@export var visible_lifetime: float = 22.0
@export var fade_duration: float = 3.0

const IMPACT_BLOOM_DURATION := 0.14
const SPLAT_SETTLE_DURATION := 0.11

var is_active: bool = false
var activated_at_msec: int = 0
var _age: float = 0.0
var _paint_color: Color = Color.WHITE
var _material: StandardMaterial3D
var _bloom_material: StandardMaterial3D
var _settled_scale: float = 1.0

@onready var mesh_instance: MeshInstance3D = $SplatMesh
@onready var impact_bloom: MeshInstance3D = $ImpactBloom


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_texture = load("res://assets/textures/paint_splat.svg") as Texture2D
	_material.render_priority = 1
	mesh_instance.material_override = _material
	_bloom_material = StandardMaterial3D.new()
	_bloom_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bloom_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bloom_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bloom_material.albedo_texture = _material.albedo_texture
	_bloom_material.emission_enabled = true
	_bloom_material.emission_texture = _material.albedo_texture
	_bloom_material.render_priority = 2
	impact_bloom.material_override = _bloom_material
	deactivate()


func activate(world_position: Vector3, surface_normal: Vector3, color: Color) -> void:
	var safe_normal := surface_normal.normalized()
	if safe_normal.is_zero_approx():
		safe_normal = Vector3.UP
	var orientation_up := Vector3.UP
	if absf(safe_normal.dot(Vector3.UP)) > 0.96:
		orientation_up = Vector3.RIGHT
	var oriented_basis := Basis.looking_at(-safe_normal, orientation_up)
	global_transform = Transform3D(oriented_basis, world_position + safe_normal * 0.012)
	rotate_object_local(Vector3.FORWARD, randf_range(0.0, TAU))
	_settled_scale = randf_range(0.72, 1.18)
	scale = Vector3.ONE * (_settled_scale * 0.68)
	_paint_color = color
	_material.albedo_color = _paint_color
	_bloom_material.albedo_color = Color(_paint_color, 0.34)
	_bloom_material.emission = _paint_color.lightened(0.12)
	_bloom_material.emission_energy_multiplier = 0.55
	impact_bloom.scale = Vector3.ONE
	impact_bloom.visible = true
	_age = 0.0
	activated_at_msec = Time.get_ticks_msec()
	is_active = true
	visible = true
	set_process(true)


func deactivate() -> void:
	is_active = false
	visible = false
	impact_bloom.visible = false
	_age = 0.0
	global_position = Vector3(0.0, -1000.0, 0.0)
	set_process(false)


func _process(delta: float) -> void:
	if not is_active:
		return
	_age += delta
	if _age < SPLAT_SETTLE_DURATION:
		var settle_progress := clampf(_age / SPLAT_SETTLE_DURATION, 0.0, 1.0)
		var settle_ease := 1.0 - pow(1.0 - settle_progress, 3.0)
		scale = Vector3.ONE * lerpf(_settled_scale * 0.68, _settled_scale, settle_ease)
	else:
		scale = Vector3.ONE * _settled_scale
	if _age < IMPACT_BLOOM_DURATION:
		var bloom_progress := clampf(_age / IMPACT_BLOOM_DURATION, 0.0, 1.0)
		impact_bloom.scale = Vector3.ONE * lerpf(1.0, 1.72, bloom_progress)
		_bloom_material.albedo_color = Color(_paint_color, 0.34 * (1.0 - bloom_progress))
	else:
		impact_bloom.visible = false
	if _age >= visible_lifetime + fade_duration:
		deactivate()
		return
	if _age > visible_lifetime:
		var alpha := 1.0 - ((_age - visible_lifetime) / fade_duration)
		_material.albedo_color = Color(_paint_color.r, _paint_color.g, _paint_color.b, clampf(alpha, 0.0, 1.0))
