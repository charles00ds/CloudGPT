extends SceneTree

const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Selection := preload("res://scripts/selection/match_selection.gd")

var failures: int = 0


func _initialize() -> void:
	_test_order_ownership_and_tick()
	_test_unreachable_destination()
	_test_group_converges_without_stacking()
	_test_occupied_path_detour()
	_test_repeat_formation_order_keeps_occupied_slots()
	_test_control_groups()
	if failures == 0:
		print("IRON_FRONT_SIMULATION_TESTS_PASSED")
	quit(1 if failures else 0)


func _check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		push_error(detail)


func _test_order_ownership_and_tick() -> void:
	var game := Simulation.new(Rect2i(0, 0, 10, 10), [], 24)
	var results: Array[bool] = []
	game.command_resolved.connect(func(_command: Command, accepted: bool, _reason: String) -> void:
		results.append(accepted)
	)
	game.add_unit(1, 1, Vector2i(1, 1))
	game.add_unit(2, 2, Vector2i(8, 8))
	game.enqueue(Command.new(1, [1, 2], Command.Kind.MOVE, Vector2i(3, 2), 1))
	game.advance()
	_check(results == [false], "Mixed ownership must reject the entire order")
	_check(game.units[1].cell == Vector2i(1, 1), "Rejected order must leave the friendly unit in place")
	game.enqueue(Command.new(1, [1], Command.Kind.ATTACK_MOVE, Vector2i(3, 2), 3))
	game.advance()
	_check(results.size() == 1, "Scheduled command must wait for its exact tick")
	game.advance()
	_check(results == [false, true], "Legal order must execute on its scheduled tick")
	_check(game.units[1].order == Command.Kind.ATTACK_MOVE, "Attack-move must persist as simulation intent")
	game.enqueue(Command.new(1, [1], Command.Kind.HOLD, Vector2i.ZERO, 4))
	game.advance()
	_check(game.units[1].path.is_empty() and game.units[1].order == Command.Kind.HOLD, "Hold must clear queued movement")
	game.enqueue(Command.new(1, [1], Command.Kind.STOP, Vector2i.ZERO, 5))
	game.advance()
	_check(game.units[1].path.is_empty() and game.units[1].order == Command.Kind.STOP, "Stop must clear queued movement")


func _test_unreachable_destination() -> void:
	var wall: Array[Vector2i] = []
	for y in 5:
		wall.append(Vector2i(3, y))
	var game := Simulation.new(Rect2i(0, 0, 7, 5), wall, 24)
	var results: Array[bool] = []
	game.command_resolved.connect(func(_command: Command, accepted: bool, _reason: String) -> void:
		results.append(accepted)
	)
	game.add_unit(1, 1, Vector2i(1, 1))
	game.enqueue(Command.new(1, [1], Command.Kind.MOVE, Vector2i(5, 1), 1))
	game.enqueue(Command.new(1, [1], Command.Kind.MOVE, Vector2i(3, 1), 1))
	game.enqueue(Command.new(1, [1], Command.Kind.MOVE, Vector2i(-1, 1), 1))
	game.advance()
	_check(results == [false, false, false], "Unreachable, blocked and off-grid targets must all be rejected")


func _formation_game() -> Simulation:
	var blocked: Array[Vector2i] = [Vector2i(4, 2), Vector2i(4, 3), Vector2i(4, 4), Vector2i(4, 5)]
	var game := Simulation.new(Rect2i(0, 0, 12, 10), blocked, 721)
	game.add_unit(2, 1, Vector2i(1, 3))
	game.add_unit(1, 1, Vector2i(1, 2))
	game.add_unit(3, 1, Vector2i(1, 4))
	game.add_unit(4, 2, Vector2i(7, 3))
	game.enqueue(Command.new(1, [3, 1, 2], Command.Kind.MOVE, Vector2i(8, 3), 1))
	return game


func _test_group_converges_without_stacking() -> void:
	var game := _formation_game()
	var replay := _formation_game()
	_check(game.rng.randi() == replay.rng.randi(), "Equal seeds must produce reproducible random values")
	for index in 160:
		game.advance()
		replay.advance()
		var cells: Dictionary[Vector2i, bool] = {}
		for unit in game.units.values():
			_check(not cells.has(unit.cell), "Units shared a cell on tick %d" % index)
			cells[unit.cell] = true
			_check(game.grid.is_walkable(unit.cell), "Unit entered blocked terrain")
			_check(unit.cell == replay.units[unit.id].cell, "Replay diverged at tick %d" % index)
	for id in [1, 2, 3]:
		_check(game.units[id].path.is_empty(), "Every selected unit must finish the formation order")
		_check(game.units[id].cell.distance_to(Vector2i(8, 3)) <= 2.0, "Group must converge on distinct nearby positions")


func _test_occupied_path_detour() -> void:
	var game := Simulation.new(Rect2i(0, 0, 6, 3), [], 24)
	game.add_unit(1, 1, Vector2i(0, 1))
	game.add_unit(2, 1, Vector2i(3, 0))
	game.enqueue(Command.new(1, [1], Command.Kind.MOVE, Vector2i(5, 1), 1))
	game.advance()
	game.enqueue(Command.new(1, [2], Command.Kind.MOVE, Vector2i(3, 1), 2))
	for index in 55:
		game.advance()
		_check(game.units[1].cell != game.units[2].cell, "Detour must never overlap the new occupant")
	_check(game.units[1].cell == Vector2i(5, 1), "Moving unit must detour around a newly occupied route")


func _test_repeat_formation_order_keeps_occupied_slots() -> void:
	var game := Simulation.new(Rect2i(0, 0, 8, 8), [], 24)
	var center := Vector2i(4, 4)
	var flank := Vector2i(4, 3)
	game.add_unit(1, 1, flank)
	game.add_unit(2, 1, center)
	game.enqueue(Command.new(1, [1, 2], Command.Kind.MOVE, center, 1))
	game.advance()
	_check(game.units[1].cell == flank and game.units[1].path.is_empty(), "An occupied flank is already in formation")
	_check(game.units[2].cell == center and game.units[2].path.is_empty(), "A formation order must not swap adjacent teammates")


func _test_control_groups() -> void:
	var selection := Selection.new()
	selection.set_units([1, 2], false)
	selection.assign_group(1)
	selection.set_units([2, 3], true)
	_check(selection.selected == [1, 3], "Shift selection must toggle each brought unit")
	selection.recall_group(1)
	_check(selection.selected == [1, 2], "Group recall must restore the saved selection")
