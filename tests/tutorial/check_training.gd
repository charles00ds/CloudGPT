extends SceneTree

const Objectives := preload("res://scripts/tutorial/objectives.gd")
const ConsoleRoute := preload("res://scenes/menu/console_route.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Audio := preload("res://scripts/audio/session_audio.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const Storage := preload("res://scripts/save/settings/settings_storage.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ConsoleRoute.open(self, "Tutorial")
	var shell := current_scene
	_button(shell, "Start training").pressed.emit()
	await process_frame
	await process_frame
	var arena := current_scene
	arena.set_process(false)
	var simulation = arena.simulation
	_expect(arena.training and arena.objectives.step == Objectives.Step.SELECT, "Menu deploys training")
	_expect(simulation.economy.producer(1, &"refinery") > 0, "Training starts with a powered refinery")

	arena.flow.toggle_pause()
	_expect(arena.flow.paused, "Pause opens")
	_button(arena.flow, "Settings").pressed.emit()
	_expect(_button(arena.flow, "Back") != null, "Pause Settings opens")
	arena.flow.toggle_pause()
	_expect(arena.flow.paused and _button(arena.flow, "Resume match") != null, "Escape returns from Settings to Pause")
	_button(arena.flow, "Resume match").pressed.emit()
	_expect(not arena.flow.paused, "Resume closes pause")

	var first_squad: Array[int] = [1]
	arena.selection.set_units(first_squad, false)
	arena._show_selection()
	_expect(arena.objectives.step == Objectives.Step.MOVE, "Selection advances")
	_expect(arena.match_hud._portrait.visible, "Selected unit shows its faction portrait")
	arena._issue(Command.Kind.MOVE, Objectives.MOVE_MARK)
	_advance(simulation, 30)
	_expect(arena.objectives.step == Objectives.Step.BUILD, "A squad has moved")
	arena._issue_economy(Command.Kind.CONSTRUCT, &"barracks", 0, Objectives.BUILD_MARK)
	_advance(simulation, 420)
	_expect(arena.objectives.step == Objectives.Step.HARVEST, "Barracks completes")
	var harvesters: Array[int] = [2]
	arena.selection.set_units(harvesters, false)
	arena._issue_contextual(Objectives.FLUX_MARK)
	_advance(simulation, 480)
	_expect(arena.objectives.step == Objectives.Step.TRAIN and arena.flux_delivered > 0, "Flux delivery advances")

	arena._issue_economy(Command.Kind.TRAIN, &"rifle", 0, Vector2i.ZERO)
	_advance(simulation, 150)
	_expect(arena.objectives.step == Objectives.Step.COMBAT, "Training a rifle squad starts the combat lesson")
	var squads: Array[int] = []
	for unit in simulation.units.values():
		if unit.player_id == 1 and unit.kind == &"rifle":
			squads.append(unit.id)
	arena.selection.set_units(squads, false)
	arena._issue(Command.Kind.ATTACK_MOVE, Objectives.TARGET_MARK)
	_advance(simulation, 420)
	_expect(arena.objectives.step == Objectives.Step.COMPLETE and arena.flow.finished, "Combat concludes training")
	_button(arena.flow, "Configure skirmish").pressed.emit()
	_expect(current_scene.current_screen == "Skirmish", "Training results lead to skirmish setup")
	_button(current_scene, "Start skirmish").pressed.emit()
	await process_frame
	await process_frame
	_expect(not current_scene.training and current_scene.skirmish, "Skirmish launches after training")
	current_scene.flow.toggle_pause()
	_button(current_scene.flow, "Return to operations").pressed.emit()
	for child in current_scene.flow._pause_shell.get_children():
		if child is ConfirmationDialog:
			child.confirmed.emit()
			break
	_expect(current_scene.current_screen == "Operations", "Paused skirmish returns to operations")

	var audio := Audio.current(self)
	_expect(not audio.unlocked, "Audio waits for deliberate input")
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	audio._input(event)
	_expect(audio.unlocked, "Deliberate input unlocks audio")
	var storage := Storage.new("user://m3-audio-check.json")
	var settings := Settings.new(storage)
	settings.set_volume(&"Interface", 15)
	settings.set_volume(&"Effects", 35)
	settings.set_volume(&"Ambience", 0)
	_expect(settings.save_settings() == OK, "Volume settings save")
	var loaded := Settings.new(storage)
	loaded.load_settings()
	_expect(loaded.volume(&"Interface") == 15 and loaded.volume(&"Effects") == 35 and loaded.volume(&"Ambience") == 0,
		"Volume settings reload independently")
	audio.apply_settings(loaded)
	var interface := AudioServer.get_bus_index(&"Interface")
	var effects := AudioServer.get_bus_index(&"Effects")
	var ambience := AudioServer.get_bus_index(&"Ambience")
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(interface), linear_to_db(0.15)), "Interface has its own gain")
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(effects), linear_to_db(0.35)), "Effects has its own gain")
	_expect(AudioServer.is_bus_mute(ambience), "Ambience mutes separately")
	DirAccess.remove_absolute("user://m3-audio-check.json")

	await process_frame
	await process_frame
	print("IRON_FRONT_TRAINING_CHECK=", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _advance(simulation, ticks: int) -> void:
	for tick in ticks:
		simulation.advance()


func _button(parent: Node, caption: String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text == caption:
			return child
		var found := _button(child, caption)
		if found != null:
			return found
	return null


func _expect(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
