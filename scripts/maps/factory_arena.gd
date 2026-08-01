class_name FactoryArena
extends PaintballArena
## Symmetrical industrial arena using modular CC0 factory props and simple collision.

const FACTORY_ROOT := "res://assets/models/kenney/factory/"


func build_arena() -> void:
	arena_half_width = 42.0
	arena_half_depth = 32.0
	team_spawn_depth = 28.0
	_build_floor_and_shell()
	_build_factory_cover()
	_build_backdrop()
	create_route_markings([
		{"id": "a", "name": "Solvent Bay", "x": -29.0},
		{"id": "b", "name": "Mixing Floor", "x": 0.0},
		{"id": "c", "name": "Packing Bay", "x": 29.0},
	], 26.0, -26.0)
	create_label("ArenaTitle", Vector3(0.0, 3.0, 31.35), "COLORWORKS DEPOT  /  MAIN YARD", Color("ffd56b"))


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "Solvent Bay", Vector3(-30.0, 0.08, -15.0), 4.0),
		_objective_zone("bravo", "Mixing Floor", Vector3(0.0, 0.08, 0.0), 4.2),
		_objective_zone("charlie", "Packing Bay", Vector3(30.0, 0.08, 15.0), 4.0),
	]


func _build_floor_and_shell() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.48, 0.0), Vector3(112.0, 0.4, 92.0), Color("202a31"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(84.0, 0.5, 64.0), Color("56626b"), Vector3.ZERO, 0.08)
	create_visual_box("CenterHazardA", Vector3(-7.0, 0.012, 0.0), Vector3(10.0, 0.02, 0.24), Color("f0bd3d"), Vector3(0.0, 0.0, 0.48))
	create_visual_box("CenterHazardB", Vector3(7.0, 0.012, 0.0), Vector3(10.0, 0.02, 0.24), Color("f0bd3d"), Vector3(0.0, 0.0, -0.48))
	create_visual_box("RedLane", Vector3(-30.0, 0.014, 0.0), Vector3(0.18, 0.02, 57.0), Color("ff6678"))
	create_visual_box("BlueLane", Vector3(30.0, 0.014, 0.0), Vector3(0.18, 0.02, 57.0), Color("42caff"))
	create_box("NorthBoundary", Vector3(0.0, 1.0, -32.25), Vector3(84.5, 2.0, 0.65), Color("263746"), Vector3.ZERO, 0.18)
	create_box("SouthBoundary", Vector3(0.0, 1.0, 32.25), Vector3(84.5, 2.0, 0.65), Color("263746"), Vector3.ZERO, 0.18)
	create_box("WestBoundary", Vector3(-42.25, 1.0, 0.0), Vector3(0.65, 2.0, 64.0), Color("263746"), Vector3.ZERO, 0.18)
	create_box("EastBoundary", Vector3(42.25, 1.0, 0.0), Vector3(0.65, 2.0, 64.0), Color("263746"), Vector3.ZERO, 0.18)
	create_box("RedReceivingShield", Vector3(0.0, 1.45, 24.5), Vector3(20.0, 2.9, 0.8), Color("7f4651"))
	create_box("BlueShippingShield", Vector3(0.0, 1.45, -24.5), Vector3(20.0, 2.9, 0.8), Color("385f75"))


func _build_factory_cover() -> void:
	create_model_cover("WestCrates", FACTORY_ROOT + "box-large.glb", Vector3(-27.0, 0.0, 14.0), Vector3.ONE * 3.8, Vector3(4.2, 2.2, 4.0), Vector3(0.0, 0.25, 0.0))
	create_model_cover("EastCrates", FACTORY_ROOT + "box-wide.glb", Vector3(27.0, 0.0, -14.0), Vector3.ONE * 3.8, Vector3(3.0, 2.2, 4.0), Vector3(0.0, -0.25, 0.0))
	# These fortified frames have an intentional full-height passage. Preserve it
	# as both a traversal route and a firing lane instead of filling it with a box.
	create_open_frame_model_cover("NorthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(-18.0, 0.0, -17.0), Vector3.ONE * 2.5, Vector3(3.4, 3.4, 4.2), Vector2(2.2, 2.1), Vector3(0.0, 0.35, 0.0))
	create_open_frame_model_cover("SouthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(18.0, 0.0, 17.0), Vector3.ONE * 2.5, Vector3(3.4, 3.4, 4.2), Vector2(2.2, 2.1), Vector3(0.0, -0.35, 0.0))
	create_model_cover("WestHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(-15.0, 0.0, 4.0), Vector3.ONE * 2.3, Vector3(2.8, 3.5, 2.8))
	create_model_cover("EastHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(15.0, 0.0, -4.0), Vector3.ONE * 2.3, Vector3(2.8, 3.5, 2.8))
	create_box("CenterWallA", Vector3(-5.5, 1.1, 0.0), Vector3(6.0, 2.2, 0.75), Color("239c9a"), Vector3(0.0, 0.65, 0.0), 0.12)
	create_box("CenterWallB", Vector3(5.5, 1.1, 0.0), Vector3(6.0, 2.2, 0.75), Color("239c9a"), Vector3(0.0, -0.65, 0.0), 0.12)
	create_capsule_bunker("WestSafetyBunker", Vector3(-33.0, 1.4, -8.0), 1.0, 2.8, Color("e8a33f"))
	create_capsule_bunker("EastSafetyBunker", Vector3(33.0, 1.4, 8.0), 1.0, 2.8, Color("5a9fd6"))
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_model_cover("OuterRack%s" % side_name, FACTORY_ROOT + "box-long.glb", Vector3(35.0 * side, 0.0, 20.0 * side), Vector3.ONE * 3.8, Vector3(4.2, 2.1, 3.0), Vector3(0.0, 0.35 * side, 0.0))
		create_cylinder("PaintTank%s" % side_name, Vector3(29.0 * side, 1.45, -2.0 * side), 1.25, 2.9, Color("e4b648" if side < 0.0 else "4e9ece"))
		create_box("InnerRack%s" % side_name, Vector3(10.0 * side, 1.05, 20.0 * side), Vector3(6.5, 2.1, 1.0), Color("746b50"), Vector3(0.0, 0.45 * side, 0.0), 0.1)
		create_box("HomePalletRed%s" % side_name, Vector3(25.0 * side, 0.7, 26.0), Vector3(5.0, 1.4, 1.2), Color("9f5860"), Vector3(0.0, -0.3 * side, 0.0))
		create_box("HomePalletBlue%s" % side_name, Vector3(25.0 * side, 0.7, -26.0), Vector3(5.0, 1.4, 1.2), Color("466f84"), Vector3(0.0, 0.3 * side, 0.0))
	create_capsule_bunker("SouthMixingCan", Vector3(0.0, 1.35, 11.0), 1.0, 2.7, Color("dd784e"))
	create_capsule_bunker("NorthMixingCan", Vector3(0.0, 1.35, -11.0), 1.0, 2.7, Color("4298ba"))
	var pallet_cover: Array[Array] = [
		["A", Vector3(-36.0, 0.8, -12.0), 0.42, Color("a97948")],
		["B", Vector3(-23.0, 0.8, 7.0), -0.5, Color("b8874d")],
		["C", Vector3(-7.0, 0.8, -24.0), 0.58, Color("747b63")],
		["D", Vector3(7.0, 0.8, 24.0), -0.58, Color("747b63")],
		["E", Vector3(23.0, 0.8, -7.0), 0.5, Color("4f8195")],
		["F", Vector3(36.0, 0.8, 12.0), -0.42, Color("4f8195")],
	]
	for entry in pallet_cover:
		create_box(
			"SteppingPallet%s" % str(entry[0]),
			entry[1] as Vector3,
			Vector3(5.2, 1.6, 0.9),
			entry[3] as Color,
			Vector3(0.0, float(entry[2]), 0.0),
			0.08
		)


func _build_backdrop() -> void:
	for index in 9:
		var x := -36.0 + float(index) * 9.0
		var model_name := "structure-window-wide.glb" if index % 3 == 1 else "structure-wall.glb"
		create_model_prop(
			"FactoryWall%d" % index,
			FACTORY_ROOT + model_name,
			Vector3(x, 0.0, -34.0),
			Vector3.ONE * 2.0,
			Vector3(0.0, PI * 0.5, 0.0)
		)
	for index in 7:
		create_model_prop(
			"NorthCatwalk%d" % index,
			FACTORY_ROOT + "catwalk-straight.glb",
			Vector3(-30.0 + float(index) * 10.0, 4.2, -30.0),
			Vector3.ONE * 2.0,
			Vector3(0.0, PI * 0.5, 0.0)
		)
	create_model_prop("PipeWest", FACTORY_ROOT + "pipe-large-long.glb", Vector3(-40.0, 3.2, -27.0), Vector3.ONE * 2.0, Vector3(0.0, 0.0, PI * 0.5))
	create_model_prop("PipeEast", FACTORY_ROOT + "pipe-large-bend.glb", Vector3(39.0, 2.0, -28.0), Vector3.ONE * 2.0)
	for index in 10:
		create_model_prop(
			"SafetyCone%d" % index,
			FACTORY_ROOT + "cone.glb",
			Vector3(-37.0 + float(index) * 8.2, 0.0, 29.5),
			Vector3.ONE * 2.0
		)
