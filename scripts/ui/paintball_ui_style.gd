class_name PaintballUIStyle
extends RefCounted
## Programmatic theme helpers shared by menu screens and reusable UI components.

const COLOR_PANEL := Color("0b1726e8")
const COLOR_PANEL_DARK := Color("07111dec")
const COLOR_TEXT := Color("f4f8ff")
const COLOR_MUTED := Color("9eb3ca")
const COLOR_BLUE := Color("42caff")
const COLOR_GREEN := Color("66e0a3")
const COLOR_ORANGE := Color("ffb24d")
const COLOR_PURPLE := Color("9e86ff")
const COLOR_YELLOW := Color("ffd45e")
const COLOR_ERROR := Color("ff6f7d")
const COLOR_BORDER := Color("6f8fad66")


static func apply_network_menu(root: Control) -> void:
	var menu_theme := Theme.new()
	var interface_font := SystemFont.new()
	interface_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI Semibold", "Segoe UI"])
	menu_theme.default_font = interface_font
	menu_theme.default_font_size = 16
	root.theme = menu_theme
	var profile_panel := root.get_node("%ProfilePanel") as PanelContainer
	var status_panel := root.get_node("%StatusPanel") as PanelContainer
	var update_panel := root.get_node("%UpdatePanel") as PanelContainer
	var profile_style := make_panel_style(Color("081728f7"), Color("ffd45ed9"), 14)
	profile_style.border_width_left = 3
	profile_style.shadow_size = 7
	profile_panel.add_theme_stylebox_override(&"panel", profile_style)
	var status_style := make_panel_style(COLOR_PANEL_DARK, Color("7998b84d"), 10)
	status_style.shadow_size = 4
	status_panel.add_theme_stylebox_override(&"panel", status_style)
	update_panel.add_theme_stylebox_override(&"panel", make_panel_style(Color("091522f5"), Color("66e0a399"), 14))
	var main_card_style := make_panel_style(Color("081321ed"), Color("58799b80"), 18)
	main_card_style.shadow_size = 6
	(root.get_node("%MainCard") as PanelContainer).add_theme_stylebox_override(&"panel", main_card_style)
	for node_name in [&"HostCard", &"FindCard", &"LobbyCard"]:
		var panel := root.get_node("%%%s" % node_name) as PanelContainer
		panel.add_theme_stylebox_override(&"panel", make_panel_style(Color("091522f2"), Color("5c7fa270"), 16))
	(root.get_node("%ManualJoinCard") as PanelContainer).add_theme_stylebox_override(
		&"panel", make_panel_style(Color("101f31dd"), Color("4ac8ff55"), 10)
	)
	(root.get_node("%ConnectionHelpPanel") as PanelContainer).add_theme_stylebox_override(
		&"panel", make_panel_style(Color("091522fa"), Color("4ac8ffaa"), 16)
	)
	(root.get_node("%MatchSettingsPanel") as PanelContainer).add_theme_stylebox_override(
		&"panel", make_panel_style(Color("101f31e8"), Color("5c7fa266"), 12)
	)
	var network_badge := root.get_node("SafeMargin/Layout/Header/NetworkBadge") as Label
	network_badge.add_theme_stylebox_override(&"normal", make_badge_style())

	style_button(root.get_node("%HostPageButton") as Button, COLOR_YELLOW, true, true)
	style_button(root.get_node("%FindPageButton") as Button, COLOR_BLUE, false, false)
	style_button(root.get_node("%LearnToPlayButton") as Button, COLOR_GREEN, false, false)
	style_compact_button(root.get_node("%WalkthroughMapOption") as Button, COLOR_PURPLE)
	style_button(root.get_node("%WalkthroughButton") as Button, COLOR_PURPLE, false, false)
	style_button(root.get_node("%PracticeBotsButton") as Button, COLOR_GREEN, false, false)
	style_button(root.get_node("%JoinIpButton") as Button, COLOR_ORANGE, true, true)
	style_button(root.get_node("%SettingsButton") as Button, COLOR_GREEN, false, false)
	style_button(root.get_node("%ConnectionHelpButton") as Button, COLOR_BLUE, false, false)
	style_button(root.get_node("%CopyAddressButton") as Button, COLOR_BLUE, true, true)
	style_button(root.get_node("%CloseConnectionHelpButton") as Button, Color("7890a8"), false, false)
	style_button(root.get_node("%QuitButton") as Button, Color("7890a8"), false, false)
	style_compact_button(root.get_node("%UpdateActionButton") as Button, COLOR_GREEN)
	style_compact_button(root.get_node("%UpdateReleaseButton") as Button, COLOR_BLUE)
	style_compact_button(root.get_node("%UpdateLaterButton") as Button, Color("7890a8"))
	style_button(root.get_node("%HostNowButton") as Button, COLOR_GREEN, true, true)
	style_button(root.get_node("%HostBackButton") as Button, Color("7890a8"), false, false)
	style_button(root.get_node("%RefreshButton") as Button, COLOR_BLUE, false, false)
	style_button(root.get_node("%JoinSelectedButton") as Button, COLOR_BLUE, true, true)
	style_button(root.get_node("%FindBackButton") as Button, Color("7890a8"), false, false)
	style_button(root.get_node("%StartMatchButton") as Button, COLOR_YELLOW, true, true)
	style_button(root.get_node("%LeaveLobbyButton") as Button, Color("7890a8"), false, false)
	style_compact_button(root.get_node("%MoveAutoButton") as Button, Color("92a6b9"))
	style_compact_button(root.get_node("%MoveRedButton") as Button, Color("ff7180"))
	style_compact_button(root.get_node("%MoveBlueButton") as Button, Color("65c7ff"))
	style_compact_button(root.get_node("%ModeOption") as Button, COLOR_BLUE)
	style_compact_button(root.get_node("%MapOption") as Button, COLOR_GREEN)

	for edit_name in [&"PlayerNameEdit", &"IpEdit", &"ServerNameEdit"]:
		style_line_edit(root.get_node("%%%s" % edit_name) as LineEdit)
	var player_name_edit := root.get_node("%PlayerNameEdit") as LineEdit
	player_name_edit.add_theme_stylebox_override(&"normal", make_input_style(Color("07121ff7"), Color("ffd45e99")))
	player_name_edit.add_theme_stylebox_override(&"focus", make_input_style(Color("152237fa"), COLOR_YELLOW))
	for spin_name in [&"MaxPlayersSpin", &"TimeLimitSpin", &"ScoreLimitSpin", &"RespawnDelaySpin", &"RoundCountSpin"]:
		var spin := root.get_node("%%%s" % spin_name) as SpinBox
		style_line_edit(spin.get_line_edit())
	for list_name in [&"ServerList", &"LobbyList"]:
		style_item_list(root.get_node("%%%s" % list_name) as ItemList)


static func style_button(
		button: Button,
		color: Color,
		dark_text: bool = false,
		filled: bool = true
	) -> void:
	var normal_background := color if filled else Color("0b1726e6")
	var hover_background := color.lightened(0.08) if filled else Color(color, 0.24)
	var pressed_background := color.darkened(0.22) if filled else Color(color, 0.38)
	var text_color := Color("07111d") if dark_text else COLOR_TEXT
	button.add_theme_font_size_override(&"font_size", 17)
	button.add_theme_color_override(&"font_color", text_color)
	button.add_theme_color_override(&"font_hover_color", Color("07111d") if dark_text else Color.WHITE)
	button.add_theme_color_override(&"font_pressed_color", text_color)
	button.add_theme_color_override(&"font_disabled_color", Color("8295a6"))
	button.add_theme_stylebox_override(&"normal", make_button_style(normal_background, Color(color, 0.72), 1))
	button.add_theme_stylebox_override(&"hover", make_button_style(hover_background, color.lightened(0.22), 2))
	button.add_theme_stylebox_override(&"pressed", make_button_style(pressed_background, color, 2))
	button.add_theme_stylebox_override(&"disabled", make_button_style(Color("152333dd"), Color("4c607455"), 1))
	var focus := make_button_style(Color(0, 0, 0, 0), COLOR_TEXT, 2)
	focus.border_color = COLOR_TEXT
	button.add_theme_stylebox_override(&"focus", focus)


static func style_compact_button(button: Button, color: Color) -> void:
	style_button(button, color, false, false)
	button.add_theme_font_size_override(&"font_size", 14)
	for style_name in [&"normal", &"hover", &"pressed", &"disabled"]:
		var compact := button.get_theme_stylebox(style_name).duplicate() as StyleBoxFlat
		compact.content_margin_left = 9.0
		compact.content_margin_right = 9.0
		compact.content_margin_top = 6.0
		compact.content_margin_bottom = 6.0
		button.add_theme_stylebox_override(style_name, compact)


static func style_line_edit(edit: LineEdit) -> void:
	edit.add_theme_font_size_override(&"font_size", 17)
	edit.add_theme_color_override(&"font_color", COLOR_TEXT)
	edit.add_theme_color_override(&"font_placeholder_color", COLOR_MUTED.darkened(0.15))
	edit.add_theme_stylebox_override(&"normal", make_input_style(Color("07121fee"), Color("57738d88")))
	edit.add_theme_stylebox_override(&"focus", make_input_style(Color("0b1c2df5"), COLOR_BLUE))


static func style_item_list(list: ItemList) -> void:
	list.add_theme_font_size_override(&"font_size", 18)
	list.add_theme_color_override(&"font_color", COLOR_TEXT)
	list.add_theme_color_override(&"font_selected_color", Color("07131f"))
	list.add_theme_stylebox_override(&"panel", make_input_style(Color("07121fee"), Color("57738d88")))
	list.add_theme_stylebox_override(&"selected", make_input_style(COLOR_BLUE, COLOR_BLUE.lightened(0.15)))
	list.add_theme_stylebox_override(&"selected_focus", make_input_style(COLOR_BLUE, COLOR_TEXT))


static func make_panel_style(background: Color, border: Color, radius: int = 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = border
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.shadow_color = Color("00000066")
	style.shadow_size = 10
	return style


static func make_button_style(background: Color, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = 9
	style.corner_radius_top_right = 9
	style.corner_radius_bottom_left = 9
	style.corner_radius_bottom_right = 9
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	style.shadow_color = Color("00000055")
	style.shadow_size = 5
	return style


static func make_input_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := make_panel_style(background, border)
	style.corner_radius_top_left = 9
	style.corner_radius_top_right = 9
	style.corner_radius_bottom_left = 9
	style.corner_radius_bottom_right = 9
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


static func make_badge_style() -> StyleBoxFlat:
	var style := make_panel_style(Color("071522bb"), Color("66e0a355"), 8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	style.shadow_size = 4
	return style
