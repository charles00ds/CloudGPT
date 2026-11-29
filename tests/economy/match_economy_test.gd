extends SceneTree

const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_construction_and_atomic_refund()
	_test_blocked_exit_and_fifo_training()
	_test_training_uses_available_buildings()
	_test_power_shortage_changes_rate()
	_test_finite_flux_and_multiple_harvesters()
	_test_interruption_preserves_cargo()
	_test_population_reservation()
	if _failures == 0:
		print("IRON_FRONT_ECONOMY_TESTS_PASSED")
	quit(1 if _failures else 0)


func _check(condition: bool, detail: String) -> void:
	if not condition:
		_failures += 1
		push_error(detail)


func _match() -> Simulation:
	var game := Simulation.new(Rect2i(0, 0, 30, 20), [Vector2i(3, 3)], 24)
	game.economy.start_player(1, Vector2i(0, 0))
	game.economy.start_player(2, Vector2i(27, 17))
	return game


func _advance(game: Simulation, ticks: int) -> void:
	for index in ticks:
		game.advance()


func _order(game: Simulation, player: int, kind: Command.Kind, item: StringName = &"", cell: Vector2i = Vector2i.ZERO, entity: int = 0, units: Array[int] = []) -> void:
	game.enqueue(Command.new(player, units, kind, cell, game.tick + 1, item, entity))


func _test_construction_and_atomic_refund() -> void:
	var game := _match()
	var economy := game.economy
	_check(economy.balance(1) == 5000, "A side starts with 5,000 credits")
	game.add_unit(1, 1, Vector2i(5, 5))
	economy.add_deposit(Vector2i(8, 8), 500)
	_order(game, 1, Command.Kind.CONSTRUCT, &"refinery", Vector2i(4, 1))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(3, 3))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(5, 4))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(7, 7))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(18, 18))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(-1, 2))
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(0, 1))
	game.advance()
	_check(economy.jobs.is_empty() and economy.balance(1) == 5000, "Invalid placements and prerequisites must debit nothing")

	var start := Vector2i(4, 1)
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", start)
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", start)
	game.advance()
	_check(economy.jobs.size() == 1 and economy.balance(1) == 4500, "First same-tick placement alone reserves and debits")
	_check(not game.grid.is_walkable(start), "Construction reservation blocks navigation immediately")
	_order(game, 2, Command.Kind.CANCEL, &"", Vector2i.ZERO, 1)
	_order(game, 1, Command.Kind.CANCEL, &"", Vector2i.ZERO, 1)
	_order(game, 1, Command.Kind.CANCEL, &"", Vector2i.ZERO, 1)
	game.advance()
	_check(economy.balance(1) == 4900 and economy.balance(2) == 5000, "Only the owner gets one 80% refund")
	_check(economy.jobs.is_empty() and game.grid.is_walkable(start), "Cancelled construction releases every reserved cell")

	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", start)
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(7, 1))
	_advance(game, 299)
	_check(economy.producer(1, &"generator") == 0 and economy.power(1) == Vector2i(20, 0), "Unfinished generators are not prerequisites or power sources")
	game.advance()
	_check(economy.power(1) == Vector2i(120, 0), "Generator completes after exactly 15 seconds")
	_check(economy.jobs.size() == 1 and economy.jobs[3].work_done == 0, "Second construction waits for its turn")
	_advance(game, 300)
	_check(economy.power(1) == Vector2i(220, 0), "Second generator becomes an independent power source")
	economy.credits[1] = 499
	_order(game, 1, Command.Kind.CONSTRUCT, &"generator", Vector2i(10, 1))
	game.advance()
	_check(economy.balance(1) == 499 and economy.jobs.is_empty(), "Insufficient funds cannot make balance negative")


func _test_blocked_exit_and_fifo_training() -> void:
	var game := _match()
	var economy := game.economy
	economy.add_ready_structure(1, &"barracks", Vector2i(10, 7))
	var producer := economy.producer(1, &"barracks")
	var blockers := game.grid.perimeter(economy.structures[producer].footprint)
	for index in blockers.size():
		_check(game.add_unit(index + 1, 2, blockers[index]), "Blocker fixture has a free starting cell")
	_order(game, 2, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, producer)
	_order(game, 1, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, producer)
	_order(game, 1, Command.Kind.TRAIN, &"rocket", Vector2i.ZERO, producer)
	_advance(game, 120)
	_check(economy.balance(1) == 4450 and economy.balance(2) == 5000, "Only friendly completed producers can take paid orders")
	_check(economy.jobs[1].blocked and economy.jobs[2].work_done == 0, "A blocked exit keeps the first job and preserves queue order")
	_check(economy.population(1) == 0, "Blocked spawn must not overlap another unit")
	_order(game, 1, Command.Kind.CANCEL, &"", Vector2i.ZERO, 2)
	_order(game, 1, Command.Kind.CANCEL, &"", Vector2i.ZERO, 2)
	game.advance()
	_check(economy.balance(1) == 4730, "A queued training cancellation refunds 80% only once")
	_order(game, 2, Command.Kind.MOVE, &"", blockers[0] + Vector2i.UP, 0, [1])
	game.advance()
	_check(economy.population(1) == 1 and economy.jobs.is_empty(), "Clearing an exit resumes spawning without a second charge")
	_check(game.units[blockers.size() + 1].kind == &"rifle", "Production emits the requested unit kind")


func _test_training_uses_available_buildings() -> void:
	var game := _match()
	var economy := game.economy
	economy.add_ready_structure(1, &"barracks", Vector2i(8, 7))
	economy.add_ready_structure(1, &"barracks", Vector2i(14, 7))
	var first := economy.structure_at(Vector2i(8, 7))
	var second := economy.structure_at(Vector2i(14, 7))
	_check(economy.training_site(1, &"rifle") == first, "Identical idle producers use creation order")
	_order(game, 1, Command.Kind.TRAIN, &"rocket")
	_order(game, 1, Command.Kind.TRAIN, &"rifle")
	game.advance()
	_check(economy.jobs[1].structure_id == first and economy.jobs[2].structure_id == second, "Same-tick training orders can use different producers")
	_check(economy.training_site(1, &"rifle") == second, "Producer selection compares remaining work")
	economy.jobs[2].blocked = true
	_check(economy.training_site(1, &"rifle") == first, "An unblocked producer takes priority over a blocked exit")


func _test_power_shortage_changes_rate() -> void:
	var game := _match()
	var economy := game.economy
	economy.add_ready_structure(1, &"barracks", Vector2i(8, 5))
	economy.add_ready_structure(1, &"refinery", Vector2i(13, 5))
	_check(economy.power(1) == Vector2i(20, 40), "Power tracks separate available supply and demand")
	var barracks := economy.producer(1, &"barracks")
	_order(game, 1, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, barracks)
	_advance(game, 239)
	_check(economy.population(1) == 0 and economy.jobs[1].work_done == 239, "Low power halves training throughput")
	game.advance()
	_check(economy.population(1) == 1, "Low-power training completes at double its normal duration")
	economy.add_ready_structure(1, &"generator", Vector2i(3, 8))
	_order(game, 1, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, barracks)
	_advance(game, 120)
	_check(economy.population(1) == 2, "Restored power restores normal training throughput")


func _test_finite_flux_and_multiple_harvesters() -> void:
	var game := _match()
	var economy := game.economy
	var deposit := Vector2i(10, 5)
	economy.add_deposit(deposit, 750)
	economy.add_ready_structure(1, &"refinery", Vector2i(4, 4))
	game.add_unit(1, 1, Vector2i(9, 5), &"harvester")
	game.add_unit(2, 1, Vector2i(10, 6), &"harvester")
	game.add_unit(3, 2, Vector2i(9, 6), &"harvester")
	var deliveries: Array[int] = []
	economy.cargo_delivered.connect(func(_player: int, _unit: int, amount: int) -> void: deliveries.append(amount))
	_order(game, 2, Command.Kind.HARVEST, &"", deposit, 0, [1, 3])
	_order(game, 1, Command.Kind.HARVEST, &"", deposit, 0, [1, 2])
	_advance(game, 239)
	_check(economy.deposits[deposit] == 750, "A deposit is debited after a full 12-second load")
	game.advance()
	_check(game.units[1].flux_cargo == 500 and game.units[2].flux_cargo == 250, "Same-tick harvest preserves finite Flux and permits a partial final load")
	_check(game.units[3].flux_cargo == 0 and not economy.harvest_orders.has(3), "Mixed-ownership harvest must be rejected atomically")
	_advance(game, 180)
	deliveries.sort()
	_check(economy.deposits[deposit] == 0 and economy.balance(1) == 5750 and deliveries == [250, 500], "Refinery delivery conserves Flux and emits separate unload events")
	_check(economy.harvest_orders.is_empty(), "Harvesters stop when the finite deposit is exhausted")


func _test_interruption_preserves_cargo() -> void:
	var game := _match()
	var economy := game.economy
	var deposit := Vector2i(10, 5)
	economy.add_deposit(deposit, 600)
	game.add_unit(1, 1, Vector2i(9, 5), &"harvester")
	_order(game, 1, Command.Kind.HARVEST, &"", deposit, 0, [1])
	_advance(game, 250)
	_check(game.units[1].flux_cargo == 500 and economy.balance(1) == 5000, "Without a refinery cargo is held, not credited")
	_order(game, 1, Command.Kind.STOP, &"", Vector2i.ZERO, 0, [1])
	game.advance()
	_check(not economy.harvest_orders.has(1) and game.units[1].flux_cargo == 500, "Stop interrupts harvesting without destroying the cargo")
	economy.add_ready_structure(1, &"refinery", Vector2i(8, 2))
	var refinery := economy.producer(1, &"refinery")
	_order(game, 1, Command.Kind.UNLOAD, &"", Vector2i.ZERO, refinery, [1])
	_advance(game, 80)
	_check(economy.balance(1) == 5500 and economy.deposits[deposit] == 100, "A manually unloaded harvester preserves and delivers its prior cargo once")
	_order(game, 1, Command.Kind.HARVEST, &"", deposit, 0, [1])
	_advance(game, 500)
	_check(economy.balance(1) == 5600, "A resumed harvester delivers the remaining cargo exactly once")


func _test_population_reservation() -> void:
	var game := _match()
	var economy := game.economy
	economy.add_ready_structure(1, &"barracks", Vector2i(10, 7))
	var id := 1
	for y in range(10, 16):
		for x in range(1, 18):
			if id == Economy.UNIT_CAP:
				break
			game.add_unit(id, 1, Vector2i(x, y))
			id += 1
	var barracks := economy.producer(1, &"barracks")
	_order(game, 1, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, barracks)
	_order(game, 1, Command.Kind.TRAIN, &"rifle", Vector2i.ZERO, barracks)
	game.advance()
	_check(economy.jobs.size() == 1 and economy.balance(1) == 4800, "Queued units reserve population before a second charge")
