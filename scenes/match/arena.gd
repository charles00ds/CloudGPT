extends Node3D
## Test-arena adapter. The model owns commands, movement and state.

const Graphics := preload("res://scripts/ui/settings/graphics_preferences.gd")
const Audio := preload("res://scripts/audio/session_audio.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const FogTexture := preload("res://scripts/fog/fog_texture.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Selection := preload("res://scripts/selection/match_selection.gd")
const SelectionOverlay := preload("res://scripts/selection/selection_overlay.gd")
const UnitMeshBatches := preload("res://scenes/units/unit_mesh_batches.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")
const CombatFeedback := preload("res://scenes/units/combat_feedback.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")
const EconomyView := preload("res://scenes/buildings/arena_economy.gd")
const Battlefield := preload("res://scenes/match/battlefield.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const DustlineOverview := preload("res://scenes/maps/dustline_basin/overview.gd")
const MatchHud := preload("res://scenes/ui/hud/match_hud.gd")
const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const Shortcuts := preload("res://scripts/save/settings/shortcut_catalog.gd")
const MatchFlow := preload("res://scenes/match/presentation/match_flow.gd")
const Objectives := preload("res://scripts/tutorial/objectives.gd")
const ObjectivePanel := preload("res://scenes/tutorial/objective_panel.gd")

const PLAYER: int = 1
const OPPONENT_ID: int = 2
const CAMERA_SPEED: float = 11.0
const DRAG_PIXELS: float = 7.0
const SEED: int = 18081
const ARENA := Rect2i(-13, -10, 26, 20)
const CAMERA_OFFSET := Vector3(11.0, 15.0, 13.0)

@export var skirmish := false
@export var battlefield_id: StringName
@export var training := false

var battlefield: Battlefield
var difficulty := Opponent.Difficulty.NORMAL

var simulation: Simulation
var fog_texture: FogTexture
var terrain: Node3D
var player_faction := Factions.MERIDIAN
var overview: DustlineOverview
var economy_view := EconomyView.new()
var selection := Selection.new()
var camera := Camera3D.new()
var camera_target := Vector3.ZERO
var home_cell := Vector2i.ZERO
var status := Label.new()
var overlay := SelectionOverlay.new()
var views: Dictionary[int, Node3D] = {}
var rings: Dictionary[int, MeshInstance3D] = {}
var _ring_meshes: Dictionary[Color, TorusMesh] = {}
var _unit_assets: Dictionary[String, PackedScene] = {}
var _visibility_tick := -1
var _unit_batches: UnitMeshBatches
var pressed_keys: Dictionary[int, StringName] = {}
var match_hud: MatchHud
var settings: Settings
var target_kind := -1
var target_entity := 0
var start_pointer := Vector2.ZERO
var pointer_down: bool = false
var pointer_seen := false
var attack_target_pending: bool = false
var focused: bool = true
var _tab_hidden := false
var _browser_document: JavaScriptObject
var _visibility_callback: JavaScriptObject
var accumulator: float = 0.0
var last_group: int = 0
var last_group_msec: int = 0
var reported_arrival: Dictionary[int, bool] = {}
var flow := MatchFlow.new()
var objectives: Objectives
var objective_panel: ObjectivePanel
var objective_marker: Label3D
var flux_delivered := 0
var units_lost := 0
var enemy_structures_lost := 0


func _ready() -> void:
	var blocked: Array[Vector2i] = [
		Vector2i(-1, -3), Vector2i(-1, -2), Vector2i(-1, -1),
		Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
		Vector2i(1, 1), Vector2i(3, -4), Vector2i(4, -4),
	]
	var seed := SEED
	var bounds := ARENA
	if not battlefield_id.is_empty():
		battlefield = Battlefield.new(battlefield_id)
		bounds = battlefield.bounds
		blocked = battlefield.blocked
		if not training:
			player_faction = get_tree().get_meta(&"skirmish_faction", Factions.MERIDIAN)
			difficulty = get_tree().get_meta(&"skirmish_difficulty", Opponent.Difficulty.NORMAL)
		seed = battlefield.seed if training else int(get_tree().get_meta(&"skirmish_seed", battlefield.seed))
	simulation = Simulation.new(bounds, blocked, seed)
	_build_stage(blocked)
	if battlefield != null:
		_unit_batches = UnitMeshBatches.new()
		add_child(_unit_batches)
	simulation.unit_added.connect(_on_unit_added)
	add_child(flow)
	flow.paused_changed.connect(_on_pause)
	if training:
		_spawn_training()
	elif battlefield != null:
		simulation.economy.reserve_placement(battlefield.placement_blocked)
		_spawn_battlefield()
	else:
		_spawn_test_arena()
	home_cell = Vector2i(roundi(camera_target.x), roundi(camera_target.z))
	if skirmish:
		simulation.enable_skirmish(PLAYER, OPPONENT_ID, not training, battlefield != null, difficulty)
		if battlefield != null:
			fog_texture = FogTexture.new(simulation, PLAYER)
			terrain.setup_fog(fog_texture.texture)
			terrain.update_fog(simulation.fog, PLAYER)
			print("IRON_FRONT_BATTLEFIELD_FACTION=", player_faction)
			if battlefield_id == Battlefield.DUSTLINE:
				print("IRON_FRONT_DUSTLINE_FACTION=", player_faction)
		var feedback := CombatFeedback.new()
		add_child(feedback)
		simulation.combat.damage_applied.connect(
			func(from: Vector2i, to: Vector2i, amount: int, health: int, destroyed: bool) -> void:
				if simulation.fog.is_visible(PLAYER, from) and simulation.fog.is_visible(PLAYER, to):
					feedback.show_damage(from, to, amount, health, destroyed)
					Audio.current(get_tree()).combat_cue(&"pulse", from)
					Audio.current(get_tree()).combat_cue(&"impact", to)
		)
		simulation.combat.repaired.connect(func(at: Vector2i, amount: int, cost: int) -> void:
			if simulation.fog.is_visible(PLAYER, at):
				feedback.show_repair(at, amount, cost)
		)
		simulation.combat.unit_destroyed.connect(_on_unit_destroyed)
		simulation.match_finished.connect(_show_outcome)
		print("IRON_FRONT_SKIRMISH_READY")
	simulation.command_resolved.connect(_show_result)
	simulation.unit_stepped.connect(_on_unit_step)
	settings = Preferences.current(get_tree())
	Graphics.apply(get_viewport(), settings)
	_build_overlay()
	if training:
		_install_training()
	if battlefield != null:
		Audio.current(get_tree()).set_battlefield(battlefield_id)
	_watch_browser_visibility()
	add_child(economy_view)
	economy_view.initialize(simulation, PLAYER, match_hud == null)
	economy_view.order_requested.connect(_issue_economy)
	_update_camera(0.0)
	_refresh_unit_visibility()
	_show_selection()
	var match_title := "Field training" if training else (battlefield.name if battlefield != null else "Test arena")
	flow.present_battlefield(match_title)
	print("IRON_FRONT_ARENA_READY seed=", seed)
	if training:
		print("IRON_FRONT_TRAINING_READY")
	elif battlefield != null:
		print("IRON_FRONT_BATTLEFIELD_READY=", battlefield.name, " difficulty=", Opponent.DIFFICULTY_NAMES[difficulty], " seed=", seed)
		if battlefield_id == Battlefield.DUSTLINE:
			print("IRON_FRONT_DUSTLINE_READY")


func _spawn_training() -> void:
	var economy := simulation.economy
	economy.start_player(PLAYER, battlefield.home, Factions.MERIDIAN)
	economy.start_player(OPPONENT_ID, Battlefield.opposite_home(battlefield.home), Factions.FORGE)
	economy.add_ready_structure(PLAYER, &"generator", Vector2i(-34, -1))
	economy.add_ready_structure(PLAYER, &"refinery", Vector2i(-33, -5))
	economy.add_deposit(Objectives.FLUX_MARK, battlefield.deposits[Objectives.FLUX_MARK])
	simulation.add_unit(1, PLAYER, Vector2i(-28, 2), &"rifle")
	simulation.add_unit(2, PLAYER, Vector2i(-29, -2), &"harvester")
	_center_on_cell(battlefield.camera_start)


func _install_training() -> void:
	objectives = Objectives.new()
	objective_panel = ObjectivePanel.new()
	match_hud.get_parent().add_child(objective_panel)
	objective_marker = Label3D.new()
	objective_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	objective_marker.no_depth_test = true
	objective_marker.modulate = Color("#9bf1f3")
	objective_marker.font_size = 26
	objective_marker.outline_size = 10
	objective_marker.pixel_size = 0.024
	add_child(objective_marker)
	objectives.changed.connect(_show_training_step)
	objectives.complete.connect(func() -> void:
		print("IRON_FRONT_TRAINING_COMPLETE")
		flow.show_results("Training complete", "You’re ready to command a skirmish.", "", true)
	)
	_show_training_step(Objectives.Step.SELECT)


func _show_training_step(step: Objectives.Step) -> void:
	objective_panel.show_step(step)
	objective_marker.visible = true
	var marks := {
		Objectives.Step.SELECT: ["Rifle squad", Vector2i(-28, 2)],
		Objectives.Step.MOVE: ["Move here", Objectives.MOVE_MARK],
		Objectives.Step.BUILD: ["Barracks site", Objectives.BUILD_MARK],
		Objectives.Step.HARVEST: ["Flux deposit", Objectives.FLUX_MARK],
	}
	match step:
		Objectives.Step.COMBAT:
			for offset in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, 0)]:
				var cell: Vector2i = Objectives.TARGET_MARK + offset
				if simulation.add_unit(Objectives.TARGET_ID, OPPONENT_ID, cell, &"rifle"):
					marks[step] = ["Forge patrol", cell]
					break
	if marks.has(step):
		objective_marker.text = "▾  " + marks[step][0]
		objective_marker.position = _cell_position(marks[step][1]) + Vector3.UP * 1.45
	else:
		objective_marker.hide()
	print("IRON_FRONT_TRAINING_STEP=", Objectives.Step.keys()[step])


func _on_pause(paused: bool) -> void:
	pressed_keys.clear()
	accumulator = 0.0
	overlay.is_dragging = false
	overlay.queue_redraw()
	pointer_down = false
	Audio.current(get_tree()).pause_battlefield(paused or _tab_hidden or not focused)
	Audio.current(get_tree()).interface_cue(&"cancel" if paused else &"confirm")
	if match_hud != null:
		match_hud.visible = not paused
	if training:
		objective_panel.visible = not paused
	print("IRON_FRONT_MATCH_PAUSED=", paused)


func _spawn_battlefield() -> void:
	simulation.economy.start_player(PLAYER, battlefield.home, player_faction)
	simulation.economy.start_player(OPPONENT_ID, Battlefield.opposite_home(battlefield.home), Factions.opponent(player_faction))
	for cell in battlefield.deposits:
		simulation.economy.add_deposit(cell, battlefield.deposits[cell])
	var id := 1
	for kind: StringName in battlefield.starters:
		for cell: Vector2i in battlefield.starters[kind]:
			simulation.add_unit(id, PLAYER, cell, kind)
			simulation.add_unit(id + 1, OPPONENT_ID, Battlefield.opposite(cell), kind)
			id += 2
	_center_on_cell(battlefield.camera_start)


func _spawn_test_arena() -> void:
	simulation.economy.start_player(PLAYER, Vector2i(-10, 4))
	var rival_base := Vector2i(6, -6) if skirmish else Vector2i(8, -7)
	simulation.economy.start_player(OPPONENT_ID, rival_base, Factions.FORGE)
	simulation.economy.add_deposit(Vector2i(-9, -5), 4000)
	simulation.economy.add_deposit(Vector2i(6, 4), 5500)
	if skirmish:
		simulation.economy.add_deposit(Vector2i(10, -7), 4000)
	var starts: Array[Vector2i] = [
		Vector2i(-6, 2), Vector2i(-5, 2), Vector2i(-6, 3), Vector2i(-5, 3),
		Vector2i(6, -3), Vector2i(7, -4),
	]
	for index in starts.size():
		var player := PLAYER if index < 4 else OPPONENT_ID
		var unit_kind: StringName = &""
		if skirmish:
			unit_kind = &"rocket" if index in [0, 2, 5] else &"rifle"
		simulation.add_unit(index + 1, player, starts[index], unit_kind)
	simulation.add_unit(7, PLAYER, Vector2i(-9, -3), &"harvester")
	if skirmish:
		simulation.add_unit(8, OPPONENT_ID, Vector2i(10, -5), &"harvester")
		simulation.add_unit(9, PLAYER, Vector2i(-10, 1), &"engineer")


func _process(delta: float) -> void:
	if not focused or _tab_hidden or flow.paused or flow.finished or (match_hud != null and match_hud.settings_open()):
		return
	accumulator += minf(delta, Simulation.TICK_SECONDS * 4.0)
	while accumulator >= Simulation.TICK_SECONDS:
		simulation.advance()
		accumulator -= Simulation.TICK_SECONDS
	_update_camera(delta)
	if fog_texture != null:
		fog_texture.refresh()
		terrain.update_fog(simulation.fog, PLAYER)
	if simulation.tick != _visibility_tick:
		_refresh_unit_visibility()
		_visibility_tick = simulation.tick
	for id in views:
		var view := views[id]
		if not view.visible:
			continue
		var unit := simulation.units[id]
		if unit.previous_cell == unit.cell:
			continue
		var elapsed: float = float(simulation.tick - unit.step_tick) + accumulator / Simulation.TICK_SECONDS
		var weight := clampf(elapsed / unit.step_ticks, 0.0, 1.0)
		if unit.player_id != PLAYER and not simulation.fog.is_visible(PLAYER, unit.previous_cell):
			weight = 1.0
		var position := _cell_position(unit.previous_cell).lerp(_cell_position(unit.cell), weight)
		if view.position != position:
			view.position = position
			if _unit_batches != null:
				_unit_batches.move_unit(id, position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		focused = false
		_update_suspension()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		focused = true
		_update_suspension()


func _watch_browser_visibility() -> void:
	if not OS.has_feature("web"):
		return
	_browser_document = JavaScriptBridge.get_interface("document")
	if _browser_document == null:
		return
	_visibility_callback = JavaScriptBridge.create_callback(_on_browser_visibility)
	_browser_document.addEventListener("visibilitychange", _visibility_callback)
	_on_browser_visibility([])


func _on_browser_visibility(_arguments: Array) -> void:
	var was_hidden := _tab_hidden
	_tab_hidden = bool(_browser_document.hidden)
	if was_hidden == _tab_hidden:
		return
	_update_suspension()
	print("IRON_FRONT_TAB_HIDDEN=", _tab_hidden)


func _update_suspension() -> void:
	accumulator = 0.0
	if not focused or _tab_hidden:
		pressed_keys.clear()
		pointer_down = false
		pointer_seen = false
		attack_target_pending = false
		target_kind = -1
		overlay.is_dragging = false
		overlay.queue_redraw()
	if is_inside_tree() and battlefield != null:
		var audio := Audio.current(get_tree())
		if audio != null:
			audio.pause_battlefield(not focused or _tab_hidden or flow.paused or flow.finished)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed:
		pressed_keys.erase(Shortcuts.from_event(event).keycode)
	if pointer_down and event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			_finish_pointer(button)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _tab_hidden or flow.finished:
		return
	if flow.paused:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			flow.toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if match_hud != null and match_hud.settings_open():
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			match_hud.dismiss_settings()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		pointer_seen = motion.position != Vector2.ZERO
		if economy_view.is_placing():
			economy_view.update_hover(_screen_cell(motion.position))
		elif pointer_down:
			overlay.selection_rect = Rect2(start_pointer, motion.position - start_pointer).abs()
			overlay.is_dragging = start_pointer.distance_to(motion.position) >= DRAG_PIXELS
			overlay.queue_redraw()
	elif event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)
	elif event is InputEventKey:
		_key(event as InputEventKey)


func _mouse_button(event: InputEventMouseButton) -> void:
	if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var control := get_viewport().gui_get_focus_owner()
		if control != null:
			control.release_focus()
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				pointer_down = true
				start_pointer = event.position
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				attack_target_pending = false
				var cancelling_target := target_kind >= 0
				target_kind = -1
				if economy_view.is_placing():
					economy_view.cancel_placement()
				elif cancelling_target:
					_show_selection()
				else:
					_issue_contextual(_screen_cell(event.position))
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
				camera.size = clampf(camera.size + direction * 1.6, 10.0, 48.0 if battlefield != null else 29.0)
		_:
			return
	get_viewport().set_input_as_handled()


func _finish_pointer(event: InputEventMouseButton) -> void:
	pointer_down = false
	overlay.is_dragging = false
	overlay.queue_redraw()
	if economy_view.is_placing():
		economy_view.submit_placement(_screen_cell(event.position))
	elif target_kind >= 0:
		var cell := _screen_cell(event.position)
		if target_kind == Command.Kind.RALLY:
			_issue_economy(Command.Kind.RALLY, &"", target_entity, cell)
		else:
			_issue(Command.Kind.MOVE, cell)
		target_kind = -1
	elif attack_target_pending:
		var cell := _screen_cell(event.position)
		if not _issue_battle_target(cell):
			_issue(Command.Kind.ATTACK_MOVE, cell)
		attack_target_pending = false
	else:
		_select_at(event.position, event.shift_pressed)


func _key(event: InputEventKey) -> void:
	if event.echo or not event.pressed:
		return
	var key: Key = Shortcuts.from_event(event).keycode
	if key == KEY_ESCAPE and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed:
		if economy_view.is_placing():
			economy_view.cancel_placement()
			Audio.current(get_tree()).interface_cue(&"cancel")
		elif attack_target_pending or target_kind >= 0:
			Audio.current(get_tree()).interface_cue(&"cancel")
			attack_target_pending = false
			target_kind = -1
			_show_selection()
		else:
			flow.toggle_pause()
		get_viewport().set_input_as_handled()
		return
	var context := Shortcuts.Context.MATCH if selection.selected.is_empty() else Shortcuts.Context.MATCH_SELECTION
	for slot in range(1, 10):
		if settings.matches_shortcut(Shortcuts.assign_group(slot), event, context):
			selection.assign_group(slot)
			_report_feedback("Control group %d saved" % slot)
			print("IRON_FRONT_ARENA_GROUP_SAVED=", slot, " units=", selection.selected.size())
			get_viewport().set_input_as_handled()
			return
		if settings.matches_shortcut(Shortcuts.recall_group(slot), event, context):
			selection.recall_group(slot)
			_show_selection()
			var now := Time.get_ticks_msec()
			if last_group == slot and now - last_group_msec <= 330 and not selection.selected.is_empty():
				_center_selection()
			last_group = slot
			last_group_msec = now
			get_viewport().set_input_as_handled()
			return
	if match_hud != null and settings.matches_shortcut(Shortcuts.CENTER_BASE, event, context):
		_center_on_cell(home_cell)
	elif settings.matches_shortcut(Shortcuts.ATTACK_MOVE, event, context):
		_arm_target(Command.Kind.ATTACK_MOVE, 0)
	elif settings.matches_shortcut(Shortcuts.STOP, event, context):
		_issue(Command.Kind.STOP)
	elif settings.matches_shortcut(Shortcuts.HOLD_POSITION, event, context):
		_issue(Command.Kind.HOLD)
	elif match_hud != null and settings.matches_shortcut(Shortcuts.JUMP_TO_ALERT, event, context):
		match_hud.jump_to_alert()
	else:
		for action in [Shortcuts.PAN_UP, Shortcuts.PAN_LEFT, Shortcuts.PAN_DOWN, Shortcuts.PAN_RIGHT]:
			if settings.matches_shortcut(action, event, context):
				pressed_keys[key] = action
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()


func _arm_target(kind: Command.Kind, entity: int) -> void:
	economy_view.cancel_placement()
	target_kind = -1
	attack_target_pending = kind == Command.Kind.ATTACK_MOVE
	if attack_target_pending:
		_report_feedback("Attack-move: click a destination")
		print("IRON_FRONT_ARENA_ATTACK_ARMED")
	else:
		target_kind = kind
		target_entity = entity
		_report_feedback("Rally: click a destination" if kind == Command.Kind.RALLY else "Move: click a destination")


func _select_at(pointer: Vector2, toggle: bool) -> void:
	var ids: Array[int] = []
	var click := pointer.distance_to(start_pointer) < DRAG_PIXELS
	var best_distance := 22.0
	var rect := Rect2(start_pointer, pointer - start_pointer).abs()
	for id in views:
		if simulation.units[id].player_id != PLAYER:
			continue
		var screen := camera.unproject_position(views[id].position + Vector3.UP * 0.3)
		if click:
			var distance := screen.distance_to(pointer)
			if distance < best_distance:
				best_distance = distance
				ids.assign([id])
		elif rect.has_point(screen):
			ids.append(id)
	selection.set_units(ids, toggle)
	_show_selection()


func _show_selection() -> void:
	if objectives != null:
		objectives.selected(selection.selected)
	for id in rings:
		rings[id].visible = selection.selected.has(id)
	_report_feedback("%d selected" % selection.selected.size())
	if match_hud != null:
		match_hud.set_selected(selection.selected)
	print("IRON_FRONT_ARENA_SELECTED=", selection.selected.size())


func _issue(kind: Command.Kind, target: Vector2i = Vector2i.ZERO) -> void:
	simulation.enqueue(Command.new(PLAYER, selection.selected, kind, target, simulation.tick + 1))


func _issue_contextual(cell: Vector2i) -> void:
	if _issue_battle_target(cell):
		return
	var economy := simulation.economy
	var structure_id := economy.structure_at(cell)
	var structure: Structure = economy.structures.get(structure_id)
	var harvest: bool = economy.deposits.get(cell, 0) > 0
	var unload: bool = structure != null and structure.kind == &"refinery" and structure.player_id == PLAYER
	if not harvest and not unload:
		_issue(Command.Kind.MOVE, cell)
		return
	var harvesters: Array[int] = []
	for id in selection.selected:
		var unit := simulation.units[id]
		if unit.kind == &"harvester" and (not unload or unit.flux_cargo > 0):
			harvesters.append(id)
	var order := Command.Kind.HARVEST if harvest else Command.Kind.UNLOAD
	simulation.enqueue(Command.new(PLAYER, harvesters, order, cell, simulation.tick + 1, &"", structure_id))


func _issue_battle_target(cell: Vector2i) -> bool:
	if not skirmish or not simulation.fog.is_visible(PLAYER, cell):
		return false
	var defender := simulation.occupied.get(cell, 0) as int
	var unit: Unit = simulation.units.get(defender)
	var structure_id := simulation.economy.structure_at(cell)
	var structure: Structure = simulation.economy.structures.get(structure_id)
	var order := Command.Kind.ATTACK_UNIT
	var target := defender
	if unit == null or unit.player_id == PLAYER:
		if structure == null:
			return false
		target = structure_id
		order = Command.Kind.REPAIR if structure.player_id == PLAYER else Command.Kind.ATTACK_STRUCTURE
	var actors: Array[int] = []
	for id in selection.selected:
		var selected := simulation.units[id]
		if order == Command.Kind.REPAIR and selected.kind == &"engineer":
			actors.append(id)
		elif order != Command.Kind.REPAIR and Profile.UNITS.get(selected.kind, {}).has("damage"):
			actors.append(id)
	if actors.is_empty() and order == Command.Kind.REPAIR:
		return false
	simulation.enqueue(Command.new(PLAYER, actors, order, cell, simulation.tick + 1, &"", target))
	return true


func _issue_economy(kind: Command.Kind, item: StringName, entity_id: int, cell: Vector2i) -> void:
	simulation.enqueue(Command.new(PLAYER, [], kind, cell, simulation.tick + 1, item, entity_id))


func _show_result(command: Command, accepted: bool, reason: String) -> void:
	if command.player_id != PLAYER:
		return
	if objectives != null:
		objectives.command_resolved(command, accepted)
	if not accepted:
		_report_feedback(reason)
		print("IRON_FRONT_ARENA_ORDER_REJECTED=", reason)
		return
	for id in command.units:
		reported_arrival.erase(id)
	var names := ["Move", "Attack-move", "Stop", "Hold", "Harvest", "Build queued", "Training queued", "Order cancelled", "Unload", "Attack unit", "Attack structure", "Repair", "Rally set"]
	var copy: String = names[command.kind]
	if command.kind <= Command.Kind.HARVEST:
		copy += " · %d selected" % selection.selected.size()
	_report_feedback(copy)
	print("IRON_FRONT_ARENA_ORDER=", names[command.kind], " units=", command.units.size())


func _report_feedback(copy: String) -> void:
	status.text = copy
	if match_hud != null:
		match_hud.set_feedback(copy)


func _on_unit_step(id: int, _previous: Vector2i, cell: Vector2i, _tick: int) -> void:
	if objectives != null:
		objectives.unit_stepped(id)
	if cell == simulation.units[id].goal and not reported_arrival.has(id):
		reported_arrival[id] = true
		print("IRON_FRONT_ARENA_ARRIVED=", id, " cell=", cell)


func _center_selection() -> void:
	var center := Vector3.ZERO
	for id in selection.selected:
		center += views[id].position
	camera_target = center / selection.selected.size()


func _center_on_cell(cell: Vector2i) -> void:
	camera_target = _cell_position(cell)


func _update_camera(delta: float) -> void:
	var active := pressed_keys.values()
	var horizontal := int(Shortcuts.PAN_RIGHT in active) - int(Shortcuts.PAN_LEFT in active)
	var vertical := int(Shortcuts.PAN_DOWN in active) - int(Shortcuts.PAN_UP in active)
	if match_hud != null and settings.edge_scroll and pointer_seen:
		var pointer := get_viewport().get_mouse_position()
		var area := get_viewport().get_visible_rect()
		if area.has_point(pointer) and not match_hud.pointer_on_panel(pointer):
			horizontal = clampi(horizontal + int(pointer.x > area.end.x - 7) - int(pointer.x < 7), -1, 1)
			vertical = clampi(vertical + int(pointer.y > area.end.y - 7) - int(pointer.y < 7), -1, 1)
	var right := Vector3(CAMERA_OFFSET.z, 0.0, -CAMERA_OFFSET.x).normalized()
	var back := Vector3(CAMERA_OFFSET.x, 0.0, CAMERA_OFFSET.z).normalized()
	camera_target += (right * horizontal + back * vertical).normalized() * CAMERA_SPEED * delta
	var bounds := simulation.grid.bounds
	camera_target.x = clampf(camera_target.x, bounds.position.x, bounds.end.x - 1)
	camera_target.z = clampf(camera_target.z, bounds.position.y, bounds.end.y - 1)
	camera.look_at_from_position(camera_target + CAMERA_OFFSET, camera_target)
	var camera_cell := Vector2i(roundi(camera_target.x), roundi(camera_target.z))
	if overview != null:
		overview.focus_at(camera_cell)
	if match_hud != null:
		match_hud.focus_map(camera_cell)


func _screen_cell(screen: Vector2) -> Vector2i:
	var ray_origin := camera.project_ray_origin(screen)
	var ray_direction := camera.project_ray_normal(screen)
	var intersection: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_direction)
	if intersection == null:
		return simulation.grid.bounds.end
	var world := intersection as Vector3
	return Vector2i(roundi(world.x), roundi(world.z))


func _cell_position(cell: Vector2i) -> Vector3:
	return Vector3(cell.x, 0.0, cell.y)


func _build_stage(blocked: Array[Vector2i]) -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#aec4de")
	world.environment.ambient_light_energy = 0.7
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54.0, -30.0, 0.0)
	sun.light_energy = 1.2
	sun.add_to_group(Graphics.SHADOW_LIGHTS)
	add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 24.0 if battlefield != null else 20.0
	camera.current = true
	add_child(camera)
	if battlefield != null:
		terrain = Battlefield.terrain_for(battlefield_id)
		add_child(terrain)
		return
	var floor := _box(Vector3(ARENA.size.x, 0.12, ARENA.size.y), Color("#263649"))
	floor.position = Vector3(-0.5, -0.07, -0.5)
	add_child(floor)
	var visual_rng := RandomNumberGenerator.new()
	visual_rng.seed = SEED
	for cell in blocked:
		var height := visual_rng.randf_range(0.42, 0.86)
		var obstacle := _box(Vector3(0.94, height, 0.94), Color("#575e6d"))
		obstacle.position = _cell_position(cell) + Vector3.UP * height / 2.0
		add_child(obstacle)
	var grid_mesh := ImmediateMesh.new()
	grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material(Color("#354863"), true))
	for x in range(ARENA.position.x, ARENA.end.x + 1):
		grid_mesh.surface_add_vertex(Vector3(x - 0.5, 0.003, ARENA.position.y - 0.5))
		grid_mesh.surface_add_vertex(Vector3(x - 0.5, 0.003, ARENA.end.y - 0.5))
	for z in range(ARENA.position.y, ARENA.end.y + 1):
		grid_mesh.surface_add_vertex(Vector3(ARENA.position.x - 0.5, 0.003, z - 0.5))
		grid_mesh.surface_add_vertex(Vector3(ARENA.end.x - 0.5, 0.003, z - 0.5))
	grid_mesh.surface_end()
	var grid_view := MeshInstance3D.new()
	grid_view.mesh = grid_mesh
	add_child(grid_view)


func _on_unit_added(unit: Unit) -> void:
	_build_unit(unit.id, unit.player_id, unit.cell, unit.kind)
	if simulation.tick > 0 and unit.player_id == PLAYER:
		Audio.current(get_tree()).economy_cue(&"unit")
	if objectives != null:
		objectives.unit_added(unit)
	if not unit.kind.is_empty():
		print("IRON_FRONT_UNIT_ADDED=", unit.kind, " player=", unit.player_id)


func _on_unit_destroyed(unit: Unit) -> void:
	if _unit_batches != null:
		_unit_batches.remove_unit(unit.id)
	views[unit.id].queue_free()
	views.erase(unit.id)
	rings.erase(unit.id)
	reported_arrival.erase(unit.id)
	if unit.player_id == PLAYER:
		units_lost += 1
		if match_hud != null:
			match_hud.alert("Unit lost", unit.cell, 2)
		Audio.current(get_tree()).interface_cue(&"alert")
	if objectives != null:
		objectives.unit_destroyed(unit)
	var was_selected := selection.selected.has(unit.id)
	selection.erase_unit(unit.id)
	if was_selected:
		_show_selection()


func _build_unit(id: int, owner: int, cell: Vector2i, kind: StringName) -> void:
	var view := Node3D.new()
	view.position = _cell_position(cell)
	add_child(view)
	views[id] = view
	var faction := simulation.economy.faction(owner)
	var color: Color = Factions.COLORS[faction]
	if battlefield != null and Profile.UNITS.has(kind):
		var model: String = Profile.UNITS[kind].model
		var asset_path := "res://assets/models/%s/units/%s.glb" % [faction, model]
		if not _unit_assets.has(asset_path):
			_unit_assets[asset_path] = load(asset_path) as PackedScene
		var asset := _unit_assets[asset_path]
		if asset == null or not _unit_batches.register_unit(id, asset_path, asset):
			_add_training_model(view, kind, color)
	else:
		_add_training_model(view, kind, color)
	view.visible = owner == PLAYER or simulation.fog.is_visible(PLAYER, cell)
	if _unit_batches != null:
		_unit_batches.set_unit_visible(id, view.visible, view.position)

	var ring := MeshInstance3D.new()
	if not _ring_meshes.has(color):
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.39
		ring_mesh.outer_radius = 0.46
		ring_mesh.rings = 16
		ring_mesh.ring_segments = 6
		ring_mesh.material = _material(color, true)
		_ring_meshes[color] = ring_mesh
	ring.mesh = _ring_meshes[color]
	ring.position.y = 0.03
	ring.visible = false
	view.add_child(ring)
	rings[id] = ring


func _add_training_model(view: Node3D, kind: StringName, color: Color) -> void:
	if kind == &"harvester":
		color = color.lerp(Color("#d6d483"), 0.62)
	elif kind == &"engineer":
		color = Color("#b8e5a6")
	var body_size := Vector3(0.78, 0.39, 0.81) if kind == &"harvester" else Vector3(0.64, 0.34, 0.68)
	var body := _box(body_size, color)
	body.position.y = 0.21
	view.add_child(body)
	var turret_size := Vector3(0.38, 0.22, 0.64) if kind == &"rocket" else Vector3(0.33, 0.16, 0.49)
	var turret := _box(turret_size, color.lightened(0.37))
	turret.position.y = 0.46
	view.add_child(turret)


func _refresh_unit_visibility() -> void:
	for id in views:
		var unit := simulation.units[id]
		var view := views[id]
		var visible := unit.player_id == PLAYER or simulation.fog.is_visible(PLAYER, unit.cell)
		if visible == view.visible:
			continue
		view.visible = visible
		if visible:
			view.position = _cell_position(unit.cell)
		if _unit_batches != null:
			_unit_batches.set_unit_visible(id, visible, view.position)


func _box(dimensions: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	box.material = _material(color)
	instance.mesh = box
	return instance


func _material(color: Color, unlit: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _build_overlay() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if battlefield != null and simulation.fog.tracks(PLAYER):
		_install_match_hud(canvas)
		return

	var header := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#122033")
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	header.add_theme_stylebox_override("panel", style)
	canvas.add_child(header)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var row := HBoxContainer.new()
	header.add_child(row)
	var title := Label.new()
	title.text = "IRON FRONT  /  SKIRMISH" if skirmish else "IRON FRONT  /  FIELD MANEUVERS"
	if battlefield != null:
		title.text = "IRON FRONT  /  %s  /  %s" % [battlefield.name.to_upper(), Factions.NAMES[player_faction]]
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(status)
	if not skirmish:
		var play := Button.new()
		play.text = "Start skirmish"
		play.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/match/skirmish.tscn"))
		row.add_child(play)
	var back := Button.new()
	back.text = "Back to relay"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/boot/foundation.tscn"))
	row.add_child(back)

	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", style)
	canvas.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE)
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var help := Label.new()
	help.text = "Click / drag select · Right-click move or harvest Flux · A attack-move · S stop · H hold\nArrows pan · Wheel zoom · Shift + number save group · Number recall"
	if skirmish:
		help.text = "Right-click to move, attack, harvest or repair · A attack-move · S stop · H hold\nDestroy all enemy command and production buildings · Arrows pan · Wheel zoom"
	if battlefield != null:
		help.text = "Right-click move, attack, harvest or repair · A attack-move · S stop · H hold\nArrows pan · Wheel zoom · Click minimap to jump · Home returns to base"
		overview = DustlineOverview.new()
		overview.simulation = simulation
		overview.fog_texture = fog_texture
		overview.configure(battlefield.name, battlefield.bounds, battlefield.overview)
		canvas.add_child(overview)
		overview.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
		overview.offset_left = 10.0
		overview.offset_right = 172.0
		overview.offset_top = -249.0
		overview.offset_bottom = -68.0
		overview.sector_selected.connect(_jump_to_battlefield_sector)
	footer.add_child(help)


func _jump_to_battlefield_sector(cell: Vector2i) -> void:
	_center_on_cell(cell)
	print("IRON_FRONT_BATTLEFIELD_CAMERA=", cell)
	if battlefield_id == Battlefield.DUSTLINE:
		print("IRON_FRONT_DUSTLINE_CAMERA=", cell)


func _install_match_hud(canvas: CanvasLayer) -> void:
	match_hud = MatchHud.new()
	match_hud.simulation = simulation
	match_hud.player = PLAYER
	match_hud.fog_texture = fog_texture
	match_hud.settings = settings
	match_hud.map_name = "Field training · %s" % battlefield.name if training else (
		"%s · %s" % [battlefield.name, Factions.NAMES[player_faction]]
	)
	match_hud.map_metadata = battlefield.overview
	match_hud.request_build.connect(func(kind: StringName) -> void:
		target_kind = -1
		attack_target_pending = false
		economy_view.begin_placement(kind)
	)
	match_hud.request_order.connect(func(kind: Command.Kind, subject: StringName, entity: int) -> void:
		if kind in [Command.Kind.STOP, Command.Kind.HOLD]:
			target_kind = -1
			attack_target_pending = false
			_issue(kind)
		else:
			_issue_economy(kind, subject, entity, Vector2i.ZERO)
	)
	match_hud.request_target.connect(_arm_target)
	match_hud.request_camera.connect(_jump_to_battlefield_sector)
	match_hud.request_exit.connect(flow.toggle_pause)
	match_hud.settings_changed.connect(func() -> void: pressed_keys.clear())
	economy_view.placement_feedback.connect(_report_feedback)
	simulation.economy.cargo_delivered.connect(func(owner: int, unit_id: int, amount: int) -> void:
		if owner == PLAYER and simulation.units.has(unit_id):
			match_hud.alert("Flux delivered +%d" % amount, simulation.units[unit_id].cell, 0)
			flux_delivered += amount
			Audio.current(get_tree()).economy_cue(&"flux")
			if objectives != null:
				objectives.cargo_delivered(owner)
	)
	simulation.economy.structure_completed.connect(func(structure: Structure) -> void:
		if structure.player_id == PLAYER:
			match_hud.alert("Construction complete", structure.footprint.position, 1)
			Audio.current(get_tree()).economy_cue(&"build")
			if objectives != null:
				objectives.structure_completed(structure)
	)
	simulation.economy.structure_destroyed.connect(func(structure: Structure) -> void:
		if structure.player_id == PLAYER:
			match_hud.alert("Structure lost", structure.footprint.position, 2)
			Audio.current(get_tree()).interface_cue(&"alert")
		else:
			enemy_structures_lost += 1
	)
	canvas.add_child(match_hud)


func _exit_tree() -> void:
	if _browser_document != null and _visibility_callback != null:
		_browser_document.removeEventListener("visibilitychange", _visibility_callback)
		_visibility_callback = null
		_browser_document = null
	var audio := Audio.current(get_tree())
	if battlefield != null and audio != null:
		audio.set_battlefield(&"")
	if status.get_parent() == null:
		status.free()


func _show_outcome(result: Outcome.State) -> void:
	var outcomes := {
		Outcome.State.VICTORY: ["Victory", "Enemy command and production eliminated."],
		Outcome.State.DEFEAT: ["Defeat", "Your command and production were eliminated."],
		Outcome.State.DRAW: ["Draw", "Both sides lost their final objective together."],
	}
	var copy: Array = outcomes[result]
	print("IRON_FRONT_SKIRMISH_RESULT=", copy[0])
	var seconds := floori(float(simulation.tick) / Simulation.TICKS_PER_SECOND)
	var stats := "%d:%02d   ·   Units lost %d   ·   Flux delivered %d   ·   Enemy buildings destroyed %d" % [
		floori(seconds / 60.0), seconds % 60, units_lost, flux_delivered, enemy_structures_lost,
	]
	flow.show_results(copy[0], copy[1], stats, false)
