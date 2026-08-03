extends SceneTree
## Guards the 720p opening-menu hierarchy so the editable local profile never
## reads as though it sits behind the LAN action pages.

const MENU_SCENE: PackedScene = preload("res://scenes/menus/network_menu.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Menu] Starting opening hierarchy checks")
	var menu := MENU_SCENE.instantiate()
	root.add_child(menu)
	for frame in 3:
		await process_frame

	var profile := menu.get_node("%ProfilePanel") as PanelContainer
	var pages := menu.get_node("%Pages") as Control
	var main_card := menu.get_node("%MainCard") as PanelContainer
	var main_footer := menu.get_node("SafeMargin/Layout/Pages/MainPage/MainCard/Margin/VBox/Footer") as HBoxContainer
	var status_panel := menu.get_node("%StatusPanel") as PanelContainer
	var settings_panel := menu.get_node("SettingsPanel") as Control
	var name_edit := menu.get_node("%PlayerNameEdit") as LineEdit
	var name_label := menu.get_node("SafeMargin/Layout/ProfilePanel/Margin/VBox/NameRow/NameLabel") as Label
	_check(profile.visible, "Player profile is visible on the opening page")
	_check(profile.z_index > pages.z_index, "Player profile renders in front of LAN page shadows")
	_check(settings_panel.z_index > profile.z_index, "Settings overlay renders above the player profile and every menu page")
	_check(profile.get_global_rect().end.y <= pages.get_global_rect().position.y, "Player profile and LAN pages do not overlap at 720p")
	_check(absf(profile.size.x - main_card.size.x) <= 1.0, "Player profile and main actions share one clean left edge and width")
	_check(main_footer.get_global_rect().end.y <= main_card.get_global_rect().end.y, "Main navigation stays inside its card at 720p")
	_check(main_card.get_global_rect().end.y <= status_panel.get_global_rect().position.y, "Status messages never cover the main navigation")
	_check(absf(status_panel.size.x - main_card.size.x) <= 1.0, "Status messages align with the main action column")
	_check(name_edit.size.x >= 280.0 and name_edit.size.y >= 40.0, "Player name remains a prominent editable field")
	_check(name_label.text.contains("YOUR PLAYER"), "Player profile clearly identifies whose name is being edited")

	menu.call(&"_show_page", 2)
	await process_frame
	_check(profile.visible and (menu.get_node("%FindPage") as Control).visible, "Player profile remains foregrounded while finding LAN games")
	_check_lan_selection_survives_discovery_refresh(menu)
	root.remove_child(menu)
	menu.free()
	_finish()


func _check_lan_selection_survives_discovery_refresh(menu: Control) -> void:
	var server_list := menu.get_node("%ServerList") as ItemList
	var join_button := menu.get_node("%JoinSelectedButton") as Button
	var discovered_server := {
		"session_id": "stable-test-session",
		"ip": "192.168.1.20",
		"port": 27840,
		"protocol": 7,
		"server_name": "Family Game",
		"host_name": "Alex",
		"player_count": 1,
		"max_players": 8,
		"in_match": false,
	}
	menu.call(&"_on_lan_servers_updated", [discovered_server])
	server_list.select(0)
	menu.call(&"_on_server_item_selected", 0)
	_check(not join_button.disabled, "Selecting an open LAN game enables Join Selected")

	var refreshed_server := discovered_server.duplicate(true)
	refreshed_server["player_count"] = 2
	menu.call(&"_on_lan_servers_updated", [refreshed_server])
	var selected_after_refresh := server_list.get_selected_items()
	_check(selected_after_refresh.size() == 1 and selected_after_refresh[0] == 0, "Discovery refresh preserves the selected LAN session")
	_check(not join_button.disabled, "Discovery refresh keeps the selected LAN game joinable")
	var resolved: Dictionary = menu.call(&"_selected_lan_server")
	_check(str(resolved.get("session_id", "")) == "stable-test-session", "Join resolves the selected session after a refresh")

	menu.call(&"_on_lan_servers_updated", [])
	_check(server_list.get_selected_items().is_empty() and join_button.disabled, "A vanished LAN game clears the selection safely")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
		return
	_failures.append(description)
	push_error(description)


func _finish() -> void:
	if _failures.is_empty():
		print("[Menu] Opening hierarchy checks passed")
		quit(0)
		return
	push_error("[Menu] %d opening hierarchy check(s) failed" % _failures.size())
	quit(1)
