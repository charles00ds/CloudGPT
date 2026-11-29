extends RefCounted
## Deterministic fixed-tick state. The arena consumes events and snapshots for presentation.

const Fog := preload("res://scripts/fog/match_fog.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")
const Combat := preload("res://scripts/combat/match_combat.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Catalog := preload("res://data/buildings/match_catalog.gd")

const TICKS_PER_SECOND: int = 20
const TICK_SECONDS: float = 1.0 / TICKS_PER_SECOND
const STEP_TICKS: int = 4
const MAX_FORMATION_RADIUS: int = 8

signal command_resolved(command: Command, accepted: bool, reason: String)
signal unit_added(unit: Unit)
signal match_finished(result: Outcome.State)
signal unit_stepped(unit_id: int, previous_cell: Vector2i, cell: Vector2i, tick: int)

var grid: Grid
var units: Dictionary[int, Unit] = {}
var occupied: Dictionary[Vector2i, int] = {}
var economy: Economy
var combat: Combat
var fog: Fog
var outcome := Outcome.State.ACTIVE
var _skirmish_player := 0
var _skirmish_opponent := 0
var _computer: Opponent
var tick: int = 0
var seed: int
var rng := RandomNumberGenerator.new()
var _pending: Array[Command] = []
var _next_unit: int = 1


func _init(area: Rect2i, blocked_cells: Array[Vector2i], session_seed: int) -> void:
	grid = Grid.new(area, blocked_cells)
	seed = session_seed
	rng.seed = seed
	economy = Economy.new(grid, units, occupied, _spawn_trained, TICKS_PER_SECOND)
	economy.rally_departure.connect(_send_to_rally)
	fog = Fog.new(grid)
	combat = Combat.new(grid, units, occupied, economy, fog, TICKS_PER_SECOND)


func enable_skirmish(
	player_id: int, opponent_id: int, automated: bool = true, fog_enabled: bool = false,
	difficulty: Opponent.Difficulty = Opponent.Difficulty.NORMAL,
) -> void:
	_skirmish_player = player_id
	_skirmish_opponent = opponent_id
	if fog_enabled:
		fog.track(player_id)
		fog.track(opponent_id)
		fog.refresh(units, economy)
	if automated:
		_computer = Opponent.new(opponent_id, player_id, TICKS_PER_SECOND, difficulty, seed)


func add_unit(id: int, player: int, cell: Vector2i, kind: StringName = &"") -> bool:
	if id <= 0 or player <= 0 or units.has(id) or not grid.is_walkable(cell) or occupied.has(cell):
		return false
	var move_ticks := STEP_TICKS
	if Catalog.UNITS.has(kind):
		move_ticks = roundi(TICKS_PER_SECOND / float(Catalog.UNITS[kind].speed))
	var unit := Unit.new(id, player, cell, kind, move_ticks)
	unit.hp = Profile.UNITS.get(kind, {}).get("hp", 100)
	unit.order = Command.Kind.STOP
	units[id] = unit
	occupied[cell] = id
	_next_unit = maxi(id + 1, _next_unit)
	unit_added.emit(unit)
	return true


func _spawn_trained(player: int, cell: Vector2i, kind: StringName) -> bool:
	return add_unit(_next_unit, player, cell, kind)


func _send_to_rally(player: int, unit_id: int, destination: Vector2i) -> void:
	enqueue(Command.new(player, [unit_id], Command.Kind.MOVE, destination, tick + 1))


func enqueue(command: Command) -> void:
	if outcome != Outcome.State.ACTIVE:
		command_resolved.emit(command, false, "The match is finished")
		return
	if command.tick <= tick:
		command_resolved.emit(command, false, "Order is for a past tick")
		return
	_pending.append(command)


func advance() -> void:
	if outcome != Outcome.State.ACTIVE:
		return
	tick += 1
	var later: Array[Command] = []
	var due: Array[Command] = []
	for command in _pending:
		if command.tick == tick:
			due.append(command)
		else:
			later.append(command)
	_pending = later
	for command in due:
		_execute(command)
	if _computer != null:
		for command in _computer.orders(tick, economy, grid, units, fog):
			_execute(command)
	var ids := units.keys()
	ids.sort()
	for id in ids:
		var unit := units[id]
		if _skirmish_player == 0 or not combat.is_engaged(unit):
			_step(unit)
	economy.advance(tick)
	if _skirmish_player != 0:
		fog.refresh(units, economy)
		combat.advance(tick)
		outcome = Outcome.evaluate(economy.structures, _skirmish_player, _skirmish_opponent)
		if outcome != Outcome.State.ACTIVE:
			_pending.clear()
			match_finished.emit(outcome)


func placement_error(player: int, kind: StringName, cell: Vector2i) -> String:
	if Catalog.BUILDINGS.has(kind):
		var area := Rect2i(cell, Catalog.BUILDINGS[kind].size)
		if grid.bounds.encloses(area) and not fog.area_fully_visible(player, area):
			return "Scout the entire footprint before building"
	return economy.placement_error(player, kind, cell)


func _execute(command: Command) -> void:
	if command.kind in [Command.Kind.HARVEST, Command.Kind.CONSTRUCT, Command.Kind.TRAIN, Command.Kind.CANCEL, Command.Kind.UNLOAD, Command.Kind.RALLY]:
		var reason := ""
		if command.kind == Command.Kind.CONSTRUCT:
			reason = placement_error(command.player_id, command.definition, command.target)
		if reason.is_empty():
			reason = economy.execute(command)
		command_resolved.emit(command, reason.is_empty(), reason)
		return
	if command.player_id <= 0 or command.units.is_empty():
		command_resolved.emit(command, false, "Select a friendly unit")
		return
	var previous_id := 0
	for id in command.units:
		if id == previous_id or not units.has(id) or units[id].player_id != command.player_id:
			command_resolved.emit(command, false, "Order contains an invalid or unowned unit")
			return
		previous_id = id
	match command.kind:
		Command.Kind.ATTACK_UNIT, Command.Kind.ATTACK_STRUCTURE, Command.Kind.REPAIR:
			var reason := "Start a skirmish to use combat orders" if _skirmish_player == 0 else combat.issue(command)
			if not reason.is_empty():
				command_resolved.emit(command, false, reason)
				return
		Command.Kind.STOP, Command.Kind.HOLD:
			for id in command.units:
				var unit := units[id]
				unit.path.clear()
				unit.goal = unit.cell
				unit.order = command.kind
				unit.blocked_ticks = 0
		Command.Kind.MOVE, Command.Kind.ATTACK_MOVE:
			if not _plan_formation(command):
				command_resolved.emit(command, false, "Destination is unreachable")
				return
		_:
			command_resolved.emit(command, false, "Unknown order")
			return
	for id in command.units:
		economy.interrupt_harvest(id)
	command_resolved.emit(command, true, "")


func _plan_formation(command: Command) -> bool:
	if not grid.is_walkable(command.target):
		return false
	var candidates := grid.formation_cells(command.target, MAX_FORMATION_RADIUS)
	var selected_ids: Dictionary[int, bool] = {}
	for id in command.units:
		selected_ids[id] = true
	var reserved: Dictionary[Vector2i, bool] = {}
	for unit in units.values():
		if not selected_ids.has(unit.id):
			reserved[unit.cell] = true
			reserved[unit.goal] = true
	var slots: Array[Vector2i] = []
	for candidate in candidates:
		if not reserved.has(candidate) and not grid.route(command.target, candidate).is_empty():
			slots.append(candidate)
			if slots.size() == command.units.size():
				break
	if slots.size() != command.units.size():
		return false

	# Keep units already in a destination slot there, so repeat orders cannot demand a swap.
	var planned: Dictionary[int, Array] = {}
	for id in command.units:
		var unit := units[id]
		if grid.route(unit.cell, command.target).is_empty():
			return false
		if slots.has(unit.cell):
			planned[id] = [unit.cell]
			slots.erase(unit.cell)

	for id in command.units:
		if planned.has(id):
			continue
		var unit := units[id]
		var slot := slots.pop_front() as Vector2i
		var path := grid.route(unit.cell, slot, occupied)
		if path.is_empty():
			path = grid.route(unit.cell, slot)
		planned[id] = path
	for id in command.units:
		var unit := units[id]
		unit.path.assign(planned[id])
		unit.goal = unit.path.back()
		unit.path.pop_front()
		unit.order = command.kind
		unit.blocked_ticks = 0
	return true


func _step(unit: Unit) -> void:
	if unit.path.is_empty() or tick < unit.ready_tick:
		return
	var next := unit.path.front() as Vector2i
	if occupied.has(next) or not grid.is_walkable(next):
		unit.blocked_ticks += 1
		if unit.blocked_ticks >= STEP_TICKS:
			_try_detour(unit)
		return
	occupied.erase(unit.cell)
	occupied[next] = unit.id
	unit.previous_cell = unit.cell
	unit.cell = next
	unit.path.pop_front()
	unit.step_tick = tick
	unit.ready_tick = tick + unit.step_ticks
	unit.blocked_ticks = 0
	unit_stepped.emit(unit.id, unit.previous_cell, unit.cell, tick)


func _try_detour(unit: Unit) -> void:
	unit.blocked_ticks = 0
	if not grid.is_walkable(unit.goal):
		unit.path.clear()
		unit.goal = unit.cell
		return
	var alternate := grid.route(unit.cell, unit.goal, occupied)
	if alternate.size() > 1 and not occupied.has(alternate[1]):
		alternate.pop_front()
		unit.path = alternate
