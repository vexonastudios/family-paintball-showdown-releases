extends SceneTree
## Loads every selected third-party model, verifies it contains renderable geometry,
## and prints its combined local bounds for map-authoring diagnostics.

const MODEL_ROOTS := [
	"res://assets/models/kenney/nature",
	"res://assets/models/kenney/factory",
	"res://assets/models/kenney/characters",
	"res://assets/models/quaternius/toon_shooter",
]

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Models] Starting selected-asset smoke test")
	var model_paths: Array[String] = []
	for folder in MODEL_ROOTS:
		_collect_models(folder, model_paths)
	model_paths.sort()
	for model_path in model_paths:
		_check_model(model_path)
	if _failures.is_empty():
		print("[Models] %d selected assets loaded successfully" % model_paths.size())
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _collect_models(folder: String, output: Array[String]) -> void:
	for file_name in DirAccess.get_files_at(folder):
		if file_name.get_extension().to_lower() in ["glb", "gltf"]:
			output.append(folder.path_join(file_name))
	for directory_name in DirAccess.get_directories_at(folder):
		_collect_models(folder.path_join(directory_name), output)


func _check_model(model_path: String) -> void:
	var packed := load(model_path) as PackedScene
	if packed == null:
		_failures.append("Could not load %s" % model_path)
		return
	var instance := packed.instantiate()
	root.add_child(instance)
	var bounds := _combined_bounds(instance)
	if bounds.size.is_zero_approx():
		_failures.append("No renderable geometry in %s" % model_path)
	else:
		print("  PASS: %-34s size=%s" % [model_path.get_file(), bounds.size])
	instance.queue_free()


func _combined_bounds(model_root: Node) -> AABB:
	var combined := AABB()
	var found := false
	for child in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var local_bounds := mesh_instance.transform * mesh_instance.get_aabb()
		combined = combined.merge(local_bounds) if found else local_bounds
		found = true
	return combined
