extends SceneTree
## Focused Phase 4A check for the animated rig, cosmetic state, and view marker.

const REQUIRED_ANIMATIONS: Array[String] = [
	"Idle", "Walk", "Run_Gun", "Jump", "Jump_Idle", "Jump_Land", "Duck",
	"Death", "HitReact", "Idle_Shoot", "Walk_Shoot", "Run_Shoot",
]
const NETWORK_PLAYER_SCENE: PackedScene = preload("res://scenes/player/network_player.tscn")
const IMPORTED_EQUIPMENT := [
	"AK", "GrenadeLauncher", "Knife_1", "Knife_2", "Pistol", "Revolver",
	"Revolver_Small", "RocketLauncher", "ShortCannon", "Shotgun", "Shovel",
	"SMG", "Sniper", "Sniper_2",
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
	for style_index in 3:
		var team_color := Color("ff4f87")
		avatar.configure(team_color, style_index, false)
		await process_frame
		var animation_names := avatar.get_animation_names()
		for animation_name in REQUIRED_ANIMATIONS:
			_check(animation_names.has(animation_name), "Style %d contains the %s animation" % [style_index + 1, animation_name])
		var mesh_count := avatar.get_model_mesh_count()
		var triangle_count := avatar.get_triangle_count()
		print("  INFO: character style %d uses %d triangles across %d rendered meshes" % [
			style_index + 1, triangle_count, mesh_count,
		])
		_check(mesh_count <= 12, "Style %d stays within the rendered-mesh budget" % [style_index + 1])
		_check(triangle_count > 0 and triangle_count <= 7500, "Style %d stays within the triangle budget" % [style_index + 1])
		var model := avatar.get_node_or_null("AnimatedCharacter") as Node3D
		_check(model != null and is_equal_approx(model.scale.x, model.scale.y) and is_equal_approx(model.scale.y, model.scale.z), "Style %d uses uniform scaling for cohesive gear proportions" % [style_index + 1])
		var grounded_bounds := avatar.get_visual_bounds()
		_check(absf(grounded_bounds.position.y) <= 0.035, "Style %d anchors its visible feet to the gameplay floor" % [style_index + 1])
		_check(_has_team_surface(avatar, team_color), "Style %d applies the replicated team color to its uniform" % [style_index + 1])
		_check(avatar.find_child("PaintballMarkerRig", true, false) != null, "Style %d holds the compact recreational marker" % [style_index + 1])
		var imported_equipment_hidden := true
		for equipment_name in IMPORTED_EQUIPMENT:
			var equipment := avatar.find_child(equipment_name, true, false) as MeshInstance3D
			imported_equipment_hidden = imported_equipment_hidden and equipment != null and not equipment.visible
		_check(imported_equipment_hidden, "Style %d never renders imported firearm equipment" % [style_index + 1])

	avatar.update_presentation(2.0, true, 0.0, false, false, false, false)
	_check(avatar.get_locomotion_state() == &"walk", "Walking speed selects the walk state")
	_check(avatar.get_locomotion_playback_scale() < 1.0, "Walking animation cadence follows actual movement speed")
	avatar.update_presentation(7.0, true, 0.0, false, true, false, false)
	_check(avatar.get_locomotion_state() == &"sprint", "Fast sprint input selects the sprint state")
	_check(avatar.get_locomotion_playback_scale() > 1.0, "Sprint animation cadence keeps up with the authoritative run speed")
	avatar.update_presentation(7.0, true, 0.0, false, true, false, false, Vector2.RIGHT)
	avatar.call(&"_process", 0.12)
	var running_model := avatar.get_node_or_null("AnimatedCharacter") as Node3D
	_check(running_model != null and absf(running_model.rotation.z) > 0.005, "Directional running adds a restrained grounded strafe lean")
	avatar.call(&"_process", 0.35)
	var movement_audio := avatar.get_node("MovementAudio") as AudioStreamPlayer3D
	_check(movement_audio.stream != null, "Movement state produces a bounded spatial footstep cue")
	avatar.update_presentation(4.0, false, 5.0, false, false, false, false)
	_check(movement_audio.stream.resource_path.ends_with("jump_takeoff.ogg"), "Leaving the ground plays a dedicated takeoff cue")
	avatar.update_presentation(4.0, false, -4.0, false, false, false, false)
	avatar.update_presentation(2.0, true, 0.0, false, false, false, false)
	_check(movement_audio.stream.resource_path.ends_with("landing.ogg"), "Returning to the ground plays a dedicated landing cue")
	avatar.update_presentation(2.0, true, 0.0, true, false, true, false)
	_check(avatar.get_locomotion_state() == &"crouch", "Crouching overrides ordinary locomotion")
	avatar.play_fire()
	await process_frame
	_check(avatar.is_action_animation_active(&"fire"), "Fire presentation triggers the filtered upper-body one-shot")
	avatar.update_presentation(0.0, true, 0.0, false, false, false, true)
	await process_frame
	_check(avatar.is_action_animation_active(&"reload"), "Reload presentation triggers the filtered upper-body one-shot")

	var original_marker_position := player.marker.position
	_check(player.marker.get_node_or_null("RightForearm") != null and player.marker.get_node_or_null("LeftForearm") != null, "First-person viewmodel includes both gloved arms")
	_check(player.marker.get_node_or_null("HopperLid") != null and player.marker.get_node_or_null("Trigger") != null, "First-person marker includes readable mechanical details")
	player.marker.set_view_state(7.0, true, false)
	player.marker.call(&"_process", 0.12)
	_check(player.marker.position.distance_to(original_marker_position) > 0.01, "First-person marker responds to aim and movement state")
	var aimed_crosshair := player.marker.get_crosshair_state()
	_check(is_zero_approx(float(aimed_crosshair.get("spread", 1.0))), "Aiming tightens the dynamic crosshair")
	player.marker.set_view_state(7.4, false, false)
	player.marker.call(&"_process", 0.08)
	var sprint_crosshair := player.marker.get_crosshair_state()
	_check(float(sprint_crosshair.get("spread", 0.0)) > 0.9 and bool(sprint_crosshair.get("sprinting", false)), "Sprinting expands the crosshair and selects sprint posture")
	var sprint_motion := player.marker.get_motion_presentation_state()
	_check(float(sprint_motion.get("sprint_blend", 0.0)) > 0.0, "Sprint posture blends in instead of snapping")
	player.marker.set_view_state(5.2, false, false, Vector2.RIGHT, true, -0.25)
	player.marker.call(&"_process", 0.08)
	var strafe_rotation := player.marker.rotation.z
	_check(absf(strafe_rotation) > 0.001, "Lateral movement gives the held marker a restrained strafe lean")
	player.marker.set_view_state(4.0, false, false, Vector2.ZERO, false, 4.5)
	player.marker.call(&"_process", 0.06)
	_check(float(player.marker.get_motion_presentation_state().get("airborne_blend", 0.0)) > 0.0, "Jumping eases the viewmodel into an airborne posture")
	player.marker.set_view_state(4.0, false, false, Vector2.ZERO, false, -5.0)
	player.marker.set_view_state(2.0, false, false, Vector2.ZERO, true, -0.25)
	_check(float(player.marker.get_motion_presentation_state().get("landing_offset", 0.0)) < 0.0, "Landing produces a short recoverable viewmodel dip")
	player.marker.set_view_state(2.0, false, true, Vector2.ZERO, true, -0.25)
	player.marker.call(&"_process", 0.08)
	_check(float(player.marker.get_motion_presentation_state().get("crouch_blend", 0.0)) > 0.0, "Crouch posture blends independently from body height")
	var settings := root.get_node_or_null("SettingsManager")
	if settings != null:
		var previous_reduce_motion := bool(settings.get("reduce_motion"))
		settings.set("reduce_motion", true)
		_check(is_equal_approx(float(player.call(&"_camera_fov_target", false, true)), player.normal_fov), "Reduced motion suppresses sprint FOV expansion")
		settings.set("reduce_motion", previous_reduce_motion)
	player.marker.set_reload_presentation(true, 1.0)
	player.marker.call(&"_process", 0.5)
	_check(player.marker.hopper_lid.rotation.x < -0.2, "Reload presentation visibly opens the hopper lid")
	_check(bool(player.marker.get_crosshair_state().get("reloading", false)), "Reload state gives the HUD a warning reticle state")
	player.marker.set_reload_presentation(false)
	var presentation_fire_count := [0]
	player.marker.presentation_fired.connect(func() -> void: presentation_fire_count[0] += 1)
	player.marker.play_remote_fire_effect(Color("ff4f87"))
	_check(presentation_fire_count[0] == 1, "Replicated shots trigger local presentation without changing authority")
	var action_audio := avatar.get_node("ActionAudio3D") as AudioStreamPlayer3D
	_check(action_audio.stream != null, "Remote fire presentation uses bounded spatial audio")

	avatar.set_out(true)
	avatar.call(&"_process", 1.25)
	_check(not avatar.is_character_visible(), "Out animation retires the character mesh after its short presentation")
	avatar.set_out(false)
	_check(avatar.is_character_visible(), "Respawn restores the animated character")

	player.call(&"_update_crouch", 1.0, true)
	_check(is_equal_approx(player.avatar.scale.x, player.avatar.scale.y), "Crouching animates the rig without vertically squashing it")

	var portrait_image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	portrait_image.fill(Color("ffd166"))
	var remote_player := NETWORK_PLAYER_SCENE.instantiate() as NetworkPaintballPlayer
	remote_player.peer_id = 27
	remote_player.display_name = "Paint Pal 3"
	remote_player.team_name = "Blue"
	remote_player.player_color = Color("29b6f6")
	remote_player.configure_family_profile(132, true, portrait_image.save_png_to_buffer())
	root.add_child(remote_player)
	await process_frame
	remote_player.set_physics_process(false)
	remote_player.velocity = Vector3(2.0, -0.25, 0.0)
	remote_player.call(&"_update_presentation", false, false, false, true)
	_check(remote_player.avatar.get_locomotion_state() == &"walk", "Replicated grounded state keeps remote runners out of the airborne pose")
	var remote_sleeve_material := remote_player.marker.right_forearm.material_override as StandardMaterial3D
	var remote_hopper_material := remote_player.marker.hopper.material_override as StandardMaterial3D
	_check(
		remote_sleeve_material != null and remote_sleeve_material.albedo_color.is_equal_approx(remote_player.player_color.darkened(0.12)),
		"First-person sleeves use the replicated team color"
	)
	_check(
		remote_hopper_material != null and remote_hopper_material.albedo_color.is_equal_approx(remote_player.player_color.lightened(0.06)),
		"First-person marker accents reinforce the replicated team color"
	)
	var identity_plate := remote_player.avatar.get_node_or_null("IdentityPlate") as MeshInstance3D
	var name_label := remote_player.avatar.get_node_or_null("PlayerNameLabel") as Label3D
	var portraits := remote_player.avatar.find_children("FamilyPortrait", "Sprite3D", true, false)
	_check(identity_plate != null and identity_plate.visibility_range_end <= 34.0, "Remote identity uses one bounded distance-fading plate")
	_check(name_label != null and name_label.text == "Paint Pal 3" and name_label.pixel_size <= 0.0035, "Nameplate is compact and omits redundant team text")
	var portrait := portraits[0] as Sprite3D if portraits.size() == 1 else null
	_check(portrait != null and portrait.position.x == 0.0 and portrait.position.y >= 2.35, "Family portrait floats directly above the player's head")
	_check(portrait != null and portrait.pixel_size * 96.0 >= 0.45, "Family portrait remains clearly readable at gameplay distance")
	_check(portrait != null and portrait.visible, "A replicated family portrait is visible during normal play")
	remote_player.avatar.set_spectator_focus(true)
	_check(portrait != null and portrait.visible, "A family portrait remains visible while spectating that player")
	_check(name_label != null and not name_label.visible, "Spectating keeps the portrait but retires the chase-camera nameplate")
	remote_player.avatar.set_spectator_focus(false)
	_check(remote_player.avatar.find_child("PortraitBadge", true, false) == null, "Family portrait appears exactly once without a duplicate badge")
	var readability_ring := remote_player.avatar.get_node_or_null("ReadabilityRing") as MeshInstance3D
	var protection_shell := remote_player.avatar.get_node_or_null("SpawnProtectionShell") as MeshInstance3D
	_check(readability_ring != null and readability_ring.visible and readability_ring.visibility_range_end <= 24.0, "Remote players use a bounded team-color grounding cue")
	remote_player.set_competitive_state(false, true, true)
	_check(protection_shell != null and protection_shell.visible, "Spawn protection adds a restrained visible shell")
	remote_player.set_competitive_state(true, false, true)
	_check(not readability_ring.visible and not protection_shell.visible, "Out players retire readability and protection visuals")
	remote_player.set_competitive_state(false, false, true)
	_check(readability_ring.visible and not protection_shell.visible, "Respawning restores only the active readability cue")
	remote_player.avatar.stop_audio_for_tests()
	remote_player.marker.action_audio.stop()
	remote_player.marker.action_audio.stream = null
	remote_player.queue_free()

	var local_showcase := NETWORK_PLAYER_SCENE.instantiate() as NetworkPaintballPlayer
	local_showcase.peer_id = 1
	local_showcase.display_name = "Local Winner"
	local_showcase.configure_family_profile(175, true, portrait_image.save_png_to_buffer())
	root.add_child(local_showcase)
	await process_frame
	local_showcase.set_physics_process(false)
	var local_portrait := local_showcase.avatar.get_node_or_null("FamilyPortrait") as Sprite3D
	_check(local_portrait != null and not local_portrait.visible, "The local portrait stays out of the normal first-person camera")
	local_showcase.avatar.set_cinematic_focus(true)
	_check(local_portrait != null and local_portrait.visible and local_portrait.layers == 1, "The local portrait appears when the winner camera reveals the player")
	local_showcase.avatar.set_cinematic_focus(false)
	_check(local_portrait != null and not local_portrait.visible, "Returning to first person hides only the local overhead portrait")
	local_showcase.avatar.stop_audio_for_tests()
	local_showcase.marker.action_audio.stop()
	local_showcase.marker.action_audio.stream = null
	local_showcase.queue_free()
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


func _has_team_surface(avatar: PaintballAvatarVisual, team_color: Color) -> bool:
	var expected := team_color.darkened(0.08)
	for mesh_variant in avatar.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if not mesh_instance.visible or mesh_instance.mesh == null:
			continue
		for surface_index in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
			if material != null and material.albedo_color.is_equal_approx(expected):
				return true
	return false
