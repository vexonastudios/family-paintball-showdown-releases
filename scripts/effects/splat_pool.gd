class_name PaintSplatPool
extends Node3D
## Fixed pool with oldest-first recycling. Splats fade after 22 seconds and the
## number of effect nodes never grows during play.

const SPLAT_SCENE: PackedScene = preload("res://scenes/effects/paint_splat.tscn")

@export_range(16, 256, 1) var pool_size: int = 96
@export_range(2, 12, 1) var audio_pool_size: int = 6

var _splats: Array[PaintSplat] = []
var _impact_audio_players: Array[AudioStreamPlayer3D] = []
var _next_audio_index: int = 0


func _ready() -> void:
	for index in pool_size:
		var splat := SPLAT_SCENE.instantiate() as PaintSplat
		splat.name = "Splat_%03d" % index
		add_child(splat)
		_splats.append(splat)
	for index in audio_pool_size:
		var player := AudioStreamPlayer3D.new()
		player.name = "ImpactAudio_%02d" % index
		player.bus = &"Effects"
		player.volume_db = -6.0
		player.max_distance = 28.0
		player.unit_size = 3.2
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		# Nest voices beneath existing pooled splats so the long-standing direct
		# child contract remains exactly `pool_size`. Top-level spatial transforms
		# keep audio positions independent when a visual splat is later recycled.
		player.top_level = true
		_splats[index % _splats.size()].add_child(player)
		_impact_audio_players.append(player)


func place_splat(world_position: Vector3, normal: Vector3, paint_color: Color) -> void:
	var splat := _find_available_splat()
	if splat != null:
		splat.activate(world_position, normal, paint_color)
		_play_impact(world_position)


func clear_all() -> void:
	for splat in _splats:
		splat.deactivate()
	for player in _impact_audio_players:
		player.stop()
		player.stream = null


func get_active_count() -> int:
	var active_count := 0
	for splat in _splats:
		if splat.is_active:
			active_count += 1
	return active_count


func get_pool_size() -> int:
	return _splats.size()


func get_audio_pool_size() -> int:
	return _impact_audio_players.size()


func stop_audio_for_tests() -> void:
	for player in _impact_audio_players:
		player.stop()
		player.stream = null


func _play_impact(world_position: Vector3) -> void:
	if _impact_audio_players.is_empty():
		return
	var player := _impact_audio_players[_next_audio_index]
	_next_audio_index = (_next_audio_index + 1) % _impact_audio_players.size()
	player.global_position = world_position
	player.stream = FriendlyAudio.paint_splat()
	player.volume_db = randf_range(-6.8, -5.2)
	player.pitch_scale = randf_range(0.94, 1.06)
	player.play()


func _find_available_splat() -> PaintSplat:
	for splat in _splats:
		if not splat.is_active:
			return splat
	var oldest: PaintSplat = null
	for splat in _splats:
		if oldest == null or splat.activated_at_msec < oldest.activated_at_msec:
			oldest = splat
	if oldest != null:
		oldest.deactivate()
	return oldest
