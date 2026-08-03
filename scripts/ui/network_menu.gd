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

const DEFAULT_GAME_PORT := 27840
const MAX_NAME_LENGTH := 18
const MODE_TEAM := PaintballMatchConfig.MODE_TEAM_DISPLAY
const MODE_FFA := PaintballMatchConfig.MODE_FFA_DISPLAY
const MODE_COLOR_CONTROL := PaintballMatchConfig.MODE_COLOR_CONTROL_DISPLAY
const MODE_LAST_TEAM_STANDING := PaintballMatchConfig.MODE_LAST_TEAM_STANDING_DISPLAY
const TEAM_AUTO := PaintballLobbyRoster.TEAM_AUTO
const TEAM_RED := PaintballLobbyRoster.TEAM_RED
const TEAM_BLUE := PaintballLobbyRoster.TEAM_BLUE
const COLOR_TEXT := PaintballUIStyle.COLOR_TEXT
const COLOR_MUTED := PaintballUIStyle.COLOR_MUTED
const COLOR_BLUE := PaintballUIStyle.COLOR_BLUE
const COLOR_GREEN := PaintballUIStyle.COLOR_GREEN
const COLOR_YELLOW := PaintballUIStyle.COLOR_YELLOW
const COLOR_ERROR := PaintballUIStyle.COLOR_ERROR

@onready var profile_panel: PanelContainer = %ProfilePanel
@onready var background_art: TextureRect = %BackgroundArt
@onready var safe_margin: MarginContainer = $SafeMargin
@onready var player_name_edit: LineEdit = %PlayerNameEdit
@onready var profile_saved_label: Label = %ProfileSavedLabel
@onready var stats_label: Label = %StatsLabel
@onready var portrait_preview: TextureRect = %PortraitPreview
@onready var choose_portrait_button: Button = %ChoosePortraitButton
@onready var clear_portrait_button: Button = %ClearPortraitButton
@onready var height_option: OptionButton = %HeightOption
@onready var portrait_file_dialog: FileDialog = %PortraitFileDialog

@onready var pages: Control = %Pages
@onready var main_page: Control = %MainPage
@onready var host_page: Control = %HostPage
@onready var find_page: Control = %FindPage
@onready var lobby_page: Control = %LobbyPage

@onready var walkthrough_map_option: OptionButton = %WalkthroughMapOption
@onready var walkthrough_button: Button = %WalkthroughButton
@onready var practice_bots_button: Button = %PracticeBotsButton
@onready var learn_to_play_button: Button = %LearnToPlayButton
@onready var host_page_button: Button = %HostPageButton
@onready var find_page_button: Button = %FindPageButton
@onready var ip_edit: LineEdit = %IpEdit
@onready var join_ip_button: Button = %JoinIpButton
@onready var settings_button: Button = %SettingsButton
@onready var connection_help_button: Button = %ConnectionHelpButton
@onready var quit_button: Button = %QuitButton
@onready var settings_panel: PaintballSettingsPanel = %SettingsPanel
@onready var connection_help_overlay: Control = %ConnectionHelpOverlay
@onready var connection_diagnostics_label: Label = %ConnectionDiagnosticsLabel
@onready var copy_address_button: Button = %CopyAddressButton
@onready var close_connection_help_button: Button = %CloseConnectionHelpButton
@onready var update_panel: PanelContainer = %UpdatePanel
@onready var update_heading_label: Label = %UpdateHeadingLabel
@onready var update_detail_label: Label = %UpdateDetailLabel
@onready var update_progress_bar: ProgressBar = %UpdateProgressBar
@onready var update_action_button: Button = %UpdateActionButton
@onready var update_release_button: Button = %UpdateReleaseButton
@onready var update_later_button: Button = %UpdateLaterButton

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
@onready var ready_status_label: Label = %ReadyStatusLabel
@onready var lobby_list: ItemList = %LobbyList
@onready var team_move_row: HBoxContainer = %TeamMoveRow
@onready var selected_player_label: Label = %SelectedPlayerLabel
@onready var move_auto_button: Button = %MoveAutoButton
@onready var move_red_button: Button = %MoveRedButton
@onready var move_blue_button: Button = %MoveBlueButton
@onready var shuffle_teams_button: Button = %ShuffleTeamsButton
@onready var match_settings_panel: PaintballMatchSettingsPanel = %MatchSettingsPanel
@onready var lobby_hint_label: Label = %LobbyHintLabel
@onready var start_match_button: Button = %StartMatchButton
@onready var ready_button: Button = %ReadyButton
@onready var leave_lobby_button: Button = %LeaveLobbyButton

@onready var status_panel: PanelContainer = %StatusPanel
@onready var status_dot: ColorRect = %StatusDot
@onready var status_label: Label = %StatusLabel

var _network: Node = null
var _save_data: Node = null
var _settings: Node = null
var _update_manager: Node = null
var _page: Page = Page.MAIN
var _lan_servers: Array = []
var _selected_lan_server_key: String = ""
var _busy: bool = false
var _selected_lobby_peer_id: int = 0
var _local_ready: bool = false
var _page_tween: Tween = null
var _update_dismissed: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_network = get_node_or_null("/root/NetworkManager")
	_save_data = get_node_or_null("/root/SaveDataManager")
	_settings = get_node_or_null("/root/SettingsManager")
	_update_manager = get_node_or_null("/root/UpdateManager")
	_connect_controls()
	_connect_services()
	_apply_visual_style()
	_load_saved_values()
	var ui_audio := get_node_or_null("/root/UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"register_control_tree", self)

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
	_refresh_update_ui()
	call_deferred(&"_play_entrance_animation")


func _process(_delta: float) -> void:
	if _update_manager == null or not update_panel.visible:
		return
	if str(_update_manager.get("state")) != "downloading":
		return
	var progress := float(_update_manager.call(&"get_download_progress"))
	update_progress_bar.indeterminate = progress < 0.0
	if progress >= 0.0:
		update_progress_bar.value = progress * 100.0


func _exit_tree() -> void:
	if _network != null and _network.has_method(&"stop_lan_search"):
		_network.call(&"stop_lan_search")


func _unhandled_input(event: InputEvent) -> void:
	if connection_help_overlay.visible:
		if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
			_close_connection_help()
			get_viewport().set_input_as_handled()
		return
	if settings_panel.is_open():
		return
	if not event.is_action_pressed(&"pause") and not event.is_action_pressed(&"ui_cancel"):
		return
	if _page == Page.HOST or _page == Page.FIND:
		_show_page(Page.MAIN)
		get_viewport().set_input_as_handled()


func _connect_controls() -> void:
	walkthrough_button.pressed.connect(_on_walkthrough_pressed)
	walkthrough_map_option.item_selected.connect(_on_walkthrough_map_selected)
	practice_bots_button.pressed.connect(_on_practice_bots_pressed)
	learn_to_play_button.pressed.connect(_on_learn_to_play_pressed)
	host_page_button.pressed.connect(_on_open_host_pressed)
	find_page_button.pressed.connect(_on_find_pressed)
	join_ip_button.pressed.connect(_on_join_ip_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	connection_help_button.pressed.connect(_open_connection_help)
	copy_address_button.pressed.connect(_copy_primary_address)
	close_connection_help_button.pressed.connect(_close_connection_help)
	settings_panel.closed.connect(_on_settings_closed)
	quit_button.pressed.connect(_on_quit_pressed)
	update_action_button.pressed.connect(_on_update_action_pressed)
	update_release_button.pressed.connect(_on_update_release_pressed)
	update_later_button.pressed.connect(_on_update_later_pressed)
	ip_edit.text_submitted.connect(_on_ip_submitted)
	ip_edit.text_changed.connect(_on_ip_text_changed)
	ip_edit.focus_exited.connect(_persist_direct_connect_address)
	player_name_edit.text_submitted.connect(_on_player_name_submitted)
	player_name_edit.focus_exited.connect(_persist_player_name)
	choose_portrait_button.pressed.connect(_on_choose_portrait_pressed)
	clear_portrait_button.pressed.connect(_on_clear_portrait_pressed)
	height_option.item_selected.connect(_on_height_selected)
	portrait_file_dialog.file_selected.connect(_on_portrait_file_selected)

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
	shuffle_teams_button.pressed.connect(_on_shuffle_teams_pressed)
	ready_button.pressed.connect(_on_ready_pressed)
	match_settings_panel.settings_requested.connect(_send_match_settings)
	match_settings_panel.mode_changed.connect(_on_match_mode_changed)


func _connect_services() -> void:
	_connect_optional_signal(_network, &"connection_status_changed", &"_on_connection_status_changed")
	_connect_optional_signal(_network, &"connection_error", &"_on_connection_error")
	_connect_optional_signal(_network, &"lobby_updated", &"_on_lobby_updated")
	_connect_optional_signal(_network, &"match_started", &"_on_match_started")
	_connect_optional_signal(_network, &"session_ended", &"_on_session_ended")
	_connect_optional_signal(_network, &"lan_servers_updated", &"_on_lan_servers_updated")
	_connect_optional_signal(_network, &"lan_search_error", &"_on_lan_search_error")
	_connect_optional_signal(_save_data, &"save_failed", &"_on_save_failed")
	_connect_optional_signal(_update_manager, &"state_changed", &"_on_update_state_changed")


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
	_populate_height_options()
	_select_height_cm(_read_int(
		_save_data,
		&"player_height_cm",
		PaintballFamilyProfile.DEFAULT_HEIGHT_CM
	))
	_refresh_portrait_preview()
	_refresh_local_stats()
	_populate_walkthrough_maps()


func _on_settings_pressed() -> void:
	settings_panel.open(settings_button)


func _on_learn_to_play_pressed() -> void:
	if _network != null and _network.has_method(&"leave_session"):
		_network.call(&"leave_session", false, "")
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_settings_closed() -> void:
	var quality_name := "Balanced"
	if _settings != null and _settings.has_method(&"get_graphics_quality_name"):
		quality_name = str(_settings.call(&"get_graphics_quality_name"))
	_set_status("Settings saved. New arenas will use the %s graphics profile." % quality_name)


func _open_connection_help() -> void:
	var addresses: Array[String] = []
	if _network != null and _network.has_method(&"get_local_ipv4_addresses"):
		for raw_address in _network.call(&"get_local_ipv4_addresses"):
			addresses.append(str(raw_address))
	var address_text := ", ".join(addresses) if not addresses.is_empty() else "No usable LAN IPv4 address found"
	var build_version := str(ProjectSettings.get_setting("application/config/version", "unknown"))
	var protocol := 0
	if _network != null and _network.has_method(&"get_build_version"):
		build_version = str(_network.call(&"get_build_version"))
	if _network != null and _network.has_method(&"get_network_protocol"):
		protocol = int(_network.call(&"get_network_protocol"))
	connection_diagnostics_label.text = (
		"THIS PC\nLAN address: %s\nBuild: %s    Network protocol: %d\n\n"
		+ "PORTS\nGame traffic: UDP 27840    Discovery: UDP 27841\n\n"
		+ "QUICK CHECK\n1. Put every PC on the same normal home Wi-Fi or Ethernet.\n"
		+ "2. Allow Paintball Party LAN on Private networks in Windows Firewall.\n"
		+ "3. Use exactly the same game ZIP on every PC.\n"
		+ "4. Avoid guest Wi-Fi, VPN adapters, and router client isolation."
	) % [address_text, build_version, protocol]
	copy_address_button.disabled = addresses.is_empty()
	connection_help_overlay.visible = true
	close_connection_help_button.grab_focus()


func _copy_primary_address() -> void:
	if _network == null or not _network.has_method(&"get_primary_local_ipv4"):
		return
	var address := str(_network.call(&"get_primary_local_ipv4"))
	DisplayServer.clipboard_set(address)
	copy_address_button.text = "COPIED: %s" % address
	_set_status("Host address copied. Paste it into Join by IP on another PC.")


func _close_connection_help() -> void:
	connection_help_overlay.visible = false
	copy_address_button.text = "COPY HOST ADDRESS"
	connection_help_button.grab_focus()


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
	_animate_page(_page_control(page))

	if page != Page.FIND and _network != null and _network.has_method(&"stop_lan_search"):
		_network.call(&"stop_lan_search")
	if page == Page.MAIN:
		_set_busy(false)
		_refresh_update_ui()
		call_deferred(&"_focus_main_page")
	elif page == Page.HOST:
		call_deferred(&"_focus_host_page")
	elif page == Page.FIND:
		call_deferred(&"_focus_find_page")
	elif page == Page.LOBBY:
		call_deferred(&"_focus_lobby_page")


func _focus_main_page() -> void:
	if is_instance_valid(host_page_button):
		host_page_button.grab_focus()


func _page_control(page: Page) -> Control:
	match page:
		Page.HOST:
			return host_page
		Page.FIND:
			return find_page
		Page.LOBBY:
			return lobby_page
		_:
			return main_page


func _animate_page(page_control: Control) -> void:
	if not is_inside_tree() or not is_instance_valid(page_control):
		return
	if _settings != null and bool(_settings.get("reduce_motion")):
		page_control.modulate = Color.WHITE
		return
	if _page_tween != null and _page_tween.is_valid():
		_page_tween.kill()
	page_control.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_page_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_page_tween.tween_property(page_control, ^"modulate:a", 1.0, 0.18)


func _play_entrance_animation() -> void:
	if not is_instance_valid(safe_margin) or not is_instance_valid(background_art):
		return
	if _settings != null and bool(_settings.get("reduce_motion")):
		safe_margin.modulate = Color.WHITE
		background_art.modulate = Color.WHITE
		return
	safe_margin.modulate = Color(1.0, 1.0, 1.0, 0.0)
	background_art.modulate = Color(0.72, 0.78, 0.9, 1.0)
	var entrance := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	entrance.tween_property(safe_margin, ^"modulate:a", 1.0, 0.38)
	entrance.tween_property(background_art, ^"modulate", Color.WHITE, 0.65)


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


func _populate_walkthrough_maps() -> void:
	walkthrough_map_option.clear()
	var preferred_map := PaintballMatchConfig.DEFAULT_MAP
	if _save_data != null and _save_data.has_method(&"get_host_match_settings"):
		var saved_settings := _save_data.call(&"get_host_match_settings") as Dictionary
		preferred_map = PaintballMatchConfig.normalize_map_id(
			saved_settings.get("map", preferred_map)
		)
	for map_id in PaintballMatchConfig.map_ids():
		walkthrough_map_option.add_item(PaintballMatchConfig.map_display_name(map_id))
		var item_index := walkthrough_map_option.item_count - 1
		walkthrough_map_option.set_item_metadata(item_index, map_id)
		if map_id == preferred_map:
			walkthrough_map_option.select(item_index)
	_refresh_walkthrough_copy()


func _on_walkthrough_map_selected(_index: int) -> void:
	_refresh_walkthrough_copy()


func _refresh_walkthrough_copy() -> void:
	var map_name := PaintballMatchConfig.map_display_name(_selected_walkthrough_map())
	walkthrough_button.tooltip_text = (
		"Open %s privately with no bots or time limit. Walk, jump, crouch, and explore."
		% map_name
	)
	practice_bots_button.tooltip_text = "Play a private Free-for-All against three Easy bots in %s." % map_name


func _selected_walkthrough_map() -> String:
	var selected := walkthrough_map_option.selected
	if selected < 0 or selected >= walkthrough_map_option.item_count:
		return PaintballMatchConfig.DEFAULT_MAP
	return PaintballMatchConfig.normalize_map_id(
		walkthrough_map_option.get_item_metadata(selected)
	)


func _on_walkthrough_pressed() -> void:
	var player_name := _persist_player_name()
	var map_id := _selected_walkthrough_map()
	var map_name := PaintballMatchConfig.map_display_name(map_id)
	_set_busy(true)
	_set_status("Opening %s for a private walkthrough..." % map_name)
	if _network == null or not _network.has_method(&"start_map_walkthrough"):
		_set_busy(false)
		_set_status("Map walkthroughs are unavailable in this build.", true)
		return
	var result := int(_network.call(&"start_map_walkthrough", player_name, map_id))
	if result != OK:
		_set_busy(false)
		_set_status("Could not open %s: %s" % [map_name, error_string(result)], true)


func _on_practice_bots_pressed() -> void:
	var player_name := _persist_player_name()
	var map_id := _selected_walkthrough_map()
	var map_name := PaintballMatchConfig.map_display_name(map_id)
	_set_busy(true)
	_set_status("Opening %s with three Easy bots..." % map_name)
	if _network == null or not _network.has_method(&"start_bot_practice"):
		_set_busy(false)
		_set_status("Bot practice is unavailable in this build.", true)
		return
	var result := int(_network.call(
		&"start_bot_practice",
		player_name,
		3,
		PaintballMatchConfig.BOT_DIFFICULTY_EASY,
		map_id
	))
	if result != OK:
		_set_busy(false)
		_set_status("Could not start private bot practice: %s" % error_string(result), true)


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
	var preferred_address := _normalized_direct_connect_address(ip_edit.text)
	_remember_direct_connect_address(preferred_address, false)
	_selected_lan_server_key = ""
	_lan_servers.clear()
	_render_server_list()
	search_summary_label.text = "Searching your subnet and checking the remembered host..."
	_set_status("Looking for nearby Paintball Party games...")
	if _network == null or not _network.has_method(&"start_lan_search"):
		_set_status("LAN search is unavailable. Join by IP is still available.", true)
		return
	var result := int(_network.call(&"start_lan_search", preferred_address))
	if result != OK:
		_set_status("LAN search could not start. Use Join by IP instead.", true)


func _on_join_ip_pressed() -> void:
	_join_address(ip_edit.text)


func _on_ip_submitted(_submitted_text: String) -> void:
	_on_join_ip_pressed()


func _on_ip_text_changed(raw_address: String) -> void:
	_remember_direct_connect_address(_normalized_direct_connect_address(raw_address), false)


func _persist_direct_connect_address() -> void:
	var address := _normalized_direct_connect_address(ip_edit.text)
	if address.is_empty():
		return
	ip_edit.text = address
	_remember_direct_connect_address(address, true)


func _remember_direct_connect_address(address: String, save_now: bool) -> void:
	if not _is_supported_ipv4(address):
		return
	if _save_data != null and _save_data.has_method(&"set_last_server_ip"):
		_save_data.call(&"set_last_server_ip", address, save_now)


func _join_address(raw_address: String) -> void:
	var address := _normalized_direct_connect_address(raw_address)
	if not _is_supported_ipv4(address):
		_set_status("Enter the host PC's IPv4 address, for example 192.168.1.25 or 192.168.1.25:27840.", true)
		ip_edit.grab_focus()
		ip_edit.select_all()
		return
	var player_name := _persist_player_name()
	ip_edit.text = address
	_remember_direct_connect_address(address, true)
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


func _normalized_direct_connect_address(raw_address: String) -> String:
	var address := raw_address.strip_edges()
	if address.to_lower() == "localhost":
		return "127.0.0.1"
	if address.count(":") == 1:
		var separator := address.rfind(":")
		var port_text := address.substr(separator + 1)
		if port_text.is_valid_int() and int(port_text) == DEFAULT_GAME_PORT:
			address = address.substr(0, separator)
	return address if _is_supported_ipv4(address) else ""


func _on_quit_pressed() -> void:
	_persist_player_name()
	_persist_direct_connect_address()
	if _update_manager != null:
		if _update_dismissed:
			_update_manager.call(&"defer_ready_update_for_session")
		if bool(_update_manager.call(&"request_application_exit")):
			return
	get_tree().quit()


func _on_update_action_pressed() -> void:
	if _update_manager == null:
		return
	var update_state := str(_update_manager.get("state"))
	if update_state == "ready":
		_update_manager.call(&"apply_ready_update")
	else:
		_update_dismissed = false
		_update_manager.call(&"check_for_updates", true)


func _on_update_release_pressed() -> void:
	if _update_manager != null:
		_update_manager.call(&"open_release_page")


func _on_update_later_pressed() -> void:
	_update_dismissed = true
	if _update_manager != null:
		_update_manager.call(&"defer_ready_update_for_session")
	update_panel.visible = false
	quit_button.text = "EXIT GAME"
	quit_button.tooltip_text = "Close Paintball Party LAN without installing the ready update."


func _on_update_state_changed(update_state: String, _message: String) -> void:
	if update_state in ["ready", "error"]:
		_update_dismissed = false
	_refresh_update_ui()


func _refresh_update_ui() -> void:
	if _update_manager == null:
		update_panel.visible = false
		return
	var update_state := str(_update_manager.get("state"))
	var message := str(_update_manager.get("status_message"))
	var next_version := str(_update_manager.get("available_version"))
	var should_show := update_state in ["downloading", "ready", "error"] and not _update_dismissed
	update_panel.visible = should_show
	quit_button.text = "EXIT & UPDATE" if update_state == "ready" and not _update_dismissed else "EXIT GAME"
	quit_button.tooltip_text = (
		"Install the verified update, then restart automatically."
		if update_state == "ready" and not _update_dismissed
		else "Close Paintball Party LAN."
	)
	if not should_show:
		return
	update_detail_label.text = message
	update_progress_bar.visible = update_state == "downloading"
	update_progress_bar.indeterminate = update_state == "downloading"
	update_action_button.visible = update_state != "downloading"
	update_release_button.visible = update_state in ["ready", "error"]
	update_later_button.text = "HIDE" if update_state == "downloading" else "LATER"
	match update_state:
		"downloading":
			update_heading_label.text = "AUTOMATIC UPDATE IN PROGRESS"
		"ready":
			update_heading_label.text = "VERSION %s IS READY" % next_version.to_upper()
			update_action_button.text = "RESTART & UPDATE"
			update_release_button.text = "VIEW NOTES"
		"error":
			update_heading_label.text = "AUTOMATIC UPDATE PAUSED"
			update_action_button.text = "TRY AGAIN"
			update_release_button.text = "VIEW DOWNLOADS"


func _on_player_name_submitted(_submitted_text: String) -> void:
	_persist_player_name()
	player_name_edit.release_focus()


func _on_choose_portrait_pressed() -> void:
	portrait_file_dialog.popup_centered_ratio(0.82)


func _on_portrait_file_selected(path: String) -> void:
	if _save_data == null or not _save_data.has_method(&"set_portrait_from_file"):
		_set_status("Portraits are unavailable in this build.", true)
		return
	if not bool(_save_data.call(&"set_portrait_from_file", path)):
		_set_status("That image could not be used. Choose a PNG, JPG, or WebP photo.", true)
		return
	_refresh_portrait_preview()
	profile_saved_label.text = "Saved on this PC"
	_set_status("Family portrait saved locally. It is shared only inside the active LAN game.")


func _on_clear_portrait_pressed() -> void:
	if _save_data != null and _save_data.has_method(&"clear_player_portrait"):
		_save_data.call(&"clear_player_portrait")
	_refresh_portrait_preview()
	profile_saved_label.text = "Saved on this PC"
	_set_status("Family portrait removed from this PC.")


func _populate_height_options() -> void:
	height_option.clear()
	for total_inches in range(
		PaintballFamilyProfile.min_height_inches(),
		PaintballFamilyProfile.max_height_inches() + 1
	):
		var height_cm := PaintballFamilyProfile.height_inches_to_cm(total_inches)
		height_option.add_item(PaintballFamilyProfile.format_height(height_cm))
		height_option.set_item_metadata(height_option.item_count - 1, height_cm)


func _select_height_cm(value: Variant) -> void:
	var target_inches := PaintballFamilyProfile.height_cm_to_inches(value)
	var index := target_inches - PaintballFamilyProfile.min_height_inches()
	height_option.select(clampi(index, 0, height_option.item_count - 1))


func _on_height_selected(index: int) -> void:
	if index < 0 or index >= height_option.item_count:
		return
	if _save_data != null and _save_data.has_method(&"set_player_height_cm"):
		_save_data.call(&"set_player_height_cm", int(height_option.get_item_metadata(index)), true)
		profile_saved_label.text = "Saved on this PC"


func _refresh_portrait_preview() -> void:
	var bytes := PackedByteArray()
	if _save_data != null and _save_data.has_method(&"get_portrait_bytes"):
		bytes = _save_data.call(&"get_portrait_bytes") as PackedByteArray
	portrait_preview.texture = PaintballFamilyProfile.portrait_texture(bytes)
	clear_portrait_button.disabled = portrait_preview.texture == null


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
		_selected_lan_server_key = ""
		join_selected_button.disabled = true
		return
	var metadata: Variant = server_list.get_item_metadata(index)
	if not metadata is Dictionary:
		_selected_lan_server_key = ""
		join_selected_button.disabled = true
		return
	var server := metadata as Dictionary
	_selected_lan_server_key = _lan_server_key(server)
	join_selected_button.disabled = not _is_lan_server_joinable(server)


func _on_server_item_activated(index: int) -> void:
	_on_server_item_selected(index)
	if not join_selected_button.disabled:
		_on_join_selected_pressed()


func _on_join_selected_pressed() -> void:
	var server := _selected_lan_server()
	if server.is_empty():
		_set_status("Choose a LAN game from the list first.", true)
		return
	if bool(server.get("in_match", false)):
		_set_status("That game has started. Please wait for its next lobby.", true)
		return
	if not _is_lan_server_joinable(server):
		_set_status("That game uses a different version. Update both PCs, then try again.", true)
		return
	_join_address(str(server.get("ip", "")))


func _selected_lan_server() -> Dictionary:
	var selected := server_list.get_selected_items()
	if not selected.is_empty():
		var metadata: Variant = server_list.get_item_metadata(selected[0])
		if metadata is Dictionary:
			var selected_server := metadata as Dictionary
			_selected_lan_server_key = _lan_server_key(selected_server)
			return selected_server
	if _selected_lan_server_key.is_empty():
		return {}
	for entry_variant in _lan_servers:
		if entry_variant is Dictionary:
			var entry := entry_variant as Dictionary
			if _lan_server_key(entry) == _selected_lan_server_key:
				return entry
	return {}


func _lan_server_key(server: Dictionary) -> String:
	var session_id := str(server.get("session_id", "")).strip_edges()
	if not session_id.is_empty():
		return session_id
	return "%s:%d" % [
		str(server.get("ip", "")).strip_edges(),
		int(server.get("port", DEFAULT_GAME_PORT)),
	]


func _is_lan_server_joinable(server: Dictionary) -> bool:
	if bool(server.get("in_match", false)):
		return false
	return int(server.get("protocol", -1)) == _local_network_protocol()


func _local_network_protocol() -> int:
	return int(_network.call(&"get_network_protocol")) \
		if _network != null and _network.has_method(&"get_network_protocol") else 7


func _send_match_settings(settings: Dictionary) -> bool:
	if not _is_local_host():
		return false
	if _network == null or not _network.has_method(&"update_match_settings"):
		_set_status("Match rules are waiting for the Phase 3 match service.", true)
		return false
	var accepted: Variant = _network.call(&"update_match_settings", settings)
	if accepted is bool and not bool(accepted):
		_set_status("The host could not apply those match settings.", true)
		return false
	else:
		_set_status("Match settings updated for everyone in the lobby.")
	return true


func _on_match_mode_changed(display_name: String) -> void:
	team_move_row.visible = _is_local_host() and display_name != MODE_FFA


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
	if not _is_local_host() or match_settings_panel.current_mode == MODE_FFA:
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


func _on_shuffle_teams_pressed() -> void:
	if not _is_local_host() or _network == null or not _network.has_method(&"shuffle_teams"):
		return
	if bool(_network.call(&"shuffle_teams")):
		_set_status("Teams shuffled and balanced. Players should confirm Ready again.")
	else:
		_set_status("Teams can only be shuffled in Team Paintball with at least two players.", true)


func _on_ready_pressed() -> void:
	if _network == null or not _network.has_method(&"set_local_ready"):
		_set_status("Ready status is unavailable in this build.", true)
		return
	ready_button.disabled = true
	if not bool(_network.call(&"set_local_ready", not _local_ready)):
		ready_button.disabled = false
		_set_status("Ready status can only change while everyone is in the lobby.", true)


func _on_start_match_pressed() -> void:
	if _network == null or not _network.has_method(&"start_match"):
		_set_status("Starting the match is unavailable in this build.", true)
		return
	if _is_local_host():
		match_settings_panel.stop_pending_update()
		if not _send_match_settings(match_settings_panel.build_settings()):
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
		_selected_lan_server_key = ""
		var empty_index := server_list.add_item("Searching for home LAN games...")
		server_list.set_item_disabled(empty_index, true)
		server_list.set_item_custom_fg_color(empty_index, COLOR_MUTED)
		return
	for entry_variant in _lan_servers:
		if not entry_variant is Dictionary:
			continue
		var entry := entry_variant as Dictionary
		var in_match := bool(entry.get("in_match", false))
		var compatible := int(entry.get("protocol", -1)) == _local_network_protocol()
		var joinable := not in_match and compatible
		var state_text := "UPDATE NEEDED" if not compatible else ("ROUND IN PROGRESS" if in_match else "LOBBY OPEN")
		var bot_count := maxi(0, int(entry.get("bot_count", 0)))
		var bot_text := " + %d bots" % bot_count if bot_count > 0 else ""
		var row_text := "%s   |   %d/%d players%s   |   Host: %s   |   %s" % [
			str(entry.get("server_name", "LAN Game")),
			int(entry.get("player_count", 0)),
			int(entry.get("max_players", 12)),
			bot_text,
			str(entry.get("host_name", "Host")),
			state_text,
		]
		var index := server_list.add_item(row_text)
		server_list.set_item_metadata(index, entry.duplicate(true))
		server_list.set_item_disabled(index, not joinable)
		server_list.set_item_custom_fg_color(index, COLOR_MUTED if not joinable else COLOR_TEXT)
		if joinable and _lan_server_key(entry) == _selected_lan_server_key:
			server_list.select(index)
			join_selected_button.disabled = false
	if server_list.get_selected_items().is_empty():
		_selected_lan_server_key = ""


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
	var build_version := str(server_data.get("build_version", "unknown"))
	var mode := PaintballMatchConfig.mode_display_name(_read_game_mode(server_data))
	var raw_map_name := str(server_data.get("map", PaintballMatchConfig.DEFAULT_MAP))
	var match_settings_variant: Variant = server_data.get("match_settings", {})
	if match_settings_variant is Dictionary:
		raw_map_name = str((match_settings_variant as Dictionary).get("map", raw_map_name))
	var map_id := PaintballMatchConfig.normalize_map_id(raw_map_name)
	var map_name := PaintballMatchConfig.map_display_name(map_id)
	var this_pc_ip := "127.0.0.1"
	if _network != null and _network.has_method(&"get_primary_local_ipv4"):
		this_pc_ip = str(_network.call(&"get_primary_local_ipv4"))

	lobby_title_label.text = server_name
	lobby_role_label.text = "YOU ARE THE HOST" if host else "CONNECTED PLAYER"
	lobby_role_label.add_theme_color_override(&"font_color", COLOR_YELLOW if host else COLOR_GREEN)
	lobby_details_label.text = "Host: %s   |   Host address: %s:%d   |   This PC: %s   |   Build: %s\nMode: %s   |   Map: %s" % [
		host_name,
		host_ip,
		port,
		this_pc_ip,
		build_version,
		mode,
		map_name,
	]
	var human_count := PaintballLobbyRoster.human_count(players_data)
	var bot_count := PaintballLobbyRoster.bot_count(players_data)
	var ready_count := PaintballLobbyRoster.ready_human_count(players_data)
	lobby_count_label.text = "PLAYERS %d/%d%s" % [
		players_data.size(),
		max_players,
		("  •  %d BOTS" % bot_count) if bot_count > 0 else "",
	]
	ready_status_label.text = "READY %d/%d" % [ready_count, human_count]
	ready_status_label.add_theme_color_override(
		&"font_color",
		COLOR_GREEN if ready_count == human_count else COLOR_YELLOW
	)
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
		var is_bot := PaintballLobbyRoster.is_bot_profile(profile)
		var host_marker := "HOST  " if peer_id == 1 else ("BOT   " if is_bot else "      ")
		var ready_text := "READY" if bool(profile.get("ready", false)) else "GETTING READY"
		var height_text := PaintballFamilyProfile.format_height(
			profile.get("height_cm", PaintballFamilyProfile.DEFAULT_HEIGHT_CM)
		)
		var row := "%s%-12s  [%-4s]  %5s   |   Tags %2d   |   %s" % [
			host_marker,
			str(profile.get("name", "Player")),
			team_name,
			height_text,
			int(player_stats.get("tags", 0)),
			ready_text,
		]
		var index := lobby_list.add_item(row)
		lobby_list.set_item_metadata(index, peer_id)
		var portrait := PaintballFamilyProfile.portrait_texture(
			PaintballFamilyProfile.sanitize_portrait_bytes(profile.get("portrait_png", PackedByteArray()))
		)
		if portrait != null:
			lobby_list.set_item_icon(index, portrait)
		var player_color := Color.from_string("#%s" % str(profile.get("color", "29b6f6")), COLOR_BLUE)
		if team_name == TEAM_RED:
			player_color = Color("ff7180")
		elif team_name == TEAM_BLUE:
			player_color = Color("65c7ff")
		lobby_list.set_item_custom_fg_color(index, player_color.lightened(0.18))
	match_settings_panel.apply_server_settings(server_data, host, map_name)
	team_move_row.visible = host and match_settings_panel.current_mode != MODE_FFA
	shuffle_teams_button.disabled = not host or players_data.size() < 2
	selected_player_label.text = "Select a player to move"
	_set_team_move_buttons_enabled(false)
	var local_peer_id := int(_network.call(&"get_local_peer_id")) if _network != null else 1
	var local_profile := players_data.get(local_peer_id, {}) as Dictionary
	_local_ready = bool(local_profile.get("ready", false))
	ready_button.disabled = _busy
	ready_button.text = "READY - SET" if _local_ready else "I'M READY"
	ready_button.tooltip_text = "Choose again to mark yourself as getting ready." if _local_ready else "Tell the host you are ready to start."
	start_match_button.visible = host
	var all_ready := PaintballLobbyRoster.all_humans_ready(players_data)
	start_match_button.disabled = not host or _busy or not all_ready
	start_match_button.text = "START MATCH" if all_ready else "WAITING FOR %d" % (human_count - ready_count)
	lobby_hint_label.text = (
		("Everyone is ready. Start Match opens the selected arena for all players."
		if all_ready else "Waiting for %d player%s to choose Ready." % [human_count - ready_count, "" if human_count - ready_count == 1 else "s"])
		if host
		else ("Ready confirmed. Waiting for the host to start." if _local_ready else "Choose I'M READY when your controls and profile are set.")
	)


func _read_game_mode(server_data: Dictionary) -> String:
	var settings_variant: Variant = server_data.get("match_settings", {})
	var raw_mode := str(server_data.get("game_mode", server_data.get("mode", MODE_TEAM)))
	if settings_variant is Dictionary:
		var settings := settings_variant as Dictionary
		raw_mode = str(settings.get("game_mode", settings.get("mode", raw_mode)))
	return PaintballMatchConfig.mode_display_name(raw_mode)


func _normalize_team_name(raw_team: String) -> String:
	var normalized := PaintballLobbyRoster.sanitize_team(raw_team)
	return normalized if normalized in [TEAM_RED, TEAM_BLUE] else TEAM_AUTO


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
	walkthrough_map_option.disabled = active
	walkthrough_button.disabled = active
	practice_bots_button.disabled = active
	host_page_button.disabled = active
	find_page_button.disabled = active
	join_ip_button.disabled = active
	host_now_button.disabled = active
	refresh_button.disabled = active
	if active:
		join_selected_button.disabled = true
	ready_button.disabled = active
	shuffle_teams_button.disabled = active or not _is_local_host()
	start_match_button.disabled = active or not start_match_button.visible
	match_settings_panel.set_host_enabled(not active and _is_local_host())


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
	PaintballUIStyle.apply_network_menu(self)
