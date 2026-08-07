class_name PaulsFortArena
extends PaintballArena

func build_arena() -> void:
	arena_half_width = 40.0
	arena_half_depth = 40.0
	team_spawn_depth = 32.0
	
	# Load the fort model prop into scenery
	var fort := create_model_prop("PaulsFort", "res://assets/models/pauls_fort.glb", Vector3.ZERO, Vector3.ONE, Vector3.ZERO, 250.0)
	
	if fort != null:
		# Calculate bounds relative to arena root
		var bounds := _combined_model_bounds(fort, self)
		if bounds.size.length_squared() > 0.0001:
			var min_y := bounds.position.y
			var center_x := bounds.get_center().x
			var center_z := bounds.get_center().z
			
			# Shift fort so its lowest Y sits exactly on ground Y=0, and center X/Z is at origin (0, 0)
			fort.position = Vector3(-center_x, -min_y, -center_z)
			
			# Adjust arena boundaries based on actual model size
			arena_half_width = maxf(30.0, bounds.size.x * 0.55)
			arena_half_depth = maxf(30.0, bounds.size.z * 0.55)
			team_spawn_depth = arena_half_depth * 0.8
		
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
