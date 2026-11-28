extends RefCounted

const SURFACE := Color("#101820")
const ELEVATED := Color("#1c2833")
const DEEP := Color("#0a1118")
const TEXT := Color("#eaf2f8")
const MUTED := Color("#a8b8c5")
const CYAN := Color("#4ed6e8")
const AMBER := Color("#ff9361")
const WARNING := Color("#f5c451")
const ERROR := Color("#ff6678")
const LINE := Color("#3d5363")


static func panel(background: Color, border: Color = LINE, inset: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = inset
	style.content_margin_bottom = inset
	return style


static func _button(style: Theme, name: StringName, background: Color, foreground: Color) -> void:
	style.set_type_variation(name, &"Button")
	style.set_stylebox(&"normal", name, panel(background, LINE, 12))
	style.set_stylebox(&"hover", name, panel(background.lightened(0.17), CYAN, 12))
	var pressed := panel(Color("#285766"), CYAN, 12)
	if name == &"ConsoleTab":
		pressed.border_width_left = 4
	style.set_stylebox(&"pressed", name, pressed)
	style.set_stylebox(&"disabled", name, panel(Color("#18222b"), LINE, 12))
	var focus := panel(Color.TRANSPARENT, WARNING)
	focus.set_border_width_all(2)
	focus.draw_center = false
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	style.set_stylebox(&"focus", name, focus)
	style.set_color(&"font_color", name, foreground)
	style.set_color(&"font_hover_color", name, foreground)
	style.set_color(&"font_focus_color", name, foreground)
	style.set_color(&"font_pressed_color", name, TEXT)
	style.set_color(&"font_disabled_color", name, MUTED)


static func build() -> Theme:
	var style := Theme.new()
	style.default_font_size = 16
	style.set_color(&"font_color", &"Label", TEXT)
	style.set_stylebox(&"panel", &"PanelContainer", panel(ELEVATED, LINE, 16))
	_button(style, &"ConsoleButton", ELEVATED, TEXT)
	_button(style, &"ConsolePrimary", CYAN, DEEP)
	_button(style, &"ConsoleTab", SURFACE, MUTED)
	style.set_stylebox(&"background", &"ProgressBar", panel(DEEP, LINE))
	style.set_stylebox(&"fill", &"ProgressBar", panel(Color("#328392"), CYAN))
	return style
