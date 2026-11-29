extends SceneTree

const Command := preload("res://scripts/commands/match_command.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_targets_and_damage()
	_test_repair_and_demolition()
	_test_hold_and_attack_move()
	_test_outcomes()
	_test_computer()
	if failures == 0:
		print("IRON_FRONT_SKIRMISH_TESTS_PASSED")
	quit(failures)


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error("Skirmish regression: " + description)


func _game(automated: bool = false, terrain: Array[Vector2i] = []) -> Simulation:
	var game := Simulation.new(Rect2i(0, 0, 32, 24), terrain, 915)
	_check(game.economy.start_player(1, Vector2i(1, 1)), "Player headquarters spawns")
	_check(game.economy.start_player(2, Vector2i(22, 1)), "Opponent headquarters spawns")
	game.enable_skirmish(1, 2, automated)
	return game


func _order(game: Simulation, owner: int, unit: int, kind: Command.Kind, entity: int = 0, goal: Vector2i = Vector2i.ZERO) -> void:
	game.enqueue(Command.new(owner, [unit], kind, goal, game.tick + 1, &"", entity))


func _test_targets_and_damage() -> void:
	var game := _game()
	game.add_unit(1, 1, Vector2i(6, 6), &"rocket")
	game.add_unit(2, 1, Vector2i(7, 6), &"engineer")
	game.add_unit(3, 2, Vector2i(11, 6), &"harvester")
	var decisions: Array[bool] = []
	var damage: Array[int] = []
	game.command_resolved.connect(func(_order_event, accepted, _reason): decisions.append(accepted))
	game.combat.damage_applied.connect(func(_from, _to, amount, _health, _destroyed): damage.append(amount))
	_order(game, 1, 1, Command.Kind.ATTACK_UNIT, 2)
	_order(game, 1, 1, Command.Kind.ATTACK_UNIT, 999)
	_order(game, 1, 2, Command.Kind.ATTACK_UNIT, 3)
	_order(game, 1, 3, Command.Kind.ATTACK_UNIT, 1)
	_order(game, 1, 1, Command.Kind.ATTACK_UNIT, 3)
	game.advance()
	_check(decisions == [false, false, false, false, true], "Reject friendly, stale, unarmed and unowned targets before accepting the attack")
	_check(game.units[3].hp == 655 and damage == [45], "A rocket deals 45 damage to light armor")
	for step in 39:
		game.advance()
	_check(game.units[3].hp == 655, "No additional hit before the cooldown")
	game.advance()
	_check(game.units[3].hp == 610 and damage == [45, 45], "The second hit resolves at the cooldown tick")


func _test_repair_and_demolition() -> void:
	var game := _game()
	game.add_unit(1, 1, Vector2i(3, 1), &"engineer")
	var home := game.economy.producer(1, &"command_center")
	game.economy.structures[home].hp = 2970
	game.economy.credits[1] = 6
	_order(game, 1, 1, Command.Kind.REPAIR, home)
	game.advance()
	_check(game.economy.structures[home].hp == 2982, "Repair restores only the health that credits can buy")
	_check(game.economy.balance(1) == 0, "Repair spends the remaining credits")
	for step in 20:
		game.advance()
	_check(game.economy.structures[home].hp == 2982, "Repair restores only the health that credits can buy")
	var barracks := Vector2i(20, 4)
	_check(game.economy.add_ready_structure(2, &"barracks", barracks), "Opponent barracks spawns")
	var enemy_site := game.economy.structure_at(barracks)
	game.enqueue(Command.new(2, [], Command.Kind.TRAIN, Vector2i.ZERO, game.tick + 1, &"rifle", enemy_site))
	game.advance()
	_check(not game.economy.jobs.is_empty(), "Training is queued before destruction")
	game.add_unit(2, 1, Vector2i(16, 5), &"rocket")
	game.economy.structures[enemy_site].hp = 36
	_order(game, 1, 2, Command.Kind.ATTACK_STRUCTURE, enemy_site)
	game.advance()
	_check(game.economy.jobs.is_empty(), "Destroying a site clears its pending training")
	_check(game.grid.is_walkable(barracks), "Destroying a site releases its footprint")
	_check(not game.economy.structures.has(enemy_site) and game.outcome == Outcome.State.ACTIVE, "Destroying only barracks does not finish the match")
	_check(game.economy.balance(2) == 4800, "Destroyed jobs do not refund credits")


func _test_hold_and_attack_move() -> void:
	var game := _game(false, [Vector2i(9, 10)])
	game.add_unit(1, 1, Vector2i(6, 10), &"rocket")
	game.add_unit(2, 2, Vector2i(11, 10), &"harvester")
	game.units[2].hp = 45
	_order(game, 1, 1, Command.Kind.HOLD)
	game.advance()
	_check(game.units[2].hp == 45 and game.units[1].cell == Vector2i(6, 10), "Terrain blocks fire and hold keeps the unit in place")
	var destination := Vector2i(17, 7)
	_order(game, 1, 1, Command.Kind.ATTACK_MOVE, 0, destination)
	for step in 160:
		game.advance()
	_check(not game.units.has(2) and not game.occupied.has(Vector2i(11, 10)), "A defeated unit releases occupancy")
	_check(game.units[1].cell == destination, "Attack-move resumes after clearing the target")


func _test_outcomes() -> void:
	for expected: Outcome.State in [Outcome.State.VICTORY, Outcome.State.DEFEAT, Outcome.State.DRAW]:
		var game := _game()
		var first := game.economy.producer(1, &"command_center")
		var second := game.economy.producer(2, &"command_center")
		if expected != Outcome.State.VICTORY:
			game.economy.structures[first].hp = 36
			game.add_unit(1, 2, Vector2i(7, 2), &"rocket")
			_order(game, 2, 1, Command.Kind.ATTACK_STRUCTURE, first)
		if expected != Outcome.State.DEFEAT:
			game.economy.structures[second].hp = 36
			game.add_unit(2, 1, Vector2i(16, 2), &"rocket")
			_order(game, 1, 2, Command.Kind.ATTACK_STRUCTURE, second)
		var outcomes: Array[Outcome.State] = []
		game.match_finished.connect(func(result): outcomes.append(result))
		game.advance()
		game.advance()
		_check(game.outcome == expected and outcomes == [expected] and game.tick == 1, "Resolve the correct terminal outcome once and stop ticking")
	var live := _game()
	live.economy.add_ready_structure(2, &"factory", Vector2i(23, 5))
	live.economy.destroy_structure(live.economy.producer(2, &"command_center"))
	live.advance()
	_check(live.outcome == Outcome.State.ACTIVE, "A remaining factory keeps the match active")


func _test_computer() -> void:
	var game := _game(true)
	game.add_unit(1, 2, Vector2i(24, 8), &"harvester")
	game.add_unit(2, 2, Vector2i(18, 4), &"rocket")
	game.add_unit(3, 1, Vector2i(18, 6), &"rifle")
	game.economy.add_deposit(Vector2i(29, 8), 4000)
	var earnings: Array[int] = []
	game.economy.cargo_delivered.connect(func(player, _miner, amount):
		if player == 2:
			earnings.append(amount))
	for step in 80:
		game.advance()
	_check(not game.units.has(3) or game.units[3].hp < 100, "The opponent defends against a nearby unit")
	for step in 2500:
		game.advance()
	_check(not earnings.is_empty() and game.economy.balance(2) < 5000, "The opponent earns and spends through the same economy")
	_check(game.economy.producer(2, &"barracks") > 0, "The opponent builds a barracks")
	_check(game.outcome == Outcome.State.DEFEAT or game.economy.structures[game.economy.producer(1, &"command_center")].hp < 3000, "The opponent attacks the player headquarters")
