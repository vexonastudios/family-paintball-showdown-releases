class_name PaintballAvatarVisual
extends Node3D
## Lightweight third-person presentation for the authoritative player capsule.
## The rig is cosmetic: collision, movement, and networking remain on the parent.

const CHARACTER_VARIANTS: Array[PackedScene] = [
	preload("res://assets/models/quaternius/toon_shooter/character_soldier.gltf"),
	preload("res://assets/models/quaternius/toon_shooter/character_enemy.gltf"),
	preload("res://assets/models/quaternius/toon_shooter/character_hazmat.gltf"),
]
const MODEL_CORRECTION_SCALES: Array[Vector3] = [
	# Normalize both source silhouettes to roughly 0.73 × 1.67 × 0.58 metres.
	Vector3.ONE * 0.82,
	Vector3.ONE * 0.82,
	Vector3.ONE * 0.82,
]
const LOCOMOTION_STATES: Array[StringName] = [
	&"idle", &"walk", &"sprint", &"crouch", &"jump", &"fall",
]
const LOCOMOTION_CLIPS := {
	&"idle": &"Idle",
	&"walk": &"Walk",
	&"sprint": &"Run_Gun",
	&"crouch": &"Duck",
	&"jump": &"Jump",
	&"fall": &"Jump_Idle",
}
const LOOPING_CLIPS: Array[StringName] = [
	&"Idle", &"Idle_Shoot", &"Walk", &"Walk_Shoot", &"Run", &"Run_Gun", &"Run_Shoot", &"Duck",
]
const UPPER_BODY_BONES: Array[String] = [
	"Torso", "Neck", "Head", "Head_2",
	"Shoulder.L", "UpperArm.L", "LowerArm.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R",
]
const IMPORTED_EQUIPMENT: Array[String] = [
	"AK", "GrenadeLauncher", "Knife_1", "Knife_2", "Pistol", "Revolver",
	"Revolver_Small", "RocketLauncher", "ShortCannon", "Shotgun", "Shovel",
	"SMG", "Sniper", "Sniper_2",
]
const TEAM_MATERIAL_NAMES: Array[String] = [
	"Character_Main", "Pants", "Enemy_Red", "Hazmat_Main",
]
const FOOT_BONES: Array[StringName] = [&"Foot.L", &"Foot.R"]
const MAX_GROUNDING_CORRECTION := 0.16

var _model_root: Node3D
var _skeleton: Skeleton3D
var _animation_player: AnimationPlayer
var _animation_tree: AnimationTree
var _locomotion: AnimationNodeStateMachinePlayback
var _locomotion_playback_scale: float = 1.0
var _current_locomotion: StringName = &""
var _style_index: int = -1
var _render_layer: int = 1
var _is_local_player: bool = false
var _is_out: bool = false
var _death_hide_remaining: float = 0.0
var _last_reloading: bool = false
var _team_color: Color = Color("29b6f6")
var _portrait_texture: Texture2D
var _marker_socket: Node3D
var _floating_identity_nodes: Array[Node3D] = []
var _spectator_identity_nodes: Array[Node3D] = []
var _spectator_focus: bool = false
var _cinematic_focus: bool = false
var _movement_audio: AudioStreamPlayer3D
var _action_audio: AudioStreamPlayer3D
var _motion_speed: float = 0.0
var _motion_grounded: bool = true
var _motion_crouching: bool = false
var _motion_sprinting: bool = false
var _motion_vertical_speed: float = 0.0
var _motion_direction: Vector2 = Vector2.ZERO
var _motion_initialized: bool = false
var _step_elapsed: float = 0.0
var _step_random := RandomNumberGenerator.new()
var _readability_ring: MeshInstance3D
var _protection_shell: MeshInstance3D
var _readability_ring_material: StandardMaterial3D
var _protection_shell_material: StandardMaterial3D
var _spawn_protected: bool = false
var _readability_elapsed: float = 0.0
var _reduce_motion: bool = false
var _model_ground_y: float = 0.0
var _ground_reference_foot_y: float = 0.0
var _grounding_ready: bool = false
var _foot_bone_indices := PackedInt32Array()


func _ready() -> void:
	_step_random.randomize()
	var settings := get_node_or_null("/root/SettingsManager")
	_reduce_motion = settings != null and bool(settings.get("reduce_motion"))
	_build_readability_visuals()
	_movement_audio = AudioStreamPlayer3D.new()
	_movement_audio.name = "MovementAudio"
	_movement_audio.bus = &"Effects"
	_movement_audio.max_distance = 16.0
	_movement_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_movement_audio)
	_action_audio = AudioStreamPlayer3D.new()
	_action_audio.name = "ActionAudio3D"
	_action_audio.bus = &"Effects"
	_action_audio.max_distance = 22.0
	_action_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_action_audio)


func _process(delta: float) -> void:
	_update_model_grounding_and_lean(delta)
	_update_footsteps(delta)
	_update_readability_visuals(delta)
	if _death_hide_remaining > 0.0:
		_death_hide_remaining = maxf(0.0, _death_hide_remaining - delta)
		if _death_hide_remaining <= 0.0 and _is_out and is_instance_valid(_model_root):
			_model_root.visible = false


func configure(
		team_color: Color,
		style_seed: int,
		local_player: bool,
		portrait_texture: Texture2D = null
	) -> void:
	_team_color = team_color
	_is_local_player = local_player
	_render_layer = 2 if local_player else 1
	_portrait_texture = portrait_texture
	var requested_style := posmod(style_seed, CHARACTER_VARIANTS.size())
	if requested_style != _style_index:
		_rebuild_model(requested_style)
	else:
		_refresh_cosmetics()
	_apply_render_layer(self)
	_refresh_readability_state()


func update_presentation(
		horizontal_speed: float,
		grounded: bool,
		vertical_speed: float,
		crouching: bool,
		sprinting: bool,
		aiming: bool,
		reloading: bool,
		movement_direction: Vector2 = Vector2.ZERO
	) -> void:
	if _is_out or _animation_tree == null or _locomotion == null:
		return
	if _motion_initialized:
		if _motion_grounded and not grounded and vertical_speed > 0.5:
			_play_movement_cue(FriendlyAudio.jump_takeoff(), -5.0, 0.98, 1.03)
		elif not _motion_grounded and grounded and _motion_vertical_speed < -1.2:
			_play_movement_cue(FriendlyAudio.landing(), -3.5, 0.96, 1.02)
	_motion_initialized = true
	_motion_speed = horizontal_speed
	_motion_grounded = grounded
	_motion_vertical_speed = vertical_speed
	_motion_direction = movement_direction.limit_length(1.0)
	_motion_crouching = crouching
	_motion_sprinting = sprinting
	var requested_state: StringName
	if not grounded:
		requested_state = &"jump" if vertical_speed > 0.15 else &"fall"
	elif crouching:
		requested_state = &"crouch"
	elif horizontal_speed < 0.18:
		requested_state = &"idle"
	elif sprinting and horizontal_speed > 5.6:
		requested_state = &"sprint"
	else:
		requested_state = &"walk"
	if requested_state != _current_locomotion:
		_current_locomotion = requested_state
		_locomotion.travel(requested_state)
	_locomotion_playback_scale = _playback_scale_for(requested_state, horizontal_speed)
	_animation_tree.set("parameters/locomotion_rate/scale", _locomotion_playback_scale)
	_animation_tree.set("parameters/aim_blend/blend_amount", 1.0 if aiming and grounded else 0.0)
	if reloading and not _last_reloading:
		_animation_tree.set("parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_last_reloading = reloading


func play_fire() -> void:
	if _animation_tree != null and not _is_out:
		_animation_tree.set("parameters/fire/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		if not _is_local_player:
			_action_audio.stream = FriendlyAudio.paint_pop()
			_action_audio.volume_db = -7.0
			_action_audio.pitch_scale = _step_random.randf_range(0.94, 1.07)
			_action_audio.play()


func set_out(out: bool) -> void:
	if out == _is_out:
		_refresh_readability_state()
		return
	_is_out = out
	_set_identity_visible(not out)
	_refresh_readability_state()
	if not is_instance_valid(_model_root):
		return
	if out:
		_model_root.visible = true
		_death_hide_remaining = 1.15
		if _animation_tree != null:
			_animation_tree.active = false
		if _animation_player != null and _animation_player.has_animation(&"Death"):
			_animation_player.play(&"Death", 0.08)
	else:
		_death_hide_remaining = 0.0
		_model_root.visible = true
		if _animation_tree != null:
			_animation_player.stop()
			_animation_tree.active = true
			_current_locomotion = &"idle"
			_locomotion.start(&"idle", true)


func set_spawn_protected(protected: bool) -> void:
	_spawn_protected = protected and not _is_out
	_readability_elapsed = 0.0
	_refresh_readability_state()


func register_identity_node(node: Node3D, visible_when_spectating: bool = false) -> void:
	if not _floating_identity_nodes.has(node):
		_floating_identity_nodes.append(node)
	if visible_when_spectating and not _spectator_identity_nodes.has(node):
		_spectator_identity_nodes.append(node)
	node.visible = not _is_out and (not _is_local_player or _cinematic_focus)


func set_spectator_focus(focused: bool) -> void:
	# Keep the recognizable portrait above the watched avatar, but hide the
	# closer nameplate pieces so they cannot sit in the chase camera.
	_spectator_focus = focused
	_set_identity_visible(not _is_out)


func set_cinematic_focus(focused: bool) -> void:
	# The local body normally uses a hidden render layer so it cannot clip into
	# first person. Reveal it, including its portrait, while the winner camera is active.
	_cinematic_focus = focused
	if _is_local_player:
		_render_layer = 1 if focused else 2
		_apply_render_layer(self)
	if is_instance_valid(_model_root):
		_model_root.visible = not _is_out
	_set_identity_visible(not _is_out)


func get_animation_names() -> PackedStringArray:
	return _animation_player.get_animation_list() if _animation_player != null else PackedStringArray()


func get_model_mesh_count() -> int:
	if not is_instance_valid(_model_root):
		return 0
	var mesh_count := 0
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance.visible and mesh_instance.mesh != null:
			mesh_count += 1
	return mesh_count


func get_triangle_count() -> int:
	if not is_instance_valid(_model_root):
		return 0
	var triangle_count := 0
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance.visible and mesh_instance.mesh != null:
			triangle_count += int(mesh_instance.mesh.get_faces().size() / 3)
	return triangle_count


func get_locomotion_state() -> StringName:
	return _current_locomotion


func get_locomotion_playback_scale() -> float:
	return _locomotion_playback_scale


func get_ground_contact_height() -> float:
	return _lowest_foot_height()


func get_visual_bounds() -> AABB:
	if not is_instance_valid(_model_root):
		return AABB()
	var combined := AABB()
	var found := false
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if not mesh_instance.visible or mesh_instance.mesh == null:
			continue
		var relative_transform: Transform3D = global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds: AABB = relative_transform * mesh_instance.get_aabb()
		combined = combined.merge(mesh_bounds) if found else mesh_bounds
		found = true
	return combined


func is_action_animation_active(action_name: StringName) -> bool:
	if _animation_tree == null or action_name not in [&"fire", &"reload"]:
		return false
	return bool(_animation_tree.get("parameters/%s/active" % action_name))


func is_character_visible() -> bool:
	return is_instance_valid(_model_root) and _model_root.visible


func is_out_presentation() -> bool:
	return _is_out


func stop_audio_for_tests() -> void:
	for player in [_movement_audio, _action_audio]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null


func _rebuild_model(style_index: int) -> void:
	if is_instance_valid(_model_root):
		remove_child(_model_root)
		_model_root.queue_free()
	if is_instance_valid(_animation_tree):
		remove_child(_animation_tree)
		_animation_tree.queue_free()
	_model_root = CHARACTER_VARIANTS[style_index].instantiate() as Node3D
	_model_root.name = "AnimatedCharacter"
	_model_root.scale = MODEL_CORRECTION_SCALES[style_index]
	_model_root.position = Vector3.ZERO
	# Source characters face +Z. Gameplay forward is -Z.
	_model_root.rotation.y = PI
	add_child(_model_root)
	_style_index = style_index
	_skeleton = _model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_animation_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton == null or _animation_player == null:
		push_error("Paintball character is missing its imported skeleton or animations.")
		return
	_grounding_ready = false
	_foot_bone_indices.clear()
	for foot_name in FOOT_BONES:
		var bone_index := _skeleton.find_bone(foot_name)
		if bone_index >= 0:
			_foot_bone_indices.append(bone_index)
	for clip_name in LOOPING_CLIPS:
		if _animation_player.has_animation(clip_name):
			_animation_player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	_build_animation_tree()
	_build_paintball_gear()
	_refresh_cosmetics()
	_apply_render_layer(self)
	var restore_out_state := _is_out
	_is_out = false
	set_out(restore_out_state)


func _build_animation_tree() -> void:
	_animation_tree = AnimationTree.new()
	_animation_tree.name = "PresentationAnimationTree"
	add_child(_animation_tree)
	_animation_tree.anim_player = _animation_tree.get_path_to(_animation_player)

	var blend_tree := AnimationNodeBlendTree.new()
	var state_machine := AnimationNodeStateMachine.new()
	for state_index in LOCOMOTION_STATES.size():
		var state_name := LOCOMOTION_STATES[state_index]
		var state_animation := AnimationNodeAnimation.new()
		state_animation.animation = LOCOMOTION_CLIPS[state_name]
		state_machine.add_node(state_name, state_animation, Vector2(float(state_index) * 180.0, 0.0))
	for from_state in LOCOMOTION_STATES:
		for to_state in LOCOMOTION_STATES:
			if from_state == to_state:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = 0.12
			transition.reset = true
			state_machine.add_transition(from_state, to_state, transition)
	blend_tree.add_node(&"locomotion", state_machine, Vector2(0.0, 120.0))
	var locomotion_rate := AnimationNodeTimeScale.new()
	blend_tree.add_node(&"locomotion_rate", locomotion_rate, Vector2(220.0, 120.0))
	blend_tree.connect_node(&"locomotion_rate", 0, &"locomotion")

	var aim_animation := AnimationNodeAnimation.new()
	aim_animation.animation = &"Idle_Shoot"
	var aim_blend := AnimationNodeBlend2.new()
	_configure_upper_body_filter(aim_blend)
	blend_tree.add_node(&"aim_pose", aim_animation, Vector2(0.0, 300.0))
	blend_tree.add_node(&"aim_blend", aim_blend, Vector2(440.0, 120.0))
	blend_tree.connect_node(&"aim_blend", 0, &"locomotion_rate")
	blend_tree.connect_node(&"aim_blend", 1, &"aim_pose")

	var fire_animation := AnimationNodeAnimation.new()
	fire_animation.animation = &"Idle_Shoot"
	var fire_one_shot := AnimationNodeOneShot.new()
	fire_one_shot.fadein_time = 0.025
	fire_one_shot.fadeout_time = 0.11
	_configure_upper_body_filter(fire_one_shot)
	blend_tree.add_node(&"fire_pose", fire_animation, Vector2(240.0, 300.0))
	blend_tree.add_node(&"fire", fire_one_shot, Vector2(470.0, 120.0))
	blend_tree.connect_node(&"fire", 0, &"aim_blend")
	blend_tree.connect_node(&"fire", 1, &"fire_pose")

	var reload_animation := AnimationNodeAnimation.new()
	reload_animation.animation = &"Idle"
	var reload_one_shot := AnimationNodeOneShot.new()
	reload_one_shot.fadein_time = 0.08
	reload_one_shot.fadeout_time = 0.12
	_configure_upper_body_filter(reload_one_shot)
	blend_tree.add_node(&"reload_pose", reload_animation, Vector2(470.0, 300.0))
	blend_tree.add_node(&"reload", reload_one_shot, Vector2(700.0, 120.0))
	blend_tree.connect_node(&"reload", 0, &"fire")
	blend_tree.connect_node(&"reload", 1, &"reload_pose")
	blend_tree.connect_node(&"output", 0, &"reload")

	_animation_tree.tree_root = blend_tree
	_animation_tree.active = true
	_locomotion = _animation_tree.get("parameters/locomotion/playback") as AnimationNodeStateMachinePlayback
	_current_locomotion = &"idle"
	_locomotion.start(&"idle", true)
	_locomotion_playback_scale = 1.0
	call_deferred(&"_calibrate_model_grounding")


func _playback_scale_for(state: StringName, horizontal_speed: float) -> float:
	match state:
		&"walk":
			return clampf(horizontal_speed / 3.9, 0.68, 1.38)
		&"sprint":
			return clampf(horizontal_speed / 6.4, 0.86, 1.26)
		&"crouch":
			return clampf(horizontal_speed / 3.0, 0.72, 1.16)
		_:
			return 1.0


func _calibrate_model_grounding() -> void:
	if not is_instance_valid(_model_root) or not is_instance_valid(_skeleton):
		return
	_model_root.position.y = 0.0
	var bounds := get_visual_bounds()
	if bounds.size.is_zero_approx():
		return
	# Imported rigs are authored around slightly different origins. Anchor the
	# rendered sole to the CharacterBody origin once, then preserve that contact
	# while locomotion animations move the ankle bones.
	_model_ground_y = -bounds.position.y
	_model_root.position.y = _model_ground_y
	_ground_reference_foot_y = _lowest_foot_height()
	_grounding_ready = not is_inf(_ground_reference_foot_y)


func _lowest_foot_height() -> float:
	if not is_instance_valid(_skeleton) or _foot_bone_indices.is_empty():
		return INF
	var skeleton_to_avatar := global_transform.affine_inverse() * _skeleton.global_transform
	var lowest := INF
	for bone_index in _foot_bone_indices:
		var foot_position := skeleton_to_avatar * _skeleton.get_bone_global_pose(bone_index).origin
		lowest = minf(lowest, foot_position.y)
	return lowest


func _update_model_grounding_and_lean(delta: float) -> void:
	if not is_instance_valid(_model_root):
		return
	if not _grounding_ready:
		_calibrate_model_grounding()
	var target_y := _model_ground_y
	if _grounding_ready and _motion_grounded and not _is_out:
		var current_foot_y := _lowest_foot_height()
		if not is_inf(current_foot_y):
			target_y = _model_root.position.y + _ground_reference_foot_y - current_foot_y
			target_y = clampf(
				target_y,
				_model_ground_y - MAX_GROUNDING_CORRECTION,
				_model_ground_y + MAX_GROUNDING_CORRECTION
			)
	_model_root.position.y = lerpf(
		_model_root.position.y,
		target_y,
		clampf(delta * (22.0 if _motion_grounded else 10.0), 0.0, 1.0)
	)
	var motion_amount := clampf(_motion_speed / 7.4, 0.0, 1.0) if _motion_grounded else 0.0
	var target_pitch := deg_to_rad(3.2) * _motion_direction.y * motion_amount
	var target_roll := deg_to_rad(-4.0) * _motion_direction.x * motion_amount
	if _reduce_motion:
		target_pitch = 0.0
		target_roll = 0.0
	_model_root.rotation.x = lerp_angle(_model_root.rotation.x, target_pitch, clampf(delta * 10.0, 0.0, 1.0))
	_model_root.rotation.y = PI
	_model_root.rotation.z = lerp_angle(_model_root.rotation.z, target_roll, clampf(delta * 10.0, 0.0, 1.0))


func _configure_upper_body_filter(animation_node: AnimationNode) -> void:
	animation_node.filter_enabled = true
	var model_node_name := str(_skeleton.get_parent().name)
	for bone_name in UPPER_BODY_BONES:
		if _skeleton.find_bone(bone_name) < 0:
			continue
		animation_node.set_filter_path(
			NodePath("%s/%s:%s" % [model_node_name, _skeleton.name, bone_name]),
			true
		)


func _build_paintball_gear() -> void:
	# The source pack includes an equipment library on the right-hand socket. None
	# of it is rendered: the Shotgun transform is retained only as a proven hand
	# alignment point for this compact recreational paintball marker.
	_marker_socket = null
	for equipment_name in IMPORTED_EQUIPMENT:
		var equipment := _model_root.find_child(equipment_name, true, false) as MeshInstance3D
		if equipment == null:
			continue
		equipment.visible = false
		if equipment_name == "Shotgun":
			var marker_anchor := Node3D.new()
			marker_anchor.name = "MarkerHandAnchor"
			marker_anchor.transform = equipment.transform
			equipment.get_parent().add_child(marker_anchor)
			_marker_socket = marker_anchor
	if _marker_socket == null:
		_marker_socket = _make_bone_socket("MarkerSocket", &"Index1.R")

	var marker_rig := Node3D.new()
	marker_rig.name = "PaintballMarkerRig"
	marker_rig.scale = Vector3.ONE * 0.68
	_marker_socket.add_child(marker_rig)
	var marker_material := _material(Color("26374f"), 0.62, 0.12)
	var accent_material := _material(_team_color.lightened(0.08), 0.58, 0.02)
	var tank_material := _material(Color("53677c"), 0.42, 0.34)

	var marker_body := BoxMesh.new()
	marker_body.size = Vector3(0.92, 0.25, 0.28)
	_add_mesh(marker_rig, "RecreationalMarker", marker_body, marker_material, Vector3(-0.36, 0.0, 0.0))
	var accent_rail := BoxMesh.new()
	accent_rail.size = Vector3(0.58, 0.07, 0.3)
	_add_mesh(marker_rig, "TeamAccentRail", accent_rail, accent_material, Vector3(-0.34, 0.15, 0.0))
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.055
	barrel_mesh.bottom_radius = 0.07
	barrel_mesh.height = 0.78
	barrel_mesh.radial_segments = 8
	_add_mesh(marker_rig, "MarkerBarrel", barrel_mesh, marker_material, Vector3(-1.0, 0.015, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	var hopper_mesh := SphereMesh.new()
	hopper_mesh.radius = 0.2
	hopper_mesh.height = 0.29
	hopper_mesh.radial_segments = 8
	hopper_mesh.rings = 4
	_add_mesh(marker_rig, "PaintHopper", hopper_mesh, accent_material, Vector3(-0.32, 0.34, 0.0), Vector3.ZERO, Vector3(1.0, 0.72, 0.9))
	var feed_mesh := CylinderMesh.new()
	feed_mesh.top_radius = 0.055
	feed_mesh.bottom_radius = 0.065
	feed_mesh.height = 0.18
	feed_mesh.radial_segments = 8
	_add_mesh(marker_rig, "FeedNeck", feed_mesh, tank_material, Vector3(-0.32, 0.19, 0.0))
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.18, 0.42, 0.2)
	_add_mesh(marker_rig, "MarkerGrip", grip_mesh, marker_material, Vector3(0.0, -0.24, 0.0), Vector3(0.0, 0.0, -0.14))
	var tank_mesh := CylinderMesh.new()
	tank_mesh.top_radius = 0.105
	tank_mesh.bottom_radius = 0.13
	tank_mesh.height = 0.52
	tank_mesh.radial_segments = 10
	_add_mesh(marker_rig, "AirTank", tank_mesh, tank_material, Vector3(0.28, -0.03, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	var foregrip_mesh := BoxMesh.new()
	foregrip_mesh.size = Vector3(0.16, 0.32, 0.18)
	_add_mesh(marker_rig, "MarkerForegrip", foregrip_mesh, marker_material, Vector3(-0.62, -0.22, 0.0), Vector3(0.0, 0.0, 0.1))


func _refresh_cosmetics() -> void:
	if not is_instance_valid(_model_root):
		return
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var customized_mesh := mesh_instance.mesh.duplicate() as Mesh
		var mesh_changed := false
		for surface_index in customized_mesh.get_surface_count():
			var source_material := customized_mesh.surface_get_material(surface_index) as StandardMaterial3D
			if source_material == null or source_material.resource_name not in TEAM_MATERIAL_NAMES:
				continue
			var team_material := source_material.duplicate() as StandardMaterial3D
			team_material.albedo_color = (
				_team_color.darkened(0.26)
				if source_material.resource_name == "Pants"
				else _team_color.darkened(0.08)
			)
			team_material.roughness = 0.68
			customized_mesh.surface_set_material(surface_index, team_material)
			mesh_changed = true
		if mesh_changed:
			mesh_instance.mesh = customized_mesh
	for team_mesh_name in ["TeamAccentRail", "PaintHopper"]:
		var team_mesh := _model_root.find_child(team_mesh_name, true, false) as MeshInstance3D
		if team_mesh != null:
			team_mesh.material_override = _material(_team_color.lightened(0.08), 0.58, 0.02)
	_refresh_readability_materials()


func _build_readability_visuals() -> void:
	_readability_ring = MeshInstance3D.new()
	_readability_ring.name = "ReadabilityRing"
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.48
	ring_mesh.bottom_radius = 0.48
	ring_mesh.height = 0.018
	ring_mesh.radial_segments = 24
	_readability_ring.mesh = ring_mesh
	_readability_ring.position.y = 0.025
	_readability_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_readability_ring.visibility_range_end = 24.0
	_readability_ring.visibility_range_end_margin = 4.0
	_readability_ring.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(_readability_ring)

	_protection_shell = MeshInstance3D.new()
	_protection_shell.name = "SpawnProtectionShell"
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.64
	shell_mesh.height = 1.88
	shell_mesh.radial_segments = 16
	shell_mesh.rings = 8
	_protection_shell.mesh = shell_mesh
	_protection_shell.position.y = 0.94
	_protection_shell.scale = Vector3(0.86, 1.0, 0.86)
	_protection_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_protection_shell.visibility_range_end = 28.0
	_protection_shell.visibility_range_end_margin = 5.0
	_protection_shell.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(_protection_shell)
	_refresh_readability_materials()
	_refresh_readability_state()


func _refresh_readability_materials() -> void:
	if not is_instance_valid(_readability_ring) or not is_instance_valid(_protection_shell):
		return
	_readability_ring_material = StandardMaterial3D.new()
	_readability_ring_material.albedo_color = Color(_team_color, 0.20)
	_readability_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_readability_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_readability_ring_material.emission_enabled = true
	_readability_ring_material.emission = _team_color.lightened(0.08)
	_readability_ring_material.emission_energy_multiplier = 0.36
	_readability_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_readability_ring_material.render_priority = -2
	_readability_ring.material_override = _readability_ring_material

	_protection_shell_material = StandardMaterial3D.new()
	_protection_shell_material.albedo_color = Color(_team_color.lightened(0.18), 0.105)
	_protection_shell_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_protection_shell_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_protection_shell_material.emission_enabled = true
	_protection_shell_material.emission = _team_color.lightened(0.25)
	_protection_shell_material.emission_energy_multiplier = 0.44
	_protection_shell_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_protection_shell_material.render_priority = -1
	_protection_shell.material_override = _protection_shell_material


func _refresh_readability_state() -> void:
	if not is_instance_valid(_readability_ring) or not is_instance_valid(_protection_shell):
		return
	var remote_and_active := not _is_local_player and not _is_out
	_readability_ring.visible = remote_and_active
	_protection_shell.visible = remote_and_active and _spawn_protected
	if not _protection_shell.visible:
		_protection_shell.scale = Vector3(0.86, 1.0, 0.86)


func _update_readability_visuals(delta: float) -> void:
	if not is_instance_valid(_protection_shell) or not _protection_shell.visible:
		return
	_readability_elapsed += delta
	var pulse := 0.5 if _reduce_motion else (sin(_readability_elapsed * 4.6) * 0.5 + 0.5)
	var shell_alpha := lerpf(0.075, 0.135, pulse)
	_protection_shell_material.albedo_color = Color(_team_color.lightened(0.18), shell_alpha)
	if not _reduce_motion:
		var width := lerpf(0.85, 0.89, pulse)
		_protection_shell.scale = Vector3(width, lerpf(0.99, 1.015, pulse), width)


func _make_bone_socket(socket_name: String, bone_name: StringName) -> BoneAttachment3D:
	var socket := BoneAttachment3D.new()
	socket.name = socket_name
	socket.bone_name = bone_name
	_skeleton.add_child(socket)
	return socket


func _add_mesh(
		parent: Node3D,
		mesh_name: String,
		mesh: Mesh,
		material: Material,
		mesh_position: Vector3,
		mesh_rotation: Vector3 = Vector3.ZERO,
		mesh_scale: Vector3 = Vector3.ONE
	) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = mesh_position
	instance.rotation = mesh_rotation
	instance.scale = mesh_scale
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _apply_render_layer(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).layers = _render_layer
	for child in node.get_children():
		_apply_render_layer(child)


func _set_identity_visible(visible_now: bool) -> void:
	for identity_node in _floating_identity_nodes:
		if is_instance_valid(identity_node):
			var spectator_allows := not _spectator_focus or _spectator_identity_nodes.has(identity_node)
			identity_node.visible = visible_now and spectator_allows and (not _is_local_player or _cinematic_focus)


func _update_footsteps(delta: float) -> void:
	if _is_out or not _motion_grounded or _motion_speed < 0.75:
		_step_elapsed = 0.0
		return
	var interval := 0.34 if _motion_sprinting else (0.64 if _motion_crouching else 0.50)
	_step_elapsed += delta
	if _step_elapsed < interval:
		return
	_step_elapsed = fmod(_step_elapsed, interval)
	_movement_audio.stream = (
		FriendlyAudio.crouching_step()
		if _motion_crouching
		else (FriendlyAudio.sprinting_step() if _motion_sprinting else FriendlyAudio.walking_step())
	)
	# Local footsteps sit directly at the listener, so restrained levels prevent
	# the repeated cue from dominating marker, impact, and teammate audio.
	_movement_audio.volume_db = -16.0 if _motion_crouching else (-9.0 if _motion_sprinting else -12.0)
	_movement_audio.pitch_scale = _step_random.randf_range(0.98, 1.02)
	_movement_audio.play()


func _play_movement_cue(
		stream: AudioStream,
		volume_db: float,
		minimum_pitch: float,
		maximum_pitch: float
	) -> void:
	_movement_audio.stream = stream
	_movement_audio.volume_db = volume_db
	_movement_audio.pitch_scale = _step_random.randf_range(minimum_pitch, maximum_pitch)
	_movement_audio.play()
