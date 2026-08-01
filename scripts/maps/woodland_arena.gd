class_name WoodlandArena
extends PaintballArena
## Wider natural arena with rock, timber, creek, and flanking routes.

const NATURE_ROOT := "res://assets/models/kenney/nature/"


func build_arena() -> void:
	arena_half_width = 44.0
	arena_half_depth = 35.0
	team_spawn_depth = 30.5
	_build_ground()
	_build_cover()
	_build_forest()
	create_route_markings([
		{"id": "a", "name": "West Trail", "x": -30.0},
		{"id": "b", "name": "Creek Bridge", "x": 0.0},
		{"id": "c", "name": "East Trail", "x": 30.0},
	], 28.5, -28.5)
	create_label("ArenaTitle", Vector3(0.0, 3.2, 34.35), "WOODLAND CROSSING  /  BIG WOODS", Color("f7e9ac"))


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "West Trail", Vector3(-32.0, 0.08, 9.0), 4.0),
		_objective_zone("bravo", "Creek Bridge", Vector3(0.0, 0.18, 0.0), 4.2),
		_objective_zone("charlie", "East Trail", Vector3(32.0, 0.08, -9.0), 4.0),
	]


func _build_ground() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.45, 0.0), Vector3(118.0, 0.4, 98.0), Color("1f3c30"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(88.0, 0.5, 70.0), Color("567947"))
	create_visual_box("Creek", Vector3(0.0, 0.012, 0.0), Vector3(87.0, 0.02, 3.2), Color("3189a3"))
	create_visual_box("NorthTrail", Vector3(0.0, 0.015, -17.0), Vector3(78.0, 0.022, 3.0), Color("8c724d"))
	create_visual_box("SouthTrail", Vector3(0.0, 0.015, 17.0), Vector3(78.0, 0.022, 3.0), Color("8c724d"))
	create_box("CenterBridge", Vector3(0.0, 0.08, 0.0), Vector3(7.0, 0.16, 4.2), Color("8f653d"))
	create_box("WestFootbridge", Vector3(-28.0, 0.08, 0.0), Vector3(5.5, 0.16, 4.2), Color("82613f"))
	create_box("EastFootbridge", Vector3(28.0, 0.08, 0.0), Vector3(5.5, 0.16, 4.2), Color("82613f"))
	create_box("NorthBoundary", Vector3(0.0, 0.7, -35.25), Vector3(88.5, 1.4, 0.55), Color("284a3b"))
	create_box("SouthBoundary", Vector3(0.0, 0.7, 35.25), Vector3(88.5, 1.4, 0.55), Color("284a3b"))
	create_box("WestBoundary", Vector3(-44.25, 0.7, 0.0), Vector3(0.55, 1.4, 70.0), Color("284a3b"))
	create_box("EastBoundary", Vector3(44.25, 0.7, 0.0), Vector3(0.55, 1.4, 70.0), Color("284a3b"))
	create_box("RedGroveShield", Vector3(0.0, 1.25, 27.0), Vector3(22.0, 2.5, 0.8), Color("6d4b43"))
	create_box("BlueGroveShield", Vector3(0.0, 1.25, -27.0), Vector3(22.0, 2.5, 0.8), Color("31566a"))


func _build_cover() -> void:
	create_model_cover("WestLogCover", NATURE_ROOT + "log_stackLarge.glb", Vector3(-27.0, 0.0, 18.0), Vector3.ONE * 4.8, Vector3(3.8, 1.8, 3.8), Vector3(0.0, 0.35, 0.0))
	create_model_cover("EastLogCover", NATURE_ROOT + "log_stackLarge.glb", Vector3(27.0, 0.0, -18.0), Vector3.ONE * 4.8, Vector3(3.8, 1.8, 3.8), Vector3(0.0, -0.35, 0.0))
	create_model_cover("NorthwestRock", NATURE_ROOT + "rock_largeA.glb", Vector3(-28.0, 0.0, -15.0), Vector3.ONE * 4.5, Vector3(4.0, 1.4, 4.5), Vector3(0.0, 0.5, 0.0))
	create_model_cover("SoutheastRock", NATURE_ROOT + "rock_largeC.glb", Vector3(28.0, 0.0, 15.0), Vector3.ONE * 4.3, Vector3(4.5, 1.5, 4.2), Vector3(0.0, -0.45, 0.0))
	create_model_cover("WestTallRock", NATURE_ROOT + "rock_tallB.glb", Vector3(-14.0, 0.0, -4.0), Vector3.ONE * 3.8, Vector3(2.8, 3.2, 3.0), Vector3(0.0, 0.2, 0.0))
	create_model_cover("EastTallRock", NATURE_ROOT + "rock_tallB.glb", Vector3(14.0, 0.0, 4.0), Vector3.ONE * 3.8, Vector3(2.8, 3.2, 3.0), Vector3(0.0, -0.2, 0.0))
	create_box("BridgeWestWall", Vector3(-6.0, 0.75, 0.0), Vector3(3.0, 1.5, 0.55), Color("735438"), Vector3(0.0, 0.18, 0.0))
	create_box("BridgeEastWall", Vector3(6.0, 0.75, 0.0), Vector3(3.0, 1.5, 0.55), Color("735438"), Vector3(0.0, -0.18, 0.0))
	create_capsule_bunker("NorthFieldBunker", Vector3(0.0, 1.45, -20.0), 1.0, 2.9, Color("e79a48"))
	create_capsule_bunker("SouthFieldBunker", Vector3(0.0, 1.45, 20.0), 1.0, 2.9, Color("4ca7d8"))
	# Layered trail cover creates several short, understandable moves instead of
	# one exposed charge through the centre of the woods.
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_model_cover("OuterLog%s" % side_name, NATURE_ROOT + "log_stack.glb", Vector3(37.0 * side, 0.0, 6.0 * side), Vector3.ONE * 4.5, Vector3(3.2, 1.6, 3.4), Vector3(0.0, 0.6 * side, 0.0))
		create_model_cover("HomeRockRed%s" % side_name, NATURE_ROOT + "rock_largeA.glb", Vector3(20.0 * side, 0.0, 26.0), Vector3.ONE * 4.0, Vector3(3.6, 1.35, 4.0))
		create_model_cover("HomeRockBlue%s" % side_name, NATURE_ROOT + "rock_largeC.glb", Vector3(20.0 * side, 0.0, -26.0), Vector3.ONE * 4.0, Vector3(3.8, 1.35, 4.0))
		create_box("TrailBlind%s" % side_name, Vector3(34.0 * side, 0.85, -23.0 * side), Vector3(5.5, 1.7, 0.65), Color("6f593f"), Vector3(0.0, 0.45 * side, 0.0))
		create_capsule_bunker("CreekMarker%s" % side_name, Vector3(21.0 * side, 1.2, 5.0 * side), 0.85, 2.4, Color("b88746"))
	var stepping_cover: Array[Array] = [
		["A", Vector3(-36.0, 0.0, -8.0), 0.35],
		["B", Vector3(-24.0, 0.0, 7.0), -0.5],
		["C", Vector3(-9.0, 0.0, -24.0), 0.62],
		["D", Vector3(8.0, 0.0, 25.0), -0.62],
		["E", Vector3(23.0, 0.0, -8.0), 0.48],
		["F", Vector3(36.0, 0.0, 9.0), -0.35],
	]
	for entry in stepping_cover:
		create_model_cover(
			"SteppingLog%s" % str(entry[0]),
			NATURE_ROOT + "log_stack.glb",
			entry[1] as Vector3,
			Vector3.ONE * 4.2,
			Vector3(3.4, 1.55, 2.6),
			Vector3(0.0, float(entry[2]), 0.0)
		)


func _build_forest() -> void:
	var tree_models: Array[String] = ["tree_pineTallA.glb", "tree_pineTallC.glb", "tree_oak.glb", "tree_default.glb"]
	for index in 24:
		var side := -1.0 if index % 2 == 0 else 1.0
		var lane := float(index / 2)
		var x := side * (48.0 + float(index % 3) * 2.5)
		var z := -38.0 + lane * 6.8
		var scale_value := 4.0 + float(index % 4) * 0.45
		create_model_prop(
			"ForestTree%d" % index,
			NATURE_ROOT + tree_models[index % tree_models.size()],
			Vector3(x, 0.0, z),
			Vector3.ONE * scale_value,
			Vector3(0.0, float(index) * 0.63, 0.0)
		)
	for index in 10:
		var x := -42.0 + float(index) * 9.3
		create_model_prop(
			"NorthTree%d" % index,
			NATURE_ROOT + tree_models[(index + 1) % tree_models.size()],
			Vector3(x, 0.0, -40.0 - float(index % 2) * 2.0),
			Vector3.ONE * (4.2 + float(index % 3) * 0.4),
			Vector3(0.0, float(index) * 0.4, 0.0)
		)
	for index in 8:
		create_model_prop(
			"CreekBush%d" % index,
			NATURE_ROOT + ("plant_bushLarge.glb" if index % 2 == 0 else "plant_bushSmall.glb"),
			Vector3(-35.0 + float(index) * 10.0, 0.0, -3.0 if index % 2 == 0 else 3.0),
			Vector3.ONE * 3.2
		)
