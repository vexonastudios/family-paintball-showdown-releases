extends SceneTree
## Two-process persistence test for SaveDataManager. The PowerShell runner invokes
## this script once with --mode=write and again with --mode=read while preserving
## the same isolated APPDATA directory and --profile value.

var _checks: Array[Dictionary] = []
var _failures: Array[String] = []
var _arguments: Dictionary = {}


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	_arguments = _parse_arguments()
	var mode := str(_arguments.get("mode", ""))
	var save_data := root.get_node_or_null("SaveDataManager")
	_check(save_data != null, "SaveDataManager autoload is available")
	if save_data == null:
		_finish(mode, {})
		return

	var details: Dictionary = {}
	match mode:
		"write":
			details = _write_fixture(save_data)
		"read":
			details = _read_fixture(save_data)
		_:
			_check(false, "Mode is either write or read")
	_finish(mode, details)


func _write_fixture(save_data: Node) -> Dictionary:
	save_data.call(&"set_player_name", "  River  ", false)
	save_data.call(&"set_last_server_ip", " 192.168.50.23 ", false)
	save_data.set("preferred_team", "Blue")
	save_data.set("character_color", "ff667a")
	save_data.set("shirt_style", 3)
	save_data.set("helmet_style", 2)
	save_data.set("host_server_name", "River's Paintball Game")
	save_data.set("host_max_players", 11)
	save_data.set("lifetime_tags", 5)
	save_data.set("lifetime_times_tagged", 4)
	save_data.set("lifetime_shots_fired", 8)
	save_data.set("lifetime_hits", 5)
	save_data.set("lan_sessions_played", 3)
	var save_error := int(save_data.call(&"save_profile"))
	_check(save_error == OK, "Profile fixture saves successfully")
	_check(str(save_data.get("player_name")) == "River", "Player name is sanitized before saving")
	_check(int(save_data.call(&"get_accuracy_percent")) == 63, "Lifetime accuracy is calculated from local counters")
	_check(not str(save_data.get("profile_id")).is_empty(), "A private profile identifier exists")
	return _profile_details(save_data)


func _read_fixture(save_data: Node) -> Dictionary:
	_check(str(save_data.get("player_name")) == "River", "Player name persists across processes")
	_check(str(save_data.get("last_server_ip")) == "192.168.50.23", "Last server IP persists across processes")
	_check(str(save_data.get("preferred_team")) == "Blue", "Team preference persists across processes")
	_check(str(save_data.get("character_color")) == "ff667a", "Character color persists across processes")
	_check(int(save_data.get("shirt_style")) == 3, "Shirt style persists across processes")
	_check(int(save_data.get("helmet_style")) == 2, "Helmet style persists across processes")
	_check(str(save_data.get("host_server_name")) == "River's Paintball Game", "Host server name persists across processes")
	_check(int(save_data.get("host_max_players")) == 11, "Host player limit persists across processes")
	_check(int(save_data.get("lifetime_tags")) == 5, "Lifetime tags persist across processes")
	_check(int(save_data.get("lifetime_times_tagged")) == 4, "Lifetime times-tagged persists across processes")
	_check(int(save_data.get("lifetime_shots_fired")) == 8, "Lifetime shots persist across processes")
	_check(int(save_data.get("lifetime_hits")) == 5, "Lifetime hits persist across processes")
	_check(int(save_data.get("lan_sessions_played")) == 3, "LAN session count persists across processes")
	_check(int(save_data.call(&"get_accuracy_percent")) == 63, "Persisted lifetime accuracy is correct")
	_check(not str(save_data.get("profile_id")).is_empty(), "Profile identifier persists")
	return _profile_details(save_data)


func _profile_details(save_data: Node) -> Dictionary:
	return {
		"profile_id": str(save_data.get("profile_id")),
		"player_name": str(save_data.get("player_name")),
		"last_server_ip": str(save_data.get("last_server_ip")),
		"save_path": str(save_data.call(&"get_save_path")),
		"lifetime_tags": int(save_data.get("lifetime_tags")),
		"lifetime_times_tagged": int(save_data.get("lifetime_times_tagged")),
		"lifetime_shots_fired": int(save_data.get("lifetime_shots_fired")),
		"lifetime_hits": int(save_data.get("lifetime_hits")),
		"lan_sessions_played": int(save_data.get("lan_sessions_played")),
		"accuracy_percent": int(save_data.call(&"get_accuracy_percent")),
	}


func _parse_arguments() -> Dictionary:
	var parsed: Dictionary = {}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--") or not argument.contains("="):
			continue
		var separator := argument.find("=")
		parsed[argument.substr(2, separator - 2)] = argument.substr(separator + 1)
	return parsed


func _check(condition: bool, description: String) -> void:
	_checks.append({"description": description, "passed": condition})
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
		push_error("  FAIL: %s" % description)


func _finish(mode: String, details: Dictionary) -> void:
	var result := {
		"test": "phase2_profile",
		"mode": mode,
		"passed": _failures.is_empty(),
		"checks": _checks,
		"failures": _failures,
		"details": details,
	}
	var result_path := str(_arguments.get("result-file", ""))
	if result_path.is_empty():
		result_path = "user://phase2_profile_%s_result.json" % mode
	var file := FileAccess.open(result_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Phase 2 profile result to %s" % result_path)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	if _failures.is_empty():
		print("[Phase 2 profile] %s passed" % mode)
		quit(0)
	else:
		print("[Phase 2 profile] %s failed (%d checks)" % [mode, _failures.size()])
		quit(1)
