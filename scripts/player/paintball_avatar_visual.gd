class_name PaintballAvatarVisual
extends Node3D
## Lightweight third-person presentation for the authoritative player capsule.
## The rig is cosmetic: collision, movement, and networking remain on the parent.

const CHARACTER_VARIANTS: Array[PackedScene] = [
	preload("res://assets/models/kenney/characters/character-male-a.glb"),
	preload("res://assets/models/kenney/characters/character-female-a.glb"),
]
const MODEL_CORRECTION_SCALES: Array[Vector3] = [
	# Normalize both source silhouettes to roughly 0.73 × 1.67 × 0.58 metres.
	Vector3(0.95, 2.48, 1.70),
	Vector3(0.66, 2.14, 1.16),
]
const LOCOMOTION_STATES: Array[StringName] = [
	&"idle", &"walk", &"sprint", &"crouch", &"jump", &"fall",
]
const UPPER_BODY_BONES: Array[String] = ["torso", "arm-left", "arm-right", "head"]

var _model_root: Node3D
var _skeleton: Skeleton3D
var _animation_player: AnimationPlayer
var _animation_tree: AnimationTree
var _locomotion: AnimationNodeStateMachinePlayback
var _current_locomotion: StringName = &""
var _style_index: int = -1
var _render_layer: int = 1
var _is_local_player: bool = false
var _is_out: bool = false
var _death_hide_remaining: float = 0.0
var _last_reloading: bool = false
var _team_color: Color = Color("29b6f6")
var _gear_scale_compensation: Vector3 = Vector3.ONE
var _portrait_texture: Texture2D
var _helmet_socket: BoneAttachment3D
var _torso_socket: BoneAttachment3D
var _marker_socket: BoneAttachment3D
var _floating_identity_nodes: Array[Node3D] = []
var _movement_audio: AudioStreamPlayer3D
var _action_audio: AudioStreamPlayer3D
var _motion_speed: float = 0.0
var _motion_grounded: bool = true
var _motion_crouching: bool = false
var _motion_sprinting: bool = false
var _step_elapsed: float = 0.0
var _step_random := RandomNumberGenerator.new()


func _ready() -> void:
	_step_random.randomize()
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
	_rebuild_model(0)


func _process(delta: float) -> void:
	_update_footsteps(delta)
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


func update_presentation(
		horizontal_speed: float,
		grounded: bool,
		vertical_speed: float,
		crouching: bool,
		sprinting: bool,
		aiming: bool,
		reloading: bool
	) -> void:
	if _is_out or _animation_tree == null or _locomotion == null:
		return
	_motion_speed = horizontal_speed
	_motion_grounded = grounded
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
		return
	_is_out = out
	_set_identity_visible(not out)
	if not is_instance_valid(_model_root):
		return
	if out:
		_model_root.visible = true
		_death_hide_remaining = 0.9
		if _animation_tree != null:
			_animation_tree.active = false
		if _animation_player != null and _animation_player.has_animation(&"die"):
			_animation_player.play(&"die", 0.08)
	else:
		_death_hide_remaining = 0.0
		_model_root.visible = true
		if _animation_tree != null:
			_animation_player.stop()
			_animation_tree.active = true
			_current_locomotion = &"idle"
			_locomotion.start(&"idle", true)


func register_identity_node(node: Node3D) -> void:
	if not _floating_identity_nodes.has(node):
		_floating_identity_nodes.append(node)
	node.visible = not _is_local_player and not _is_out


func get_animation_names() -> PackedStringArray:
	return _animation_player.get_animation_list() if _animation_player != null else PackedStringArray()


func get_model_mesh_count() -> int:
	return _model_root.find_children("*", "MeshInstance3D", true, false).size() \
		if is_instance_valid(_model_root) else 0


func get_triangle_count() -> int:
	if not is_instance_valid(_model_root):
		return 0
	var triangle_count := 0
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance.mesh != null:
			triangle_count += int(mesh_instance.mesh.get_faces().size() / 3)
	return triangle_count


func get_locomotion_state() -> StringName:
	return _current_locomotion


func get_visual_bounds() -> AABB:
	if not is_instance_valid(_model_root):
		return AABB()
	var combined := AABB()
	var found := false
	for mesh_variant in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance.mesh == null:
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
		_model_root.queue_free()
	if is_instance_valid(_animation_tree):
		_animation_tree.queue_free()
	_model_root = CHARACTER_VARIANTS[style_index].instantiate() as Node3D
	_model_root.name = "AnimatedCharacter"
	_model_root.scale = MODEL_CORRECTION_SCALES[style_index]
	var style_scale := MODEL_CORRECTION_SCALES[style_index]
	var reference_scale := MODEL_CORRECTION_SCALES[0]
	_gear_scale_compensation = Vector3(
		reference_scale.x / style_scale.x,
		reference_scale.y / style_scale.y,
		reference_scale.z / style_scale.z
	)
	add_child(_model_root)
	_style_index = style_index
	_skeleton = _model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_animation_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton == null or _animation_player == null:
		push_error("Paintball character is missing its imported skeleton or animations.")
		return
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
		state_animation.animation = state_name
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

	var aim_animation := AnimationNodeAnimation.new()
	aim_animation.animation = &"holding-both"
	var aim_blend := AnimationNodeBlend2.new()
	_configure_upper_body_filter(aim_blend)
	blend_tree.add_node(&"aim_pose", aim_animation, Vector2(0.0, 300.0))
	blend_tree.add_node(&"aim_blend", aim_blend, Vector2(240.0, 120.0))
	blend_tree.connect_node(&"aim_blend", 0, &"locomotion")
	blend_tree.connect_node(&"aim_blend", 1, &"aim_pose")

	var fire_animation := AnimationNodeAnimation.new()
	fire_animation.animation = &"holding-both-shoot"
	var fire_one_shot := AnimationNodeOneShot.new()
	fire_one_shot.fadein_time = 0.025
	fire_one_shot.fadeout_time = 0.11
	_configure_upper_body_filter(fire_one_shot)
	blend_tree.add_node(&"fire_pose", fire_animation, Vector2(240.0, 300.0))
	blend_tree.add_node(&"fire", fire_one_shot, Vector2(470.0, 120.0))
	blend_tree.connect_node(&"fire", 0, &"aim_blend")
	blend_tree.connect_node(&"fire", 1, &"fire_pose")

	var reload_animation := AnimationNodeAnimation.new()
	reload_animation.animation = &"pick-up"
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


func _configure_upper_body_filter(animation_node: AnimationNode) -> void:
	animation_node.filter_enabled = true
	var model_node_name := str(_skeleton.get_parent().name)
	for bone_name in UPPER_BODY_BONES:
		animation_node.set_filter_path(
			NodePath("%s/Skeleton3D:%s" % [model_node_name, bone_name]),
			true
		)


func _build_paintball_gear() -> void:
	_helmet_socket = _make_bone_socket("HelmetSocket", &"head")
	_torso_socket = _make_bone_socket("JerseySocket", &"torso")
	# The Mini Character rig has rigid one-bone arms and no hand socket. Mounting
	# the marker at the torso keeps it aligned while the filtered holding pose
	# brings both arms around it, without per-frame IK or extra network state.
	_marker_socket = _make_bone_socket("MarkerSocket", &"torso")

	var pad_material := _material(Color("16243a"), 0.72, 0.08)
	var visor_material := _material(Color(0.25, 0.76, 0.96, 0.68), 0.22, 0.18)
	visor_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var marker_material := _material(Color("26374f"), 0.62, 0.12)
	var accent_material := _material(_team_color.lightened(0.12), 0.6, 0.0)

	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.19
	helmet_mesh.height = 0.29
	helmet_mesh.radial_segments = 10
	helmet_mesh.rings = 6
	_add_mesh(_helmet_socket, "SafetyHelmet", helmet_mesh, pad_material, Vector3(0.0, 0.085, 0.025), Vector3.ZERO, Vector3(1.0, 0.62, 0.88))
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.27, 0.047, 0.04)
	_add_mesh(_helmet_socket, "MaskVisor", visor_mesh, visor_material, Vector3(0.0, 0.065, -0.174), Vector3(-0.06, 0.0, 0.0))
	var jaw_mesh := BoxMesh.new()
	jaw_mesh.size = Vector3(0.26, 0.055, 0.065)
	_add_mesh(_helmet_socket, "MaskGuard", jaw_mesh, pad_material, Vector3(0.0, -0.01, -0.165), Vector3(0.1, 0.0, 0.0))

	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.29, 0.105, 0.026)
	_add_mesh(_torso_socket, "TeamJersey", vest_mesh, accent_material, Vector3(0.0, 0.105, -0.132))
	var back_plate_mesh := BoxMesh.new()
	back_plate_mesh.size = Vector3(0.29, 0.105, 0.026)
	_add_mesh(_torso_socket, "TeamBackPlate", back_plate_mesh, accent_material, Vector3(0.0, 0.105, 0.132))
	var chest_mesh := BoxMesh.new()
	chest_mesh.size = Vector3(0.10, 0.034, 0.02)
	_add_mesh(_torso_socket, "ChestPad", chest_mesh, pad_material, Vector3(0.0, 0.075, -0.148))

	var marker_body := BoxMesh.new()
	marker_body.size = Vector3(0.105, 0.06, 0.23)
	_add_mesh(_marker_socket, "RecreationalMarker", marker_body, marker_material, Vector3(0.105, 0.17, -0.245), Vector3(-0.08, 0.0, 0.0), Vector3(1.0, 0.72, 0.9))
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.022
	barrel_mesh.bottom_radius = 0.029
	barrel_mesh.height = 0.25
	barrel_mesh.radial_segments = 8
	_add_mesh(_marker_socket, "MarkerBarrel", barrel_mesh, marker_material, Vector3(0.105, 0.18, -0.43), Vector3(PI * 0.5, 0.0, 0.0), Vector3(1.0, 0.88, 1.0))
	var hopper_mesh := SphereMesh.new()
	hopper_mesh.radius = 0.072
	hopper_mesh.height = 0.105
	hopper_mesh.radial_segments = 8
	hopper_mesh.rings = 4
	_add_mesh(_marker_socket, "PaintHopper", hopper_mesh, accent_material, Vector3(0.105, 0.235, -0.225), Vector3.ZERO, Vector3(1.0, 0.58, 0.82))


func _refresh_cosmetics() -> void:
	if not is_instance_valid(_model_root):
		return
	for team_mesh_name in ["TeamJersey", "TeamBackPlate", "PaintHopper"]:
		var team_mesh := _model_root.find_child(team_mesh_name, true, false) as MeshInstance3D
		if team_mesh != null:
			team_mesh.material_override = _material(_team_color.lightened(0.12), 0.6, 0.0)
	if is_instance_valid(_torso_socket):
		var old_badge := _torso_socket.get_node_or_null("PortraitBadge")
		if old_badge != null:
			_torso_socket.remove_child(old_badge)
			old_badge.queue_free()
		if _portrait_texture != null:
			var badge := Sprite3D.new()
			badge.name = "PortraitBadge"
			badge.texture = _portrait_texture
			badge.position = Vector3(0.0, 0.1, -0.143) * _gear_scale_compensation
			badge.rotation.y = PI
			badge.pixel_size = 0.00135
			badge.scale = _gear_scale_compensation
			badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_torso_socket.add_child(badge)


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
	instance.position = mesh_position * _gear_scale_compensation
	instance.rotation = mesh_rotation
	instance.scale = mesh_scale * _gear_scale_compensation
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
			identity_node.visible = visible_now and not _is_local_player


func _update_footsteps(delta: float) -> void:
	if _is_out or not _motion_grounded or _motion_speed < 0.75:
		_step_elapsed = 0.0
		return
	var interval := 0.31 if _motion_sprinting else (0.56 if _motion_crouching else 0.43)
	_step_elapsed += delta
	if _step_elapsed < interval:
		return
	_step_elapsed = fmod(_step_elapsed, interval)
	_movement_audio.stream = FriendlyAudio.soft_step()
	_movement_audio.volume_db = -14.0 if _motion_crouching else (-8.5 if _motion_sprinting else -11.0)
	_movement_audio.pitch_scale = _step_random.randf_range(0.9, 1.1)
	_movement_audio.play()
