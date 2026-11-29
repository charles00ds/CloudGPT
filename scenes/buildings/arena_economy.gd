extends Node3D
## Economy sidebar and field markers for the browser test arena.

const Factions := preload("res://data/factions/match_factions.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Catalog := preload("res://data/buildings/match_catalog.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")

const BUILD_OPTIONS := [&"generator", &"refinery", &"barracks", &"factory"]
const TRAIN_OPTIONS := [&"rifle", &"rocket", &"engineer", &"harvester"]

signal order_requested(kind: Command.Kind, item: StringName, entity_id: int, cell: Vector2i)
signal placement_feedback(copy: String)

var _simulation: Simulation
var _player: int
var _build_buttons: Dictionary[StringName, Button] = {}
var _train_buttons: Dictionary[StringName, Button] = {}
var _structure_views: Dictionary[int, Node3D] = {}
var _deposit_views: Dictionary[Vector2i, MeshInstance3D] = {}
var _displayed_jobs: Array[int] = []
var _hud_title := Label.new()
var _power := Label.new()
var _instruction := Label.new()
var _jobs := ItemList.new()
var _cancel_button := Button.new()
var _placing: StringName = &""
var _ghost := MeshInstance3D.new()
var _ghost_material := StandardMaterial3D.new()
var _seen_tick: int = -1


func initialize(simulation: Simulation, player: int, create_sidebar := true) -> void:
	_simulation = simulation
	_player = player
	_simulation.economy.structure_added.connect(_add_structure)
	_simulation.economy.structure_completed.connect(_complete_structure)
	_simulation.economy.structure_cancelled.connect(_remove_structure)
	_simulation.economy.structure_destroyed.connect(_remove_structure)
	_simulation.economy.cargo_delivered.connect(_show_delivery)
	for structure in simulation.economy.structures.values():
		_add_structure(structure)
	for cell in simulation.economy.deposits:
		_add_deposit(cell)
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.hide()
	add_child(_ghost)
	if create_sidebar:
		_build_sidebar()
	_refresh()


func _process(_delta: float) -> void:
	if _simulation == null or _seen_tick == _simulation.tick:
		return
	_seen_tick = _simulation.tick
	_refresh()


func is_placing() -> bool:
	return not _placing.is_empty()


func update_hover(cell: Vector2i) -> void:
	if not is_placing():
		return
	_ghost.visible = _simulation.grid.bounds.has_point(cell)
	var size: Vector2i = Catalog.BUILDINGS[_placing].size
	_ghost.position = _footprint_center(Rect2i(cell, size), 0.16)
	var reason := _simulation.placement_error(_player, _placing, cell)
	_ghost_material.albedo_color = Color(0.32, 0.91, 0.72, 0.52) if reason.is_empty() else Color(0.95, 0.29, 0.36, 0.58)
	_report_placement("Click the field to build" if reason.is_empty() else reason)


func cancel_placement() -> void:
	_placing = &""
	_ghost.hide()
	_report_placement("Right-click for a contextual order.")


func submit_placement(cell: Vector2i) -> void:
	var reason := _simulation.placement_error(_player, _placing, cell)
	if not reason.is_empty():
		_report_placement(reason)
		return
	order_requested.emit(Command.Kind.CONSTRUCT, _placing, 0, cell)
	cancel_placement()


func begin_placement(kind: StringName) -> void:
	_placing = kind
	var size: Vector2i = Catalog.BUILDINGS[kind].size
	var box := BoxMesh.new()
	box.size = Vector3(size.x, 0.26, size.y)
	box.material = _ghost_material
	_ghost.mesh = box
	_report_placement("Place %s. Esc cancels." % Catalog.BUILDINGS[kind].name)


func _report_placement(copy: String) -> void:
	_instruction.text = copy
	placement_feedback.emit(copy)


func _train(kind: StringName) -> void:
	order_requested.emit(Command.Kind.TRAIN, kind, 0, Vector2i.ZERO)


func _cancel_selection() -> void:
	var selected := _jobs.get_selected_items()
	if not selected.is_empty():
		order_requested.emit(Command.Kind.CANCEL, &"", _displayed_jobs[selected[0]], Vector2i.ZERO)


func _refresh() -> void:
	var economy := _simulation.economy
	_hud_title.text = "%d credits" % economy.balance(_player)
	var power := economy.power(_player)
	_power.text = "Power %d / %d   ·   Units %d / %d" % [
		power.y, power.x, economy.population(_player), economy.UNIT_CAP
	]
	if power.y > power.x:
		_power.text += "\nLow power · training at 50%"
		if _simulation.fog.tracks(_player):
			_power.text += "\nPowered defenses offline"
	for kind in _build_buttons:
		var reason := economy.building_requirement(_player, kind)
		_update_availability(_build_buttons[kind], reason)
	for kind in _train_buttons:
		var location := economy.training_site(_player, kind)
		var reason := economy.training_error(_player, location, kind)
		_update_availability(_train_buttons[kind], reason)
	for id in _structure_views:
		var structure: Structure = economy.structures[id]
		_structure_views[id].visible = structure.player_id == _player or _simulation.fog.area_visible(_player, structure.footprint)
	for cell in _deposit_views:
		var state := _simulation.fog.state_at(_player, cell)
		_deposit_views[cell].visible = state != _simulation.fog.State.UNEXPLORED
		if state == _simulation.fog.State.VISIBLE and economy.deposits[cell] == 0 and not _deposit_views[cell].has_meta("depleted"):
			var view := _deposit_views[cell]
			var material := view.mesh.material as StandardMaterial3D
			material.emission_enabled = false
			material.albedo_color = Color("#535c63")
			view.set_meta("depleted", true)
	if _jobs.is_inside_tree():
		_refresh_jobs()


func _update_availability(button: Button, reason: String) -> void:
	button.disabled = not reason.is_empty()
	var details: String = button.get_meta(&"catalog_tooltip")
	button.tooltip_text = details if reason.is_empty() else "%s\nUnavailable: %s" % [details, reason]


func _refresh_jobs() -> void:
	var economy := _simulation.economy
	var ids: Array[int] = []
	for job in economy.jobs.values():
		if job.player_id == _player:
			ids.append(job.id)
	var old_selection := _jobs.get_selected_items()
	var remembered := 0 if old_selection.is_empty() else _displayed_jobs[old_selection[0]]
	if ids != _displayed_jobs:
		_displayed_jobs = ids
		_jobs.clear()
		for id in ids:
			_jobs.add_item("")
		if ids.has(remembered):
			_jobs.select(ids.find(remembered))
		elif not ids.is_empty():
			_jobs.select(0)
	_cancel_button.disabled = ids.is_empty()
	for index in ids.size():
		var job := economy.jobs[ids[index]]
		var data: Dictionary = Catalog.BUILDINGS[job.subject] if job.is_construction else Catalog.UNITS[job.subject]
		var progress := "Exit blocked" if job.blocked else "%d%%" % roundi(job.progress() * 100.0)
		_jobs.set_item_text(index, "%s  ·  %s" % [data.name, progress])


func _build_sidebar() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var sidebar := PanelContainer.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.053, 0.102, 0.151, 0.96)
	panel.content_margin_left = 13.0
	panel.content_margin_right = 13.0
	panel.content_margin_top = 11.0
	panel.content_margin_bottom = 11.0
	sidebar.add_theme_stylebox_override("panel", panel)
	layer.add_child(sidebar)
	sidebar.anchor_left = 1.0
	sidebar.anchor_right = 1.0
	sidebar.offset_left = -247.0
	sidebar.offset_right = -9.0
	sidebar.offset_top = 63.0
	sidebar.offset_bottom = 563.0
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 3)
	scroll.add_child(stack)
	_hud_title.add_theme_font_size_override("font_size", 20)
	stack.add_child(_hud_title)
	stack.add_child(_power)
	_add_section(stack, "Build structures")
	for kind: StringName in BUILD_OPTIONS:
		_add_build_button(stack, kind)
	_add_section(stack, "Train units")
	for kind: StringName in TRAIN_OPTIONS:
		_add_train_button(stack, kind)
	var order_header := HBoxContainer.new()
	var order_title := Label.new()
	order_title.text = "Orders"
	order_title.modulate = Color("#a4dbe7")
	order_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_header.add_child(order_title)
	_cancel_button.text = "Cancel order"
	_cancel_button.focus_mode = Control.FOCUS_NONE
	_cancel_button.pressed.connect(_cancel_selection)
	order_header.add_child(_cancel_button)
	stack.add_child(order_header)
	_jobs.custom_minimum_size.y = 65
	_jobs.focus_mode = Control.FOCUS_NONE
	stack.add_child(_jobs)
	_instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction.add_theme_font_size_override("font_size", 13)
	stack.add_child(_instruction)
	if _simulation.fog.tracks(_player):
		_add_section(stack, "Advanced structures")
		for kind: StringName in Catalog.BUILD_ORDER:
			if not _build_buttons.has(kind):
				_add_build_button(stack, kind)
		_add_section(stack, "Faction roster")
		for kind: StringName in Catalog.UNITS:
			if not _train_buttons.has(kind) and Profile.available_to(kind, _simulation.economy.faction(_player)):
				_add_train_button(stack, kind)
	cancel_placement()


func _add_build_button(parent: VBoxContainer, kind: StringName) -> void:
	var button := _catalog_button(Catalog.BUILDINGS[kind])
	button.pressed.connect(begin_placement.bind(kind))
	parent.add_child(button)
	_build_buttons[kind] = button


func _add_train_button(parent: VBoxContainer, kind: StringName) -> void:
	var button := _catalog_button(Catalog.UNITS[kind])
	button.pressed.connect(_train.bind(kind))
	parent.add_child(button)
	_train_buttons[kind] = button


func _add_section(parent: VBoxContainer, title: String) -> void:
	var heading := Label.new()
	heading.text = title
	heading.modulate = Color("#a4dbe7")
	parent.add_child(heading)


func _catalog_button(data: Dictionary) -> Button:
	var button := Button.new()
	button.text = "%s · %d" % [data.name, data.cost]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_ALL if _simulation.fog.tracks(_player) else Control.FOCUS_NONE
	var detail := "%s · %d credits · %ss" % [data.name, data.cost, data.get("build_seconds", data.get("seconds", 0))]
	if data.has("tier"):
		detail += "\nTier %d · %s · %s" % [data.tier, Catalog.BUILDINGS[data.producer].name, data.role]
	var prerequisites: PackedStringArray = []
	for needed: StringName in data.get("requires", []):
		prerequisites.append(Catalog.BUILDINGS[needed].name)
	if not prerequisites.is_empty():
		detail += "\nRequires %s" % ", ".join(prerequisites)
	button.set_meta(&"catalog_tooltip", detail)
	return button


func _exit_tree() -> void:
	for control in [_hud_title, _power, _instruction, _jobs, _cancel_button]:
		if control.get_parent() == null:
			control.free()


func _add_structure(structure: Structure) -> void:
	if structure.ready and _simulation.fog.tracks(_player):
		var faction := _simulation.economy.faction(structure.player_id)
		var model := Catalog.building_model(structure.kind)
		var asset := load("res://assets/models/%s/buildings/%s.glb" % [faction, model]) as PackedScene
		if asset != null:
			var figure := asset.instantiate() as Node3D
			figure.scale = Vector3.ONE * (float(structure.footprint.size.x) * 0.42)
			figure.position = _footprint_center(structure.footprint, 0.0)
			add_child(figure)
			_structure_views[structure.id] = figure
			return
	var height := 0.35 if not structure.ready else 0.85
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(structure.footprint.size.x - 0.1, height, structure.footprint.size.y - 0.1)
	box.material = _building_material(structure)
	view.mesh = box
	view.position = _footprint_center(structure.footprint, height / 2.0)
	add_child(view)
	_structure_views[structure.id] = view


func _complete_structure(structure: Structure) -> void:
	_remove_structure(structure)
	_add_structure(structure)
	if structure.player_id == _player:
		print("IRON_FRONT_STRUCTURE_READY=", structure.kind)


func _remove_structure(structure: Structure) -> void:
	_structure_views[structure.id].queue_free()
	_structure_views.erase(structure.id)


func _building_material(structure: Structure) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var colors := {
		&"command_center": Color("#547a9d"),
		&"generator": Color("#0ba8c6"),
		&"refinery": Color("#328f72"),
		&"barracks": Color("#647bd7"),
		&"factory": Color("#a27558"),
	}
	var color: Color = colors.get(structure.kind, Color("#61748a"))
	if _simulation.fog.tracks(_player):
		color = Factions.COLORS[_simulation.economy.faction(structure.player_id)]
	material.albedo_color = color if structure.ready else color.darkened(0.47)
	return material


func _add_deposit(cell: Vector2i) -> void:
	var cluster := MeshInstance3D.new()
	var crystal := PrismMesh.new()
	crystal.size = Vector3(0.85, 0.74, 0.85)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#62efab")
	material.emission_enabled = true
	material.emission = Color("#26754d")
	crystal.material = material
	cluster.mesh = crystal
	cluster.position = _footprint_center(Rect2i(cell, Vector2i.ONE), 0.38)
	add_child(cluster)
	_deposit_views[cell] = cluster


func _footprint_center(footprint: Rect2i, height: float) -> Vector3:
	return Vector3(
		footprint.position.x + (footprint.size.x - 1) * 0.5,
		height,
		footprint.position.y + (footprint.size.y - 1) * 0.5,
	)


func _show_delivery(player_id: int, _harvester_id: int, amount: int) -> void:
	if player_id == _player:
		_instruction.text = "Flux delivered · +%d credits" % amount
		print("IRON_FRONT_FLUX_DELIVERED=", amount)
