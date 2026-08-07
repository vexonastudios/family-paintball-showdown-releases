class_name PaulsFortArena
extends PaintballArena

func build_arena() -> void:
	arena_half_width = 40.0
	arena_half_depth = 40.0
	team_spawn_depth = 32.0
	
	# Load the fort model prop into scenery
	var fort := create_model_prop("PaulsFort", "res://assets/models/pauls_fort.glb", Vector3.ZERO, Vector3.ONE, Vector3.ZERO, 250.0)
	
	if fort != null:
		# The fort model was built with its floor at approximately X=12.3, Y=27.0, Z=6.25
		# We'll apply a fixed offset to bring it down to Y=0 and center it.
		# The long wooden poles extend far below Y=27, which was throwing off the AABB calculation!
		fort.position = Vector3(-12.3, -27.0, -6.25)
			
		# Adjust arena boundaries based on estimated model size
		arena_half_width = 35.0
		arena_half_depth = 35.0
		team_spawn_depth = arena_half_depth - 5.0
		
		# Generate solid collision for all meshes in the model so players can walk on floors and structures
		for child in fort.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := child as MeshInstance3D
			if mesh_instance.mesh != null:
				mesh_instance.create_trimesh_collision()
	
	# Add ground floor matching updated arena size
	create_visual_box("GrassFloor", Vector3(0.0, -0.25, 0.0), Vector3(arena_half_width * 2.2, 0.5, arena_half_depth * 2.2), Color("4a7023"))
	
	create_label("ArenaTitle", Vector3(0.0, 8.0, team_spawn_depth), "PAUL'S FORT", Color("ffffff"))

func get_color_control_zones() -> Array[Dictionary]:
	return [
		_objective_zone("alpha", "West Fort", Vector3(-arena_half_width * 0.5, 0.08, 0.0)),
		_objective_zone("bravo", "Center Courtyard", Vector3(0.0, 0.08, 0.0)),
		_objective_zone("charlie", "East Fort", Vector3(arena_half_width * 0.5, 0.08, 0.0)),
	]
