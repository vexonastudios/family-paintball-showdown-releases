class_name PaintballMatchLoadBarrier
extends RefCounted
## Tracks the per-match epoch and the roster-wide scene-ready barrier.

var epoch: int = 0
var _loaded_peers: Dictionary = {}


func reset(next_epoch: int = 0) -> void:
	epoch = maxi(0, next_epoch)
	_loaded_peers.clear()


func record(peer_id: int, reported_epoch: int, roster: Dictionary) -> bool:
	if reported_epoch != epoch or not roster.has(peer_id):
		return false
	_loaded_peers[peer_id] = true
	return true


func remove(peer_id: int) -> void:
	_loaded_peers.erase(peer_id)


func all_loaded(roster: Dictionary) -> bool:
	if epoch <= 0 or roster.is_empty():
		return false
	for raw_peer_id in roster.keys():
		var profile := roster.get(raw_peer_id, {}) as Dictionary
		if PaintballLobbyRoster.is_bot_profile(profile):
			continue
		if not _loaded_peers.has(int(raw_peer_id)):
			return false
	return true


func timed_out_remote_peers(roster: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for raw_peer_id in roster.keys():
		var peer_id := int(raw_peer_id)
		var profile := roster.get(raw_peer_id, {}) as Dictionary
		if peer_id != 1 and not PaintballLobbyRoster.is_bot_profile(profile) and not _loaded_peers.has(peer_id):
			result.append(peer_id)
	return result
