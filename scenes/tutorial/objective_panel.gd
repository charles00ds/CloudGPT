extends PanelContainer

const Objectives := preload("res://scripts/tutorial/objectives.gd")
const Kit := preload("res://scripts/ui/components/console_kit.gd")
const Palette := preload("res://scenes/ui/theme/console_theme.gd")

var _heading := Label.new()
var _hint := Label.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", Palette.panel(Color("#101820ed"), Palette.CYAN, 7))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(13, 64)
	custom_minimum_size.x = 325
	var copy := Kit.column(3)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(copy)
	_heading.add_theme_font_size_override(&"font_size", 16)
	_heading.add_theme_color_override(&"font_color", Palette.CYAN)
	copy.add_child(_heading)
	_hint.custom_minimum_size.x = 311
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.add_theme_color_override(&"font_color", Palette.TEXT)
	copy.add_child(_hint)
	show_step(Objectives.Step.SELECT)


func show_step(step: Objectives.Step) -> void:
	if step >= Objectives.Step.COMPLETE:
		hide()
		return
	var lesson: Array = Objectives.LESSONS[step]
	_heading.text = "%d / %d   %s" % [step + 1, Objectives.LESSONS.size(), lesson[0]]
	_hint.text = lesson[1]
