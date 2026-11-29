extends VBoxContainer

const Graphics := preload("res://scripts/ui/settings/graphics_preferences.gd")
const Audio := preload("res://scripts/audio/session_audio.gd")
const Kit := preload("res://scripts/ui/components/console_kit.gd")
const Palette := preload("res://scenes/ui/theme/console_theme.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const Shortcuts := preload("res://scripts/save/settings/shortcut_catalog.gd")

signal preferences_changed

var settings: Settings
var first_focus: Control
var _status: Label
var _capture: StringName
var _buttons: Dictionary[StringName, Button] = {}
var _scale: OptionButton
var _motion: CheckButton
var _edge: CheckButton
var _quality: OptionButton
var _resolution: OptionButton
var _shadows: CheckButton
var _volumes: Dictionary[StringName, HSlider] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	assert(settings != null)
	add_child(Kit.body_text("Drag to select units, Shift-click to extend selection, and right-click to issue a contextual order. Scroll to zoom."))
	add_child(Kit.body_text("Tab moves between controls. Escape cancels placement, remapping or the current panel."))
	var preferences := Kit.row(10)
	add_child(preferences)
	preferences.add_child(Kit.label("Interface scale"))
	_scale = OptionButton.new()
	for value: int in Settings.UI_SCALES:
		_scale.add_item("%d%%" % value)
	_scale.item_selected.connect(func(index: int) -> void:
		settings.ui_scale = Settings.UI_SCALES[index]
		_save()
	)
	preferences.add_child(_scale)
	first_focus = _scale
	_motion = _add_toggle(preferences, "Reduced motion", func(value: bool) -> void:
		settings.reduced_motion = value
		_save()
	)
	_edge = _add_toggle(preferences, "Edge panning", func(value: bool) -> void:
		settings.edge_scroll = value
		_save()
	)
	add_child(Kit.label("Keyboard shortcuts", 20))
	_status = Kit.body_text("Select a shortcut, then press a key. Browser and menu shortcuts stay available.", Palette.CYAN)
	add_child(_status)
	var mappings := GridContainer.new()
	mappings.columns = 2
	mappings.add_theme_constant_override("h_separation", 16)
	add_child(mappings)
	for action: StringName in settings.shortcut_actions():
		var row := Kit.row(8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mappings.add_child(row)
		row.add_child(Kit.label(Shortcuts.label(action), 14))
		Kit.fill(row)
		var button := Kit.button("")
		button.custom_minimum_size = Vector2(96, 36)
		button.pressed.connect(_begin_capture.bind(action))
		row.add_child(button)
		_buttons[action] = button
	_build_graphics()
	add_child(Kit.label("Audio", 20))
	for channel: StringName in Settings.DEFAULT_VOLUMES:
		_add_volume(channel)
	var reset := Kit.button("Restore defaults")
	reset.pressed.connect(func() -> void:
		settings.restore_defaults()
		_capture = &""
		_refresh()
		_save()
	)
	add_child(reset)
	_refresh()


func _input(event: InputEvent) -> void:
	if _capture.is_empty() or not is_visible_in_tree() or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var binding := Shortcuts.from_event(key)
	if binding.keycode in [KEY_SHIFT, KEY_ALT, KEY_CTRL, KEY_META]:
		return
	get_viewport().set_input_as_handled()
	var action := _capture
	if binding.keycode == KEY_ESCAPE:
		_capture = &""
		_refresh()
		_status.text = "Remapping cancelled."
		return
	var problem := settings.set_shortcut(action, [binding])
	if not problem.is_empty():
		_status.text = problem + " Try another key or press Escape."
		return
	_capture = &""
	_refresh()
	_save()


func _begin_capture(action: StringName) -> void:
	_capture = action
	_refresh()
	_status.text = "Press a new shortcut for %s. Escape cancels." % Shortcuts.label(action)


func _add_toggle(parent: Control, caption: String, changed: Callable) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = caption
	toggle.custom_minimum_size.y = 38
	toggle.toggled.connect(changed)
	parent.add_child(toggle)
	return toggle


func _build_graphics() -> void:
	add_child(Kit.label("Graphics", 20))
	var row := Kit.row(10)
	add_child(row)
	row.add_child(Kit.label("Preset"))
	_quality = OptionButton.new()
	_quality.accessibility_name = "Graphics preset"
	for caption: String in Settings.QUALITY_PRESETS:
		_quality.add_item(caption)
	_quality.item_selected.connect(func(index: int) -> void:
		settings.apply_quality_preset(index)
		_refresh_graphics()
		_save()
	)
	row.add_child(_quality)
	row.add_child(Kit.label("3D resolution"))
	_resolution = OptionButton.new()
	_resolution.accessibility_name = "3D resolution"
	for value: int in Settings.RENDER_SCALES:
		_resolution.add_item("%d%%" % value)
	_resolution.item_selected.connect(func(index: int) -> void:
		settings.render_scale = Settings.RENDER_SCALES[index]
		_save()
	)
	row.add_child(_resolution)
	_shadows = _add_toggle(row, "Shadows", func(value: bool) -> void:
		settings.shadows = value
		_save()
	)


func _refresh_graphics() -> void:
	_quality.select(settings.quality)
	_resolution.select(Settings.RENDER_SCALES.find(settings.render_scale))
	_shadows.set_pressed_no_signal(settings.shadows)


func _add_volume(channel: StringName) -> void:
	var row := Kit.row(10)
	add_child(row)
	var caption := Kit.label(String(channel), 15)
	caption.custom_minimum_size.x = 100
	row.add_child(caption)
	var slider := HSlider.new()
	slider.max_value = 100
	slider.step = 5
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.accessibility_name = "%s volume" % channel
	row.add_child(slider)
	var amount := Kit.label("", 14)
	amount.custom_minimum_size.x = 53
	row.add_child(amount)
	slider.value_changed.connect(func(level: float) -> void:
		settings.set_volume(channel, int(level))
		amount.text = "%d%%" % int(level)
		_save()
	)
	slider.set_meta(&"volume_caption", amount)
	_volumes[channel] = slider


func _refresh() -> void:
	_scale.select(Settings.UI_SCALES.find(settings.ui_scale))
	_motion.set_pressed_no_signal(settings.reduced_motion)
	_edge.set_pressed_no_signal(settings.edge_scroll)
	_refresh_graphics()
	for channel in _volumes:
		var slider := _volumes[channel]
		var amount: Label = slider.get_meta(&"volume_caption")
		var level := settings.volume(channel)
		slider.set_value_no_signal(level)
		amount.text = "%d%%" % level
	for action in _buttons:
		var captions: PackedStringArray = []
		for binding: Dictionary in settings.shortcut_bindings(action):
			captions.append(Shortcuts.describe(binding))
		_buttons[action].text = "Press a key" if action == _capture else " / ".join(captions)


func _save() -> void:
	Graphics.apply(get_viewport(), settings)
	Audio.current(get_tree()).apply_settings(settings)
	Audio.current(get_tree()).interface_cue(&"confirm")
	if settings.save_settings() == OK:
		_status.text = "Settings saved."
	else:
		_status.text = "Browser storage is unavailable. Changes apply to this session."
	preferences_changed.emit()
