class_name FactoryArena
extends PaintballArena
## Open-roof color-processing depot with three distinct combat departments.
## Imported models remain decorative shells around deterministic primitive cover.

const FACTORY_ROOT := "res://assets/models/kenney/factory/"
const FLOOR_COLOR := Color("526572")
const STEEL_DARK := Color("223542")
const STEEL_MID := Color("3d5664")
const SAFETY_YELLOW := Color("f3bd3f")
const SOLVENT_ORANGE := Color("ef8f45")
const MIX_TEAL := Color("29a6a3")
const PACKING_BLUE := Color("459bd0")
const RED_ACCENT := Color("d75867")
const BLUE_ACCENT := Color("3b91bd")


func build_arena() -> void:
	arena_half_width = 42.0
	arena_half_depth = 32.0
	team_spawn_depth = 28.0
	_build_floor_and_shell()
	_build_factory_cover()
	_build_department_landmarks()
	_build_facility_backdrop()
	create_route_markings([
		{"id": "a", "name": "Solvent Bay", "x": -29.0},
		{"id": "b", "name": "Mixing Floor", "x": 0.0},
		{"id": "c", "name": "Packing Bay", "x": 29.0},
	], 26.0, -26.0)
	create_label("ArenaTitle", Vector3(0.0, 5.25, 31.72), "COLORWORKS DEPOT  /  PROCESSING YARD 4", Color("ffe27a"))


func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "Solvent Bay", Vector3(-30.0, 0.08, -15.0), 4.0),
		_objective_zone("bravo", "Mixing Floor", Vector3(0.0, 0.08, 0.0), 4.2),
		_objective_zone("charlie", "Packing Bay", Vector3(30.0, 0.08, 15.0), 4.0),
	]


func _build_floor_and_shell() -> void:
	create_visual_box("OuterFoundation", Vector3(0.0, -0.55, 0.0), Vector3(112.0, 0.5, 92.0), Color("17232b"))
	create_box("DepotFloor", Vector3(0.0, -0.25, 0.0), Vector3(84.0, 0.5, 64.0), FLOOR_COLOR, Vector3.ZERO, 0.08)
	# Subtle department tinting makes the routes readable without painting the
	# entire floor in team colors.
	create_visual_box("SolventFloor", Vector3(-28.0, 0.012, 0.0), Vector3(27.8, 0.02, 63.2), Color("56666a"))
	create_visual_box("MixingFloor", Vector3(0.0, 0.014, 0.0), Vector3(27.6, 0.024, 63.2), Color("52646d"))
	create_visual_box("PackingFloor", Vector3(28.0, 0.012, 0.0), Vector3(27.8, 0.02, 63.2), Color("5b6263"))
	for lane_x in [-14.0, 14.0]:
		create_visual_box("LaneDivider%s" % str(lane_x), Vector3(lane_x, 0.03, 0.0), Vector3(0.16, 0.025, 62.0), SAFETY_YELLOW)
	for drain_z in [-18.0, -6.0, 6.0, 18.0]:
		create_visual_box("Drain%d" % int(drain_z), Vector3(0.0, 0.032, drain_z), Vector3(10.0, 0.026, 0.22), Color("263b47"))
	for index in 7:
		var stripe_x := -7.2 + float(index) * 2.4
		create_visual_box(
			"MixHazard%d" % index,
			Vector3(stripe_x, 0.038, 0.0),
			Vector3(1.15, 0.028, 0.24),
			SAFETY_YELLOW,
			Vector3(0.0, 0.55 if index % 2 == 0 else -0.55, 0.0)
		)
	# Six-metre perimeter walls replace the old waist-high boundary and give the
	# yard an architectural silhouette instead of an empty horizon.
	create_box("NorthFacilityWall", Vector3(0.0, 3.0, -32.25), Vector3(84.5, 6.0, 0.65), STEEL_DARK, Vector3.ZERO, 0.2)
	create_box("SouthFacilityWall", Vector3(0.0, 3.0, 32.25), Vector3(84.5, 6.0, 0.65), STEEL_DARK, Vector3.ZERO, 0.2)
	create_box("WestFacilityWall", Vector3(-42.25, 3.0, 0.0), Vector3(0.65, 6.0, 64.0), STEEL_DARK, Vector3.ZERO, 0.2)
	create_box("EastFacilityWall", Vector3(42.25, 3.0, 0.0), Vector3(0.65, 6.0, 64.0), STEEL_DARK, Vector3.ZERO, 0.2)
	create_visual_box("NorthSafetyBand", Vector3(0.0, 1.05, -31.9), Vector3(83.6, 0.22, 0.06), SAFETY_YELLOW)
	create_visual_box("SouthSafetyBand", Vector3(0.0, 1.05, 31.9), Vector3(83.6, 0.22, 0.06), SAFETY_YELLOW)
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box(
			"RedReceivingWing%s" % side_name,
			Vector3(11.0 * side, 1.45, 24.5),
			Vector3(9.0, 2.9, 0.8),
			RED_ACCENT,
			Vector3(0.0, -0.16 * side, 0.0)
		)
		create_box(
			"BlueShippingWing%s" % side_name,
			Vector3(11.0 * side, 1.45, -24.5),
			Vector3(9.0, 2.9, 0.8),
			BLUE_ACCENT,
			Vector3(0.0, 0.16 * side, 0.0)
		)


func _build_factory_cover() -> void:
	# Solvent Bay: tall cylindrical silhouettes and low containment walls make a
	# close flank that looks and plays differently from the packing side.
	var solvent_tanks: Array[Dictionary] = [
		{"name": "Amber", "position": Vector3(-33.0, 2.1, -15.0), "color": Color("e99a43")},
		{"name": "Lime", "position": Vector3(-33.0, 2.1, 0.0), "color": Color("b8c94e")},
		{"name": "Cyan", "position": Vector3(-33.0, 2.1, 15.0), "color": Color("45a7b8")},
	]
	for tank in solvent_tanks:
		create_cylinder(
			"SolventTank%s" % str(tank["name"]),
			tank["position"] as Vector3,
			1.85,
			4.2,
			tank["color"] as Color
		)
	for z in [-21.0, -7.0, 7.0, 21.0]:
		create_box("SolventBund%d" % int(z), Vector3(-28.0, 0.65, z), Vector3(7.2, 1.3, 0.75), Color("6f6650"), Vector3(0.0, 0.12 * signf(z), 0.0))
	# Mixing Floor: two readable hollow machines, hoppers, and angled dividers.
	create_open_frame_model_cover("NorthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(-17.0, 0.0, -17.0), Vector3.ONE * 2.5, Vector3(3.4, 3.4, 4.2), Vector2(2.2, 2.1), Vector3(0.0, 0.35, 0.0))
	create_open_frame_model_cover("SouthMachine", FACTORY_ROOT + "machine-fortified.glb", Vector3(17.0, 0.0, 17.0), Vector3.ONE * 2.5, Vector3(3.4, 3.4, 4.2), Vector2(2.2, 2.1), Vector3(0.0, -0.35, 0.0))
	create_model_cover("WestHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(-10.5, 0.0, 5.5), Vector3.ONE * 2.3, Vector3(2.8, 3.5, 2.8))
	create_model_cover("EastHopper", FACTORY_ROOT + "hopper-high-round.glb", Vector3(10.5, 0.0, -5.5), Vector3.ONE * 2.3, Vector3(2.8, 3.5, 2.8))
	create_box("CenterWallA", Vector3(-5.5, 1.1, 0.0), Vector3(6.0, 2.2, 0.75), MIX_TEAL, Vector3(0.0, 0.65, 0.0), 0.12)
	create_box("CenterWallB", Vector3(5.5, 1.1, 0.0), Vector3(6.0, 2.2, 0.75), MIX_TEAL, Vector3(0.0, -0.65, 0.0), 0.12)
	create_capsule_bunker("SouthMixingCan", Vector3(0.0, 1.35, 12.0), 1.0, 2.7, SOLVENT_ORANGE)
	create_capsule_bunker("NorthMixingCan", Vector3(0.0, 1.35, -12.0), 1.0, 2.7, PACKING_BLUE)
	# Packing Bay: irregular crate stacks produce clean hard-cover transitions.
	create_model_cover("PackingStackNorth", FACTORY_ROOT + "box-large.glb", Vector3(28.0, 0.0, -15.0), Vector3.ONE * 3.8, Vector3(4.2, 2.2, 4.0), Vector3(0.0, -0.24, 0.0))
	create_model_cover("PackingStackCenter", FACTORY_ROOT + "box-wide.glb", Vector3(34.0, 0.0, 0.0), Vector3.ONE * 3.7, Vector3(3.2, 2.2, 4.0), Vector3(0.0, 0.28, 0.0))
	create_model_cover("PackingStackSouth", FACTORY_ROOT + "box-long.glb", Vector3(27.0, 0.0, 15.0), Vector3.ONE * 3.8, Vector3(4.2, 2.1, 3.0), Vector3(0.0, 0.24, 0.0))
	create_box("PackingRackNorth", Vector3(20.5, 1.0, -7.0), Vector3(6.2, 2.0, 0.9), Color("8b704d"), Vector3(0.0, 0.45, 0.0))
	create_box("PackingRackSouth", Vector3(20.5, 1.0, 7.0), Vector3(6.2, 2.0, 0.9), Color("4f7d91"), Vector3(0.0, -0.45, 0.0))
	# Spawn-side staggered cover protects both starts without creating one solid
	# wall or a direct sightline into the opposing team.
	for side in [-1.0, 1.0]:
		var side_name := "West" if side < 0.0 else "East"
		create_box("RedHomePallet%s" % side_name, Vector3(25.0 * side, 0.75, 26.0), Vector3(5.2, 1.5, 1.0), Color("98535d"), Vector3(0.0, -0.3 * side, 0.0))
		create_box("BlueHomePallet%s" % side_name, Vector3(25.0 * side, 0.75, -26.0), Vector3(5.2, 1.5, 1.0), Color("436f84"), Vector3(0.0, 0.3 * side, 0.0))
	create_capsule_bunker("WestSafetyBunker", Vector3(-21.0, 1.35, 18.0), 1.0, 2.7, SOLVENT_ORANGE)
	create_capsule_bunker("EastSafetyBunker", Vector3(21.0, 1.35, -18.0), 1.0, 2.7, PACKING_BLUE)


func _build_department_landmarks() -> void:
	# The central gantry provides a strong orientation landmark while every beam
	# stays safely above the first-person play volume.
	create_box("MixingGantryWestColumn", Vector3(-13.0, 2.55, 0.0), Vector3(0.65, 5.1, 0.65), Color("314d5a"), Vector3.ZERO, 0.2)
	create_box("MixingGantryEastColumn", Vector3(13.0, 2.55, 0.0), Vector3(0.65, 5.1, 0.65), Color("314d5a"), Vector3.ZERO, 0.2)
	create_visual_box("MixingGantryBeam", Vector3(0.0, 5.1, 0.0), Vector3(26.5, 0.55, 0.7), STEEL_MID)
	create_visual_box("MixingGantrySign", Vector3(0.0, 4.55, 0.38), Vector3(7.8, 0.75, 0.08), MIX_TEAL)
	create_label("MixingLineLabel", Vector3(0.0, 4.58, 0.46), "MIXING LINE 02", Color("e7ffff"))
	# Overhead pipe runs add industrial layering without adding collision or a row
	# of identical catwalk silhouettes.
	create_model_prop("WestPipeRunNorth", FACTORY_ROOT + "pipe-large-long.glb", Vector3(-26.0, 4.75, -8.5), Vector3.ONE * 2.2, Vector3(0.0, 0.0, PI * 0.5), 72.0)
	create_model_prop("WestPipeRunSouth", FACTORY_ROOT + "pipe-large-bend.glb", Vector3(-26.0, 4.75, 8.5), Vector3.ONE * 2.2, Vector3(0.0, PI, 0.0), 72.0)
	create_model_prop("EastPipeRunNorth", FACTORY_ROOT + "pipe-large-bend.glb", Vector3(26.0, 4.75, -8.5), Vector3.ONE * 2.2, Vector3.ZERO, 72.0)
	create_model_prop("EastPipeRunSouth", FACTORY_ROOT + "pipe-large-long.glb", Vector3(26.0, 4.75, 8.5), Vector3.ONE * 2.2, Vector3(0.0, 0.0, -PI * 0.5), 72.0)
	create_label("SolventBayLabel", Vector3(-31.5, 4.9, -31.72), "A  /  SOLVENT BAY", Color("ffba72"))
	create_label("PackingBayLabel", Vector3(31.5, 4.9, -31.72), "C  /  PACKING BAY", Color("83d7ff"))


func _build_facility_backdrop() -> void:
	# Deep wall bays, cap rails, and open roof trusses replace the old repeated
	# floating catwalk props. The central skylight keeps this map distinct from
	# Splashworks Warehouse while the high shell still reads as a real facility.
	var bay_colors := [Color("435a65"), Color("6d5c45"), Color("3f6268"), Color("435a65"), Color("4b6370")]
	for index in 5:
		var x := -32.0 + float(index) * 16.0
		create_visual_box("NorthBay%d" % index, Vector3(x, 2.65, -31.88), Vector3(13.8, 4.1, 0.08), bay_colors[index])
		create_visual_box("SouthBay%d" % index, Vector3(x, 2.65, 31.88), Vector3(13.8, 4.1, 0.08), bay_colors[4 - index])
	for index in 6:
		var x := -40.0 + float(index) * 16.0
		create_visual_box("NorthButtress%d" % index, Vector3(x, 3.0, -31.62), Vector3(0.45, 6.0, 0.5), Color("70838b"))
		create_visual_box("SouthButtress%d" % index, Vector3(x, 3.0, 31.62), Vector3(0.45, 6.0, 0.5), Color("70838b"))
	for z in [-31.0, 0.0, 31.0]:
		create_visual_box("WestWallRib%d" % int(z), Vector3(-41.9, 3.0, z), Vector3(0.08, 6.0, 0.55), Color("70838b"))
		create_visual_box("EastWallRib%d" % int(z), Vector3(41.9, 3.0, z), Vector3(0.08, 6.0, 0.55), Color("70838b"))
	create_visual_box("NorthCanopy", Vector3(0.0, 5.85, -30.5), Vector3(83.5, 0.24, 3.2), Color("293d48"))
	create_visual_box("SouthCanopy", Vector3(0.0, 5.85, 30.5), Vector3(83.5, 0.24, 3.2), Color("293d48"))
	for truss_z in [-20.0, 0.0, 20.0]:
		create_visual_box("RoofTruss%d" % int(truss_z), Vector3(0.0, 7.1, truss_z), Vector3(84.0, 0.24, 0.32), Color("344d59"))
		for support_x in [-28.0, 0.0, 28.0]:
			create_visual_box(
				"RoofBrace%s_%s" % [str(truss_z), str(support_x)],
				Vector3(support_x, 6.5, truss_z),
				Vector3(0.2, 1.35, 0.24),
				Color("56707a"),
				Vector3(0.0, 0.0, 0.45 if int(support_x + truss_z) % 2 == 0 else -0.45)
			)
	for index in 6:
		create_model_prop(
			"PackingCone%d" % index,
			FACTORY_ROOT + "cone.glb",
			Vector3(16.5 + float(index) * 4.2, 0.0, 29.7),
			Vector3.ONE * 1.7,
			Vector3.ZERO,
			42.0
		)
