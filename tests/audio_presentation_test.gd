extends SceneTree

const SplatPoolScript := preload("res://scripts/effects/splat_pool.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Audio] Starting final presentation-audio checks")
	var paths := FriendlyAudio.final_asset_paths()
	_check(paths.size() == 17, "Curated shipping set contains exactly 17 sounds")
	_check(FriendlyAudio.final_assets_available(), "Every curated CC0 audio resource is imported")
	FriendlyAudio.prewarm_final_assets()
	var total_source_bytes := 0
	for path in paths:
		_check(ResourceLoader.exists(path, "AudioStream"), "Audio resource exists: %s" % path.get_file())
		var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
		_check(stream != null and stream.get_length() > 0.0, "Audio resource decodes: %s" % path.get_file())
		total_source_bytes += FileAccess.get_file_as_bytes(path).size()
	_check(total_source_bytes < 100 * 1024, "Curated source audio remains below 100 KiB")

	var first_pop := FriendlyAudio.paint_pop()
	var second_pop := FriendlyAudio.paint_pop()
	var third_pop := FriendlyAudio.paint_pop()
	_check(first_pop.resource_path != second_pop.resource_path, "Marker pop alternates between two real variations")
	_check(first_pop.resource_path == third_pop.resource_path, "Marker variation cycle is bounded and deterministic")
	_check(first_pop.get_length() <= 0.2, "Marker transient stays short and responsive")
	var first_step := FriendlyAudio.soft_step()
	var second_step := FriendlyAudio.soft_step()
	_check(first_step.resource_path != second_step.resource_path, "Footsteps use multiple real variations")
	_check(first_step.get_length() <= 0.18, "Footstep transient remains lightweight")
	_check(FriendlyAudio.reload_open().resource_path != FriendlyAudio.reload_close().resource_path, "Reload start and completion have distinct cues")
	_check(FriendlyAudio.ui_hover().resource_path.ends_with("ui_hover.ogg"), "UI hover uses the curated interface cue")

	var pool := SplatPoolScript.new() as PaintSplatPool
	pool.pool_size = 12
	pool.audio_pool_size = 4
	root.add_child(pool)
	await process_frame
	_check(pool.get_audio_pool_size() == 4, "Spatial impact audio uses a fixed-size pool")
	var initial_child_count := pool.get_child_count()
	for index in 30:
		pool.place_splat(Vector3(float(index % 4), 0.2, float(index % 3)), Vector3.UP, Color("32c8ff"))
	_check(pool.get_child_count() == initial_child_count, "Impact stress creates no new audio or splat nodes")
	_check(pool.get_audio_pool_size() == 4, "Impact audio pool stays bounded under stress")
	pool.stop_audio_for_tests()
	pool.queue_free()
	await process_frame

	var ui_audio := root.get_node_or_null("UIAudioManager")
	_check(ui_audio != null, "Persistent UI audio service is available")
	if ui_audio != null:
		var control := Control.new()
		var back_button := Button.new()
		back_button.text = "RETURN TO MENU"
		control.add_child(back_button)
		root.add_child(control)
		ui_audio.call(&"register_control_tree", control)
		back_button.mouse_entered.emit()
		back_button.button_down.emit()
		var hover_player := ui_audio.get_node("HoverAudio") as AudioStreamPlayer
		var action_player := ui_audio.get_node("ActionAudio") as AudioStreamPlayer
		_check(hover_player.bus == &"Effects" and action_player.bus == &"Effects", "UI cues respect the saved Effects bus")
		_check(hover_player.stream.resource_path.ends_with("ui_hover.ogg"), "Registered buttons receive hover audio")
		_check(action_player.stream.resource_path.ends_with("ui_back.ogg"), "Back/leave buttons receive a distinct back cue")
		control.queue_free()
		ui_audio.call(&"stop_for_tests")
		await process_frame

	FriendlyAudio.release_cached_streams_for_tests()
	await create_timer(0.15).timeout
	if _failures == 0:
		print("[Audio] All final presentation-audio checks passed")
		quit(0)
	else:
		printerr("[Audio] %d check(s) failed" % _failures)
		quit(1)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: %s" % description)
	else:
		_failures += 1
		printerr("  FAIL: %s" % description)
