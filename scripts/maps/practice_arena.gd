class_name PracticeArena
extends PaintballArena
## Tournament-style practice field with primitive authoritative collision and a
## lightweight CC0 nature backdrop.

const NATURE_ROOT := "res://assets/models/kenney/nature/"


func build_arena() -> void:
	arena_half_width = 36.0
	arena_half_depth = 28.0
	team_spawn_depth = 24.5
	_build_floor_and_bounds()
	_build_tournament_cover()
	_build_nature_backdrop()
	_build_signs()
	create_route_markings([
		{"id": "a", "name": "Snake Side", "x": -24.0},
		{"id": "b", "name": "Center Field", "x": 0.0},
		{"id": "c", "name": "Temple Side", "x": 24.0},
	], 22.8, -22.8)


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "Snake Side", Vector3(-25.0, 0.08, 7.5), 3.8),
		_objective_zone("bravo", "Center Field", Vector3(0.0, 0.08, 0.0), 4.0),
		_objective_zone("charlie", "Temple Side", Vector3(25.0, 0.08, -7.5), 3.8),
	]


func _build_floor_and_bounds() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.42, 0.0), Vector3(100.0, 0.35, 84.0), Color("294c3b"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(72.0, 0.5, 56.0), Color("4f874d"))
	create_visual_box("CenterLine", Vector3(0.0, 0.012, 0.0), Vector3(68.5, 0.018, 0.09), Color("d6ead8"))
	create_visual_box("RedStartLine", Vector3(0.0, 0.014, 24.45), Vector3(55.0, 0.02, 0.13), Color("ff6f7d"))
	create_visual_box("BlueStartLine", Vector3(0.0, 0.014, -24.45), Vector3(55.0, 0.02, 0.13), Color("42caff"))
	create_box("NorthBarrier", Vector3(0.0, 0.7, -28.25), Vector3(72.6, 1.4, 0.5), Color("18334a"))
	create_box("SouthBarrier", Vector3(0.0, 0.7, 28.25), Vector3(72.6, 1.4, 0.5), Color("18334a"))
	create_box("WestBarrier", Vector3(-36.25, 0.7, 0.0), Vector3(0.5, 1.4, 56.0), Color("18334a"))
	create_box("EastBarrier", Vector3(36.25, 0.7, 0.0), Vector3(0.5, 1.4, 56.0), Color("18334a"))
	# Home shields prevent the opposite team from seeing children the instant
	# they spawn. Wide exits on both sides let them choose a route calmly.
	create_box("RedSpawnShield", Vector3(0.0, 1.2, 21.2), Vector3(20.0, 2.4, 0.75), Color("9a4b58"))
	create_box("BlueSpawnShield", Vector3(0.0, 1.2, -21.2), Vector3(20.0, 2.4, 0.75), Color("326b87"))


func _build_tournament_cover() -> void:
	create_capsule_bunker("OrangeTemple", Vector3(-24.0, 1.9, -14.0), 1.25, 3.8, Color("f39c4a"))
	create_capsule_bunker("PurpleTemple", Vector3(24.0, 1.9, -14.0), 1.25, 3.8, Color("8f73dc"))
	create_capsule_bunker("YellowSnake", Vector3(-12.0, 0.82, 11.5), 0.82, 6.4, Color("f2c95c"), Vector3(0.0, 0.25, PI * 0.5))
	create_capsule_bunker("CoralSnake", Vector3(12.0, 0.82, 11.0), 0.82, 6.4, Color("f26072"), Vector3(0.0, -0.22, PI * 0.5))
	create_cone_bunker("LeftDorito", Vector3(-8.0, 1.55, -5.0), 1.55, 3.1, Color("24b99a"))
	create_cone_bunker("RightDorito", Vector3(8.0, 1.55, -5.0), 1.55, 3.1, Color("24b99a"))
	create_cylinder("BlueCanA", Vector3(-18.0, 0.9, 2.0), 0.82, 1.8, Color("258fd0"))
	create_cylinder("BlueCanB", Vector3(-16.1, 0.9, 1.35), 0.82, 1.8, Color("35b8e4"))
	create_cylinder("RedCanA", Vector3(18.0, 0.9, -1.4), 0.82, 1.8, Color("db4d62"))
	create_cylinder("RedCanB", Vector3(16.1, 0.9, -2.0), 0.82, 1.8, Color("f1735c"))
	create_box("LeftWing", Vector3(-29.0, 0.75, -4.0), Vector3(5.5, 1.5, 0.7), Color("50c58f"), Vector3(0.0, 0.35, 0.0))
	create_box("RightWing", Vector3(29.0, 0.75, -4.0), Vector3(5.5, 1.5, 0.7), Color("50c58f"), Vector3(0.0, -0.35, 0.0))
	# A second and third cover stage break the long field into readable choices.
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_capsule_bunker("RedHome%s" % side_name, Vector3(24.0 * side, 1.35, 19.0), 1.0, 2.7, Color("ed6975"))
		create_capsule_bunker("BlueHome%s" % side_name, Vector3(24.0 * side, 1.35, -19.0), 1.0, 2.7, Color("4aaee0"))
		create_box("MidfieldWall%s" % side_name, Vector3(28.0 * side, 0.8, 7.0 * side), Vector3(5.2, 1.6, 0.75), Color("dda84c"), Vector3(0.0, -0.42 * side, 0.0))
		create_cylinder("NearCenterCan%s" % side_name, Vector3(4.0 * side, 1.05, 14.5 * side), 0.95, 2.1, Color("6c8de4" if side < 0.0 else "e77a62"))
	create_box("CenterBreak", Vector3(0.0, 1.05, 2.0), Vector3(7.0, 2.1, 0.8), Color("328f86"), Vector3(0.0, 0.7, 0.0))


func _build_nature_backdrop() -> void:
	var tree_layout: Array[Array] = [
		["tree_pineTallA.glb", Vector3(-43.0, 0.0, -37.0), 5.2],
		["tree_pineTallC.glb", Vector3(-34.0, 0.0, -36.0), 4.6],
		["tree_oak.glb", Vector3(-25.0, 0.0, -38.0), 5.3],
		["tree_default.glb", Vector3(-13.0, 0.0, -36.0), 4.7],
		["tree_pineTallA.glb", Vector3(0.0, 0.0, -39.0), 5.4],
		["tree_oak.glb", Vector3(13.0, 0.0, -36.5), 5.1],
		["tree_pineTallC.glb", Vector3(25.0, 0.0, -38.0), 4.8],
		["tree_default.glb", Vector3(36.0, 0.0, -36.0), 5.0],
		["tree_pineTallA.glb", Vector3(43.0, 0.0, -22.0), 4.7],
		["tree_oak.glb", Vector3(-43.0, 0.0, -16.0), 4.8],
		["tree_default.glb", Vector3(42.0, 0.0, 12.0), 4.5],
		["tree_pineTallC.glb", Vector3(-42.0, 0.0, 14.0), 4.4],
	]
	for index in tree_layout.size():
		var entry := tree_layout[index]
		var scale_value := float(entry[2])
		create_model_prop(
			"BackdropTree%d" % index,
			NATURE_ROOT + str(entry[0]),
			entry[1] as Vector3,
			Vector3.ONE * scale_value,
			Vector3(0.0, float(index) * 0.47, 0.0)
		)
	for index in 8:
		var x := -28.0 + float(index) * 8.0
		create_model_prop(
			"NorthFence%d" % index,
			NATURE_ROOT + "fence_simple.glb",
			Vector3(x, 1.05, -28.45),
			Vector3(2.0, 4.0, 4.0)
		)
	create_model_prop("WestRock", NATURE_ROOT + "rock_largeA.glb", Vector3(-40.0, 0.0, -6.0), Vector3.ONE * 3.2)
	create_model_prop("EastRock", NATURE_ROOT + "rock_largeC.glb", Vector3(40.0, 0.0, 5.0), Vector3.ONE * 3.0)
	create_model_prop("NorthBushA", NATURE_ROOT + "plant_bushLarge.glb", Vector3(-18.0, 0.0, -29.3), Vector3.ONE * 4.0)
	create_model_prop("NorthBushB", NATURE_ROOT + "plant_bushLarge.glb", Vector3(18.0, 0.0, -29.3), Vector3.ONE * 4.0)


func _build_signs() -> void:
	create_label("WelcomeSign", Vector3(0.0, 2.8, 27.65), "FAMILY PAINTBALL SHOWDOWN  /  PRACTICE FIELD", Color("fff1a8"))
	create_label("RedSpawnSign", Vector3(-29.5, 2.0, 27.6), "RED START", Color("ff9eaa"))
	create_label("BlueSpawnSign", Vector3(29.5, 2.0, -27.6), "BLUE START", Color("9ee7ff"))
