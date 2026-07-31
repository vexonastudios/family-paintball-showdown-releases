extends Control
## Family-friendly LAN entry point and lobby. The menu talks to the autoloads
## through their public methods/signals so it remains usable as those systems
## grow in later phases.

enum Page {
	MAIN,
	HOST,
	FIND,
	LOBBY,
}

const OFFLINE_PRACTICE_SCENE := "res://scenes/main.tscn"
const DEFAULT_GAME_PORT := 27840
const MAX_NAME_LENGTH := 18
const MODE_TEAM := "Team Paintball"
const MODE_FFA := "Free-for-All"
const TEAM_AUTO := "Auto"
const TEAM_RED := "Red"
const TEAM_BLUE := "Blue"
const DEFAULT_TEAM_SCORE_LIMIT := 30
const DEFAULT_FFA_SCORE_LIMIT := 15

const COLOR_BACKGROUND := Color("10213a")
const COLOR_PANEL := Color("172f4d")
const COLOR_PANEL_DARK := Color("0d1d32")
const COLOR_TEXT := Color("f3f8ff")
const COLOR_MUTED := Color("a9c2d9")
const COLOR_BLUE := Color("35b9eb")
const COLOR_GREEN := Color("63d38a")
const COLOR_ORANGE := Color("ffad57")
const COLOR_PURPLE := Color("a889ff")
const COLOR_YELLOW := Color("f5d85b")
const COLOR_ERROR := Color("ff7b83")

@onready var profile_panel: PanelContainer = %ProfilePanel
@onready var player_name_edit: LineEdit = %PlayerNameEdit
@onready var profile_saved_label: Label = %ProfileSavedLabel
@onready var stats_label: Label = %StatsLabel

@onready var pages: Control = %Pages
@onready var main_page: Control = %MainPage
@onready var host_page: Control = %HostPage
@onready var find_page: Control = %FindPage
@onready var lobby_page: Control = %LobbyPage

@onready var offline_button: Button = %OfflineButton
@onready var host_page_button: Button = %HostPageButton
@onready var find_page_button: Button = %FindPageButton
@onready var ip_edit: LineEdit = %IpEdit
@onready var join_ip_button: Button = %JoinIpButton
@onready var quit_button: Button = %QuitButton

@onready var server_name_edit: LineEdit = %ServerNameEdit
@onready var max_players_spin: SpinBox = %MaxPlayersSpin
@onready var host_now_button: Button = %HostNowButton
@onready var host_back_button: Button = %HostBackButton

@onready var search_summary_label: Label = %SearchSummaryLabel
@onready var server_list: ItemList = %ServerList
@onready var refresh_button: Button = %RefreshButton
@onready var join_selected_button: Button = %JoinSelectedButton
@onready var find_back_button: Button = %FindBackButton

@onready var lobby_title_label: Label = %LobbyTitleLabel
@onready var lobby_role_label: Label = %LobbyRoleLabel
@onready var lobby_details_label: Label = %LobbyDetailsLabel
@onready var lobby_count_label: Label = %LobbyCountLabel
@onready var lobby_list: ItemList = %LobbyList
@onready var team_move_row: HBoxContainer = %TeamMoveRow
@onready var selected_player_label: Label = %SelectedPlayerLabel
@onready var move_auto_button: Button = %MoveAutoButton
@onready var move_red_button: Button = %MoveRedButton
@onready var move_blue_button: Button = %MoveBlueButton
@onready var match_settings_panel: PanelContainer = %MatchSettingsPanel
@onready var host_settings_controls: VBoxContainer = %HostSettingsControls
@onready var client_settings_summary: Label = %ClientSettingsSummary
@onready var mode_option: OptionButton = %ModeOption
@onready var time_limit_spin: SpinBox = %TimeLimitSpin
@onready var score_limit_spin: SpinBox = %ScoreLimitSpin
@onready var respawn_delay_spin: SpinBox = %RespawnDelaySpin
@onready var round_count_spin: SpinBox = %RoundCountSpin
@onready var infinite_paintballs_check: CheckButton = %InfinitePaintballsCheck
@onready var friendly_fire_check: CheckButton = %FriendlyFireCheck
@onready var spawn_invulnerability_check: CheckButton = %SpawnInvulnerabilityCheck
@onready var fixed_map_label: Label = %FixedMapLabel
@onready var lobby_hint_label: Label = %LobbyHintLabel
@onready var start_match_button: Button = %StartMatchButton
@onready var leave_lobby_button: Button = %LeaveLobbyButton
@onready var match_settings_debounce: Timer = %MatchSettingsDebounce

@onready var status_panel: PanelContainer = %StatusPanel
@onready var status_dot: ColorRect = %StatusDot
@onready var status_label: Label = %StatusLabel

var _network: Node = null
var _save_data: Node = null
var _page: Page = Page.MAIN
var _lan_servers: Array = []
var _busy: bool = false
var _updating_match_controls: bool = false
var _selected_lobby_peer_id: int = 0
var _current_game_mode: String = MODE_TEAM
var _current_map_id: String = "practice_arena"
var _spawn_invulnerability_seconds: float = 2.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_network = get_node_or_null("/root/NetworkManager")
	_save_data = get_node_or_null("/root/SaveDataManager")
	_initialize_match_controls()
	_connect_controls()
	_connect_services()
	_apply_visual_style()
	_load_saved_values()

	if _has_active_lobby():
		_render_lobby_from_manager()
		_show_page(Page.LOBBY)
	else:
		_show_page(Page.MAIN)
		var remembered_error := _read_string(_network, &"last_error", "")
		if remembered_error.is_empty():
			_set_status("Ready for a home LAN game - no internet or account needed.")
		else:
			_set_status(remembered_error, true)


func _exit_tree() -> void:
	if _network != null and _network.has_method(&"stop_lan_search"):
		_network.call(&"stop_lan_search")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause"):
		return
	if _page == Page.HOST or _page == Page.FIND:
		_show_page(Page.MAIN)
		get_viewport().set_input_as_handled()


func _connect_controls() -> void:
	offline_button.pressed.connect(_on_offline_pressed)
	host_page_button.pressed.connect(_on_open_host_pressed)
	find_page_button.pressed.connect(_on_find_pressed)
	join_ip_button.pressed.connect(_on_join_ip_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	ip_edit.text_submitted.connect(_on_ip_submitted)
	player_name_edit.text_submitted.connect(_on_player_name_submitted)
	player_name_edit.focus_exited.connect(_persist_player_name)

	host_now_button.pressed.connect(_on_host_now_pressed)
	host_back_button.pressed.connect(_on_back_to_main_pressed)
	server_name_edit.text_submitted.connect(_on_server_name_submitted)

	refresh_button.pressed.connect(_start_lan_search)
	join_selected_button.pressed.connect(_on_join_selected_pressed)
	find_back_button.pressed.connect(_on_back_to_main_pressed)
	server_list.item_selected.connect(_on_server_item_selected)
	server_list.item_activated.connect(_on_server_item_activated)

	start_match_button.pressed.connect(_on_start_match_pressed)
	leave_lobby_button.pressed.connect(_on_leave_lobby_pressed)
	lobby_list.item_selected.connect(_on_lobby_player_selected)
	move_auto_button.pressed.connect(_request_selected_team.bind(TEAM_AUTO))
	move_red_button.pressed.connect(_request_selected_team.bind(TEAM_RED))
	move_blue_button.pressed.connect(_request_selected_team.bind(TEAM_BLUE))
	mode_option.item_selected.connect(_on_mode_selected)
	time_limit_spin.value_changed.connect(_on_match_setting_value_changed)
	score_limit_spin.value_changed.connect(_on_match_setting_value_changed)
	respawn_delay_spin.value_changed.connect(_on_match_setting_value_changed)
	round_count_spin.value_changed.connect(_on_match_setting_value_changed)
	infinite_paintballs_check.toggled.connect(_on_match_setting_toggled)
	friendly_fire_check.toggled.connect(_on_match_setting_toggled)
	spawn_invulnerability_check.toggled.connect(_on_match_setting_toggled)
	match_settings_debounce.timeout.connect(_send_match_settings)


func _connect_services() -> void:
	_connect_optional_signal(_network, &"connection_status_changed", &"_on_connection_status_changed")
	_connect_optional_signal(_network, &"connection_error", &"_on_connection_error")
	_connect_optional_signal(_network, &"lobby_updated", &"_on_lobby_updated")
	_connect_optional_signal(_network, &"match_started", &"_on_match_started")
	_connect_optional_signal(_network, &"session_ended", &"_on_session_ended")
	_connect_optional_signal(_network, &"lan_servers_updated", &"_on_lan_servers_updated")
	_connect_optional_signal(_network, &"lan_search_error", &"_on_lan_search_error")
	_connect_optional_signal(_save_data, &"save_failed", &"_on_save_failed")


func _connect_optional_signal(source: Object, signal_name: StringName, method_name: StringName) -> void:
	if source == null or not source.has_signal(signal_name):
		return
	var callback := Callable(self, method_name)
	if not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _load_saved_values() -> void:
	player_name_edit.text = _read_string(_save_data, &"player_name", "Player")
	ip_edit.text = _read_string(_save_data, &"last_server_ip", "127.0.0.1")
	server_name_edit.text = _read_string(_save_data, &"host_server_name", "Family Paintball Game")
	max_players_spin.value = float(clampi(_read_int(_save_data, &"host_max_players", 12), 2, 12))
	_refresh_local_stats()


func _refresh_local_stats() -> void:
	if _save_data == null:
		stats_label.text = "This computer remembers the player's name and preferences."
		return
	var sessions := _read_int(_save_data, &"lan_sessions_played", 0)
	var tags := _read_int(_save_data, &"lifetime_tags", 0)
	var times_tagged := _read_int(_save_data, &"lifetime_times_tagged", 0)
	var accuracy := 0
	if _save_data.has_method(&"get_accuracy_percent"):
		accuracy = int(_save_data.call(&"get_accuracy_percent"))
	stats_label.text = "This PC remembers:  LAN sessions %d   |   Tags %d   |   Times tagged %d   |   Accuracy %d%%" % [
		sessions,
		tags,
		times_tagged,
		accuracy,
	]


func _show_page(page: Page) -> void:
	_page = page
	main_page.visible = page == Page.MAIN
	host_page.visible = page == Page.HOST
	find_page.visible = page == Page.FIND
	lobby_page.visible = page == Page.LOBBY
	profile_panel.visible = page != Page.LOBBY

	if page != Page.FIND and _network != null and _network.has_method(&"stop_lan_search"):
		_network.call(&"stop_lan_search")
	if page == Page.MAIN:
		_set_busy(false)
		call_deferred(&"_focus_main_page")
	elif page == Page.HOST:
		call_deferred(&"_focus_host_page")
	elif page == Page.FIND:
		call_deferred(&"_focus_find_page")
	elif page == Page.LOBBY:
		call_deferred(&"_focus_lobby_page")


func _focus_main_page() -> void:
	if is_instance_valid(offline_button):
		offline_button.grab_focus()


func _focus_host_page() -> void:
	if is_instance_valid(server_name_edit):
		server_name_edit.grab_focus()
		server_name_edit.select_all()


func _focus_find_page() -> void:
	if is_instance_valid(server_list) and server_list.item_count > 0:
		server_list.grab_focus()
	else:
		refresh_button.grab_focus()


func _focus_lobby_page() -> void:
	if start_match_button.visible and not start_match_button.disabled:
		start_match_button.grab_focus()
	else:
		leave_lobby_button.grab_focus()


func _on_offline_pressed() -> void:
	_persist_player_name()
	_set_status("Opening offline practice...")
	if _network != null and _network.has_method(&"open_offline_practice"):
		_network.call(&"open_offline_practice")
	else:
		get_tree().change_scene_to_file(OFFLINE_PRACTICE_SCENE)


func _on_open_host_pressed() -> void:
	_persist_player_name()
	_load_host_preferences()
	_show_page(Page.HOST)
	_set_status("Choose a game name and player limit, then start the lobby.")


func _load_host_preferences() -> void:
	server_name_edit.text = _read_string(_save_data, &"host_server_name", server_name_edit.text)
	max_players_spin.value = float(clampi(_read_int(_save_data, &"host_max_players", int(max_players_spin.value)), 2, 12))


func _on_find_pressed() -> void:
	_persist_player_name()
	_show_page(Page.FIND)
	_start_lan_search()


func _start_lan_search() -> void:
	_lan_servers.clear()
	_render_server_list()
	search_summary_label.text = "Searching your home network..."
	_set_status("Looking for nearby Paintball Party games...")
	if _network == null or not _network.has_method(&"start_lan_search"):
		_set_status("LAN search is unavailable. Join by IP is still available.", true)
		return
	var result := int(_network.call(&"start_lan_search"))
	if result != OK:
		_set_status("LAN search could not start. Use Join by IP instead.", true)


func _on_join_ip_pressed() -> void:
	_join_address(ip_edit.text)


func _on_ip_submitted(_submitted_text: String) -> void:
	_on_join_ip_pressed()


func _join_address(raw_address: String) -> void:
	var address := raw_address.strip_edges()
	if address.to_lower() == "localhost":
		address = "127.0.0.1"
	if not _is_supported_ipv4(address):
		_set_status("Enter the host PC's IPv4 address, for example 192.168.1.25.", true)
		ip_edit.grab_focus()
		ip_edit.select_all()
		return
	var player_name := _persist_player_name()
	ip_edit.text = address
	if _save_data != null and _save_data.has_method(&"set_last_server_ip"):
		_save_data.call(&"set_last_server_ip", address, true)
	if _network == null or not _network.has_method(&"join_game"):
		_set_status("LAN joining is unavailable in this build.", true)
		return
	_set_busy(true)
	_set_status("Connecting to %s:%d..." % [address, DEFAULT_GAME_PORT])
	var result := int(_network.call(&"join_game", address, player_name))
	if result != OK:
		_set_busy(false)
		_set_status("Could not start the connection. Check the address and try again.", true)


func _is_supported_ipv4(address: String) -> bool:
	return not address.is_empty() and not address.contains(":") and address.is_valid_ip_address()


func _on_quit_pressed() -> void:
	_persist_player_name()
	get_tree().quit()


func _on_player_name_submitted(_submitted_text: String) -> void:
	_persist_player_name()
	player_name_edit.release_focus()


func _persist_player_name() -> String:
	var clean_name := _sanitize_name(player_name_edit.text)
	if _save_data != null and _save_data.has_method(&"sanitize_player_name"):
		clean_name = str(_save_data.call(&"sanitize_player_name", clean_name))
	player_name_edit.text = clean_name
	if _save_data != null and _save_data.has_method(&"set_player_name"):
		_save_data.call(&"set_player_name", clean_name, true)
		profile_saved_label.text = "Saved on this PC"
	else:
		profile_saved_label.text = "Used for this session"
	return clean_name


func _sanitize_name(value: String) -> String:
	var result := ""
	for character in value.strip_edges():
		if character.unicode_at(0) >= 32:
			result += character
		if result.length() >= MAX_NAME_LENGTH:
			break
	return result if not result.is_empty() else "Player"


func _on_server_name_submitted(_submitted_text: String) -> void:
	_on_host_now_pressed()


func _on_host_now_pressed() -> void:
	var player_name := _persist_player_name()
	var server_name := server_name_edit.text.strip_edges().left(32)
	if server_name.is_empty():
		server_name = "%s's Paintball Game" % player_name
		server_name_edit.text = server_name
	var maximum_players := clampi(int(round(max_players_spin.value)), 2, 12)
	if _save_data != null and _save_data.has_method(&"set_host_preferences"):
		_save_data.call(&"set_host_preferences", server_name, maximum_players)
	if _network == null or not _network.has_method(&"host_game"):
		_set_status("LAN hosting is unavailable in this build.", true)
		return
	_set_busy(true)
	_set_status("Starting the LAN lobby...")
	var result := int(_network.call(&"host_game", player_name, server_name, maximum_players))
	if result != OK:
		_set_busy(false)
		_set_status("Could not host. Another game may already be using the LAN port.", true)
		return
	_render_lobby_from_manager()
	_show_page(Page.LOBBY)


func _on_back_to_main_pressed() -> void:
	_show_page(Page.MAIN)
	_set_status("Ready for a home LAN game - no internet or account needed.")


func _on_server_item_selected(index: int) -> void:
	if index < 0 or index >= server_list.item_count:
		join_selected_button.disabled = true
		return
	var metadata: Variant = server_list.get_item_metadata(index)
	join_selected_button.disabled = not metadata is Dictionary or bool((metadata as Dictionary).get("in_match", false))


func _on_server_item_activated(index: int) -> void:
	_on_server_item_selected(index)
	if not join_selected_button.disabled:
		_on_join_selected_pressed()


func _on_join_selected_pressed() -> void:
	var selected := server_list.get_selected_items()
	if selected.is_empty():
		_set_status("Choose a LAN game from the list first.", true)
		return
	var metadata: Variant = server_list.get_item_metadata(selected[0])
	if not metadata is Dictionary:
		_set_status("That LAN game is no longer available. Refresh the list.", true)
		return
	var server := metadata as Dictionary
	if bool(server.get("in_match", false)):
		_set_status("That game has started. Please wait for its next lobby.", true)
		return
	_join_address(str(server.get("ip", "")))


func _initialize_match_controls() -> void:
	mode_option.clear()
	mode_option.add_item(MODE_TEAM)
	mode_option.add_item(MODE_FFA)
	time_limit_spin.value = 8.0
	score_limit_spin.value = float(DEFAULT_TEAM_SCORE_LIMIT)
	respawn_delay_spin.value = 3.0
	round_count_spin.value = 1.0
	infinite_paintballs_check.button_pressed = false
	friendly_fire_check.button_pressed = false
	spawn_invulnerability_check.button_pressed = true


func _on_mode_selected(index: int) -> void:
	if _updating_match_controls:
		return
	_current_game_mode = MODE_FFA if index == 1 else MODE_TEAM
	_updating_match_controls = true
	score_limit_spin.value = float(DEFAULT_FFA_SCORE_LIMIT if _current_game_mode == MODE_FFA else DEFAULT_TEAM_SCORE_LIMIT)
	friendly_fire_check.button_pressed = false if _current_game_mode == MODE_FFA else friendly_fire_check.button_pressed
	_updating_match_controls = false
	_update_mode_dependent_controls()
	_queue_match_settings_update()


func _on_match_setting_value_changed(_value: float) -> void:
	_queue_match_settings_update()


func _on_match_setting_toggled(_enabled: bool) -> void:
	_queue_match_settings_update()


func _queue_match_settings_update() -> void:
	if _updating_match_controls or not _is_local_host():
		return
	match_settings_debounce.start()


func _send_match_settings() -> bool:
	if not _is_local_host():
		return false
	if _network == null or not _network.has_method(&"update_match_settings"):
		_set_status("Match rules are waiting for the Phase 3 match service.", true)
		return false
	var settings := {
		"mode": "ffa" if _current_game_mode == MODE_FFA else "team",
		"time_limit_seconds": int(round(time_limit_spin.value * 60.0)),
		"score_limit": int(round(score_limit_spin.value)),
		"respawn_delay": snappedf(float(respawn_delay_spin.value), 0.5),
		"infinite_paintballs": infinite_paintballs_check.button_pressed,
		"friendly_fire": friendly_fire_check.button_pressed if _current_game_mode == MODE_TEAM else false,
		"round_count": int(round(round_count_spin.value)),
		"spawn_invulnerability": spawn_invulnerability_check.button_pressed,
		"spawn_invulnerability_seconds": _spawn_invulnerability_seconds,
		"map": _current_map_id,
	}
	var accepted: Variant = _network.call(&"update_match_settings", settings)
	if accepted is bool and not bool(accepted):
		_set_status("The host could not apply those match settings.", true)
		return false
	else:
		_set_status("Match settings updated for everyone in the lobby.")
	return true


func _on_lobby_player_selected(index: int) -> void:
	_selected_lobby_peer_id = 0
	if index >= 0 and index < lobby_list.item_count:
		var metadata: Variant = lobby_list.get_item_metadata(index)
		if metadata is int:
			_selected_lobby_peer_id = int(metadata)
	selected_player_label.text = (
		"Move selected player"
		if _selected_lobby_peer_id > 0
		else "Select a player to move"
	)
	_set_team_move_buttons_enabled(_selected_lobby_peer_id > 0)


func _request_selected_team(team_name: String) -> void:
	if not _is_local_host() or _current_game_mode != MODE_TEAM:
		return
	if _selected_lobby_peer_id <= 0:
		_set_status("Select a player in the roster first.", true)
		return
	if _network == null or not _network.has_method(&"request_team_change"):
		_set_status("Team moves are waiting for the Phase 3 team service.", true)
		return
	var accepted: Variant = _network.call(&"request_team_change", _selected_lobby_peer_id, team_name)
	if accepted is bool and not bool(accepted):
		_set_status("That team move was not accepted. Teams may need to stay balanced.", true)
	else:
		_set_status("Team preference changed to %s." % team_name)


func _set_team_move_buttons_enabled(enabled: bool) -> void:
	move_auto_button.disabled = not enabled
	move_red_button.disabled = not enabled
	move_blue_button.disabled = not enabled


func _on_start_match_pressed() -> void:
	if _network == null or not _network.has_method(&"start_match"):
		_set_status("Starting the match is unavailable in this build.", true)
		return
	if _is_local_host():
		match_settings_debounce.stop()
		if not _send_match_settings():
			start_match_button.disabled = false
			return
	start_match_button.disabled = true
	_set_status("Starting the LAN match for everyone...")
	if not bool(_network.call(&"start_match")):
		start_match_button.disabled = false
		_set_status("Only the host can start while everyone is in the lobby.", true)


func _on_leave_lobby_pressed() -> void:
	if _network != null and _network.has_method(&"leave_session"):
		_network.call(&"leave_session", false, "You left the LAN lobby.")
	_show_page(Page.MAIN)
	_set_status("You left the LAN lobby.")


func _on_connection_status_changed(message: String) -> void:
	_set_status(message)
	if message.begins_with("Connecting") or message.begins_with("Connected"):
		_set_busy(true)


func _on_connection_error(message: String) -> void:
	_set_busy(false)
	_set_status(message, true)


func _on_lobby_updated(players_data: Dictionary, stats_data: Dictionary, server_data: Dictionary) -> void:
	_set_busy(false)
	_render_lobby(players_data, stats_data, server_data)
	_show_page(Page.LOBBY)


func _on_match_started() -> void:
	_set_status("Match starting - have fun!")
	start_match_button.disabled = true


func _on_session_ended(message: String) -> void:
	_set_busy(false)
	_refresh_local_stats()
	_show_page(Page.MAIN)
	if message.is_empty():
		_set_status("The LAN session ended.")
	else:
		_set_status(message, true)


func _on_lan_servers_updated(servers: Array) -> void:
	_lan_servers = servers.duplicate(true)
	_render_server_list()
	if _lan_servers.is_empty():
		search_summary_label.text = "Searching... Games appear here automatically."
	else:
		search_summary_label.text = "%d nearby game%s found" % [
			_lan_servers.size(),
			"" if _lan_servers.size() == 1 else "s",
		]


func _on_lan_search_error(message: String) -> void:
	_set_status(message, true)
	search_summary_label.text = "Automatic search is unavailable. Join by IP still works."


func _on_save_failed(message: String) -> void:
	profile_saved_label.text = "Could not save"
	_set_status(message, true)


func _render_server_list() -> void:
	server_list.clear()
	join_selected_button.disabled = true
	if _lan_servers.is_empty():
		var empty_index := server_list.add_item("Searching for home LAN games...")
		server_list.set_item_disabled(empty_index, true)
		server_list.set_item_custom_fg_color(empty_index, COLOR_MUTED)
		return
	for entry_variant in _lan_servers:
		if not entry_variant is Dictionary:
			continue
		var entry := entry_variant as Dictionary
		var in_match := bool(entry.get("in_match", false))
		var state_text := "ROUND IN PROGRESS" if in_match else "LOBBY OPEN"
		var row_text := "%s   |   %d/%d players   |   Host: %s   |   %s" % [
			str(entry.get("server_name", "LAN Game")),
			int(entry.get("player_count", 0)),
			int(entry.get("max_players", 12)),
			str(entry.get("host_name", "Host")),
			state_text,
		]
		var index := server_list.add_item(row_text)
		server_list.set_item_metadata(index, entry.duplicate(true))
		server_list.set_item_disabled(index, in_match)
		server_list.set_item_custom_fg_color(index, COLOR_MUTED if in_match else COLOR_TEXT)


func _render_lobby_from_manager() -> void:
	if _network == null:
		return
	var players_variant: Variant = _network.get("players")
	var stats_variant: Variant = _network.get("network_stats")
	var server_variant: Variant = _network.get("server_info")
	var players_data: Dictionary = players_variant if players_variant is Dictionary else {}
	var stats_data: Dictionary = stats_variant if stats_variant is Dictionary else {}
	var server_data: Dictionary = server_variant if server_variant is Dictionary else {}
	_render_lobby(players_data, stats_data, server_data)


func _render_lobby(players_data: Dictionary, stats_data: Dictionary, server_data: Dictionary) -> void:
	var host := _is_local_host()
	var server_name := str(server_data.get("server_name", "LAN Paintball Lobby"))
	var host_name := str(server_data.get("host_name", "Host"))
	var host_ip := str(server_data.get("local_ip", "127.0.0.1"))
	var port := int(server_data.get("port", DEFAULT_GAME_PORT))
	var max_players := int(server_data.get("max_players", 12))
	var mode := _mode_display_name(_read_game_mode(server_data))
	var raw_map_name := str(server_data.get("map", "practice_arena"))
	var match_settings_variant: Variant = server_data.get("match_settings", {})
	if match_settings_variant is Dictionary:
		raw_map_name = str((match_settings_variant as Dictionary).get("map", raw_map_name))
	_current_map_id = _normalize_map_id(raw_map_name)
	var map_name := _map_display_name(_current_map_id)
	var this_pc_ip := "127.0.0.1"
	if _network != null and _network.has_method(&"get_primary_local_ipv4"):
		this_pc_ip = str(_network.call(&"get_primary_local_ipv4"))

	lobby_title_label.text = server_name
	lobby_role_label.text = "YOU ARE THE HOST" if host else "CONNECTED PLAYER"
	lobby_role_label.add_theme_color_override(&"font_color", COLOR_YELLOW if host else COLOR_GREEN)
	lobby_details_label.text = "Host: %s   |   Host address: %s:%d   |   This PC: %s\nMode: %s   |   Map: %s" % [
		host_name,
		host_ip,
		port,
		this_pc_ip,
		mode,
		map_name,
	]
	lobby_count_label.text = "PLAYERS  %d / %d" % [players_data.size(), max_players]
	lobby_list.clear()
	_selected_lobby_peer_id = 0
	var peer_ids: Array = players_data.keys()
	peer_ids.sort()
	for peer_id_variant in peer_ids:
		var peer_id := int(peer_id_variant)
		var profile_variant: Variant = players_data.get(peer_id_variant, {})
		var profile: Dictionary = profile_variant if profile_variant is Dictionary else {}
		var stats_variant: Variant = stats_data.get(peer_id_variant, {})
		var player_stats: Dictionary = stats_variant if stats_variant is Dictionary else {}
		var team_name := _normalize_team_name(str(profile.get(
			"team",
			profile.get("preferred_team", profile.get("team_preference", TEAM_AUTO))
		)))
		var host_marker := "HOST  " if peer_id == 1 else "      "
		var ready_text := "READY" if bool(profile.get("ready", true)) else "GETTING READY"
		var row := "%s%-13s   [%-4s]   Tags %2d   |   Tagged %2d   |   %s" % [
			host_marker,
			str(profile.get("name", "Player")),
			team_name,
			int(player_stats.get("tags", 0)),
			int(player_stats.get("times_tagged", 0)),
			ready_text,
		]
		var index := lobby_list.add_item(row)
		lobby_list.set_item_metadata(index, peer_id)
		var player_color := Color.from_string("#%s" % str(profile.get("color", "29b6f6")), COLOR_BLUE)
		if team_name == TEAM_RED:
			player_color = Color("ff7180")
		elif team_name == TEAM_BLUE:
			player_color = Color("65c7ff")
		lobby_list.set_item_custom_fg_color(index, player_color.lightened(0.18))
	_apply_match_settings_from_server(server_data, host, map_name)
	team_move_row.visible = host and _current_game_mode == MODE_TEAM
	selected_player_label.text = "Select a player to move"
	_set_team_move_buttons_enabled(false)
	start_match_button.visible = host
	start_match_button.disabled = not host or _busy
	lobby_hint_label.text = (
		"Everyone is here? Start Match opens the selected arena for all players."
		if host
		else "Waiting for the host to start. You can stay on this screen."
	)


func _apply_match_settings_from_server(server_data: Dictionary, host: bool, map_name: String) -> void:
	var settings: Dictionary = {}
	var settings_variant: Variant = server_data.get("match_settings", {})
	if settings_variant is Dictionary:
		settings = settings_variant as Dictionary
	_current_game_mode = _mode_display_name(_read_game_mode(server_data))
	var time_seconds := float(settings.get(
		"time_limit_seconds",
		server_data.get("time_limit_seconds", 480.0)
	))
	if settings.has("time_limit_minutes"):
		time_seconds = float(settings.get("time_limit_minutes", 8.0)) * 60.0
	var default_score := DEFAULT_FFA_SCORE_LIMIT if _current_game_mode == MODE_FFA else DEFAULT_TEAM_SCORE_LIMIT
	var score_limit := int(settings.get("score_limit", server_data.get("score_limit", default_score)))
	var respawn_delay := float(settings.get("respawn_delay", server_data.get("respawn_delay", 3.0)))
	var rounds := int(settings.get("round_count", server_data.get("round_count", 1)))
	var infinite_paintballs := bool(settings.get(
		"infinite_paintballs",
		server_data.get("infinite_paintballs", false)
	))
	var friendly_fire := bool(settings.get("friendly_fire", server_data.get("friendly_fire", false)))
	var spawn_invulnerability := bool(settings.get(
		"spawn_invulnerability",
		server_data.get("spawn_invulnerability", true)
	))
	_spawn_invulnerability_seconds = clampf(float(settings.get(
		"spawn_invulnerability_seconds",
		server_data.get("spawn_invulnerability_seconds", 2.0)
	)), 0.0, 10.0)

	_updating_match_controls = true
	mode_option.select(1 if _current_game_mode == MODE_FFA else 0)
	time_limit_spin.value = clampf(time_seconds / 60.0, 1.0, 30.0)
	score_limit_spin.value = float(clampi(score_limit, 1, 100))
	respawn_delay_spin.value = clampf(respawn_delay, 1.0, 15.0)
	round_count_spin.value = float(clampi(rounds, 1, 9))
	infinite_paintballs_check.button_pressed = infinite_paintballs
	friendly_fire_check.button_pressed = friendly_fire if _current_game_mode == MODE_TEAM else false
	spawn_invulnerability_check.button_pressed = spawn_invulnerability
	_updating_match_controls = false
	fixed_map_label.text = map_name
	host_settings_controls.visible = host
	client_settings_summary.visible = not host
	client_settings_summary.text = _format_settings_summary(
		time_seconds,
		score_limit,
		respawn_delay,
		rounds,
		infinite_paintballs,
		friendly_fire,
		spawn_invulnerability,
		map_name
	)
	_update_mode_dependent_controls()


func _format_settings_summary(
		time_seconds: float,
		score_limit: int,
		respawn_delay: float,
		rounds: int,
		infinite_paintballs: bool,
		friendly_fire: bool,
		spawn_invulnerability: bool,
		map_name: String
	) -> String:
	var paintballs_text := "Infinite paintballs" if infinite_paintballs else "Hopper and refills"
	var friendly_text := "On" if friendly_fire and _current_game_mode == MODE_TEAM else "Off"
	return (
		"%s\n\nTime: %d min    Score limit: %d\nRespawn: %.1f sec    Rounds: %d\n%s\nFriendly fire: %s\nSpawn protection: %s\nMap: %s"
		% [
			_current_game_mode,
			int(round(time_seconds / 60.0)),
			score_limit,
			respawn_delay,
			rounds,
			paintballs_text,
			friendly_text,
			("On (%.1f sec)" % _spawn_invulnerability_seconds) if spawn_invulnerability else "Off",
			map_name,
		]
	)


func _update_mode_dependent_controls() -> void:
	friendly_fire_check.disabled = _current_game_mode == MODE_FFA
	friendly_fire_check.tooltip_text = (
		"Friendly fire only applies to Team Paintball."
		if _current_game_mode == MODE_FFA
		else "Allow teammates to tag one another. Off is recommended for families."
	)
	team_move_row.visible = _is_local_host() and _current_game_mode == MODE_TEAM


func _read_game_mode(server_data: Dictionary) -> String:
	var settings_variant: Variant = server_data.get("match_settings", {})
	var raw_mode := str(server_data.get("game_mode", server_data.get("mode", MODE_TEAM)))
	if settings_variant is Dictionary:
		var settings := settings_variant as Dictionary
		raw_mode = str(settings.get("game_mode", settings.get("mode", raw_mode)))
	var normalized := raw_mode.to_lower().replace("_", "-")
	if normalized in ["ffa", "free-for-all", "free for all"] or normalized.contains("free"):
		return MODE_FFA
	return MODE_TEAM


func _mode_display_name(raw_mode: String) -> String:
	var normalized := raw_mode.to_lower()
	return MODE_FFA if normalized == "ffa" or normalized.contains("free") else MODE_TEAM


func _normalize_map_id(raw_map: String) -> String:
	var normalized := raw_map.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	return normalized if not normalized.is_empty() else "practice_arena"


func _map_display_name(map_id: String) -> String:
	return _normalize_map_id(map_id).replace("_", " ").capitalize()


func _normalize_team_name(raw_team: String) -> String:
	var normalized := raw_team.strip_edges().to_lower()
	if normalized == "red":
		return TEAM_RED
	if normalized == "blue":
		return TEAM_BLUE
	return TEAM_AUTO


func _is_local_host() -> bool:
	return _network != null and _network.has_method(&"is_host") and bool(_network.call(&"is_host"))


func _has_active_lobby() -> bool:
	if _network == null:
		return false
	var players_variant: Variant = _network.get("players")
	var server_variant: Variant = _network.get("server_info")
	return players_variant is Dictionary and not (players_variant as Dictionary).is_empty() \
		and server_variant is Dictionary and not (server_variant as Dictionary).is_empty()


func _set_busy(active: bool) -> void:
	_busy = active
	offline_button.disabled = active
	host_page_button.disabled = active
	find_page_button.disabled = active
	join_ip_button.disabled = active
	host_now_button.disabled = active
	refresh_button.disabled = active
	if active:
		join_selected_button.disabled = true
	start_match_button.disabled = active or not start_match_button.visible
	var settings_enabled := not active and _is_local_host()
	mode_option.disabled = not settings_enabled
	time_limit_spin.editable = settings_enabled
	score_limit_spin.editable = settings_enabled
	respawn_delay_spin.editable = settings_enabled
	round_count_spin.editable = settings_enabled
	infinite_paintballs_check.disabled = not settings_enabled
	spawn_invulnerability_check.disabled = not settings_enabled
	friendly_fire_check.disabled = not settings_enabled or _current_game_mode == MODE_FFA


func _set_status(message: String, is_error: bool = false) -> void:
	status_label.text = message
	status_label.add_theme_color_override(&"font_color", COLOR_ERROR if is_error else COLOR_TEXT)
	status_dot.color = COLOR_ERROR if is_error else COLOR_GREEN


func _read_string(source: Object, property_name: StringName, fallback: String) -> String:
	if source == null or not _has_property(source, property_name):
		return fallback
	return str(source.get(property_name))


func _read_int(source: Object, property_name: StringName, fallback: int) -> int:
	if source == null or not _has_property(source, property_name):
		return fallback
	return int(source.get(property_name))


func _has_property(source: Object, property_name: StringName) -> bool:
	for property in source.get_property_list():
		if StringName(property.get("name", "")) == property_name:
			return true
	return false


func _apply_visual_style() -> void:
	var menu_theme := Theme.new()
	menu_theme.default_font_size = 18
	theme = menu_theme
	profile_panel.add_theme_stylebox_override(&"panel", _make_panel_style(COLOR_PANEL, COLOR_BLUE))
	status_panel.add_theme_stylebox_override(&"panel", _make_panel_style(COLOR_PANEL_DARK, Color("315573")))
	for panel in [%MainCard, %HostCard, %FindCard, %LobbyCard, %ManualJoinCard, match_settings_panel]:
		(panel as PanelContainer).add_theme_stylebox_override(&"panel", _make_panel_style(COLOR_PANEL, Color("315c7d")))

	_style_button(offline_button, COLOR_PURPLE)
	_style_button(host_page_button, COLOR_GREEN)
	_style_button(find_page_button, COLOR_BLUE)
	_style_button(join_ip_button, COLOR_ORANGE)
	_style_button(quit_button, Color("3b5871"))
	_style_button(host_now_button, COLOR_GREEN)
	_style_button(host_back_button, Color("3b5871"))
	_style_button(refresh_button, COLOR_BLUE)
	_style_button(join_selected_button, COLOR_GREEN)
	_style_button(find_back_button, Color("3b5871"))
	_style_button(start_match_button, COLOR_ORANGE)
	_style_button(leave_lobby_button, Color("3b5871"))
	_style_compact_button(move_auto_button, Color("7f93a5"))
	_style_compact_button(move_red_button, Color("ff7180"))
	_style_compact_button(move_blue_button, Color("65c7ff"))
	_style_compact_button(mode_option, COLOR_BLUE)

	for edit in [
		player_name_edit,
		ip_edit,
		server_name_edit,
		max_players_spin.get_line_edit(),
		time_limit_spin.get_line_edit(),
		score_limit_spin.get_line_edit(),
		respawn_delay_spin.get_line_edit(),
		round_count_spin.get_line_edit(),
	]:
		_style_line_edit(edit as LineEdit)
	for list in [server_list, lobby_list]:
		_style_item_list(list as ItemList)


func _style_button(button: Button, color: Color) -> void:
	button.add_theme_font_size_override(&"font_size", 20)
	button.add_theme_color_override(&"font_color", Color("081421"))
	button.add_theme_color_override(&"font_hover_color", Color("06101b"))
	button.add_theme_color_override(&"font_pressed_color", COLOR_TEXT)
	button.add_theme_color_override(&"font_disabled_color", Color("8295a6"))
	button.add_theme_stylebox_override(&"normal", _make_button_style(color))
	button.add_theme_stylebox_override(&"hover", _make_button_style(color.lightened(0.14)))
	button.add_theme_stylebox_override(&"pressed", _make_button_style(color.darkened(0.32)))
	button.add_theme_stylebox_override(&"disabled", _make_button_style(Color("293e50")))
	var focus := _make_button_style(Color(0, 0, 0, 0))
	focus.border_width_left = 3
	focus.border_width_top = 3
	focus.border_width_right = 3
	focus.border_width_bottom = 3
	focus.border_color = COLOR_TEXT
	button.add_theme_stylebox_override(&"focus", focus)


func _style_compact_button(button: Button, color: Color) -> void:
	_style_button(button, color)
	button.add_theme_font_size_override(&"font_size", 14)
	for style_name in [&"normal", &"hover", &"pressed", &"disabled"]:
		var compact := button.get_theme_stylebox(style_name).duplicate() as StyleBoxFlat
		compact.content_margin_left = 9.0
		compact.content_margin_right = 9.0
		compact.content_margin_top = 6.0
		compact.content_margin_bottom = 6.0
		button.add_theme_stylebox_override(style_name, compact)


func _style_line_edit(edit: LineEdit) -> void:
	edit.add_theme_font_size_override(&"font_size", 20)
	edit.add_theme_color_override(&"font_color", COLOR_TEXT)
	edit.add_theme_color_override(&"font_placeholder_color", COLOR_MUTED.darkened(0.15))
	edit.add_theme_stylebox_override(&"normal", _make_input_style(Color("0b1a2c"), Color("416985")))
	edit.add_theme_stylebox_override(&"focus", _make_input_style(Color("10243a"), COLOR_BLUE))


func _style_item_list(list: ItemList) -> void:
	list.add_theme_font_size_override(&"font_size", 18)
	list.add_theme_color_override(&"font_color", COLOR_TEXT)
	list.add_theme_color_override(&"font_selected_color", Color("07131f"))
	list.add_theme_stylebox_override(&"panel", _make_input_style(Color("0a192a"), Color("315573")))
	list.add_theme_stylebox_override(&"selected", _make_input_style(COLOR_BLUE, COLOR_BLUE.lightened(0.15)))
	list.add_theme_stylebox_override(&"selected_focus", _make_input_style(COLOR_BLUE, COLOR_TEXT))


func _make_panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = border
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	return style


func _make_button_style(background: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.corner_radius_top_left = 11
	style.corner_radius_top_right = 11
	style.corner_radius_bottom_left = 11
	style.corner_radius_bottom_right = 11
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


func _make_input_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := _make_panel_style(background, border)
	style.corner_radius_top_left = 9
	style.corner_radius_top_right = 9
	style.corner_radius_bottom_left = 9
	style.corner_radius_bottom_right = 9
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style
