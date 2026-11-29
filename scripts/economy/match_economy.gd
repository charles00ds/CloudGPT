extends RefCounted
## Authoritative economy state operated by MatchSimulation's fixed tick.

const Factions := preload("res://data/factions/match_factions.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Catalog := preload("res://data/buildings/match_catalog.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")
const WorkOrder := preload("res://scripts/production/match_work_order.gd")
const HarvestOrder := preload("res://scripts/economy/match_harvest_order.gd")

const STARTING_CREDITS: int = 5000
const UNIT_CAP: int = 100
const BUILD_RADIUS_SQUARED: int = 144
const CARGO_CAPACITY: int = 500
const LOAD_SECONDS: int = 12
const UNLOAD_SECONDS: int = 2

signal structure_added(structure: Structure)
signal structure_completed(structure: Structure)
signal structure_cancelled(structure: Structure)
signal structure_destroyed(structure: Structure)
signal cargo_delivered(player_id: int, harvester_id: int, amount: int)
signal rally_departure(player_id: int, unit_id: int, destination: Vector2i)

var factions: Dictionary[int, StringName] = {}
var credits: Dictionary[int, int] = {}
var structures: Dictionary[int, Structure] = {}
var deposits: Dictionary[Vector2i, int] = {}
var jobs: Dictionary[int, WorkOrder] = {}
var construction_queues: Dictionary[int, Array] = {}
var harvest_orders: Dictionary[int, HarvestOrder] = {}
var _reserved_placement: Dictionary[Vector2i, bool] = {}

var _grid: Grid
var _units: Dictionary[int, Unit]
var _occupied: Dictionary[Vector2i, int]
var _spawn: Callable
var _tick_rate: int
var _next_structure: int = 1
var _next_job: int = 1


func _init(grid: Grid, units: Dictionary[int, Unit], occupied: Dictionary[Vector2i, int], spawn: Callable, tick_rate: int) -> void:
	_grid = grid
	_units = units
	_occupied = occupied
	_spawn = spawn
	_tick_rate = tick_rate


func reserve_placement(cells: Array[Vector2i]) -> void:
	for cell in cells:
		_reserved_placement[cell] = true


func start_player(player_id: int, headquarters: Vector2i, side: StringName = Factions.MERIDIAN) -> bool:
	if player_id <= 0 or credits.has(player_id) or not Factions.NAMES.has(side):
		return false
	credits[player_id] = STARTING_CREDITS
	factions[player_id] = side
	if not add_ready_structure(player_id, &"command_center", headquarters):
		credits.erase(player_id)
		factions.erase(player_id)
		return false
	return true


func add_ready_structure(player_id: int, kind: StringName, cell: Vector2i) -> bool:
	if player_id <= 0 or not Catalog.BUILDINGS.has(kind):
		return false
	var data: Dictionary = Catalog.BUILDINGS[kind]
	var area := Rect2i(cell, data.size)
	if not _footprint_clear(area):
		return false
	var structure := _create_structure(player_id, kind, area, data.hp, true)
	structure_added.emit(structure)
	return true


func add_deposit(cell: Vector2i, amount: int) -> bool:
	if amount <= 0 or not _grid.is_walkable(cell) or _occupied.has(cell):
		return false
	deposits[cell] = amount
	_grid.occupy_footprint(Rect2i(cell, Vector2i.ONE), true)
	return true


func balance(player_id: int) -> int:
	return credits.get(player_id, 0)


func faction(player_id: int) -> StringName:
	return factions.get(player_id, Factions.MERIDIAN)


func has_power(player_id: int) -> bool:
	var capacity := power(player_id)
	return capacity.x >= capacity.y


func power(player_id: int) -> Vector2i:
	var result := Vector2i.ZERO
	for structure in structures.values():
		if structure.player_id != player_id or not structure.ready:
			continue
		var net: int = Catalog.BUILDINGS[structure.kind].power
		if net >= 0:
			result.x += net
		else:
			result.y -= net
	return result


func population(player_id: int) -> int:
	var result := 0
	for unit in _units.values():
		if unit.player_id == player_id:
			result += 1
	return result


func building_requirement(player_id: int, kind: StringName) -> String:
	if not credits.has(player_id) or not Catalog.BUILDINGS.has(kind):
		return "Unknown construction order"
	var data: Dictionary = Catalog.BUILDINGS[kind]
	for required in data.requires:
		if producer(player_id, required) == 0:
			return "Requires %s" % Catalog.BUILDINGS[required].name
	if balance(player_id) < data.cost:
		return "Insufficient credits"
	return ""


func placement_error(player_id: int, kind: StringName, cell: Vector2i) -> String:
	var reason := building_requirement(player_id, kind)
	if not reason.is_empty():
		return reason
	var area := Rect2i(cell, Catalog.BUILDINGS[kind].size)
	if not _footprint_clear(area):
		return "Footprint is blocked or out of bounds"
	for structure in structures.values():
		if structure.player_id != player_id or not structure.ready:
			continue
		var nearest := area.position.clamp(structure.footprint.position, structure.footprint.end - Vector2i.ONE)
		var requested := nearest.clamp(area.position, area.end - Vector2i.ONE)
		if nearest.distance_squared_to(requested) <= BUILD_RADIUS_SQUARED:
			return ""
	return "Build within 12 cells of a friendly structure"


func training_error(player_id: int, structure_id: int, kind: StringName) -> String:
	if not credits.has(player_id) or not Catalog.UNITS.has(kind):
		return "Unknown production order"
	var data: Dictionary = Catalog.UNITS[kind]
	if not Profile.available_to(kind, faction(player_id)):
		return "%s only" % Factions.NAMES[data.faction]
	for required: StringName in data.get("requires", []):
		if producer(player_id, required) == 0:
			return "Requires %s" % Catalog.BUILDINGS[required].name
	if not structures.has(structure_id):
		return "Requires %s" % Catalog.BUILDINGS[data.producer].name
	var structure := structures[structure_id]
	if structure.player_id != player_id or not structure.ready or structure.kind != data.producer:
		return "Select a completed friendly %s" % Catalog.BUILDINGS[data.producer].name
	if balance(player_id) < data.cost:
		return "Insufficient credits"
	var reserved := 0
	for job in jobs.values():
		if job.player_id == player_id and not job.is_construction:
			reserved += 1
	if population(player_id) + reserved >= UNIT_CAP:
		return "Unit limit reached"
	return ""


func producer(player_id: int, kind: StringName) -> int:
	for structure in structures.values():
		if structure.player_id == player_id and structure.kind == kind and structure.ready:
			return structure.id
	return 0


func training_site(player_id: int, unit_kind: StringName) -> int:
	if not Profile.available_to(unit_kind, faction(player_id)):
		return 0
	var producer_kind: StringName = Catalog.UNITS[unit_kind].producer
	var fallback := 0
	var best := 0
	var shortest := 0
	for structure in structures.values():
		if structure.player_id != player_id or structure.kind != producer_kind or not structure.ready:
			continue
		if fallback == 0:
			fallback = structure.id
		if not structure.queue.is_empty() and jobs[structure.queue.front()].blocked:
			continue
		var remaining := 0
		for id in structure.queue:
			var job := jobs[id]
			remaining += job.work_needed - job.work_done
		if best == 0 or remaining < shortest:
			best = structure.id
			shortest = remaining
	return fallback if best == 0 else best


func structure_at(cell: Vector2i) -> int:
	for structure in structures.values():
		if structure.footprint.has_point(cell):
			return structure.id
	return 0


func execute(command: Command) -> String:
	match command.kind:
		Command.Kind.CONSTRUCT:
			return _construct(command.player_id, command.definition, command.target)
		Command.Kind.TRAIN:
			return _train(command.player_id, command.entity_id, command.definition)
		Command.Kind.CANCEL:
			return _cancel(command.player_id, command.entity_id)
		Command.Kind.HARVEST:
			return _harvest(command.player_id, command.units, command.target)
		Command.Kind.UNLOAD:
			return _unload(command.player_id, command.units, command.entity_id)
		Command.Kind.RALLY:
			return _set_rally(command.player_id, command.entity_id, command.target)
	return "Unknown economy order"


func _set_rally(player_id: int, producer_id: int, cell: Vector2i) -> String:
	var structure: Structure = structures.get(producer_id)
	if structure == null or structure.player_id != player_id or not structure.ready or structure.kind not in [&"barracks", &"factory"]:
		return "Choose an active friendly producer"
	if not _grid.is_walkable(cell):
		return "Choose a walkable rally point"
	for exit_cell: Vector2i in _grid.perimeter(structure.footprint):
		if not _grid.route(exit_cell, cell).is_empty():
			structure.rally = cell
			return ""
	return "The producer cannot reach that rally point"


func destroy_structure(id: int) -> void:
	var structure: Structure = structures.get(id)
	if structure == null:
		return
	for order in structure.queue:
		jobs.erase(order)
	if not structure.ready:
		var queue: Array = construction_queues.get(structure.player_id, [])
		for order in queue:
			if jobs[order].structure_id == id:
				queue.erase(order)
				jobs.erase(order)
				break
	structures.erase(id)
	_grid.occupy_footprint(structure.footprint, false)
	structure_destroyed.emit(structure)


func interrupt_harvest(id: int) -> void:
	harvest_orders.erase(id)


func advance(tick: int) -> void:
	for player_id in construction_queues:
		var queue: Array = construction_queues[player_id]
		if not queue.is_empty():
			_advance_construction(queue)
	var production_rates: Dictionary[int, int] = {}
	for structure in structures.values():
		if not structure.queue.is_empty():
			if not production_rates.has(structure.player_id):
				var capacity := power(structure.player_id)
				production_rates[structure.player_id] = 1 if capacity.y > capacity.x else 2
			_advance_production(structure, production_rates[structure.player_id])
	var harvesters := harvest_orders.keys()
	harvesters.sort()
	for harvester_id in harvesters:
		if _units.has(harvester_id):
			_advance_harvest(_units[harvester_id], harvest_orders[harvester_id], tick)
		else:
			harvest_orders.erase(harvester_id)


func _footprint_clear(area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if not _grid.is_walkable(cell) or _occupied.has(cell) or _reserved_placement.has(cell):
				return false
	return true


func _create_structure(player_id: int, kind: StringName, footprint: Rect2i, hp: int, ready: bool) -> Structure:
	var structure := Structure.new(_next_structure, player_id, kind, footprint, hp, ready)
	_next_structure += 1
	structures[structure.id] = structure
	_grid.occupy_footprint(footprint, true)
	return structure


func _construct(player_id: int, kind: StringName, cell: Vector2i) -> String:
	var reason := placement_error(player_id, kind, cell)
	if not reason.is_empty():
		return reason
	var data: Dictionary = Catalog.BUILDINGS[kind]
	var structure := _create_structure(player_id, kind, Rect2i(cell, data.size), data.hp, false)
	var job := _pay_for(player_id, kind, structure.id, data.cost, data.seconds, true)
	if not construction_queues.has(player_id):
		construction_queues[player_id] = []
	construction_queues[player_id].append(job.id)
	structure_added.emit(structure)
	return ""


func _train(player_id: int, structure_id: int, kind: StringName) -> String:
	var location := training_site(player_id, kind) if structure_id == 0 else structure_id
	var reason := training_error(player_id, location, kind)
	if not reason.is_empty():
		return reason
	var data: Dictionary = Catalog.UNITS[kind]
	var job := _pay_for(player_id, kind, location, data.cost, data.build_seconds, false)
	structures[location].queue.append(job.id)
	return ""


func _pay_for(player_id: int, kind: StringName, structure_id: int, cost: int, seconds: int, construction: bool) -> WorkOrder:
	var job := WorkOrder.new(_next_job, player_id, kind, structure_id, cost, seconds * _tick_rate * 2, construction)
	_next_job += 1
	credits[player_id] -= cost
	jobs[job.id] = job
	return job


func _cancel(player_id: int, job_id: int) -> String:
	if not jobs.has(job_id) or jobs[job_id].player_id != player_id:
		return "Order cannot be cancelled"
	var job := jobs[job_id]
	var structure := structures[job.structure_id]
	credits[player_id] += job.refund()
	jobs.erase(job_id)
	if job.is_construction:
		construction_queues[player_id].erase(job_id)
		structures.erase(structure.id)
		_grid.occupy_footprint(structure.footprint, false)
		structure_cancelled.emit(structure)
	else:
		structure.queue.erase(job_id)
	return ""


func _advance_construction(queue: Array) -> void:
	var job := jobs[queue.front()]
	if job.advance(2):
		queue.pop_front()
		jobs.erase(job.id)
		var structure := structures[job.structure_id]
		structure.ready = true
		structure_completed.emit(structure)


func _advance_production(structure: Structure, rate: int) -> void:
	var job := jobs[structure.queue.front()]
	if not job.advance(rate):
		return
	for cell in _grid.perimeter(structure.footprint):
		if _grid.is_walkable(cell) and not _occupied.has(cell) and _spawn.call(job.player_id, cell, job.subject):
			structure.queue.pop_front()
			jobs.erase(job.id)
			if structure.rally is Vector2i and _occupied.has(cell):
				rally_departure.emit(job.player_id, _occupied[cell], structure.rally)
			return
	job.blocked = true


func _harvest(player_id: int, ids: Array[int], cell: Vector2i) -> String:
	if not credits.has(player_id) or ids.is_empty() or deposits.get(cell, 0) <= 0:
		return "Select a harvester and a Flux deposit"
	var targets := _grid.perimeter(Rect2i(cell, Vector2i.ONE))
	var previous := 0
	for id in ids:
		if id == previous or not _units.has(id) or _units[id].player_id != player_id or _units[id].kind != &"harvester":
			return "Harvest requires friendly harvesters"
		previous = id
		if _best_route(_units[id].cell, targets, false).is_empty():
			return "Flux deposit is unreachable"
	for id in ids:
		_start_harvest_work(_units[id], HarvestOrder.new(cell), Command.Kind.HARVEST)
	return ""


func _unload(player_id: int, ids: Array[int], refinery_id: int) -> String:
	var refinery := structures.get(refinery_id) as Structure
	if refinery == null or refinery.player_id != player_id or not refinery.ready or refinery.kind != &"refinery":
		return "Select a completed friendly refinery"
	if ids.is_empty():
		return "Select a harvester carrying Flux"
	var targets := _grid.perimeter(refinery.footprint)
	var previous := 0
	for id in ids:
		if id == previous or not _units.has(id) or _units[id].player_id != player_id or _units[id].flux_cargo <= 0:
			return "Only friendly harvesters carrying Flux can unload"
		previous = id
		if _best_route(_units[id].cell, targets, false).is_empty():
			return "Refinery is unreachable"
	for id in ids:
		var order := HarvestOrder.new(Vector2i.ZERO)
		order.refinery = refinery_id
		order.delivery_only = true
		_start_harvest_work(_units[id], order, Command.Kind.UNLOAD)
	return ""


func _start_harvest_work(unit: Unit, order: HarvestOrder, kind: Command.Kind) -> void:
	unit.path.clear()
	unit.goal = unit.cell
	unit.order = kind
	unit.blocked_ticks = 0
	harvest_orders[unit.id] = order


func _advance_harvest(unit: Unit, order: HarvestOrder, tick: int) -> void:
	if unit.flux_cargo > 0:
		_deliver_flux(unit, order, tick)
		return
	if order.delivery_only or deposits.get(order.deposit, 0) <= 0:
		harvest_orders.erase(unit.id)
		unit.path.clear()
		unit.goal = unit.cell
		unit.order = Command.Kind.STOP
		return
	var cells := _grid.perimeter(Rect2i(order.deposit, Vector2i.ONE))
	if not cells.has(unit.cell):
		order.loading_ticks = 0
		_route_harvester(unit, order, cells, tick)
		return
	unit.path.clear()
	unit.goal = unit.cell
	order.loading_ticks += 1
	if order.loading_ticks >= LOAD_SECONDS * _tick_rate:
		unit.flux_cargo = mini(CARGO_CAPACITY, deposits[order.deposit])
		deposits[order.deposit] -= unit.flux_cargo
		order.loading_ticks = 0
		order.refinery = 0
		order.retry_at_tick = tick


func _deliver_flux(unit: Unit, order: HarvestOrder, tick: int) -> void:
	var refinery := structures.get(order.refinery) as Structure
	if refinery != null and refinery.ready and _grid.perimeter(refinery.footprint).has(unit.cell):
		unit.path.clear()
		unit.goal = unit.cell
		order.unloading_ticks += 1
		if order.unloading_ticks >= UNLOAD_SECONDS * _tick_rate:
			var amount := unit.flux_cargo
			unit.flux_cargo = 0
			credits[unit.player_id] += amount
			order.unloading_ticks = 0
			order.retry_at_tick = tick
			cargo_delivered.emit(unit.player_id, unit.id, amount)
		return
	order.unloading_ticks = 0
	if tick < order.retry_at_tick:
		return
	order.retry_at_tick = tick + _tick_rate
	var best: Array[Vector2i] = []
	for structure in structures.values():
		if order.delivery_only and structure.id != order.refinery:
			continue
		if structure.player_id != unit.player_id or structure.kind != &"refinery" or not structure.ready:
			continue
		var route := _best_route(unit.cell, _grid.perimeter(structure.footprint), true)
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			best = route
			order.refinery = structure.id
	if not best.is_empty():
		_set_route(unit, best)


func _route_harvester(unit: Unit, order: HarvestOrder, cells: Array[Vector2i], tick: int) -> void:
	if tick < order.retry_at_tick:
		return
	order.retry_at_tick = tick + _tick_rate
	var path := _best_route(unit.cell, cells, true)
	if not path.is_empty():
		_set_route(unit, path)


func _best_route(start: Vector2i, candidates: Array[Vector2i], use_occupancy: bool) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for cell in candidates:
		if use_occupancy and cell != start and _occupied.has(cell):
			continue
		var path := _grid.route(start, cell, _occupied) if use_occupancy else _grid.route(start, cell)
		if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
			best = path
	return best


func _set_route(unit: Unit, path: Array[Vector2i]) -> void:
	unit.goal = path.back()
	path.pop_front()
	unit.path = path
	unit.blocked_ticks = 0
