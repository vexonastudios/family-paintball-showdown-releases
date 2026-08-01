extends Node
## Persistent UI audio player. Buttons register presentation-only callbacks while
## this autoload survives scene changes long enough for confirmation cues to finish.

const BACK_WORDS := ["BACK", "LEAVE", "QUIT", "EXIT", "RETURN", "CANCEL"]
const HOVER_THROTTLE_MSEC := 55

var _hover_player: AudioStreamPlayer
var _action_player: AudioStreamPlayer
var _last_hover_msec: int = -HOVER_THROTTLE_MSEC


func _ready() -> void:
	FriendlyAudio.prewarm_final_assets()
	_hover_player = AudioStreamPlayer.new()
	_hover_player.name = "HoverAudio"
	_hover_player.bus = &"Effects"
	_hover_player.volume_db = -4.0
	add_child(_hover_player)
	_action_player = AudioStreamPlayer.new()
	_action_player.name = "ActionAudio"
	_action_player.bus = &"Effects"
	_action_player.volume_db = -2.0
	add_child(_action_player)


func register_control_tree(root_control: Control) -> void:
	if not is_instance_valid(root_control):
		return
	_register_buttons(root_control)
	var callback := Callable(self, &"_on_control_child_added")
	if not root_control.child_entered_tree.is_connected(callback):
		root_control.child_entered_tree.connect(callback)


func stop_for_tests() -> void:
	_hover_player.stop()
	_action_player.stop()
	_hover_player.stream = null
	_action_player.stream = null


func _on_control_child_added(child: Node) -> void:
	if child is Control:
		call_deferred(&"_register_buttons", child as Control)


func _register_buttons(root_control: Control) -> void:
	var candidates: Array[Node] = []
	if root_control is BaseButton:
		candidates.append(root_control)
	candidates.append_array(root_control.find_children("*", "BaseButton", true, false))
	for candidate in candidates:
		var button := candidate as BaseButton
		if button == null:
			continue
		var hover_callback := Callable(self, &"_on_button_hovered").bind(button)
		if not button.mouse_entered.is_connected(hover_callback):
			button.mouse_entered.connect(hover_callback)
		if not button.focus_entered.is_connected(hover_callback):
			button.focus_entered.connect(hover_callback)
		var down_callback := Callable(self, &"_on_button_down").bind(button)
		if not button.button_down.is_connected(down_callback):
			button.button_down.connect(down_callback)


func _on_button_hovered(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _last_hover_msec < HOVER_THROTTLE_MSEC:
		return
	_last_hover_msec = now
	_hover_player.stream = FriendlyAudio.ui_hover()
	_hover_player.pitch_scale = 1.0
	_hover_player.play()


func _on_button_down(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	_action_player.stream = FriendlyAudio.ui_back() if _is_back_action(button) else FriendlyAudio.ui_confirm()
	_action_player.pitch_scale = 1.0
	_action_player.play()


func _is_back_action(button: BaseButton) -> bool:
	var label: String = str(button.get("text")).to_upper()
	for word in BACK_WORDS:
		if label.contains(word):
			return true
	return false
