class_name PaulsFortArena
extends PaintballArena

func build_arena() -> void:
	arena_half_width = 30.0
	arena_half_depth = 30.0
	team_spawn_depth = 25.0
	
	# Add floor
	create_visual_box("GrassFloor", Vector3(0.0, -0.25, 0.0), Vector3(64.0, 0.5, 64.0), Color("4a7023"))
	
	# Load the fort model
	create_model_prop("PaulsFort", "res://assets/models/pauls_fort.glb", Vector3.ZERO, Vector3.ONE, Vector3.ZERO, 150.0)
	
	create_label("ArenaTitle", Vector3(0.0, 8.0, 0.0), "PAUL'S FORT", Color("ffffff"))

func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "West Fort", Vector3(-15.0, 0.08, 0.0)),
		_objective_zone("bravo", "Center Courtyard", Vector3(0.0, 0.08, 0.0)),
		_objective_zone("charlie", "East Fort", Vector3(15.0, 0.08, 0.0)),
	]
