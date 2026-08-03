class_name PaintballMatchSettingsPanel
extends PanelContainer
## Owns lobby match-setting controls, validation, summaries, and debouncing.

signal settings_requested(settings: Dictionary)
signal mode_changed(display_name: String)

const DEFAULT_TEAM_SCORE_LIMIT := 30
const DEFAULT_FFA_SCORE_LIMIT := 15
const DEFAULT_CONTROL_SCORE_LIMIT := 100
const DEFAULT_LAST_TEAM_STANDING_SCORE_LIMIT := 1

@onready var host_controls: VBoxContainer = %HostSettingsControls
@onready var client_summary: Label = %ClientSettingsSummary
@onready var preset_option: OptionButton = %PresetOption
@onready var apply_preset_button: Button = %ApplyPresetButton
@onready var mode_option: OptionButton = %ModeOption
@onready var time_limit_spin: SpinBox = %TimeLimitSpin
@onready var score_limit_spin: SpinBox = %ScoreLimitSpin
@onready var respawn_delay_spin: SpinBox = %RespawnDelaySpin
@onready var round_count_spin: SpinBox = %RoundCountSpin
@onready var score_label: Label = %ScoreLabel
@onready var respawn_label: Label = %RespawnLabel
@onready var rounds_label: Label = %RoundsLabel
@onready var infinite_paintballs_check: CheckButton = %InfinitePaintballsCheck
@onready var friendly_fire_check: CheckButton = %FriendlyFireCheck
@onready var spawn_invulnerability_check: CheckButton = %SpawnInvulnerabilityCheck
@onready var family_heights_check: CheckButton = %FamilyHeightsCheck
@onready var bot_count_spin: SpinBox = %BotCountSpin
@onready var bot_difficulty_option: OptionButton = %BotDifficultyOption
@onready var map_option: OptionButton = %MapOption
@onready var debounce: Timer = %MatchSettingsDebounce

var current_mode: String = PaintballMatchConfig.MODE_TEAM_DISPLAY
var current_map_id: String = PaintballMatchConfig.DEFAULT_MAP
var spawn_invulnerability_seconds: float = 2.0
var _updating: bool = false
var _host_enabled: bool = false


func _ready() -> void:
	mode_option.clear()
	for mode_id in PaintballMatchConfig.mode_ids():
		mode_option.add_item(PaintballMatchConfig.mode_display_name(mode_id))
		mode_option.set_item_metadata(mode_option.item_count - 1, mode_id)
	map_option.clear()
	for map_id in PaintballMatchConfig.map_ids():
		map_option.add_item(PaintballMatchConfig.map_display_name(map_id))
		map_option.set_item_metadata(map_option.item_count - 1, map_id)
	preset_option.clear()
	for preset_id in PaintballMatchConfig.preset_ids():
		preset_option.add_item(PaintballMatchConfig.preset_display_name(preset_id))
		preset_option.set_item_metadata(preset_option.item_count - 1, preset_id)
	bot_difficulty_option.clear()
	for difficulty_id in PaintballMatchConfig.bot_difficulty_ids():
		bot_difficulty_option.add_item(PaintballMatchConfig.bot_difficulty_display_name(difficulty_id))
		bot_difficulty_option.set_item_metadata(bot_difficulty_option.item_count - 1, difficulty_id)
	time_limit_spin.value = 8.0
	score_limit_spin.value = float(DEFAULT_TEAM_SCORE_LIMIT)
	respawn_delay_spin.value = 5.0
	round_count_spin.value = 1.0
	infinite_paintballs_check.button_pressed = false
	friendly_fire_check.button_pressed = false
	spawn_invulnerability_check.button_pressed = true
	family_heights_check.button_pressed = true
	bot_count_spin.value = 0.0
	bot_difficulty_option.select(1)
	mode_option.item_selected.connect(_on_mode_selected)
	map_option.item_selected.connect(_on_map_selected)
	apply_preset_button.pressed.connect(_on_apply_preset)
	bot_difficulty_option.item_selected.connect(_on_bot_difficulty_selected)
	for spin in [time_limit_spin, score_limit_spin, respawn_delay_spin, round_count_spin, bot_count_spin]:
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
	var default_score := _default_score_for_mode(PaintballMatchConfig.normalize_mode(raw_mode))
	var score_limit := int(settings.get("score_limit", server_data.get("score_limit", default_score)))
	var respawn_delay := float(settings.get("respawn_delay", server_data.get("respawn_delay", 5.0)))
	var rounds := int(settings.get("round_count", server_data.get("round_count", 1)))
	var infinite_paintballs := bool(settings.get("infinite_paintballs", server_data.get("infinite_paintballs", false)))
	var friendly_fire := bool(settings.get("friendly_fire", server_data.get("friendly_fire", false)))
	var spawn_invulnerability := bool(settings.get("spawn_invulnerability", server_data.get("spawn_invulnerability", true)))
	var family_heights := bool(settings.get("family_heights", server_data.get("family_heights", true)))
	var bot_count := clampi(int(settings.get("bot_count", server_data.get("bot_count", 0))), 0, 11)
	var bot_difficulty := PaintballMatchConfig.normalize_bot_difficulty(
		settings.get("bot_difficulty", server_data.get("bot_difficulty", PaintballMatchConfig.BOT_DIFFICULTY_NORMAL))
	)
	spawn_invulnerability_seconds = clampf(float(settings.get(
		"spawn_invulnerability_seconds",
		server_data.get("spawn_invulnerability_seconds", 2.0)
	)), 0.0, 10.0)

	_updating = true
	mode_option.select(_mode_index(PaintballMatchConfig.normalize_mode(raw_mode)))
	time_limit_spin.value = clampf(time_seconds / 60.0, 1.0, 30.0)
	score_limit_spin.value = float(clampi(score_limit, 1, 100))
	respawn_delay_spin.value = clampf(respawn_delay, 1.0, 15.0)
	round_count_spin.value = float(clampi(rounds, 1, 9))
	infinite_paintballs_check.button_pressed = infinite_paintballs
	friendly_fire_check.button_pressed = friendly_fire \
		if PaintballMatchConfig.is_team_mode(raw_mode) \
		and PaintballMatchConfig.normalize_mode(raw_mode) != PaintballMatchConfig.MODE_LAST_TEAM_STANDING \
		else false
	spawn_invulnerability_check.button_pressed = spawn_invulnerability
	family_heights_check.button_pressed = family_heights
	bot_count_spin.value = float(bot_count)
	bot_difficulty_option.select(maxi(0, PaintballMatchConfig.bot_difficulty_ids().find(bot_difficulty)))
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
		bot_count,
		bot_difficulty,
		PaintballMatchConfig.map_display_name(current_map_id)
	)
	set_host_enabled(host)
	_update_mode_dependent_controls()
	mode_changed.emit(current_mode)


func build_settings() -> Dictionary:
	var mode_id := _current_mode_id()
	return PaintballMatchConfig.sanitize_lobby_settings({
		"mode": mode_id,
		"time_limit_seconds": int(round(time_limit_spin.value * 60.0)),
		"score_limit": int(round(score_limit_spin.value)),
		"respawn_delay": snappedf(float(respawn_delay_spin.value), 0.5),
		"infinite_paintballs": infinite_paintballs_check.button_pressed,
		"friendly_fire": friendly_fire_check.button_pressed if PaintballMatchConfig.is_team_mode(mode_id) else false,
		"round_count": int(round(round_count_spin.value)),
		"spawn_invulnerability": spawn_invulnerability_check.button_pressed,
		"spawn_invulnerability_seconds": spawn_invulnerability_seconds,
		"family_heights": family_heights_check.button_pressed,
		"map": current_map_id,
		"bot_count": int(round(bot_count_spin.value)),
		"bot_difficulty": PaintballMatchConfig.normalize_bot_difficulty(
			bot_difficulty_option.get_item_metadata(bot_difficulty_option.selected)
		),
	})


func set_host_enabled(enabled: bool) -> void:
	_host_enabled = enabled
	mode_option.disabled = not enabled
	map_option.disabled = not enabled
	preset_option.disabled = not enabled
	apply_preset_button.disabled = not enabled
	time_limit_spin.editable = enabled
	score_limit_spin.editable = enabled
	respawn_delay_spin.editable = enabled
	round_count_spin.editable = enabled
	bot_count_spin.editable = enabled
	bot_difficulty_option.disabled = not enabled
	infinite_paintballs_check.disabled = not enabled
	spawn_invulnerability_check.disabled = not enabled
	family_heights_check.disabled = not enabled
	friendly_fire_check.disabled = not enabled or not PaintballMatchConfig.is_team_mode(_current_mode_id()) \
		or _current_mode_id() == PaintballMatchConfig.MODE_LAST_TEAM_STANDING


func stop_pending_update() -> void:
	debounce.stop()


func _on_mode_selected(index: int) -> void:
	if _updating:
		return
	var mode_id := PaintballMatchConfig.normalize_mode(mode_option.get_item_metadata(index))
	current_mode = PaintballMatchConfig.mode_display_name(mode_id)
	_updating = true
	score_limit_spin.value = float(_default_score_for_mode(mode_id))
	if mode_id == PaintballMatchConfig.MODE_LAST_TEAM_STANDING:
		round_count_spin.value = 1.0
		friendly_fire_check.button_pressed = false
	elif not PaintballMatchConfig.is_team_mode(mode_id):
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


func _on_apply_preset() -> void:
	if not _host_enabled or preset_option.selected < 0:
		return
	var preset_id: Variant = preset_option.get_item_metadata(preset_option.selected)
	var preset: Dictionary = PaintballMatchConfig.preset_settings(preset_id, current_map_id, _current_mode_id())
	# Bot seats are a roster choice, not a rules preset. Keep the host's current
	# bot count and difficulty while applying the family-friendly rule bundle.
	preset["bot_count"] = int(round(bot_count_spin.value))
	preset["bot_difficulty"] = bot_difficulty_option.get_item_metadata(bot_difficulty_option.selected)
	_updating = true
	current_mode = PaintballMatchConfig.mode_display_name(preset["mode"])
	mode_option.select(_mode_index(preset["mode"]))
	time_limit_spin.value = float(preset["time_limit_seconds"]) / 60.0
	score_limit_spin.value = float(preset["score_limit"])
	respawn_delay_spin.value = float(preset["respawn_delay"])
	round_count_spin.value = float(preset["round_count"])
	infinite_paintballs_check.button_pressed = bool(preset["infinite_paintballs"])
	friendly_fire_check.button_pressed = bool(preset["friendly_fire"])
	spawn_invulnerability_check.button_pressed = bool(preset["spawn_invulnerability"])
	spawn_invulnerability_seconds = float(preset["spawn_invulnerability_seconds"])
	family_heights_check.button_pressed = bool(preset["family_heights"])
	_updating = false
	_update_mode_dependent_controls()
	mode_changed.emit(current_mode)
	_emit_settings()


func _on_bot_difficulty_selected(_index: int) -> void:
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
	var mode_id := _current_mode_id()
	var team_mode := PaintballMatchConfig.is_team_mode(mode_id)
	var last_team_standing := mode_id == PaintballMatchConfig.MODE_LAST_TEAM_STANDING
	score_label.visible = not last_team_standing
	score_limit_spin.visible = not last_team_standing
	respawn_label.visible = not last_team_standing
	respawn_delay_spin.visible = not last_team_standing
	rounds_label.visible = not last_team_standing
	round_count_spin.visible = not last_team_standing
	friendly_fire_check.disabled = not _host_enabled or not team_mode or last_team_standing
	friendly_fire_check.tooltip_text = (
		"Friendly fire is off in Last Team Standing."
		if last_team_standing
		else (
			"Friendly fire only applies to team modes."
			if not team_mode
			else "Allow teammates to tag one another. Off is recommended for families."
		)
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
		bot_count: int,
		bot_difficulty: String,
		map_name: String
	) -> String:
	var paintballs_text := "Infinite paintballs" if infinite_paintballs else "Hopper and refills"
	var friendly_text := "On" if friendly_fire and PaintballMatchConfig.is_team_mode(_current_mode_id()) else "Off"
	var bots_text := "None" if bot_count <= 0 else "%d (%s)" % [
		bot_count,
		PaintballMatchConfig.bot_difficulty_display_name(bot_difficulty),
	]
	if _current_mode_id() == PaintballMatchConfig.MODE_LAST_TEAM_STANDING:
		return (
			"Last Team Standing\n\nTime limit: %d min\nONE LIFE  /  NO RESPAWNS\nLast team with an active player wins\n%s\nFriendly fire: Off\nSpawn protection: %s\nFamily heights: %s\nBots: %s\nMap: %s"
			% [
				int(round(time_seconds / 60.0)),
				paintballs_text,
				("On (%.1f sec)" % spawn_invulnerability_seconds) if spawn_invulnerability else "Off",
				"On" if family_heights else "Normalized",
				bots_text,
				map_name,
			]
		)
	return (
		"%s\n\nTime: %d min    Score limit: %d\nRespawn: %.1f sec    Rounds: %d\n%s\nFriendly fire: %s\nSpawn protection: %s\nFamily heights: %s\nBots: %s\nMap: %s"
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
			bots_text,
			map_name,
		]
	)


func _current_mode_id() -> String:
	if mode_option.selected >= 0:
		return PaintballMatchConfig.normalize_mode(mode_option.get_item_metadata(mode_option.selected))
	return PaintballMatchConfig.normalize_mode(current_mode)


func _mode_index(mode: Variant) -> int:
	var mode_id := PaintballMatchConfig.normalize_mode(mode)
	for index in mode_option.item_count:
		if PaintballMatchConfig.normalize_mode(mode_option.get_item_metadata(index)) == mode_id:
			return index
	return 0


func _default_score_for_mode(mode: Variant) -> int:
	match PaintballMatchConfig.normalize_mode(mode):
		PaintballMatchConfig.MODE_FFA:
			return DEFAULT_FFA_SCORE_LIMIT
		PaintballMatchConfig.MODE_COLOR_CONTROL:
			return DEFAULT_CONTROL_SCORE_LIMIT
		PaintballMatchConfig.MODE_LAST_TEAM_STANDING:
			return DEFAULT_LAST_TEAM_STANDING_SCORE_LIMIT
	return DEFAULT_TEAM_SCORE_LIMIT
