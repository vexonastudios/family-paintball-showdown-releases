class_name PaintballMatchHUDFormatter
extends RefCounted
## Pure text formatting for scoreboards and positive match results.


static func dictionary_score(scores: Dictionary, key: String) -> int:
	if scores.has(key):
		return maxi(0, int(scores[key]))
	if scores.has(key.to_lower()):
		return maxi(0, int(scores[key.to_lower()]))
	return 0


static func scoreboard(
		players: Dictionary,
		stats: Dictionary,
		game_mode: String,
		local_peer_id: int,
		connection_warning: bool,
		controller_active: bool = false
	) -> String:
	var mode := PaintballMatchConfig.normalize_mode(game_mode)
	var title := "FREE-FOR-ALL SCOREBOARD"
	if mode == PaintballMatchConfig.MODE_TEAM:
		title = "TEAM PAINTBALL SCOREBOARD"
	elif mode == PaintballMatchConfig.MODE_COLOR_CONTROL:
		title = "COLOR CONTROL SCOREBOARD"
	elif mode == PaintballMatchConfig.MODE_LAST_TEAM_STANDING:
		title = "LAST TEAM STANDING SCOREBOARD"
	var lines: Array[String] = [
		title,
		"",
		"PLAYER            TEAM     TAGS  TAGGED  SCORE  QUAL  READY",
		"-------------------------------------------------------------",
	]
	var peer_ids: Array = players.keys()
	peer_ids.sort()
	for raw_id in peer_ids:
		var player_id := int(raw_id)
		var profile_variant: Variant = players.get(raw_id, {})
		var profile: Dictionary = profile_variant if profile_variant is Dictionary else {}
		var stats_variant: Variant = stats.get(raw_id, {})
		var player_stats: Dictionary = stats_variant if stats_variant is Dictionary else {}
		var host_mark := "H " if player_id == 1 else "  "
		var display_name := str(profile.get("name", "Player"))
		if player_id == local_peer_id:
			display_name = "%s <YOU>" % display_name
		var team := str(profile.get(
			"team",
			profile.get("preferred_team", profile.get("team_preference", PaintballLobbyRoster.TEAM_AUTO))
		)).capitalize().left(6)
		var tags := int(player_stats.get("tags", 0))
		var link := "HOST" if player_id == 1 else "GOOD"
		if player_id == local_peer_id and connection_warning:
			link = "SLOW"
		var ready := "YES" if bool(profile.get("ready", true)) else "WAIT"
		lines.append("%s%-16s %-6s  %3d    %3d    %3d  %-4s  %s" % [
			host_mark,
			display_name.left(16),
			team,
			tags,
			int(player_stats.get("times_tagged", 0)),
			int(player_stats.get("score", tags)),
			link,
			ready,
		])
	lines.append("")
	lines.append("Hold %s to view   |   <YOU> = This PC   |   H = Host" % ("Y" if controller_active else "TAB"))
	return "\n".join(lines)


static func winner(winner_text: String) -> String:
	var clean := winner_text.strip_edges()
	var normalized := clean.to_lower().trim_suffix("!")
	if normalized.is_empty() or normalized in ["tie", "draw", "great round", "round complete"]:
		return "GREAT ROUND!"
	if normalized.contains("draw") or normalized.contains("tie") or normalized.contains("win"):
		return clean.to_upper()
	return "%s WINS!" % clean.to_upper()


static func final_scores(value: Variant) -> String:
	if value is Dictionary:
		var scores := value as Dictionary
		if scores.is_empty():
			return "Final scores are ready"
		var red_score: Variant = null
		var blue_score: Variant = null
		for key_variant in scores:
			var team_key := str(key_variant).to_lower().strip_edges()
			if team_key in ["red", "red team"]:
				red_score = scores[key_variant]
			elif team_key in ["blue", "blue team"]:
				blue_score = scores[key_variant]
		if red_score != null or blue_score != null:
			return "RED  %s   |   BLUE  %s" % [
				str(red_score if red_score != null else 0),
				str(blue_score if blue_score != null else 0),
			]
		var parts: Array[String] = []
		var keys: Array = scores.keys()
		keys.sort()
		for key in keys:
			parts.append("%s  %s" % [str(key).to_upper(), str(scores[key])])
		var score_lines: Array[String] = []
		for start in range(0, parts.size(), 3):
			score_lines.append("   |   ".join(parts.slice(start, mini(start + 3, parts.size()))))
		return "\n".join(score_lines)
	if value is Array:
		var parts: Array[String] = []
		for item in value:
			parts.append(str(item))
		return "   |   ".join(parts)
	var text := str(value).strip_edges()
	return text if not text.is_empty() else "Final scores are ready"


static func award_value(value: Variant) -> String:
	if value is Dictionary:
		var award := value as Dictionary
		var player_name := str(award.get("name", award.get("player", "Everyone")))
		var detail := str(award.get("detail", award.get("value", "")))
		return player_name if detail.is_empty() else "%s\n%s" % [player_name, detail]
	var text := str(value).strip_edges()
	return text if not text.is_empty() else "Everyone"
