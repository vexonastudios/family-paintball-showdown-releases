class_name PaintballGraphicsProfile
extends RefCounted
## Explicit quality profiles. Numeric IDs 0-2 remain stable for existing saves.

const PERFORMANCE := 0
const BALANCED := 1
const QUALITY := 2
const VERY_LOW := 3


static func quality_order() -> Array[int]:
	return [VERY_LOW, PERFORMANCE, BALANCED, QUALITY]


static func is_valid_quality(value: int) -> bool:
	return value in quality_order()


static func quality_name(value: int) -> String:
	match value:
		VERY_LOW:
			return "Very Low"
		PERFORMANCE:
			return "Performance"
		QUALITY:
			return "Quality"
		_:
			return "Balanced"


static func apply_scene(scene_root: Node3D) -> void:
	var quality := BALANCED
	var settings := scene_root.get_node_or_null("/root/SettingsManager")
	if settings != null:
		var requested := int(settings.get("graphics_quality"))
		quality = requested if is_valid_quality(requested) else BALANCED
	if DisplayServer.get_name() == "headless":
		quality = VERY_LOW
	var has_shadows := quality == BALANCED or quality == QUALITY
	var sun := scene_root.get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = has_shadows
		sun.directional_shadow_max_distance = 42.0 if quality == BALANCED else 60.0
		sun.shadow_blur = 1.25 if quality == BALANCED else 1.75
	var environment_node := scene_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if environment_node != null and environment_node.environment != null:
		environment_node.environment = environment_node.environment.duplicate(true) as Environment
		var environment := environment_node.environment
		environment.fog_enabled = quality == BALANCED or quality == QUALITY
		environment.ssao_enabled = quality == QUALITY
		# Preserve readability on old PCs while allowing the shadowed profiles to
		# use darker contact values and stronger sky reflection for real depth.
		match quality:
			VERY_LOW:
				environment.ambient_light_energy = 0.62
				environment.ambient_light_sky_contribution = 0.48
				environment.adjustment_contrast = 1.03
			PERFORMANCE:
				environment.ambient_light_energy = 0.54
				environment.ambient_light_sky_contribution = 0.56
				environment.adjustment_contrast = 1.05
			BALANCED:
				environment.ambient_light_energy = 0.44
				environment.ambient_light_sky_contribution = 0.7
				environment.adjustment_contrast = 1.09
				environment.fog_density = 0.0016
			_:
				environment.ambient_light_energy = 0.4
				environment.ambient_light_sky_contribution = 0.78
				environment.adjustment_contrast = 1.11
				environment.fog_density = 0.0019
				environment.fog_sun_scatter = 0.14
	for child in scene_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		var transient_effect := mesh_instance.name in [&"SplatMesh", &"BallMesh", &"PaintPuff"]
		mesh_instance.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if has_shadows and not transient_effect
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		match quality:
			VERY_LOW:
				mesh_instance.lod_bias = 0.55
				if mesh_instance.visibility_range_end <= 0.0 or mesh_instance.visibility_range_end > 38.0:
					mesh_instance.visibility_range_end = 38.0
			PERFORMANCE:
				mesh_instance.lod_bias = 0.72
				if mesh_instance.visibility_range_end <= 0.0 or mesh_instance.visibility_range_end > 55.0:
					mesh_instance.visibility_range_end = 55.0
			BALANCED:
				mesh_instance.lod_bias = 0.9
			_:
				mesh_instance.lod_bias = 1.0
