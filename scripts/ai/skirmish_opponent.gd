extends RefCounted
## An arena opponent using the same queued actions, Flux and credits as the player.

const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")
const Fog := preload("res://scripts/fog/match_fog.gd")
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


func orders(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit], fog: Fog) -> Array[Command]:
	var result: Array[Command] = []
	if tick % _tick_rate != 0:
		return result
	_manage_economy(tick, economy, grid, units, fog.tracks(player_id), result)
	_command_army(tick, economy, grid, units, fog, result)
	return result


func _manage_economy(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit], advanced: bool, result: Array[Command]) -> void:
	var center := economy.producer(player_id, &"command_center")
	if center > 0 and economy.construction_queues.get(player_id, []).is_empty():
		var origin: Vector2i = economy.structures[center].footprint.position
		var plan: Array[StringName] = [&"generator", &"refinery", &"barracks", &"factory"]
		if advanced:
			plan.append_array([&"radar", &"tech_lab"])
		if advanced and not economy.has_power(player_id):
			plan.push_front(&"generator")
		for kind in plan:
			var additional_generator := advanced and kind == &"generator" and not economy.has_power(player_id)
			if (not additional_generator and economy.producer(player_id, kind) != 0) or not economy.building_requirement(player_id, kind).is_empty():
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
	if not advanced or miners == 0:
		return
	var preferred_vehicle: StringName
	for kind: StringName in Profile.UNITS:
		var data: Dictionary = Profile.UNITS[kind]
		if data.tier >= 2 and Profile.available_to(kind, economy.faction(player_id)):
			var site := economy.training_site(player_id, kind)
			if economy.training_error(player_id, site, kind).is_empty():
				preferred_vehicle = kind
	if not preferred_vehicle.is_empty():
		_train(tick, economy, preferred_vehicle, result)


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


func _command_army(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit], fog: Fog, result: Array[Command]) -> void:
	var friends: Array[int] = []
	var intruder: Unit
	var nearest := 145
	for unit: Unit in units.values():
		if unit.player_id == player_id and Profile.UNITS.get(unit.kind, {}).has("damage"):
			friends.append(unit.id)
		elif unit.player_id == enemy_id and fog.is_visible(player_id, unit.cell):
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
		if target.player_id != enemy_id or target.kind not in Outcome.OBJECTIVES or not fog.area_visible(player_id, target.footprint):
			continue
		for id in friends:
			if units[id].order != Command.Kind.ATTACK_STRUCTURE or units[id].target_id != target.id:
				result.append(Command.new(player_id, [id], Command.Kind.ATTACK_STRUCTURE, target.footprint.position, tick, &"", target.id))
		return

	# Send a patrol toward the far side of the map when tracks are cold.
	var headquarters := economy.producer(player_id, &"command_center")
	var origin: Vector2i = economy.structures[headquarters].footprint.position if headquarters > 0 else units[friends[0]].cell
	var opposite := grid.bounds.position + grid.bounds.end - Vector2i.ONE - origin
	var patrols := grid.formation_cells(opposite, 7)
	if patrols.is_empty():
		return
	for id in friends:
		if units[id].order != Command.Kind.ATTACK_MOVE or units[id].path.is_empty():
			@warning_ignore("integer_division")
			var sector := (id + tick / (14 * _tick_rate)) % patrols.size()
			result.append(Command.new(player_id, [id], Command.Kind.ATTACK_MOVE, patrols[sector], tick))
