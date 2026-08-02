class_name FriendlyAudio
extends RefCounted
## Purpose-built presentation audio with CC0 and tiny procedural fallbacks.
## Missing or partially imported assets can never block gameplay or UI feedback.

const SAMPLE_RATE := 22050
const AUDIO_ROOT := "res://assets/audio/elevenlabs/final/"
const CC0_FALLBACK_ROOT := "res://assets/audio/kenney/final/"

const PAINT_POP_PATHS := [
	AUDIO_ROOT + "marker_pop_01.ogg",
	AUDIO_ROOT + "marker_pop_02.ogg",
]
const PAINT_SPLAT_PATHS := [
	AUDIO_ROOT + "paint_splat_01.ogg",
	AUDIO_ROOT + "paint_splat_02.ogg",
	AUDIO_ROOT + "paint_splat_03.ogg",
]
const STEP_PATHS := [
	AUDIO_ROOT + "footstep_01.ogg",
	AUDIO_ROOT + "footstep_02.ogg",
	AUDIO_ROOT + "footstep_03.ogg",
	AUDIO_ROOT + "footstep_04.ogg",
]
const RUN_STEP_PATHS := [
	AUDIO_ROOT + "run_step_01.ogg",
	AUDIO_ROOT + "run_step_02.ogg",
	AUDIO_ROOT + "run_step_03.ogg",
	AUDIO_ROOT + "run_step_04.ogg",
]
const CROUCH_STEP_PATHS := [
	AUDIO_ROOT + "crouch_step_01.ogg",
	AUDIO_ROOT + "crouch_step_02.ogg",
]
const TAG_PATHS := [
	AUDIO_ROOT + "tag_confirm_01.ogg",
	AUDIO_ROOT + "tag_confirm_02.ogg",
]
const RELOAD_OPEN_PATH := AUDIO_ROOT + "reload_open.ogg"
const RELOAD_CLOSE_PATH := AUDIO_ROOT + "reload_close.ogg"
const EMPTY_PATH := AUDIO_ROOT + "empty_warning.ogg"
const JUMP_PATH := AUDIO_ROOT + "jump_takeoff.ogg"
const LANDING_PATH := AUDIO_ROOT + "landing.ogg"
const UI_HOVER_PATH := AUDIO_ROOT + "ui_hover.ogg"
const UI_CONFIRM_PATH := AUDIO_ROOT + "ui_confirm.ogg"
const UI_BACK_PATH := AUDIO_ROOT + "ui_back.ogg"
const TAGGED_IMPACT_PATH := AUDIO_ROOT + "tagged_impact.ogg"
const OUT_STUMBLE_PATH := AUDIO_ROOT + "out_stumble.ogg"
const FFA_NEAR_WIN_PATHS := {
	1: AUDIO_ROOT + "ffa_one_to_win.ogg",
	2: AUDIO_ROOT + "ffa_two_to_win.ogg",
	3: AUDIO_ROOT + "ffa_three_to_win.ogg",
}
const MATCH_COUNTDOWN_PATHS := {
	1: AUDIO_ROOT + "match_countdown_one.ogg",
	2: AUDIO_ROOT + "match_countdown_two.ogg",
	3: AUDIO_ROOT + "match_countdown_three.ogg",
}
const MATCH_LIVE_PATH := AUDIO_ROOT + "match_live.ogg"
const WINNER_REVEAL_PATH := AUDIO_ROOT + "winner_reveal.ogg"

static var _paint_pop_streams: Array[AudioStream] = []
static var _paint_splat_streams: Array[AudioStream] = []
static var _step_streams: Array[AudioStream] = []
static var _run_step_streams: Array[AudioStream] = []
static var _crouch_step_streams: Array[AudioStream] = []
static var _tag_streams: Array[AudioStream] = []
static var _single_streams: Dictionary = {}
static var _next_indices: Dictionary = {}
static var _fallback_streams: Dictionary = {}


static func paint_pop() -> AudioStream:
	if _paint_pop_streams.is_empty():
		_paint_pop_streams = _load_streams(PAINT_POP_PATHS)
	if not _paint_pop_streams.is_empty():
		return _next_stream(&"paint_pop", _paint_pop_streams)
	return _fallback(&"paint_pop", 0.075, 310.0, 170.0, 0.22, 0.18)


static func paint_splat() -> AudioStream:
	if _paint_splat_streams.is_empty():
		_paint_splat_streams = _load_streams(PAINT_SPLAT_PATHS)
	if not _paint_splat_streams.is_empty():
		return _next_stream(&"paint_splat", _paint_splat_streams)
	return _fallback(&"paint_splat", 0.09, 150.0, 95.0, 0.17, 0.42)


static func reload_open() -> AudioStream:
	return _single_or_fallback(&"reload_open", RELOAD_OPEN_PATH, 0.12, 490.0, 620.0, 0.11, 0.08)


static func reload_close() -> AudioStream:
	return _single_or_fallback(&"reload_close", RELOAD_CLOSE_PATH, 0.1, 650.0, 480.0, 0.1, 0.04)


static func reload_click() -> AudioStream:
	# Compatibility alias for older call sites and external test helpers.
	return reload_close()


static func tagged_chime() -> AudioStream:
	if _tag_streams.is_empty():
		_tag_streams = _load_streams(TAG_PATHS)
	if not _tag_streams.is_empty():
		return _next_stream(&"tag", _tag_streams)
	return _fallback(&"tag", 0.18, 650.0, 980.0, 0.18, 0.0)


static func empty_boop() -> AudioStream:
	return _single_or_fallback(&"empty", EMPTY_PATH, 0.1, 210.0, 150.0, 0.12, 0.0)


static func soft_step() -> AudioStream:
	# Compatibility alias for tests and older call sites.
	return walking_step()


static func walking_step() -> AudioStream:
	if _step_streams.is_empty():
		_step_streams = _load_streams(STEP_PATHS)
	if not _step_streams.is_empty():
		return _next_stream(&"step", _step_streams)
	return _fallback(&"step", 0.085, 108.0, 62.0, 0.12, 0.46)


static func sprinting_step() -> AudioStream:
	if _run_step_streams.is_empty():
		_run_step_streams = _load_streams(RUN_STEP_PATHS)
	if not _run_step_streams.is_empty():
		return _next_stream(&"run_step", _run_step_streams)
	return walking_step()


static func crouching_step() -> AudioStream:
	if _crouch_step_streams.is_empty():
		_crouch_step_streams = _load_streams(CROUCH_STEP_PATHS)
	if not _crouch_step_streams.is_empty():
		return _next_stream(&"crouch_step", _crouch_step_streams)
	return walking_step()


static func jump_takeoff() -> AudioStream:
	return _single_or_fallback(&"jump_takeoff", JUMP_PATH, 0.16, 125.0, 245.0, 0.14, 0.3)


static func landing() -> AudioStream:
	return _single_or_fallback(&"landing", LANDING_PATH, 0.18, 155.0, 72.0, 0.18, 0.42)


static func ui_hover() -> AudioStream:
	return _single_or_fallback(&"ui_hover", UI_HOVER_PATH, 0.035, 280.0, 190.0, 0.045, 0.45)


static func ui_confirm() -> AudioStream:
	return _single_or_fallback(&"ui_confirm", UI_CONFIRM_PATH, 0.055, 240.0, 150.0, 0.075, 0.38)


static func ui_back() -> AudioStream:
	return _single_or_fallback(&"ui_back", UI_BACK_PATH, 0.065, 205.0, 135.0, 0.07, 0.42)


static func tagged_impact() -> AudioStream:
	return _single_or_fallback(&"tagged_impact", TAGGED_IMPACT_PATH, 0.2, 145.0, 82.0, 0.2, 0.58)


static func out_stumble() -> AudioStream:
	return _single_or_fallback(&"out_stumble", OUT_STUMBLE_PATH, 0.32, 115.0, 58.0, 0.18, 0.66)


static func ffa_near_win(tags_remaining: int) -> AudioStream:
	var remaining := clampi(tags_remaining, 1, 3)
	return _single_or_fallback(
		StringName("ffa_%d_to_win" % remaining),
		str(FFA_NEAR_WIN_PATHS[remaining]),
		0.24,
		420.0,
		690.0,
		0.12,
		0.08
	)


static func match_countdown(seconds_remaining: int) -> AudioStream:
	var remaining := clampi(seconds_remaining, 1, 3)
	return _single_or_fallback(
		StringName("match_countdown_%d" % remaining),
		str(MATCH_COUNTDOWN_PATHS[remaining]),
		0.22,
		520.0,
		720.0,
		0.13,
		0.04
	)


static func match_live() -> AudioStream:
	return _single_or_fallback(&"match_live", MATCH_LIVE_PATH, 0.24, 580.0, 930.0, 0.14, 0.03)


static func winner_reveal() -> AudioStream:
	return _single_or_fallback(&"winner_reveal", WINNER_REVEAL_PATH, 0.46, 410.0, 760.0, 0.13, 0.06)


static func prewarm_final_assets() -> void:
	# The production effects set remains under 320 KiB. Loading it once avoids a first-shot or
	# first-impact import/cache hitch during live network packet processing.
	paint_pop()
	paint_splat()
	walking_step()
	sprinting_step()
	crouching_step()
	jump_takeoff()
	landing()
	reload_open()
	reload_close()
	empty_boop()
	tagged_chime()
	ui_hover()
	ui_confirm()
	ui_back()
	tagged_impact()
	out_stumble()
	for remaining in [3, 2, 1]:
		ffa_near_win(remaining)
		match_countdown(remaining)
	match_live()
	winner_reveal()
	_next_indices.clear()


static func final_asset_paths() -> Array[String]:
	var paths: Array[String] = []
	paths.append_array(PAINT_POP_PATHS)
	paths.append_array(PAINT_SPLAT_PATHS)
	paths.append_array(STEP_PATHS)
	paths.append_array(RUN_STEP_PATHS)
	paths.append_array(CROUCH_STEP_PATHS)
	paths.append_array(TAG_PATHS)
	paths.append_array([
		RELOAD_OPEN_PATH, RELOAD_CLOSE_PATH, EMPTY_PATH, JUMP_PATH, LANDING_PATH,
		UI_HOVER_PATH, UI_CONFIRM_PATH, UI_BACK_PATH, TAGGED_IMPACT_PATH, OUT_STUMBLE_PATH,
	])
	for remaining in [3, 2, 1]:
		paths.append(str(FFA_NEAR_WIN_PATHS[remaining]))
		paths.append(str(MATCH_COUNTDOWN_PATHS[remaining]))
	paths.append_array([MATCH_LIVE_PATH, WINNER_REVEAL_PATH])
	return paths


static func final_assets_available() -> bool:
	for path in final_asset_paths():
		if not ResourceLoader.exists(path, "AudioStream"):
			return false
	return true


static func release_cached_streams_for_tests() -> void:
	# Headless tests shut the AudioServer down immediately after freeing their
	# scenes. Local references are cleared; ResourceLoader owns imported resources.
	_paint_pop_streams.clear()
	_paint_splat_streams.clear()
	_step_streams.clear()
	_run_step_streams.clear()
	_crouch_step_streams.clear()
	_tag_streams.clear()
	_single_streams.clear()
	_next_indices.clear()
	_fallback_streams.clear()


static func _load_streams(paths: Array) -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	for path_variant in paths:
		var path := str(path_variant)
		var available_path := _available_asset_path(path)
		if available_path.is_empty():
			continue
		var stream := ResourceLoader.load(available_path, "AudioStream") as AudioStream
		if stream != null:
			streams.append(stream)
	return streams


static func _next_stream(key: StringName, streams: Array[AudioStream]) -> AudioStream:
	var index := int(_next_indices.get(key, 0)) % streams.size()
	_next_indices[key] = (index + 1) % streams.size()
	return streams[index]


static func _single_or_fallback(
		key: StringName,
		path: String,
		duration: float,
		start_frequency: float,
		end_frequency: float,
		volume: float,
		texture_amount: float
	) -> AudioStream:
	if _single_streams.has(key):
		return _single_streams[key] as AudioStream
	var available_path := _available_asset_path(path)
	if not available_path.is_empty():
		var stream := ResourceLoader.load(available_path, "AudioStream") as AudioStream
		if stream != null:
			_single_streams[key] = stream
			return stream
	return _fallback(key, duration, start_frequency, end_frequency, volume, texture_amount)


static func _available_asset_path(primary_path: String) -> String:
	if ResourceLoader.exists(primary_path, "AudioStream"):
		return primary_path
	var cc0_path := primary_path.replace(AUDIO_ROOT, CC0_FALLBACK_ROOT)
	if ResourceLoader.exists(cc0_path, "AudioStream"):
		return cc0_path
	return ""


static func _fallback(
		key: StringName,
		duration: float,
		start_frequency: float,
		end_frequency: float,
		volume: float,
		texture_amount: float
	) -> AudioStreamWAV:
	if not _fallback_streams.has(key):
		_fallback_streams[key] = _make_tone(
			duration,
			start_frequency,
			end_frequency,
			volume,
			texture_amount
		)
	return _fallback_streams[key] as AudioStreamWAV


static func _make_tone(
		duration: float,
		start_frequency: float,
		end_frequency: float,
		volume: float,
		texture_amount: float
	) -> AudioStreamWAV:
	var frame_count := maxi(1, int(duration * float(SAMPLE_RATE)))
	var bytes := PackedByteArray()
	bytes.resize(frame_count * 2)
	var phase := 0.0
	for frame in frame_count:
		var progress := float(frame) / float(frame_count)
		var frequency := lerpf(start_frequency, end_frequency, progress)
		phase += TAU * frequency / float(SAMPLE_RATE)
		var envelope := pow(1.0 - progress, 1.7)
		var texture := sin(phase * 2.37) * texture_amount
		var sample_value := (sin(phase) * (1.0 - texture_amount) + texture) * envelope * volume
		bytes.encode_s16(frame * 2, int(clampf(sample_value, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	return stream
