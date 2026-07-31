class_name WoodlandArena
extends PaintballArena
## Wider natural arena with rock, timber, creek, and flanking routes.

const NATURE_ROOT := "res://assets/models/kenney/nature/"


func build_arena() -> void:
	arena_half_width = 20.0
	arena_half_depth = 17.0
	team_spawn_depth = 14.0
	_build_ground()
	_build_cover()
	_build_forest()
	create_label("ArenaTitle", Vector3(0.0, 3.2, 16.35), "WOODLAND CROSSING", Color("f7e9ac"))


func _build_ground() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.45, 0.0), Vector3(70.0, 0.4, 64.0), Color("1f3c30"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(40.0, 0.5, 34.0), Color("567947"))
	create_visual_box("Creek", Vector3(0.0, 0.012, 0.0), Vector3(39.0, 0.02, 2.5), Color("3189a3"))
	create_visual_box("NorthTrail", Vector3(0.0, 0.015, -8.0), Vector3(33.0, 0.022, 2.2), Color("8c724d"))
	create_visual_box("SouthTrail", Vector3(0.0, 0.015, 8.0), Vector3(33.0, 0.022, 2.2), Color("8c724d"))
	create_box("Bridge", Vector3(0.0, 0.08, 0.0), Vector3(6.0, 0.16, 3.4), Color("8f653d"))
	create_box("NorthBoundary", Vector3(0.0, 0.65, -17.2), Vector3(40.5, 1.3, 0.55), Color("284a3b"))
	create_box("SouthBoundary", Vector3(0.0, 0.65, 17.2), Vector3(40.5, 1.3, 0.55), Color("284a3b"))
	create_box("WestBoundary", Vector3(-20.2, 0.65, 0.0), Vector3(0.55, 1.3, 34.0), Color("284a3b"))
	create_box("EastBoundary", Vector3(20.2, 0.65, 0.0), Vector3(0.55, 1.3, 34.0), Color("284a3b"))


func _build_cover() -> void:
	create_model_cover("WestLogCover", NATURE_ROOT + "log_stackLarge.glb", Vector3(-12.0, 0.0, 8.0), Vector3.ONE * 4.2, Vector3(3.0, 1.55, 3.0), Vector3(0.0, 0.35, 0.0))
	create_model_cover("EastLogCover", NATURE_ROOT + "log_stackLarge.glb", Vector3(12.0, 0.0, -8.0), Vector3.ONE * 4.2, Vector3(3.0, 1.55, 3.0), Vector3(0.0, -0.35, 0.0))
	create_model_cover("NorthwestRock", NATURE_ROOT + "rock_largeA.glb", Vector3(-12.5, 0.0, -7.2), Vector3.ONE * 3.7, Vector3(3.0, 1.1, 3.7), Vector3(0.0, 0.5, 0.0))
	create_model_cover("SoutheastRock", NATURE_ROOT + "rock_largeC.glb", Vector3(12.5, 0.0, 7.2), Vector3.ONE * 3.5, Vector3(3.8, 1.2, 3.6), Vector3(0.0, -0.45, 0.0))
	create_model_cover("WestTallRock", NATURE_ROOT + "rock_tallB.glb", Vector3(-6.5, 0.0, -1.8), Vector3.ONE * 3.2, Vector3(2.4, 2.8, 2.5), Vector3(0.0, 0.2, 0.0))
	create_model_cover("EastTallRock", NATURE_ROOT + "rock_tallB.glb", Vector3(6.5, 0.0, 1.8), Vector3.ONE * 3.2, Vector3(2.4, 2.8, 2.5), Vector3(0.0, -0.2, 0.0))
	create_box("BridgeWestWall", Vector3(-4.8, 0.75, 0.0), Vector3(2.5, 1.5, 0.55), Color("735438"), Vector3(0.0, 0.18, 0.0))
	create_box("BridgeEastWall", Vector3(4.8, 0.75, 0.0), Vector3(2.5, 1.5, 0.55), Color("735438"), Vector3(0.0, -0.18, 0.0))
	create_capsule_bunker("NorthFieldBunker", Vector3(0.0, 1.3, -9.0), 0.9, 2.6, Color("e79a48"))
	create_capsule_bunker("SouthFieldBunker", Vector3(0.0, 1.3, 9.0), 0.9, 2.6, Color("4ca7d8"))


func _build_forest() -> void:
	var tree_models: Array[String] = ["tree_pineTallA.glb", "tree_pineTallC.glb", "tree_oak.glb", "tree_default.glb"]
	for index in 24:
		var side := -1.0 if index % 2 == 0 else 1.0
		var lane := float(index / 2)
		var x := side * (23.0 + float(index % 3) * 2.0)
		var z := -22.0 + lane * 4.0
		var scale_value := 4.0 + float(index % 4) * 0.45
		create_model_prop(
			"ForestTree%d" % index,
			NATURE_ROOT + tree_models[index % tree_models.size()],
			Vector3(x, 0.0, z),
			Vector3.ONE * scale_value,
			Vector3(0.0, float(index) * 0.63, 0.0)
		)
	for index in 10:
		var x := -22.0 + float(index) * 4.8
		create_model_prop(
			"NorthTree%d" % index,
			NATURE_ROOT + tree_models[(index + 1) % tree_models.size()],
			Vector3(x, 0.0, -22.0 - float(index % 2) * 2.0),
			Vector3.ONE * (4.2 + float(index % 3) * 0.4),
			Vector3(0.0, float(index) * 0.4, 0.0)
		)
	for index in 8:
		create_model_prop(
			"CreekBush%d" % index,
			NATURE_ROOT + ("plant_bushLarge.glb" if index % 2 == 0 else "plant_bushSmall.glb"),
			Vector3(-17.0 + float(index) * 4.8, 0.0, -2.2 if index % 2 == 0 else 2.2),
			Vector3.ONE * 3.2
		)
