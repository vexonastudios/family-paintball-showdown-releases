class_name PrismfallCitadelArena
extends PaintballArena
## The game's largest arena: a three-tier outdoor paint fortress with a broad
## lower arcade, connected ramparts, and a neutral crown above the centre.

const FACTORY_ROOT := "res://assets/models/kenney/factory/"
const NATURE_ROOT := "res://assets/models/kenney/nature/"
const LOWER_STONE := Color("394b55")
const LOWER_DARK := Color("253641")
const RAMPART_STEEL := Color("58717c")
const CROWN_STEEL := Color("72828c")
const SAFETY_GOLD := Color("f1c64f")
const PRISM_CYAN := Color("35b8cf")
const PRISM_MAGENTA := Color("d65391")
const PRISM_VIOLET := Color("7459aa")
const MID_LEVEL := 3.55
const CROWN_LEVEL := 7.05

var _rail_collision: StaticBody3D
var _support_collision: StaticBody3D


func build_arena() -> void:
	arena_half_width = 56.0
	arena_half_depth = 46.0
	team_spawn_depth = 41.5
	_create_grouped_collision_bodies()
	_build_foundation()
	_build_mid_ramparts()
	_build_prism_crown()
	_build_lower_arcade_cover()
	_build_structural_supports()
	_build_citadel_scenery()
	create_route_markings([
		{"id": "a", "name": "Shadow Arcade", "x": -36.0},
		{"id": "b", "name": "Prism Crown", "x": 0.0},
		{"id": "c", "name": "Sun Rampart", "x": 36.0},
	], 39.5, -39.5)
	create_label("ArenaTitle", Vector3(0.0, 10.6, 45.3), "PRISMFALL CITADEL  /  THREE-TIER PAINT FORTRESS", Color("ffe17c"))
	create_label("CrownCallout", Vector3(0.0, 9.55, 0.0), "LEVEL 3  /  PRISM CROWN", Color("8feaff"))
	create_label("WestRampartCallout", Vector3(-36.0, 5.65, -18.8), "LEVEL 2  /  SHADOW RAMPART", Color("d9c8ff"))
	create_label("EastRampartCallout", Vector3(36.0, 5.65, 18.8), "LEVEL 2  /  SUN RAMPART", Color("fff0ae"))


func get_color_control_zones() -> Array[Dictionary]:
	# Color Control deliberately visits all three elevations instead of placing
	# every objective on the obvious upper decks.
	return [
		_objective_zone("alpha", "Lower Arcade", Vector3(-12.0, 0.08, 0.0), 4.2),
		_objective_zone("bravo", "Prism Crown", Vector3(0.0, CROWN_LEVEL + 0.23, 0.0), 4.0),
		_objective_zone("charlie", "Sun Rampart", Vector3(36.0, MID_LEVEL + 0.23, 0.0), 4.0),
	]


func get_bot_navigation_points() -> Array[Vector3]:
	var points := super.get_bot_navigation_points()
	# The citadel is wider than the shared grid's ideal link spacing, so a dense
	# ground lattice keeps every lower pocket connected around the tower supports.
	for x in range(-50, 51, 10):
		for z in range(-40, 41, 10):
			points.append(Vector3(float(x), 0.08, float(z)))
	# Four independent lower ramps serve the two long second-level decks.
	for ramp_x in [-36.0, 36.0]:
		for side in [-1.0, 1.0]:
			points.append_array([
				Vector3(ramp_x, 0.08, 34.0 * side),
				Vector3(ramp_x, 1.82, 27.0 * side),
				Vector3(ramp_x, MID_LEVEL + 0.23, 20.0 * side),
			])
	# The H-shaped rampart ring has short enough samples for deterministic links.
	for deck_x in [-36.0, 36.0]:
		for deck_z in [-18.0, -9.0, 0.0, 9.0, 18.0]:
			points.append(Vector3(deck_x, MID_LEVEL + 0.23, deck_z))
	for bridge_z in [-14.0, 14.0]:
		for bridge_x in [-27.0, -18.0, -9.0, 0.0, 9.0, 18.0, 27.0]:
			points.append(Vector3(bridge_x, MID_LEVEL + 0.23, bridge_z))
	# Paired opposing ramps prevent the third level from becoming a one-door nest.
	points.append_array([
		Vector3(-26.0, MID_LEVEL + 0.23, 0.0),
		Vector3(-18.0, 5.52, 0.0),
		Vector3(-10.0, CROWN_LEVEL + 0.23, 0.0),
		Vector3(26.0, MID_LEVEL + 0.23, 0.0),
		Vector3(18.0, 5.52, 0.0),
		Vector3(10.0, CROWN_LEVEL + 0.23, 0.0),
	])
	for crown_x in [-8.0, 0.0, 8.0]:
		for crown_z in [-5.0, 0.0, 5.0]:
			points.append(Vector3(crown_x, CROWN_LEVEL + 0.23, crown_z))
	return points


func _create_grouped_collision_bodies() -> void:
	_rail_collision = StaticBody3D.new()
	_rail_collision.name = "CitadelRailCollision"
	_rail_collision.collision_layer = 1
	_rail_collision.collision_mask = 0
	geometry.add_child(_rail_collision)
	_support_collision = StaticBody3D.new()
	_support_collision.name = "CitadelSupportCollision"
	_support_collision.collision_layer = 1
	_support_collision.collision_mask = 0
	geometry.add_child(_support_collision)


func _build_foundation() -> void:
	create_visual_box("OuterCitadelPlateau", Vector3(0.0, -0.58, 0.0), Vector3(146.0, 0.5, 126.0), Color("1c3036"))
	create_box("CitadelFloor", Vector3(0.0, -0.25, 0.0), Vector3(112.0, 0.5, 92.0), LOWER_STONE, Vector3.ZERO, 0.06)
	create_visual_box("ShadowRouteInlay", Vector3(-36.0, 0.012, 0.0), Vector3(6.0, 0.02, 84.0), Color("4b456c"))
	create_visual_box("CrownRouteInlay", Vector3(0.0, 0.014, 0.0), Vector3(7.0, 0.024, 86.0), Color("3c7b82"))
	create_visual_box("SunRouteInlay", Vector3(36.0, 0.012, 0.0), Vector3(6.0, 0.02, 84.0), Color("8a713d"))
	create_box("NorthBoundary", Vector3(0.0, 0.85, -46.3), Vector3(112.6, 1.7, 0.65), LOWER_DARK)
	create_box("SouthBoundary", Vector3(0.0, 0.85, 46.3), Vector3(112.6, 1.7, 0.65), LOWER_DARK)
	create_box("WestBoundary", Vector3(-56.3, 0.85, 0.0), Vector3(0.65, 1.7, 92.0), LOWER_DARK)
	create_box("EastBoundary", Vector3(56.3, 0.85, 0.0), Vector3(0.65, 1.7, 92.0), LOWER_DARK)
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box("RedSpawnShield%s" % side_name, Vector3(20.0 * side, 1.35, 37.0), Vector3(13.0, 2.7, 0.8), Color("744553"))
		create_box("BlueSpawnShield%s" % side_name, Vector3(20.0 * side, 1.35, -37.0), Vector3(13.0, 2.7, 0.8), Color("315d72"))
		create_box("RedGate%s" % side_name, Vector3(30.0 * side, 1.1, 35.5), Vector3(9.0, 2.2, 0.75), PRISM_MAGENTA, Vector3(0.0, 0.32 * side, 0.0))
		create_box("BlueGate%s" % side_name, Vector3(30.0 * side, 1.1, -35.5), Vector3(9.0, 2.2, 0.75), PRISM_CYAN, Vector3(0.0, -0.32 * side, 0.0))


func _build_mid_ramparts() -> void:
	create_box("WestRampartDeck", Vector3(-36.0, MID_LEVEL, 0.0), Vector3(18.0, 0.42, 40.0), RAMPART_STEEL, Vector3.ZERO, 0.14)
	create_box("EastRampartDeck", Vector3(36.0, MID_LEVEL, 0.0), Vector3(18.0, 0.42, 40.0), RAMPART_STEEL, Vector3.ZERO, 0.14)
	create_box("NorthRampartBridge", Vector3(0.0, MID_LEVEL, -14.0), Vector3(54.0, 0.38, 4.0), Color("647986"), Vector3.ZERO, 0.14)
	create_box("SouthRampartBridge", Vector3(0.0, MID_LEVEL, 14.0), Vector3(54.0, 0.38, 4.0), Color("647986"), Vector3.ZERO, 0.14)
	for ramp_x in [-36.0, 36.0]:
		var side_name := "West" if ramp_x < 0.0 else "East"
		_create_ground_ramp("Red%sGroundRamp" % side_name, Vector3(ramp_x, 1.78, 27.0), 0.275, PRISM_MAGENTA)
		_create_ground_ramp("Blue%sGroundRamp" % side_name, Vector3(ramp_x, 1.78, -27.0), -0.275, PRISM_CYAN)
	# Outer rails and split inner rails protect the decks while leaving both crown
	# ramp landings completely open.
	_add_rail("WestOuterRail", Vector3(-45.1, 4.67, 0.0), Vector3(0.2, 0.2, 39.6), SAFETY_GOLD)
	_add_rail("EastOuterRail", Vector3(45.1, 4.67, 0.0), Vector3(0.2, 0.2, 39.6), SAFETY_GOLD)
	for deck_x in [-27.0, 27.0]:
		for segment_z in [-12.4, 12.4]:
			_add_rail("InnerRail%s_%s" % [str(deck_x), str(segment_z)], Vector3(deck_x, 4.67, segment_z), Vector3(0.2, 0.2, 14.4), SAFETY_GOLD)
	for bridge_z in [-16.1, -11.9, 11.9, 16.1]:
		_add_rail("BridgeRail%s" % str(bridge_z), Vector3(0.0, 4.67, bridge_z), Vector3(53.6, 0.2, 0.2), SAFETY_GOLD)
	# Waist-high breaks create tactical cover without turning the upper ring into
	# an opaque sniper tunnel.
	for deck_x in [-36.0, 36.0]:
		var deck_color := Color("675883") if deck_x < 0.0 else Color("8a7445")
		for deck_z in [-10.0, 0.0, 10.0]:
			if deck_z == 0.0:
				continue
			create_box("RampartCover%s_%s" % [str(deck_x), str(deck_z)], Vector3(deck_x, 4.28, deck_z), Vector3(5.2, 1.25, 0.7), deck_color, Vector3(0.0, 0.24 * signf(deck_x * deck_z), 0.0))
	create_box("NorthBridgeCover", Vector3(0.0, 4.22, -14.0), Vector3(5.0, 1.1, 0.65), Color("50747c"), Vector3(0.0, 0.28, 0.0))
	create_box("SouthBridgeCover", Vector3(0.0, 4.22, 14.0), Vector3(5.0, 1.1, 0.65), Color("6c617c"), Vector3(0.0, -0.28, 0.0))


func _build_prism_crown() -> void:
	create_box("PrismCrownDeck", Vector3(0.0, CROWN_LEVEL, 0.0), Vector3(22.0, 0.42, 16.0), CROWN_STEEL, Vector3.ZERO, 0.18)
	_create_crown_ramp("WestCrownRamp", Vector3(-18.0, 5.30, 0.0), 0.218, PRISM_VIOLET)
	_create_crown_ramp("EastCrownRamp", Vector3(18.0, 5.30, 0.0), -0.218, SAFETY_GOLD)
	_add_rail("CrownNorthRail", Vector3(0.0, 8.17, -8.1), Vector3(21.6, 0.2, 0.2), PRISM_CYAN)
	_add_rail("CrownSouthRail", Vector3(0.0, 8.17, 8.1), Vector3(21.6, 0.2, 0.2), PRISM_MAGENTA)
	for cover_position in [Vector3(-7.0, 0.0, -5.2), Vector3(7.0, 0.0, 5.2), Vector3(-7.0, 0.0, 5.2), Vector3(7.0, 0.0, -5.2)]:
		var accent := PRISM_CYAN if cover_position.z < 0.0 else PRISM_MAGENTA
		create_box(
			"CrownCover%s_%s" % [str(cover_position.x), str(cover_position.z)],
			Vector3(cover_position.x, CROWN_LEVEL + 0.72, cover_position.z),
			Vector3(3.3, 1.25, 0.65), accent,
			Vector3(0.0, 0.34 * signf(cover_position.x * cover_position.z), 0.0)
		)
	# The suspended color prisms make the top level recognizable from every route
	# while leaving the center objective and its paintball sightlines open.
	create_visual_box("CyanPrismFall", Vector3(-4.2, 10.0, -6.8), Vector3(0.55, 5.0, 0.55), PRISM_CYAN, Vector3(0.0, 0.0, 0.18))
	create_visual_box("MagentaPrismFall", Vector3(4.2, 10.0, 6.8), Vector3(0.55, 5.0, 0.55), PRISM_MAGENTA, Vector3(0.0, 0.0, -0.18))
	create_visual_box("CrownBanner", Vector3(0.0, 11.4, 0.0), Vector3(7.0, 0.4, 0.4), SAFETY_GOLD)


func _create_ground_ramp(ramp_name: String, ramp_position: Vector3, pitch: float, color: Color) -> void:
	create_box(ramp_name, ramp_position, Vector3(5.2, 0.42, 14.2), color, Vector3(pitch, 0.0, 0.0), 0.12)
	create_visual_box(ramp_name + "StripeA", ramp_position + Vector3(-2.05, 0.24, 0.0), Vector3(0.13, 0.04, 13.8), SAFETY_GOLD, Vector3(pitch, 0.0, 0.0))
	create_visual_box(ramp_name + "StripeB", ramp_position + Vector3(2.05, 0.24, 0.0), Vector3(0.13, 0.04, 13.8), SAFETY_GOLD, Vector3(pitch, 0.0, 0.0))


func _create_crown_ramp(ramp_name: String, ramp_position: Vector3, roll: float, color: Color) -> void:
	create_box(ramp_name, ramp_position, Vector3(16.5, 0.42, 4.6), color, Vector3(0.0, 0.0, roll), 0.16)
	create_visual_box(ramp_name + "StripeA", ramp_position + Vector3(0.0, 0.24, -1.75), Vector3(16.0, 0.04, 0.13), SAFETY_GOLD, Vector3(0.0, 0.0, roll))
	create_visual_box(ramp_name + "StripeB", ramp_position + Vector3(0.0, 0.24, 1.75), Vector3(16.0, 0.04, 0.13), SAFETY_GOLD, Vector3(0.0, 0.0, roll))


func _build_lower_arcade_cover() -> void:
	create_open_frame_model_cover("WestArcadeGate", FACTORY_ROOT + "machine-fortified.glb", Vector3(-18.0, 0.0, -18.0), Vector3.ONE * 2.7, Vector3(4.2, 3.7, 4.8), Vector2(2.4, 2.2), Vector3(0.0, 0.45, 0.0))
	create_open_frame_model_cover("EastArcadeGate", FACTORY_ROOT + "machine-fortified.glb", Vector3(18.0, 0.0, 18.0), Vector3.ONE * 2.7, Vector3(4.2, 3.7, 4.8), Vector2(2.4, 2.2), Vector3(0.0, -0.45, 0.0))
	var crate_layout: Array[Array] = [
		["Northwest", Vector3(-46.0, 0.0, -27.0), 0.35],
		["Northeast", Vector3(46.0, 0.0, -27.0), -0.35],
		["Southwest", Vector3(-46.0, 0.0, 27.0), -0.35],
		["Southeast", Vector3(46.0, 0.0, 27.0), 0.35],
	]
	for crate in crate_layout:
		create_model_cover(
			"%sCrateBastion" % str(crate[0]), FACTORY_ROOT + "box-wide.glb",
			crate[1] as Vector3, Vector3.ONE * 3.4, Vector3(4.8, 2.1, 4.0),
			Vector3(0.0, float(crate[2]), 0.0)
		)
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box("NorthArcadeBlind%s" % side_name, Vector3(10.0 * side, 1.15, -26.0), Vector3(7.5, 2.3, 0.8), Color("4d6d73"), Vector3(0.0, 0.45 * side, 0.0))
		create_box("SouthArcadeBlind%s" % side_name, Vector3(10.0 * side, 1.15, 26.0), Vector3(7.5, 2.3, 0.8), Color("69536c"), Vector3(0.0, -0.45 * side, 0.0))
	create_cylinder("CyanPaintSilo", Vector3(-25.0, 1.65, 7.0), 1.35, 3.3, PRISM_CYAN)
	create_cylinder("MagentaPaintSilo", Vector3(25.0, 1.65, -7.0), 1.35, 3.3, PRISM_MAGENTA)


func _build_structural_supports() -> void:
	var support_positions: Array[Vector3] = [
		Vector3(-43.0, 1.75, -15.0), Vector3(-29.0, 1.75, -15.0),
		Vector3(-43.0, 1.75, 15.0), Vector3(-29.0, 1.75, 15.0),
		Vector3(43.0, 1.75, -15.0), Vector3(29.0, 1.75, -15.0),
		Vector3(43.0, 1.75, 15.0), Vector3(29.0, 1.75, 15.0),
		Vector3(-8.0, 3.5, -5.8), Vector3(8.0, 3.5, -5.8),
		Vector3(-8.0, 3.5, 5.8), Vector3(8.0, 3.5, 5.8),
	]
	for index in support_positions.size():
		var support_position := support_positions[index]
		var size := Vector3(0.9, 3.5, 0.9) if index < 8 else Vector3(0.8, 7.0, 0.8)
		var color := LOWER_DARK if index < 8 else Color("405867")
		create_visual_box("CitadelSupport%d" % index, support_position, size, color)
		_add_grouped_box(_support_collision, "SupportCollision%d" % index, support_position, size)


func _build_citadel_scenery() -> void:
	# Tall exterior modules establish the fortress silhouette but remain outside
	# the authoritative play boundary, so their simplified art never lies about
	# where a player or paintball can travel.
	for index in 4:
		var z := -30.0 + float(index) * 20.0
		create_model_prop("WestCitadelTower%d" % index, FACTORY_ROOT + "structure-high.glb", Vector3(-59.0, 0.0, z), Vector3.ONE * 2.5, Vector3(0.0, PI * 0.5, 0.0), 125.0)
		create_model_prop("EastCitadelTower%d" % index, FACTORY_ROOT + "structure-high.glb", Vector3(59.0, 0.0, z), Vector3.ONE * 2.5, Vector3(0.0, -PI * 0.5, 0.0), 125.0)
	for index in 4:
		var x := -48.0 + float(index) * 32.0
		var model_name := "rock_largeA.glb" if index % 2 == 0 else "rock_largeC.glb"
		create_model_prop("CitadelCliff%d" % index, NATURE_ROOT + model_name, Vector3(x, 0.0, -51.5 - float(index % 2) * 2.0), Vector3.ONE * 5.2, Vector3(0.0, float(index) * 0.37, 0.0), 125.0)


func _add_rail(rail_name: String, rail_position: Vector3, rail_size: Vector3, color: Color) -> void:
	create_visual_box(rail_name, rail_position, rail_size, color)
	_add_grouped_box(_rail_collision, rail_name + "Collision", rail_position, rail_size)
	var horizontal_x := rail_size.x > rail_size.z
	var length := rail_size.x if horizontal_x else rail_size.z
	var steps := maxi(2, int(ceil(length / 10.0)))
	for index in range(steps + 1):
		var ratio := float(index) / float(steps)
		var offset := lerpf(-length * 0.5, length * 0.5, ratio)
		var post_position := rail_position + (Vector3(offset, -0.48, 0.0) if horizontal_x else Vector3(0.0, -0.48, offset))
		create_visual_box("%sPost%d" % [rail_name, index], post_position, Vector3(0.16, 1.12, 0.16), color)


func _add_grouped_box(body: StaticBody3D, shape_name: String, shape_position: Vector3, shape_size: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.name = shape_name
	collision.position = shape_position
	var shape := BoxShape3D.new()
	shape.size = shape_size
	collision.shape = shape
	body.add_child(collision)
