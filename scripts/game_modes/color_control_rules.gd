class_name PaintballColorControlRules
extends RefCounted
## Pure server-side capture-zone simulation. The caller supplies sanitized player
## positions and teams; this class owns no scene nodes, physics queries, or RPCs.

const TEAM_NONE := 0
const TEAM_RED := 1
const TEAM_BLUE := 2
const CAPTURE_SECONDS := 6.0
const SCORE_TICK_SECONDS := 1.0
const MAX_ZONES := 5

var _zones: Array[Dictionary] = []
var _score_elapsed: float = 0.0


func configure(definitions: Array) -> Array[Dictionary]:
	_zones.clear()
	var used_ids: Dictionary = {}
	for definition_variant in definitions:
		if _zones.size() >= MAX_ZONES or not definition_variant is Dictionary:
			break
		var definition := definition_variant as Dictionary
		var zone_id := _sanitize_id(str(definition.get("id", "zone_%d" % _zones.size())))
		if used_ids.has(zone_id):
			continue
		var raw_position: Variant = definition.get("position", Vector3.ZERO)
		if not raw_position is Vector3 or not (raw_position as Vector3).is_finite():
			continue
		used_ids[zone_id] = true
		_zones.append({
			"id": zone_id,
			"name": _sanitize_name(str(definition.get("name", zone_id.capitalize()))),
			"position": raw_position as Vector3,
			"radius": clampf(float(definition.get("radius", 3.25)), 2.0, 6.0),
			"height_tolerance": clampf(float(definition.get("height_tolerance", 2.2)), 1.0, 5.0),
			"owner_team": TEAM_NONE,
			"capturing_team": TEAM_NONE,
			"capture_progress": 0.0,
			"contested": false,
			"red_count": 0,
			"blue_count": 0,
		})
	_score_elapsed = 0.0
	return get_snapshot()


func reset() -> void:
	_score_elapsed = 0.0
	for index in _zones.size():
		var zone := _zones[index]
		zone["owner_team"] = TEAM_NONE
		zone["capturing_team"] = TEAM_NONE
		zone["capture_progress"] = 0.0
		zone["contested"] = false
		zone["red_count"] = 0
		zone["blue_count"] = 0
		_zones[index] = zone


func tick(delta: float, participants: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if delta <= 0.0 or is_nan(delta) or is_inf(delta):
		return events
	var safe_delta := minf(delta, 1.0)
	for index in _zones.size():
		var zone := _zones[index]
		var counts := _count_occupants(zone, participants)
		var red_count := int(counts[TEAM_RED])
		var blue_count := int(counts[TEAM_BLUE])
		zone["red_count"] = red_count
		zone["blue_count"] = blue_count
		zone["contested"] = red_count > 0 and blue_count > 0
		if bool(zone["contested"]):
			_zones[index] = zone
			continue
		var active_team := TEAM_RED if red_count > 0 else (TEAM_BLUE if blue_count > 0 else TEAM_NONE)
		var active_count := red_count if active_team == TEAM_RED else blue_count
		if active_team == TEAM_NONE:
			_decay_capture(zone, safe_delta)
		elif int(zone["owner_team"]) == active_team:
			zone["capturing_team"] = TEAM_NONE
			zone["capture_progress"] = 0.0
		else:
			_progress_capture(zone, active_team, active_count, safe_delta, events)
		_zones[index] = zone

	_score_elapsed += safe_delta
	while _score_elapsed >= SCORE_TICK_SECONDS:
		_score_elapsed -= SCORE_TICK_SECONDS
		var red_points := 0
		var blue_points := 0
		for zone in _zones:
			if bool(zone.get("contested", false)):
				continue
			if int(zone["owner_team"]) == TEAM_RED:
				red_points += 1
			elif int(zone["owner_team"]) == TEAM_BLUE:
				blue_points += 1
		if red_points > 0 or blue_points > 0:
			events.append({"type": "points", "red_points": red_points, "blue_points": blue_points})
	return events


func get_snapshot() -> Array[Dictionary]:
	return _zones.duplicate(true)


func is_contested() -> bool:
	for zone in _zones:
		if bool(zone.get("contested", false)):
			return true
	return false


func is_configured() -> bool:
	return not _zones.is_empty()


func _count_occupants(zone: Dictionary, participants: Dictionary) -> Dictionary:
	var counts := {TEAM_RED: 0, TEAM_BLUE: 0}
	var zone_position := zone["position"] as Vector3
	var radius_squared := pow(float(zone["radius"]), 2.0)
	var height_tolerance := float(zone["height_tolerance"])
	for participant_variant in participants.values():
		if not participant_variant is Dictionary:
			continue
		var participant := participant_variant as Dictionary
		if not bool(participant.get("active", false)):
			continue
		var team := int(participant.get("team", TEAM_NONE))
		if team not in [TEAM_RED, TEAM_BLUE]:
			continue
		var raw_position: Variant = participant.get("position", Vector3.INF)
		if not raw_position is Vector3:
			continue
		var position := raw_position as Vector3
		if absf(position.y - zone_position.y) > height_tolerance:
			continue
		var offset := Vector2(position.x - zone_position.x, position.z - zone_position.z)
		if offset.length_squared() <= radius_squared:
			counts[team] = int(counts[team]) + 1
	return counts


func _decay_capture(zone: Dictionary, delta: float) -> void:
	var progress := maxf(0.0, float(zone["capture_progress"]) - delta / (CAPTURE_SECONDS * 1.5))
	zone["capture_progress"] = progress
	if progress <= 0.0:
		zone["capturing_team"] = TEAM_NONE


func _progress_capture(
		zone: Dictionary,
		active_team: int,
		active_count: int,
		delta: float,
		events: Array[Dictionary]
	) -> void:
	if int(zone["capturing_team"]) not in [TEAM_NONE, active_team]:
		_decay_capture(zone, delta * float(maxi(1, active_count)))
		if float(zone["capture_progress"]) > 0.0:
			return
	zone["capturing_team"] = active_team
	var capture_speed := minf(2.0, 1.0 + float(maxi(0, active_count - 1)) * 0.35)
	zone["capture_progress"] = minf(1.0, float(zone["capture_progress"]) + delta * capture_speed / CAPTURE_SECONDS)
	# Six one-second server ticks must complete a six-second capture even when
	# binary floating-point addition lands microscopically below 1.0.
	if float(zone["capture_progress"]) < 0.9999:
		return
	zone["owner_team"] = active_team
	zone["capturing_team"] = TEAM_NONE
	zone["capture_progress"] = 0.0
	events.append({
		"type": "captured",
		"zone_id": str(zone["id"]),
		"zone_name": str(zone["name"]),
		"team": active_team,
		"team_name": "Red" if active_team == TEAM_RED else "Blue",
	})


func _sanitize_id(value: String) -> String:
	var cleaned := value.strip_edges().to_lower().replace(" ", "_").left(24)
	return cleaned if not cleaned.is_empty() else "zone"


func _sanitize_name(value: String) -> String:
	var cleaned := value.strip_edges().left(28)
	return cleaned if not cleaned.is_empty() else "Control Zone"
