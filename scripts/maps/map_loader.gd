class_name PaintballMapLoader
extends Node3D
## Instantiates the server-selected arena before network players spawn.

var current_arena: PaintballArena = null


func load_map(map_id: String) -> PaintballArena:
	if is_instance_valid(current_arena):
		current_arena.queue_free()
		current_arena = null
	var safe_map_id := PaintballMatchConfig.normalize_map_id(map_id)
	var packed := load(PaintballMatchConfig.map_scene_path(safe_map_id)) as PackedScene
	if packed == null:
		push_error("Could not load arena: %s" % safe_map_id)
		return null
	current_arena = packed.instantiate() as PaintballArena
	if current_arena == null:
		push_error("Map scene does not implement PaintballArena: %s" % safe_map_id)
		return null
	add_child(current_arena)
	return current_arena
