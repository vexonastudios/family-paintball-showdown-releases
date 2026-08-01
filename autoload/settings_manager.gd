extends Node
## Persistent local preferences shared by the menu, offline practice, and LAN play.

signal settings_changed
signal bindings_changed

const SETTINGS_PATH := "user://paintball_party_settings.cfg"

const DEFAULT_MOUSE_SENSITIVITY := 0.0022
const DEFAULT_MASTER_VOLUME := 0.85
const DEFAULT_EFFECTS_VOLUME := 0.9
const DEFAULT_WINDOW_MODE := "windowed"
const DEFAULT_RESOLUTION_INDEX := 0
const CONTROLS_SCHEMA_VERSION := 1

const RESOLUTION_PRESETS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]
const REBINDABLE_ACTIONS := [
	&"move_forward", &"move_backward", &"move_left", &"move_right",
	&"jump", &"sprint", &"crouch", &"fire", &"aim", &"reload", &"scoreboard",
]
const ACTION_LABELS := {
	&"move_forward": "Move Forward",
	&"move_backward": "Move Backward",
	&"move_left": "Move Left",
	&"move_right": "Move Right",
	&"jump": "Jump",
	&"sprint": "Sprint",
	&"crouch": "Crouch",
	&"fire": "Fire Marker",
	&"aim": "Aim",
	&"reload": "Refill Hopper",
	&"scoreboard": "Scoreboard",
}

var settings_path: String = SETTINGS_PATH
var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var invert_y: bool = false
var toggle_crouch: bool = true
var master_volume: float = DEFAULT_MASTER_VOLUME
var effects_volume: float = DEFAULT_EFFECTS_VOLUME
var graphics_quality: int = PaintballGraphicsProfile.BALANCED
var window_mode: String = DEFAULT_WINDOW_MODE
var resolution_index: int = DEFAULT_RESOLUTION_INDEX
var vsync_enabled: bool = true
var reduce_motion: bool = false
var high_contrast_hud: bool = false
var larger_hud_text: bool = false
var crosshair_scale: float = 1.0


func _ready() -> void:
	_ensure_effects_bus()
	load_settings()
	apply_all()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK:
		return
	mouse_sensitivity = clampf(float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.008)
	invert_y = bool(config.get_value("controls", "invert_y", invert_y))
	# Crouch originally shipped as hold-only. Migrate those installations once so
	# a tap of C stays crouched and a second tap reliably stands the player up.
	var controls_schema := int(config.get_value("meta", "controls_schema_version", 0))
	toggle_crouch = true if controls_schema < CONTROLS_SCHEMA_VERSION else bool(
		config.get_value("controls", "toggle_crouch", toggle_crouch)
	)
	master_volume = clampf(float(config.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
	effects_volume = clampf(float(config.get_value("audio", "effects_volume", effects_volume)), 0.0, 1.0)
	var saved_quality := int(config.get_value("graphics", "quality", graphics_quality))
	graphics_quality = saved_quality if PaintballGraphicsProfile.is_valid_quality(saved_quality) else PaintballGraphicsProfile.BALANCED
	window_mode = str(config.get_value("display", "window_mode", window_mode))
	if window_mode not in ["windowed", "borderless", "fullscreen"]:
		window_mode = DEFAULT_WINDOW_MODE
	resolution_index = clampi(int(config.get_value("display", "resolution_index", resolution_index)), 0, RESOLUTION_PRESETS.size() - 1)
	vsync_enabled = bool(config.get_value("display", "vsync", vsync_enabled))
	reduce_motion = bool(config.get_value("accessibility", "reduce_motion", reduce_motion))
	high_contrast_hud = bool(config.get_value("accessibility", "high_contrast_hud", high_contrast_hud))
	larger_hud_text = bool(config.get_value("accessibility", "larger_hud_text", larger_hud_text))
	crosshair_scale = clampf(float(config.get_value("accessibility", "crosshair_scale", crosshair_scale)), 0.75, 1.5)
	_load_bindings(config)


func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("meta", "controls_schema_version", CONTROLS_SCHEMA_VERSION)
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("controls", "toggle_crouch", toggle_crouch)
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "effects_volume", effects_volume)
	config.set_value("graphics", "quality", graphics_quality)
	config.set_value("display", "window_mode", window_mode)
	config.set_value("display", "resolution_index", resolution_index)
	config.set_value("display", "vsync", vsync_enabled)
	config.set_value("accessibility", "reduce_motion", reduce_motion)
	config.set_value("accessibility", "high_contrast_hud", high_contrast_hud)
	config.set_value("accessibility", "larger_hud_text", larger_hud_text)
	config.set_value("accessibility", "crosshair_scale", crosshair_scale)
	for action in REBINDABLE_ACTIONS:
		var events := InputMap.action_get_events(action)
		if not events.is_empty():
			var serialized_events: Array[Dictionary] = []
			for event in events:
				var data := _event_to_data(event)
				if not data.is_empty():
					serialized_events.append(data)
			config.set_value("bindings", String(action), serialized_events)
	return config.save(settings_path)


func apply_all() -> void:
	apply_audio_settings()
	apply_display_settings()
	settings_changed.emit()


func apply_audio_settings() -> void:
	_set_bus_linear_volume(&"Master", master_volume)
	_set_bus_linear_volume(&"Effects", effects_volume)


func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var usable := DisplayServer.screen_get_usable_rect()
			DisplayServer.window_set_size(usable.size)
			DisplayServer.window_set_position(usable.position)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var requested: Vector2i = RESOLUTION_PRESETS[resolution_index]
			var usable_size := DisplayServer.screen_get_usable_rect().size
			var safe_size := Vector2i(mini(requested.x, usable_size.x), mini(requested.y, usable_size.y))
			DisplayServer.window_set_size(safe_size)
			DisplayServer.window_set_position((usable_size - safe_size) / 2)


func notify_live_change() -> void:
	apply_audio_settings()
	settings_changed.emit()


func cycle_graphics_quality() -> int:
	var order := PaintballGraphicsProfile.quality_order()
	var current_index := order.find(graphics_quality)
	graphics_quality = int(order[(current_index + 1) % order.size()])
	save_settings()
	settings_changed.emit()
	return graphics_quality


func get_graphics_quality_name() -> String:
	return PaintballGraphicsProfile.quality_name(graphics_quality)


func get_resolution_text(index: int = -1) -> String:
	var safe_index := resolution_index if index < 0 else clampi(index, 0, RESOLUTION_PRESETS.size() - 1)
	var size: Vector2i = RESOLUTION_PRESETS[safe_index]
	return "%d x %d" % [size.x, size.y]


func get_resolution_count() -> int:
	return RESOLUTION_PRESETS.size()


func get_rebindable_actions() -> Array:
	return REBINDABLE_ACTIONS.duplicate()


func get_action_label(action: StringName) -> String:
	return str(ACTION_LABELS.get(action, String(action).capitalize()))


func get_binding_text(action: StringName) -> String:
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return "Unbound"
	return _friendly_event_text(events[0])


func rebind_action(action: StringName, event: InputEvent) -> String:
	if action not in REBINDABLE_ACTIONS:
		return "That action cannot be rebound."
	if not _is_supported_binding(event):
		return "Use a keyboard key or mouse button."
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		return "Escape is reserved for the pause menu."
	var new_identity := _event_identity(event)
	for other_action in REBINDABLE_ACTIONS:
		if other_action == action:
			continue
		for existing in InputMap.action_get_events(other_action):
			if _event_identity(existing) == new_identity:
				return "%s is already used by %s." % [_friendly_event_text(event), get_action_label(other_action)]
	for existing in InputMap.action_get_events(&"pause"):
		if _event_identity(existing) == new_identity:
			return "%s is reserved for the pause menu." % _friendly_event_text(event)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, _clean_event(event))
	bindings_changed.emit()
	settings_changed.emit()
	return ""


func reset_to_defaults() -> void:
	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	invert_y = false
	toggle_crouch = true
	master_volume = DEFAULT_MASTER_VOLUME
	effects_volume = DEFAULT_EFFECTS_VOLUME
	graphics_quality = PaintballGraphicsProfile.BALANCED
	window_mode = DEFAULT_WINDOW_MODE
	resolution_index = DEFAULT_RESOLUTION_INDEX
	vsync_enabled = true
	reduce_motion = false
	high_contrast_hud = false
	larger_hud_text = false
	crosshair_scale = 1.0
	_restore_default_bindings()
	apply_all()
	bindings_changed.emit()
	save_settings()


func _load_bindings(config: ConfigFile) -> void:
	var candidates: Dictionary = {}
	for action in REBINDABLE_ACTIONS:
		var raw: Variant = config.get_value("bindings", String(action), {})
		var action_events: Array[InputEvent] = []
		if raw is Dictionary:
			var legacy_event := _event_from_data(raw as Dictionary)
			if legacy_event != null and _is_supported_binding(legacy_event):
				action_events.append(legacy_event)
		elif raw is Array:
			for data_variant in raw:
				if not data_variant is Dictionary:
					continue
				var loaded_event := _event_from_data(data_variant as Dictionary)
				if loaded_event != null and _is_supported_binding(loaded_event):
					action_events.append(loaded_event)
		# Early Phase 4 builds wrote only the first default crouch key. Repair that
		# one known shape so existing family PCs retain both C and Ctrl.
		if action == &"crouch" and action_events.size() == 1 and _key_code(action_events[0]) == KEY_C:
			var ctrl_event := InputEventKey.new()
			ctrl_event.physical_keycode = KEY_CTRL
			action_events.append(ctrl_event)
		if action_events.is_empty():
			var existing_events := InputMap.action_get_events(action)
			if existing_events.is_empty():
				return
			for existing_event in existing_events:
				if _is_supported_binding(existing_event):
					action_events.append(existing_event)
		candidates[action] = action_events
	var used: Dictionary = {}
	for pause_event in InputMap.action_get_events(&"pause"):
		used[_event_identity(pause_event)] = &"pause"
	for action in REBINDABLE_ACTIONS:
		var action_events: Array = candidates[action]
		for event_variant in action_events:
			var event := event_variant as InputEvent
			var identity := _event_identity(event)
			if used.has(identity):
				# Treat a damaged or hand-edited binding section atomically. Keeping the
				# current map is safer than producing an incomplete control scheme.
				return
			used[identity] = action
	for action in REBINDABLE_ACTIONS:
		InputMap.action_erase_events(action)
		for event in candidates[action]:
			InputMap.action_add_event(action, event as InputEvent)


func _restore_default_bindings() -> void:
	_set_default_keys(&"move_forward", [KEY_W])
	_set_default_keys(&"move_backward", [KEY_S])
	_set_default_keys(&"move_left", [KEY_A])
	_set_default_keys(&"move_right", [KEY_D])
	_set_default_keys(&"jump", [KEY_SPACE])
	_set_default_keys(&"sprint", [KEY_SHIFT])
	_set_default_keys(&"crouch", [KEY_C, KEY_CTRL])
	_set_default_mouse(&"fire", MOUSE_BUTTON_LEFT)
	_set_default_mouse(&"aim", MOUSE_BUTTON_RIGHT)
	_set_default_keys(&"reload", [KEY_R])
	_set_default_keys(&"scoreboard", [KEY_TAB])


func _set_default_keys(action: StringName, keys: Array) -> void:
	InputMap.action_erase_events(action)
	for key_code in keys:
		var event := InputEventKey.new()
		event.physical_keycode = int(key_code) as Key
		InputMap.action_add_event(action, event)


func _set_default_mouse(action: StringName, button: MouseButton) -> void:
	InputMap.action_erase_events(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _event_to_data(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key := event as InputEventKey
		return {
			"type": "key",
			"physical_keycode": int(key.physical_keycode),
			"keycode": int(key.keycode),
			"shift": key.shift_pressed,
			"ctrl": key.ctrl_pressed,
			"alt": key.alt_pressed,
			"meta": key.meta_pressed,
		}
	if event is InputEventMouseButton:
		return {"type": "mouse", "button_index": int((event as InputEventMouseButton).button_index)}
	return {}


func _event_from_data(data: Dictionary) -> InputEvent:
	match str(data.get("type", "")):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(data.get("physical_keycode", 0)) as Key
			key.keycode = int(data.get("keycode", 0)) as Key
			key.shift_pressed = bool(data.get("shift", false))
			key.ctrl_pressed = bool(data.get("ctrl", false))
			key.alt_pressed = bool(data.get("alt", false))
			key.meta_pressed = bool(data.get("meta", false))
			return key if key.physical_keycode != KEY_NONE or key.keycode != KEY_NONE else null
		"mouse":
			var button_index := int(data.get("button_index", 0))
			if button_index < MOUSE_BUTTON_LEFT or button_index > MOUSE_BUTTON_XBUTTON2:
				return null
			var mouse := InputEventMouseButton.new()
			mouse.button_index = button_index as MouseButton
			return mouse
	return null


func _clean_event(event: InputEvent) -> InputEvent:
	return _event_from_data(_event_to_data(event))


func _is_supported_binding(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.physical_keycode != KEY_NONE or key.keycode != KEY_NONE
	if event is InputEventMouseButton:
		var button := int((event as InputEventMouseButton).button_index)
		return button >= MOUSE_BUTTON_LEFT and button <= MOUSE_BUTTON_XBUTTON2
	return false


func _event_identity(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code := int(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
		return "key:%d:%d:%d:%d:%d" % [
			code,
			int(key.shift_pressed),
			int(key.ctrl_pressed),
			int(key.alt_pressed),
			int(key.meta_pressed),
		]
	if event is InputEventMouseButton:
		return "mouse:%d" % int((event as InputEventMouseButton).button_index)
	return "unsupported"


func _key_code(event: InputEvent) -> Key:
	if not event is InputEventKey:
		return KEY_NONE
	var key := event as InputEventKey
	return key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode


func _friendly_event_text(event: InputEvent) -> String:
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "Left Mouse"
			MOUSE_BUTTON_RIGHT:
				return "Right Mouse"
			MOUSE_BUTTON_MIDDLE:
				return "Middle Mouse"
			MOUSE_BUTTON_XBUTTON1:
				return "Mouse Back"
			MOUSE_BUTTON_XBUTTON2:
				return "Mouse Forward"
	var text := event.as_text().replace(" (Physical)", "").replace(" - Physical", "")
	return text.trim_suffix(" (Physical)").trim_suffix(" - Physical")


func _set_bus_linear_volume(bus_name: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))


func _ensure_effects_bus() -> void:
	if AudioServer.get_bus_index(&"Effects") >= 0:
		return
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Effects")
