extends RefCounted
## Plans actions from one tick snapshot so equally timed lethal shots both resolve.

const Profile := preload("res://data/units/slice/combat_profile.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")
const Fog := preload("res://scripts/fog/match_fog.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")
const Buildings := preload("res://data/buildings/match_catalog.gd")

signal damage_applied(from: Vector2i, to: Vector2i, amount: int, health: int, destroyed: bool)
signal repaired(at: Vector2i, amount: int, cost: int)
signal unit_destroyed(unit: Unit)

const PURSUIT_INTERVAL := 10

class Action:
	var source: Vector2i
	var target: RefCounted
	var amount: int

	func _init(from: Vector2i, entity: RefCounted, magnitude: int) -> void:
		source = from
		target = entity
		amount = magnitude


var _grid: Grid
var _units: Dictionary[int, Unit]
var _occupied: Dictionary[Vector2i, int]
var _economy: Economy
var _fog: Fog
var _tick_rate: int


func _init(grid: Grid, units: Dictionary[int, Unit], occupied: Dictionary[Vector2i, int], economy: Economy, fog: Fog, tick_rate: int) -> void:
	_grid = grid
	_units = units
	_occupied = occupied
	_economy = economy
	_fog = fog
	_tick_rate = tick_rate


func issue(command: Command) -> String:
	var structure_target := command.kind != Command.Kind.ATTACK_UNIT
	var entity: RefCounted = _economy.structures.get(command.entity_id) if structure_target else _units.get(command.entity_id)
	if entity == null:
		return "Target is no longer available"
	var repair_order := command.kind == Command.Kind.REPAIR
	if repair_order:
		if entity.player_id != command.player_id or not entity.ready:
			return "Select a completed friendly structure to repair"
		if entity.hp >= int(Buildings.BUILDINGS[entity.kind].hp):
			return "Structure is already at full health"
	elif entity.player_id == command.player_id:
		return "Select an enemy target"
	elif not _visible(command.player_id, entity):
		return "Target is outside friendly sight"
	for id in command.units:
		var unit := _units[id]
		if repair_order and unit.kind != &"engineer":
			return "Only engineers can repair structures"
		if not repair_order and not Profile.UNITS.get(unit.kind, {}).has("damage"):
			return "Selection contains a unit that cannot attack"
	for id in command.units:
		var unit := _units[id]
		unit.order = command.kind
		unit.target_id = command.entity_id
		unit.path.clear()
		unit.goal = unit.cell
		unit.blocked_ticks = 0
		unit.pursuit_tick = 0
	return ""


func is_engaged(unit: Unit) -> bool:
	if unit.order != Command.Kind.ATTACK_MOVE:
		return false
	var profile: Dictionary = Profile.UNITS.get(unit.kind, {})
	return profile.has("damage") and _acquire(unit.player_id, unit.cell, int(profile.range), int(profile.get("minimum_range", 0))) != null


func advance(tick: int) -> void:
	var shots: Array[Action] = []
	var repairs: Array[Action] = []
	for id in _units:
		_plan(_units[id], tick, shots, repairs)
	var powered: Dictionary[int, bool] = {}
	for structure in _economy.structures.values():
		if structure.kind != &"guard_turret" or not structure.ready or tick < structure.action_tick:
			continue
		if not powered.has(structure.player_id):
			powered[structure.player_id] = _economy.has_power(structure.player_id)
		if not powered[structure.player_id]:
			continue
		var origin: Vector2i = structure.footprint.position
		var profile := Profile.GUARD_TURRET
		var target := _acquire(structure.player_id, origin, profile.range, 0)
		if target != null:
			_queue_shot(origin, target, profile, shots)
			structure.action_tick = tick + roundi(profile.seconds * _tick_rate)
	for action in repairs:
		_repair(action)
	for action in shots:
		_apply_damage(action)


func _plan(unit: Unit, tick: int, shots: Array[Action], repairs: Array[Action]) -> void:
	if unit.order in [Command.Kind.MOVE, Command.Kind.HARVEST, Command.Kind.UNLOAD]:
		return
	if unit.order == Command.Kind.REPAIR:
		_plan_repair(unit, tick, repairs)
		return
	var profile: Dictionary = Profile.UNITS.get(unit.kind, {})
	if not profile.has("damage"):
		return
	var attack_range: int = profile.range
	var minimum: int = profile.get("minimum_range", 0)
	var target: RefCounted
	if unit.order in [Command.Kind.ATTACK_UNIT, Command.Kind.ATTACK_STRUCTURE]:
		target = _units.get(unit.target_id) if unit.order == Command.Kind.ATTACK_UNIT else _economy.structures.get(unit.target_id)
		if target == null or not _visible(unit.player_id, target):
			_stop(unit)
			return
		if not _can_reach(unit.cell, target, attack_range, minimum):
			_pursue(unit, target, attack_range, tick, minimum)
			return
		unit.path.clear()
		unit.goal = unit.cell
	else:
		target = _acquire(unit.player_id, unit.cell, attack_range, minimum)
	if target == null or tick < unit.action_tick:
		return
	_queue_shot(unit.cell, target, profile, shots)
	unit.action_tick = tick + roundi(float(profile.seconds) * _tick_rate)


func _queue_shot(origin: Vector2i, target: RefCounted, profile: Dictionary, shots: Array[Action]) -> void:
	var armor: Profile.Armor = Profile.Armor.STRUCTURE if target is Structure else Profile.UNITS.get(target.kind, {}).get("armor", Profile.Armor.INFANTRY)
	var magnitude := Profile.damage(int(profile.damage), profile.weapon, armor)
	shots.append(Action.new(origin, target, magnitude))


func _plan_repair(unit: Unit, tick: int, repairs: Array[Action]) -> void:
	var target: Structure = _economy.structures.get(unit.target_id)
	if target == null or target.hp >= int(Buildings.BUILDINGS[target.kind].hp):
		_stop(unit)
		return
	if not _can_reach(unit.cell, target, Profile.REPAIR_RANGE):
		_pursue(unit, target, Profile.REPAIR_RANGE, tick)
		return
	unit.path.clear()
	unit.goal = unit.cell
	if tick >= unit.action_tick:
		repairs.append(Action.new(unit.cell, target, Profile.REPAIR_HEALTH))
		unit.action_tick = tick + roundi(Profile.REPAIR_INTERVAL * _tick_rate)


func _visible(player: int, target: RefCounted) -> bool:
	if target is Unit:
		return _fog.is_visible(player, target.cell)
	return _fog.area_visible(player, target.footprint)


func _acquire(player: int, origin: Vector2i, attack_range: int, minimum: int) -> RefCounted:
	var closest: RefCounted
	var distance := attack_range * attack_range + 1
	for other in _units.values():
		if other.player_id != player and Profile.UNITS.has(other.kind):
			var candidate := origin.distance_squared_to(other.cell)
			if candidate < distance and _can_reach(origin, other, attack_range, minimum) and _visible(player, other):
				closest = other
				distance = candidate
	for structure in _economy.structures.values():
		if structure.player_id != player:
			var candidate := origin.distance_squared_to(_target_cell(origin, structure))
			if candidate < distance and _can_reach(origin, structure, attack_range, minimum) and _visible(player, structure):
				closest = structure
				distance = candidate
	return closest


func _pursue(unit: Unit, target: RefCounted, attack_range: int, tick: int, minimum: int = 0) -> void:
	if tick < unit.pursuit_tick:
		return
	unit.pursuit_tick = tick + PURSUIT_INTERVAL
	var center := _target_cell(unit.cell, target)
	var best: Array[Vector2i] = []
	for candidate in _grid.formation_cells(center, attack_range + 1):
		if _occupied.has(candidate) and candidate != unit.cell:
			continue
		if not _can_reach(candidate, target, attack_range, minimum):
			continue
		# Cardinal distance is the lower bound of an A* route.
		var delta := (candidate - unit.cell).abs()
		if not best.is_empty() and delta.x + delta.y >= best.size() - 1:
			continue
		var route := _grid.route(unit.cell, candidate, _occupied)
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			best = route
	unit.path.clear()
	unit.goal = unit.cell
	unit.blocked_ticks = 0
	if not best.is_empty():
		unit.goal = best.back()
		best.pop_front()
		unit.path.assign(best)


func _can_reach(from: Vector2i, target: RefCounted, attack_range: int, minimum: int = 0) -> bool:
	var to := _target_cell(from, target)
	var distance := from.distance_squared_to(to)
	return distance <= attack_range * attack_range and distance >= minimum * minimum and _grid.has_line_of_sight(from, to)


func _target_cell(from: Vector2i, target: RefCounted) -> Vector2i:
	if target is Unit:
		return target.cell
	return from.clamp(target.footprint.position, target.footprint.end - Vector2i.ONE)


func _stop(unit: Unit) -> void:
	unit.order = Command.Kind.STOP
	unit.target_id = 0
	unit.path.clear()
	unit.goal = unit.cell


func _apply_damage(action: Action) -> void:
	var target := action.target
	if target.hp <= 0:
		return
	var amount := mini(target.hp, action.amount)
	target.hp -= amount
	var cell := _target_cell(action.source, target)
	damage_applied.emit(action.source, cell, amount, target.hp, target.hp == 0)
	if target.hp > 0:
		return
	if target is Unit:
		_economy.interrupt_harvest(target.id)
		_occupied.erase(target.cell)
		_units.erase(target.id)
		unit_destroyed.emit(target)
	else:
		_economy.destroy_structure(target.id)


func _repair(action: Action) -> void:
	var structure: Structure = action.target
	var maximum: int = Buildings.BUILDINGS[structure.kind].hp
	var amount := mini(action.amount, maximum - structure.hp)
	amount = mini(amount, _economy.balance(structure.player_id) * Profile.REPAIR_HEALTH_PER_CREDIT)
	if amount <= 0:
		return
	var cost := ceili(float(amount) / Profile.REPAIR_HEALTH_PER_CREDIT)
	_economy.credits[structure.player_id] -= cost
	structure.hp += amount
	repaired.emit(_target_cell(action.source, structure), amount, cost)
