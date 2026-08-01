extends SceneTree
## Focused Phase 4A check for the animated rig, cosmetic state, and view marker.

const REQUIRED_ANIMATIONS: Array[String] = [
	"idle", "walk", "sprint", "jump", "fall", "crouch", "die",
	"holding-both", "holding-both-shoot", "pick-up",
]

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Character] Starting animated presentation checks")
	var packed := load("res://scenes/player/player.tscn") as PackedScene
	var player := packed.instantiate() as PaintballPlayer
	player.configure_family_profile(175, true)
	root.add_child(player)
	await process_frame
	player.set_physics_process(false)

	var avatar := player.avatar
	_check(avatar != null, "Player scene owns the animated avatar layer")
	var animation_names := avatar.get_animation_names()
	for animation_name in REQUIRED_ANIMATIONS:
		_check(animation_names.has(animation_name), "Rig contains the %s animation" % animation_name)
	_check(avatar.get_model_mesh_count() <= 12, "Character stays within the per-player mesh budget")
	var triangle_count := avatar.get_triangle_count()
	print("  INFO: animated character uses %d triangles across %d meshes" % [
		triangle_count, avatar.get_model_mesh_count(),
	])
	_check(triangle_count > 0 and triangle_count <= 7500, "Character stays within the per-player triangle budget")
	var body_mesh := avatar.find_child("body-mesh", true, false) as MeshInstance3D
	_check(body_mesh != null and body_mesh.get_active_material(0) != null, "Imported character material loads")
	var body_material := body_mesh.get_active_material(0) as StandardMaterial3D if body_mesh != null else null
	_check(body_material != null and body_material.albedo_texture != null, "Imported character palette texture loads")
	var first_bounds := avatar.get_visual_bounds()
	_check(first_bounds.size.x <= 1.05 and first_bounds.size.y <= 2.05, "First rig stays close to its authoritative capsule")
	avatar.configure(Color("ff4f87"), 1, false)
	await process_frame
	var second_bounds := avatar.get_visual_bounds()
	_check(second_bounds.size.x <= 1.05 and second_bounds.size.y <= 2.05, "Second rig is normalized to the same gameplay silhouette")

	avatar.update_presentation(2.0, true, 0.0, false, false, false, false)
	_check(avatar.get_locomotion_state() == &"walk", "Walking speed selects the walk state")
	avatar.update_presentation(7.0, true, 0.0, false, true, false, false)
	_check(avatar.get_locomotion_state() == &"sprint", "Fast sprint input selects the sprint state")
	avatar.call(&"_process", 0.35)
	var movement_audio := avatar.get_node("MovementAudio") as AudioStreamPlayer3D
	_check(movement_audio.stream != null, "Movement state produces a bounded spatial footstep cue")
	avatar.update_presentation(2.0, true, 0.0, true, false, true, false)
	_check(avatar.get_locomotion_state() == &"crouch", "Crouching overrides ordinary locomotion")
	avatar.play_fire()
	await process_frame
	_check(avatar.is_action_animation_active(&"fire"), "Fire presentation triggers the filtered upper-body one-shot")
	avatar.update_presentation(0.0, true, 0.0, false, false, false, true)
	await process_frame
	_check(avatar.is_action_animation_active(&"reload"), "Reload presentation triggers the filtered upper-body one-shot")

	var original_marker_position := player.marker.position
	player.marker.set_view_state(7.0, true, false)
	player.marker.call(&"_process", 0.12)
	_check(player.marker.position.distance_to(original_marker_position) > 0.01, "First-person marker responds to aim and movement state")
	var presentation_fire_count := [0]
	player.marker.presentation_fired.connect(func() -> void: presentation_fire_count[0] += 1)
	player.marker.play_remote_fire_effect(Color("ff4f87"))
	_check(presentation_fire_count[0] == 1, "Replicated shots trigger local presentation without changing authority")
	var action_audio := avatar.get_node("ActionAudio3D") as AudioStreamPlayer3D
	_check(action_audio.stream != null, "Remote fire presentation uses bounded spatial audio")

	avatar.set_out(true)
	avatar.call(&"_process", 1.0)
	_check(not avatar.is_character_visible(), "Out animation retires the character mesh after its short presentation")
	avatar.set_out(false)
	_check(avatar.is_character_visible(), "Respawn restores the animated character")

	player.call(&"_update_crouch", 1.0, true)
	_check(is_equal_approx(player.avatar.scale.x, player.avatar.scale.y), "Crouching animates the rig without vertically squashing it")
	movement_audio.stop()
	movement_audio.stream = null
	action_audio.stop()
	action_audio.stream = null
	player.marker.action_audio.stop()
	player.marker.action_audio.stream = null
	player.queue_free()
	await process_frame
	await process_frame
	FriendlyAudio.release_cached_streams_for_tests()
	await create_timer(0.15).timeout

	if _failures.is_empty():
		print("[Character] All animated presentation checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
