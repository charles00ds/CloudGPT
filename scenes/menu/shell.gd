extends Control

signal start_requested(configuration: Dictionary)
signal resume_requested
signal restart_requested
signal exit_match_requested

const Audio := preload("res://scripts/audio/session_audio.gd")
const Kit = preload("res://scripts/ui/components/console_kit.gd")
const Palette = preload("res://scenes/ui/theme/console_theme.gd")
const MapVisual = preload("res://scenes/menu/tactical_map.gd")
const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")
const SettingsPanel := preload("res://scenes/ui/hud/settings_panel.gd")
const WebControls := preload("res://scripts/ui/browser_controls.gd")
const NAVIGATION: Array[String] = ["Operations", "Skirmish", "Tutorial", "Settings", "Credits"]
const FACTIONS := ["Meridian Coalition", "Forge Directorate"]
const MAPS := ["Dustline Basin", "Frozen Relay"]
const DIFFICULTIES := ["Easy", "Normal", "Hard"]

@export var foundation_scene: PackedScene

var configuration := {"faction": "Meridian Coalition", "map": "Dustline Basin",
	"difficulty": "Normal", "seed": null}
var preferences: IronFrontSettings
var available_maps: PackedStringArray = MAPS
var available_difficulties: PackedStringArray = DIFFICULTIES
var match_ready := false
var tutorial_ready := false
var match_overlay := false
var current_screen := "Operations"
var settings_return := "Operations"
var match_result: Dictionary = {}
var view: VBoxContainer
var content: VBoxContainer
var first_focus: Control
var nav_buttons: Dictionary = {}
var notice: Label
var transition: Tween
var _web_title := ""
var _web_detail := ""
var _web_controls: Array[Dictionary] = []


func _ready() -> void:
	preferences = Preferences.current(get_tree())
	show_screen("Operations")


func show_screen(screen: String) -> void:
	current_screen = screen
	_web_title = screen
	_web_detail = ""
	_web_controls.clear()
	if transition != null:
		transition.kill()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	theme = Palette.build()
	first_focus = null
	nav_buttons.clear()
	_build_frame()
	match screen:
		"Operations": _build_operations()
		"Skirmish": _build_setup()
		"Tutorial": _build_tutorial()
		"Settings": _build_settings()
		"Credits": _build_credits()
		"Loading": _build_loading()
		"Pause": _build_pause()
		"Results": _build_results()
		"UI gallery": _build_gallery()
	_apply_scale(view, float(preferences.ui_scale) / 100.0)
	if not preferences.reduced_motion:
		content.modulate.a = 0.0
		transition = create_tween()
		transition.tween_property(content, "modulate:a", 1.0, 0.14)
	if is_instance_valid(first_focus):
		_restore_focus.call_deferred(first_focus)
	_publish_web_screen()


func _exit_tree() -> void:
	WebControls.clear(self)


func _publish_web_screen() -> void:
	WebControls.present(self, current_screen, _web_title, _web_detail, _web_controls)


func set_match_available(available: bool) -> void:
	match_ready = available


func show_results(result: Dictionary) -> void:
	match_result = result.duplicate(true)
	show_screen("Results")


func show_pause() -> void:
	show_screen("Pause")


func _navigate(destination: String) -> void:
	Audio.current(get_tree()).interface_cue(&"confirm")
	if destination == "Settings" and current_screen != "Settings":
		settings_return = current_screen
	show_screen(destination)


func _restore_focus(target: Control) -> void:
	if is_instance_valid(target) and target.is_inside_tree():
		target.grab_focus()


func _build_frame() -> void:
	var background := ColorRect.new()
	background.color = Palette.DEEP
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 22)
	view = Kit.column(12)
	margins.add_child(view)
	var header := Kit.row(8)
	var brand := PanelContainer.new()
	brand.add_theme_stylebox_override(&"panel", Palette.panel(Palette.CYAN, Palette.CYAN, 8))
	brand.add_child(Kit.label("IF", 18, Palette.DEEP))
	header.add_child(brand)
	var nameplate := Kit.label("IRON FRONT", 19)
	header.add_child(nameplate)
	Kit.fill(header)
	for title in ([] if match_overlay else NAVIGATION):
		var tab := Kit.button(title, &"ConsoleTab")
		tab.toggle_mode = true
		tab.set_pressed_no_signal(current_screen == title)
		tab.pressed.connect(_navigate.bind(title))
		nav_buttons[title] = tab
		_web_controls.append(WebControls.button("nav-" + title, tab))
		header.add_child(tab)
	view.add_child(header)
	view.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.name = "ContentScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(scroll)
	content = Kit.column(12)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	if match_overlay:
		return
	var footer := Kit.row()
	var gallery := Kit.button("UI gallery", &"ConsoleTab")
	gallery.custom_minimum_size.y = 36
	gallery.pressed.connect(show_screen.bind("UI gallery"))
	footer.add_child(gallery)
	Kit.fill(footer)
	notice = Kit.label("Desktop command console", 14, Palette.MUTED)
	footer.add_child(notice)
	view.add_child(footer)


func _build_operations() -> void:
	_web_title = "Operations"
	_web_detail = "Secure Flux deposits, build your base, and command your forces."
	var hero := Kit.row(28)
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(hero)
	var lead := Kit.column(12)
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.size_flags_stretch_ratio = 0.78
	lead.custom_minimum_size.x = 350
	hero.add_child(lead)
	Kit.fill(lead)
	lead.add_child(Kit.label("COMMAND CONSOLE", 15, Palette.CYAN))
	var title := Kit.label("IRON\nFRONT", 68)
	title.add_theme_constant_override(&"line_spacing", -11)
	lead.add_child(title)
	lead.add_child(Kit.body_text("Secure Flux deposits, build your base, and command your forces."))
	var primary := Kit.button("Configure skirmish", &"ConsolePrimary")
	primary.alignment = HORIZONTAL_ALIGNMENT_LEFT
	primary.pressed.connect(show_screen.bind("Skirmish"))
	lead.add_child(primary)
	_web_controls.append(WebControls.button("configure-skirmish", primary))
	first_focus = primary
	var secondary := Kit.button("Field training" if tutorial_ready else "Open relay demo")
	secondary.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if tutorial_ready:
		secondary.pressed.connect(_navigate.bind("Tutorial"))
	else:
		secondary.pressed.connect(_open_foundation)
	lead.add_child(secondary)
	_web_controls.append(WebControls.button("training-entry", secondary))
	Kit.fill(lead)

	var intelligence := PanelContainer.new()
	intelligence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intelligence.size_flags_stretch_ratio = 1.35
	hero.add_child(intelligence)
	var intel := Kit.column(12)
	intelligence.add_child(intel)
	var map_header := Kit.row()
	map_header.add_child(Kit.label("THEATER MAP", 13, Palette.CYAN))
	Kit.fill(map_header)
	map_header.add_child(Kit.label("DUSTLINE BASIN", 13, Palette.MUTED))
	intel.add_child(map_header)
	var map := MapVisual.new()
	map.custom_minimum_size.y = 245
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	intel.add_child(map)
	var map_footer := Kit.row()
	map_footer.add_child(Kit.label("Meridian Relay", 13, Palette.CYAN))
	map_footer.add_child(Kit.label("Forge Signal", 13, Palette.AMBER))
	intel.add_child(map_footer)


func _build_setup() -> void:
	_heading("Skirmish setup", "Choose a faction, battlefield, and opponent difficulty.")
	var fields := Kit.column(14)
	content.add_child(fields)
	_add_choice(fields, "Faction", "faction", FACTIONS)
	_add_choice(fields, "Battlefield", "map", available_maps)
	_add_choice(fields, "Difficulty", "difficulty", available_difficulties)
	var seed_row := Kit.row()
	seed_row.add_child(Kit.label("Optional seed"))
	var seed := LineEdit.new()
	seed.placeholder_text = "Random"
	seed.tooltip_text = "Leave blank for a random seed. Enter a whole number to reproduce a setup."
	seed.custom_minimum_size = Vector2(220, 44)
	seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if configuration["seed"] != null:
		seed.text = str(configuration["seed"])
	seed.max_length = 32
	seed.text_changed.connect(func(_value: String) -> void: WebControls.refresh(self, _web_detail))
	seed_row.add_child(seed)
	fields.add_child(seed_row)
	_web_controls.append(WebControls.field("seed", "Optional seed", seed))
	var start := Kit.button("Start skirmish", &"ConsolePrimary")
	start.disabled = not match_ready
	if not match_ready:
		start.tooltip_text = "Skirmish becomes available when the match scene is connected."
		fields.add_child(Kit.body_text(start.tooltip_text, Palette.WARNING))
	start.pressed.connect(func() -> void:
		if not seed.text.is_empty() and not seed.text.is_valid_int():
			notice.text = "Enter a whole number for the seed."
			WebControls.refresh(self, notice.text)
			if not WebControls.focus(self, "seed"):
				seed.grab_focus()
			return
		configuration["seed"] = null if seed.text.is_empty() else seed.text.to_int()
		Audio.current(get_tree()).interface_cue(&"confirm")
		show_screen("Loading")
		start_requested.emit(configuration.duplicate(true))
	)
	fields.add_child(start)
	_web_controls.append(WebControls.button("start-skirmish", start))


func _add_choice(parent: Container, title: String, key: String, options: PackedStringArray) -> void:
	var group := Kit.column(5)
	group.add_child(Kit.label(title, 17))
	var tabs := Kit.tabs(options, options.find(configuration[key]), func(index: int) -> void:
		configuration[key] = options[index]
		WebControls.refresh(self)
	)
	group.add_child(tabs)
	parent.add_child(group)
	_web_controls.append(WebControls.choice(key, title, tabs))
	if first_focus == null:
		first_focus = tabs.get_child(0)


func _build_tutorial() -> void:
	_heading("Field training", "Train at Dustline Basin. Select and move a squad, build a barracks, deliver Flux, train a squad, and defeat a patrol.")
	var action := Kit.button("Start training", &"ConsolePrimary")
	action.disabled = not tutorial_ready
	if tutorial_ready:
		first_focus = action
		action.pressed.connect(func() -> void:
			Audio.current(get_tree()).interface_cue(&"confirm")
			show_screen("Loading")
			start_requested.emit({"tutorial": true})
		)
	else:
		content.add_child(Kit.body_text("Training is unavailable until the tutorial mission is connected.", Palette.WARNING))
	content.add_child(action)
	_web_controls.append(WebControls.button("start-training", action))
	_add_back()


func _build_settings() -> void:
	_heading("Settings", "Customize audio, the command console, and keyboard shortcuts.")
	_web_detail = "Use the game canvas to change settings."
	var controls := SettingsPanel.new()
	controls.settings = preferences
	content.add_child(controls)
	first_focus = controls.first_focus
	controls.preferences_changed.connect(func() -> void:
		_apply_scale(view, float(preferences.ui_scale) / 100.0)
	)
	_add_back(settings_return)


func _build_credits() -> void:
	_heading("Credits", "IRON FRONT is an original CloudGPT project.")
	content.add_child(Kit.body_text("Built with Godot and Blender. The relay model and tactical-map art are original to the project. See the source repository’s asset manifest for provenance and license details."))
	_add_back()


func _build_loading() -> void:
	_heading("Preparing deployment", "Waiting for the game scene.")
	var progress := ProgressBar.new()
	progress.indeterminate = true
	progress.show_percentage = false
	progress.custom_minimum_size.y = 9
	content.add_child(progress)
	_add_back("Skirmish")


func _build_pause() -> void:
	_heading("Match paused", "Resume play or adjust your settings.")
	var resume := Kit.button("Resume match", &"ConsolePrimary")
	resume.pressed.connect(func() -> void: resume_requested.emit())
	content.add_child(resume)
	_web_controls.append(WebControls.button("resume-match", resume))
	first_focus = resume
	var settings := Kit.button("Settings")
	settings.pressed.connect(_navigate.bind("Settings"))
	content.add_child(settings)
	_web_controls.append(WebControls.button("pause-settings", settings))
	var restart := Kit.button("Restart match")
	restart.pressed.connect(func() -> void:
		_show_dialog("Restart match?", "Current match progress will be lost.", restart_requested.emit, restart)
	)
	content.add_child(restart)
	_web_controls.append(WebControls.button("restart-match", restart))
	var leave := Kit.button("Return to operations")
	leave.pressed.connect(func() -> void:
		_show_dialog("Leave this match?", "Current match progress will be lost.", exit_match_requested.emit, leave)
	)
	content.add_child(leave)
	_web_controls.append(WebControls.button("leave-match", leave))


func _build_results() -> void:
	_heading(str(match_result.get("headline", "Match results")), str(match_result.get("summary", "")))
	for item in [
		["Duration", "duration"], ["Units lost", "units_lost"],
		["Resources collected", "resources_collected"], ["Buildings destroyed", "buildings_destroyed"],
	]:
		content.add_child(Kit.label("%s  ·  %s" % [item[0], match_result.get(item[1], "—")]))
	var again := Kit.button("Configure another skirmish", &"ConsolePrimary")
	again.pressed.connect(show_screen.bind("Skirmish"))
	content.add_child(again)
	_web_controls.append(WebControls.button("another-skirmish", again))
	first_focus = again
	_add_back()


func _build_gallery() -> void:
	content.add_theme_constant_override(&"separation", 8)
	var gallery_heading := Kit.row(20)
	gallery_heading.add_child(Kit.label("UI component gallery", 27))
	gallery_heading.add_child(Kit.body_text("Use Tab to move focus. Hover to see tooltips."))
	content.add_child(gallery_heading)
	var first_row := Kit.row()
	var primary := Kit.button("Primary action", &"ConsolePrimary")
	primary.pressed.connect(func() -> void: notice.text = "Primary action received.")
	first_row.add_child(primary)
	first_focus = primary
	var standard := Kit.button("Confirm order")
	standard.pressed.connect(func() -> void:
		_show_dialog("Confirm order?", "Submit the example order.",
			func() -> void: notice.text = "Order confirmed.", standard)
	)
	first_row.add_child(standard)
	var disabled := Kit.button("Unavailable")
	disabled.disabled = true
	disabled.tooltip_text = "No selected unit."
	first_row.add_child(disabled)
	content.add_child(first_row)
	content.add_child(Kit.tabs(["Production", "Defense", "Logistics"], 0, func(index: int) -> void:
		notice.text = ["Production tab", "Defense tab", "Logistics tab"][index]
	))
	var panels := Kit.row()
	var left := Kit.unit_card("Meridian scout", "MERIDIAN COALITION", 76, 100)
	var detail := Kit.tooltip("Tactical tooltip", "Shows cost, build time, prerequisites, and availability.")
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panels.add_child(left)
	panels.add_child(detail)
	content.add_child(panels)
	content.add_child(Kit.alert("Low power", "Production efficiency reduced.", true))
	var queue := Kit.column(8)
	queue.add_child(Kit.label("Production queue", 17))
	var queued := Kit.queue_row("Ranger squad", 42, func() -> void:
		notice.text = "Queued order canceled."
		(queue.get_child(1) as Control).hide()
	)
	queue.add_child(queued)
	content.add_child(queue)


func _heading(title: String, detail: String) -> void:
	_web_title = title
	_web_detail = detail
	content.add_child(Kit.label(title, 36))
	if not detail.is_empty():
		content.add_child(Kit.body_text(detail))


func _add_back(destination: String = "Operations") -> void:
	var back := Kit.button("Back")
	back.pressed.connect(show_screen.bind(destination))
	content.add_child(back)
	_web_controls.append(WebControls.button("back", back))
	if first_focus == null:
		first_focus = back


func _show_dialog(title: String, detail: String, accept: Callable, restore: Control) -> void:
	var dialog := Kit.dialog(title, detail, accept, restore)
	add_child(dialog)
	dialog.popup_centered(Vector2i(380, 160))
	WebControls.present(dialog, "Confirmation", title, detail, [
		WebControls.button("cancel", dialog.get_cancel_button()),
		WebControls.button("confirm", dialog.get_ok_button()),
	])
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible and is_inside_tree() and not is_queued_for_deletion():
			_publish_web_screen()
	)
	dialog.tree_exiting.connect(func() -> void: WebControls.clear(dialog))


func _open_foundation() -> void:
	if foundation_scene != null:
		get_tree().change_scene_to_packed(foundation_scene)


func _apply_scale(node: Node, factor: float) -> void:
	if node is Control and (node is Label or node is BaseButton or node is LineEdit):
		if not node.has_meta(&"base_font_size"):
			node.set_meta(&"base_font_size", node.get_theme_font_size(&"font_size"))
		var size_before: int = node.get_meta(&"base_font_size")
		node.add_theme_font_size_override(&"font_size", roundi(size_before * factor))
	for child in node.get_children():
		_apply_scale(child, factor)
