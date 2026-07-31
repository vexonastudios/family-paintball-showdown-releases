class_name FactoryArena
extends PaintballArena
## Symmetrical industrial arena using modular CC0 factory props and simple collision.

const FACTORY_ROOT := "res://assets/models/kenney/factory/"


func build_arena() -> void:
	arena_half_width = 21.0
	arena_half_depth = 16.0
	team_spawn_depth = 13.2
	_build_floor_and_shell()
	_build_factory_cover()
	_build_backdrop()
	create_label("ArenaTitle", Vector3(0.0, 3.0, 15.35), "COLORWORKS DEPOT", Color("ffd56b"))


func _build_floor_and_shell() -> void:
	create_visual_box("OuterGround", Vector3(0.0, -0.48, 0.0), Vector3(72.0, 0.4, 58.0), Color("202a31"))
	create_box("Floor", Vector3(0.0, -0.25, 0.0), Vector3(42.0, 0.5, 32.0), Color("56626b"), Vector3.ZERO, 0.08)
	create_visual_box("CenterHazardA", Vector3(-3.5, 0.012, 0.0), Vector3(5.0, 0.02, 0.24), Color("f0bd3d"), Vector3(0.0, 0.0, 0.48))
	create_visual_box("CenterHazardB", Vector3(3.5, 0.012, 0.0), Vector3(5.0, 0.02, 0.24), Color("f0bd3d"), Vector3(0.0, 0.0, -0.48))
	create_visual_box("RedLane", Vector3(-14.5, 0.014, 0.0), Vector3(0.18, 0.02, 27.0), Color("ff6678"))
	create_visual_box("BlueLane", Vector3(14.5, 0.014, 0.0), Vector3(0.18, 0.02, 27.0), Color("42caff"))
	create_box("NorthBoundary", Vector3(0.0, 1.0, -16.2), Vector3(42.5, 2.0, 0.65), Color("263746"), Vector3.ZERO, 0.18)
	create_box("SouthBoundary", Vector3(0.0, 1.0, 16.2), Vector3(42.5, 2.0, 0.65), Color("263746"), Vector3.ZERO, 0.18)
	create_box("WestBoundary", Vector3(-21.2, 1.0, 0.0), Vector3(0.65, 2.0, 32.0), Color("263746"), Vector3.ZERO, 0.18)
	create_box("EastBoundary", Vector3(21.2, 1.0, 0.0), Vector3(0.65, 2.0, 32.0), Color("263746"), Vector3.ZERO, 0.18)


func _build_factory_cover() -> void:
	create_model_cover("WestCrates", FACTORY_ROOT + "box-large.glb", Vector3(-13.0, 0.0, 7.0), Vector3.ONE * 3.2, Vector3(3.6, 1.9, 3.3), Vector3(0.0, 0.25, 0.0))
	create_model_cover("EastCrates", FACTORY_ROOT + "box-wide.glb", Vector3(13.0, 0.0, -7.0), Vector3.ONE * 3.2, Vector3(2.2, 1.9, 3.3), Vector3(0.0, -0.25, 0.0))
	create_model_cover("NorthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(-8.0, 0.0, -8.0), Vector3.ONE * 2.1, Vector3(2.7, 2.9, 3.5), Vector3(0.0, 0.35, 0.0))
	create_model_cover("SouthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(8.0, 0.0, 8.0), Vector3.ONE * 2.1, Vector3(2.7, 2.9, 3.5), Vector3(0.0, -0.35, 0.0))
	create_model_cover("WestHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(-7.0, 0.0, 1.5), Vector3.ONE * 2.0, Vector3(2.4, 3.0, 2.4))
	create_model_cover("EastHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(7.0, 0.0, -1.5), Vector3.ONE * 2.0, Vector3(2.4, 3.0, 2.4))
	create_box("CenterWallA", Vector3(-2.7, 1.0, 0.0), Vector3(4.0, 2.0, 0.65), Color("239c9a"), Vector3(0.0, 0.65, 0.0), 0.12)
	create_box("CenterWallB", Vector3(2.7, 1.0, 0.0), Vector3(4.0, 2.0, 0.65), Color("239c9a"), Vector3(0.0, -0.65, 0.0), 0.12)
	create_capsule_bunker("WestSafetyBunker", Vector3(-15.5, 1.2, -3.0), 0.85, 2.4, Color("e8a33f"))
	create_capsule_bunker("EastSafetyBunker", Vector3(15.5, 1.2, 3.0), 0.85, 2.4, Color("5a9fd6"))


func _build_backdrop() -> void:
	for index in 7:
		var x := -18.0 + float(index) * 6.0
		var model_name := "structure-window-wide.glb" if index % 3 == 1 else "structure-wall.glb"
		create_model_prop(
			"FactoryWall%d" % index,
			FACTORY_ROOT + model_name,
			Vector3(x, 0.0, -18.0),
			Vector3.ONE * 2.0,
			Vector3(0.0, PI * 0.5, 0.0)
		)
	for index in 4:
		create_model_prop(
			"NorthCatwalk%d" % index,
			FACTORY_ROOT + "catwalk-straight.glb",
			Vector3(-12.0 + float(index) * 8.0, 4.2, -14.9),
			Vector3.ONE * 2.0,
			Vector3(0.0, PI * 0.5, 0.0)
		)
	create_model_prop("PipeWest", FACTORY_ROOT + "pipe-large-long.glb", Vector3(-20.0, 3.2, -12.0), Vector3.ONE * 2.0, Vector3(0.0, 0.0, PI * 0.5))
	create_model_prop("PipeEast", FACTORY_ROOT + "pipe-large-bend.glb", Vector3(19.0, 2.0, -13.0), Vector3.ONE * 2.0)
	for index in 6:
		create_model_prop(
			"SafetyCone%d" % index,
			FACTORY_ROOT + "cone.glb",
			Vector3(-18.0 + float(index) * 7.2, 0.0, 14.8),
			Vector3.ONE * 2.0
		)
