class_name PinewatchArena
extends PaintballArena
## Dense vertical woodland arena built around two neutral tree forts and a
## connected canopy route. Grouped trunk and rail collision keeps it inexpensive.

const NATURE_ROOT := "res://assets/models/kenney/nature/"
const FOREST_FLOOR := Color("3f6841")
const TRAIL_EARTH := Color("806445")
const FORT_WOOD := Color("7a5738")
const FORT_DARK := Color("4c3829")
const FERN_GREEN := Color("3f7e46")
const DECK_HEIGHT := 3.55

var _trunk_collision: StaticBody3D
var _rail_collision: StaticBody3D


func build_arena() -> void:
	arena_half_width = 48.0
	arena_half_depth = 38.0
	team_spawn_depth = 33.5
	_create_grouped_collision_bodies()
	_build_ground()
	_build_canopy_forts()
	_build_ground_cover()
	_build_playable_forest()
	_build_background_forest()
	create_route_markings([
		{"id": "a", "name": "West Lookout", "x": -25.0},
		{"id": "b", "name": "Fern Hollow", "x": 0.0},
		{"id": "c", "name": "East Lookout", "x": 25.0},
	], 31.0, -31.0)
	create_label("ArenaTitle", Vector3(0.0, 6.7, 37.3), "PINEWATCH HEIGHTS  /  CANOPY FORTS", Color("f4e5a6"))


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "West Tree Fort", Vector3(-25.0, 3.82, 0.0), 3.6),
		_objective_zone("bravo", "Fern Hollow", Vector3(0.0, 0.08, 0.0), 4.2),
		_objective_zone("charlie", "East Tree Fort", Vector3(25.0, 3.82, 0.0), 3.6),
	]


func get_bot_navigation_points() -> Array[Vector3]:
	var points := super.get_bot_navigation_points()
	# The shared graph needs authored samples along each slope and across the
	# upper route; movement remains normal CharacterBody motion over real ramps.
	for fort_x in [-25.0, 25.0]:
		points.append_array([
			Vector3(fort_x, 0.08, -14.6), Vector3(fort_x, 1.82, -9.5), Vector3(fort_x, 3.78, -4.2),
			Vector3(fort_x, 3.78, 0.0),
			Vector3(fort_x, 3.78, 4.2), Vector3(fort_x, 1.82, 9.5), Vector3(fort_x, 0.08, 14.6),
		])
	points.append_array([
		Vector3(-18.0, 3.78, 0.0), Vector3(-9.0, 3.78, 0.0),
		Vector3(0.0, 3.78, 0.0), Vector3(9.0, 3.78, 0.0), Vector3(18.0, 3.78, 0.0),
	])
	return points


func _create_grouped_collision_bodies() -> void:
	_trunk_collision = StaticBody3D.new()
	_trunk_collision.name = "TreeTrunkCollision"
	_trunk_collision.collision_layer = 1
	_trunk_collision.collision_mask = 0
	geometry.add_child(_trunk_collision)
	_rail_collision = StaticBody3D.new()
	_rail_collision.name = "FortRailCollision"
	_rail_collision.collision_layer = 1
	_rail_collision.collision_mask = 0
	geometry.add_child(_rail_collision)


func _build_ground() -> void:
	create_visual_box("OuterForestFloor", Vector3(0.0, -0.5, 0.0), Vector3(130.0, 0.45, 108.0), Color("203d2c"))
	create_box("ForestFloor", Vector3(0.0, -0.25, 0.0), Vector3(96.0, 0.5, 76.0), FOREST_FLOOR)
	create_visual_box("WestNeedleTrail", Vector3(-25.0, 0.012, 0.0), Vector3(5.2, 0.02, 68.0), TRAIL_EARTH)
	create_visual_box("FernHollowTrail", Vector3(0.0, 0.014, 0.0), Vector3(6.0, 0.024, 70.0), Color("66804b"))
	create_visual_box("EastNeedleTrail", Vector3(25.0, 0.012, 0.0), Vector3(5.2, 0.02, 68.0), TRAIL_EARTH)
	create_box("NorthBoundary", Vector3(0.0, 0.8, -38.3), Vector3(96.6, 1.6, 0.65), Color("294b34"))
	create_box("SouthBoundary", Vector3(0.0, 0.8, 38.3), Vector3(96.6, 1.6, 0.65), Color("294b34"))
	create_box("WestBoundary", Vector3(-48.3, 0.8, 0.0), Vector3(0.65, 1.6, 76.0), Color("294b34"))
	create_box("EastBoundary", Vector3(48.3, 0.8, 0.0), Vector3(0.65, 1.6, 76.0), Color("294b34"))
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box("RedTrailheadShield%s" % side_name, Vector3(9.5 * side, 1.15, 30.0), Vector3(13.0, 2.3, 0.75), Color("704844"))
		create_box("BlueTrailheadShield%s" % side_name, Vector3(9.5 * side, 1.15, -30.0), Vector3(13.0, 2.3, 0.75), Color("345666"))


func _build_canopy_forts() -> void:
	create_box("WestTreeFortDeck", Vector3(-25.0, DECK_HEIGHT, 0.0), Vector3(10.0, 0.42, 9.0), FORT_WOOD)
	create_box("EastTreeFortDeck", Vector3(25.0, DECK_HEIGHT, 0.0), Vector3(10.0, 0.42, 9.0), FORT_WOOD)
	create_box("CanopyBridge", Vector3(0.0, DECK_HEIGHT, 0.0), Vector3(40.0, 0.34, 3.2), Color("8c6842"))
	for fort_x in [-25.0, 25.0]:
		var fort_name := "West" if fort_x < 0.0 else "East"
		_create_fort_ramp("%sNorthFortRamp" % fort_name, Vector3(fort_x, 1.75, -9.5), -0.38)
		_create_fort_ramp("%sSouthFortRamp" % fort_name, Vector3(fort_x, 1.75, 9.5), 0.38)
		_create_fort_rails(fort_name, fort_x)
		var outer_sign := -1.0 if fort_x < 0.0 else 1.0
		create_box("%sOuterFortWall" % fort_name, Vector3(fort_x + outer_sign * 4.35, 4.35, 0.0), Vector3(0.55, 1.2, 5.5), FORT_DARK)
		create_box("%sNorthFortBlind" % fort_name, Vector3(fort_x + outer_sign * 2.4, 4.3, -3.3), Vector3(3.2, 1.1, 0.5), FORT_WOOD)
		create_box("%sSouthFortBlind" % fort_name, Vector3(fort_x - outer_sign * 2.4, 4.3, 3.3), Vector3(3.2, 1.1, 0.5), FORT_WOOD)
	create_box("BridgeCoverWest", Vector3(-9.0, 4.2, -0.9), Vector3(3.6, 0.9, 0.45), FORT_DARK)
	create_box("BridgeCoverCenter", Vector3(0.0, 4.2, 0.9), Vector3(3.6, 0.9, 0.45), FORT_DARK)
	create_box("BridgeCoverEast", Vector3(9.0, 4.2, -0.9), Vector3(3.6, 0.9, 0.45), FORT_DARK)
	_add_rail("BridgeNorthRail", Vector3(0.0, 4.62, -1.7), Vector3(39.6, 0.18, 0.18))
	_add_rail("BridgeSouthRail", Vector3(0.0, 4.62, 1.7), Vector3(39.6, 0.18, 0.18))
	for post_x in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		create_visual_box("NorthBridgePost%s" % str(post_x), Vector3(post_x, 4.18, -1.7), Vector3(0.16, 1.0, 0.16), FORT_DARK)
		create_visual_box("SouthBridgePost%s" % str(post_x), Vector3(post_x, 4.18, 1.7), Vector3(0.16, 1.0, 0.16), FORT_DARK)


func _create_fort_ramp(ramp_name: String, ramp_position: Vector3, pitch: float) -> void:
	create_box(ramp_name, ramp_position, Vector3(4.2, 0.42, 10.8), FORT_WOOD, Vector3(pitch, 0.0, 0.0))
	create_visual_box(ramp_name + "CenterPlank", ramp_position + Vector3(0.0, 0.23, 0.0), Vector3(0.18, 0.04, 10.4), FORT_DARK, Vector3(pitch, 0.0, 0.0))


func _create_fort_rails(fort_name: String, fort_x: float) -> void:
	var outer_x := fort_x - 5.1 if fort_x < 0.0 else fort_x + 5.1
	var inner_x := fort_x + 5.1 if fort_x < 0.0 else fort_x - 5.1
	_add_rail("%sOuterRail" % fort_name, Vector3(outer_x, 4.62, 0.0), Vector3(0.18, 0.18, 8.8))
	_add_rail("%sInnerNorthRail" % fort_name, Vector3(inner_x, 4.62, -3.25), Vector3(0.18, 0.18, 2.2))
	_add_rail("%sInnerSouthRail" % fort_name, Vector3(inner_x, 4.62, 3.25), Vector3(0.18, 0.18, 2.2))
	for z in [-4.6, 4.6]:
		for x_offset in [-3.8, 3.8]:
			_add_rail(
				"%sEdgeRail%s_%s" % [fort_name, str(z), str(x_offset)],
				Vector3(fort_x + x_offset, 4.62, z),
				Vector3(2.4, 0.18, 0.18)
			)
	for z in [-4.2, 0.0, 4.2]:
		create_visual_box("%sOuterPost%s" % [fort_name, str(z)], Vector3(outer_x, 4.18, z), Vector3(0.16, 1.0, 0.16), FORT_DARK)


func _add_rail(rail_name: String, rail_position: Vector3, rail_size: Vector3) -> void:
	create_visual_box(rail_name, rail_position, rail_size, FORT_DARK)
	var collision := CollisionShape3D.new()
	collision.name = rail_name + "Collision"
	collision.position = rail_position
	var shape := BoxShape3D.new()
	shape.size = rail_size
	collision.shape = shape
	_rail_collision.add_child(collision)


func _build_ground_cover() -> void:
	var brush_layout: Array[Array] = [
		["A", Vector3(-17.0, 0.0, -17.0), 0.2], ["B", Vector3(17.0, 0.0, 17.0), -0.2],
		["C", Vector3(-34.0, 0.0, -23.0), -0.45], ["D", Vector3(34.0, 0.0, 23.0), 0.45],
		["E", Vector3(-8.0, 0.0, 9.0), 0.55], ["F", Vector3(8.0, 0.0, -9.0), -0.55],
		["G", Vector3(-39.0, 0.0, 15.0), 0.8], ["H", Vector3(39.0, 0.0, -15.0), -0.8],
	]
	for entry in brush_layout:
		create_model_cover(
			"BrushPile%s" % str(entry[0]), NATURE_ROOT + "plant_bushLarge.glb",
			entry[1] as Vector3, Vector3.ONE * 5.4, Vector3(2.0, 1.15, 1.8),
			Vector3(0.0, float(entry[2]), 0.0)
		)
	var log_layout: Array[Array] = [
		["A", Vector3(-35.0, 0.0, -10.0), 0.55], ["B", Vector3(35.0, 0.0, 10.0), -0.55],
		["C", Vector3(-18.0, 0.0, 23.0), -0.35], ["D", Vector3(18.0, 0.0, -23.0), 0.35],
		["E", Vector3(-7.0, 0.0, -20.0), 0.75], ["F", Vector3(7.0, 0.0, 20.0), -0.75],
	]
	for entry in log_layout:
		create_model_cover(
			"FallenLog%s" % str(entry[0]), NATURE_ROOT + "log_stackLarge.glb",
			entry[1] as Vector3, Vector3.ONE * 5.0, Vector3(3.2, 1.65, 3.4),
			Vector3(0.0, float(entry[2]), 0.0)
		)
	create_model_cover("WestGullyRock", NATURE_ROOT + "rock_largeA.glb", Vector3(-11.0, 0.0, -2.5), Vector3.ONE * 4.4, Vector3(3.6, 1.35, 4.0), Vector3(0.0, 0.3, 0.0))
	create_model_cover("EastGullyRock", NATURE_ROOT + "rock_largeC.glb", Vector3(11.0, 0.0, 2.5), Vector3.ONE * 4.2, Vector3(3.8, 1.4, 4.0), Vector3(0.0, -0.3, 0.0))
	create_model_cover("RedTrailRock", NATURE_ROOT + "rock_tallB.glb", Vector3(31.0, 0.0, 28.0), Vector3.ONE * 3.6, Vector3(2.5, 3.0, 2.7))
	create_model_cover("BlueTrailRock", NATURE_ROOT + "rock_tallB.glb", Vector3(-31.0, 0.0, -28.0), Vector3.ONE * 3.6, Vector3(2.5, 3.0, 2.7))


func _build_playable_forest() -> void:
	# Platform-corner pines make the decks read unmistakably as tree forts.
	for fort_x in [-25.0, 25.0]:
		for x_offset in [-4.25, 4.25]:
			for z_offset in [-3.7, 3.7]:
				_create_tree(
					"FortTree%s_%s_%s" % [str(fort_x), str(x_offset), str(z_offset)],
					Vector3(fort_x + x_offset, 0.0, z_offset), 7.2, "tree_pineTallA.glb", 0.42
				)
	var tree_positions: Array[Vector3] = [
		Vector3(-42.0, 0.0, -31.0), Vector3(-29.0, 0.0, -32.0), Vector3(-15.0, 0.0, -31.0),
		Vector3(15.0, 0.0, -31.0), Vector3(29.0, 0.0, -32.0), Vector3(42.0, 0.0, -31.0),
		Vector3(-42.0, 0.0, 31.0), Vector3(-29.0, 0.0, 32.0), Vector3(-15.0, 0.0, 31.0),
		Vector3(15.0, 0.0, 31.0), Vector3(29.0, 0.0, 32.0), Vector3(42.0, 0.0, 31.0),
		Vector3(-44.0, 0.0, -24.0), Vector3(-43.0, 0.0, -14.0), Vector3(-44.0, 0.0, -4.0),
		Vector3(-43.0, 0.0, 7.0), Vector3(-44.0, 0.0, 18.0), Vector3(-43.0, 0.0, 27.0),
		Vector3(44.0, 0.0, -27.0), Vector3(43.0, 0.0, -18.0), Vector3(44.0, 0.0, -7.0),
		Vector3(43.0, 0.0, 4.0), Vector3(44.0, 0.0, 14.0), Vector3(43.0, 0.0, 24.0),
		Vector3(-37.0, 0.0, -20.0), Vector3(-35.0, 0.0, -5.0), Vector3(-38.0, 0.0, 10.0),
		Vector3(-34.0, 0.0, 24.0), Vector3(37.0, 0.0, 20.0), Vector3(35.0, 0.0, 5.0),
		Vector3(38.0, 0.0, -10.0), Vector3(34.0, 0.0, -24.0),
		Vector3(-14.0, 0.0, -25.0), Vector3(-10.0, 0.0, -14.0), Vector3(-15.0, 0.0, 15.0),
		Vector3(-12.0, 0.0, 25.0), Vector3(14.0, 0.0, 25.0), Vector3(10.0, 0.0, 14.0),
		Vector3(15.0, 0.0, -15.0), Vector3(12.0, 0.0, -25.0),
		Vector3(-5.0, 0.0, -27.0), Vector3(5.0, 0.0, 27.0), Vector3(-6.0, 0.0, 17.0), Vector3(6.0, 0.0, -17.0),
	]
	var models: Array[String] = ["tree_pineTallA.glb", "tree_pineTallC.glb", "tree_oak.glb", "tree_default.glb"]
	for index in tree_positions.size():
		var scale_value := 6.0 + float(index % 4) * 0.42
		var radius := 0.38 + float(index % 3) * 0.04
		_create_tree("PlayableTree%d" % index, tree_positions[index], scale_value, models[index % models.size()], radius)


func _build_background_forest() -> void:
	var models: Array[String] = ["tree_pineTallA.glb", "tree_pineTallC.glb", "tree_oak.glb"]
	for index in 8:
		var z := -43.0 + float(index) * 12.2
		for side in [-1.0, 1.0]:
			create_model_prop(
				"BackgroundTree%s_%d" % ["West" if side < 0.0 else "East", index],
				NATURE_ROOT + models[index % models.size()],
				Vector3(54.0 * side, 0.0, z), Vector3.ONE * (7.0 + float(index % 3) * 0.5),
				Vector3(0.0, float(index) * 0.58 * side, 0.0), 92.0
			)


func _create_tree(
		tree_name: String,
		tree_position: Vector3,
		scale_value: float,
		model_name: String,
		trunk_radius: float
	) -> void:
	create_model_prop(
		tree_name, NATURE_ROOT + model_name, tree_position, Vector3.ONE * scale_value,
		Vector3(0.0, float(tree_name.hash() % 628) * 0.01, 0.0), 88.0
	)
	var collision := CollisionShape3D.new()
	collision.name = tree_name + "TrunkCollision"
	var trunk_height := 8.4
	collision.position = tree_position + Vector3(0.0, trunk_height * 0.5, 0.0)
	var shape := CylinderShape3D.new()
	shape.radius = trunk_radius
	shape.height = trunk_height
	collision.shape = shape
	_trunk_collision.add_child(collision)
