class_name PaintballPickup
extends Node3D
## Low-cost, collision-free world presentation for server-authoritative pickups.
## The match host decides collection; every peer only animates the same station.

const TYPE_QUICK_FILL := "quick_fill"
const TYPE_SPEED_BURST := "speed_burst"
const TYPE_RAPID_MARKER := "rapid_marker"
const TYPES: Array[String] = [TYPE_QUICK_FILL, TYPE_SPEED_BURST, TYPE_RAPID_MARKER]

var pickup_id: String = "pickup"
var pickup_type: String = TYPE_QUICK_FILL
var respawn_seconds: float = 22.0
var is_available: bool = true

var _animation_time: float = 0.0
var _respawn_remaining: float = 0.0
var _floating_root: Node3D
var _active_label: Label3D
var _detail_label: Label3D
var _countdown_label: Label3D
var _base_ring: MeshInstance3D
var _collection_audio: AudioStreamPlayer3D


func configure(specification: Dictionary) -> void:
	pickup_id = str(specification.get("id", "pickup")).strip_edges()
	pickup_type = normalize_type(specification.get("type", TYPE_QUICK_FILL))
	respawn_seconds = clampf(float(specification.get("respawn_seconds", 22.0)), 8.0, 60.0)
	position = specification.get("position", Vector3.ZERO) as Vector3
	name = "Pickup_%s" % pickup_id.to_pascal_case()
	_build_visuals()
	set_available(true)


func set_available(available: bool, remaining_seconds: float = 0.0) -> void:
	is_available = available
	_respawn_remaining = maxf(0.0, remaining_seconds)
	if not is_instance_valid(_floating_root):
		return
	_floating_root.visible = available
	_active_label.visible = available
	_detail_label.visible = available
	_countdown_label.visible = not available
	_countdown_label.text = "READY IN %d" % maxi(1, int(ceil(_respawn_remaining))) if _respawn_remaining > 0.0 else "RECHARGING"
	var ring_material := _base_ring.material_override as StandardMaterial3D
	if ring_material != null:
		var color := color_for(pickup_type)
		ring_material.albedo_color = Color(color, 0.86 if available else 0.22)
		ring_material.emission = color * (0.78 if available else 0.1)


func play_collected() -> void:
	if not is_instance_valid(_collection_audio):
		return
	_collection_audio.pitch_scale = 1.04 if pickup_type == TYPE_SPEED_BURST else (0.96 if pickup_type == TYPE_QUICK_FILL else 1.12)
	_collection_audio.play()


func _process(delta: float) -> void:
	_animation_time += delta
	if is_available and is_instance_valid(_floating_root):
		_floating_root.rotation.y += delta * 0.82
		_floating_root.position.y = 1.02 + sin(_animation_time * 2.4) * 0.09
	elif _respawn_remaining > 0.0:
		_respawn_remaining = maxf(0.0, _respawn_remaining - delta)
		_countdown_label.text = "READY IN %d" % maxi(1, int(ceil(_respawn_remaining))) \
			if _respawn_remaining > 0.0 else "READY"


static func normalize_type(value: Variant) -> String:
	var normalized := str(value).strip_edges().to_lower()
	return normalized if normalized in TYPES else TYPE_QUICK_FILL


static func display_name(value: Variant) -> String:
	match normalize_type(value):
		TYPE_SPEED_BURST:
			return "SPEED SPLASH"
		TYPE_RAPID_MARKER:
			return "RAPID MARKER"
		_:
			return "QUICK-FILL"


static func detail_text(value: Variant) -> String:
	match normalize_type(value):
		TYPE_SPEED_BURST:
			return "+25% MOVE  /  9 SEC"
		TYPE_RAPID_MARKER:
			return "FULL AUTO  /  10 SEC"
		_:
			return "HOPPER FULL  /  +12"


static func effect_duration(value: Variant) -> float:
	match normalize_type(value):
		TYPE_SPEED_BURST:
			return 9.0
		TYPE_RAPID_MARKER:
			return 10.0
		_:
			return 0.0


static func color_for(value: Variant) -> Color:
	match normalize_type(value):
		TYPE_SPEED_BURST:
			return Color("55e6a5")
		TYPE_RAPID_MARKER:
			return Color("ffb84d")
		_:
			return Color("53c8ff")


func _build_visuals() -> void:
	var color := color_for(pickup_type)
	var dark := Color("132738")
	_base_ring = _mesh("StationRing", _torus_mesh(0.62, 0.9), _material(color, 0.86, true), Vector3(0.0, 0.08, 0.0))
	_base_ring.rotation.x = PI * 0.5
	_mesh("StationPad", _cylinder_mesh(0.62, 0.12), _material(dark, 0.94), Vector3(0.0, 0.07, 0.0))
	_mesh("StationInset", _cylinder_mesh(0.43, 0.15), _material(color.darkened(0.38), 0.96, true), Vector3(0.0, 0.14, 0.0))

	_floating_root = Node3D.new()
	_floating_root.name = "FloatingPickup"
	_floating_root.position.y = 1.02
	add_child(_floating_root)
	_mesh("CoreHalo", _torus_mesh(0.31, 0.48), _material(color, 0.74, true), Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0), _floating_root)
	match pickup_type:
		TYPE_SPEED_BURST:
			_build_speed_icon(color)
		TYPE_RAPID_MARKER:
			_build_marker_icon(color)
		_:
			_build_fill_icon(color)

	_active_label = _label("PickupName", Vector3(0.0, 1.88, 0.0), display_name(pickup_type), color, 38)
	_detail_label = _label("PickupDetail", Vector3(0.0, 1.61, 0.0), detail_text(pickup_type), Color("e9f7ff"), 23)
	_countdown_label = _label("PickupCountdown", Vector3(0.0, 0.58, 0.0), "RECHARGING", Color("9eb3c2"), 25)
	_countdown_label.visible = false

	_collection_audio = AudioStreamPlayer3D.new()
	_collection_audio.name = "CollectionAudio"
	_collection_audio.stream = FriendlyAudio.ui_confirm()
	_collection_audio.bus = &"Effects"
	_collection_audio.volume_db = -7.5
	_collection_audio.max_distance = 18.0
	_collection_audio.unit_size = 4.0
	add_child(_collection_audio)


func _build_fill_icon(color: Color) -> void:
	_mesh("FillCanister", _cylinder_mesh(0.23, 0.58), _material(Color("e8f7ff"), 0.98), Vector3.ZERO, Vector3.ZERO, _floating_root)
	_mesh("FillBand", _cylinder_mesh(0.25, 0.17), _material(color, 0.98, true), Vector3(0.0, 0.02, 0.0), Vector3.ZERO, _floating_root)
	for side in [-1.0, 1.0]:
		_mesh("FillBall%s" % str(side), _sphere_mesh(0.13), _material(color.lightened(0.12), 0.98, true), Vector3(0.34 * side, -0.05, 0.0), Vector3.ZERO, _floating_root)


func _build_speed_icon(color: Color) -> void:
	for index in 3:
		var chevron := _mesh("SpeedChevron%d" % index, _box_mesh(Vector3(0.46, 0.11, 0.16)), _material(color.lightened(float(index) * 0.08), 0.98, true), Vector3(0.0, 0.19 - float(index) * 0.19, 0.0), Vector3(0.0, 0.0, -0.42), _floating_root)
		chevron.position.x = -0.08 + float(index) * 0.08
	_mesh("SpeedCore", _sphere_mesh(0.17), _material(Color("eafff6"), 0.98, true), Vector3(-0.2, -0.03, 0.0), Vector3.ZERO, _floating_root)


func _build_marker_icon(color: Color) -> void:
	_mesh("RapidBody", _box_mesh(Vector3(0.22, 0.24, 0.62)), _material(Color("172b3b"), 0.98), Vector3(0.0, -0.04, 0.0), Vector3.ZERO, _floating_root)
	_mesh("RapidBarrel", _cylinder_mesh(0.055, 0.58), _material(color, 0.98, true), Vector3(0.0, -0.02, -0.55), Vector3(PI * 0.5, 0.0, 0.0), _floating_root)
	_mesh("RapidHopper", _sphere_mesh(0.22), _material(color.lightened(0.12), 0.98, true), Vector3(0.0, 0.25, -0.05), Vector3.ZERO, _floating_root)
	_mesh("RapidGrip", _box_mesh(Vector3(0.13, 0.36, 0.18)), _material(Color("172b3b"), 0.98), Vector3(0.0, -0.28, 0.08), Vector3(0.18, 0.0, 0.0), _floating_root)


func _mesh(
		item_name: String,
		mesh: Mesh,
		material: Material,
		item_position: Vector3,
		item_rotation: Vector3 = Vector3.ZERO,
		parent: Node3D = self
	) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = item_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = item_position
	instance.rotation = item_rotation
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _label(item_name: String, item_position: Vector3, text: String, color: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.name = item_name
	label.position = item_position
	label.text = text
	label.modulate = color
	label.font_size = font_size
	label.outline_size = 7
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.fixed_size = false
	label.pixel_size = 0.005
	label.render_priority = 2
	add_child(label)
	return label


func _material(color: Color, alpha: float, emission: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, alpha)
	material.metallic = 0.08
	material.roughness = 0.4
	if alpha < 0.999:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission:
		material.emission_enabled = true
		material.emission = color * 0.78
		material.emission_energy_multiplier = 1.15
	return material


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _cylinder_mesh(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return mesh


func _sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


func _torus_mesh(inner_radius: float, outer_radius: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = 16
	mesh.ring_segments = 8
	return mesh
