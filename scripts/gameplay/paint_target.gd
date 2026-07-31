class_name PaintTarget
extends StaticBody3D
## Cheerful practice target. The game authority awards tags; this node only reports
## a valid hit and plays colorful, non-harmful feedback.

signal tagged(target: PaintTarget, paint_color: Color)

@export var target_label: String = "Practice Pal"
@export var jersey_color: Color = Color("ffca3a")

var tag_count: int = 0
var _jersey_material: StandardMaterial3D
var _reaction_tween: Tween = null

@onready var visuals: Node3D = $Visuals
@onready var jersey: MeshInstance3D = $Visuals/Jersey
@onready var name_label: Label3D = $Visuals/NameLabel
@onready var feedback_label: Label3D = $Visuals/FeedbackLabel
@onready var feedback_timer: Timer = $FeedbackTimer
@onready var feedback_audio: AudioStreamPlayer3D = $FeedbackAudio


func _ready() -> void:
	add_to_group(&"paint_targets")
	_jersey_material = StandardMaterial3D.new()
	_jersey_material.albedo_color = jersey_color
	_jersey_material.roughness = 0.82
	jersey.material_override = _jersey_material
	name_label.text = target_label
	feedback_label.visible = false
	feedback_timer.timeout.connect(_on_feedback_timer_timeout)
	feedback_audio.stream = FriendlyAudio.tagged_chime()


func receive_paintball_hit(
		_world_position: Vector3,
		_normal: Vector3,
		paint_color: Color,
		_shooter: CollisionObject3D
	) -> bool:
	tag_count += 1
	_jersey_material.albedo_color = paint_color
	feedback_label.text = "TAGGED!"
	feedback_label.modulate = paint_color.lightened(0.35)
	feedback_label.visible = true
	feedback_timer.start()
	feedback_audio.play()
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	visuals.rotation.z = 0.0
	_reaction_tween = create_tween()
	_reaction_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reaction_tween.tween_property(visuals, "rotation:z", deg_to_rad(7.0), 0.09)
	_reaction_tween.tween_property(visuals, "rotation:z", deg_to_rad(-4.0), 0.11)
	_reaction_tween.tween_property(visuals, "rotation:z", 0.0, 0.12)
	tagged.emit(self, paint_color)
	return true


func reset_target() -> void:
	tag_count = 0
	feedback_timer.stop()
	feedback_audio.stop()
	feedback_label.visible = false
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	visuals.rotation.z = 0.0
	_jersey_material.albedo_color = jersey_color


func _on_feedback_timer_timeout() -> void:
	feedback_label.visible = false
	_jersey_material.albedo_color = jersey_color
