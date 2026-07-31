class_name PaintballMatchConfig
extends RefCounted
## Shared names and validation for lobby, discovery, HUD, and match rules.

const MODE_TEAM := "team"
const MODE_FFA := "ffa"
const MODE_TEAM_DISPLAY := "Team Paintball"
const MODE_FFA_DISPLAY := "Free-for-All"
const MAP_PRACTICE_ARENA := "practice_arena"
const MAP_PRACTICE_ARENA_DISPLAY := "Practice Arena"
const MAP_WOODLAND_CROSSING := "woodland_crossing"
const MAP_WOODLAND_CROSSING_DISPLAY := "Woodland Crossing"
const MAP_COLORWORKS_DEPOT := "colorworks_depot"
const MAP_COLORWORKS_DEPOT_DISPLAY := "Colorworks Depot"
const MAP_SPLASHWORKS_WAREHOUSE := "splashworks_warehouse"
const MAP_SPLASHWORKS_WAREHOUSE_DISPLAY := "Splashworks Warehouse"


static func default_lobby_settings() -> Dictionary:
	return {
		"mode": MODE_TEAM,
		"time_limit_seconds": 480,
		"score_limit": 30,
		"respawn_delay": 3.0,
		"infinite_paintballs": false,
		"friendly_fire": false,
		"round_count": 1,
		"spawn_invulnerability": true,
		"spawn_invulnerability_seconds": 2.0,
		"countdown_seconds": 3.0,
		"family_heights": true,
		"map": MAP_PRACTICE_ARENA,
	}


static func sanitize_lobby_settings(value: Dictionary) -> Dictionary:
	var mode := normalize_mode(value.get("mode", value.get("game_mode", MODE_TEAM)))
	return {
		"mode": mode,
		"time_limit_seconds": clampi(int(value.get("time_limit_seconds", 480)), 60, 1800),
		"score_limit": clampi(int(value.get("score_limit", 30 if mode == MODE_TEAM else 15)), 1, 100),
		"respawn_delay": clampf(float(value.get("respawn_delay", 3.0)), 1.0, 10.0),
		"infinite_paintballs": bool(value.get("infinite_paintballs", false)),
		"friendly_fire": bool(value.get("friendly_fire", false)) if mode == MODE_TEAM else false,
		"round_count": clampi(int(value.get("round_count", 1)), 1, 7),
		"spawn_invulnerability": bool(value.get("spawn_invulnerability", true)),
		"spawn_invulnerability_seconds": clampf(float(value.get("spawn_invulnerability_seconds", 2.0)), 0.5, 5.0),
		"countdown_seconds": clampf(float(value.get("countdown_seconds", 3.0)), 0.0, 10.0),
		"family_heights": bool(value.get("family_heights", true)),
		"map": normalize_map_id(value.get("map", MAP_PRACTICE_ARENA)),
	}


static func merge_saved_lobby_settings(saved: Dictionary) -> Dictionary:
	var merged := default_lobby_settings()
	merged.merge(saved, true)
	return sanitize_lobby_settings(merged)


static func normalize_mode(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower()
	return MODE_FFA if normalized == MODE_FFA or normalized.contains("free") else MODE_TEAM


static func mode_display_name(value: Variant) -> String:
	return MODE_FFA_DISPLAY if normalize_mode(value) == MODE_FFA else MODE_TEAM_DISPLAY


static func normalize_map_id(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	return normalized if normalized in map_ids() else MAP_PRACTICE_ARENA


static func map_display_name(value: Variant) -> String:
	match normalize_map_id(value):
		MAP_WOODLAND_CROSSING:
			return MAP_WOODLAND_CROSSING_DISPLAY
		MAP_COLORWORKS_DEPOT:
			return MAP_COLORWORKS_DEPOT_DISPLAY
		MAP_SPLASHWORKS_WAREHOUSE:
			return MAP_SPLASHWORKS_WAREHOUSE_DISPLAY
		_:
			return MAP_PRACTICE_ARENA_DISPLAY


static func map_ids() -> Array[String]:
	return [MAP_PRACTICE_ARENA, MAP_WOODLAND_CROSSING, MAP_COLORWORKS_DEPOT, MAP_SPLASHWORKS_WAREHOUSE]


static func map_scene_path(value: Variant) -> String:
	match normalize_map_id(value):
		MAP_WOODLAND_CROSSING:
			return "res://scenes/maps/woodland_arena.tscn"
		MAP_COLORWORKS_DEPOT:
			return "res://scenes/maps/factory_arena.tscn"
		MAP_SPLASHWORKS_WAREHOUSE:
			return "res://scenes/maps/warehouse_arena.tscn"
		_:
			return "res://scenes/maps/practice_arena.tscn"
