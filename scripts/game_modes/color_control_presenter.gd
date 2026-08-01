class_name PaintballColorControlPresenter
extends Node3D
## Lightweight client-side zone rings and labels. No collision, lights, particles,
## or authority live here; presentation is driven entirely by match snapshots.

const NEUTRAL_COLOR := Color("b8c7d4")
const RED_COLOR := Color("ff5d72")
const BLUE_COLOR := Color("4bc8ff")
const CONTESTED_COLOR := Color("ffd166")

var _zone_visuals: Dictionary = {}


func configure(definitions: Array) -> void:
	for child in get_children():
		child.free()
	_zone_visuals.clear()
	for definition_variant in definitions:
		if not definition_variant is Dictionary:
			continue
		var definition := definition_variant as Dictionary
		var zone_id := str(definition.get("id", ""))
		var position_variant: Variant = definition.get("position", Vector3.ZERO)
		if zone_id.is_empty() or not position_variant is Vector3:
			continue
		var holder := Node3D.new()
		holder.name = "ControlZone_%s" % zone_id
		holder.position = position_variant as Vector3
		add_child(holder)

		var ring := MeshInstance3D.new()
		var ring_mesh := CylinderMesh.new()
		ring_mesh.top_radius = float(definition.get("radius", 3.25))
		ring_mesh.bottom_radius = ring_mesh.top_radius
		ring_mesh.height = 0.055
		ring_mesh.radial_segments = 32
		ring.mesh = ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_material(ring, NEUTRAL_COLOR, 0.18)
		holder.add_child(ring)

		var beacon := MeshInstance3D.new()
		var beacon_mesh := CylinderMesh.new()
		beacon_mesh.top_radius = 0.075
		beacon_mesh.bottom_radius = 0.075
		beacon_mesh.height = 2.2
		beacon_mesh.radial_segments = 8
		beacon.mesh = beacon_mesh
		beacon.position.y = 1.1
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_material(beacon, NEUTRAL_COLOR, 0.72)
		holder.add_child(beacon)

		var label := Label3D.new()
		label.position.y = 4.45
		label.text = "[%s] %s" % [zone_id.left(1).to_upper(), str(definition.get("name", "CONTROL ZONE")).to_upper()]
		label.font_size = 23
		label.outline_size = 9
		label.modulate = NEUTRAL_COLOR
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.008
		label.visibility_range_end = 50.0
		holder.add_child(label)
		_zone_visuals[zone_id] = {"ring": ring, "beacon": beacon, "label": label}


func apply_snapshot(states: Array) -> void:
	for state_variant in states:
		if not state_variant is Dictionary:
			continue
		var state := state_variant as Dictionary
		var visuals_variant: Variant = _zone_visuals.get(str(state.get("id", "")), {})
		if not visuals_variant is Dictionary or (visuals_variant as Dictionary).is_empty():
			continue
		var visuals := visuals_variant as Dictionary
		var owner := int(state.get("owner_team", PaintballMatchRules.Team.NONE))
		var capturing := int(state.get("capturing_team", PaintballMatchRules.Team.NONE))
		var progress := clampf(float(state.get("capture_progress", 0.0)), 0.0, 1.0)
		var contested := bool(state.get("contested", false))
		var color := _team_color(owner)
		if capturing in [PaintballMatchRules.Team.RED, PaintballMatchRules.Team.BLUE]:
			color = color.lerp(_team_color(capturing), maxf(0.28, progress))
		if contested:
			color = CONTESTED_COLOR
		var ring := visuals["ring"] as MeshInstance3D
		var beacon := visuals["beacon"] as MeshInstance3D
		var label := visuals["label"] as Label3D
		_apply_material(ring, color, 0.20 if owner == PaintballMatchRules.Team.NONE else 0.30)
		_apply_material(beacon, color, 0.78)
		label.modulate = color.lightened(0.15)
		# Ownership/capture state is communicated by color and the unobstructed HUD;
		# keep world text short so it does not collide with player nameplates.
		label.text = "[%s] %s" % [
			str(state.get("id", "zone")).left(1).to_upper(),
			str(state.get("name", "CONTROL ZONE")).to_upper(),
		]


func get_zone_visual_count() -> int:
	return _zone_visuals.size()


func _team_color(team: int) -> Color:
	if team == PaintballMatchRules.Team.RED:
		return RED_COLOR
	if team == PaintballMatchRules.Team.BLUE:
		return BLUE_COLOR
	return NEUTRAL_COLOR


func _apply_material(mesh: MeshInstance3D, color: Color, alpha: float) -> void:
	var material := mesh.material_override as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.emission_enabled = true
		material.emission_energy_multiplier = 0.42
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material_override = material
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.emission = color
