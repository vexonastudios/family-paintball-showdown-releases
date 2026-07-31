class_name PaintballGraphicsProfile
extends RefCounted
## Small, explicit quality ladder. All tiers keep one directional light and avoid
## runtime particles; higher tiers add depth cues without changing gameplay.

const PERFORMANCE := 0
const BALANCED := 1
const QUALITY := 2


static func apply_scene(scene_root: Node3D) -> void:
	var quality := BALANCED
	var settings := scene_root.get_node_or_null("/root/SettingsManager")
	if settings != null:
		quality = clampi(int(settings.get("graphics_quality")), PERFORMANCE, QUALITY)
	if DisplayServer.get_name() == "headless":
		quality = PERFORMANCE
	var sun := scene_root.get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = quality >= BALANCED
		sun.directional_shadow_max_distance = 42.0 if quality == BALANCED else 60.0
		sun.shadow_blur = 1.25 if quality == BALANCED else 1.75
	var environment_node := scene_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if environment_node != null and environment_node.environment != null:
		environment_node.environment = environment_node.environment.duplicate(true) as Environment
		var environment := environment_node.environment
		environment.fog_enabled = quality >= BALANCED
		environment.ssao_enabled = quality >= QUALITY
	for child in scene_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		var transient_effect := mesh_instance.name in [&"SplatMesh", &"BallMesh", &"PaintPuff"]
		mesh_instance.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if quality >= BALANCED and not transient_effect
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		mesh_instance.lod_bias = 0.72 if quality == PERFORMANCE else (0.9 if quality == BALANCED else 1.0)
		if quality == PERFORMANCE and mesh_instance.visibility_range_end > 55.0:
			mesh_instance.visibility_range_end = 55.0
