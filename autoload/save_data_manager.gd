extends Node
## Private, per-computer player profile and lifetime counters. Nothing is sent
## outside the active LAN lobby, and lifetime values are never trusted for match
## scoring. Use -- --profile=kid1 to isolate same-PC test instances.

signal save_failed(message: String)

const SCHEMA_VERSION := 3

var profile_id: String = ""
var player_name: String = "Player"
var last_server_ip: String = "127.0.0.1"
var preferred_team: String = "Auto"
var character_color: String = "29b6f6"
var shirt_style: int = 0
var helmet_style: int = 0
var player_height_cm: int = PaintballFamilyProfile.DEFAULT_HEIGHT_CM
var host_server_name: String = "Family Paintball Game"
var host_max_players: int = 12
var host_match_settings: Dictionary = {}

var lifetime_tags: int = 0
var lifetime_times_tagged: int = 0
var lifetime_shots_fired: int = 0
var lifetime_hits: int = 0
var lan_sessions_played: int = 0

var _save_path: String
var _portrait_path: String
var _save_timer: Timer


func _ready() -> void:
	_save_path = _build_save_path()
	_portrait_path = "%s_portrait.png" % _save_path.get_basename()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.8
	_save_timer.timeout.connect(save_profile)
	add_child(_save_timer)
	load_profile()
	if profile_id.is_empty():
		profile_id = Crypto.new().generate_random_bytes(16).hex_encode()
		save_profile()


func _exit_tree() -> void:
	# Flush debounced tag/shot counters during a normal window close.
	if not _save_path.is_empty():
		save_profile()


func load_profile() -> void:
	var config := ConfigFile.new()
	if config.load(_save_path) != OK:
		return
	profile_id = str(config.get_value("profile", "profile_id", "")).left(64)
	player_name = sanitize_player_name(str(config.get_value("profile", "player_name", player_name)))
	last_server_ip = str(config.get_value("network", "last_server_ip", last_server_ip)).strip_edges().left(128)
	if last_server_ip.is_empty():
		last_server_ip = "127.0.0.1"
	preferred_team = str(config.get_value("appearance", "preferred_team", preferred_team)).left(16)
	if preferred_team not in ["Auto", "Red", "Blue"]:
		preferred_team = "Auto"
	character_color = _sanitize_color(str(config.get_value("appearance", "character_color", character_color)))
	shirt_style = clampi(int(config.get_value("appearance", "shirt_style", shirt_style)), 0, 5)
	helmet_style = clampi(int(config.get_value("appearance", "helmet_style", helmet_style)), 0, 5)
	player_height_cm = PaintballFamilyProfile.sanitize_height_cm(
		config.get_value("appearance", "player_height_cm", player_height_cm)
	)
	host_server_name = str(config.get_value("host", "server_name", host_server_name)).strip_edges().left(32)
	if host_server_name.is_empty():
		host_server_name = "Family Paintball Game"
	host_max_players = clampi(int(config.get_value("host", "max_players", host_max_players)), 2, 12)
	var saved_match_settings: Variant = config.get_value("host", "match_settings", {})
	host_match_settings = (saved_match_settings as Dictionary).duplicate(true) if saved_match_settings is Dictionary else {}
	lifetime_tags = maxi(0, int(config.get_value("stats", "lifetime_tags", lifetime_tags)))
	lifetime_times_tagged = maxi(0, int(config.get_value("stats", "lifetime_times_tagged", lifetime_times_tagged)))
	lifetime_shots_fired = maxi(0, int(config.get_value("stats", "lifetime_shots_fired", lifetime_shots_fired)))
	lifetime_hits = maxi(0, int(config.get_value("stats", "lifetime_hits", lifetime_hits)))
	lan_sessions_played = maxi(0, int(config.get_value("stats", "lan_sessions_played", lan_sessions_played)))


func save_profile() -> Error:
	var config := ConfigFile.new()
	config.set_value("meta", "schema_version", SCHEMA_VERSION)
	config.set_value("profile", "profile_id", profile_id)
	config.set_value("profile", "player_name", player_name)
	config.set_value("network", "last_server_ip", last_server_ip)
	config.set_value("appearance", "preferred_team", preferred_team)
	config.set_value("appearance", "character_color", character_color)
	config.set_value("appearance", "shirt_style", shirt_style)
	config.set_value("appearance", "helmet_style", helmet_style)
	config.set_value("appearance", "player_height_cm", player_height_cm)
	config.set_value("host", "server_name", host_server_name)
	config.set_value("host", "max_players", host_max_players)
	config.set_value("host", "match_settings", host_match_settings)
	config.set_value("stats", "lifetime_tags", lifetime_tags)
	config.set_value("stats", "lifetime_times_tagged", lifetime_times_tagged)
	config.set_value("stats", "lifetime_shots_fired", lifetime_shots_fired)
	config.set_value("stats", "lifetime_hits", lifetime_hits)
	config.set_value("stats", "lan_sessions_played", lan_sessions_played)
	var result := config.save(_save_path)
	if result != OK:
		save_failed.emit("Could not save the local player profile: %s" % error_string(result))
	return result


func set_player_name(value: String, save_now: bool = true) -> void:
	player_name = sanitize_player_name(value)
	_save_or_queue(save_now)


func set_player_height_cm(value: Variant, save_now: bool = true) -> void:
	player_height_cm = PaintballFamilyProfile.sanitize_height_cm(value)
	_save_or_queue(save_now)


func get_portrait_bytes() -> PackedByteArray:
	if _portrait_path.is_empty() or not FileAccess.file_exists(_portrait_path):
		return PackedByteArray()
	var file := FileAccess.open(_portrait_path, FileAccess.READ)
	if file == null or file.get_length() > PaintballFamilyProfile.MAX_PORTRAIT_BYTES:
		return PackedByteArray()
	return PaintballFamilyProfile.sanitize_portrait_bytes(file.get_buffer(file.get_length()))


func set_portrait_from_file(source_path: String) -> bool:
	return set_portrait_bytes(PaintballFamilyProfile.portrait_from_file(source_path))


func set_portrait_bytes(value: Variant) -> bool:
	var clean := PaintballFamilyProfile.sanitize_portrait_bytes(value)
	if clean.is_empty() or _portrait_path.is_empty():
		return false
	var file := FileAccess.open(_portrait_path, FileAccess.WRITE)
	if file == null:
		save_failed.emit("Could not save the local family portrait.")
		return false
	file.store_buffer(clean)
	return true


func clear_player_portrait() -> void:
	if _portrait_path.is_empty() or not FileAccess.file_exists(_portrait_path):
		return
	var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(_portrait_path))
	if error != OK:
		save_failed.emit("Could not remove the local family portrait: %s" % error_string(error))


func set_last_server_ip(value: String, save_now: bool = true) -> void:
	var cleaned := value.strip_edges().left(128)
	if not cleaned.is_empty():
		last_server_ip = cleaned
	_save_or_queue(save_now)


func set_host_preferences(server_name: String, maximum_players: int) -> void:
	host_server_name = server_name.strip_edges().left(32)
	if host_server_name.is_empty():
		host_server_name = "Family Paintball Game"
	host_max_players = clampi(maximum_players, 2, 12)
	save_profile()


func set_host_match_settings(settings: Dictionary) -> void:
	host_match_settings = settings.duplicate(true)
	save_profile()


func get_host_match_settings() -> Dictionary:
	return host_match_settings.duplicate(true)


func record_local_tag() -> void:
	lifetime_tags += 1
	lifetime_hits += 1
	_queue_save()


func record_local_times_tagged() -> void:
	lifetime_times_tagged += 1
	_queue_save()


func record_local_shot() -> void:
	lifetime_shots_fired += 1
	_queue_save()


func record_lan_session() -> void:
	lan_sessions_played += 1
	_queue_save()


func get_accuracy_percent() -> int:
	if lifetime_shots_fired <= 0:
		return 0
	return clampi(int(round(float(lifetime_hits) / float(lifetime_shots_fired) * 100.0)), 0, 100)


func sanitize_player_name(value: String) -> String:
	var cleaned := ""
	for character in value.strip_edges():
		if character.unicode_at(0) >= 32:
			cleaned += character
		if cleaned.length() >= 18:
			break
	if cleaned.is_empty():
		return "Player"
	return cleaned


func get_save_path() -> String:
	return _save_path


func _save_or_queue(save_now: bool) -> void:
	if save_now:
		save_profile()
	else:
		_queue_save()


func _queue_save() -> void:
	if is_instance_valid(_save_timer):
		_save_timer.start()


func _build_save_path() -> String:
	var suffix := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--profile="):
			var requested := argument.trim_prefix("--profile=")
			for character in requested:
				var code := character.unicode_at(0)
				if code >= 48 and code <= 57 or code >= 65 and code <= 90 or code >= 97 and code <= 122 or character in ["-", "_"]:
					suffix += character
				if suffix.length() >= 24:
					break
			break
	if suffix.is_empty():
		return "user://paintball_party_profile.cfg"
	return "user://paintball_party_profile_%s.cfg" % suffix


func _sanitize_color(value: String) -> String:
	var clean := value.strip_edges().trim_prefix("#").left(6)
	if clean.is_valid_hex_number() and clean.length() == 6:
		return clean.to_lower()
	return "29b6f6"
