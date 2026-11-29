extends RefCounted
## Plans actions from one tick snapshot so equally timed lethal shots both resolve.

const Profile := preload("res://data/units/slice/combat_profile.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")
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
var _tick_rate: int


func _init(grid: Grid, units: Dictionary[int, Unit], occupied: Dictionary[Vector2i, int], economy: Economy, tick_rate: int) -> void:
	_grid = grid
	_units = units
	_occupied = occupied
	_economy = economy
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
	return profile.has("damage") and _acquire(unit, int(profile.range)) != null


func advance(tick: int) -> void:
	var shots: Array[Action] = []
	var repairs: Array[Action] = []
	for id in _units:
		_plan(_units[id], tick, shots, repairs)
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
	var target: RefCounted
	if unit.order in [Command.Kind.ATTACK_UNIT, Command.Kind.ATTACK_STRUCTURE]:
		target = _units.get(unit.target_id) if unit.order == Command.Kind.ATTACK_UNIT else _economy.structures.get(unit.target_id)
		if target == null:
			_stop(unit)
			return
		if not _can_reach(unit.cell, target, attack_range):
			_pursue(unit, target, attack_range, tick)
			return
		unit.path.clear()
		unit.goal = unit.cell
	else:
		target = _acquire(unit, attack_range)
	if target == null or tick < unit.action_tick:
		return
	var armor: Profile.Armor = Profile.Armor.STRUCTURE if target is Structure else Profile.UNITS.get(target.kind, {}).get("armor", Profile.Armor.INFANTRY)
	var magnitude := Profile.damage(int(profile.damage), profile.weapon, armor)
	shots.append(Action.new(unit.cell, target, magnitude))
	unit.action_tick = tick + roundi(float(profile.seconds) * _tick_rate)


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


func _acquire(unit: Unit, attack_range: int) -> RefCounted:
	var closest: RefCounted
	var distance := attack_range * attack_range + 1
	for other in _units.values():
		if other.player_id != unit.player_id and Profile.UNITS.has(other.kind):
			var candidate := unit.cell.distance_squared_to(other.cell)
			if candidate < distance and _can_reach(unit.cell, other, attack_range):
				closest = other
				distance = candidate
	for structure in _economy.structures.values():
		if structure.player_id != unit.player_id:
			var candidate := unit.cell.distance_squared_to(_target_cell(unit.cell, structure))
			if candidate < distance and _can_reach(unit.cell, structure, attack_range):
				closest = structure
				distance = candidate
	return closest


func _pursue(unit: Unit, target: RefCounted, attack_range: int, tick: int) -> void:
	if tick < unit.pursuit_tick:
		return
	unit.pursuit_tick = tick + PURSUIT_INTERVAL
	var center := _target_cell(unit.cell, target)
	var best: Array[Vector2i] = []
	for candidate in _grid.formation_cells(center, attack_range + 1):
		if _occupied.has(candidate) and candidate != unit.cell:
			continue
		if not _can_reach(candidate, target, attack_range):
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


func _can_reach(from: Vector2i, target: RefCounted, attack_range: int) -> bool:
	var to := _target_cell(from, target)
	var difference := to - from
	if difference.length_squared() > attack_range * attack_range:
		return false
	# Sample the grid line and stop at terrain; the target footprint is the endpoint.
	var samples := maxi(absi(difference.x), absi(difference.y))
	for index in range(1, samples):
		var cell := Vector2(Vector2(from).lerp(Vector2(to), float(index) / samples)).round()
		if _grid.terrain.has(Vector2i(cell)):
			return false
	return true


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
