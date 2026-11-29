extends SceneTree

const Arena := preload("res://scenes/maps/dustline_basin/dustline_basin.tscn")
const Command := preload("res://scripts/commands/match_command.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const Storage := preload("res://scripts/save/settings/settings_storage.gd")
const Shortcuts := preload("res://scripts/save/settings/shortcut_catalog.gd")
const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Force session-only settings so this exercise does not modify a player's settings.
	var settings := Settings.new(Storage.new("user://missing-match-hud-test-directory/settings.json"))
	set_meta(Preferences.SESSION, settings)
	var arena := Arena.instantiate()
	root.add_child(arena)
	await process_frame
	await process_frame
	var hud: Control = arena.match_hud
	var simulation: Variant = arena.simulation
	_expect(hud._credits.text == "Credits 5000" and hud._population.text.contains("5/"), "Live economy header")
	_expect(hud._orders[Command.Kind.MOVE].disabled, "No orders available without a selection")
	_expect(hud._construction[&"refinery"].disabled and hud._construction[&"refinery"].tooltip_text.contains("Generator"), "Locked construction explains prerequisite")
	var picked: Array[int] = [1]
	arena.selection.set_units(picked, false)
	arena._show_selection()
	_expect(not hud._orders[Command.Kind.MOVE].disabled and hud._health.visible and hud._health.value == 700, "Selected unit enables orders and displays health")

	hud._construction[&"generator"].pressed.emit()
	_expect(arena.economy_view.is_placing() and hud._feedback.text.contains("Esc cancels"), "Construction enters placement mode")
	arena.economy_view.submit_placement(Vector2i(-35, -2))
	simulation.advance()
	hud._refresh()
	_expect(hud._queue_rows.size() == 1 and hud._credits.text == "Credits 4500", "Build queue and cost are reflected")
	var job: HBoxContainer = hud._queue_rows.values()[0]
	(job.get_child(1) as Button).pressed.emit()
	simulation.advance()
	hud._refresh()
	_expect(hud._queue_rows.is_empty() and hud._credits.text == "Credits 4900", "Cancel order clears queue and credits refund")

	simulation.economy.add_ready_structure(1, &"barracks", Vector2i(-34, -4))
	var producer: int = simulation.economy.training_site(1, &"rifle")
	var waypoint := Vector2i(-35, 0)
	hud._refresh()
	_expect(not hud._rally.disabled, "Owned producer enables a rally point")
	hud._rally.pressed.emit()
	_expect(arena.target_kind == Command.Kind.RALLY, "Rally button arms a target")
	arena._issue_economy(Command.Kind.RALLY, &"", producer, waypoint)
	arena._issue_economy(Command.Kind.TRAIN, &"rifle", 0, Vector2i.ZERO)
	for i in range(145):
		simulation.advance()
	var rallied := false
	for unit in simulation.units.values():
		if unit.id > 10 and unit.kind == &"rifle" and unit.player_id == 1:
			rallied = unit.goal == waypoint
	_expect(rallied, "Newly trained unit receives the producer's movement order")

	hud.alert("Construction", Vector2i(-29, -5), 1)
	hud.alert("Unit lost", Vector2i(-30, -5), 2)
	hud.alert("Flux delivered", Vector2i(-28, -5), 0)
	_expect(hud._alert_button.text == "Unit lost" and hud.jump_to_alert(), "Priority alert wins and can move the camera")
	_expect(arena.camera_target == Vector3(-30, 0, -5), "Alert pans to the actual event")
	hud._minimap.sector_selected.emit(Vector2i(-32, 3))
	_expect(arena.camera_target == Vector3(-32, 0, 3), "Minimap pans to the chosen cell")

	hud._settings_button.pressed.emit()
	await process_frame
	var previous_tick: int = simulation.tick
	await create_timer(0.12).timeout
	_expect(simulation.tick == previous_tick, "Controls modal pauses simulation")
	var panel: VBoxContainer = hud._modal.get_child(0).get_child(1).get_child(0)
	panel._buttons[Shortcuts.ATTACK_MOVE].pressed.emit()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.pressed = true
	panel._input(key)
	_expect(panel._status.text.contains("session"), "Unavailable storage leaves preferences active for the session")
	hud.dismiss_settings()
	arena._key(key)
	_expect(arena.attack_target_pending, "Stored replacement shortcut reaches match input")
	arena.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not arena.attack_target_pending and arena.pressed_keys.is_empty(), "Focus loss clears transient input")

	root.size = Vector2i(1536, 864)
	await process_frame
	await process_frame
	for child in hud.get_children():
		if child is PanelContainer:
			_expect(root.get_visible_rect().encloses(child.get_global_rect()), "Panel stays within viewport after resize")

	arena.queue_free()
	await process_frame
	print("IRON_FRONT_HUD_CHECKS=", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _expect(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error(message)
