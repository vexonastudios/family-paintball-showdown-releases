class_name PaintballBotNavigation
extends RefCounted
## One shared, server-only tactical graph per arena. It uses authored seed points
## but validates occupancy and connections against real collision, keeping bot
## path work deterministic, bounded, and independent of render quality.

const MAX_LINK_DISTANCE := 11.5
const MAX_VERTICAL_LINK := 4.2
const BODY_CLEARANCE_HEIGHT := 0.92

var _graph := AStar3D.new()
var _space: PhysicsDirectSpaceState3D = null


func rebuild(arena: PaintballArena) -> void:
	_graph.clear()
	if arena == null or arena.get_world_3d() == null:
		return
	_space = arena.get_world_3d().direct_space_state
	var accepted: Array[Vector3] = []
	for point in arena.get_bot_navigation_points():
		if _point_is_open(point):
			accepted.append(point)
	for index in accepted.size():
		_graph.add_point(index, accepted[index])
	for first in accepted.size():
		for second in range(first + 1, accepted.size()):
			var delta := accepted[second] - accepted[first]
			if Vector2(delta.x, delta.z).length() > MAX_LINK_DISTANCE or absf(delta.y) > MAX_VERTICAL_LINK:
				continue
			if _segment_is_open(accepted[first], accepted[second]):
				_graph.connect_points(first, second, true)


func point_count() -> int:
	return _graph.get_point_count()


func next_waypoint(from: Vector3, target: Vector3) -> Vector3:
	if _graph.get_point_count() <= 0:
		return target
	var from_id := _graph.get_closest_point(from)
	var target_id := _graph.get_closest_point(target)
	var path := _graph.get_point_path(from_id, target_id)
	if path.size() >= 2:
		return path[1]
	if path.size() == 1:
		return path[0]
	return target


func steer_around_obstacle(origin: Vector3, desired_direction: Vector3, exclude_rid: RID) -> Vector3:
	var flat := Vector3(desired_direction.x, 0.0, desired_direction.z).normalized()
	if flat.is_zero_approx() or _space == null:
		return flat
	if _short_segment_clear(origin, flat, exclude_rid):
		return flat
	for angle in [PI / 4.0, -PI / 4.0, PI * 0.44, -PI * 0.44]:
		var candidate := flat.rotated(Vector3.UP, angle)
		if _short_segment_clear(origin, candidate, exclude_rid):
			return candidate
	return -flat


func _point_is_open(point: Vector3) -> bool:
	if _space == null:
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3(0.0, BODY_CLEARANCE_HEIGHT, 0.0))
	query.collision_mask = 1
	query.collide_with_areas = false
	return _space.intersect_shape(query, 1).is_empty()


func _segment_is_open(first: Vector3, second: Vector3) -> bool:
	if _space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		first + Vector3(0.0, BODY_CLEARANCE_HEIGHT, 0.0),
		second + Vector3(0.0, BODY_CLEARANCE_HEIGHT, 0.0),
		1
	)
	query.collide_with_areas = false
	return _space.intersect_ray(query).is_empty()


func _short_segment_clear(origin: Vector3, direction: Vector3, exclude_rid: RID) -> bool:
	var start := origin + Vector3(0.0, 0.75, 0.0)
	var query := PhysicsRayQueryParameters3D.create(start, start + direction * 1.65, 1)
	query.exclude = [exclude_rid]
	query.collide_with_areas = false
	return _space.intersect_ray(query).is_empty()
