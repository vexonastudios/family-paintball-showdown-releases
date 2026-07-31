class_name PaintSplatPool
extends Node3D
## Fixed pool with oldest-first recycling. Splats fade after 22 seconds and the
## number of effect nodes never grows during play.

const SPLAT_SCENE: PackedScene = preload("res://scenes/effects/paint_splat.tscn")

@export_range(16, 256, 1) var pool_size: int = 96

var _splats: Array[PaintSplat] = []


func _ready() -> void:
	for index in pool_size:
		var splat := SPLAT_SCENE.instantiate() as PaintSplat
		splat.name = "Splat_%03d" % index
		add_child(splat)
		_splats.append(splat)


func place_splat(world_position: Vector3, normal: Vector3, paint_color: Color) -> void:
	var splat := _find_available_splat()
	if splat != null:
		splat.activate(world_position, normal, paint_color)


func clear_all() -> void:
	for splat in _splats:
		splat.deactivate()


func get_active_count() -> int:
	var active_count := 0
	for splat in _splats:
		if splat.is_active:
			active_count += 1
	return active_count


func get_pool_size() -> int:
	return _splats.size()


func _find_available_splat() -> PaintSplat:
	for splat in _splats:
		if not splat.is_active:
			return splat
	var oldest: PaintSplat = null
	for splat in _splats:
		if oldest == null or splat.activated_at_msec < oldest.activated_at_msec:
			oldest = splat
	if oldest != null:
		oldest.deactivate()
	return oldest

