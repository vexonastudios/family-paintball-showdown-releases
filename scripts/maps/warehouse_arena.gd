class_name WarehouseArena
extends PaintballArena
## Two-level indoor warehouse built from static, deterministic collision. Decorative
## factory models are distance-limited and never participate in networking.

const FACTORY_ROOT := "res://assets/models/kenney/factory/"
const FLOOR_COLOR := Color("444e59")
const STEEL_COLOR := Color("243441")
const DECK_COLOR := Color("5b6872")
const SAFETY_YELLOW := Color("f4bf3f")
const RED_ACCENT := Color("d95064")
const BLUE_ACCENT := Color("319bd1")


func build_arena() -> void:
	arena_half_width = 46.0
	arena_half_depth = 36.0
	team_spawn_depth = 32.0
	_build_shell()
	_build_ground_routes()
	_build_upper_level()
	_build_industrial_scenery()
	create_route_markings([
		{"id": "a", "name": "West Deck", "x": -32.0},
		{"id": "b", "name": "Mixing Floor", "x": 0.0},
		{"id": "c", "name": "East Deck", "x": 32.0},
	], 30.0, -30.0)
	create_label("ArenaTitle", Vector3(0.0, 7.8, 35.25), "SPLASHWORKS WAREHOUSE  /  HANGAR 3", Color("ffd56b"))
	create_label("RedDock", Vector3(-36.0, 2.7, 34.7), "RED LOADING DOCK", Color("ff91a0"))
	create_label("BlueDock", Vector3(36.0, 2.7, -34.7), "BLUE SHIPPING", Color("8edbff"))


func get_bot_navigation_points() -> Array[Vector3]:
	var points := super.get_bot_navigation_points()
	# Explicit ramp landings and upper-deck lanes allow the shared graph to route
	# bots between warehouse levels without runtime navigation-mesh baking.
	points.append_array([
		Vector3(-38.0, 0.08, 24.0), Vector3(-38.0, 3.68, 14.0),
		Vector3(38.0, 0.08, 24.0), Vector3(38.0, 3.68, 14.0),
		Vector3(-38.0, 0.08, -24.0), Vector3(-38.0, 3.68, -14.0),
		Vector3(38.0, 0.08, -24.0), Vector3(38.0, 3.68, -14.0),
		Vector3(-34.0, 3.68, -12.0), Vector3(-34.0, 3.68, 0.0), Vector3(-34.0, 3.68, 12.0),
		Vector3(34.0, 3.68, -12.0), Vector3(34.0, 3.68, 0.0), Vector3(34.0, 3.68, 12.0),
		Vector3(-22.0, 3.68, -9.0), Vector3(-11.0, 3.68, -9.0), Vector3(0.0, 3.68, -9.0), Vector3(11.0, 3.68, -9.0), Vector3(22.0, 3.68, -9.0),
		Vector3(-22.0, 3.68, 9.0), Vector3(-11.0, 3.68, 9.0), Vector3(0.0, 3.68, 9.0), Vector3(11.0, 3.68, 9.0), Vector3(22.0, 3.68, 9.0),
	])
	return points


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "West Catwalk", Vector3(-34.0, 3.68, 10.0), 3.8),
		_objective_zone("bravo", "Mixing Floor", Vector3(0.0, 0.08, 0.0), 4.2),
		_objective_zone("charlie", "East Catwalk", Vector3(34.0, 3.68, -10.0), 3.8),
	]


func _build_shell() -> void:
	create_visual_box("OuterFoundation", Vector3(0.0, -0.55, 0.0), Vector3(122.0, 0.5, 100.0), Color("161f27"))
	create_box("WarehouseFloor", Vector3(0.0, -0.25, 0.0), Vector3(92.0, 0.5, 72.0), FLOOR_COLOR, Vector3.ZERO, 0.08)
	create_box("NorthWall", Vector3(0.0, 4.6, -36.25), Vector3(92.5, 9.2, 0.7), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("SouthWall", Vector3(0.0, 4.6, 36.25), Vector3(92.5, 9.2, 0.7), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("WestWall", Vector3(-46.25, 4.6, 0.0), Vector3(0.7, 9.2, 72.0), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("EastWall", Vector3(46.25, 4.6, 0.0), Vector3(0.7, 9.2, 72.0), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_visual_box("WarehouseRoof", Vector3(0.0, 9.25, 0.0), Vector3(92.0, 0.25, 72.0), Color("1c2832"))
	for light_x in [-30.0, -10.0, 10.0, 30.0]:
		for light_z in [-13.0, 13.0]:
			_create_ceiling_light("CeilingLight%s_%s" % [str(light_x), str(light_z)], Vector3(light_x, 8.95, light_z))
	for index in 7:
		var z := -28.0 + float(index) * 9.33
		create_visual_box("WestWindow%d" % index, Vector3(-45.86, 6.5, z), Vector3(0.04, 1.25, 4.5), Color("76b4c5"))
		create_visual_box("EastWindow%d" % index, Vector3(45.86, 6.5, z), Vector3(0.04, 1.25, 4.5), Color("76b4c5"))
	for stripe_x in [-34.0, -17.0, 0.0, 17.0, 34.0]:
		create_visual_box("FloorGuide%d" % int(stripe_x), Vector3(stripe_x, 0.015, 0.0), Vector3(0.16, 0.02, 66.0), SAFETY_YELLOW)


func _build_ground_routes() -> void:
	# Spawn shields force both teams to choose a left or right exit before gaining
	# a long sightline down the warehouse.
	create_box("RedSpawnShield", Vector3(0.0, 1.65, 27.5), Vector3(24.0, 3.3, 0.8), RED_ACCENT)
	create_box("BlueSpawnShield", Vector3(0.0, 1.65, -27.5), Vector3(24.0, 3.3, 0.8), BLUE_ACCENT)
	create_box("RedOffice", Vector3(-18.0, 1.5, 22.0), Vector3(8.0, 3.0, 5.0), Color("80505a"))
	create_box("BlueOffice", Vector3(18.0, 1.5, -22.0), Vector3(8.0, 3.0, 5.0), Color("3e6980"))
	create_box("CenterDividerA", Vector3(-6.0, 1.15, 0.0), Vector3(7.0, 2.3, 0.8), Color("278f90"), Vector3(0.0, 0.52, 0.0), 0.08)
	create_box("CenterDividerB", Vector3(6.0, 1.15, 0.0), Vector3(7.0, 2.3, 0.8), Color("278f90"), Vector3(0.0, -0.52, 0.0), 0.08)
	create_open_frame_model_cover("NorthwestMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(-20.0, 0.0, -14.0), Vector3.ONE * 2.5, Vector3(3.8, 3.5, 4.4), Vector2(2.2, 2.1), Vector3(0.0, 0.3, 0.0))
	create_open_frame_model_cover("SoutheastMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(20.0, 0.0, 14.0), Vector3.ONE * 2.5, Vector3(3.8, 3.5, 4.4), Vector2(2.2, 2.1), Vector3(0.0, -0.3, 0.0))
	create_model_cover("SouthwestCrates", FACTORY_ROOT + "box-large.glb", Vector3(-36.0, 0.0, 12.0), Vector3.ONE * 3.2, Vector3(4.4, 2.0, 4.0), Vector3(0.0, -0.22, 0.0))
	create_model_cover("NortheastCrates", FACTORY_ROOT + "box-wide.glb", Vector3(36.0, 0.0, -12.0), Vector3.ONE * 3.2, Vector3(4.4, 2.0, 4.0), Vector3(0.0, 0.22, 0.0))
	create_model_cover("WestHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(-18.0, 0.0, 6.0), Vector3.ONE * 2.1, Vector3(2.7, 3.2, 2.7))
	create_model_cover("EastHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(18.0, 0.0, -6.0), Vector3.ONE * 2.1, Vector3(2.7, 3.2, 2.7))
	create_box("LowCoverWest", Vector3(-7.0, 0.65, 15.0), Vector3(6.0, 1.3, 1.1), Color("b07b35"), Vector3(0.0, -0.2, 0.0))
	create_box("LowCoverEast", Vector3(7.0, 0.65, -15.0), Vector3(6.0, 1.3, 1.1), Color("4683a5"), Vector3(0.0, 0.2, 0.0))
	# Four side rooms and paired midfield stacks turn the larger floor into
	# distinct, calm-to-read sectors with several covered transitions.
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box("RedHomeBarrier%s" % side_name, Vector3(30.0 * side, 1.15, 25.0), Vector3(7.0, 2.3, 0.8), RED_ACCENT, Vector3(0.0, 0.35 * side, 0.0))
		create_box("BlueHomeBarrier%s" % side_name, Vector3(30.0 * side, 1.15, -25.0), Vector3(7.0, 2.3, 0.8), BLUE_ACCENT, Vector3(0.0, -0.35 * side, 0.0))
		create_model_cover("MidCrate%s" % side_name, FACTORY_ROOT + "box-long.glb", Vector3(30.0 * side, 0.0, -3.0 * side), Vector3.ONE * 3.0, Vector3(4.0, 1.8, 3.0), Vector3(0.0, 0.5 * side, 0.0))
		create_box("InnerLaneWall%s" % side_name, Vector3(11.0 * side, 1.05, 19.0 * side), Vector3(6.0, 2.1, 0.8), Color("786d50"), Vector3(0.0, -0.45 * side, 0.0))


func _build_upper_level() -> void:
	# Side decks create a second combat level while the open center preserves clear
	# navigation and lets ground players contest campers from several angles.
	create_box("WestUpperDeck", Vector3(-34.0, 3.45, 0.0), Vector3(14.0, 0.42, 28.0), DECK_COLOR, Vector3.ZERO, 0.16)
	create_box("EastUpperDeck", Vector3(34.0, 3.45, 0.0), Vector3(14.0, 0.42, 28.0), DECK_COLOR, Vector3.ZERO, 0.16)
	create_box("NorthCrosswalk", Vector3(0.0, 3.45, -9.0), Vector3(54.0, 0.42, 3.0), Color("657782"), Vector3.ZERO, 0.18)
	create_box("SouthCrosswalk", Vector3(0.0, 3.45, 9.0), Vector3(54.0, 0.42, 3.0), Color("657782"), Vector3.ZERO, 0.18)
	_create_ramp("RedWestRamp", Vector3(-38.0, 1.72, 19.0), 0.38, RED_ACCENT)
	_create_ramp("RedEastRamp", Vector3(38.0, 1.72, 19.0), 0.38, RED_ACCENT)
	_create_ramp("BlueWestRamp", Vector3(-38.0, 1.72, -19.0), -0.38, BLUE_ACCENT)
	_create_ramp("BlueEastRamp", Vector3(38.0, 1.72, -19.0), -0.38, BLUE_ACCENT)
	# Outer and inner rails are segmented around ramp landings, preventing falls
	# without creating an unbroken sniper wall.
	for side_x in [-41.0, -27.0, 27.0, 41.0]:
		_create_side_rail("LongRail%s" % str(side_x), side_x)
	for x in [-20.0, -7.0, 7.0, 20.0]:
		_create_bridge_rail("NorthBridgeRailA%d" % int(x), Vector3(x, 4.54, -10.6))
		_create_bridge_rail("SouthBridgeRailA%d" % int(x), Vector3(x, 4.54, 10.6))
	create_box("UpperWestCover", Vector3(-34.0, 4.25, 0.0), Vector3(5.0, 1.6, 0.8), Color("8a7541"), Vector3(0.0, 0.35, 0.0))
	create_box("UpperEastCover", Vector3(34.0, 4.25, 0.0), Vector3(5.0, 1.6, 0.8), Color("477b92"), Vector3(0.0, -0.35, 0.0))
	create_box("UpperNorthCoverA", Vector3(-11.0, 4.05, -9.0), Vector3(4.0, 1.2, 0.7), Color("55717b"))
	create_box("UpperNorthCoverB", Vector3(11.0, 4.05, -9.0), Vector3(4.0, 1.2, 0.7), Color("55717b"))
	create_box("UpperSouthCoverA", Vector3(-11.0, 4.05, 9.0), Vector3(4.0, 1.2, 0.7), Color("55717b"))
	create_box("UpperSouthCoverB", Vector3(11.0, 4.05, 9.0), Vector3(4.0, 1.2, 0.7), Color("55717b"))


func _create_ramp(ramp_name: String, ramp_position: Vector3, pitch: float, color: Color) -> void:
	create_box(ramp_name, ramp_position, Vector3(5.0, 0.42, 10.8), color, Vector3(pitch, 0.0, 0.0), 0.14)
	create_visual_box(ramp_name + "StripeA", ramp_position + Vector3(-2.0, 0.23, 0.0), Vector3(0.12, 0.04, 10.4), SAFETY_YELLOW, Vector3(pitch, 0.0, 0.0))
	create_visual_box(ramp_name + "StripeB", ramp_position + Vector3(2.0, 0.23, 0.0), Vector3(0.12, 0.04, 10.4), SAFETY_YELLOW, Vector3(pitch, 0.0, 0.0))


func _create_side_rail(rail_name: String, x: float) -> void:
	create_box(rail_name, Vector3(x, 4.54, 0.0), Vector3(0.22, 0.22, 26.0), SAFETY_YELLOW)
	for z in [-12.5, 0.0, 12.5]:
		create_visual_box(rail_name + "Post%s" % str(z), Vector3(x, 4.12, z), Vector3(0.18, 1.05, 0.18), SAFETY_YELLOW)


func _create_bridge_rail(rail_name: String, rail_position: Vector3) -> void:
	create_box(rail_name, rail_position, Vector3(11.5, 0.22, 0.18), SAFETY_YELLOW)
	for offset_x in [-5.4, 0.0, 5.4]:
		create_visual_box(rail_name + "Post%s" % str(offset_x), rail_position + Vector3(offset_x, -0.42, 0.0), Vector3(0.18, 1.05, 0.18), SAFETY_YELLOW)


func _create_ceiling_light(light_name: String, light_position: Vector3) -> void:
	var panel := create_visual_box(light_name, light_position, Vector3(7.0, 0.06, 0.55), Color("d8f5ff"))
	var mesh := panel.mesh as BoxMesh
	var light_material := StandardMaterial3D.new()
	light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_material.albedo_color = Color("d8f5ff")
	mesh.material = light_material


func _build_industrial_scenery() -> void:
	for index in 8:
		var x := -40.0 + float(index) * 11.43
		create_model_prop("NorthWallModule%d" % index, FACTORY_ROOT + ("structure-window-wide.glb" if index % 2 == 0 else "structure-wall.glb"), Vector3(x, 0.0, -35.85), Vector3.ONE * 1.9, Vector3(0.0, PI * 0.5, 0.0), 72.0)
		create_model_prop("SouthWallModule%d" % index, FACTORY_ROOT + ("structure-doorway-wide.glb" if index in [2, 5] else "structure-wall.glb"), Vector3(x, 0.0, 35.85), Vector3.ONE * 1.9, Vector3(0.0, -PI * 0.5, 0.0), 72.0)
	_create_perimeter_module_collision()
	# The procedural ramps already provide clean, exact collision and readable
	# safety stripes. The old imported stair props occupied the same space at a
	# different pitch, producing visibly doubled steps and rails.
	# Mirror the pipe elbows inward and keep them below the roof. Previously the
	# west pipe extended through the west wall while both pierced the ceiling.
	create_model_prop("OverheadPipeWest", FACTORY_ROOT + "pipe-large-long.glb", Vector3(-44.7, 6.55, 0.0), Vector3.ONE * 2.4, Vector3(0.0, 0.0, -PI * 0.5), 78.0)
	create_model_prop("OverheadPipeEast", FACTORY_ROOT + "pipe-large-long.glb", Vector3(44.7, 6.55, 0.0), Vector3.ONE * 2.4, Vector3(0.0, 0.0, PI * 0.5), 78.0)
	for index in 8:
		var cone_x := -38.0 + float(index) * 10.86
		create_model_prop("SafetyCone%d" % index, FACTORY_ROOT + "cone.glb", Vector3(cone_x, 0.0, 34.7), Vector3.ONE * 1.7, Vector3.ZERO, 44.0)


func _create_perimeter_module_collision() -> void:
	# The imported wall modules include substantial steel uprights in front of the
	# procedural shell. Keep all shapes on one body so those visible supports are
	# solid without spending sixteen additional StaticBody3D nodes.
	var body := StaticBody3D.new()
	body.name = "PerimeterModuleCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	geometry.add_child(body)
	for index in 8:
		var x := -40.0 + float(index) * 11.43
		_add_perimeter_module_shape(
			body,
			"NorthWallModuleCollision%d" % index,
			Vector3(x + 0.95, 2.79, -35.85),
			3.58 if index % 2 == 0 else 1.79
		)
		_add_perimeter_module_shape(
			body,
			"SouthWallModuleCollision%d" % index,
			Vector3(x - 0.95, 2.79, 35.85),
			3.58 if index in [2, 5] else 1.79
		)


func _add_perimeter_module_shape(
		body: StaticBody3D,
		shape_name: String,
		shape_position: Vector3,
		depth: float
	) -> void:
	var collision := CollisionShape3D.new()
	collision.name = shape_name
	collision.position = shape_position
	var shape := BoxShape3D.new()
	# Insets follow the same conservative fit used by imported gameplay cover.
	# X is the visible 3.8 m upright width; depth varies for wide modules.
	shape.size = Vector3(3.58, 5.58, depth)
	collision.shape = shape
	body.add_child(collision)
