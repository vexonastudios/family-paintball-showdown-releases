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
const MODE_COLOR_CONTROL := "color_control"
const MODE_LAST_TEAM_STANDING := "last_team_standing"
const NOTICE_INFO := 0
const NOTICE_SUCCESS := 1
const NOTICE_WARNING := 2
const NOTICE_CRITICAL := 3

var _menu_open: bool = false
var _results_open: bool = false
var _players: Dictionary = {}
var _stats: Dictionary = {}
var _events: Array[String] = []
var _game_mode: String = MODE_TEAM
var _team_scores: Dictionary = {"Red": 0, "Blue": 0}
var _personal_score: int = 0
var _connection_warning_active: bool = false
var _spectator_name: String = ""
var _spectator_team_only: bool = true
var _map_walkthrough: bool = false
var _notification_priority: int = -1
var _notification_queue: Array[Dictionary] = []
var _notification_tween: Tween = null
var _last_near_miss_msec: int = -1000
var _results_tween: Tween = null
var _tagged_notice_duration_seconds: float = 2.2
var _active_powerups: Dictionary = {}
var _winner_showcase_open: bool = false

@onready var session_label: Label = $Root/TopBar/Margin/HBox/SessionLabel
@onready var round_label: Label = $Root/TopBar/Margin/HBox/RoundLabel
@onready var match_timer_label: Label = $Root/TopBar/Margin/HBox/MatchTimerLabel
@onready var player_count_label: Label = $Root/TopBar/Margin/HBox/PlayerCountLabel
@onready var local_score_label: Label = $Root/TopBar/Margin/HBox/LocalScoreLabel
@onready var objective_panel: PanelContainer = $Root/ObjectivePanel
@onready var objective_title_label: Label = $Root/ObjectivePanel/Margin/VBox/ObjectiveTitleLabel
@onready var objective_status_label: Label = $Root/ObjectivePanel/Margin/VBox/ObjectiveStatusLabel
@onready var crosshair: Control = $Root/Crosshair
@onready var ammo_panel: PanelContainer = $Root/AmmoPanel
@onready var ammo_label: Label = $Root/AmmoPanel/Margin/VBox/AmmoLabel
@onready var reload_label: Label = $Root/AmmoPanel/Margin/VBox/ReloadLabel
@onready var boost_panel: PanelContainer = $Root/BoostPanel
@onready var boost_label: Label = $Root/BoostPanel/Margin/VBox/BoostLabel
@onready var crouch_status_label: Label = $Root/CrouchStatusLabel
@onready var notification_toast: PanelContainer = %NotificationToast
@onready var notification_accent: ColorRect = %Accent
@onready var feedback_label: Label = %FeedbackLabel
@onready var notification_detail: Label = %NotificationDetail
@onready var incoming_direction: Control = %IncomingDirection
@onready var incoming_arrow: Polygon2D = $Root/IncomingDirection/Arrow
@onready var edge_flash_top: ColorRect = %EdgeFlashTop
@onready var edge_flash_bottom: ColorRect = $Root/EdgeFlashBottom
@onready var edge_flash_left: ColorRect = $Root/EdgeFlashLeft
@onready var edge_flash_right: ColorRect = $Root/EdgeFlashRight
@onready var hit_marker: Control = $Root/Crosshair/HitMarker
@onready var crosshair_top: ColorRect = $Root/Crosshair/Top
@onready var crosshair_bottom: ColorRect = $Root/Crosshair/Bottom
@onready var crosshair_left: ColorRect = $Root/Crosshair/Left
@onready var crosshair_right: ColorRect = $Root/Crosshair/Right
@onready var event_feed: Label = $Root/EventPanel/Margin/EventFeed
@onready var connection_warning: Label = $Root/ConnectionWarning
@onready var spawn_protection_panel: PanelContainer = $Root/SpawnProtectionPanel
@onready var spawn_protection_label: Label = $Root/SpawnProtectionPanel/Margin/SpawnProtectionLabel
@onready var out_overlay: PanelContainer = $Root/OutOverlay
@onready var out_title_label: Label = $Root/OutOverlay/Margin/VBox/OutTitleLabel
@onready var respawn_label: Label = $Root/OutOverlay/Margin/VBox/RespawnLabel
@onready var spectator_label: Label = $Root/OutOverlay/Margin/VBox/SpectatorLabel
@onready var spectator_hint_label: Label = $Root/OutOverlay/Margin/VBox/SpectatorHintLabel
@onready var scoreboard: PanelContainer = $Root/Scoreboard
@onready var scoreboard_text: Label = $Root/Scoreboard/Margin/ScoreboardText
@onready var match_callout: PanelContainer = %MatchCallout
@onready var match_callout_title: Label = %MatchCalloutTitle
@onready var match_callout_primary: Label = %MatchCalloutPrimary
@onready var match_callout_detail: Label = %MatchCalloutDetail
@onready var local_menu: ColorRect = $Root/LocalMenu
@onready var resume_button: Button = $Root/LocalMenu/Center/MenuPanel/Margin/VBox/ResumeButton
@onready var settings_button: Button = $Root/LocalMenu/Center/MenuPanel/Margin/VBox/SettingsButton
@onready var leave_button: Button = $Root/LocalMenu/Center/MenuPanel/Margin/VBox/LeaveButton
@onready var settings_panel: PaintballSettingsPanel = %SettingsPanel
@onready var results_overlay: ColorRect = $Root/ResultsOverlay
@onready var results_panel: PanelContainer = %ResultsPanel
@onready var results_title_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/ResultsTitleLabel
@onready var winner_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/WinnerLabel
@onready var final_scores_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/FinalScoresLabel
@onready var personal_summary_panel: PanelContainer = %PersonalSummaryPanel
@onready var personal_summary_label: Label = %PersonalSummaryLabel
@onready var most_accurate_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/MostAccurateCard/Margin/VBox/Value
@onready var most_tags_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/MostTagsCard/Margin/VBox/Value
@onready var best_teamwork_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/Awards/BestTeamworkCard/Margin/VBox/Value
@onready var result_host_actions: HBoxContainer = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions
@onready var result_waiting_label: Label = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/WaitingLabel
@onready var rematch_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/RematchButton
@onready var next_round_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/NextRoundButton
@onready var return_lobby_button: Button = $Root/ResultsOverlay/Center/ResultsPanel/Margin/VBox/HostActions/ReturnLobbyButton
@onready var feedback_timer: Timer = $FeedbackTimer
@onready var tag_confirm_audio: AudioStreamPlayer = $TagConfirmAudio
@onready var announcer_audio: AudioStreamPlayer = $AnnouncerAudio
@onready var tagged_impact_audio: AudioStreamPlayer = $TaggedImpactAudio
@onready var out_stumble_audio: AudioStreamPlayer = $OutStumbleAudio
@onready var out_stumble_timer: Timer = $OutStumbleTimer
@onready var near_miss_timer: Timer = $NearMissTimer
@onready var match_callout_timer: Timer = $MatchCalloutTimer


func _ready() -> void:
	feedback_label.visible = false
	notification_detail.visible = false
	notification_toast.visible = false
	notification_accent.visible = false
	incoming_direction.visible = false
	_set_edge_flash_visible(false)
	hit_marker.visible = false
	reload_label.visible = false
	boost_panel.visible = false
	crouch_status_label.visible = false
	connection_warning.visible = false
	spawn_protection_panel.visible = false
	out_overlay.visible = false
	scoreboard.visible = false
	match_callout.visible = false
	local_menu.visible = false
	results_overlay.visible = false
	objective_panel.visible = false
	feedback_timer.timeout.connect(_clear_feedback)
	tagged_impact_audio.stream = FriendlyAudio.tagged_impact()
	out_stumble_audio.stream = FriendlyAudio.out_stumble()
	out_stumble_timer.timeout.connect(_play_out_stumble)
	near_miss_timer.timeout.connect(_clear_near_miss)
	match_callout_timer.timeout.connect(_hide_timed_match_callout)
	resume_button.pressed.connect(_close_local_menu)
	settings_button.pressed.connect(_open_settings)
	leave_button.pressed.connect(leave_requested.emit)
	settings_panel.closed.connect(_on_settings_closed)
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and settings.has_signal(&"settings_changed"):
		settings.settings_changed.connect(_apply_accessibility)
	if settings != null and settings.has_signal(&"input_method_changed"):
		settings.input_method_changed.connect(_on_input_method_changed)
	_apply_accessibility()
	var ui_audio := get_node_or_null("/root/UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"register_control_tree", $Root)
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
	_update_dynamic_crosshair()
	_update_powerup_panel()


func _unhandled_input(event: InputEvent) -> void:
	if settings_panel.is_open():
		return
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
	_map_walkthrough = bool(server.get("map_walkthrough", false))
	if _map_walkthrough:
		session_label.text = "MAP TOUR  /  %s" % str(server.get("map", PaintballMatchConfig.MAP_SPLASHWORKS_WAREHOUSE_DISPLAY)).to_upper()
		player_count_label.text = "SOLO EXPLORATION"
		leave_button.text = "RETURN TO MAIN MENU"
		if _events.is_empty():
			add_event(
				"Explore freely  /  L Stick move  /  A jump  /  B crouch  /  Menu"
				if _controller_active()
				else "Explore freely  /  WASD move  /  Space jump  /  C crouch  /  Esc menu"
			)
	else:
		session_label.text = str(server.get("server_name", "LAN Paintball"))
		player_count_label.text = "PLAYERS %d/%d" % [players.size(), int(server.get("max_players", 12))]
		leave_button.text = "LEAVE GAME"
	_game_mode = PaintballMatchConfig.normalize_mode(_read_server_mode(server))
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


func show_pickup_acquired(pickup_type: String, duration_seconds: float = 0.0) -> void:
	var normalized := PaintballPickup.normalize_type(pickup_type)
	var detail := PaintballPickup.detail_text(normalized)
	_show_notification(
		PaintballPickup.display_name(normalized),
		detail.capitalize(),
		PaintballPickup.color_for(normalized),
		2.2,
		NOTICE_SUCCESS
	)
	if duration_seconds > 0.0:
		set_powerup_state(normalized, true, duration_seconds)


func set_powerup_state(pickup_type: String, active: bool, remaining_seconds: float = 0.0) -> void:
	var normalized := PaintballPickup.normalize_type(pickup_type)
	if normalized == PaintballPickup.TYPE_QUICK_FILL:
		return
	if active and remaining_seconds > 0.0:
		_active_powerups[normalized] = Time.get_ticks_msec() + int(remaining_seconds * 1000.0)
	else:
		_active_powerups.erase(normalized)
	_update_powerup_panel()


func clear_powerups() -> void:
	_active_powerups.clear()
	boost_panel.visible = false


func set_crouch_state(crouching: bool, stand_blocked: bool = false) -> void:
	crouch_status_label.visible = crouching and not _results_open and not out_overlay.visible
	if not crouching:
		return
	crouch_status_label.text = "MOVE CLEAR TO STAND" if stand_blocked else "CROUCHED  /  %s TO STAND" % ("B" if _controller_active() else "C")
	crouch_status_label.add_theme_color_override(
		&"font_color",
		Color("ffd166") if stand_blocked else Color("a6eac6")
	)


func set_match_timer(seconds_remaining: float) -> void:
	if _map_walkthrough:
		match_timer_label.text = "FREE ROAM"
		match_timer_label.add_theme_color_override(&"font_color", Color("f3f8ff"))
		return
	var safe_seconds := maxi(0, int(ceil(seconds_remaining)))
	var minutes := safe_seconds / 60
	var seconds := safe_seconds % 60
	match_timer_label.text = "%d:%02d" % [minutes, seconds]
	match_timer_label.add_theme_color_override(
		&"font_color",
		Color("ffb15a") if safe_seconds <= 30 else Color("f3f8ff")
	)


func set_match_scores(mode: String, team_scores: Dictionary, personal_score: int = 0) -> void:
	_game_mode = PaintballMatchConfig.normalize_mode(mode)
	_team_scores = team_scores.duplicate(true)
	_personal_score = maxi(0, personal_score)
	_update_score_label()


func set_team_scores(red_score: int, blue_score: int) -> void:
	set_match_scores(MODE_TEAM, {"Red": maxi(0, red_score), "Blue": maxi(0, blue_score)}, _personal_score)


func set_color_control_state(mode: String, objectives: Array, overtime: bool) -> void:
	objective_panel.visible = PaintballMatchConfig.normalize_mode(mode) == MODE_COLOR_CONTROL \
		and not _results_open and not _winner_showcase_open
	if not objective_panel.visible:
		return
	objective_title_label.text = "OVERTIME — ZONE CONTESTED" if overtime else "COLOR CONTROL"
	objective_title_label.add_theme_color_override(&"font_color", Color("ffd166") if overtime else Color("f5d85b"))
	var rows: Array[String] = []
	for objective_variant in objectives:
		if not objective_variant is Dictionary:
			continue
		var objective := objective_variant as Dictionary
		var owner := int(objective.get("owner_team", PaintballMatchRules.Team.NONE))
		var capturing := int(objective.get("capturing_team", PaintballMatchRules.Team.NONE))
		var text := "NEUTRAL"
		if owner == PaintballMatchRules.Team.RED:
			text = "RED"
		elif owner == PaintballMatchRules.Team.BLUE:
			text = "BLUE"
		if capturing in [PaintballMatchRules.Team.RED, PaintballMatchRules.Team.BLUE]:
			text = "%s %d%%" % ["RED" if capturing == PaintballMatchRules.Team.RED else "BLUE", int(round(float(objective.get("capture_progress", 0.0)) * 100.0))]
		if bool(objective.get("contested", false)):
			text = "CONTESTED"
		rows.append("%s: %s" % [str(objective.get("name", "Zone")), text])
	objective_status_label.text = "   •   ".join(rows)


func set_personal_score(score: int) -> void:
	_game_mode = MODE_FFA
	_personal_score = maxi(0, score)
	_update_score_label()


func set_round(current_round: int, total_rounds: int) -> void:
	if _map_walkthrough:
		round_label.text = "WALKTHROUGH"
		return
	var safe_total := maxi(1, total_rounds)
	var safe_current := clampi(current_round, 1, safe_total)
	round_label.text = "ROUND %d/%d" % [safe_current, safe_total]


func show_out_state(
	respawn_seconds: float,
	waits_for_round: bool = false,
	eliminated_for_match: bool = false
	) -> void:
	out_overlay.visible = true
	_tagged_notice_duration_seconds = clampf(respawn_seconds, 2.2, 5.0)
	crouch_status_label.visible = false
	ammo_panel.visible = false
	crosshair.visible = false
	boost_panel.visible = false
	if eliminated_for_match:
		respawn_label.text = "One life used — watching your team"
	elif waits_for_round:
		respawn_label.text = "Waiting for the next round"
	elif respawn_seconds > 0.0:
		respawn_label.text = "Respawning in %d" % maxi(1, int(ceil(respawn_seconds)))
	else:
		respawn_label.text = "Respawning..."
	_refresh_spectator_copy()


func show_spectator_target(player_name: String, team_only: bool = true) -> void:
	_spectator_name = player_name.strip_edges()
	_spectator_team_only = team_only
	_refresh_spectator_copy()


func clear_out_state() -> void:
	out_overlay.visible = false
	ammo_panel.visible = not _winner_showcase_open
	_spectator_name = ""
	crosshair.visible = not _results_open and not _winner_showcase_open
	_update_powerup_panel()
	out_stumble_timer.stop()
	tagged_impact_audio.stop()
	out_stumble_audio.stop()
	if _notification_priority == NOTICE_CRITICAL:
		feedback_timer.stop()
		_clear_feedback()
	_tagged_notice_duration_seconds = 2.2


func _refresh_spectator_copy() -> void:
	if not is_instance_valid(spectator_label):
		return
	var has_target := not _spectator_name.is_empty()
	out_title_label.text = (
		"WATCHING TEAMMATE"
		if has_target and _spectator_team_only
		else ("WATCHING PLAYER" if has_target else "TAGGED OUT")
	)
	spectator_label.visible = true
	spectator_hint_label.visible = true
	spectator_label.text = _spectator_name.to_upper() if has_target else "TEAMMATES ARE RESPAWNING"
	spectator_hint_label.text = "A / D  SWITCH PLAYER" if has_target else "YOU'LL REJOIN SOON"


func set_spawn_protection(active: bool, seconds_remaining: float = -1.0) -> void:
	spawn_protection_panel.visible = active
	if not active:
		return
	if seconds_remaining >= 0.0:
		spawn_protection_label.text = "YOU CAN'T BE TAGGED  /  %.1fs" % seconds_remaining
	else:
		spawn_protection_label.text = "YOU CAN'T BE TAGGED  /  SPAWN PROTECTION"


func show_match_results(results: Dictionary, host_controls: bool) -> void:
	_winner_showcase_open = false
	match_callout_timer.stop()
	match_callout.visible = false
	_results_open = true
	_menu_open = false
	local_menu.visible = false
	scoreboard.visible = false
	crosshair.visible = false
	boost_panel.visible = false
	results_overlay.visible = true
	results_title_label.text = str(results.get("title", "ROUND OVER")).to_upper()
	var is_match_over := results_title_label.text.contains("MATCH OVER")
	var winner := str(results.get("winner", "Great round!"))
	winner_label.text = PaintballMatchHUDFormatter.winner(winner)
	var final_scores: Variant = results.get("final_scores", {})
	final_scores_label.text = PaintballMatchHUDFormatter.final_scores(final_scores)
	_style_winner(winner_label.text)
	_update_personal_result_summary()
	var awards_variant: Variant = results.get("awards", {})
	var awards: Dictionary = awards_variant if awards_variant is Dictionary else {}
	most_accurate_label.text = PaintballMatchHUDFormatter.award_value(awards.get("most_accurate", results.get("most_accurate", "Great aiming all around")))
	most_tags_label.text = PaintballMatchHUDFormatter.award_value(awards.get("most_tags", results.get("most_tags", "Everyone contributed")))
	best_teamwork_label.text = PaintballMatchHUDFormatter.award_value(awards.get("best_teamwork", results.get("best_teamwork", "Great teamwork")))
	_highlight_local_awards()
	result_host_actions.visible = host_controls
	rematch_button.visible = is_match_over
	next_round_button.visible = not is_match_over
	result_waiting_label.visible = not host_controls
	result_waiting_label.text = "HOST IS CHOOSING REMATCH OR LOBBY"
	_set_results_buttons_enabled(host_controls)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if host_controls:
		(rematch_button if is_match_over else next_round_button).grab_focus()
	_play_results_reveal(final_scores)
	menu_open_changed.emit(true)


func hide_match_results() -> void:
	if not _results_open:
		return
	_results_open = false
	if _results_tween != null and _results_tween.is_valid():
		_results_tween.kill()
	results_overlay.visible = false
	crosshair.visible = not out_overlay.visible and not _winner_showcase_open
	_update_powerup_panel()
	_set_results_buttons_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_open_changed.emit(false)


func show_shot_blocked(message: String) -> void:
	_show_notification("SHOT BLOCKED", message.capitalize(), Color("ffd166"), 1.8, NOTICE_WARNING)
	hit_marker.visible = false


func show_tag_feedback(paint_color: Color) -> void:
	_show_notification("TAG CONFIRMED", "", _feedback_color(paint_color), 1.05, NOTICE_SUCCESS)
	hit_marker.modulate = _feedback_color(paint_color)
	hit_marker.visible = true
	tag_confirm_audio.stream = FriendlyAudio.tagged_chime()
	tag_confirm_audio.pitch_scale = randf_range(0.98, 1.02)
	tag_confirm_audio.play()


func show_ffa_near_win(player_name: String, tags_remaining: int) -> void:
	var remaining := clampi(tags_remaining, 1, 3)
	var clean_name := player_name.strip_edges().left(18).to_upper()
	if clean_name.is_empty():
		clean_name = "THE LEADER"
	var tag_word := "TAG" if remaining == 1 else "TAGS"
	_show_notification(
		"%s NEEDS %d MORE" % [clean_name, remaining],
		"%d more %s will win the round." % [remaining, tag_word.to_lower()],
		Color("ffd166"),
		3.1,
		NOTICE_WARNING
	)
	announcer_audio.stop()
	announcer_audio.stream = FriendlyAudio.ffa_near_win(remaining)
	announcer_audio.play()


func show_match_countdown(seconds_remaining: int) -> void:
	if _winner_showcase_open:
		return
	var remaining := clampi(seconds_remaining, 1, 3)
	match_callout_title.text = "MATCH STARTING"
	match_callout_primary.text = str(remaining)
	match_callout_primary.add_theme_color_override(&"font_color", Color("fff08a"))
	match_callout_detail.text = "GET READY"
	match_callout.visible = true
	match_callout_timer.start(0.94)
	announcer_audio.stop()
	announcer_audio.stream = FriendlyAudio.match_countdown(remaining)
	announcer_audio.play()


func show_match_live(detail: String = "PLAY THE OBJECTIVE") -> void:
	if _winner_showcase_open:
		return
	match_callout_title.text = "ROUND LIVE"
	match_callout_primary.text = "GO!"
	match_callout_primary.add_theme_color_override(&"font_color", Color("6ee7aa"))
	match_callout_detail.text = detail
	match_callout.visible = true
	match_callout_timer.start(1.15)
	announcer_audio.stop()
	announcer_audio.stream = FriendlyAudio.match_live()
	announcer_audio.play()


func show_winner_showcase(results: Dictionary, hold_seconds: float) -> void:
	_winner_showcase_open = true
	match_callout_timer.stop()
	results_overlay.visible = false
	crosshair.visible = false
	ammo_panel.visible = false
	boost_panel.visible = false
	objective_panel.visible = false
	match_callout_title.text = "WINNER CONFIRMED"
	var winner := PaintballMatchHUDFormatter.winner(str(results.get("winner", "Great round!")))
	match_callout_primary.text = winner
	match_callout_primary.add_theme_color_override(&"font_color", _winner_color(winner))
	match_callout_detail.text = "RESULTS IN %d SECONDS" % maxi(5, int(ceil(hold_seconds)))
	match_callout.visible = true
	announcer_audio.stop()
	announcer_audio.stream = FriendlyAudio.winner_reveal()
	announcer_audio.play()


func hide_winner_showcase() -> void:
	if not _winner_showcase_open:
		return
	_winner_showcase_open = false
	match_callout.visible = false
	crosshair.visible = not _results_open and not out_overlay.visible
	ammo_panel.visible = not out_overlay.visible
	_update_powerup_panel()


func _hide_timed_match_callout() -> void:
	if not _winner_showcase_open:
		match_callout.visible = false


func show_tagged_feedback(
		paint_color: Color,
		attacker_name: String = "",
		direction_radians: float = 0.0,
		has_direction: bool = false
	) -> void:
	var clean_name := attacker_name.strip_edges().to_upper()
	var title := "YOU WERE TAGGED" if clean_name.is_empty() else "TAGGED BY %s" % clean_name
	_show_notification(
		title,
		"You'll be back in the action shortly.",
		paint_color.lightened(0.4),
		_tagged_notice_duration_seconds,
		NOTICE_CRITICAL
	)
	incoming_direction.visible = has_direction
	if has_direction:
		incoming_direction.rotation = direction_radians
		incoming_arrow.color = Color(paint_color.lightened(0.35), 0.96)
	_set_edge_flash_visible(true)
	hit_marker.visible = false
	tagged_impact_audio.pitch_scale = randf_range(0.97, 1.03)
	tagged_impact_audio.play()
	out_stumble_timer.start()


func stop_tagged_audio_for_tests() -> void:
	out_stumble_timer.stop()
	tag_confirm_audio.stop()
	announcer_audio.stop()
	tagged_impact_audio.stop()
	out_stumble_audio.stop()
	tag_confirm_audio.stream = null
	announcer_audio.stream = null
	tagged_impact_audio.stream = null
	out_stumble_audio.stream = null


func _play_out_stumble() -> void:
	out_stumble_audio.pitch_scale = randf_range(0.98, 1.02)
	out_stumble_audio.play()


func add_event(message: String) -> void:
	var clean_message := message.strip_edges()
	if clean_message.is_empty():
		return
	_events.push_front("•  %s" % clean_message)
	if _events.size() > 3:
		_events.resize(3)
	event_feed.text = "\n".join(_events)


func show_match_notice(title: String, detail: String = "", category: int = NOTICE_INFO) -> void:
	var accent := Color("42caff")
	if category == NOTICE_SUCCESS:
		accent = Color("66e0a3")
	elif category == NOTICE_WARNING:
		accent = Color("ffd166")
	elif category == NOTICE_CRITICAL:
		accent = Color("ff7b88")
	_show_notification(title, detail, accent, 2.1, category)


func show_nearby_impact(direction_radians: float) -> void:
	if _notification_priority >= NOTICE_CRITICAL or out_overlay.visible:
		return
	var now := Time.get_ticks_msec()
	if now - _last_near_miss_msec < 520:
		return
	_last_near_miss_msec = now
	incoming_direction.visible = true
	incoming_direction.rotation = direction_radians
	incoming_arrow.color = Color("ffd166e8")
	near_miss_timer.start()


func _show_notification(title: String, detail: String, accent: Color, duration: float, priority: int) -> void:
	var notice := {
		"title": title.strip_edges().to_upper(),
		"detail": detail.strip_edges(),
		"accent": accent,
		"duration": clampf(duration, 0.8, 5.0),
		"priority": priority,
	}
	if notification_toast.visible and priority < _notification_priority:
		_notification_queue.append(notice)
		if _notification_queue.size() > 3:
			_notification_queue.pop_front()
		return
	_display_notification(notice)


func _display_notification(notice: Dictionary) -> void:
	_notification_priority = int(notice.get("priority", NOTICE_INFO))
	feedback_label.text = str(notice.get("title", "UPDATE"))
	notification_detail.text = str(notice.get("detail", ""))
	_layout_notification(notification_detail.text.is_empty() and _notification_priority == NOTICE_SUCCESS)
	var accent: Color = notice.get("accent", Color("42caff"))
	notification_accent.color = accent
	notification_accent.visible = true
	feedback_label.modulate = accent
	feedback_label.visible = true
	notification_detail.visible = not notification_detail.text.is_empty()
	notification_toast.visible = true
	feedback_timer.start(float(notice.get("duration", 1.8)))
	if _notification_tween != null and _notification_tween.is_valid():
		_notification_tween.kill()
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("reduce_motion")):
		notification_toast.modulate = Color.WHITE
		return
	notification_toast.modulate = Color(1, 1, 1, 0)
	_notification_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_notification_tween.tween_property(notification_toast, "modulate", Color.WHITE, 0.14)


func _layout_notification(compact: bool) -> void:
	notification_toast.offset_top = 72.0
	notification_toast.offset_bottom = 112.0 if compact else 130.0
	notification_accent.offset_top = 77.0 if compact else 78.0
	notification_accent.offset_bottom = 107.0 if compact else 124.0
	feedback_label.offset_top = 80.0 if compact else 78.0
	feedback_label.offset_bottom = 105.0 if compact else 101.0
	notification_detail.offset_top = 101.0
	notification_detail.offset_bottom = 124.0


func set_connection_warning(active: bool) -> void:
	_connection_warning_active = active
	connection_warning.visible = active
	connection_warning.text = "Connection is catching up..." if active else ""
	_rebuild_scoreboard()


func _update_score_label() -> void:
	if _map_walkthrough:
		local_score_label.text = "ESC  /  MENU"
		local_score_label.add_theme_color_override(&"font_color", Color("a6eac6"))
		return
	if _game_mode == MODE_FFA:
		local_score_label.text = "YOUR SCORE %02d" % _personal_score
		local_score_label.add_theme_color_override(&"font_color", Color("f5d85b"))
		return
	var red_score := PaintballMatchHUDFormatter.dictionary_score(_team_scores, "Red")
	var blue_score := PaintballMatchHUDFormatter.dictionary_score(_team_scores, "Blue")
	if _game_mode == MODE_LAST_TEAM_STANDING:
		local_score_label.text = "ALIVE  RED %d  •  %d BLUE" % [red_score, blue_score]
		local_score_label.add_theme_color_override(&"font_color", Color("f5d85b"))
		return
	local_score_label.text = "RED %02d - %02d BLUE" % [red_score, blue_score]
	local_score_label.add_theme_color_override(&"font_color", Color("dceeff"))


func _update_powerup_panel() -> void:
	var now := Time.get_ticks_msec()
	var rows: Array[String] = []
	for type_variant in _active_powerups.keys():
		var pickup_type := str(type_variant)
		var remaining := maxf(0.0, float(int(_active_powerups[type_variant]) - now) / 1000.0)
		if remaining <= 0.0:
			_active_powerups.erase(type_variant)
			continue
		rows.append("%s   %.1fs" % [PaintballPickup.display_name(pickup_type), remaining])
	boost_label.text = "\n".join(rows)
	boost_panel.visible = not rows.is_empty() and not _results_open \
		and not _winner_showcase_open and not out_overlay.visible


func _rebuild_scoreboard() -> void:
	scoreboard_text.text = PaintballMatchHUDFormatter.scoreboard(
		_players,
		_stats,
		_game_mode,
		multiplayer.get_unique_id(),
		_connection_warning_active,
		_controller_active()
	)


func _controller_active() -> bool:
	var settings := get_node_or_null("/root/SettingsManager")
	return settings != null and settings.has_method(&"is_controller_active") and bool(settings.call(&"is_controller_active"))


func _on_input_method_changed(_controller_now_active: bool) -> void:
	_rebuild_scoreboard()


func _read_server_mode(server: Dictionary) -> String:
	var raw_mode := str(server.get("game_mode", server.get("mode", MODE_TEAM)))
	var settings_variant: Variant = server.get("match_settings", {})
	if settings_variant is Dictionary:
		var settings := settings_variant as Dictionary
		raw_mode = str(settings.get("mode", settings.get("game_mode", raw_mode)))
	return raw_mode


func _set_results_buttons_enabled(enabled: bool) -> void:
	rematch_button.disabled = not enabled
	next_round_button.disabled = not enabled
	return_lobby_button.disabled = not enabled


func _update_personal_result_summary() -> void:
	var local_id := multiplayer.get_unique_id()
	var stats_variant: Variant = _stats.get(local_id, {})
	var stats: Dictionary = stats_variant if stats_variant is Dictionary else {}
	var tags := maxi(0, int(stats.get("tags", 0)))
	var shots := maxi(0, int(stats.get("shots", 0)))
	var hits := maxi(0, int(stats.get("hits", 0)))
	var tagged := maxi(0, int(stats.get("times_tagged", 0)))
	var accuracy := 0 if shots <= 0 else clampi(int(round(float(hits) / float(shots) * 100.0)), 0, 100)
	personal_summary_label.text = "YOUR MATCH  •  %d TAGS  •  %d%% ACCURACY  •  TAGGED %d TIMES" % [tags, accuracy, tagged]


func _style_winner(winner_text: String) -> void:
	winner_label.add_theme_color_override(&"font_color", _winner_color(winner_text))


func _winner_color(winner_text: String) -> Color:
	var normalized := winner_text.to_lower()
	if normalized.contains("red"):
		return Color("ff7180")
	if normalized.contains("blue"):
		return Color("65c7ff")
	if normalized.contains("draw") or normalized.contains("great round"):
		return Color("a6eac6")
	return Color("ffd45e")


func _highlight_local_awards() -> void:
	var local_id := multiplayer.get_unique_id()
	var profile_variant: Variant = _players.get(local_id, {})
	var profile: Dictionary = profile_variant if profile_variant is Dictionary else {}
	var local_name := str(profile.get("name", "")).strip_edges()
	for label in [most_accurate_label, most_tags_label, best_teamwork_label]:
		label.remove_theme_color_override(&"font_color")
		if not local_name.is_empty() and label.text.to_lower().contains(local_name.to_lower()):
			label.text += "\n★  YOU"
			label.add_theme_color_override(&"font_color", Color("fff08a"))


func _play_results_reveal(final_scores: Variant) -> void:
	results_panel.modulate = Color.WHITE
	results_panel.scale = Vector2.ONE
	results_panel.pivot_offset = results_panel.size * 0.5
	if DisplayServer.get_name() == "headless":
		return
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("reduce_motion")):
		return
	if _results_tween != null and _results_tween.is_valid():
		_results_tween.kill()
	results_panel.modulate = Color(1, 1, 1, 0)
	results_panel.scale = Vector2(0.97, 0.97)
	_results_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_results_tween.tween_property(results_panel, "modulate", Color.WHITE, 0.24)
	_results_tween.tween_property(results_panel, "scale", Vector2.ONE, 0.28)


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
	if settings_panel.is_open():
		settings_panel.hide()
	_menu_open = false
	local_menu.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_open_changed.emit(false)


func _open_settings() -> void:
	settings_panel.open(settings_button)


func _on_settings_closed() -> void:
	_apply_accessibility()
	settings_button.grab_focus()


func _apply_accessibility() -> void:
	var settings := get_node_or_null("/root/SettingsManager")
	var scale_value := 1.0
	var large_text := false
	var high_contrast := false
	if settings != null:
		scale_value = float(settings.get("crosshair_scale"))
		large_text = bool(settings.get("larger_hud_text"))
		high_contrast = bool(settings.get("high_contrast_hud"))
	crosshair.pivot_offset = crosshair.size * 0.5
	crosshair.scale = Vector2.ONE * scale_value
	crosshair.modulate = Color("fff27a") if high_contrast else Color.WHITE
	session_label.add_theme_font_size_override(&"font_size", 20 if large_text else 16)
	round_label.add_theme_font_size_override(&"font_size", 17 if large_text else 13)
	player_count_label.add_theme_font_size_override(&"font_size", 16 if large_text else 13)
	event_feed.add_theme_font_size_override(&"font_size", 16 if large_text else 12)
	ammo_label.add_theme_font_size_override(&"font_size", 32 if large_text else 26)
	match_timer_label.add_theme_font_size_override(&"font_size", 26 if large_text else 20)
	local_score_label.add_theme_font_size_override(&"font_size", 20 if large_text else 15)
	objective_title_label.add_theme_font_size_override(&"font_size", 17 if large_text else 13)
	objective_status_label.add_theme_font_size_override(&"font_size", 16 if large_text else 12)
	feedback_label.add_theme_font_size_override(&"font_size", 24 if large_text else 18)
	notification_detail.add_theme_font_size_override(&"font_size", 16 if large_text else 12)


func _feedback_color(paint_color: Color) -> Color:
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("high_contrast_hud")):
		return Color("fff27a")
	return paint_color.lightened(0.35)


func _update_dynamic_crosshair() -> void:
	var local_player := get_tree().get_first_node_in_group(&"local_network_player")
	if local_player == null or not _has_property(local_player, &"marker"):
		return
	var marker_variant: Variant = local_player.get("marker")
	if not marker_variant is PaintballMarker:
		return
	_apply_crosshair_state((marker_variant as PaintballMarker).get_crosshair_state())


func _apply_crosshair_state(state: Dictionary) -> void:
	var spread_pixels := float(state.get("spread", 0.0)) * 8.0
	crosshair_top.position.y = 5.0 - spread_pixels
	crosshair_bottom.position.y = 25.0 + spread_pixels
	crosshair_left.position.x = 5.0 - spread_pixels
	crosshair_right.position.x = 25.0 + spread_pixels
	var settings := get_node_or_null("/root/SettingsManager")
	var high_contrast := settings != null and bool(settings.get("high_contrast_hud"))
	if high_contrast:
		crosshair.modulate = Color("fff27a")
	elif bool(state.get("reloading", false)):
		crosshair.modulate = Color("ffd166")
	elif bool(state.get("aiming", false)):
		crosshair.modulate = Color("7de6ff")
	else:
		crosshair.modulate = Color.WHITE


func _clear_feedback() -> void:
	feedback_label.visible = false
	notification_detail.visible = false
	notification_toast.visible = false
	notification_accent.visible = false
	hit_marker.visible = false
	incoming_direction.visible = false
	_set_edge_flash_visible(false)
	_notification_priority = -1
	if not _notification_queue.is_empty():
		_display_notification(_notification_queue.pop_front())


func _has_property(source: Object, property_name: StringName) -> bool:
	for property in source.get_property_list():
		if StringName(property.get("name", "")) == property_name:
			return true
	return false


func _set_edge_flash_visible(visible: bool) -> void:
	edge_flash_top.visible = visible
	edge_flash_bottom.visible = visible
	edge_flash_left.visible = visible
	edge_flash_right.visible = visible


func _clear_near_miss() -> void:
	if _notification_priority < NOTICE_CRITICAL:
		incoming_direction.visible = false
