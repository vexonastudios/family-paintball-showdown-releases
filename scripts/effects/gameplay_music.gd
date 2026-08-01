class_name GameplayMusic
extends AudioStreamPlayer
## Local-only, low-volume gameplay bed. The source is edited as a circular loop;
## the stream flag keeps it continuous without timers or network synchronization.


func _ready() -> void:
	bus = &"Music"
	if stream is AudioStreamOggVorbis:
		var local_stream := stream.duplicate() as AudioStreamOggVorbis
		local_stream.loop = true
		stream = local_stream
	if stream != null and not playing:
		play()


func is_looping() -> bool:
	return stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop
