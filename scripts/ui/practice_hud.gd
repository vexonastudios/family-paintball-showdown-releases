class_name PracticeHUD
extends CanvasLayer
## Phase 1 HUD and pause controller. It only displays state supplied by gameplay and
## cannot award tags or alter marker ammo directly.

signal restart_requested
signal quit_requested

var _tag_total: int = 0
var _shots_fired: int = 0
var _controller_mode: bool = false

@onready var ammo_label: Label = $Root/AmmoPanel/Margin/VBox/AmmoLabel
@onready var reload_label: Label = $Root/AmmoPanel/Margin/VBox/ReloadLabel
@onready var tag_label: Label = $Root/TopBar/Margin/HBox/TagLabel
@onready var accuracy_label: Label = $Root/TopBar/Margin/HBox/AccuracyLabel
@onready var feedback_label: Label = $Root/FeedbackLabel
@onready var crosshair: Control = $Root/Crosshair
@onready var hit_marker: Control = $Root/Crosshair/HitMarker
@onready var crosshair_top: ColorRect = $Root/Crosshair/Top
@onready var crosshair_bottom: ColorRect = $Root/Crosshair/Bottom
@onready var crosshair_left: ColorRect = $Root/Crosshair/Left
@onready var crosshair_right: ColorRect = $Root/Crosshair/Right
@onready var feedback_timer: Timer = $FeedbackTimer
@onready var tutorial_panel: PanelContainer = %TutorialPanel
@onready var tutorial_text: Label = %TutorialText
@onready var instruction_text: Label = $Root/InstructionPanel/Margin/Text
@onready var stats_overlay: PanelContainer = $Root/StatsOverlay
@onready var stats_text: Label = $Root/StatsOverlay/Margin/StatsText
@onready var pause_overlay: ColorRect = $Root/PauseOverlay
@onready var resume_button: Button = $Root/PauseOverlay/Center/PausePanel/Margin/VBox/ResumeButton
@onready var restart_button: Button = $Root/PauseOverlay/Center/PausePanel/Margin/VBox/RestartButton
@onready var settings_button: Button = $Root/PauseOverlay/Center/PausePanel/Margin/VBox/SettingsButton
@onready var quit_button: Button = $Root/PauseOverlay/Center/PausePanel/Margin/VBox/QuitButton
@onready var settings_panel: PaintballSettingsPanel = %SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	feedback_label.visible = false
	hit_marker.visible = false
	stats_overlay.visible = false
	pause_overlay.visible = false
	reload_label.visible = false
	tutorial_panel.visible = false
	feedback_timer.timeout.connect(_on_feedback_timer_timeout)
	resume_button.pressed.connect(_resume_game)
	restart_button.pressed.connect(_restart_practice)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_quit_game)
	settings_panel.closed.connect(_on_settings_closed)
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and settings.has_signal(&"settings_changed"):
		settings.settings_changed.connect(_apply_accessibility)
	if settings != null and settings.has_signal(&"input_method_changed"):
		settings.input_method_changed.connect(set_controller_mode)
	if settings != null and settings.has_method(&"is_controller_active"):
		_controller_mode = bool(settings.call(&"is_controller_active"))
	_apply_accessibility()
	set_controller_mode(_controller_mode)
	var ui_audio := get_node_or_null("/root/UIAudioManager")
	if ui_audio != null:
		ui_audio.call(&"register_control_tree", $Root)
	_update_stats_text()


func _process(_delta: float) -> void:
	stats_overlay.visible = not get_tree().paused and Input.is_action_pressed(&"scoreboard")
	_update_dynamic_crosshair()


func _unhandled_input(event: InputEvent) -> void:
	if settings_panel.is_open():
		return
	if event.is_action_pressed(&"pause") and not event.is_echo():
		_toggle_pause()
		get_viewport().set_input_as_handled()


func show_tutorial_step(step_number: int, total_steps: int, instruction: String, controller_mode: bool = false) -> void:
	tutorial_panel.visible = true
	tutorial_text.text = "STEP %d OF %d  •  %s\n%s skips guidance — you can keep practicing." % [
		step_number,
		total_steps,
		instruction,
		"[VIEW / SELECT]" if controller_mode else "[F1]",
	]


func show_tutorial_complete() -> void:
	tutorial_panel.visible = true
	tutorial_text.text = "TRAINING COMPLETE!  •  YOU'RE READY TO MAKE A SPLASH\nKeep practicing, or press %s to return and try Practice vs 3 Bots." % ("[MENU]" if _controller_mode else "[ESC]")


func set_controller_mode(active: bool) -> void:
	_controller_mode = active
	instruction_text.text = (
		"[L STICK] Move   •   [L3] Sprint   •   [B] Crouch   •   [A] Jump\n"
		+ "[RT] Launch   •   [LT] Aim   •   [X] Refill   •   [Y] Scorecard"
		if active
		else "WASD Move   •   Shift Sprint   •   C / Ctrl Crouch   •   Space Jump\nLMB Launch   •   RMB Aim   •   R Refill   •   TAB Scorecard"
	)
	_update_stats_text()


func hide_tutorial() -> void:
	tutorial_panel.visible = false


func set_ammo(current: int, reserve: int) -> void:
	ammo_label.text = "%02d  /  %02d" % [current, reserve]


func set_reloading(active: bool, _duration: float = 0.0) -> void:
	reload_label.visible = active
	reload_label.text = "REFILLING HOPPER..." if active else ""


func record_shot(shots_fired: int, tag_total: int) -> void:
	_shots_fired = shots_fired
	_tag_total = tag_total
	_update_stats_text()


func set_tag_total(tag_total: int, shots_fired: int) -> void:
	_tag_total = tag_total
	_shots_fired = shots_fired
	_update_stats_text()


func show_tag(paint_color: Color) -> void:
	feedback_label.text = "TAGGED!"
	feedback_label.modulate = _feedback_color(paint_color)
	feedback_label.visible = true
	hit_marker.modulate = _feedback_color(paint_color)
	hit_marker.visible = true
	feedback_timer.start()


func show_empty_hopper(reserve_remaining: int) -> void:
	if reserve_remaining > 0:
		feedback_label.text = "Hopper empty — press %s to refill" % ("X" if _controller_mode else "R")
	else:
		feedback_label.text = "No paintballs left — restart from %s" % ("Menu" if _controller_mode else "Escape")
	feedback_label.modulate = Color("ffd166")
	feedback_label.visible = true
	hit_marker.visible = false
	feedback_timer.start()


func reset_display() -> void:
	_tag_total = 0
	_shots_fired = 0
	feedback_label.visible = false
	hit_marker.visible = false
	set_reloading(false)
	_update_stats_text()


func _update_stats_text() -> void:
	var accuracy := 0
	if _shots_fired > 0:
		accuracy = int(round((float(_tag_total) / float(_shots_fired)) * 100.0))
	tag_label.text = "TAGS  %02d" % _tag_total
	accuracy_label.text = "ACCURACY  %d%%" % accuracy
	stats_text.text = (
		"PRACTICE SCORECARD\n\n"
		+ "Tags: %d\n" % _tag_total
		+ "Paintballs launched: %d\n" % _shots_fired
		+ "Accuracy: %d%%\n\n" % accuracy
		+ ("Hold Y to view this card" if _controller_mode else "Hold TAB to view this card")
	)


func _toggle_pause() -> void:
	if get_tree().paused:
		_resume_game()
	else:
		get_tree().paused = true
		pause_overlay.visible = true
		stats_overlay.visible = false
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		resume_button.grab_focus()


func _resume_game() -> void:
	if settings_panel.is_open():
		settings_panel.hide()
	get_tree().paused = false
	pause_overlay.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _restart_practice() -> void:
	_resume_game()
	restart_requested.emit()


func _quit_game() -> void:
	get_tree().paused = false
	quit_requested.emit()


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
	ammo_label.add_theme_font_size_override(&"font_size", 38 if large_text else 31)
	tag_label.add_theme_font_size_override(&"font_size", 26 if large_text else 22)
	accuracy_label.add_theme_font_size_override(&"font_size", 26 if large_text else 22)
	feedback_label.add_theme_font_size_override(&"font_size", 44 if large_text else 38)


func _feedback_color(paint_color: Color) -> Color:
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and bool(settings.get("high_contrast_hud")):
		return Color("fff27a")
	return paint_color.lightened(0.35)


func _update_dynamic_crosshair() -> void:
	var local_player := get_tree().get_first_node_in_group(&"local_player")
	if local_player == null or not _has_property(local_player, &"marker"):
		return
	var marker_variant: Variant = local_player.get("marker")
	if not marker_variant is PaintballMarker:
		return
	var state := (marker_variant as PaintballMarker).get_crosshair_state()
	_apply_crosshair_state(state)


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


func _has_property(source: Object, property_name: StringName) -> bool:
	for property in source.get_property_list():
		if StringName(property.get("name", "")) == property_name:
			return true
	return false


func _on_feedback_timer_timeout() -> void:
	feedback_label.visible = false
	hit_marker.visible = false
