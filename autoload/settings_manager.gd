extends Node
## Local, offline settings store. Phase 1 exposes mouse options here; later menus can
## update the same properties without changing the player controller.

const SETTINGS_PATH := "user://paintball_party_settings.cfg"

var mouse_sensitivity: float = 0.0022
var invert_y: bool = false
var master_volume: float = 0.85
var effects_volume: float = 0.9
var graphics_quality: int = PaintballGraphicsProfile.BALANCED


func _ready() -> void:
	_ensure_effects_bus()
	load_settings()
	apply_audio_settings()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	mouse_sensitivity = clampf(float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.008)
	invert_y = bool(config.get_value("controls", "invert_y", invert_y))
	master_volume = clampf(float(config.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
	effects_volume = clampf(float(config.get_value("audio", "effects_volume", effects_volume)), 0.0, 1.0)
	graphics_quality = clampi(int(config.get_value("graphics", "quality", graphics_quality)), PaintballGraphicsProfile.PERFORMANCE, PaintballGraphicsProfile.QUALITY)


func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "effects_volume", effects_volume)
	config.set_value("graphics", "quality", graphics_quality)
	return config.save(SETTINGS_PATH)


func cycle_graphics_quality() -> int:
	graphics_quality = (graphics_quality + 1) % (PaintballGraphicsProfile.QUALITY + 1)
	save_settings()
	return graphics_quality


func get_graphics_quality_name() -> String:
	match graphics_quality:
		PaintballGraphicsProfile.PERFORMANCE:
			return "Performance"
		PaintballGraphicsProfile.QUALITY:
			return "Quality"
		_:
			return "Balanced"


func apply_audio_settings() -> void:
	var master_index := AudioServer.get_bus_index(&"Master")
	if master_index >= 0:
		AudioServer.set_bus_volume_db(master_index, linear_to_db(maxf(master_volume, 0.0001)))
	var effects_index := AudioServer.get_bus_index(&"Effects")
	if effects_index >= 0:
		AudioServer.set_bus_volume_db(effects_index, linear_to_db(maxf(effects_volume, 0.0001)))


func _ensure_effects_bus() -> void:
	if AudioServer.get_bus_index(&"Effects") >= 0:
		return
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Effects")
