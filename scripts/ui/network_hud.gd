class_name NetworkHUD
extends CanvasLayer
## Local-only match HUD. Escape opens an overlay without pausing the listen
## server, and all family-facing language describes players as tagged or out.

signal leave_requested
signal menu_open_changed(open: bool)
signal rematch_requested
signal next_round_requested
signal return_to_lobby_requested

const MODE_TEAM := "team"
const MODE_FFA := "ffa"

var _menu_open: bool = false
var _results_open: bool = false
var _players: Dictionary = {}
var _stats: Dictionary = {}
var _events: Array[String] = []
var _game_mode: String = MODE_TEAM
var _team_scores: Dictionary = {"Red": 0, "Blue": 0}
var _personal_score: int = 0
var _connection_warning_active: bool = false

@onready var session_label: Label = $Root/TopBar/Margin/HBox/SessionLabel
@onready var round_label: Label = $Root/TopBar/Margin/HBox/RoundLabel
@onready var match_timer_label: Label = $Root/TopBar/Margin/HBox/MatchTimerLabel
@onready var player_count_label: Label = $Root/TopBar/Margin/HBox/PlayerCountLabel
@onready var local_score_label: Label = $Root/TopBar/Margin/HBox/LocalScoreLabel
@onready var crosshair: Control = $Root/Crosshair
@onready var ammo_label: Label = $Root/AmmoPanel/Margin/VBox/AmmoLabel
@onready var reload_label: Label = $Root/AmmoPanel/Margin/VBox/ReloadLabel
@onready var feedback_label: Label = $Root/FeedbackLabel
@onready var hit_marker: Control = $Root/Crosshair/HitMarker
@onready var event_feed: Label = $Root/EventPanel/Margin/EventFeed
@onready var connection_warning: Label = $Root/ConnectionWarning
@onready var spawn_protection_panel: PanelContainer = $Root/SpawnProtectionPanel
@onready var spawn_protection_label: Label = $Root/SpawnProtectionPanel/Margin/SpawnProtectionLabel
@onready var out_overlay: PanelContainer = $Root/OutOverlay
@onready var out_title_label: Label = $Root/OutOverlay/Margin/VBox/OutTitleLabel
@onready var respawn_label: Label = $Root/OutOverlay/Margin/VBox/RespawnLabel
@onready var scoreboard: PanelContainer = $Root/Scoreboard
@onready var scoreboard_text: Label = $Root/Scoreboard/Margin/ScoreboardText
@onready var local_menu: ColorRect = $Root/LocalMenu
@onready var resume_button: Button = $Root/LocalMenu/Center/MenuPanel/Margin/VBox/ResumeButton
@onready var leave_button: Button = $Root/LocalMenu/Center/MenuPanel/Margin/VBox/LeaveButton
@onready var results_overlay: ColorRect = $Root/ResultsOverlay
@onready var results_title_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/ResultsTitleLabel
@onready var winner_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/WinnerLabel
@onready var final_scores_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/FinalScoresLabel
@onready var most_accurate_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/MostAccurateCard/Margin/VBox/Value
@onready var most_tags_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/MostTagsCard/Margin/VBox/Value
@onready var best_teamwork_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/BestTeamworkCard/Margin/VBox/Value
@onready var result_host_actions: HBoxContainer = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions
@onready var result_waiting_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/WaitingLabel
@onready var rematch_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/RematchButton
@onready var next_round_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/NextRoundButton
@onready var return_lobby_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/ReturnLobbyButton
@onready var feedback_timer: Timer = $FeedbackTimer


func _ready() -> void:
	feedback_label.visible = false
	hit_marker.visible = false
	reload_label.visible = false
	connection_warning.visible = false
	spawn_protection_panel.visible = false
	out_overlay.visible = false
	scoreboard.visible = false
	local_menu.visible = false
	results_overlay.visible = false
	feedback_timer.timeout.connect(_clear_feedback)
	resume_button.pressed.connect(_close_local_menu)
	leave_button.pressed.connect(leave_requested.emit)
	rematch_button.pressed.connect(_on_rematch_pressed)
	next_round_button.pressed.connect(_on_next_round_pressed)
	return_lobby_button.pressed.connect(_on_return_lobby_pressed)
	set_round(1, 1)
	set_match_timer(8.0 * 60.0)
	_update_score_label()


func _process(_delta: float) -> void:
	scoreboard.visible = (
		not _menu_open
		and not _results_open
		and Input.is_action_pressed(&"scoreboard")
	)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause") or event.is_echo():
		return
	# Results are server-controlled. Escape never dismisses them or pauses the
	# SceneTree, which keeps the listen server and network polling responsive.
	if _results_open:
		get_viewport().set_input_as_handled()
		return
	if _menu_open:
		_close_local_menu()
	else:
		_open_local_menu()
	get_viewport().set_input_as_handled()


func update_roster(players: Dictionary, stats: Dictionary, server: Dictionary) -> void:
	_players = players.duplicate(true)
	_stats = stats.duplicate(true)
	session_label.text = str(server.get("server_name", "LAN Paintball"))
	player_count_label.text = "PLAYERS %d/%d" % [players.size(), int(server.get("max_players", 12))]
	_game_mode = _normalize_mode(_read_server_mode(server))
	var local_id := multiplayer.get_unique_id()
	var local_stats_variant: Variant = stats.get(local_id, {})
	var local_stats: Dictionary = local_stats_variant if local_stats_variant is Dictionary else {}
	_personal_score = int(local_stats.get("score", local_stats.get("tags", _personal_score)))
	var team_scores_variant: Variant = server.get("team_scores", {})
	if team_scores_variant is Dictionary and not (team_scores_variant as Dictionary).is_empty():
		_team_scores = (team_scores_variant as Dictionary).duplicate(true)
	var current_round := int(server.get("current_round", server.get("round", 1)))
	var total_rounds := int(server.get("total_rounds", server.get("round_count", current_round)))
	var settings_variant: Variant = server.get("match_settings", {})
	if settings_variant is Dictionary:
		total_rounds = int((settings_variant as Dictionary).get("round_count", total_rounds))
	set_round(current_round, total_rounds)
	if server.has("time_remaining"):
		set_match_timer(float(server.get("time_remaining", 0.0)))
	elif server.has("time_remaining_seconds"):
		set_match_timer(float(server.get("time_remaining_seconds", 0.0)))
	_update_score_label()
	_rebuild_scoreboard()


func set_ammo(current: int, reserve: int, reloading: bool = false) -> void:
	ammo_label.text = "%02d  /  %02d" % [current, reserve]
	reload_label.visible = reloading
	reload_label.text = "REFILLING HOPPER..." if reloading else ""


func set_match_timer(seconds_remaining: float) -> void:
	var safe_seconds := maxi(0, int(ceil(seconds_remaining)))
	var minutes := safe_seconds / 60
	var seconds := safe_seconds % 60
	match_timer_label.text = "%d:%02d" % [minutes, seconds]
	match_timer_label.add_theme_color_override(
		&"font_color",
		Color("ffb15a") if safe_seconds <= 30 else Color("f3f8ff")
	)


func set_match_scores(mode: String, team_scores: Dictionary, personal_score: int = 0) -> void:
	_game_mode = _normalize_mode(mode)
	_team_scores = team_scores.duplicate(true)
	_personal_score = maxi(0, personal_score)
	_update_score_label()


func set_team_scores(red_score: int, blue_score: int) -> void:
	set_match_scores(MODE_TEAM, {"Red": maxi(0, red_score), "Blue": maxi(0, blue_score)}, _personal_score)


func set_personal_score(score: int) -> void:
	_game_mode = MODE_FFA
	_personal_score = maxi(0, score)
	_update_score_label()


func set_round(current_round: int, total_rounds: int) -> void:
	var safe_total := maxi(1, total_rounds)
	var safe_current := clampi(current_round, 1, safe_total)
	round_label.text = "ROUND %d/%d" % [safe_current, safe_total]


func show_out_state(respawn_seconds: float, waits_for_round: bool = false) -> void:
	out_overlay.visible = true
	out_title_label.text = "OUT"
	crosshair.visible = false
	if waits_for_round:
		respawn_label.text = "Waiting for the next round"
	elif respawn_seconds > 0.0:
		respawn_label.text = "Respawning in %d" % maxi(1, int(ceil(respawn_seconds)))
	else:
		respawn_label.text = "Respawning..."


func clear_out_state() -> void:
	out_overlay.visible = false
	crosshair.visible = not _results_open


func set_spawn_protection(active: bool, seconds_remaining: float = -1.0) -> void:
	spawn_protection_panel.visible = active
	if not active:
		return
	if seconds_remaining >= 0.0:
		spawn_protection_label.text = "SPAWN PROTECTION  %.1fs" % seconds_remaining
	else:
		spawn_protection_label.text = "SPAWN PROTECTION"


func show_match_results(results: Dictionary, host_controls: bool) -> void:
	_results_open = true
	_menu_open = false
	local_menu.visible = false
	scoreboard.visible = false
	crosshair.visible = false
	results_overlay.visible = true
	results_title_label.text = str(results.get("title", "ROUND OVER")).to_upper()
	var is_match_over := results_title_label.text.contains("MATCH OVER")
	var winner := str(results.get("winner", "Great round!"))
	winner_label.text = _format_winner(winner)
	final_scores_label.text = _format_final_scores(results.get("final_scores", {}))
	var awards_variant: Variant = results.get("awards", {})
	var awards: Dictionary = awards_variant if awards_variant is Dictionary else {}
	most_accurate_label.text = _award_value(awards.get("most_accurate", results.get("most_accurate", "Great aiming all around")))
	most_tags_label.text = _award_value(awards.get("most_tags", results.get("most_tags", "Everyone contributed")))
	best_teamwork_label.text = _award_value(awards.get("best_teamwork", results.get("best_teamwork", "Great teamwork")))
	result_host_actions.visible = host_controls
	rematch_button.visible = is_match_over
	next_round_button.visible = not is_match_over
	result_waiting_label.visible = not host_controls
	result_waiting_label.text = "Waiting for the host to choose what comes next..."
	_set_results_buttons_enabled(host_controls)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if host_controls:
		(rematch_button if is_match_over else next_round_button).grab_focus()
	menu_open_changed.emit(true)


func hide_match_results() -> void:
	if not _results_open:
		return
	_results_open = false
	results_overlay.visible = false
	crosshair.visible = not out_overlay.visible
	_set_results_buttons_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_open_changed.emit(false)


func show_shot_blocked(message: String) -> void:
	feedback_label.text = message
	feedback_label.modulate = Color("ffd166")
	feedback_label.visible = true
	hit_marker.visible = false
	feedback_timer.start()


func show_tag_feedback(paint_color: Color) -> void:
	feedback_label.text = "TAGGED!"
	feedback_label.modulate = paint_color.lightened(0.35)
	feedback_label.visible = true
	hit_marker.modulate = paint_color.lightened(0.35)
	hit_marker.visible = true
	feedback_timer.start()


func show_tagged_feedback(paint_color: Color) -> void:
	feedback_label.text = "YOU WERE TAGGED"
	feedback_label.modulate = paint_color.lightened(0.4)
	feedback_label.visible = true
	hit_marker.visible = false
	feedback_timer.start()


func add_event(message: String) -> void:
	_events.push_front(message)
	if _events.size() > 5:
		_events.resize(5)
	event_feed.text = "\n".join(_events)


func set_connection_warning(active: bool) -> void:
	_connection_warning_active = active
	connection_warning.visible = active
	connection_warning.text = "Connection is catching up..." if active else ""
	_rebuild_scoreboard()


func _update_score_label() -> void:
	if _game_mode == MODE_FFA:
		local_score_label.text = "YOUR SCORE %02d" % _personal_score
		local_score_label.add_theme_color_override(&"font_color", Color("f5d85b"))
		return
	var red_score := _dictionary_score(_team_scores, "Red")
	var blue_score := _dictionary_score(_team_scores, "Blue")
	local_score_label.text = "RED %02d - %02d BLUE" % [red_score, blue_score]
	local_score_label.add_theme_color_override(&"font_color", Color("dceeff"))


func _dictionary_score(scores: Dictionary, key: String) -> int:
	if scores.has(key):
		return maxi(0, int(scores[key]))
	if scores.has(key.to_lower()):
		return maxi(0, int(scores[key.to_lower()]))
	return 0


func _rebuild_scoreboard() -> void:
	var title := "TEAM PAINTBALL SCOREBOARD" if _game_mode == MODE_TEAM else "FREE-FOR-ALL SCOREBOARD"
	var lines: Array[String] = [
		title,
		"",
		"PLAYER            TEAM     TAGS  TAGGED  SCORE  QUAL  READY",
		"-------------------------------------------------------------",
	]
	var peer_ids: Array = _players.keys()
	peer_ids.sort()
	for raw_id in peer_ids:
		var player_id := int(raw_id)
		var profile_variant: Variant = _players.get(raw_id, {})
		var profile: Dictionary = profile_variant if profile_variant is Dictionary else {}
		var stats_variant: Variant = _stats.get(raw_id, {})
		var player_stats: Dictionary = stats_variant if stats_variant is Dictionary else {}
		var host_mark := "H " if player_id == 1 else "  "
		var team := str(profile.get(
			"team",
			profile.get("preferred_team", profile.get("team_preference", "Auto"))
		)).capitalize().left(6)
		var tags := int(player_stats.get("tags", 0))
		var link := "HOST" if player_id == 1 else "GOOD"
		if player_id == multiplayer.get_unique_id() and _connection_warning_active:
			link = "SLOW"
		var ready := "YES" if bool(profile.get("ready", true)) else "WAIT"
		lines.append("%s%-16s %-6s  %3d    %3d    %3d  %-4s  %s" % [
			host_mark,
			str(profile.get("name", "Player")).left(16),
			team,
			tags,
			int(player_stats.get("times_tagged", 0)),
			int(player_stats.get("score", tags)),
			link,
			ready,
		])
	lines.append("")
	lines.append("Hold TAB to view   |   H = Host")
	scoreboard_text.text = "\n".join(lines)


func _read_server_mode(server: Dictionary) -> String:
	var raw_mode := str(server.get("game_mode", server.get("mode", MODE_TEAM)))
	var settings_variant: Variant = server.get("match_settings", {})
	if settings_variant is Dictionary:
		var settings := settings_variant as Dictionary
		raw_mode = str(settings.get("mode", settings.get("game_mode", raw_mode)))
	return raw_mode


func _normalize_mode(mode: String) -> String:
	var normalized := mode.to_lower().replace("_", "-")
	return MODE_FFA if normalized == "ffa" or normalized.contains("free") else MODE_TEAM


func _format_winner(winner: String) -> String:
	var clean := winner.strip_edges()
	var normalized := clean.to_lower().trim_suffix("!")
	if normalized.is_empty() or normalized in ["tie", "draw", "great round", "round complete"]:
		return "GREAT ROUND!"
	if normalized.contains("draw") or normalized.contains("tie"):
		return clean.to_upper()
	if normalized.contains("win"):
		return clean.to_upper()
	return "%s WINS!" % clean.to_upper()


func _format_final_scores(value: Variant) -> String:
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


func _award_value(value: Variant) -> String:
	if value is Dictionary:
		var award := value as Dictionary
		var player_name := str(award.get("name", award.get("player", "Everyone")))
		var detail := str(award.get("detail", award.get("value", "")))
		return player_name if detail.is_empty() else "%s\n%s" % [player_name, detail]
	var text := str(value).strip_edges()
	return text if not text.is_empty() else "Everyone"


func _set_results_buttons_enabled(enabled: bool) -> void:
	rematch_button.disabled = not enabled
	next_round_button.disabled = not enabled
	return_lobby_button.disabled = not enabled


func _on_rematch_pressed() -> void:
	_set_results_buttons_enabled(false)
	rematch_requested.emit()


func _on_next_round_pressed() -> void:
	_set_results_buttons_enabled(false)
	next_round_requested.emit()


func _on_return_lobby_pressed() -> void:
	_set_results_buttons_enabled(false)
	return_to_lobby_requested.emit()


func _open_local_menu() -> void:
	if _results_open:
		return
	_menu_open = true
	local_menu.visible = true
	scoreboard.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()
	menu_open_changed.emit(true)


func _close_local_menu() -> void:
	_menu_open = false
	local_menu.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_open_changed.emit(false)


func _clear_feedback() -> void:
	feedback_label.visible = false
	hit_marker.visible = false
