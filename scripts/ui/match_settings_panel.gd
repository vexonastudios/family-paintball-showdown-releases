class_name PaintballMatchSettingsPanel
extends PanelContainer
## Owns lobby match-setting controls, validation, summaries, and debouncing.

signal settings_requested(settings: Dictionary)
signal mode_changed(display_name: String)

const DEFAULT_TEAM_SCORE_LIMIT := 30
const DEFAULT_FFA_SCORE_LIMIT := 15

@onready var host_controls: VBoxContainer = %HostSettingsControls
@onready var client_summary: Label = %ClientSettingsSummary
@onready var mode_option: OptionButton = %ModeOption
@onready var time_limit_spin: SpinBox = %TimeLimitSpin
@onready var score_limit_spin: SpinBox = %ScoreLimitSpin
@onready var respawn_delay_spin: SpinBox = %RespawnDelaySpin
@onready var round_count_spin: SpinBox = %RoundCountSpin
@onready var infinite_paintballs_check: CheckButton = %InfinitePaintballsCheck
@onready var friendly_fire_check: CheckButton = %FriendlyFireCheck
@onready var spawn_invulnerability_check: CheckButton = %SpawnInvulnerabilityCheck
@onready var family_heights_check: CheckButton = %FamilyHeightsCheck
@onready var map_option: OptionButton = %MapOption
@onready var debounce: Timer = %MatchSettingsDebounce

var current_mode: String = PaintballMatchConfig.MODE_TEAM_DISPLAY
var current_map_id: String = PaintballMatchConfig.MAP_PRACTICE_ARENA
var spawn_invulnerability_seconds: float = 2.0
var _updating: bool = false
var _host_enabled: bool = false


func _ready() -> void:
	mode_option.clear()
	mode_option.add_item(PaintballMatchConfig.MODE_TEAM_DISPLAY)
	mode_option.add_item(PaintballMatchConfig.MODE_FFA_DISPLAY)
	map_option.clear()
	for map_id in PaintballMatchConfig.map_ids():
		map_option.add_item(PaintballMatchConfig.map_display_name(map_id))
		map_option.set_item_metadata(map_option.item_count - 1, map_id)
	time_limit_spin.value = 8.0
	score_limit_spin.value = float(DEFAULT_TEAM_SCORE_LIMIT)
	respawn_delay_spin.value = 3.0
	round_count_spin.value = 1.0
	infinite_paintballs_check.button_pressed = false
	friendly_fire_check.button_pressed = false
	spawn_invulnerability_check.button_pressed = true
	family_heights_check.button_pressed = true
	mode_option.item_selected.connect(_on_mode_selected)
	map_option.item_selected.connect(_on_map_selected)
	for spin in [time_limit_spin, score_limit_spin, respawn_delay_spin, round_count_spin]:
		(spin as SpinBox).value_changed.connect(_on_value_changed)
	for check in [infinite_paintballs_check, friendly_fire_check, spawn_invulnerability_check, family_heights_check]:
		(check as CheckButton).toggled.connect(_on_toggled)
	debounce.timeout.connect(_emit_settings)
	_update_mode_dependent_controls()


func apply_server_settings(server_data: Dictionary, host: bool, map_name: String) -> void:
	var settings: Dictionary = {}
	var settings_variant: Variant = server_data.get("match_settings", {})
	if settings_variant is Dictionary:
		settings = settings_variant as Dictionary
	var raw_mode: Variant = server_data.get("game_mode", server_data.get("mode", PaintballMatchConfig.MODE_TEAM))
	if not settings.is_empty():
		raw_mode = settings.get("game_mode", settings.get("mode", raw_mode))
	current_mode = PaintballMatchConfig.mode_display_name(raw_mode)
	var time_seconds := float(settings.get("time_limit_seconds", server_data.get("time_limit_seconds", 480.0)))
	if settings.has("time_limit_minutes"):
		time_seconds = float(settings.get("time_limit_minutes", 8.0)) * 60.0
	var default_score := DEFAULT_FFA_SCORE_LIMIT if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY else DEFAULT_TEAM_SCORE_LIMIT
	var score_limit := int(settings.get("score_limit", server_data.get("score_limit", default_score)))
	var respawn_delay := float(settings.get("respawn_delay", server_data.get("respawn_delay", 3.0)))
	var rounds := int(settings.get("round_count", server_data.get("round_count", 1)))
	var infinite_paintballs := bool(settings.get("infinite_paintballs", server_data.get("infinite_paintballs", false)))
	var friendly_fire := bool(settings.get("friendly_fire", server_data.get("friendly_fire", false)))
	var spawn_invulnerability := bool(settings.get("spawn_invulnerability", server_data.get("spawn_invulnerability", true)))
	var family_heights := bool(settings.get("family_heights", server_data.get("family_heights", true)))
	spawn_invulnerability_seconds = clampf(float(settings.get(
		"spawn_invulnerability_seconds",
		server_data.get("spawn_invulnerability_seconds", 2.0)
	)), 0.0, 10.0)

	_updating = true
	mode_option.select(1 if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY else 0)
	time_limit_spin.value = clampf(time_seconds / 60.0, 1.0, 30.0)
	score_limit_spin.value = float(clampi(score_limit, 1, 100))
	respawn_delay_spin.value = clampf(respawn_delay, 1.0, 15.0)
	round_count_spin.value = float(clampi(rounds, 1, 9))
	infinite_paintballs_check.button_pressed = infinite_paintballs
	friendly_fire_check.button_pressed = friendly_fire if current_mode == PaintballMatchConfig.MODE_TEAM_DISPLAY else false
	spawn_invulnerability_check.button_pressed = spawn_invulnerability
	family_heights_check.button_pressed = family_heights
	current_map_id = PaintballMatchConfig.normalize_map_id(settings.get("map", map_name))
	map_option.select(maxi(0, PaintballMatchConfig.map_ids().find(current_map_id)))
	_updating = false
	host_controls.visible = host
	client_summary.visible = not host
	client_summary.text = _format_summary(
		time_seconds,
		score_limit,
		respawn_delay,
		rounds,
		infinite_paintballs,
		friendly_fire,
		spawn_invulnerability,
		family_heights,
		PaintballMatchConfig.map_display_name(current_map_id)
	)
	set_host_enabled(host)
	_update_mode_dependent_controls()
	mode_changed.emit(current_mode)


func build_settings() -> Dictionary:
	return {
		"mode": PaintballMatchConfig.MODE_FFA if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY else PaintballMatchConfig.MODE_TEAM,
		"time_limit_seconds": int(round(time_limit_spin.value * 60.0)),
		"score_limit": int(round(score_limit_spin.value)),
		"respawn_delay": snappedf(float(respawn_delay_spin.value), 0.5),
		"infinite_paintballs": infinite_paintballs_check.button_pressed,
		"friendly_fire": friendly_fire_check.button_pressed if current_mode == PaintballMatchConfig.MODE_TEAM_DISPLAY else false,
		"round_count": int(round(round_count_spin.value)),
		"spawn_invulnerability": spawn_invulnerability_check.button_pressed,
		"spawn_invulnerability_seconds": spawn_invulnerability_seconds,
		"family_heights": family_heights_check.button_pressed,
		"map": current_map_id,
	}


func set_host_enabled(enabled: bool) -> void:
	_host_enabled = enabled
	mode_option.disabled = not enabled
	map_option.disabled = not enabled
	time_limit_spin.editable = enabled
	score_limit_spin.editable = enabled
	respawn_delay_spin.editable = enabled
	round_count_spin.editable = enabled
	infinite_paintballs_check.disabled = not enabled
	spawn_invulnerability_check.disabled = not enabled
	family_heights_check.disabled = not enabled
	friendly_fire_check.disabled = not enabled or current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY


func stop_pending_update() -> void:
	debounce.stop()


func _on_mode_selected(index: int) -> void:
	if _updating:
		return
	current_mode = PaintballMatchConfig.MODE_FFA_DISPLAY if index == 1 else PaintballMatchConfig.MODE_TEAM_DISPLAY
	_updating = true
	score_limit_spin.value = float(DEFAULT_FFA_SCORE_LIMIT if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY else DEFAULT_TEAM_SCORE_LIMIT)
	if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY:
		friendly_fire_check.button_pressed = false
	_updating = false
	_update_mode_dependent_controls()
	mode_changed.emit(current_mode)
	_queue_update()


func _on_map_selected(index: int) -> void:
	if _updating or index < 0 or index >= map_option.item_count:
		return
	current_map_id = PaintballMatchConfig.normalize_map_id(map_option.get_item_metadata(index))
	_queue_update()


func _on_value_changed(_value: float) -> void:
	_queue_update()


func _on_toggled(_enabled: bool) -> void:
	_queue_update()


func _queue_update() -> void:
	if not _updating and _host_enabled:
		debounce.start()


func _emit_settings() -> void:
	if _host_enabled:
		settings_requested.emit(build_settings())


func _update_mode_dependent_controls() -> void:
	friendly_fire_check.disabled = not _host_enabled or current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY
	friendly_fire_check.tooltip_text = (
		"Friendly fire only applies to Team Paintball."
		if current_mode == PaintballMatchConfig.MODE_FFA_DISPLAY
		else "Allow teammates to tag one another. Off is recommended for families."
	)


func _format_summary(
		time_seconds: float,
		score_limit: int,
		respawn_delay: float,
		rounds: int,
		infinite_paintballs: bool,
		friendly_fire: bool,
		spawn_invulnerability: bool,
		family_heights: bool,
		map_name: String
	) -> String:
	var paintballs_text := "Infinite paintballs" if infinite_paintballs else "Hopper and refills"
	var friendly_text := "On" if friendly_fire and current_mode == PaintballMatchConfig.MODE_TEAM_DISPLAY else "Off"
	return (
		"%s\n\nTime: %d min    Score limit: %d\nRespawn: %.1f sec    Rounds: %d\n%s\nFriendly fire: %s\nSpawn protection: %s\nFamily heights: %s\nMap: %s"
		% [
			current_mode,
			int(round(time_seconds / 60.0)),
			score_limit,
			respawn_delay,
			rounds,
			paintballs_text,
			friendly_text,
			("On (%.1f sec)" % spawn_invulnerability_seconds) if spawn_invulnerability else "Off",
			"On" if family_heights else "Normalized",
			map_name,
		]
	)
