extends Control

const Catalog := preload("res://data/buildings/match_catalog.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const FogTexture := preload("res://scripts/fog/fog_texture.gd")
const Kit := preload("res://scripts/ui/components/console_kit.gd")
const Minimap := preload("res://scenes/ui/hud/minimap.gd")
const Palette := preload("res://scenes/ui/theme/console_theme.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const SettingsPanel := preload("res://scenes/ui/hud/settings_panel.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")

signal request_build(kind: StringName)
signal request_order(kind: Command.Kind, subject: StringName, entity: int)
signal request_target(kind: Command.Kind, entity: int)
signal request_camera(cell: Vector2i)
signal request_exit
signal settings_changed

var simulation: Simulation
var player := 1
var map_name := ""
var map_metadata: Dictionary
var fog_texture: FogTexture
var settings: Settings
var _minimap: Minimap
var _credits: Label
var _power: Label
var _population: Label
var _clock: Label
var _feedback: Label
var _selection: Label
var _portrait: TextureRect
var _portrait_path := ""
var _health: ProgressBar
var _alert_button: Button
var _alert_cell := Vector2i.ZERO
var _alert_priority := -1
var _alert_expiry := 0
var _rally: Button
var _rally_producer: OptionButton
var _rally_ids: Array[int] = []
var _settings_button: Button
var _modal: PanelContainer
var _orders: Dictionary[Command.Kind, Button] = {}
var _construction: Dictionary[StringName, Button] = {}
var _production: Dictionary[StringName, Button] = {}
var _build_stack: VBoxContainer
var _train_stack: VBoxContainer
var _queues: VBoxContainer
var _empty_queue: Label
var _queue_rows: Dictionary[int, HBoxContainer] = {}
var _queue_status: Dictionary[int, Label] = {}
var _selected: Array[int] = []
var _seen_tick := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Palette.build()
	_build_header()
	_build_sidebar()
	_build_corner()
	_build_footer()
	_apply_scale()
	_refresh()
	print("IRON_FRONT_HUD_READY")


func _process(_delta: float) -> void:
	if _seen_tick != simulation.tick:
		_seen_tick = simulation.tick
		_refresh()


func set_selected(ids: Array[int]) -> void:
	_selected.assign(ids)
	_refresh_selection()


func set_feedback(copy: String) -> void:
	if _feedback != null:
		_feedback.text = copy


func alert(copy: String, cell: Vector2i, priority: int) -> void:
	if priority < _alert_priority and simulation.tick < _alert_expiry:
		return
	_alert_cell = cell
	_alert_priority = priority
	_alert_expiry = simulation.tick + Simulation.TICKS_PER_SECOND * 8
	_alert_button.text = copy
	_alert_button.disabled = false


func jump_to_alert() -> bool:
	if _alert_button.disabled:
		return false
	request_camera.emit(_alert_cell)
	return true


func focus_map(cell: Vector2i) -> void:
	if _minimap != null:
		_minimap.focus_at(cell)


func pointer_on_panel(point: Vector2) -> bool:
	for child in get_children():
		if child is PanelContainer and child.visible and child.get_global_rect().has_point(point):
			return true
	return false


func settings_open() -> bool:
	return is_instance_valid(_modal)


func dismiss_settings() -> void:
	if settings_open():
		remove_child(_modal)
		_modal.queue_free()
		_modal = null
		for child in get_children():
			child.show()
		_settings_button.grab_focus()


func _build_header() -> void:
	var panel := _panel(Palette.CYAN)
	place(panel, Control.PRESET_TOP_WIDE, Vector4(8, 8, -8, 54))
	var bar := Kit.row(14)
	panel.add_child(bar)
	bar.add_child(_label(map_name, 17))
	Kit.fill(bar)
	_credits = _label("", 15)
	bar.add_child(_credits)
	_power = _label("", 15)
	bar.add_child(_power)
	_population = _label("", 15)
	bar.add_child(_population)
	_clock = _label("", 15)
	bar.add_child(_clock)
	_settings_button = _button("Controls")
	_settings_button.pressed.connect(_open_settings)
	bar.add_child(_settings_button)
	var pause := _button("Pause")
	pause.custom_minimum_size.x = 124
	pause.pressed.connect(func() -> void: request_exit.emit())
	bar.add_child(pause)


func _build_sidebar() -> void:
	var panel := _panel(Palette.LINE)
	place(panel, Control.PRESET_RIGHT_WIDE, Vector4(-237, 62, -8, -75))
	var stack := Kit.column(7)
	panel.add_child(stack)
	stack.add_child(_label("BASE OPERATIONS", 15))
	var tabs := Kit.tabs(["Build", "Train"], 0, _select_tab)
	stack.add_child(tabs)
	var catalog_scroll := _scroll()
	catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(catalog_scroll)
	var options := Kit.column(4)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_scroll.add_child(options)
	_build_stack = Kit.column(4)
	_train_stack = Kit.column(4)
	options.add_child(_build_stack)
	options.add_child(_train_stack)
	for kind: StringName in Catalog.BUILD_ORDER:
		var button := _catalog_button(Catalog.BUILDINGS[kind])
		button.pressed.connect(func() -> void: request_build.emit(kind))
		_build_stack.add_child(button)
		_construction[kind] = button
		_build_stack.add_child(_availability_label(button))
	for kind: StringName in Catalog.UNITS:
		if not Profile.available_to(kind, simulation.economy.faction(player)):
			continue
		var button := _catalog_button(Catalog.UNITS[kind])
		button.pressed.connect(func() -> void: request_order.emit(Command.Kind.TRAIN, kind, 0))
		_train_stack.add_child(button)
		_production[kind] = button
		_train_stack.add_child(_availability_label(button))
	_select_tab(0)
	var rally_row := Kit.row(4)
	stack.add_child(rally_row)
	_rally_producer = OptionButton.new()
	_rally_producer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rally_row.add_child(_rally_producer)
	_rally = _button("Rally")
	_rally.pressed.connect(func() -> void:
		request_target.emit(Command.Kind.RALLY, _rally_producer.get_selected_id())
	)
	rally_row.add_child(_rally)
	stack.add_child(HSeparator.new())
	stack.add_child(_label("ORDER QUEUE", 14))
	var queue_scroll := _scroll()
	queue_scroll.custom_minimum_size.y = 100
	stack.add_child(queue_scroll)
	_queues = Kit.column(3)
	_queues.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_scroll.add_child(_queues)
	_empty_queue = _label("Queue clear", 13, Palette.MUTED)
	_queues.add_child(_empty_queue)


func _build_corner() -> void:
	var panel := _panel(Palette.LINE)
	place(panel, Control.PRESET_BOTTOM_LEFT, Vector4(8, -256, 185, -75))
	var box := Kit.column(3)
	panel.add_child(box)
	box.add_child(_label("TACTICAL MAP", 14))
	_minimap = Minimap.new()
	_minimap.simulation = simulation
	_minimap.fog_texture = fog_texture
	_minimap.player = player
	_minimap.map_metadata = map_metadata
	_minimap.sector_selected.connect(request_camera.emit)
	box.add_child(_minimap)


func _build_footer() -> void:
	var panel := _panel(Palette.LINE)
	place(panel, Control.PRESET_BOTTOM_WIDE, Vector4(8, -67, -8, -8))
	var row := Kit.row(10)
	panel.add_child(row)
	var roster := Kit.row(5)
	roster.custom_minimum_size.x = 130
	row.add_child(roster)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(39, 39)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.hide()
	roster.add_child(_portrait)
	var squad := Kit.column(3)
	squad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad.alignment = BoxContainer.ALIGNMENT_CENTER
	roster.add_child(squad)
	_selection = _label("", 14)
	_selection.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	squad.add_child(_selection)
	_health = ProgressBar.new()
	_health.show_percentage = false
	_health.custom_minimum_size.y = 5
	squad.add_child(_health)
	for entry in [["Move", Command.Kind.MOVE], ["Attack-move", Command.Kind.ATTACK_MOVE], ["Stop", Command.Kind.STOP], ["Hold", Command.Kind.HOLD]]:
		var kind: Command.Kind = entry[1]
		var button := _button(entry[0])
		row.add_child(button)
		_orders[kind] = button
		if kind in [Command.Kind.MOVE, Command.Kind.ATTACK_MOVE]:
			button.pressed.connect(func() -> void: request_target.emit(kind, 0))
		else:
			button.pressed.connect(func() -> void: request_order.emit(kind, &"", 0))
	_feedback = _label("Right-click for a contextual order", 13, Palette.MUTED)
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_feedback)
	_alert_button = _button("No alerts")
	_alert_button.disabled = true
	_alert_button.tooltip_text = "Center the camera on the latest alert"
	_alert_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_alert_button.custom_minimum_size.x = 142
	_alert_button.pressed.connect(jump_to_alert)
	row.add_child(_alert_button)


func _refresh() -> void:
	var economy := simulation.economy
	_credits.text = "Credits %d" % economy.balance(player)
	var power := economy.power(player)
	_power.text = "Power %d/%d%s" % [power.y, power.x, " LOW" if power.y > power.x else ""]
	_power.modulate = Palette.WARNING if power.y > power.x else Color.WHITE
	_population.text = "Units %d/%d" % [economy.population(player), economy.UNIT_CAP]
	@warning_ignore("integer_division")
	var seconds: int = simulation.tick / Simulation.TICKS_PER_SECOND
	@warning_ignore("integer_division")
	_clock.text = "%02d:%02d" % [seconds / 60, seconds % 60]
	for kind in _construction:
		_set_availability(_construction[kind], economy.building_requirement(player, kind))
	for kind in _production:
		_set_availability(_production[kind], economy.training_error(player, economy.training_site(player, kind), kind))
	_refresh_producers()
	_refresh_queue()
	_refresh_selection()
	_minimap.queue_redraw()


func _refresh_selection() -> void:
	var current := 0
	var maximum := 0
	var display_name := ""
	var portrait_path := ""
	for id in _selected:
		if simulation.units.has(id):
			var unit := simulation.units[id]
			current += unit.hp
			maximum += int(Profile.UNITS.get(unit.kind, {}).get("hp", 100))
			display_name = Catalog.UNITS.get(unit.kind, {}).get("name", "Unit")
			if _selected.size() == 1 and Profile.UNITS.has(unit.kind):
				portrait_path = "res://assets/portraits/%s/%s.png" % [
					simulation.economy.faction(unit.player_id), Profile.UNITS[unit.kind].model,
				]
	if portrait_path != _portrait_path:
		_portrait_path = portrait_path
		_portrait.texture = load(portrait_path) as Texture2D if not portrait_path.is_empty() else null
		_portrait.visible = _portrait.texture != null
	_selection.text = "No units selected" if _selected.is_empty() else (
		display_name if _selected.size() == 1 else "%d selected" % _selected.size()
	)
	_health.visible = maximum > 0
	if maximum > 0:
		_health.max_value = maximum
		_health.value = current
		_health.tooltip_text = "%d / %d health" % [current, maximum]
	for button in _orders.values():
		button.disabled = _selected.is_empty()
		button.tooltip_text = "Select at least one unit" if button.disabled else "Issue %s" % button.text.to_lower()


func _refresh_producers() -> void:
	var items: Array[int] = []
	for structure in simulation.economy.structures.values():
		if structure.player_id == player and structure.ready and structure.kind in [&"barracks", &"factory"]:
			items.append(structure.id)
	if items == _rally_ids and _rally_producer.item_count > 0:
		return
	var previous := _rally_producer.get_selected_id()
	_rally_ids = items
	_rally_producer.clear()
	for id in items:
		var structure := simulation.economy.structures[id]
		_rally_producer.add_item("%s %d" % [Catalog.BUILDINGS[structure.kind].name, id], id)
	if items.is_empty():
		_rally_producer.add_item("No producer")
	elif items.has(previous):
		_rally_producer.select(items.find(previous))
	_rally.disabled = items.is_empty()
	_rally_producer.disabled = items.is_empty()
	_rally.tooltip_text = "Build a barracks or vehicle factory first" if _rally.disabled else "Set the destination of newly trained units"


func _refresh_queue() -> void:
	var jobs := simulation.economy.jobs
	for id in _queue_rows.keys():
		if not jobs.has(id):
			_queue_rows[id].queue_free()
			_queue_rows.erase(id)
			_queue_status.erase(id)
	for job in jobs.values():
		if job.player_id != player:
			continue
		if not _queue_rows.has(job.id):
			var id: int = job.id
			var row := Kit.row(3)
			_queues.add_child(row)
			_queue_rows[id] = row
			var caption := _label("", 13)
			caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(caption)
			_queue_status[id] = caption
			var cancel := _button("Cancel")
			cancel.pressed.connect(func() -> void: request_order.emit(Command.Kind.CANCEL, &"", id))
			row.add_child(cancel)
		var entry: Dictionary = Catalog.BUILDINGS[job.subject] if job.is_construction else Catalog.UNITS[job.subject]
		var progress := "Blocked" if job.blocked else "%d%%" % roundi(job.progress() * 100.0)
		_queue_status[job.id].text = "%s · %s" % [entry.name, progress]
	_empty_queue.visible = _queue_rows.is_empty()


func _select_tab(index: int) -> void:
	_build_stack.visible = index == 0
	_train_stack.visible = index == 1


func _open_settings() -> void:
	if settings_open():
		return
	for child in get_children():
		child.hide()
	_modal = _panel(Palette.CYAN)
	place(_modal, Control.PRESET_FULL_RECT, Vector4(122, 60, -122, -74))
	var stack := Kit.column(6)
	_modal.add_child(stack)
	var toolbar := Kit.row()
	stack.add_child(toolbar)
	toolbar.add_child(_label("Controls and settings", 21))
	Kit.fill(toolbar)
	var close := _button("Close")
	close.pressed.connect(dismiss_settings)
	toolbar.add_child(close)
	var scroll := _scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	var controls := SettingsPanel.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.settings = settings
	controls.preferences_changed.connect(func() -> void:
		_apply_scale()
		settings_changed.emit()
	)
	scroll.add_child(controls)
	controls.first_focus.grab_focus()


func _panel(border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", Palette.panel(Palette.SURFACE, border, 7))
	add_child(panel)
	return panel


func place(control: Control, preset: Control.LayoutPreset, margins: Vector4) -> void:
	control.set_anchors_preset(preset)
	control.grow_horizontal = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_RIGHT_WIDE else Control.GROW_DIRECTION_END
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_BOTTOM_WIDE, Control.PRESET_BOTTOM_LEFT] else Control.GROW_DIRECTION_END
	control.offset_left = margins.x
	control.offset_top = margins.y
	control.offset_right = margins.z
	control.offset_bottom = margins.w


func _scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	return scroll


func _label(copy: String, size: int, color: Color = Palette.TEXT) -> Label:
	var label := Kit.label(copy, size, color)
	label.set_meta(&"hud_font_size", size)
	label.add_theme_font_size_override(&"font_size", roundi(size * float(settings.ui_scale) / 100.0))
	return label


func _button(copy: String) -> Button:
	var button := Kit.button(copy)
	button.custom_minimum_size = Vector2(0, 31)
	button.set_meta(&"hud_font_size", 14)
	button.add_theme_font_size_override(&"font_size", roundi(14 * float(settings.ui_scale) / 100.0))
	return button


func _catalog_button(entry: Dictionary) -> Button:
	var button := _button("%s · %d" % [entry.name, entry.cost])
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta(&"catalog", "%s · %d credits · %ss" % [entry.name, entry.cost, entry.get("build_seconds", entry.get("seconds", 0))])
	return button


func _availability_label(button: Button) -> Label:
	var explanation := _label("", 11, Palette.MUTED)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.set_meta(&"explanation", explanation)
	return explanation


func _set_availability(button: Button, reason: String) -> void:
	button.disabled = not reason.is_empty()
	button.tooltip_text = button.get_meta(&"catalog")
	var explanation: Label = button.get_meta(&"explanation")
	explanation.text = reason
	explanation.visible = button.disabled
	if button.disabled:
		button.tooltip_text += "\n" + reason


func _apply_scale() -> void:
	_scale_from(self, float(settings.ui_scale) / 100.0)


func _scale_from(node: Node, factor: float) -> void:
	if node is Control and node.has_meta(&"hud_font_size"):
		node.add_theme_font_size_override(&"font_size", roundi(float(node.get_meta(&"hud_font_size")) * factor))
	for child in node.get_children():
		_scale_from(child, factor)
