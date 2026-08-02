extends SceneTree

const SplatPoolScript := preload("res://scripts/effects/splat_pool.gd")
const GAMEPLAY_MUSIC_PATH := "res://assets/audio/elevenlabs/final/gameplay_music_loop.ogg"

var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Audio] Starting final presentation-audio checks")
	var paths := FriendlyAudio.final_asset_paths()
	_check(paths.size() == 35, "Curated shipping set contains 35 movement, gameplay, and announcer sounds")
	_check(FriendlyAudio.final_assets_available(), "Every purpose-built production audio resource is imported")
	FriendlyAudio.prewarm_final_assets()
	var total_source_bytes := 0
	for path in paths:
		_check(ResourceLoader.exists(path, "AudioStream"), "Audio resource exists: %s" % path.get_file())
		var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
		_check(stream != null and stream.get_length() > 0.0, "Audio resource decodes: %s" % path.get_file())
		total_source_bytes += FileAccess.get_file_as_bytes(path).size()
	_check(total_source_bytes < 400 * 1024, "Production source audio remains below 400 KiB")
	var gameplay_music := ResourceLoader.load(GAMEPLAY_MUSIC_PATH, "AudioStream") as AudioStream
	_check(gameplay_music != null and gameplay_music.get_length() >= 330.0, "Approved gameplay music provides a long-form match bed")
	_check(FileAccess.get_file_as_bytes(GAMEPLAY_MUSIC_PATH).size() < 6 * 1024 * 1024, "Long music remains a compact streamed Ogg asset")

	var first_pop := FriendlyAudio.paint_pop()
	var second_pop := FriendlyAudio.paint_pop()
	var third_pop := FriendlyAudio.paint_pop()
	_check(first_pop.resource_path != second_pop.resource_path, "Marker pop alternates between two real variations")
	_check(first_pop.resource_path == third_pop.resource_path, "Marker variation cycle is bounded and deterministic")
	_check(first_pop.get_length() <= 0.2, "Marker transient stays short and responsive")
	var first_step := FriendlyAudio.soft_step()
	var second_step := FriendlyAudio.soft_step()
	_check(first_step.resource_path != second_step.resource_path, "Footsteps use multiple real variations")
	_check(first_step.get_length() <= 0.3, "Footstep stride remains short but fully readable")
	var movement_timbre_is_consistent := true
	for index in FriendlyAudio.STEP_PATHS.size():
		movement_timbre_is_consistent = movement_timbre_is_consistent and (
			FileAccess.get_file_as_bytes(FriendlyAudio.STEP_PATHS[index])
			== FileAccess.get_file_as_bytes(FriendlyAudio.RUN_STEP_PATHS[index])
		)
	_check(movement_timbre_is_consistent, "Walk and sprint share the approved neutral step character")
	_check(FriendlyAudio.sprinting_step().resource_path.contains("run_step_"), "Sprinting uses its own clean athletic footstep set")
	_check(FriendlyAudio.crouching_step().resource_path.contains("crouch_step_"), "Crouching uses its own quiet footstep set")
	_check(FriendlyAudio.jump_takeoff().get_length() <= 0.32, "Jump takeoff cue remains responsive")
	_check(FriendlyAudio.landing().get_length() <= 0.36, "Landing cue remains concise")
	_check(FriendlyAudio.jump_takeoff().resource_path != FriendlyAudio.landing().resource_path, "Jump and landing use distinct movement cues")
	_check(FriendlyAudio.reload_open().resource_path != FriendlyAudio.reload_close().resource_path, "Reload start and completion have distinct cues")
	_check(FriendlyAudio.ui_hover().resource_path.ends_with("ui_hover.ogg"), "UI hover uses the curated interface cue")
	_check(FriendlyAudio.tagged_impact().resource_path.ends_with("tagged_impact.ogg"), "Being tagged uses a dedicated close impact cue")
	_check(FriendlyAudio.out_stumble().resource_path.ends_with("out_stumble.ogg"), "Tagged-out presentation uses a separate soft stumble cue")
	for remaining in [3, 2, 1]:
		var announcer := FriendlyAudio.ffa_near_win(remaining)
		_check(
			announcer.resource_path.ends_with("ffa_%s_to_win.ogg" % ["one" if remaining == 1 else ("two" if remaining == 2 else "three")]),
			"FFA %d-tag milestone uses its dedicated selected-voice announcer clip" % remaining
		)
		_check(announcer.get_length() >= 1.0 and announcer.get_length() <= 4.0, "FFA %d-tag callout is concise and intelligible" % remaining)
		var countdown := FriendlyAudio.match_countdown(remaining)
		_check(
			countdown.resource_path.ends_with("match_countdown_%s.ogg" % ["one" if remaining == 1 else ("two" if remaining == 2 else "three")]),
			"Match countdown %d uses its dedicated selected-voice announcer clip" % remaining
		)
		_check(countdown.get_length() >= 0.35 and countdown.get_length() <= 2.0, "Countdown %d stays crisp enough for synchronized timing" % remaining)
	_check(FriendlyAudio.match_live().resource_path.ends_with("match_live.ogg"), "Round start has a dedicated Go announcer clip")
	_check(FriendlyAudio.winner_reveal().resource_path.ends_with("winner_reveal.ogg"), "Winner reveal has a dedicated announcer clip")
	_check(FriendlyAudio.winner_reveal().get_length() >= 1.0 and FriendlyAudio.winner_reveal().get_length() <= 4.0, "Winner announcement is clear without delaying the camera reveal")

	var pool := SplatPoolScript.new() as PaintSplatPool
	pool.pool_size = 12
	pool.audio_pool_size = 4
	root.add_child(pool)
	await process_frame
	_check(pool.get_audio_pool_size() == 4, "Spatial impact audio uses a fixed-size pool")
	var first_splat := pool.get_node_or_null("Splat_000") as PaintSplat
	_check(first_splat != null and first_splat.get_node_or_null("ImpactBloom") != null, "Each pooled splat owns a brief wet impact bloom")
	var impact_voices := pool.find_children("ImpactAudio_*", "AudioStreamPlayer3D", true, false)
	var impact_mix_is_restrained := impact_voices.size() == 4
	for voice_variant in impact_voices:
		var voice := voice_variant as AudioStreamPlayer3D
		impact_mix_is_restrained = impact_mix_is_restrained and voice.volume_db <= -5.0 and voice.max_distance <= 28.0
	_check(impact_mix_is_restrained, "World impacts stay below weapon feedback and use bounded falloff")
	var initial_child_count := pool.get_child_count()
	for index in 30:
		pool.place_splat(Vector3(float(index % 4), 0.2, float(index % 3)), Vector3.UP, Color("32c8ff"))
	_check(first_splat.impact_bloom.visible, "A fresh impact activates its pooled bloom without spawning nodes")
	first_splat.call(&"_process", 0.16)
	_check(not first_splat.impact_bloom.visible, "Impact bloom retires quickly while the paint mark remains")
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
		_check(hover_player.volume_db <= -8.0 and action_player.volume_db <= -5.0, "Tactile menu clicks remain intentionally restrained")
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
