class_name PaintballSettingsPanel
extends Control
## Reusable settings overlay for the front end and both pause menus.

signal closed

const COLOR_BG := Color("020710e6")
const COLOR_TEXT := PaintballUIStyle.COLOR_TEXT
const COLOR_MUTED := PaintballUIStyle.COLOR_MUTED
const COLOR_BLUE := PaintballUIStyle.COLOR_BLUE
const COLOR_GREEN := PaintballUIStyle.COLOR_GREEN
const COLOR_YELLOW := PaintballUIStyle.COLOR_YELLOW
const COLOR_SURFACE := Color("0b1827f2")
const COLOR_SURFACE_RAISED := Color("102235e8")
const COLOR_LINE := Color("496b8970")

var _settings: Node = null
var _update_manager: Node = null
var _return_focus: Control = null
var _awaiting_action: StringName = &""
var _binding_buttons: Dictionary = {}
var _syncing: bool = false

var _tab_container: TabContainer
var _graphics_option: OptionButton
var _vsync_check: CheckButton
var _master_slider: HSlider
var _master_value: Label
var _music_slider: HSlider
var _music_value: Label
var _effects_slider: HSlider
var _effects_value: Label
var _sensitivity_slider: HSlider
var _sensitivity_value: Label
var _controller_sensitivity_slider: HSlider
var _controller_sensitivity_value: Label
var _controller_deadzone_slider: HSlider
var _controller_deadzone_value: Label
var _aim_assist_slider: HSlider
var _aim_assist_value: Label
var _invert_check: CheckButton
var _toggle_crouch_check: CheckButton
var _reduce_motion_check: CheckButton
var _contrast_check: CheckButton
var _large_text_check: CheckButton
var _crosshair_slider: HSlider
var _crosshair_value: Label
var _update_version_label: Label
var _update_auto_install_check: CheckButton
var _update_status_label: Label
var _update_progress: ProgressBar
var _update_check_button: Button
var _update_install_button: Button
var _update_release_button: Button
var _status_label: Label
var _done_button: Button
var _reset_dialog: ConfirmationDialog


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = get_node_or_null("/root/SettingsManager")
	_update_manager = get_node_or_null("/root/UpdateManager")
	_build_interface()
	if _update_manager != null and _update_manager.has_signal(&"state_changed"):
		_update_manager.connect(&"state_changed", _on_update_state_changed)
	var ui_audio := get_node_or_null("/root/UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"register_control_tree", self)
	hide()


func open(return_focus: Control = null) -> void:
	_return_focus = return_focus
	_awaiting_action = &""
	visible = true
	_sync_from_settings()
	_refresh_update_controls()
	_status("Changes save on this PC. Graphics quality applies when the next arena loads.")
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tab_container.current_tab = 0
	_done_button.grab_focus()


func close() -> void:
	if not visible:
		return
	_awaiting_action = &""
	if _settings != null:
		_settings.call(&"apply_all")
		_settings.call(&"save_settings")
	visible = false
	if is_instance_valid(_return_focus):
		_return_focus.grab_focus()
	closed.emit()


func is_open() -> bool:
	return visible


func _process(_delta: float) -> void:
	if visible and _update_manager != null and str(_update_manager.get("state")) == "downloading":
		_refresh_update_progress()


func _input(event: InputEvent) -> void:
	if not visible or _awaiting_action == &"":
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
			_cancel_binding()
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton:
		if not (event as InputEventMouseButton).pressed:
			return
	else:
		return
	var action := _awaiting_action
	var error := str(_settings.call(&"rebind_action", action, event)) if _settings != null else "Settings are unavailable."
	if error.is_empty():
		_awaiting_action = &""
		_refresh_binding_buttons()
		_status("%s is now %s." % [_action_label(action), _binding_text(action)], false)
	else:
		_status(error, true)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if _awaiting_action == &"" and event.is_action_pressed(&"settings_tab_left"):
		_tab_container.current_tab = posmod(_tab_container.current_tab - 1, _tab_container.get_tab_count())
		get_viewport().set_input_as_handled()
		return
	if _awaiting_action == &"" and event.is_action_pressed(&"settings_tab_right"):
		_tab_container.current_tab = (_tab_container.current_tab + 1) % _tab_container.get_tab_count()
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed(&"pause") and not event.is_action_pressed(&"ui_cancel"):
		return
	if _awaiting_action != &"":
		_cancel_binding()
	else:
		close()
	get_viewport().set_input_as_handled()


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_settings_theme()

	var shade := ColorRect.new()
	shade.color = COLOR_BG
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 22.0
	center.offset_top = 20.0
	center.offset_right = -22.0
	center.offset_bottom = -20.0
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "SettingsShell"
	panel.custom_minimum_size = Vector2(1120, 650)
	var shell_style := PaintballUIStyle.make_panel_style(Color("06111efa"), Color("338ab0d9"), 10)
	shell_style.border_width_top = 3
	shell_style.shadow_color = Color("000000a6")
	shell_style.shadow_size = 24
	panel.add_theme_stylebox_override(&"panel", shell_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 10)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 58.0
	header.add_theme_constant_override(&"separation", 16)
	layout.add_child(header)
	var title_accent := ColorRect.new()
	title_accent.color = COLOR_YELLOW
	title_accent.custom_minimum_size = Vector2(4, 44)
	title_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title_accent)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override(&"separation", 0)
	header.add_child(title_box)
	var eyebrow := _make_label("FAMILY PAINTBALL SHOWDOWN  /  OPTIONS", 11, COLOR_BLUE)
	eyebrow.add_theme_constant_override(&"letter_spacing", 1)
	title_box.add_child(eyebrow)
	var title := _make_label("GAME SETTINGS", 28, COLOR_TEXT)
	title_box.add_child(title)
	var esc_hint := _make_label("LB / RB  SWITCH TAB     ESC / B  CLOSE", 13, COLOR_MUTED)
	esc_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	esc_hint.add_theme_stylebox_override(&"normal", _make_key_hint_style())
	header.add_child(esc_hint)

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.add_theme_font_size_override(&"font_size", 15)
	_style_tab_container(_tab_container)
	layout.add_child(_tab_container)
	_build_gameplay_tab()
	_build_controls_tab()
	_build_controller_tab()
	_build_accessibility_tab()
	_build_updates_tab()

	var status_panel := PanelContainer.new()
	status_panel.custom_minimum_size.y = 34.0
	status_panel.add_theme_stylebox_override(&"panel", PaintballUIStyle.make_panel_style(Color("091827d9"), Color("35556e66"), 6))
	layout.add_child(status_panel)
	var status_margin := MarginContainer.new()
	status_margin.add_theme_constant_override(&"margin_left", 12)
	status_margin.add_theme_constant_override(&"margin_right", 12)
	status_panel.add_child(status_margin)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override(&"separation", 10)
	status_margin.add_child(status_row)
	var status_dot := ColorRect.new()
	status_dot.color = COLOR_BLUE
	status_dot.custom_minimum_size = Vector2(3, 16)
	status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(status_dot)
	_status_label = _make_label("", 13, COLOR_MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_row.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 12)
	layout.add_child(footer)
	var reset := Button.new()
	reset.text = "RESTORE DEFAULTS"
	reset.custom_minimum_size = Vector2(190, 44)
	PaintballUIStyle.style_button(reset, Color("8397aa"), false, false)
	reset.pressed.connect(_confirm_reset)
	footer.add_child(reset)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_done_button = Button.new()
	_done_button.text = "APPLY & CLOSE"
	_done_button.custom_minimum_size = Vector2(220, 44)
	PaintballUIStyle.style_button(_done_button, COLOR_GREEN, true, true)
	_done_button.pressed.connect(close)
	footer.add_child(_done_button)

	_reset_dialog = ConfirmationDialog.new()
	_reset_dialog.title = "Reset all settings?"
	_reset_dialog.dialog_text = "This restores graphics, audio, controls, key bindings, and accessibility defaults."
	_reset_dialog.ok_button_text = "Reset Defaults"
	_reset_dialog.cancel_button_text = "Cancel"
	_reset_dialog.confirmed.connect(_reset_defaults)
	add_child(_reset_dialog)


func _build_gameplay_tab() -> void:
	var tab := _make_tab("VIDEO & AUDIO")
	tab.add_child(_make_section_heading("DISPLAY", "PERFORMANCE & PRESENTATION"))
	var grid := _make_grid()
	tab.add_child(grid)
	_graphics_option = OptionButton.new()
	PaintballUIStyle.style_compact_button(_graphics_option, COLOR_BLUE)
	for quality in PaintballGraphicsProfile.quality_order():
		_graphics_option.add_item(PaintballGraphicsProfile.quality_name(quality), quality)
	_add_setting_row(grid, "Graphics Quality", "Very Low favors older PCs; Balanced is recommended.", _graphics_option)
	_graphics_option.item_selected.connect(_on_graphics_selected)

	var fullscreen_value := Label.new()
	fullscreen_value.text = "ALWAYS FULLSCREEN"
	fullscreen_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fullscreen_value.add_theme_color_override(&"font_color", COLOR_GREEN)
	fullscreen_value.add_theme_font_size_override(&"font_size", 14)
	fullscreen_value.add_theme_stylebox_override(&"normal", _make_value_badge_style(Color("66e0a32e"), Color("66e0a377")))
	_add_setting_row(grid, "Display Mode", "Uses the current monitor for uninterrupted play.", fullscreen_value)

	_vsync_check = CheckButton.new()
	_vsync_check.text = "Prevent screen tearing"
	_style_check_button(_vsync_check)
	_add_setting_row(grid, "Vertical Sync", "Recommended for a smoother picture.", _vsync_check)
	_vsync_check.toggled.connect(_on_vsync_toggled)

	tab.add_child(_make_section_heading("AUDIO", "MIX LEVELS"))
	var audio_grid := _make_grid()
	tab.add_child(audio_grid)
	_master_slider = _make_slider(0.0, 1.0, 0.01)
	_master_value = _make_value_label()
	_add_setting_row(audio_grid, "Master Volume", "Overall game volume.", _slider_with_value(_master_slider, _master_value))
	_master_slider.value_changed.connect(_on_master_changed)
	_music_slider = _make_slider(0.0, 1.0, 0.01)
	_music_value = _make_value_label()
	_add_setting_row(audio_grid, "Music Volume", "Subtle background atmosphere during play.", _slider_with_value(_music_slider, _music_value))
	_music_slider.value_changed.connect(_on_music_changed)
	_effects_slider = _make_slider(0.0, 1.0, 0.01)
	_effects_value = _make_value_label()
	_add_setting_row(audio_grid, "Effects Volume", "Markers, splats, movement, and feedback.", _slider_with_value(_effects_slider, _effects_value))
	_effects_slider.value_changed.connect(_on_effects_changed)


func _build_controls_tab() -> void:
	var tab := _make_tab("KEYBOARD")
	tab.add_child(_make_section_heading("MOUSE & MOVEMENT", "LOCAL PLAYER PREFERENCES"))
	var top_grid := _make_grid()
	tab.add_child(top_grid)
	_sensitivity_slider = _make_slider(0.0005, 0.008, 0.0001)
	_sensitivity_value = _make_value_label()
	_add_setting_row(top_grid, "Mouse Sensitivity", "Adjust aim speed without leaving the match.", _slider_with_value(_sensitivity_slider, _sensitivity_value))
	_sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	_invert_check = CheckButton.new()
	_invert_check.text = "Invert vertical look"
	_style_check_button(_invert_check)
	_add_setting_row(top_grid, "Invert Y Axis", "Up moves the view down, and down moves it up.", _invert_check)
	_invert_check.toggled.connect(_on_invert_toggled)
	_toggle_crouch_check = CheckButton.new()
	_toggle_crouch_check.text = "Press once to crouch"
	_style_check_button(_toggle_crouch_check)
	_add_setting_row(top_grid, "Crouch Style", "On by default: press C again to stand.", _toggle_crouch_check)
	_toggle_crouch_check.toggled.connect(_on_toggle_crouch_toggled)

	tab.add_child(_make_section_heading("KEY BINDINGS", "SELECT A CONTROL TO REBIND"))
	var binding_grid := GridContainer.new()
	# Three compact action/button pairs per row keep the full keyboard map inside
	# the 720p safe frame without requiring a scroll hunt.
	binding_grid.columns = 6
	binding_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	binding_grid.add_theme_constant_override(&"h_separation", 12)
	binding_grid.add_theme_constant_override(&"v_separation", 5)
	tab.add_child(binding_grid)
	if _settings != null:
		for action_variant in _settings.call(&"get_rebindable_actions"):
			var action := StringName(action_variant)
			var label := _make_label(_action_label(action), 13, COLOR_TEXT)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			binding_grid.add_child(label)
			var button := Button.new()
			button.custom_minimum_size = Vector2(145, 31)
			PaintballUIStyle.style_compact_button(button, COLOR_BLUE)
			button.pressed.connect(_begin_binding.bind(action))
			binding_grid.add_child(button)
			_binding_buttons[action] = button


func _build_accessibility_tab() -> void:
	var tab := _make_tab("ACCESSIBILITY")
	tab.add_child(_make_note_card("PLAYER COMFORT", "These options change presentation only. Everyone still plays by the same match rules."))
	tab.add_child(_make_section_heading("VISIBILITY & MOTION", "PERSONAL DISPLAY OPTIONS"))
	var grid := _make_grid()
	tab.add_child(grid)
	_reduce_motion_check = CheckButton.new()
	_reduce_motion_check.text = "Reduce camera and menu motion"
	_style_check_button(_reduce_motion_check)
	_add_setting_row(grid, "Reduced Motion", "Minimizes bobbing and animated transitions.", _reduce_motion_check)
	_reduce_motion_check.toggled.connect(_on_reduce_motion_toggled)
	_contrast_check = CheckButton.new()
	_contrast_check.text = "Brighter aim and hit feedback"
	_style_check_button(_contrast_check)
	_add_setting_row(grid, "High-Contrast HUD", "Makes the crosshair and feedback easier to see.", _contrast_check)
	_contrast_check.toggled.connect(_on_contrast_toggled)
	_large_text_check = CheckButton.new()
	_large_text_check.text = "Increase important HUD text"
	_style_check_button(_large_text_check)
	_add_setting_row(grid, "Larger HUD Text", "Enlarges ammo, score, and feedback text.", _large_text_check)
	_large_text_check.toggled.connect(_on_large_text_toggled)
	_crosshair_slider = _make_slider(0.75, 1.5, 0.05)
	_crosshair_value = _make_value_label()
	_add_setting_row(grid, "Crosshair Size", "Scale the center aiming guide.", _slider_with_value(_crosshair_slider, _crosshair_value))
	_crosshair_slider.value_changed.connect(_on_crosshair_changed)


func _build_controller_tab() -> void:
	var tab := _make_tab("GAMEPAD")
	tab.add_child(_make_note_card("STANDARD FPS LAYOUT", "Gamepad bindings stay active alongside your custom keyboard controls."))
	tab.add_child(_make_section_heading("LOOK & AIM", "GAMEPAD RESPONSE"))
	var grid := _make_grid()
	tab.add_child(grid)
	_controller_sensitivity_slider = _make_slider(0.8, 4.2, 0.1)
	_controller_sensitivity_value = _make_value_label()
	_add_setting_row(grid, "Look Speed", "Right-stick turning speed; aiming automatically uses finer control.", _slider_with_value(_controller_sensitivity_slider, _controller_sensitivity_value))
	_controller_sensitivity_slider.value_changed.connect(_on_controller_sensitivity_changed)
	_controller_deadzone_slider = _make_slider(0.08, 0.35, 0.01)
	_controller_deadzone_value = _make_value_label()
	_add_setting_row(grid, "Stick Deadzone", "Raise this only if an older stick drifts while untouched.", _slider_with_value(_controller_deadzone_slider, _controller_deadzone_value))
	_controller_deadzone_slider.value_changed.connect(_on_controller_deadzone_changed)
	_aim_assist_slider = _make_slider(0.0, 1.0, 0.05)
	_aim_assist_value = _make_value_label()
	_add_setting_row(grid, "Aim Assistance", "Gentle slowdown and guidance near visible targets; 0% disables it.", _slider_with_value(_aim_assist_slider, _aim_assist_value))
	_aim_assist_slider.value_changed.connect(_on_aim_assist_changed)
	var layout_panel := PanelContainer.new()
	layout_panel.add_theme_stylebox_override(&"panel", PaintballUIStyle.make_panel_style(Color("0b1b2cd9"), Color("42caff55"), 12))
	tab.add_child(layout_panel)
	var layout_margin := MarginContainer.new()
	for side in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		layout_margin.add_theme_constant_override(side, 16)
	layout_panel.add_child(layout_margin)
	var layout_copy := _make_label(
		"[L STICK] MOVE     [L3] SPRINT     [R STICK] LOOK\n"
		+ "[LT] AIM     [RT] LAUNCH     [A] JUMP     [B] CROUCH\n"
		+ "[X] REFILL     [Y] SCOREBOARD     [MENU] PAUSE",
		17,
		COLOR_TEXT
	)
	layout_copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout_copy.add_theme_constant_override(&"line_spacing", 6)
	layout_margin.add_child(layout_copy)


func _build_updates_tab() -> void:
	var android_runtime := OS.has_feature("android")
	var tab := _make_tab("UPDATES")
	tab.add_child(_make_note_card(
		"CHROMEBOOK UPDATES" if android_runtime else "AUTOMATIC UPDATES",
		(
			"Public Chromebook builds update through Google Play. LAN and offline play never require internet access."
			if android_runtime
			else "Installed Windows builds check the verified public release channel. LAN and offline play never require internet access."
		)
	))
	tab.add_child(_make_section_heading("INSTALLATION", "VERSION & RELEASE CHANNEL"))

	var grid := _make_grid()
	tab.add_child(grid)
	_update_version_label = _make_label("VERSION --", 18, COLOR_YELLOW)
	_update_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_add_setting_row(grid, "Installed Version", "The version currently running on this PC.", _update_version_label)
	var channel := _make_label("GOOGLE PLAY" if android_runtime else "VERIFIED PUBLIC RELEASES", 16, COLOR_GREEN)
	channel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_add_setting_row(grid, "Update Channel", "Downloads are checksum-verified before installation.", channel)
	_update_auto_install_check = CheckButton.new()
	_update_auto_install_check.text = "MANAGED BY GOOGLE PLAY" if android_runtime else "INSTALL WHEN GAME CLOSES"
	_update_auto_install_check.disabled = android_runtime
	_style_check_button(_update_auto_install_check)
	_add_setting_row(
		grid,
		"Automatic Installation",
		(
			"Google Play installs signed Chromebook updates using the device's normal update settings."
			if android_runtime
			else "Verified updates download quietly, then install safely the next time you close or restart the game."
		),
		_update_auto_install_check
	)
	_update_auto_install_check.toggled.connect(_on_auto_install_updates_toggled)

	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override(&"panel", PaintballUIStyle.make_panel_style(Color("0b1b2ce8"), Color("42caff66"), 12))
	tab.add_child(status_panel)
	var status_margin := MarginContainer.new()
	for side in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		status_margin.add_theme_constant_override(side, 16)
	status_panel.add_child(status_margin)
	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override(&"separation", 10)
	status_margin.add_child(status_box)
	_update_status_label = _make_label("Update service is starting...", 16, COLOR_TEXT)
	_update_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_status_label.custom_minimum_size.y = 54.0
	status_box.add_child(_update_status_label)
	_update_progress = ProgressBar.new()
	_update_progress.show_percentage = true
	_update_progress.custom_minimum_size.y = 22.0
	status_box.add_child(_update_progress)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 12)
	tab.add_child(buttons)
	_update_check_button = Button.new()
	_update_check_button.text = "CHECK NOW"
	_update_check_button.visible = not android_runtime
	_update_check_button.custom_minimum_size = Vector2(190, 46)
	PaintballUIStyle.style_button(_update_check_button, COLOR_BLUE, true, false)
	_update_check_button.pressed.connect(_on_check_update_pressed)
	buttons.add_child(_update_check_button)
	_update_install_button = Button.new()
	_update_install_button.text = "RESTART & UPDATE"
	_update_install_button.custom_minimum_size = Vector2(220, 46)
	PaintballUIStyle.style_button(_update_install_button, COLOR_GREEN, true, true)
	_update_install_button.pressed.connect(_on_install_update_pressed)
	buttons.add_child(_update_install_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	_update_release_button = Button.new()
	_update_release_button.text = "VIEW RELEASES"
	_update_release_button.custom_minimum_size = Vector2(190, 46)
	PaintballUIStyle.style_button(_update_release_button, COLOR_YELLOW, false, false)
	_update_release_button.pressed.connect(_on_view_releases_pressed)
	buttons.add_child(_update_release_button)

	var transition_note := _make_label(
		(
			"This test APK is replaced manually. Once published, install from Google Play for automatic Chromebook updates."
			if android_runtime
			else "Portable builds can update too, but installing is recommended so shortcuts, uninstall, and a writable update location are configured automatically."
		),
		13,
		COLOR_MUTED
	)
	transition_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(transition_note)


func _apply_settings_theme() -> void:
	var settings_theme := Theme.new()
	var interface_font := SystemFont.new()
	interface_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI Semibold", "Segoe UI"])
	settings_theme.default_font = interface_font
	settings_theme.default_font_size = 15
	theme = settings_theme


func _style_tab_container(container: TabContainer) -> void:
	var content_style := PaintballUIStyle.make_panel_style(Color("07131fee"), Color("31516a80"), 7)
	content_style.content_margin_left = 14.0
	content_style.content_margin_top = 13.0
	content_style.content_margin_right = 14.0
	content_style.content_margin_bottom = 13.0
	content_style.shadow_size = 0
	container.add_theme_stylebox_override(&"panel", content_style)

	var selected := PaintballUIStyle.make_button_style(Color("12324bd9"), COLOR_BLUE, 1)
	selected.border_width_bottom = 3
	selected.content_margin_left = 22.0
	selected.content_margin_right = 22.0
	selected.content_margin_top = 10.0
	selected.content_margin_bottom = 9.0
	selected.corner_radius_bottom_left = 0
	selected.corner_radius_bottom_right = 0
	selected.shadow_size = 0
	container.add_theme_stylebox_override(&"tab_selected", selected)

	var unselected := PaintballUIStyle.make_button_style(Color("050d17e8"), Color("263f5366"), 1)
	unselected.content_margin_left = 22.0
	unselected.content_margin_right = 22.0
	unselected.content_margin_top = 10.0
	unselected.content_margin_bottom = 9.0
	unselected.corner_radius_bottom_left = 0
	unselected.corner_radius_bottom_right = 0
	unselected.shadow_size = 0
	container.add_theme_stylebox_override(&"tab_unselected", unselected)

	var hovered := unselected.duplicate() as StyleBoxFlat
	hovered.bg_color = Color("10283bd9")
	hovered.border_color = Color(COLOR_BLUE, 0.55)
	container.add_theme_stylebox_override(&"tab_hovered", hovered)
	container.add_theme_stylebox_override(&"tab_focus", PaintballUIStyle.make_button_style(Color.TRANSPARENT, COLOR_TEXT, 2))
	container.add_theme_color_override(&"font_selected_color", COLOR_TEXT)
	container.add_theme_color_override(&"font_unselected_color", COLOR_MUTED)
	container.add_theme_color_override(&"font_hovered_color", Color.WHITE)
	container.add_theme_color_override(&"font_outline_color", Color("02060bcc"))
	container.add_theme_constant_override(&"outline_size", 2)
	container.add_theme_constant_override(&"side_margin", 0)


func _make_section_heading(title: String, detail: String) -> HBoxContainer:
	var heading := HBoxContainer.new()
	heading.custom_minimum_size.y = 21.0
	heading.add_theme_constant_override(&"separation", 10)
	var title_label := _make_label(title, 12, COLOR_BLUE)
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(title_label)
	var line := ColorRect.new()
	line.color = COLOR_LINE
	line.custom_minimum_size.y = 1.0
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(line)
	if not detail.is_empty():
		var detail_label := _make_label(detail, 10, Color(COLOR_MUTED, 0.82))
		detail_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		heading.add_child(detail_label)
	return heading


func _make_note_card(title: String, detail: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 48.0
	card.add_theme_stylebox_override(&"panel", PaintballUIStyle.make_panel_style(Color("0d2031db"), Color("42caff55"), 6))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 13)
	margin.add_theme_constant_override(&"margin_top", 7)
	margin.add_theme_constant_override(&"margin_right", 13)
	margin.add_theme_constant_override(&"margin_bottom", 7)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	margin.add_child(row)
	var accent := ColorRect.new()
	accent.color = COLOR_BLUE
	accent.custom_minimum_size = Vector2(3, 28)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(accent)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.add_theme_constant_override(&"separation", 0)
	row.add_child(copy)
	copy.add_child(_make_label(title, 12, COLOR_TEXT))
	var detail_label := _make_label(detail, 11, COLOR_MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(detail_label)
	return card


func _make_key_hint_style() -> StyleBoxFlat:
	var style := PaintballUIStyle.make_panel_style(Color("0a1724d9"), Color("41617b66"), 6)
	style.content_margin_left = 13.0
	style.content_margin_right = 13.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	style.shadow_size = 0
	return style


func _make_value_badge_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := PaintballUIStyle.make_panel_style(background, border, 5)
	style.content_margin_left = 9.0
	style.content_margin_right = 9.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	style.shadow_size = 0
	return style


func _style_check_button(button: CheckButton) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_font_size_override(&"font_size", 14)
	button.add_theme_color_override(&"font_color", COLOR_TEXT)
	button.add_theme_color_override(&"font_hover_color", Color.WHITE)
	button.add_theme_color_override(&"font_pressed_color", COLOR_GREEN)
	button.add_theme_color_override(&"font_focus_color", COLOR_TEXT)


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("030b14e6")
	track.corner_radius_top_left = 4
	track.corner_radius_top_right = 4
	track.corner_radius_bottom_left = 4
	track.corner_radius_bottom_right = 4
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	slider.add_theme_stylebox_override(&"slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color(COLOR_BLUE, 0.72)
	slider.add_theme_stylebox_override(&"grabber_area", fill)
	var highlight := fill.duplicate() as StyleBoxFlat
	highlight.bg_color = COLOR_BLUE
	slider.add_theme_stylebox_override(&"grabber_area_highlight", highlight)


func _make_tab(tab_name: String) -> VBoxContainer:
	var tab := VBoxContainer.new()
	tab.name = tab_name
	tab.add_theme_constant_override(&"separation", 7)
	_tab_container.add_child(tab)
	return tab


func _make_grid() -> VBoxContainer:
	var grid := VBoxContainer.new()
	grid.add_theme_constant_override(&"separation", 5)
	return grid


func _add_setting_row(grid: VBoxContainer, title: String, hint: String, control: Control) -> void:
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size.y = 51.0
	row_panel.add_theme_stylebox_override(&"panel", PaintballUIStyle.make_panel_style(COLOR_SURFACE_RAISED, Color("36546d55"), 6))
	grid.add_child(row_panel)
	var row_margin := MarginContainer.new()
	row_margin.add_theme_constant_override(&"margin_left", 11)
	row_margin.add_theme_constant_override(&"margin_top", 6)
	row_margin.add_theme_constant_override(&"margin_right", 11)
	row_margin.add_theme_constant_override(&"margin_bottom", 6)
	row_panel.add_child(row_margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	row_margin.add_child(row)
	var accent := ColorRect.new()
	accent.color = Color(COLOR_BLUE, 0.62)
	accent.custom_minimum_size = Vector2(3, 30)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(accent)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.add_theme_constant_override(&"separation", 0)
	copy.add_child(_make_label(title, 15, COLOR_TEXT))
	var hint_label := _make_label(hint, 11, COLOR_MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(hint_label)
	row.add_child(copy)
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 410.0)
	control.size_flags_horizontal = Control.SIZE_SHRINK_END
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)


func _make_label(text_value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _make_slider(minimum: float, maximum: float, step_value: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step_value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_slider(slider)
	return slider


func _make_value_label() -> Label:
	var label := _make_label("100%", 13, COLOR_YELLOW)
	label.custom_minimum_size = Vector2(60.0, 28.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_stylebox_override(&"normal", _make_value_badge_style(Color("ffd45e18"), Color("ffd45e4d")))
	return label


func _slider_with_value(slider: HSlider, value_label: Label) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.add_child(slider)
	row.add_child(value_label)
	return row


func _sync_from_settings() -> void:
	if _settings == null:
		return
	_syncing = true
	_select_option_id(_graphics_option, int(_settings.get("graphics_quality")))
	_vsync_check.button_pressed = bool(_settings.get("vsync_enabled"))
	_master_slider.value = float(_settings.get("master_volume"))
	_music_slider.value = float(_settings.get("music_volume"))
	_effects_slider.value = float(_settings.get("effects_volume"))
	_sensitivity_slider.value = float(_settings.get("mouse_sensitivity"))
	_controller_sensitivity_slider.value = float(_settings.get("controller_sensitivity"))
	_controller_deadzone_slider.value = float(_settings.get("controller_deadzone"))
	_aim_assist_slider.value = float(_settings.get("controller_aim_assist"))
	_invert_check.button_pressed = bool(_settings.get("invert_y"))
	_toggle_crouch_check.button_pressed = bool(_settings.get("toggle_crouch"))
	_reduce_motion_check.button_pressed = bool(_settings.get("reduce_motion"))
	_contrast_check.button_pressed = bool(_settings.get("high_contrast_hud"))
	_large_text_check.button_pressed = bool(_settings.get("larger_hud_text"))
	_crosshair_slider.value = float(_settings.get("crosshair_scale"))
	_update_auto_install_check.button_pressed = bool(_settings.get("auto_install_updates"))
	_syncing = false
	_refresh_value_labels()
	_refresh_binding_buttons()


func _select_option_id(option: OptionButton, id: int) -> void:
	for index in option.item_count:
		if option.get_item_id(index) == id:
			option.select(index)
			return


func _refresh_value_labels() -> void:
	_master_value.text = "%d%%" % int(round(_master_slider.value * 100.0))
	_music_value.text = "%d%%" % int(round(_music_slider.value * 100.0))
	_effects_value.text = "%d%%" % int(round(_effects_slider.value * 100.0))
	_sensitivity_value.text = "%d%%" % int(round(_sensitivity_slider.value / 0.0022 * 100.0))
	_controller_sensitivity_value.text = "%d%%" % int(round(_controller_sensitivity_slider.value / 2.35 * 100.0))
	_controller_deadzone_value.text = "%d%%" % int(round(_controller_deadzone_slider.value * 100.0))
	_aim_assist_value.text = "%d%%" % int(round(_aim_assist_slider.value * 100.0))
	_crosshair_value.text = "%d%%" % int(round(_crosshair_slider.value * 100.0))


func _refresh_binding_buttons() -> void:
	for action_variant in _binding_buttons:
		var action := StringName(action_variant)
		var button := _binding_buttons[action] as Button
		button.text = "PRESS A KEY..." if action == _awaiting_action else _binding_text(action).to_upper()


func _refresh_update_controls() -> void:
	if _update_version_label == null:
		return
	var current_version := str(ProjectSettings.get_setting("application/config/version", "unknown"))
	_update_version_label.text = "VERSION %s" % current_version.to_upper()
	if _update_auto_install_check != null:
		if OS.has_feature("android"):
			_update_auto_install_check.text = "MANAGED BY GOOGLE PLAY"
			_update_auto_install_check.disabled = true
		else:
			_update_auto_install_check.text = (
				"ON — INSTALL WHEN GAME CLOSES"
				if _update_auto_install_check.button_pressed
				else "OFF — ASK BEFORE INSTALLING"
			)
	if _update_manager == null:
		_update_status_label.text = "The update service is unavailable in this build."
		_update_status_label.add_theme_color_override(&"font_color", PaintballUIStyle.COLOR_ERROR)
		_update_check_button.disabled = true
		_update_install_button.visible = false
		_update_progress.visible = false
		return
	var update_state := str(_update_manager.get("state"))
	var message := str(_update_manager.get("status_message"))
	_update_status_label.text = message
	_update_status_label.add_theme_color_override(
		&"font_color",
		PaintballUIStyle.COLOR_ERROR if update_state == "error" \
		else COLOR_MUTED if update_state in ["offline", "disabled"] else COLOR_GREEN
	)
	var busy := update_state in ["checking", "downloading", "applying"]
	_update_check_button.disabled = busy or update_state == "disabled"
	_update_check_button.text = "CHECKING..." if update_state == "checking" else "DOWNLOADING..." if update_state == "downloading" else "CHECK NOW"
	_update_install_button.visible = update_state == "ready"
	_update_release_button.disabled = false
	_refresh_update_progress()


func _refresh_update_progress() -> void:
	if _update_progress == null or _update_manager == null:
		return
	var downloading := str(_update_manager.get("state")) == "downloading"
	_update_progress.visible = downloading
	if not downloading:
		return
	var progress := float(_update_manager.call(&"get_download_progress"))
	_update_progress.indeterminate = progress < 0.0
	if progress >= 0.0:
		_update_progress.value = progress * 100.0


func _on_update_state_changed(_state_name: String, _message: String) -> void:
	_refresh_update_controls()


func _on_check_update_pressed() -> void:
	if _update_manager != null:
		_update_manager.call(&"check_for_updates", true)
		_refresh_update_controls()


func _on_install_update_pressed() -> void:
	if _update_manager != null:
		_update_manager.call(&"apply_ready_update")


func _on_auto_install_updates_toggled(enabled: bool) -> void:
	if _syncing:
		return
	if _update_manager != null:
		_update_manager.call(&"set_auto_install_enabled", enabled)
	elif _settings != null:
		_settings.set("auto_install_updates", enabled)
		_settings.call(&"save_settings")
	_refresh_update_controls()
	_status(
		"Verified updates will install when the game closes."
		if enabled
		else "Downloaded updates will wait for your confirmation.",
		false
	)


func _on_view_releases_pressed() -> void:
	if _update_manager != null:
		_update_manager.call(&"open_release_page")


func _begin_binding(action: StringName) -> void:
	_awaiting_action = action
	_refresh_binding_buttons()
	_status("Press a key or mouse button for %s. Escape cancels." % _action_label(action), false)


func _cancel_binding() -> void:
	var action := _awaiting_action
	_awaiting_action = &""
	_refresh_binding_buttons()
	_status("Kept the current binding for %s." % _action_label(action), false)


func _action_label(action: StringName) -> String:
	return str(_settings.call(&"get_action_label", action)) if _settings != null else String(action).capitalize()


func _binding_text(action: StringName) -> String:
	return str(_settings.call(&"get_binding_text", action)) if _settings != null else "Unbound"


func _status(message: String, is_error: bool = false) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override(&"font_color", PaintballUIStyle.COLOR_ERROR if is_error else COLOR_MUTED)


func _confirm_reset() -> void:
	_reset_dialog.popup_centered()


func _reset_defaults() -> void:
	if _settings != null:
		_settings.call(&"reset_to_defaults")
	_sync_from_settings()
	_status("All settings and key bindings were restored to defaults.", false)


func _live_notify() -> void:
	if not _syncing and _settings != null:
		_settings.call(&"notify_live_change")


func _on_graphics_selected(index: int) -> void:
	if not _syncing and _settings != null:
		_settings.set("graphics_quality", _graphics_option.get_item_id(index))
		_live_notify()


func _on_vsync_toggled(enabled: bool) -> void:
	if not _syncing and _settings != null:
		_settings.set("vsync_enabled", enabled)


func _on_master_changed(value: float) -> void:
	if _settings != null:
		_settings.set("master_volume", value)
	_refresh_value_labels()
	_live_notify()


func _on_music_changed(value: float) -> void:
	if _settings != null:
		_settings.set("music_volume", value)
	_refresh_value_labels()
	_live_notify()


func _on_effects_changed(value: float) -> void:
	if _settings != null:
		_settings.set("effects_volume", value)
	_refresh_value_labels()
	_live_notify()


func _on_sensitivity_changed(value: float) -> void:
	if _settings != null:
		_settings.set("mouse_sensitivity", value)
	_refresh_value_labels()
	_live_notify()


func _on_controller_sensitivity_changed(value: float) -> void:
	if _settings != null:
		_settings.set("controller_sensitivity", value)
	_refresh_value_labels()
	_live_notify()


func _on_controller_deadzone_changed(value: float) -> void:
	if _settings != null:
		_settings.set("controller_deadzone", value)
	_refresh_value_labels()
	_live_notify()


func _on_aim_assist_changed(value: float) -> void:
	if _settings != null:
		_settings.set("controller_aim_assist", value)
	_refresh_value_labels()
	_live_notify()


func _on_invert_toggled(enabled: bool) -> void:
	if _settings != null:
		_settings.set("invert_y", enabled)
	_live_notify()


func _on_toggle_crouch_toggled(enabled: bool) -> void:
	if _settings != null:
		_settings.set("toggle_crouch", enabled)
	_live_notify()


func _on_reduce_motion_toggled(enabled: bool) -> void:
	if _settings != null:
		_settings.set("reduce_motion", enabled)
	_live_notify()


func _on_contrast_toggled(enabled: bool) -> void:
	if _settings != null:
		_settings.set("high_contrast_hud", enabled)
	_live_notify()


func _on_large_text_toggled(enabled: bool) -> void:
	if _settings != null:
		_settings.set("larger_hud_text", enabled)
	_live_notify()


func _on_crosshair_changed(value: float) -> void:
	if _settings != null:
		_settings.set("crosshair_scale", value)
	_refresh_value_labels()
	_live_notify()
