class_name FriendlyAudio
extends RefCounted
## Produces tiny original placeholder sounds in memory. They are deliberately soft,
## bright, and synthetic rather than resembling realistic firearm audio.

const SAMPLE_RATE := 22050

static var _paint_pop_stream: AudioStreamWAV
static var _paint_splat_stream: AudioStreamWAV
static var _reload_click_stream: AudioStreamWAV
static var _tagged_chime_stream: AudioStreamWAV
static var _empty_boop_stream: AudioStreamWAV


static func paint_pop() -> AudioStreamWAV:
	if _paint_pop_stream == null:
		_paint_pop_stream = _make_tone(0.075, 310.0, 170.0, 0.22, 0.18)
	return _paint_pop_stream


static func paint_splat() -> AudioStreamWAV:
	if _paint_splat_stream == null:
		_paint_splat_stream = _make_tone(0.09, 150.0, 95.0, 0.17, 0.42)
	return _paint_splat_stream


static func reload_click() -> AudioStreamWAV:
	if _reload_click_stream == null:
		_reload_click_stream = _make_tone(0.12, 520.0, 710.0, 0.13, 0.05)
	return _reload_click_stream


static func tagged_chime() -> AudioStreamWAV:
	if _tagged_chime_stream == null:
		_tagged_chime_stream = _make_tone(0.18, 650.0, 980.0, 0.18, 0.0)
	return _tagged_chime_stream


static func empty_boop() -> AudioStreamWAV:
	if _empty_boop_stream == null:
		_empty_boop_stream = _make_tone(0.1, 210.0, 150.0, 0.12, 0.0)
	return _empty_boop_stream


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
