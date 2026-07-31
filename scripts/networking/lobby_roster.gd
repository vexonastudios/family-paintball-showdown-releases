class_name PaintballLobbyRoster
extends RefCounted
## Pure helpers for canonical lobby profiles, names, and balanced teams.

const TEAM_RED := "Red"
const TEAM_BLUE := "Blue"
const TEAM_SOLO := "Solo"
const TEAM_AUTO := "Auto"
const TEAM_RED_COLOR := "ff667a"
const TEAM_BLUE_COLOR := "29b6f6"
const DEFAULT_APPEARANCE_COLOR := "7ed957"
const MAX_NAME_LENGTH := 18


static func make_profile(clean_name: String, preferences: Dictionary, protocol: int) -> Dictionary:
	var appearance := sanitize_color(str(preferences.get("color", DEFAULT_APPEARANCE_COLOR)))
	var portrait := PaintballFamilyProfile.sanitize_portrait_bytes(preferences.get("portrait_png", PackedByteArray()))
	return {
		"name": clean_name,
		"color": appearance,
		"appearance_color": appearance,
		"preferred_team": sanitize_preferred_team(str(preferences.get("preferred_team", TEAM_AUTO))),
		"team": TEAM_SOLO,
		"shirt_style": clampi(int(preferences.get("shirt_style", 0)), 0, 5),
		"helmet_style": clampi(int(preferences.get("helmet_style", 0)), 0, 5),
		"height_cm": PaintballFamilyProfile.sanitize_height_cm(
			preferences.get("height_cm", PaintballFamilyProfile.DEFAULT_HEIGHT_CM)
		),
		"portrait_png": portrait,
		"portrait_id": PaintballFamilyProfile.portrait_id(portrait),
		"ready": true,
		"protocol": protocol,
	}


static func request_team_change(players: Dictionary, peer_id: int, requested_team: String, mode: String) -> bool:
	if not players.has(peer_id) or PaintballMatchConfig.normalize_mode(mode) != PaintballMatchConfig.MODE_TEAM:
		return false
	var profile := players[peer_id] as Dictionary
	if requested_team.strip_edges().to_lower() == "auto":
		profile["preferred_team"] = TEAM_AUTO
		profile["team"] = TEAM_SOLO
		players[peer_id] = profile
		ensure_balanced_teams(players, mode)
		return true
	var clean_team := sanitize_team(requested_team)
	if clean_team not in [TEAM_RED, TEAM_BLUE]:
		return false
	var old_team := str(profile.get("team", TEAM_RED))
	if old_team == clean_team:
		return true
	profile["team"] = clean_team
	players[peer_id] = profile
	if absi(team_count(players, TEAM_RED) - team_count(players, TEAM_BLUE)) > 1:
		var swap_candidates: Array[int] = []
		for raw_id in players.keys():
			var candidate_id := int(raw_id)
			if candidate_id == peer_id:
				continue
			var candidate := players[candidate_id] as Dictionary
			if str(candidate.get("team", "")) == clean_team:
				swap_candidates.append(candidate_id)
		swap_candidates.sort()
		if not swap_candidates.is_empty():
			var swap_id: int = swap_candidates.back()
			var swap_profile := players[swap_id] as Dictionary
			swap_profile["team"] = old_team if old_team in [TEAM_RED, TEAM_BLUE] else opposite_team(clean_team)
			players[swap_id] = swap_profile
	apply_team_visuals(players, mode)
	return true


static func ensure_balanced_teams(players: Dictionary, mode: String) -> void:
	if PaintballMatchConfig.normalize_mode(mode) == PaintballMatchConfig.MODE_FFA:
		for raw_peer_id in players.keys():
			var solo_profile := players[raw_peer_id] as Dictionary
			solo_profile["team"] = TEAM_SOLO
			players[raw_peer_id] = solo_profile
		apply_team_visuals(players, mode)
		return
	var peer_ids: Array = players.keys()
	peer_ids.sort()
	var red_count := 0
	var blue_count := 0
	for raw_peer_id in peer_ids:
		var profile := players[raw_peer_id] as Dictionary
		var team := str(profile.get("team", ""))
		if team == TEAM_RED:
			red_count += 1
		elif team == TEAM_BLUE:
			blue_count += 1
		else:
			var preference := sanitize_preferred_team(str(profile.get("preferred_team", TEAM_AUTO)))
			if preference == TEAM_RED and red_count <= blue_count:
				team = TEAM_RED
			elif preference == TEAM_BLUE and blue_count <= red_count:
				team = TEAM_BLUE
			else:
				team = TEAM_RED if red_count <= blue_count else TEAM_BLUE
			profile["team"] = team
			players[raw_peer_id] = profile
			if team == TEAM_RED:
				red_count += 1
			else:
				blue_count += 1
	while absi(red_count - blue_count) > 1:
		var larger := TEAM_RED if red_count > blue_count else TEAM_BLUE
		var smaller := opposite_team(larger)
		for reverse_index in range(peer_ids.size() - 1, -1, -1):
			var move_id := int(peer_ids[reverse_index])
			var move_profile := players[move_id] as Dictionary
			if str(move_profile.get("team", "")) != larger:
				continue
			move_profile["team"] = smaller
			players[move_id] = move_profile
			if larger == TEAM_RED:
				red_count -= 1
				blue_count += 1
			else:
				blue_count -= 1
				red_count += 1
			break
	apply_team_visuals(players, mode)


static func apply_team_visuals(players: Dictionary, mode: String) -> void:
	var team_mode := PaintballMatchConfig.normalize_mode(mode) == PaintballMatchConfig.MODE_TEAM
	for raw_peer_id in players.keys():
		var profile := players[raw_peer_id] as Dictionary
		var team := str(profile.get("team", TEAM_SOLO))
		if team_mode and team == TEAM_RED:
			profile["color"] = TEAM_RED_COLOR
		elif team_mode and team == TEAM_BLUE:
			profile["color"] = TEAM_BLUE_COLOR
		else:
			profile["color"] = sanitize_color(str(profile.get("appearance_color", DEFAULT_APPEARANCE_COLOR)))
		players[raw_peer_id] = profile


static func team_count(players: Dictionary, team: String) -> int:
	var result := 0
	for profile_value in players.values():
		if str((profile_value as Dictionary).get("team", "")) == team:
			result += 1
	return result


static func opposite_team(team: String) -> String:
	return TEAM_BLUE if team == TEAM_RED else TEAM_RED


static func sanitize_team(value: String) -> String:
	match value.strip_edges().to_lower():
		"red":
			return TEAM_RED
		"blue":
			return TEAM_BLUE
		"solo":
			return TEAM_SOLO
	return ""


static func sanitize_preferred_team(value: String) -> String:
	var clean := sanitize_team(value)
	return clean if clean in [TEAM_RED, TEAM_BLUE] else TEAM_AUTO


static func sanitize_color(value: String) -> String:
	var clean := value.strip_edges().trim_prefix("#").left(6)
	if clean.length() == 6 and clean.is_valid_hex_number():
		return clean.to_lower()
	return DEFAULT_APPEARANCE_COLOR


static func clean_player_name(value: String) -> String:
	var cleaned := ""
	for character in value.strip_edges():
		if character.unicode_at(0) >= 32:
			cleaned += character
		if cleaned.length() >= MAX_NAME_LENGTH:
			break
	return "Player" if cleaned.is_empty() else cleaned


static func make_unique_name(players: Dictionary, requested: String) -> String:
	var used_names: Array[String] = []
	for profile in players.values():
		used_names.append(str((profile as Dictionary).get("name", "")).to_lower())
	if not used_names.has(requested.to_lower()):
		return requested
	var suffix := 2
	while suffix < 100:
		var suffix_text := " %d" % suffix
		var candidate := requested.left(MAX_NAME_LENGTH - suffix_text.length()) + suffix_text
		if not used_names.has(candidate.to_lower()):
			return candidate
		suffix += 1
	return "Player %d" % Time.get_ticks_msec()
