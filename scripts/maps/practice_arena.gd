class_name PracticeArena
extends PaintballArena
## Tournament-style practice field with primitive authoritative collision and a
## lightweight CC0 nature backdrop.

const NATURE_ROOT := "res://assets/models/kenney/nature/"


func build_arena() -> void:
	_build_floor_and_bounds()
	_build_tournament_cover()
	_build_nature_backdrop()
	_build_signs()


func _build_floor_and_bounds() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.42, 0.0), Vector3(58.0, 0.35, 54.0), Color("294c3b"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(32.0, 0.5, 28.0), Color("4f874d"))
	create_visual_box("CenterLine", Vector3(0.0, 0.012, 0.0), Vector3(29.5, 0.018, 0.09), Color("d6ead8"))
	create_visual_box("RedStartLine", Vector3(0.0, 0.014, 11.2), Vector3(24.0, 0.02, 0.13), Color("ff6f7d"))
	create_visual_box("BlueStartLine", Vector3(0.0, 0.014, -11.2), Vector3(24.0, 0.02, 0.13), Color("42caff"))
	create_box("NorthBarrier", Vector3(0.0, 0.55, -14.2), Vector3(32.6, 1.1, 0.5), Color("18334a"))
	create_box("SouthBarrier", Vector3(0.0, 0.55, 14.2), Vector3(32.6, 1.1, 0.5), Color("18334a"))
	create_box("WestBarrier", Vector3(-16.2, 0.55, 0.0), Vector3(0.5, 1.1, 28.0), Color("18334a"))
	create_box("EastBarrier", Vector3(16.2, 0.55, 0.0), Vector3(0.5, 1.1, 28.0), Color("18334a"))
	create_box("SpawnBackstop", Vector3(0.0, 1.0, 13.05), Vector3(8.5, 2.0, 0.6), Color("1e7690"))


func _build_tournament_cover() -> void:
	create_capsule_bunker("OrangeTemple", Vector3(-10.6, 1.7, -7.7), 1.1, 3.4, Color("f39c4a"))
	create_capsule_bunker("PurpleTemple", Vector3(10.6, 1.7, -7.7), 1.1, 3.4, Color("8f73dc"))
	create_capsule_bunker("YellowSnake", Vector3(-5.3, 0.72, 5.6), 0.72, 4.8, Color("f2c95c"), Vector3(0.0, 0.25, PI * 0.5))
	create_capsule_bunker("CoralSnake", Vector3(5.4, 0.72, 5.0), 0.72, 4.8, Color("f26072"), Vector3(0.0, -0.22, PI * 0.5))
	create_cone_bunker("LeftDorito", Vector3(-3.6, 1.35, -2.2), 1.35, 2.7, Color("24b99a"))
	create_cone_bunker("RightDorito", Vector3(3.6, 1.35, -2.2), 1.35, 2.7, Color("24b99a"))
	create_cylinder("BlueCanA", Vector3(-8.0, 0.8, 0.9), 0.72, 1.6, Color("258fd0"))
	create_cylinder("BlueCanB", Vector3(-6.55, 0.8, 0.45), 0.72, 1.6, Color("35b8e4"))
	create_cylinder("RedCanA", Vector3(8.0, 0.8, 0.35), 0.72, 1.6, Color("db4d62"))
	create_cylinder("RedCanB", Vector3(6.55, 0.8, 0.7), 0.72, 1.6, Color("f1735c"))
	create_box("LeftWing", Vector3(-12.3, 0.65, -1.8), Vector3(4.0, 1.3, 0.58), Color("50c58f"), Vector3(0.0, 0.35, 0.0))
	create_box("RightWing", Vector3(12.3, 0.65, -1.8), Vector3(4.0, 1.3, 0.58), Color("50c58f"), Vector3(0.0, -0.35, 0.0))


func _build_nature_backdrop() -> void:
	var tree_layout: Array[Array] = [
		["tree_pineTallA.glb", Vector3(-22.0, 0.0, -21.0), 5.2],
		["tree_pineTallC.glb", Vector3(-17.5, 0.0, -19.0), 4.6],
		["tree_oak.glb", Vector3(-12.0, 0.0, -21.5), 5.3],
		["tree_default.glb", Vector3(-6.0, 0.0, -20.0), 4.7],
		["tree_pineTallA.glb", Vector3(0.0, 0.0, -22.0), 5.4],
		["tree_oak.glb", Vector3(6.5, 0.0, -20.5), 5.1],
		["tree_pineTallC.glb", Vector3(13.0, 0.0, -21.0), 4.8],
		["tree_default.glb", Vector3(19.5, 0.0, -19.5), 5.0],
		["tree_pineTallA.glb", Vector3(22.0, 0.0, -11.5), 4.7],
		["tree_oak.glb", Vector3(-21.5, 0.0, -9.0), 4.8],
		["tree_default.glb", Vector3(21.0, 0.0, 5.0), 4.5],
		["tree_pineTallC.glb", Vector3(-21.0, 0.0, 7.0), 4.4],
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
		var x := -14.0 + float(index) * 4.0
		create_model_prop(
			"NorthFence%d" % index,
			NATURE_ROOT + "fence_simple.glb",
			Vector3(x, 1.05, -14.45),
			Vector3.ONE * 4.0
		)
	create_model_prop("WestRock", NATURE_ROOT + "rock_largeA.glb", Vector3(-18.8, 0.0, -3.0), Vector3.ONE * 3.2)
	create_model_prop("EastRock", NATURE_ROOT + "rock_largeC.glb", Vector3(18.5, 0.0, 2.0), Vector3.ONE * 3.0)
	create_model_prop("NorthBushA", NATURE_ROOT + "plant_bushLarge.glb", Vector3(-8.0, 0.0, -15.3), Vector3.ONE * 4.0)
	create_model_prop("NorthBushB", NATURE_ROOT + "plant_bushLarge.glb", Vector3(8.0, 0.0, -15.3), Vector3.ONE * 4.0)


func _build_signs() -> void:
	create_label("WelcomeSign", Vector3(0.0, 2.5, 12.72), "PAINTBALL PARTY  /  PRACTICE FIELD", Color("fff1a8"))
	create_label("RedSpawnSign", Vector3(-13.4, 2.0, 12.85), "RED START", Color("ff9eaa"))
	create_label("BlueSpawnSign", Vector3(13.4, 2.0, -12.85), "BLUE START", Color("9ee7ff"))
