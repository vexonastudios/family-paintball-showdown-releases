extends SceneTree
## Framework-free Phase 1 integration smoke test. Run with:
## godot --headless --path . --script res://tests/phase1_smoke_test.gd

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Phase 1] Starting smoke test")
	_check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "gl_compatibility", "Compatibility renderer is configured")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1280, "Viewport width is 1280")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 720, "Viewport height is 720")
	_check(int(ProjectSettings.get_setting("display/window/size/mode")) == DisplayServer.WINDOW_MODE_FULLSCREEN, "Every launch requests borderless fullscreen")
	_check(str(ProjectSettings.get_setting("application/boot_splash/image")) == "res://assets/textures/boot_splash.png", "The game uses its own branded boot splash")
	_check(FileAccess.file_exists("res://assets/textures/boot_splash.png"), "The branded boot splash is packaged with the game")
	_check(str(ProjectSettings.get_setting("application/config/icon")) == "res://assets/textures/icon.svg", "The game window uses the branded vector icon")
	_check(FileAccess.file_exists("res://assets/textures/icon.ico"), "The Windows build packages a multi-resolution taskbar icon")
	var export_preset := ConfigFile.new()
	var export_preset_loaded := export_preset.load("res://export_presets.cfg") == OK
	_check(export_preset_loaded, "The Windows export preset is readable")
	if export_preset_loaded:
		_check(str(export_preset.get_value("preset.0.options", "application/icon", "")) == "res://assets/textures/icon.ico", "The Windows executable embeds the taskbar icon")
		_check(str(export_preset.get_value("preset.0.options", "application/console_wrapper_icon", "")) == "res://assets/textures/icon.ico", "The Windows console wrapper embeds the same icon")
	var required_actions: Array[StringName] = [
		&"move_forward", &"move_backward", &"move_left", &"move_right", &"jump",
		&"sprint", &"fire", &"aim", &"reload", &"pause", &"scoreboard",
		&"look_left", &"look_right", &"look_up", &"look_down", &"skip_tutorial"
	]
	for action in required_actions:
		_check(InputMap.has_action(action), "Input action exists: %s" % action)
		_check(not InputMap.action_get_events(action).is_empty(), "Input action has a default binding: %s" % action)

	var packed_main := load("res://scenes/main.tscn") as PackedScene
	_check(packed_main != null, "Main scene loads")
	if packed_main == null:
		_finish()
		return
	var game := packed_main.instantiate() as OfflinePracticeGame
	_check(game != null, "Main scene instantiates as OfflinePracticeGame")
	if game == null:
		_finish()
		return
	root.add_child(game)
	for frame in 4:
		await physics_frame
		await process_frame

	_check(game.player is CharacterBody3D, "Player uses CharacterBody3D")
	var player_shape := game.player.get_node("CollisionShape3D") as CollisionShape3D
	_check(player_shape != null and player_shape.shape is CapsuleShape3D, "Player uses capsule collision")
	_check(game.player.camera != null and game.player.camera.current, "First-person camera is current")
	_check(game.player.marker.muzzle != null, "Marker has a muzzle")
	_check(game.hud != null, "HUD is present")
	_check(game.hud.tutorial_panel.visible, "Guided training starts with a visible non-blocking prompt")
	_check(game.hud.tutorial_text.text.contains("STEP 1 OF 7"), "Guided training begins with movement")
	var settings := root.get_node_or_null("SettingsManager")
	if settings != null:
		settings.call(&"_set_controller_active", true)
		_check(game.hud.tutorial_text.text.contains("L STICK") and game.hud.instruction_text.text.contains("RT"), "Training and HUD prompts switch to controller glyphs")
		settings.call(&"_set_controller_active", false)
		_check(game.hud.tutorial_text.text.contains("W A S D") and game.hud.instruction_text.text.contains("LMB"), "Keyboard input restores keyboard-and-mouse prompts")
	_check(AudioServer.get_bus_index(&"Effects") >= 0, "Dedicated Effects audio bus is available")
	_check(AudioServer.get_bus_index(&"Music") >= 0, "Dedicated Music audio bus is available")
	_check(game.player.marker.action_audio.bus == &"Effects", "Marker audio uses the Effects bus")
	var gameplay_music := game.get_node("GameplayMusic") as GameplayMusic
	_check(gameplay_music.bus == &"Music" and gameplay_music.playing, "Subtle gameplay music starts on its independent bus")
	_check(gameplay_music.stream.get_length() >= 330.0 and gameplay_music.is_looping(), "Gameplay soundtrack is long-form and loops continuously")
	_check(gameplay_music.volume_db <= -5.0, "Gameplay soundtrack remains restrained beneath effects")
	_check(game.projectile_pool.get_pool_size() == 40, "Projectile pool is fixed at 40")
	_check(game.splat_pool.get_pool_size() == 96, "Splat pool is fixed at 96")
	_check(game.find_children("*", "Light3D", true, false).size() == 1, "Arena uses only one light")
	var sun := game.get_node("SunLight") as DirectionalLight3D
	_check(sun != null and not sun.shadow_enabled, "Default light has shadows disabled")
	_check(game.find_children("*", "GPUParticles3D", true, false).is_empty(), "Default scene uses no GPU particles")
	_check(get_nodes_in_group(&"paint_targets").size() >= 6, "Arena contains at least six targets")

	# Input-driven movement integration at the real 60 Hz physics rate.
	var start_position := game.player.global_position
	Input.action_press(&"move_forward")
	for frame in 30:
		await physics_frame
	Input.action_release(&"move_forward")
	var walk_distance := Vector2(
		game.player.global_position.x - start_position.x,
		game.player.global_position.z - start_position.z
	).length()
	_check(walk_distance > 0.8, "W input moves the player forward")
	_check(absf(game.player.global_position.y - start_position.y) < 0.15, "Ground movement stays on the arena floor")
	game.player.reset_to_spawn()
	await physics_frame
	start_position = game.player.global_position
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for frame in 30:
		await physics_frame
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	var sprint_distance := Vector2(
		game.player.global_position.x - start_position.x,
		game.player.global_position.z - start_position.z
	).length()
	_check(sprint_distance > walk_distance * 1.1, "Shift sprint is faster than walking")
	game.player.reset_to_spawn()
	for frame in 2:
		await physics_frame
	var ground_height := game.player.global_position.y
	Input.action_press(&"jump")
	await physics_frame
	Input.action_release(&"jump")
	var peak_height := ground_height
	for frame in 24:
		await physics_frame
		peak_height = maxf(peak_height, game.player.global_position.y)
	_check(peak_height > ground_height + 0.3, "Space produces a grounded jump")
	game.player.reset_to_spawn()
	await physics_frame

	var original_yaw := game.player.rotation.y
	Input.action_press(&"look_right", 0.8)
	game.player.call(&"_apply_controller_look", 0.1, false)
	Input.action_release(&"look_right")
	_check(not is_equal_approx(game.player.rotation.y, original_yaw), "Right-stick action changes player yaw")
	original_yaw = game.player.rotation.y
	game.player.apply_look_delta(Vector2(30.0, 20.0))
	_check(not is_equal_approx(game.player.rotation.y, original_yaw), "Mouse delta changes player yaw")
	game.player.apply_look_delta(Vector2(0.0, 100000.0))
	_check(game.player.get_pitch_radians() >= deg_to_rad(game.player.minimum_pitch_degrees) - 0.001, "View pitch clamps at lower limit")
	game.player.apply_look_delta(Vector2(-30.0, -100000.0))
	_check(game.player.get_pitch_radians() <= deg_to_rad(game.player.maximum_pitch_degrees) + 0.001, "View pitch clamps at upper limit")
	# Restore the view directly toward the center target before integration firing.
	game.player.rotation.y = 0.0
	game.player.apply_look_delta(Vector2(0.0, 100000.0))
	game.player.apply_look_delta(Vector2(0.0, -100000.0))
	game.player.head.rotation.x = 0.0
	game.player.set("_pitch", 0.0)
	var assist_fixture := Node3D.new()
	assist_fixture.name = "VisibleAimAssistFixture"
	assist_fixture.add_to_group(&"paint_targets")
	game.add_child(assist_fixture)
	assist_fixture.global_position = game.player.camera.global_position - game.player.camera.global_basis.z * 3.0 - Vector3.UP * 1.15
	var assist := game.player.call(&"_find_controller_aim_assist") as Dictionary
	_check(not assist.is_empty() and assist.get("target") == assist_fixture, "Controller aim assistance finds a visible target near the reticle")
	if settings != null:
		var untouched_assist := game.player.call(&"_apply_controller_aim_assist", Vector2.ZERO, true, settings) as Vector2
		_check(untouched_assist.is_zero_approx(), "Aim assistance never turns an untouched stick")
	assist_fixture.queue_free()

	var marker := game.player.marker
	var starting_ammo := marker.ammo_in_hopper
	var shot_launched := marker.try_fire(0.0, true)
	_check(shot_launched, "Marker launches one paintball")
	_check(marker.ammo_in_hopper == starting_ammo - 1, "A valid shot consumes one paintball")
	_check(not marker.try_fire(0.0, true), "Fire-rate gate rejects an immediate second shot")
	for frame in 50:
		await physics_frame
	_check(game.tag_count == 1, "Center target records exactly one tag")
	_check(game.splat_pool.get_active_count() >= 1, "Impact activates a colorful splat")
	_check(game.projectile_pool.get_active_count() == 0, "Impact recycles the projectile")
	_check(game.hud.ammo_label.text.contains(str(marker.ammo_in_hopper)), "HUD ammo reflects marker state")

	var reserve_before_reload := marker.reserve_ammo
	var reload_began := marker.request_reload()
	_check(reload_began and marker.is_reloading, "Reload begins after using paintballs")
	_check(not marker.try_fire(0.0, true), "Marker cannot launch while refilling")
	for frame in 90:
		await physics_frame
	_check(not marker.is_reloading, "Reload completes")
	_check(marker.ammo_in_hopper == marker.hopper_capacity, "Reload fills hopper to capacity")
	_check(marker.reserve_ammo == reserve_before_reload - 1, "Reload transfers only the paintballs needed")
	marker.ammo_in_hopper = 0
	marker.reserve_ammo = 0
	_check(not marker.try_fire(0.0, true), "An empty total supply cannot launch")
	_check(game.hud.feedback_label.text.contains("restart"), "Empty total supply explains how to restart")

	# Direct ballistic check in open space: the visible projectile must fall as it travels.
	var projectile_scene := load("res://scenes/weapons/paintball_projectile.tscn") as PackedScene
	var drop_projectile := projectile_scene.instantiate() as PaintballProjectile
	game.add_child(drop_projectile)
	drop_projectile.launch(Vector3(0.0, 10.0, 0.0), Vector3.RIGHT, 10.0, Color.ORANGE, null)
	for frame in 15:
		await physics_frame
	_check(drop_projectile.global_position.x > 1.0, "Visible paintball travels forward")
	_check(drop_projectile.global_position.y < 9.95, "Visible paintball has mild projectile drop")
	drop_projectile.recycle()
	drop_projectile.queue_free()

	# Effect stress check: the pool recycles rather than creating unbounded nodes.
	for index in 110:
		game.splat_pool.place_splat(Vector3(float(index % 10), 8.0, float(index / 10)), Vector3.UP, Color.PURPLE)
	_check(game.splat_pool.get_active_count() == 96, "Splat activity never exceeds the configured cap")
	_check(game.splat_pool.get_child_count() == 96, "Splat node count remains fixed under stress")

	Input.action_press(&"scoreboard")
	game.hud._process(0.0)
	_check(game.hud.stats_overlay.visible, "Holding Tab displays the practice scorecard")
	Input.action_release(&"scoreboard")
	game.hud._process(0.0)
	_check(not game.hud.stats_overlay.visible, "Releasing Tab hides the practice scorecard")
	var pause_event := InputEventAction.new()
	pause_event.action = &"pause"
	pause_event.pressed = true
	game.hud._unhandled_input(pause_event)
	_check(paused and game.hud.pause_overlay.visible, "Escape action pauses and displays the pause panel")
	game.hud._unhandled_input(pause_event)
	_check(not paused and not game.hud.pause_overlay.visible, "Escape action resumes from the pause panel")

	game.restart_practice()
	await process_frame
	_check(game.tag_count == 0 and game.shots_fired == 0, "Restart clears practice totals")
	_check(game.splat_pool.get_active_count() == 0, "Restart clears active splats")
	_check(marker.ammo_in_hopper == marker.hopper_capacity, "Restart restores hopper")

	game.splat_pool.stop_audio_for_tests()
	game.player.marker.action_audio.stop()
	game.player.marker.action_audio.stream = null
	game.player.avatar.stop_audio_for_tests()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	_finish()


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
		push_error("  FAIL: %s" % description)


func _finish() -> void:
	if _failures.is_empty():
		print("[Phase 1] Smoke test passed")
		quit(0)
	else:
		print("[Phase 1] Smoke test failed (%d checks)" % _failures.size())
		for failure in _failures:
			print("  - ", failure)
		quit(1)
