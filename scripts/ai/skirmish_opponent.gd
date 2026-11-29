extends RefCounted
## An arena opponent using the same queued actions, Flux and credits as the player.

const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")

var player_id: int
var enemy_id: int
var _tick_rate: int


func _init(own: int, enemy: int, tick_rate: int) -> void:
	player_id = own
	enemy_id = enemy
	_tick_rate = tick_rate


func orders(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit]) -> Array[Command]:
	var result: Array[Command] = []
	if tick % _tick_rate != 0:
		return result
	_manage_economy(tick, economy, grid, units, result)
	_command_army(tick, economy, units, result)
	return result


func _manage_economy(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit], result: Array[Command]) -> void:
	var center := economy.producer(player_id, &"command_center")
	if center > 0 and economy.construction_queues.get(player_id, []).is_empty():
		var origin: Vector2i = economy.structures[center].footprint.position
		for kind: StringName in [&"generator", &"refinery", &"barracks", &"factory"]:
			if economy.producer(player_id, kind) != 0 or not economy.building_requirement(player_id, kind).is_empty():
				continue
			for cell in grid.formation_cells(origin, 8):
				if economy.placement_error(player_id, kind, cell).is_empty():
					result.append(Command.new(player_id, [], Command.Kind.CONSTRUCT, cell, tick, kind))
					break
			break
	var miners := 0
	for unit: Unit in units.values():
		if unit.player_id != player_id or unit.kind != &"harvester":
			continue
		miners += 1
		if not economy.harvest_orders.has(unit.id):
			var deposit := _nearest_deposit(unit.cell, economy, grid)
			if grid.bounds.has_point(deposit):
				result.append(Command.new(player_id, [unit.id], Command.Kind.HARVEST, deposit, tick))
	if miners == 0 and economy.producer(player_id, &"refinery") > 0:
		_train(tick, economy, &"harvester", result)
	_train(tick, economy, &"rocket" if tick % (3 * _tick_rate) == 0 else &"rifle", result)


func _train(tick: int, economy: Economy, kind: StringName, result: Array[Command]) -> void:
	var producer := economy.training_site(player_id, kind)
	if producer == 0 or not economy.structures[producer].queue.is_empty():
		return
	if economy.training_error(player_id, producer, kind).is_empty():
		result.append(Command.new(player_id, [], Command.Kind.TRAIN, Vector2i.ZERO, tick, kind, producer))


func _nearest_deposit(from: Vector2i, economy: Economy, grid: Grid) -> Vector2i:
	var best := grid.bounds.end
	var distance := 2147483647
	for cell: Vector2i in economy.deposits:
		if economy.deposits[cell] <= 0:
			continue
		var candidate := cell.distance_squared_to(from)
		if candidate >= distance:
			continue
		for adjacent in grid.perimeter(Rect2i(cell, Vector2i.ONE)):
			if not grid.route(from, adjacent).is_empty():
				best = cell
				distance = candidate
				break
	return best


func _command_army(tick: int, economy: Economy, units: Dictionary[int, Unit], result: Array[Command]) -> void:
	var friends: Array[int] = []
	var intruder: Unit
	var nearest := 145
	for unit: Unit in units.values():
		if unit.player_id == player_id and Profile.UNITS.get(unit.kind, {}).has("damage"):
			friends.append(unit.id)
		elif unit.player_id == enemy_id:
			for structure in economy.structures.values():
				if structure.player_id == player_id:
					var distance: int = structure.footprint.position.distance_squared_to(unit.cell)
					if distance < nearest:
						nearest = distance
						intruder = unit
	if friends.is_empty():
		return
	if intruder != null:
		for id in friends:
			if units[id].order != Command.Kind.ATTACK_UNIT or units[id].target_id != intruder.id:
				result.append(Command.new(player_id, [id], Command.Kind.ATTACK_UNIT, intruder.cell, tick, &"", intruder.id))
		return
	if tick < 22 * _tick_rate:
		return
	for target in economy.structures.values():
		if target.player_id != enemy_id or target.kind not in Outcome.OBJECTIVES:
			continue
		for id in friends:
			if units[id].order != Command.Kind.ATTACK_STRUCTURE or units[id].target_id != target.id:
				result.append(Command.new(player_id, [id], Command.Kind.ATTACK_STRUCTURE, target.footprint.position, tick, &"", target.id))
		return
