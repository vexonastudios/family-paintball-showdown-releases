class_name PaintballMatchConfig
extends RefCounted
## Shared names and validation for lobby, discovery, HUD, and match rules.

const MODE_TEAM := "team"
const MODE_FFA := "ffa"
const MODE_COLOR_CONTROL := "color_control"
const MODE_LAST_TEAM_STANDING := "last_team_standing"
const MODE_TEAM_DISPLAY := "Team Paintball"
const MODE_FFA_DISPLAY := "Free-for-All"
const MODE_COLOR_CONTROL_DISPLAY := "Color Control"
const MODE_LAST_TEAM_STANDING_DISPLAY := "Last Team Standing"
const MAP_PRACTICE_ARENA := "practice_arena"
const MAP_PRACTICE_ARENA_DISPLAY := "Practice Arena"
const MAP_WOODLAND_CROSSING := "woodland_crossing"
const MAP_WOODLAND_CROSSING_DISPLAY := "Woodland Crossing"
const MAP_COLORWORKS_DEPOT := "colorworks_depot"
const MAP_COLORWORKS_DEPOT_DISPLAY := "Colorworks Depot"
const MAP_SPLASHWORKS_WAREHOUSE := "splashworks_warehouse"
const MAP_SPLASHWORKS_WAREHOUSE_DISPLAY := "Splashworks Warehouse"
const MAP_PINEWATCH_HEIGHTS := "pinewatch_heights"
const MAP_PINEWATCH_HEIGHTS_DISPLAY := "Pinewatch Heights"
const MAP_PRISMFALL_CITADEL := "prismfall_citadel"
const MAP_PRISMFALL_CITADEL_DISPLAY := "Prismfall Citadel"
const MAP_PAULS_FORT := "pauls_fort"
const MAP_PAULS_FORT_DISPLAY := "Paul's Fort"
const DEFAULT_MAP := MAP_SPLASHWORKS_WAREHOUSE
const BOT_DIFFICULTY_EASY := "easy"
const BOT_DIFFICULTY_NORMAL := "normal"
const BOT_DIFFICULTY_CHALLENGING := "challenging"
const PRESET_QUICK_FAMILY := "quick_family"
const PRESET_YOUNG_PLAYERS := "young_players"
const PRESET_COMPETITIVE := "competitive"
const PRESET_TOURNAMENT := "tournament"


static func default_lobby_settings() -> Dictionary:
	return {
		"mode": MODE_TEAM,
		"time_limit_seconds": 480,
		"score_limit": 30,
		"respawn_delay": 5.0,
		"infinite_paintballs": false,
		"friendly_fire": false,
		"round_count": 1,
		"spawn_invulnerability": true,
		"spawn_invulnerability_seconds": 2.0,
		"countdown_seconds": 3.0,
		"family_heights": true,
		"map": DEFAULT_MAP,
		"bot_count": 0,
		"bot_difficulty": BOT_DIFFICULTY_NORMAL,
	}


static func sanitize_lobby_settings(value: Dictionary) -> Dictionary:
	var mode := normalize_mode(value.get("mode", value.get("game_mode", MODE_TEAM)))
	var default_score := 15 if mode == MODE_FFA else (100 if mode == MODE_COLOR_CONTROL else (1 if mode == MODE_LAST_TEAM_STANDING else 30))
	var last_team_standing := mode == MODE_LAST_TEAM_STANDING
	return {
		"mode": mode,
		"time_limit_seconds": clampi(int(value.get("time_limit_seconds", 480)), 60, 1800),
		"score_limit": 1 if last_team_standing else clampi(int(value.get("score_limit", default_score)), 1, 100),
		"respawn_delay": clampf(float(value.get("respawn_delay", 5.0)), 1.0, 10.0),
		"infinite_paintballs": bool(value.get("infinite_paintballs", false)),
		"friendly_fire": false if last_team_standing else (bool(value.get("friendly_fire", false)) if is_team_mode(mode) else false),
		"round_count": 1 if last_team_standing else clampi(int(value.get("round_count", 1)), 1, 7),
		"spawn_invulnerability": bool(value.get("spawn_invulnerability", true)),
		"spawn_invulnerability_seconds": clampf(float(value.get("spawn_invulnerability_seconds", 2.0)), 0.5, 5.0),
		"countdown_seconds": clampf(float(value.get("countdown_seconds", 3.0)), 0.0, 10.0),
		"family_heights": bool(value.get("family_heights", true)),
		"map": normalize_map_id(value.get("map", DEFAULT_MAP)),
		"bot_count": clampi(int(value.get("bot_count", 0)), 0, 11),
		"bot_difficulty": normalize_bot_difficulty(value.get("bot_difficulty", BOT_DIFFICULTY_NORMAL)),
	}


static func merge_saved_lobby_settings(saved: Dictionary) -> Dictionary:
	var merged := default_lobby_settings()
	merged.merge(saved, true)
	return sanitize_lobby_settings(merged)


static func normalize_mode(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower()
	if normalized == MODE_FFA or normalized.contains("free"):
		return MODE_FFA
	if normalized == MODE_COLOR_CONTROL or normalized.contains("color control") or normalized == "control":
		return MODE_COLOR_CONTROL
	if normalized == MODE_LAST_TEAM_STANDING or normalized in ["elimination", "last team standing", "last_team", "one life"]:
		return MODE_LAST_TEAM_STANDING
	return MODE_TEAM


static func mode_display_name(value: Variant) -> String:
	match normalize_mode(value):
		MODE_FFA:
			return MODE_FFA_DISPLAY
		MODE_COLOR_CONTROL:
			return MODE_COLOR_CONTROL_DISPLAY
		MODE_LAST_TEAM_STANDING:
			return MODE_LAST_TEAM_STANDING_DISPLAY
	return MODE_TEAM_DISPLAY


static func mode_ids() -> Array[String]:
	return [MODE_TEAM, MODE_COLOR_CONTROL, MODE_LAST_TEAM_STANDING, MODE_FFA]


static func is_team_mode(value: Variant) -> bool:
	return normalize_mode(value) != MODE_FFA


static func normalize_map_id(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	return normalized if normalized in map_ids() else DEFAULT_MAP


static func map_display_name(value: Variant) -> String:
	match normalize_map_id(value):
		MAP_WOODLAND_CROSSING:
			return MAP_WOODLAND_CROSSING_DISPLAY
		MAP_COLORWORKS_DEPOT:
			return MAP_COLORWORKS_DEPOT_DISPLAY
		MAP_SPLASHWORKS_WAREHOUSE:
			return MAP_SPLASHWORKS_WAREHOUSE_DISPLAY
		MAP_PINEWATCH_HEIGHTS:
			return MAP_PINEWATCH_HEIGHTS_DISPLAY
		MAP_PRISMFALL_CITADEL:
			return MAP_PRISMFALL_CITADEL_DISPLAY
		MAP_PAULS_FORT:
			return MAP_PAULS_FORT_DISPLAY
		_:
			return MAP_PRACTICE_ARENA_DISPLAY


static func map_ids() -> Array[String]:
	return [MAP_PRACTICE_ARENA, MAP_WOODLAND_CROSSING, MAP_COLORWORKS_DEPOT, MAP_SPLASHWORKS_WAREHOUSE, MAP_PINEWATCH_HEIGHTS, MAP_PRISMFALL_CITADEL, MAP_PAULS_FORT]


static func map_scene_path(value: Variant) -> String:
	match normalize_map_id(value):
		MAP_WOODLAND_CROSSING:
			return "res://scenes/maps/woodland_arena.tscn"
		MAP_COLORWORKS_DEPOT:
			return "res://scenes/maps/factory_arena.tscn"
		MAP_SPLASHWORKS_WAREHOUSE:
			return "res://scenes/maps/warehouse_arena.tscn"
		MAP_PINEWATCH_HEIGHTS:
			return "res://scenes/maps/pinewatch_arena.tscn"
		MAP_PRISMFALL_CITADEL:
			return "res://scenes/maps/prismfall_citadel_arena.tscn"
		MAP_PAULS_FORT:
			return "res://scenes/maps/pauls_fort_arena.tscn"
		_:
			return "res://scenes/maps/practice_arena.tscn"


static func normalize_bot_difficulty(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower()
	return normalized if normalized in bot_difficulty_ids() else BOT_DIFFICULTY_NORMAL


static func bot_difficulty_ids() -> Array[String]:
	return [BOT_DIFFICULTY_EASY, BOT_DIFFICULTY_NORMAL, BOT_DIFFICULTY_CHALLENGING]


static func bot_difficulty_display_name(value: Variant) -> String:
	match normalize_bot_difficulty(value):
		BOT_DIFFICULTY_EASY:
			return "Easy"
		BOT_DIFFICULTY_CHALLENGING:
			return "Challenging"
	return "Normal"


static func preset_ids() -> Array[String]:
	return [PRESET_QUICK_FAMILY, PRESET_YOUNG_PLAYERS, PRESET_COMPETITIVE, PRESET_TOURNAMENT]


static func preset_display_name(preset_id: Variant) -> String:
	match str(preset_id):
		PRESET_YOUNG_PLAYERS:
			return "Young Players"
		PRESET_COMPETITIVE:
			return "Competitive"
		PRESET_TOURNAMENT:
			return "Tournament Night"
	return "Quick Family Match"


static func preset_settings(
		preset_id: Variant,
		map_id: Variant = DEFAULT_MAP,
		mode_id: Variant = MODE_TEAM
	) -> Dictionary:
	var selected_map := normalize_map_id(map_id)
	var settings := default_lobby_settings()
	settings["map"] = selected_map
	settings["mode"] = normalize_mode(mode_id)
	match str(preset_id):
		PRESET_YOUNG_PLAYERS:
			settings.merge({
				"time_limit_seconds": 360,
				"score_limit": 15,
				"respawn_delay": 4.0,
				"infinite_paintballs": true,
				"spawn_invulnerability_seconds": 3.0,
			}, true)
		PRESET_COMPETITIVE:
			settings.merge({
				"time_limit_seconds": 480,
				"score_limit": 30,
				"respawn_delay": 6.0,
				"spawn_invulnerability_seconds": 1.5,
				"family_heights": false,
			}, true)
		PRESET_TOURNAMENT:
			settings.merge({
				"time_limit_seconds": 480,
				"score_limit": 25,
				"respawn_delay": 5.0,
				"round_count": 3,
				"spawn_invulnerability_seconds": 2.0,
				"family_heights": false,
			}, true)
		_:
			settings.merge({
				"time_limit_seconds": 360,
				"score_limit": 20,
				"respawn_delay": 5.0,
				"spawn_invulnerability_seconds": 2.5,
			}, true)
	if settings["mode"] == MODE_COLOR_CONTROL:
		settings["score_limit"] = 100
	elif settings["mode"] == MODE_FFA:
		settings["friendly_fire"] = false
	return sanitize_lobby_settings(settings)
