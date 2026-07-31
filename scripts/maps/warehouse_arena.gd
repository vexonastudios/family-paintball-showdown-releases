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
	arena_half_width = 23.0
	arena_half_depth = 19.0
	team_spawn_depth = 16.0
	_build_shell()
	_build_ground_routes()
	_build_upper_level()
	_build_industrial_scenery()
	create_label("ArenaTitle", Vector3(0.0, 6.6, 18.25), "SPLASHWORKS WAREHOUSE", Color("ffd56b"))
	create_label("RedDock", Vector3(-18.0, 2.7, 17.7), "RED LOADING DOCK", Color("ff91a0"))
	create_label("BlueDock", Vector3(18.0, 2.7, -17.7), "BLUE SHIPPING", Color("8edbff"))


func _build_shell() -> void:
	create_visual_box("OuterFoundation", Vector3(0.0, -0.55, 0.0), Vector3(66.0, 0.5, 58.0), Color("161f27"))
	create_box("WarehouseFloor", Vector3(0.0, -0.25, 0.0), Vector3(46.0, 0.5, 38.0), FLOOR_COLOR, Vector3.ZERO, 0.08)
	create_box("NorthWall", Vector3(0.0, 4.0, -19.25), Vector3(46.5, 8.0, 0.7), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("SouthWall", Vector3(0.0, 4.0, 19.25), Vector3(46.5, 8.0, 0.7), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("WestWall", Vector3(-23.25, 4.0, 0.0), Vector3(0.7, 8.0, 38.0), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_box("EastWall", Vector3(23.25, 4.0, 0.0), Vector3(0.7, 8.0, 38.0), STEEL_COLOR, Vector3.ZERO, 0.22)
	create_visual_box("WarehouseRoof", Vector3(0.0, 8.15, 0.0), Vector3(46.0, 0.25, 38.0), Color("1c2832"))
	for light_x in [-14.0, 0.0, 14.0]:
		_create_ceiling_light("CeilingLight%s" % str(light_x), Vector3(light_x, 7.92, 0.0))
	for index in 6:
		var z := -15.0 + float(index) * 6.0
		create_visual_box("WestWindow%d" % index, Vector3(-22.86, 5.9, z), Vector3(0.04, 1.1, 3.8), Color("76b4c5"))
		create_visual_box("EastWindow%d" % index, Vector3(22.86, 5.9, z), Vector3(0.04, 1.1, 3.8), Color("76b4c5"))
	for stripe_x in [-16.0, 0.0, 16.0]:
		create_visual_box("FloorGuide%d" % int(stripe_x), Vector3(stripe_x, 0.015, 0.0), Vector3(0.16, 0.02, 34.0), SAFETY_YELLOW)


func _build_ground_routes() -> void:
	# Spawn shields force both teams to choose a left or right exit before gaining
	# a long sightline down the warehouse.
	create_box("RedSpawnShield", Vector3(0.0, 1.45, 14.0), Vector3(12.0, 2.9, 0.7), RED_ACCENT)
	create_box("BlueSpawnShield", Vector3(0.0, 1.45, -14.0), Vector3(12.0, 2.9, 0.7), BLUE_ACCENT)
	create_box("RedOffice", Vector3(-8.5, 1.4, 10.4), Vector3(5.5, 2.8, 3.5), Color("80505a"))
	create_box("BlueOffice", Vector3(8.5, 1.4, -10.4), Vector3(5.5, 2.8, 3.5), Color("3e6980"))
	create_box("CenterDividerA", Vector3(-3.0, 1.05, 0.0), Vector3(5.0, 2.1, 0.7), Color("278f90"), Vector3(0.0, 0.52, 0.0), 0.08)
	create_box("CenterDividerB", Vector3(3.0, 1.05, 0.0), Vector3(5.0, 2.1, 0.7), Color("278f90"), Vector3(0.0, -0.52, 0.0), 0.08)
	create_model_cover("NorthwestMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(-9.5, 0.0, -7.0), Vector3.ONE * 2.0, Vector3(3.0, 2.8, 3.5), Vector3(0.0, 0.3, 0.0))
	create_model_cover("SoutheastMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(9.5, 0.0, 7.0), Vector3.ONE * 2.0, Vector3(3.0, 2.8, 3.5), Vector3(0.0, -0.3, 0.0))
	create_model_cover("SouthwestCrates", FACTORY_ROOT + "box-large.glb", Vector3(-17.5, 0.0, 6.0), Vector3.ONE * 2.8, Vector3(3.8, 1.75, 3.3), Vector3(0.0, -0.22, 0.0))
	create_model_cover("NortheastCrates", FACTORY_ROOT + "box-wide.glb", Vector3(17.5, 0.0, -6.0), Vector3.ONE * 2.8, Vector3(3.8, 1.75, 3.3), Vector3(0.0, 0.22, 0.0))
	create_model_cover("WestHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(-8.0, 0.0, 4.0), Vector3.ONE * 1.8, Vector3(2.3, 2.7, 2.3))
	create_model_cover("EastHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(8.0, 0.0, -4.0), Vector3.ONE * 1.8, Vector3(2.3, 2.7, 2.3))
	create_box("LowCoverWest", Vector3(-2.0, 0.58, 7.1), Vector3(4.4, 1.16, 1.0), Color("b07b35"), Vector3(0.0, -0.2, 0.0))
	create_box("LowCoverEast", Vector3(2.0, 0.58, -7.1), Vector3(4.4, 1.16, 1.0), Color("4683a5"), Vector3(0.0, 0.2, 0.0))


func _build_upper_level() -> void:
	# Side decks create a second combat level while the open center preserves clear
	# navigation and lets ground players contest campers from several angles.
	create_box("WestUpperDeck", Vector3(-16.0, 3.45, 0.0), Vector3(10.0, 0.42, 18.0), DECK_COLOR, Vector3.ZERO, 0.16)
	create_box("EastUpperDeck", Vector3(16.0, 3.45, 0.0), Vector3(10.0, 0.42, 18.0), DECK_COLOR, Vector3.ZERO, 0.16)
	create_box("NorthCrosswalk", Vector3(0.0, 3.45, -4.8), Vector3(22.0, 0.42, 2.2), Color("657782"), Vector3.ZERO, 0.18)
	create_box("SouthCrosswalk", Vector3(0.0, 3.45, 4.8), Vector3(22.0, 0.42, 2.2), Color("657782"), Vector3.ZERO, 0.18)
	_create_ramp("RedWestRamp", Vector3(-18.0, 1.72, 11.3), 0.43, RED_ACCENT)
	_create_ramp("RedEastRamp", Vector3(18.0, 1.72, 11.3), 0.43, RED_ACCENT)
	_create_ramp("BlueWestRamp", Vector3(-18.0, 1.72, -11.3), -0.43, BLUE_ACCENT)
	_create_ramp("BlueEastRamp", Vector3(18.0, 1.72, -11.3), -0.43, BLUE_ACCENT)
	# Outer and inner rails are segmented around ramp landings, preventing falls
	# without creating an unbroken sniper wall.
	for side_x in [-21.0, -11.0, 11.0, 21.0]:
		_create_side_rail("LongRail%s" % str(side_x), side_x)
	for x in [-8.0, 0.0, 8.0]:
		_create_bridge_rail("NorthBridgeRailA%d" % int(x), Vector3(x, 4.54, -5.9))
		_create_bridge_rail("SouthBridgeRailA%d" % int(x), Vector3(x, 4.54, 5.9))
	create_box("UpperWestCover", Vector3(-16.0, 4.25, 0.0), Vector3(3.6, 1.6, 0.7), Color("8a7541"), Vector3(0.0, 0.35, 0.0))
	create_box("UpperEastCover", Vector3(16.0, 4.25, 0.0), Vector3(3.6, 1.6, 0.7), Color("477b92"), Vector3(0.0, -0.35, 0.0))
	create_box("UpperNorthCover", Vector3(0.0, 4.05, -4.8), Vector3(3.2, 1.2, 0.6), Color("55717b"))
	create_box("UpperSouthCover", Vector3(0.0, 4.05, 4.8), Vector3(3.2, 1.2, 0.6), Color("55717b"))


func _create_ramp(ramp_name: String, ramp_position: Vector3, pitch: float, color: Color) -> void:
	create_box(ramp_name, ramp_position, Vector3(4.0, 0.42, 8.2), color, Vector3(pitch, 0.0, 0.0), 0.14)
	create_visual_box(ramp_name + "StripeA", ramp_position + Vector3(-1.55, 0.23, 0.0), Vector3(0.12, 0.04, 7.8), SAFETY_YELLOW, Vector3(pitch, 0.0, 0.0))
	create_visual_box(ramp_name + "StripeB", ramp_position + Vector3(1.55, 0.23, 0.0), Vector3(0.12, 0.04, 7.8), SAFETY_YELLOW, Vector3(pitch, 0.0, 0.0))


func _create_side_rail(rail_name: String, x: float) -> void:
	create_box(rail_name, Vector3(x, 4.54, 0.0), Vector3(0.22, 0.22, 16.8), SAFETY_YELLOW)
	for z in [-7.8, 0.0, 7.8]:
		create_visual_box(rail_name + "Post%s" % str(z), Vector3(x, 4.12, z), Vector3(0.18, 1.05, 0.18), SAFETY_YELLOW)


func _create_bridge_rail(rail_name: String, rail_position: Vector3) -> void:
	create_box(rail_name, rail_position, Vector3(5.7, 0.22, 0.18), SAFETY_YELLOW)
	for offset_x in [-2.65, 0.0, 2.65]:
		create_visual_box(rail_name + "Post%s" % str(offset_x), rail_position + Vector3(offset_x, -0.42, 0.0), Vector3(0.18, 1.05, 0.18), SAFETY_YELLOW)


func _create_ceiling_light(light_name: String, light_position: Vector3) -> void:
	var panel := create_visual_box(light_name, light_position, Vector3(7.0, 0.06, 0.55), Color("d8f5ff"))
	var mesh := panel.mesh as BoxMesh
	var light_material := StandardMaterial3D.new()
	light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_material.albedo_color = Color("d8f5ff")
	mesh.material = light_material


func _build_industrial_scenery() -> void:
	for index in 6:
		var x := -20.0 + float(index) * 8.0
		create_model_prop("NorthWallModule%d" % index, FACTORY_ROOT + ("structure-window-wide.glb" if index % 2 == 0 else "structure-wall.glb"), Vector3(x, 0.0, -18.85), Vector3.ONE * 1.9, Vector3(0.0, PI * 0.5, 0.0), 55.0)
		create_model_prop("SouthWallModule%d" % index, FACTORY_ROOT + ("structure-doorway-wide.glb" if index in [1, 4] else "structure-wall.glb"), Vector3(x, 0.0, 18.85), Vector3.ONE * 1.9, Vector3(0.0, -PI * 0.5, 0.0), 55.0)
	for x in [-18.0, 18.0]:
		create_model_prop("RampCatwalkNorth%s" % str(x), FACTORY_ROOT + "catwalk-stairs.glb", Vector3(x, 0.0, -11.0), Vector3.ONE * 1.65, Vector3(0.0, 0.0 if x < 0.0 else PI, 0.0), 48.0)
		create_model_prop("RampCatwalkSouth%s" % str(x), FACTORY_ROOT + "catwalk-stairs.glb", Vector3(x, 0.0, 11.0), Vector3.ONE * 1.65, Vector3(0.0, PI if x < 0.0 else 0.0, 0.0), 48.0)
	create_model_prop("OverheadPipeWest", FACTORY_ROOT + "pipe-large-long.glb", Vector3(-21.7, 6.0, 0.0), Vector3.ONE * 2.0, Vector3(0.0, 0.0, PI * 0.5), 55.0)
	create_model_prop("OverheadPipeEast", FACTORY_ROOT + "pipe-large-long.glb", Vector3(21.7, 6.0, 0.0), Vector3.ONE * 2.0, Vector3(0.0, 0.0, PI * 0.5), 55.0)
	for index in 8:
		var cone_x := -19.0 + float(index) * 5.4
		create_model_prop("SafetyCone%d" % index, FACTORY_ROOT + "cone.glb", Vector3(cone_x, 0.0, 17.7), Vector3.ONE * 1.7, Vector3.ZERO, 34.0)
