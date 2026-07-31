class_name Phase3RulesAssertions
extends RefCounted
## Reusable structural checks for the pure Phase 3 rules scenarios.


static func assert_team_coherence(rules: RefCounted, description: String, check: Callable) -> void:
	var snapshot := rules.call(&"get_snapshot") as Dictionary
	var players := snapshot.get("players", {}) as Dictionary
	var red_count := 0
	var blue_count := 0
	var coherent := not players.is_empty()
	var ffa := str((snapshot.get("settings", {}) as Dictionary).get("mode_name", "team")) == "ffa"
	for player_variant in players.values():
		var player := player_variant as Dictionary
		var numeric_team := int(player.get("team", -1))
		var display_team := str(player.get("team_name", ""))
		var expected_name := "Red" if numeric_team == 1 else ("Blue" if numeric_team == 2 else "Solo")
		if display_team != expected_name:
			coherent = false
		if numeric_team == 1:
			red_count += 1
		elif numeric_team == 2:
			blue_count += 1
		elif numeric_team != 0:
			coherent = false
	if ffa:
		coherent = coherent and red_count == 0 and blue_count == 0
	else:
		coherent = coherent and absi(red_count - blue_count) <= 1
	check.call(coherent, description)


static func peer_on_team(rules: RefCounted, team: int, excluded_peer_id: int) -> int:
	var players := (rules.call(&"get_snapshot") as Dictionary).get("players", {}) as Dictionary
	for raw_peer_id in players.keys():
		var peer_id := int(raw_peer_id)
		if peer_id != excluded_peer_id and int((players[raw_peer_id] as Dictionary).get("team", 0)) == team:
			return peer_id
	return 0


static func peer_not_on_team(rules: RefCounted, team: int) -> int:
	var players := (rules.call(&"get_snapshot") as Dictionary).get("players", {}) as Dictionary
	for raw_peer_id in players.keys():
		if int((players[raw_peer_id] as Dictionary).get("team", 0)) in [1, 2] \
				and int((players[raw_peer_id] as Dictionary).get("team", 0)) != team:
			return int(raw_peer_id)
	return 0


static func assert_family_friendly_result(value: Dictionary, check: Callable) -> void:
	var combined: String = " ".join(_collect_strings(value)).to_lower()
	var clean := true
	for forbidden in ["killed", "dead", "eliminated", "corpse", "â"]:
		if combined.contains(forbidden):
			clean = false
	check.call(clean, "Player-facing rules copy is family-friendly and valid UTF-8 text")


static func _collect_strings(value: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if value is String or value is StringName:
		result.append(str(value))
	elif value is Dictionary:
		for key in (value as Dictionary).keys():
			result.append_array(_collect_strings(key))
			result.append_array(_collect_strings((value as Dictionary)[key]))
	elif value is Array:
		for entry in value as Array:
			result.append_array(_collect_strings(entry))
	return result
