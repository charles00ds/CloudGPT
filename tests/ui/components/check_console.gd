extends SceneTree

const Shell = preload("res://scenes/menu/shell.tscn")
const Palette = preload("res://scenes/ui/theme/console_theme.gd")
const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const Storage := preload("res://scripts/save/settings/settings_storage.gd")

var failures: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	set_meta(Preferences.SESSION, Settings.new(Storage.new("user://missing-console-test-directory/settings.json")))
	var shell := Shell.instantiate()
	root.add_child(shell)
	await process_frame
	await process_frame
	_expect(shell.current_screen == "Operations", "Operations opens by default")
	_expect(root.gui_get_focus_owner() == shell.first_focus, "Primary action receives initial focus")

	shell.first_focus.pressed.emit()
	await process_frame
	_expect(shell.current_screen == "Skirmish", "Operations opens skirmish setup")
	_expect(_button(shell, "Start skirmish").disabled, "Unconnected match is unavailable")
	shell.set_match_available(true)
	shell.show_screen("Skirmish")
	_button(shell, "Forge Directorate").pressed.emit()
	_button(shell, "Frozen Relay").pressed.emit()
	_button(shell, "Hard").pressed.emit()
	_line_edit(shell).text = "fixed"
	_button(shell, "Start skirmish").pressed.emit()
	_expect(shell.current_screen == "Skirmish", "Nonnumeric seed leaves setup open")
	_line_edit(shell).text = "972"
	var requests: Array[Dictionary] = []
	shell.start_requested.connect(func(configuration: Dictionary) -> void:
		requests.append(configuration)
	)
	_button(shell, "Start skirmish").pressed.emit()
	_expect(shell.current_screen == "Loading", "Valid setup opens loading")
	_expect(requests == [{"faction": "Forge Directorate", "map": "Frozen Relay",
		"difficulty": "Hard", "seed": 972}], "Start emits the configured faction, map, difficulty, and seed")

	shell.show_pause()
	_button(shell, "Settings").pressed.emit()
	var scale := shell.first_focus as OptionButton
	scale.select(2)
	scale.item_selected.emit(2)
	_expect(shell.preferences.ui_scale == 115, "Scale selection updates UI preferences")
	var motion: CheckButton = _button(shell, "Reduced motion") as CheckButton
	motion.toggled.emit(true)
	_button(shell, "Back").pressed.emit()
	_expect(shell.current_screen == "Pause", "Settings returns to the paused match")
	_expect(shell.content.modulate.a == 1.0, "Reduced motion skips screen fades")
	shell.preferences.restore_defaults()
	_button(shell, "Restart match").pressed.emit()
	await process_frame
	var confirmation := _dialog(shell)
	_expect(confirmation != null and confirmation.visible, "Restart requires confirmation")
	if confirmation != null:
		confirmation.canceled.emit()
	await process_frame

	shell.show_results({"headline": "Victory", "duration": "12:04", "units_lost": 4,
		"resources_collected": 1920, "buildings_destroyed": 6})
	_expect(shell.current_screen == "Results", "Result data opens the results view")
	_button(shell, "Configure another skirmish").pressed.emit()
	_expect(shell.current_screen == "Skirmish", "Results lead back to setup")

	shell.show_screen("UI gallery")
	await process_frame
	await process_frame
	_expect(root.gui_get_focus_owner() == shell.first_focus, "Gallery establishes keyboard focus")
	_expect(_button(shell, "Unavailable").disabled, "Gallery shows a disabled example")
	_button(shell, "Defense").pressed.emit()
	_expect(shell.notice.text == "Defense tab", "Tabs respond to selected category")
	_button(shell, "Cancel").pressed.emit()
	_expect(not _button(shell, "Cancel").is_visible_in_tree(), "Cancel removes the queued order")

	_check_contrast(Palette.TEXT, Palette.SURFACE, "Primary text")
	_check_contrast(Palette.MUTED, Palette.ELEVATED, "Muted text")
	_check_contrast(Palette.CYAN, Palette.ELEVATED, "Cyan labels")
	_check_contrast(Palette.AMBER, Palette.ELEVATED, "Amber labels")
	_check_contrast(Palette.WARNING, Palette.ELEVATED, "Warning text")
	_check_contrast(Palette.DEEP, Palette.CYAN, "Primary action")
	_check_contrast(Palette.TEXT, Color("#285766"), "Pressed text")
	_check_contrast(Palette.TEXT, Palette.ELEVATED.lightened(0.17), "Hover text")
	print("IRON_FRONT_UI_CHECKS=", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _button(parent: Node, caption: String) -> BaseButton:
	for child in parent.get_children():
		if child is BaseButton and child.text == caption:
			return child
		var found := _button(child, caption)
		if found != null:
			return found
	return null


func _line_edit(parent: Node) -> LineEdit:
	for child in parent.get_children():
		if child is LineEdit:
			return child
		var found := _line_edit(child)
		if found != null:
			return found
	return null


func _dialog(parent: Node) -> ConfirmationDialog:
	for child in parent.get_children():
		if child is ConfirmationDialog:
			return child
	return null


func _expect(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _check_contrast(foreground: Color, background: Color, description: String) -> void:
	var light := foreground.srgb_to_linear().get_luminance()
	var dark := background.srgb_to_linear().get_luminance()
	var ratio := (maxf(light, dark) + 0.05) / (minf(light, dark) + 0.05)
	print("%s contrast: %.2f:1" % [description, ratio])
	_expect(ratio >= 4.5, "%s must meet 4.5:1" % description)
