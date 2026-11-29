extends SceneTree

const Command := preload("res://scripts/commands/match_command.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")

var failures := 0


func _initialize() -> void:
	_test_difficulty_and_visibility()
	_test_expansion_defense()
	_test_harvesting_recovery()
	_test_rebuild_and_replace()
	if failures == 0:
		print("IRON_FRONT_UTILITY_AI_TESTS_PASSED")
	quit(failures)


func _game(difficulty: Opponent.Difficulty, opponents: bool = true) -> Simulation:
	var game := Simulation.new(Rect2i(-24, -20, 48, 40), [], 8672)
	game.economy.start_player(2, Vector2i(-13, 0), Factions.FORGE)
	game.economy.start_player(1, Vector2i(14, 1), Factions.MERIDIAN)
	game.enable_skirmish(1, 2, opponents, true, difficulty)
	return game


func _test_difficulty_and_visibility() -> void:
	var game := _game(Opponent.Difficulty.NORMAL, false)
	game.add_unit(1, 2, Vector2i(-10, 3), &"harvester")
	game.economy.add_deposit(Vector2i(8, 7), 3000)
	game.fog.refresh(game.units, game.economy)
	var easy := Opponent.new(2, 1, Simulation.TICKS_PER_SECOND, Opponent.Difficulty.EASY)
	var normal := Opponent.new(2, 1, Simulation.TICKS_PER_SECOND, Opponent.Difficulty.NORMAL)
	var hard := Opponent.new(2, 1, Simulation.TICKS_PER_SECOND, Opponent.Difficulty.HARD)
	_check(easy.orders(10, game.economy, game.grid, game.units, game.fog).is_empty(), "Easy waits two seconds per decision.")
	_check(normal.orders(10, game.economy, game.grid, game.units, game.fog).is_empty(), "Normal waits one second per decision.")
	var hard_orders := hard.orders(10, game.economy, game.grid, game.units, game.fog)
	_check(not hard_orders.is_empty(), "Hard makes its first decision in half a second.")
	_check(not hard_orders.any(func(order: Command) -> bool: return order.kind == Command.Kind.HARVEST),
		"AI cannot see an unscouted Flux field.")
	var formations: Array[int] = []
	for level in [Opponent.Difficulty.EASY, Opponent.Difficulty.NORMAL, Opponent.Difficulty.HARD]:
		var fresh := _game(level, false)
		for i in range(11):
			fresh.add_unit(i + 1, 2, Vector2i(-10, i - 7), &"rifle")
		fresh.fog.refresh(fresh.units, fresh.economy)
		var opponent := Opponent.new(2, 1, Simulation.TICKS_PER_SECOND, level, 8191)
		for order in opponent.orders(720, fresh.economy, fresh.grid, fresh.units, fresh.fog):
			if order.kind == Command.Kind.ATTACK_MOVE:
				formations.append(order.units.size())
				_check(order.target.distance_squared_to(Vector2i(11, -2)) <= 16,
					"The first scout wave searches the opposing start, independent of the seed.")
	_check(formations == [3, 6, 10], "Each difficulty forms a distinct coordinated scouting or assault wave.")


func _test_expansion_defense() -> void:
	var game := _game(Opponent.Difficulty.HARD, false)
	game.economy.add_ready_structure(2, &"refinery", Vector2i(6, -10))
	game.add_unit(1, 2, Vector2i(-10, 4), &"rocket")
	game.add_unit(2, 1, Vector2i(9, -10), &"rifle")
	game.fog.refresh(game.units, game.economy)
	var opponent := Opponent.new(2, 1, Simulation.TICKS_PER_SECOND, Opponent.Difficulty.HARD)
	var decisions := opponent.orders(10, game.economy, game.grid, game.units, game.fog)
	_check(decisions.any(func(order: Command) -> bool:
		return order.kind == Command.Kind.ATTACK_UNIT and order.entity_id == 2),
		"AI defends a visible attack against its remote refinery.")


func _test_harvesting_recovery() -> void:
	var game := _game(Opponent.Difficulty.NORMAL)
	var preferred := Vector2i(-6, 3)
	var alternate := Vector2i(-12, 9)
	game.economy.add_deposit(preferred, 3000)
	game.economy.add_deposit(alternate, 3000)
	game.add_unit(1, 2, Vector2i(-10, 3), &"harvester")
	var fields: Array[Vector2i] = []
	game.command_resolved.connect(func(order: Command, accepted: bool, _reason: String) -> void:
		if accepted and order.kind == Command.Kind.HARVEST:
			fields.append(order.target)
	)
	for i in 20:
		game.advance()
	_check(not fields.is_empty() and fields[0] == preferred, "AI starts with the nearer visible field.")
	game.grid.occupy_footprint(Rect2i(-8, -20, 1, 40), true)
	for i in 220:
		game.advance()
	_check(fields.has(alternate), "A harvester stalled by a new obstacle reassigns to reachable Flux.")


func _test_rebuild_and_replace() -> void:
	var game := _game(Opponent.Difficulty.HARD)
	game.economy.add_ready_structure(2, &"generator", Vector2i(-16, 2))
	game.economy.add_ready_structure(2, &"refinery", Vector2i(-13, 5))
	game.economy.add_ready_structure(2, &"barracks", Vector2i(-17, -2))
	game.economy.add_ready_structure(2, &"factory", Vector2i(-13, -3))
	game.economy.add_deposit(Vector2i(-8, 5), 3500)
	game.add_unit(1, 2, Vector2i(-9, 3), &"harvester")

	var lost := game.units[1].cell
	game.units.erase(1)
	game.occupied.erase(lost)
	var factory := game.economy.producer(2, &"factory")
	game.economy.destroy_structure(factory)
	var refinery := game.economy.producer(2, &"refinery")
	game.economy.destroy_structure(refinery)
	for i in 2500:
		game.advance()
	_check(game.economy.producer(2, &"factory") > factory, "AI rebuilds lost vehicle production.")
	_check(game.economy.producer(2, &"refinery") > refinery, "AI rebuilds its lost refinery.")
	_check(game.units.values().any(func(unit: RefCounted) -> bool: return unit.player_id == 2 and unit.kind == &"harvester"),
		"AI replaces its lost harvester with normal production.")


func _check(condition: bool, failure: String) -> void:
	if not condition:
		failures += 1
		push_error(failure)
