extends SceneTree

const SettingsScript := preload("res://autoload/settings_manager.gd")
const SettingsPanelScene := preload("res://scenes/ui/settings_panel.tscn")
const PracticeHUDScene := preload("res://scenes/ui/practice_hud.tscn")
const NetworkHUDScene := preload("res://scenes/ui/network_hud.tscn")

var _failures: int = 0
var _original_bindings: Dictionary = {}


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Settings] Starting persistence, binding, and accessibility checks")
	_backup_bindings()
	var test_path := "user://settings_accessibility_test.cfg"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	var manager := SettingsScript.new()
	manager.settings_path = test_path
	root.add_child(manager)
	await process_frame
	manager.reset_to_defaults()
	_check(_has_joy_button(&"jump", JOY_BUTTON_A) and _has_joy_button(&"crouch", JOY_BUTTON_B), "Standard controller jump and crouch bindings are installed")
	_check(_has_joy_axis(&"fire", JOY_AXIS_TRIGGER_RIGHT, 1.0) and _has_joy_axis(&"aim", JOY_AXIS_TRIGGER_LEFT, 1.0), "Controller triggers launch and aim")
	_check(InputMap.has_action(&"look_left") and InputMap.has_action(&"look_right"), "Right-stick look actions are available")
	var controller_event := InputEventJoypadButton.new()
	controller_event.button_index = JOY_BUTTON_A
	controller_event.pressed = true
	manager.call(&"_input", controller_event)
	_check(manager.is_controller_active(), "Controller input switches prompt mode")
	var keyboard_event := InputEventKey.new()
	keyboard_event.physical_keycode = KEY_W
	keyboard_event.pressed = true
	manager.call(&"_input", keyboard_event)
	_check(not manager.is_controller_active(), "Keyboard input restores keyboard-and-mouse prompts")

	_check(PaintballGraphicsProfile.quality_order().size() == 4, "Graphics ladder exposes four explicit profiles")
	_check(PaintballGraphicsProfile.quality_name(PaintballGraphicsProfile.VERY_LOW) == "Very Low", "Very Low profile has a family-facing name")
	_check(manager.get_rebindable_actions().has(&"crouch"), "Crouch is safely rebindable")
	_check(not manager.get_rebindable_actions().has(&"pause"), "Escape pause remains protected from rebinding")

	var legacy_path := "user://settings_accessibility_legacy.cfg"
	var legacy_config := ConfigFile.new()
	legacy_config.set_value("controls", "toggle_crouch", false)
	_check(legacy_config.save(legacy_path) == OK, "Legacy hold-crouch fixture saves")
	var migrated := SettingsScript.new()
	migrated.settings_path = legacy_path
	root.add_child(migrated)
	await process_frame
	_check(migrated.toggle_crouch, "Existing installs migrate once to press-to-toggle crouch")
	migrated.queue_free()
	await process_frame

	var f_key := InputEventKey.new()
	f_key.physical_keycode = KEY_F
	var rebind_error := manager.rebind_action(&"reload", f_key)
	_check(rebind_error.is_empty(), "A free keyboard key can be assigned")
	var conflict_error := manager.rebind_action(&"jump", f_key)
	_check(not conflict_error.is_empty(), "Duplicate key bindings are rejected")
	var escape_key := InputEventKey.new()
	escape_key.physical_keycode = KEY_ESCAPE
	_check(not manager.rebind_action(&"jump", escape_key).is_empty(), "Escape remains reserved for pause/back")
	var v_key := InputEventKey.new()
	v_key.physical_keycode = KEY_V
	_check(manager.rebind_action(&"crouch", v_key).is_empty(), "A secondary-default action can be deliberately rebound")

	manager.mouse_sensitivity = 0.0041
	manager.controller_sensitivity = 3.1
	manager.controller_deadzone = 0.24
	manager.controller_aim_assist = 0.7
	manager.master_volume = 0.42
	manager.music_volume = 0.23
	manager.graphics_quality = PaintballGraphicsProfile.VERY_LOW
	manager.toggle_crouch = true
	manager.reduce_motion = true
	manager.high_contrast_hud = true
	manager.larger_hud_text = true
	manager.crosshair_scale = 1.35
	_check(manager.save_settings() == OK, "Settings and bindings save successfully")
	manager.queue_free()
	await process_frame

	var restored := SettingsScript.new()
	restored.settings_path = test_path
	root.add_child(restored)
	await process_frame
	_check(is_equal_approx(restored.mouse_sensitivity, 0.0041), "Mouse sensitivity persists")
	_check(is_equal_approx(restored.controller_sensitivity, 3.1) and is_equal_approx(restored.controller_deadzone, 0.24), "Controller look and deadzone settings persist")
	_check(is_equal_approx(InputMap.action_get_deadzone(&"look_left"), 0.24) and is_equal_approx(InputMap.action_get_deadzone(&"move_left"), 0.24), "Saved deadzone applies to both controller sticks")
	_check(is_equal_approx(restored.controller_aim_assist, 0.7), "Controller aim-assistance strength persists")
	_check(is_equal_approx(restored.master_volume, 0.42), "Audio volume persists")
	_check(is_equal_approx(restored.music_volume, 0.23), "Independent music volume persists")
	_check(restored.graphics_quality == PaintballGraphicsProfile.VERY_LOW, "Very Low graphics selection persists without changing legacy IDs")
	_check(restored.toggle_crouch and restored.reduce_motion, "Comfort controls persist")
	_check(restored.high_contrast_hud and restored.larger_hud_text, "HUD accessibility options persist")
	_check(is_equal_approx(restored.crosshair_scale, 1.35), "Crosshair scale persists")
	_check(restored.get_binding_text(&"reload").contains("F"), "Custom key binding reloads")
	_check(_key_event_count(&"crouch") == 1 and _has_joy_button(&"crouch", JOY_BUTTON_B), "A deliberate crouch rebind preserves the standard controller button")
	restored.reset_to_defaults()
	_check(restored.graphics_quality == PaintballGraphicsProfile.BALANCED and restored.toggle_crouch, "Reset Defaults restores press-to-toggle crouch and graphics preferences")
	_check(_key_event_count(&"crouch") == 2 and _has_joy_button(&"crouch", JOY_BUTTON_B), "Reset Defaults restores both crouch keys and the controller button")
	restored.queue_free()
	await process_frame
	_restore_bindings()
	var global_settings := root.get_node("SettingsManager")
	var previous_toggle := bool(global_settings.get("toggle_crouch"))
	global_settings.set("toggle_crouch", true)
	var toggle_player := preload("res://scenes/player/player.tscn").instantiate() as PaintballPlayer
	root.add_child(toggle_player)
	await process_frame
	Input.action_press(&"crouch")
	await physics_frame
	Input.action_release(&"crouch")
	await physics_frame
	var remained_crouched := toggle_player.is_crouching
	Input.action_press(&"crouch")
	await physics_frame
	Input.action_release(&"crouch")
	await physics_frame
	_check(remained_crouched and not toggle_player.is_crouching, "Toggle crouch stays down until the next crouch press")
	global_settings.set("toggle_crouch", previous_toggle)
	toggle_player.queue_free()
	await process_frame

	var panel := SettingsPanelScene.instantiate() as PaintballSettingsPanel
	root.add_child(panel)
	await process_frame
	panel.open()
	_check(panel.visible and panel.is_open(), "Reusable settings overlay opens")
	var tab_matches := panel.find_children("*", "TabContainer", true, false)
	var tabs := tab_matches[0] as TabContainer if not tab_matches.is_empty() else null
	_check(tabs != null and tabs.get_tab_count() == 5, "Settings overlay includes dedicated controller and update tabs")
	_check(_has_label_text(panel, "ALWAYS FULLSCREEN"), "Display settings communicate the always-fullscreen product rule")
	_check(_has_label_text(panel, "Music Volume"), "Audio settings expose an independent music control")
	_check(_has_label_text(panel, "Installed Version"), "Settings visibly report the installed game version")
	_check(_has_button_text(panel, "CHECK NOW"), "Settings provide an explicit update check")
	_check(_has_button_text(panel, "VIEW RELEASES"), "Settings provide direct access to release notes and downloads")
	_check(not _has_option_item(panel, "Windowed"), "Settings cannot switch the game back to a window")
	var next_tab_event := InputEventAction.new()
	next_tab_event.action = &"settings_tab_right"
	next_tab_event.pressed = true
	panel.call(&"_unhandled_input", next_tab_event)
	_check(tabs != null and tabs.current_tab == 1, "Controller shoulder input cycles settings tabs")
	var controller_back_event := InputEventAction.new()
	controller_back_event.action = &"ui_cancel"
	controller_back_event.pressed = true
	panel.call(&"_unhandled_input", controller_back_event)
	_check(not panel.visible, "Controller B closes the settings overlay cleanly")
	panel.queue_free()
	await process_frame

	var practice_hud := PracticeHUDScene.instantiate() as PracticeHUD
	root.add_child(practice_hud)
	await process_frame
	practice_hud.call(&"_toggle_pause")
	var practice_panel := practice_hud.get_node("Root/SettingsPanel") as PaintballSettingsPanel
	practice_panel.open()
	_check(paused and practice_panel.is_open(), "Offline settings remain open over a paused practice match")
	practice_panel.close()
	_check(paused, "Closing offline settings returns to the still-paused practice menu")
	practice_hud.call(&"_resume_game")
	practice_hud.queue_free()
	await process_frame

	var network_hud := NetworkHUDScene.instantiate() as NetworkHUD
	root.add_child(network_hud)
	await process_frame
	network_hud.call(&"_open_local_menu")
	var network_panel := network_hud.get_node("Root/SettingsPanel") as PaintballSettingsPanel
	network_panel.open()
	_check(not paused and network_panel.is_open(), "LAN settings never pause the listen server")
	network_panel.close()
	_check(bool(network_hud.get("_menu_open")), "Closing LAN settings returns to the local pause menu")
	network_hud.call(&"_close_local_menu")
	network_hud.queue_free()
	var ui_audio := root.get_node_or_null("UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"stop_for_tests")
	FriendlyAudio.release_cached_streams_for_tests()
	await create_timer(0.15).timeout
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	if _failures == 0:
		print("[Settings] All settings and accessibility checks passed")
		quit(0)
	else:
		printerr("[Settings] %d check(s) failed" % _failures)
		quit(1)


func _backup_bindings() -> void:
	for action in InputMap.get_actions():
		_original_bindings[action] = InputMap.action_get_events(action).duplicate(true)


func _restore_bindings() -> void:
	for action_variant in _original_bindings:
		var action := StringName(action_variant)
		InputMap.action_erase_events(action)
		for event in _original_bindings[action]:
			InputMap.action_add_event(action, event)


func _key_event_count(action: StringName) -> int:
	var count := 0
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			count += 1
	return count


func _has_joy_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func _has_joy_axis(action: StringName, axis: JoyAxis, direction: float) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if motion.axis == axis and is_equal_approx(signf(motion.axis_value), signf(direction)):
				return true
	return false


func _has_label_text(parent: Node, expected: String) -> bool:
	for child in parent.find_children("*", "Label", true, false):
		if str((child as Label).text) == expected:
			return true
	return false


func _has_button_text(parent: Node, expected: String) -> bool:
	for child in parent.find_children("*", "Button", true, false):
		if str((child as Button).text) == expected:
			return true
	return false


func _has_option_item(parent: Node, expected: String) -> bool:
	for child in parent.find_children("*", "OptionButton", true, false):
		var option := child as OptionButton
		for index in option.item_count:
			if option.get_item_text(index) == expected:
				return true
	return false


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: %s" % description)
	else:
		_failures += 1
		printerr("  FAIL: %s" % description)
