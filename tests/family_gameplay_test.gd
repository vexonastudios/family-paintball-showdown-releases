extends SceneTree
## Fast validation for family height/portrait profiles and the crouching body shape.

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Family] Starting profile and crouch checks")
	_check(PaintballFamilyProfile.sanitize_height_cm(20) == 100, "Height input is host-clamped at the lower bound")
	_check(PaintballFamilyProfile.sanitize_height_cm(300) == 210, "Height input is host-clamped at the upper bound")
	_check(PaintballFamilyProfile.format_height(100) == "3' 3\"", "Minimum family height is presented in feet and inches")
	_check(PaintballFamilyProfile.format_height(168) == "5' 6\"", "Typical family height is presented in feet and inches")
	_check(PaintballFamilyProfile.format_height(210) == "6' 11\"", "Maximum family height is presented in feet and inches")
	_check(PaintballFamilyProfile.height_inches_to_cm(66) == 168, "Feet-and-inches selection converts to the internal centimeter value")
	_check(
		PaintballFamilyProfile.max_height_inches() - PaintballFamilyProfile.min_height_inches() + 1 == 45,
		"Height selector exposes every valid whole-inch family height"
	)
	_check(is_equal_approx(PaintballFamilyProfile.gameplay_height(100, true), 1.50), "Shortest family profile maps to the safe gameplay minimum")
	_check(is_equal_approx(PaintballFamilyProfile.gameplay_height(210, true), 1.85), "Tallest family profile maps to the safe gameplay maximum")
	_check(is_equal_approx(PaintballFamilyProfile.gameplay_height(100, false), 1.75), "Normalized mode gives every player the standard height")
	_check(InputMap.has_action(&"crouch"), "Crouch input action is registered")
	var crouch_keys := InputMap.action_get_events(&"crouch").filter(func(event: InputEvent) -> bool: return event is InputEventKey)
	_check(crouch_keys.size() >= 2, "Crouch supports both C and Ctrl alongside controller input")

	var source := Image.create_empty(160, 100, false, Image.FORMAT_RGBA8)
	source.fill(Color("65c7ff"))
	var portrait := PaintballFamilyProfile.sanitize_portrait_bytes(source.save_png_to_buffer())
	_check(not portrait.is_empty(), "A local image is cropped and encoded as a LAN portrait")
	_check(portrait.size() <= PaintballFamilyProfile.MAX_PORTRAIT_BYTES, "Portrait payload respects the network size cap")
	var prepared := Image.new()
	_check(prepared.load_png_from_buffer(portrait) == OK, "Processed portrait remains a valid PNG")
	if not prepared.is_empty():
		_check(prepared.get_width() == PaintballFamilyProfile.PORTRAIT_SIZE, "Portrait is resized to the fixed profile resolution")
		_check(prepared.get_pixel(0, 0).a < 0.05, "Portrait corners are transparent for the circular badge")
		_check(prepared.get_pixel(48, 48).a > 0.95, "Portrait center remains visible")

	var profile := PaintballLobbyRoster.make_profile("Kid", {
		"height_cm": 40,
		"portrait_png": portrait,
	}, 3)
	_check(int(profile.get("height_cm", 0)) == 100, "Lobby authority sanitizes profile height")
	_check(str(profile.get("portrait_id", "")).length() == 16, "Lobby profile identifies the sanitized portrait")

	var packed := load("res://scenes/player/player.tscn") as PackedScene
	var player := packed.instantiate() as PaintballPlayer
	player.configure_family_profile(100, true, portrait)
	root.add_child(player)
	await process_frame
	var capsule := (player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	_check(is_equal_approx(capsule.height, 1.50), "Standing collision capsule follows the family height profile")
	var standing_eye := (player.get_node("Head") as Node3D).position.y
	player.call(&"_update_crouch", 1.0, true)
	_check(player.is_crouching, "Crouch state activates while the input is held")
	_check(capsule.height < 1.1, "Crouching reduces the authoritative collision capsule")
	_check((player.get_node("Head") as Node3D).position.y < standing_eye, "Crouching lowers the first-person viewpoint")
	player.queue_free()

	if _failures.is_empty():
		print("[Family] All profile and crouch checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  PASS: ", description)
	else:
		_failures.append(description)
